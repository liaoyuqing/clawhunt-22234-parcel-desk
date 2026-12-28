import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    this.body = const <String, dynamic>{},
    this.retryAfterSeconds,
  });

  final int statusCode;
  final String code;
  final String message;
  final Map<String, dynamic> body;
  final int? retryAfterSeconds;

  @override
  String toString() => 'ApiException(' + statusCode.toString() + ', ' + code + ')';
}

class ParcelApi {
  ParcelApi({
    required String baseUrl,
    http.Client Function()? clientFactory,
    this.timeout = const Duration(seconds: 8),
  })  : baseUrl = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl,
        _clientFactory = clientFactory ?? (() => http.Client());

  final String baseUrl;
  final Duration timeout;
  final http.Client Function() _clientFactory;

  http.Client? _listClient;

  void cancelList() {
    final http.Client? c = _listClient;
    _listClient = null;
    if (c != null) {
      c.close();
    }
  }

  Future<http.Response> listRaw({
    required String token,
    String state = '',
    String q = '',
    String? cursor,
    String? etag,
  }) async {
    final http.Client c = _listClient ??= _clientFactory();
    final Map<String, String> params = <String, String>{};
    if (state.isNotEmpty) params['state'] = state;
    if (q.isNotEmpty) params['q'] = q;
    if (cursor != null) params['cursor'] = cursor;
    final String qs = params.isEmpty
        ? ''
        : '?' +
            params.entries
                .map((MapEntry<String, String> e) =>
                    Uri.encodeQueryComponent(e.key) + '=' + Uri.encodeQueryComponent(e.value))
                .join('&');
    final http.Response resp = await c
        .get(
          Uri.parse(baseUrl + '/v1/parcels' + qs),
          headers: <String, String>{
            'Authorization': 'Bearer ' + token,
            if (etag != null) 'If-None-Match': etag,
          },
        )
        .timeout(timeout);
    return resp;
  }

  Future<ParcelPage> list({
    required String token,
    String state = '',
    String q = '',
    String? cursor,
    String? etag,
  }) async {
    final http.Response resp =
        await listRaw(token: token, state: state, q: q, cursor: cursor, etag: etag);
    if (resp.statusCode == 304) {
      return ParcelPage(
        items: const <Parcel>[],
        nextCursor: null,
        etag: etag,
        notModified: true,
      );
    }
    if (resp.statusCode != 200) throw _toError(resp);
    final Map<String, dynamic> decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final List<Parcel> items = (decoded['items'] as List<dynamic>? ?? const <dynamic>[])
        .whereType<Map<String, dynamic>>()
        .map(Parcel.fromJson)
        .toList();
    return ParcelPage(
      items: items,
      nextCursor: decoded['next_cursor'] as String?,
      etag: resp.headers['etag'],
    );
  }

  Future<AuthSession> refresh({String staffId = 'S-01'}) async {
    final http.Client c = _clientFactory();
    try {
      final http.Response resp = await c
          .post(
            Uri.parse(baseUrl + '/v1/auth/refresh'),
            headers: const <String, String>{'Content-Type': 'application/json'},
            body: jsonEncode(<String, dynamic>{'staff_id': staffId}),
          )
          .timeout(timeout);
      if (resp.statusCode != 200) throw _toError(resp);
      final Map<String, dynamic> m = jsonDecode(resp.body) as Map<String, dynamic>;
      return AuthSession(
        accessToken: m['access_token'] as String,
        expiresIn: (m['expires_in'] as num).toInt(),
      );
    } finally {
      c.close();
    }
  }

  Future<Parcel> detail({required String id, required String token}) async {
    final http.Client c = _clientFactory();
    try {
      final http.Response resp = await c
          .get(
            Uri.parse(baseUrl + '/v1/parcels/' + Uri.encodeComponent(id)),
            headers: <String, String>{'Authorization': 'Bearer ' + token},
          )
          .timeout(timeout);
      if (resp.statusCode != 200) throw _toError(resp);
      return Parcel.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    } finally {
      c.close();
    }
  }

  Future<IntakeResult> intake({
    required String waybill,
    String? slot,
    required String idempotencyKey,
    required String token,
  }) async {
    final http.Client c = _clientFactory();
    try {
      final http.Response resp = await c
          .post(
            Uri.parse(baseUrl + '/v1/parcels/intake'),
            headers: <String, String>{
              'Authorization': 'Bearer ' + token,
              'Content-Type': 'application/json',
              'Idempotency-Key': idempotencyKey,
            },
            body: jsonEncode(<String, dynamic>{
              'waybill': waybill,
              if (slot != null) 'slot': slot,
            }),
          )
          .timeout(timeout);
      if (resp.statusCode == 200 || resp.statusCode == 201) {
        final Map<String, dynamic> m = jsonDecode(resp.body) as Map<String, dynamic>;
        return IntakeResult(
          parcel: Parcel.fromJson(m['parcel'] as Map<String, dynamic>),
          created: resp.statusCode == 201,
        );
      }
      throw _toError(resp);
    } finally {
      c.close();
    }
  }

  Future<Parcel> pickup({
    required String id,
    required String pickupCode,
    required String idempotencyKey,
    required String token,
  }) async {
    final http.Client c = _clientFactory();
    try {
      final http.Response resp = await c
          .post(
            Uri.parse(baseUrl + '/v1/parcels/' + Uri.encodeComponent(id) + '/pickup'),
            headers: <String, String>{
              'Authorization': 'Bearer ' + token,
              'Content-Type': 'application/json',
              'Idempotency-Key': idempotencyKey,
            },
            body: jsonEncode(<String, dynamic>{'pickup_code': pickupCode}),
          )
          .timeout(timeout);
      if (resp.statusCode == 200 || resp.statusCode == 201) {
        final Map<String, dynamic> m = jsonDecode(resp.body) as Map<String, dynamic>;
        return Parcel.fromJson(m['parcel'] as Map<String, dynamic>);
      }
      throw _toError(resp);
    } finally {
      c.close();
    }
  }

  Future<Parcel> patch({
    required String id,
    required int version,
    required Map<String, dynamic> changes,
    required String token,
  }) async {
    final http.Client c = _clientFactory();
    try {
      final http.Response resp = await c
          .patch(
            Uri.parse(baseUrl + '/v1/parcels/' + Uri.encodeComponent(id)),
            headers: <String, String>{
              'Authorization': 'Bearer ' + token,
              'Content-Type': 'application/json',
              'If-Match': version.toString(),
            },
            body: jsonEncode(changes),
          )
          .timeout(timeout);
      if (resp.statusCode != 200) throw _toError(resp);
      return Parcel.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    } finally {
      c.close();
    }
  }

  ApiException _toError(http.Response resp) {
    String code = 'http_' + resp.statusCode.toString();
    String message = 'HTTP ' + resp.statusCode.toString();
    Map<String, dynamic> body = const <String, dynamic>{};
    try {
      final dynamic decoded = jsonDecode(resp.body);
      if (decoded is Map<String, dynamic>) {
        body = decoded;
        final dynamic err = decoded['error'];
        if (err is Map) {
          code = (err['code'] ?? code).toString();
          message = (err['message'] ?? message).toString();
        }
      }
    } catch (_) {
      // Non-JSON error bodies keep the status based defaults.
    }
    final String? ra = resp.headers['retry-after'];
    return ApiException(
      statusCode: resp.statusCode,
      code: code,
      message: message,
      body: body,
      retryAfterSeconds: ra == null ? null : int.tryParse(ra.trim()),
    );
  }
}
