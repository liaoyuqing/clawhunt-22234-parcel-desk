import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

Map<String, dynamic> parcel(
  String id,
  String waybill,
  String state, {
  String? slot,
  String pickupCode = '123456',
  int version = 1,
}) {
  return <String, dynamic>{
    'id': id,
    'waybill': waybill,
    'state': state,
    'slot': slot,
    'pickup_code': pickupCode,
    'version': version,
    'station': 'NH01',
  };
}

class _Seen {
  _Seen(this.scope, this.raw, this.payload);

  final String scope;
  final String raw;
  final Map<String, dynamic> payload;
}

class FakeBackend {
  FakeBackend({List<Map<String, dynamic>>? parcels, this.pageSize = 2}) {
    for (final Map<String, dynamic> p in parcels ?? const <Map<String, dynamic>>[]) {
      this.parcels[p['id'] as String] = Map<String, dynamic>.from(p);
    }
  }

  final Map<String, Map<String, dynamic>> parcels = <String, Map<String, dynamic>>{};
  final int pageSize;
  final List<Map<String, dynamic>> log = <Map<String, dynamic>>[];
  final Map<String, _Seen> _idem = <String, _Seen>{};
  final Map<String, Completer<void>> listGates = <String, Completer<void>>{};

  int refreshCount = 0;
  int refreshExpiresIn = 600;
  Duration refreshDelay = Duration.zero;
  int listCalls = 0;
  int _tokenSeq = 0;
  int _seq = 900;
  int _pickupNumeric = 400000;

  bool includeReturned = false;
  bool duplicateNextPage = false;
  int force412NextPatch = 0;
  bool dropNextIntakeResponse = false;
  bool dropNextPickupResponse = false;
  int rateLimitNextPickup = 0;
  int retryAfter = 0;
  bool alreadyPickedOnNextPickup = false;
  bool bumpOnNextPatch = false;

  Map<String, dynamic>? _returnedInjected;

  Map<String, dynamic> get returnedInjected {
    if (_returnedInjected == null) {
      _returnedInjected = parcel('P-RET-INJ', 'WRET0001', 'returned', pickupCode: '999999');
    }
    return _returnedInjected!;
  }

  bool _matches(Map<String, dynamic> p, String q) {
    if (q.isEmpty) return true;
    final String needle = q.toLowerCase();
    return (p['waybill'] as String).toLowerCase().contains(needle) ||
        ((p['slot'] as String?) ?? '').toLowerCase() == needle ||
        ((p['pickup_code'] as String?) ?? '').contains(needle);
  }

  Future<http.Response> handle(http.Request req) async {
    final String path = req.url.path;
    final Map<String, String> qp = req.url.queryParameters;
    Map<String, dynamic>? body;
    if (req.body.isNotEmpty) {
      try {
        body = jsonDecode(req.body) as Map<String, dynamic>;
      } catch (_) {
        body = null;
      }
    }
    final Map<String, dynamic> entry = <String, dynamic>{
      'method': req.method,
      'path': path,
      'query': Map<String, String>.from(qp),
      'key': req.headers['idempotency-key'],
      'if_match': req.headers['if-match'],
      'body': body,
      'authorized': req.headers.containsKey('authorization'),
      'status': null,
      'dropped': false,
    };
    log.add(entry);

    http.Response respond(int status, Object? payload, {Map<String, String> headers = const <String, String>{}}) {
      entry['status'] = status;
      final Map<String, String> h = Map<String, String>.from(headers);
      h['content-type'] = 'application/json; charset=utf-8';
      return http.Response(payload == null ? '' : jsonEncode(payload), status, headers: h);
    }

    if (path == '/v1/auth/refresh' && req.method == 'POST') {
      refreshCount++;
      if (refreshDelay > Duration.zero) {
        await Future<void>.delayed(refreshDelay);
      }
      _tokenSeq++;
      return respond(200, <String, dynamic>{
        'access_token': 'tok-' + _tokenSeq.toString(),
        'expires_in': refreshExpiresIn,
        'token_type': 'Bearer',
      });
    }

    final String auth = req.headers['authorization'] ?? '';
    if (!auth.startsWith('Bearer tok-')) {
      return respond(401, <String, dynamic>{
        'error': <String, dynamic>{'code': 'unauthorized', 'message': 'bad token'},
      });
    }

    if (path == '/v1/parcels' && req.method == 'GET') {
      listCalls++;
      final String q = qp['q'] ?? '';
      final String state = qp['state'] ?? '';
      final Completer<void>? gate = listGates[q + '|' + state];
      if (gate != null) {
        await gate.future;
      }
      final List<Map<String, dynamic>> base = parcels.values
          .where((Map<String, dynamic> p) => state.isEmpty || p['state'] == state)
          .where((Map<String, dynamic> p) => _matches(p, q))
          .toList()
        ..sort((Map<String, dynamic> a, Map<String, dynamic> b) =>
            (a['waybill'] as String).compareTo(b['waybill'] as String));
      if (includeReturned && state == 'shelved' && q.isEmpty) {
        base.add(returnedInjected);
      }
      final int offset = qp['cursor'] == null ? 0 : int.parse((qp['cursor'] as String).split(':')[1]);
      List<Map<String, dynamic>> page = base.skip(offset).take(pageSize).toList();
      if (qp['cursor'] != null && duplicateNextPage && base.isNotEmpty) {
        page = <Map<String, dynamic>>[base.first, ...page];
      }
      final String? next = offset + pageSize < base.length ? 'c:' + (offset + pageSize).toString() : null;
      final String bodyText = jsonEncode(<String, dynamic>{'items': page, 'next_cursor': next});
      final String etag = 'E' + bodyText.length.toString() + '-' + bodyText.hashCode.toString();
      if (req.headers['if-none-match'] == etag) {
        entry['status'] = 304;
        return http.Response('', 304, headers: <String, String>{'etag': etag});
      }
      entry['page_waybills'] = page.map((Map<String, dynamic> p) => p['waybill']).toList();
      entry['next_cursor'] = next;
      return respond(200, <String, dynamic>{'items': page, 'next_cursor': next},
          headers: <String, String>{'etag': etag});
    }

    final RegExpMatch? detailMatch = RegExp(r'^/v1/parcels/([^/]+)$').firstMatch(path);
    if (detailMatch != null && req.method == 'GET') {
      final String id = Uri.decodeComponent(detailMatch.group(1)!);
      final Map<String, dynamic>? p = parcels[id];
      if (p == null) {
        return respond(404, <String, dynamic>{
          'error': <String, dynamic>{'code': 'not_found', 'message': 'no parcel'},
        });
      }
      return respond(200, p);
    }

    if (path == '/v1/parcels/intake' && req.method == 'POST') {
      final String? key = req.headers['idempotency-key'];
      if (key == null) {
        return respond(400, <String, dynamic>{
          'error': <String, dynamic>{'code': 'missing_idempotency_key', 'message': 'idempotency key required'},
        });
      }
      final String waybill = (body?['waybill'] as String? ?? '').trim();
      if (waybill.isEmpty) {
        return respond(400, <String, dynamic>{
          'error': <String, dynamic>{'code': 'bad_request', 'message': 'waybill required'},
        });
      }
      final _Seen? seen = _idem[key];
      if (seen != null) {
        if (seen.scope != 'intake' || seen.raw != req.body) {
          return respond(422, <String, dynamic>{
            'error': <String, dynamic>{'code': 'idempotency_mismatch', 'message': 'different request'},
          });
        }
        return respond(200, seen.payload);
      }
      Map<String, dynamic>? existing;
      for (final Map<String, dynamic> p in parcels.values) {
        if (p['waybill'] == waybill) {
          existing = p;
          break;
        }
      }
      if (existing != null) {
        final Map<String, dynamic> payload = <String, dynamic>{'parcel': existing, 'replayed': false};
        _idem[key] = _Seen('intake', req.body, payload);
        return respond(200, payload);
      }
      final String? slot = body?['slot'] as String?;
      if (slot != null) {
        for (final Map<String, dynamic> p in parcels.values) {
          if (p['slot'] == slot && p['state'] == 'shelved') {
            return respond(409, <String, dynamic>{
              'error': <String, dynamic>{
                'code': 'slot_occupied',
                'message': 'slot occupied',
                'occupant': <String, dynamic>{'waybill': p['waybill'], 'id': p['id']},
              },
            });
          }
        }
      }
      _seq++;
      _pickupNumeric++;
      final Map<String, dynamic> created = <String, dynamic>{
        'id': 'P-' + _seq.toString(),
        'waybill': waybill,
        'state': slot != null ? 'shelved' : 'arrived',
        'slot': slot,
        'pickup_code': _pickupNumeric.toString(),
        'version': 1,
        'station': 'NH01',
      };
      parcels[created['id'] as String] = created;
      final Map<String, dynamic> payload = <String, dynamic>{'parcel': created, 'replayed': false};
      _idem[key] = _Seen('intake', req.body, payload);
      if (dropNextIntakeResponse) {
        dropNextIntakeResponse = false;
        entry['dropped'] = true;
        entry['status'] = 201;
        throw TimeoutException('intake response dropped');
      }
      return respond(201, payload);
    }

    final RegExpMatch? pickupMatch = RegExp(r'^/v1/parcels/([^/]+)/pickup$').firstMatch(path);
    if (pickupMatch != null && req.method == 'POST') {
      final String id = Uri.decodeComponent(pickupMatch.group(1)!);
      final String? key = req.headers['idempotency-key'];
      if (key == null) {
        return respond(400, <String, dynamic>{
          'error': <String, dynamic>{'code': 'missing_idempotency_key', 'message': 'idempotency key required'},
        });
      }
      if (rateLimitNextPickup > 0) {
        rateLimitNextPickup--;
        return respond(429, <String, dynamic>{
          'error': <String, dynamic>{'code': 'rate_limited', 'message': 'slow down'},
        }, headers: <String, String>{'retry-after': retryAfter.toString()});
      }
      final _Seen? seen = _idem[key];
      final String scope = 'pickup:' + id;
      if (seen != null) {
        if (seen.scope != scope || seen.raw != req.body) {
          return respond(422, <String, dynamic>{
            'error': <String, dynamic>{'code': 'idempotency_mismatch', 'message': 'different request'},
          });
        }
        return respond(200, seen.payload);
      }
      final Map<String, dynamic>? p = parcels[id];
      if (p == null) {
        return respond(404, <String, dynamic>{
          'error': <String, dynamic>{'code': 'not_found', 'message': 'no parcel'},
        });
      }
      if (alreadyPickedOnNextPickup) {
        alreadyPickedOnNextPickup = false;
        p['state'] = 'picked';
        p['version'] = (p['version'] as int) + 1;
        return respond(409, <String, dynamic>{
          'error': <String, dynamic>{'code': 'already_picked', 'message': 'picked by another desk'},
        });
      }
      if (p['state'] == 'picked') {
        return respond(409, <String, dynamic>{
          'error': <String, dynamic>{'code': 'already_picked', 'message': 'already picked'},
        });
      }
      if (p['state'] == 'returned' || p['state'] == 'transferred') {
        return respond(409, <String, dynamic>{
          'error': <String, dynamic>{'code': 'not_writable', 'message': 'locked state'},
        });
      }
      if (p['state'] != 'shelved') {
        return respond(409, <String, dynamic>{
          'error': <String, dynamic>{'code': 'not_shelved', 'message': 'not shelved'},
        });
      }
      if ((body?['pickup_code'] as String?) != (p['pickup_code'] as String)) {
        return respond(422, <String, dynamic>{
          'error': <String, dynamic>{'code': 'bad_pickup_code', 'message': 'code mismatch'},
        });
      }
      p['state'] = 'picked';
      p['version'] = (p['version'] as int) + 1;
      final Map<String, dynamic> payload = <String, dynamic>{'parcel': p};
      _idem[key] = _Seen(scope, req.body, payload);
      if (dropNextPickupResponse) {
        dropNextPickupResponse = false;
        entry['dropped'] = true;
        entry['status'] = 201;
        throw TimeoutException('pickup response dropped');
      }
      return respond(201, payload);
    }

    if (detailMatch != null && req.method == 'PATCH') {
      final String id = Uri.decodeComponent(detailMatch.group(1)!);
      final Map<String, dynamic>? p = parcels[id];
      if (p == null) {
        return respond(404, <String, dynamic>{
          'error': <String, dynamic>{'code': 'not_found', 'message': 'no parcel'},
        });
      }
      final String? ifMatch = req.headers['if-match'];
      if (ifMatch == null) {
        return respond(428, <String, dynamic>{
          'error': <String, dynamic>{'code': 'precondition_required', 'message': 'If-Match required'},
        });
      }
      if (bumpOnNextPatch || force412NextPatch > 0) {
        bumpOnNextPatch = false;
        if (force412NextPatch > 0) force412NextPatch--;
        p['version'] = (p['version'] as int) + 1;
        return respond(412, <String, dynamic>{
          'error': <String, dynamic>{'code': 'version_conflict', 'message': 'changed concurrently'},
          'current_version': p['version'],
          'parcel': p,
        });
      }
      if (int.parse(ifMatch) != p['version']) {
        return respond(412, <String, dynamic>{
          'error': <String, dynamic>{'code': 'version_conflict', 'message': 'stale If-Match'},
          'current_version': p['version'],
          'parcel': p,
        });
      }
      if (p['state'] == 'returned' || p['state'] == 'transferred') {
        return respond(409, <String, dynamic>{
          'error': <String, dynamic>{'code': 'not_writable', 'message': 'locked state'},
        });
      }
      if (p['state'] == 'picked') {
        return respond(409, <String, dynamic>{
          'error': <String, dynamic>{'code': 'already_picked', 'message': 'already picked'},
        });
      }
      if (body != null && body.containsKey('slot')) {
        final String? slot = body['slot'] as String?;
        if (slot != null) {
          for (final Map<String, dynamic> other in parcels.values) {
            if (other['id'] != p['id'] && other['slot'] == slot && other['state'] == 'shelved') {
              return respond(409, <String, dynamic>{
                'error': <String, dynamic>{
                  'code': 'slot_occupied',
                  'message': 'slot occupied',
                  'occupant': <String, dynamic>{'waybill': other['waybill'], 'id': other['id']},
                },
              });
            }
          }
        }
        p['slot'] = slot;
        if (slot != null) p['state'] = 'shelved';
      }
      p['version'] = (p['version'] as int) + 1;
      return respond(200, p);
    }

    return respond(404, <String, dynamic>{
      'error': <String, dynamic>{'code': 'not_found', 'message': 'unknown endpoint'},
    });
  }
}
