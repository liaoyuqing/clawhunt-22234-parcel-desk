import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'local_store.dart';
import 'models.dart';

class _CachedList {
  _CachedList({this.etag, required this.items, this.nextCursor});

  final String? etag;
  final List<Parcel> items;
  final String? nextCursor;
}

class ParcelController extends ChangeNotifier {
  ParcelController({
    required this.api,
    required this.store,
    DateTime Function()? now,
    Future<void> Function(Duration)? delay,
  })  : _now = now ?? DateTime.now,
        _delay = delay ?? Future<void>.delayed;

  final ParcelApi api;
  final LocalStore store;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _delay;

  static const List<String> slotOptions = <String>[
    'A-01', 'A-02', 'A-03', 'A-04', 'A-05', 'A-06', 'A-07', 'A-08',
    'B-01', 'B-02', 'B-03', 'B-04', 'B-05', 'B-06', 'B-07', 'B-08',
    'C-01', 'C-02', 'C-03', 'C-04', 'C-05', 'C-06', 'C-07', 'C-08',
    'D-01', 'D-02', 'D-03', 'D-04', 'D-05', 'D-06', 'D-07', 'D-08',
    'E-01', 'E-02', 'E-03', 'E-04', 'E-05', 'E-06', 'E-07', 'E-08',
    'F-01', 'F-02', 'F-03', 'F-04', 'F-05', 'F-06', 'F-07', 'F-08',
    'G-01', 'G-02', 'G-03', 'G-04', 'G-05', 'G-06', 'G-07', 'G-08',
    'H-01', 'H-02', 'H-03', 'H-04', 'H-05', 'H-06', 'H-07', 'H-08',
  ];

  final List<Parcel> items = <Parcel>[];
  String query = '';
  String stateFilter = 'shelved';
  String? nextCursor;
  bool loading = false;
  bool loadingMore = false;
  String? error;
  String? scanValue;
  String? selectedSlot;
  String? notice;
  String? noticeKind;

  int _generation = 0;
  String? _token;
  DateTime? _expiry;
  Future<void>? _refreshing;
  bool _started = false;
  bool _disposed = false;
  final Random _random = Random();

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  String _newKey() {
    return 'k-' + _now().microsecondsSinceEpoch.toString() + '-' + _random.nextInt(1 << 30).toString();
  }

  String _intakeKey(String waybill) => 'pending:intake:' + waybill;
  String _pickupKey(String parcelId) => 'pending:pickup:' + parcelId;
  String _cacheKey(String state, String q) => 'cache:list:' + state + '|' + q;

  static bool _visible(Parcel p) {
    return p.state != 'returned' && p.state != 'transferred';
  }

  Future<void> start() async {
    if (_started) return;
    _started = true;
    final String? raw = await store.read('session');
    if (raw != null) {
      try {
        final Map<String, dynamic> m = jsonDecode(raw) as Map<String, dynamic>;
        _token = m['access_token'] as String?;
        _expiry = DateTime.tryParse((m['expires_at'] as String?) ?? '');
      } catch (_) {
        _token = null;
        _expiry = null;
      }
    }
    await _restoreDraft();
    await Future.wait<void>(<Future<void>>[applyQuery(), _reconcilePending()]);
  }

  Future<void> _restoreDraft() async {
    final String? raw = await store.read('draft:scan');
    if (raw == null) return;
    try {
      final Map<String, dynamic> m = jsonDecode(raw) as Map<String, dynamic>;
      scanValue = m['waybill'] as String?;
      selectedSlot = m['slot'] as String?;
      _notify();
    } catch (_) {
      // Ignore a corrupt draft marker.
    }
  }

  Future<void> _persistDraft() async {
    await store.write(
      'draft:scan',
      jsonEncode(<String, dynamic>{'waybill': scanValue, 'slot': selectedSlot}),
    );
  }

  void onScanChanged(String value) {
    scanValue = value;
    _persistDraft();
  }

  void selectSlot(String? slot) {
    selectedSlot = slot;
    _persistDraft();
    _notify();
  }

  Future<void> _refresh({bool force = false}) async {
    if (!force &&
        _token != null &&
        _expiry != null &&
        _expiry!.difference(_now()) > const Duration(seconds: 30)) {
      return;
    }
    final Future<void>? inflight = _refreshing;
    if (inflight != null) {
      await inflight;
      return;
    }
    final Completer<void> completer = Completer<void>();
    _refreshing = completer.future;
    try {
      final AuthSession s = await api.refresh();
      _token = s.accessToken;
      _expiry = _now().add(Duration(seconds: s.expiresIn));
      await store.write(
        'session',
        jsonEncode(<String, dynamic>{
          'access_token': _token,
          'expires_at': _expiry!.toIso8601String(),
        }),
      );
      completer.complete();
    } catch (e) {
      completer.completeError(e);
      rethrow;
    } finally {
      _refreshing = null;
    }
  }

  Future<void> _ensureToken() async {
    final bool fresh = _token != null &&
        _expiry != null &&
        _expiry!.difference(_now()) > const Duration(seconds: 30);
    if (fresh) return;
    await _refresh(force: true);
  }

  Future<T> _withAuth<T>(Future<T> Function(String token) call) async {
    await _ensureToken();
    try {
      return await call(_token!);
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        _token = null;
        _expiry = null;
        await _refresh(force: true);
        return await call(_token!);
      }
      rethrow;
    }
  }

  Future<_CachedList?> _readCache(String state, String q) async {
    final String? raw = await store.read(_cacheKey(state, q));
    if (raw == null) return null;
    try {
      final Map<String, dynamic> m = jsonDecode(raw) as Map<String, dynamic>;
      return _CachedList(
        etag: m['etag'] as String?,
        items: (m['items'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<String, dynamic>>()
            .map(Parcel.fromJson)
            .toList(),
        nextCursor: m['next_cursor'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCache(String state, String q, ParcelPage page) async {
    if (page.etag == null) return;
    await store.write(
      _cacheKey(state, q),
      jsonEncode(<String, dynamic>{
        'etag': page.etag,
        'items': page.items.map((Parcel p) => p.toJson()).toList(),
        'next_cursor': page.nextCursor,
      }),
    );
  }

  Future<void> applyQuery({String? query, String? state}) async {
    if (query != null) this.query = query.trim();
    if (state != null) stateFilter = state;
    final int gen = ++_generation;
    api.cancelList();
    loading = true;
    error = null;
    _notify();
    try {
      final _CachedList? cached = await _readCache(stateFilter, this.query);
      final ParcelPage page = await _withAuth(
        (String t) => api.list(
          token: t,
          state: stateFilter,
          q: this.query,
          cursor: null,
          etag: cached?.etag,
        ),
      );
      if (gen != _generation) return;
      if (page.notModified) {
        items
          ..clear()
          ..addAll((cached?.items ?? const <Parcel>[]).where(_visible));
        nextCursor = cached?.nextCursor;
      } else {
        items
          ..clear()
          ..addAll(page.items.where(_visible));
        nextCursor = page.nextCursor;
        await _writeCache(stateFilter, this.query, page);
      }
    } on ApiException catch (e) {
      if (gen != _generation) return;
      error = e.message;
    } catch (_) {
      if (gen != _generation) return;
      error = '加载失败';
    } finally {
      if (gen == _generation) {
        loading = false;
        _notify();
      }
    }
  }

  Future<void> loadMore() async {
    if (nextCursor == null || loadingMore) return;
    final int gen = _generation;
    loadingMore = true;
    _notify();
    try {
      final ParcelPage page = await _withAuth(
        (String t) => api.list(
          token: t,
          state: stateFilter,
          q: query,
          cursor: nextCursor,
        ),
      );
      if (gen != _generation) return;
      _merge(page.items);
      nextCursor = page.nextCursor;
    } on ApiException catch (e) {
      if (gen != _generation) return;
      error = e.message;
    } catch (_) {
      if (gen != _generation) return;
      error = '加载失败';
    } finally {
      if (gen == _generation) {
        loadingMore = false;
        _notify();
      }
    }
  }

  void _merge(List<Parcel> incoming) {
    final Set<String> seen = items.map((Parcel p) => p.waybill).toSet();
    for (final Parcel p in incoming) {
      if (!_visible(p)) continue;
      if (seen.contains(p.waybill)) continue;
      seen.add(p.waybill);
      items.add(p);
    }
  }

  bool _matchesQuery(Parcel parcel, String q) {
    if (q.isEmpty) return true;
    final String needle = q.toLowerCase();
    return parcel.waybill.toLowerCase().contains(needle) ||
        (parcel.pickupCode ?? '').contains(needle) ||
        (parcel.slot ?? '').toLowerCase() == needle;
  }

  void _applyParcel(Parcel parcel) {
    final int index = items.indexWhere((Parcel p) => p.waybill == parcel.waybill);
    final bool show = _visible(parcel) &&
        (stateFilter.isEmpty || parcel.state == stateFilter) &&
        _matchesQuery(parcel, query);
    if (show) {
      if (index >= 0) {
        items[index] = parcel;
      } else {
        items.add(parcel);
      }
    } else if (index >= 0) {
      items.removeAt(index);
    }
  }

  void _removeParcel(String waybill) {
    items.removeWhere((Parcel p) => p.waybill == waybill);
  }

  void _setNotice(String kind, String text) {
    noticeKind = kind;
    notice = text;
    _notify();
  }

  Future<void> _finishIntake(PendingOp op, Parcel parcel, {required bool created, required bool mutated}) async {
    await store.remove(_intakeKey(op.waybill));
    if (scanValue == op.waybill) {
      scanValue = null;
      selectedSlot = null;
      await store.remove('draft:scan');
    }
    _applyParcel(parcel);
    final String slotText = parcel.slot ?? '待上架';
    if (!created && !mutated) {
      _setNotice('intake_duplicate', '重复入库：' + parcel.waybill + ' 已在库，返回原记录（' + slotText + '）');
    } else {
      _setNotice('intake_success', '入库成功：' + parcel.waybill + ' → ' + slotText);
    }
  }

  Future<void> _notWritable(PendingOp op) async {
    await store.remove(_intakeKey(op.waybill));
    if (op.parcelId != null) {
      await store.remove(_pickupKey(op.parcelId!));
    }
    await store.remove('draft:scan');
    if (scanValue == op.waybill) {
      scanValue = null;
      selectedSlot = null;
    }
    _removeParcel(op.waybill);
    _setNotice('not_writable', '已退回/转件不可回写：' + op.waybill);
  }

  Future<void> _handleIntakePatchError(PendingOp op, ApiException e, String? currentSlot) async {
    if (e.statusCode == 412) {
      final int? v = (e.body['current_version'] as num?)?.toInt();
      if (v != null) {
        op.baseVersion = v;
        await store.write(_intakeKey(op.waybill), jsonEncode(op.toJson()));
      }
      _setNotice(
        'intake_version_conflict',
        '版本冲突：已更新版本到 v' + (v == null ? '?' : v.toString()) + '，已保留草稿，请重试',
      );
      return;
    }
    if (e.statusCode == 409 && e.code == 'slot_occupied') {
      final dynamic occ = (e.body['error'] as Map<String, dynamic>?)?['occupant'];
      final String occupant = occ is Map ? (occ['waybill']?.toString() ?? '') : '';
      _setNotice(
        'intake_slot_occupied',
        '格口被占用：' + (op.slot ?? currentSlot ?? '') + ' 已被 ' +
            (occupant.isEmpty ? '其他包裹' : occupant) + ' 占用，请换格口',
      );
      return;
    }
    if (e.statusCode == 409 || e.statusCode == 422) {
      await _notWritable(op);
      return;
    }
    _setNotice('intake_failed', '入库失败：' + e.message);
  }

  Future<void> _handleIntakeError(PendingOp op, ApiException e) async {
    if (e.statusCode == 409 && e.code == 'slot_occupied') {
      final dynamic occ = (e.body['error'] as Map<String, dynamic>?)?['occupant'];
      final String occupant = occ is Map ? (occ['waybill']?.toString() ?? '') : '';
      _setNotice(
        'intake_slot_occupied',
        '格口被占用：' + (op.slot ?? '') + ' 已被 ' +
            (occupant.isEmpty ? '其他包裹' : occupant) + ' 占用，请换格口',
      );
      return;
    }
    if (e.statusCode == 409 || e.statusCode == 422) {
      await _notWritable(op);
      return;
    }
    _setNotice('intake_failed', '入库失败：' + e.message);
  }

  Future<void> intake(String rawWaybill, String? slot) async {
    final String waybill = rawWaybill.trim();
    if (waybill.isEmpty) {
      _setNotice('intake_failed', '入库失败：请先扫码输入运单号');
      return;
    }
    scanValue = waybill;
    selectedSlot = slot;
    await _persistDraft();
    final String key = _intakeKey(waybill);
    PendingOp? op;
    final String? existing = await store.read(key);
    if (existing != null) {
      try {
        op = PendingOp.fromJson(jsonDecode(existing) as Map<String, dynamic>);
      } catch (_) {
        op = null;
      }
    }
    if (op == null) {
      op = PendingOp(
        kind: 'intake',
        waybill: waybill,
        slot: slot,
        idempotencyKey: _newKey(),
      );
    } else {
      op.slot = slot;
    }
    await store.write(key, jsonEncode(op.toJson()));
    try {
      final IntakeResult res = await _withAuth(
        (String t) => api.intake(
          waybill: waybill,
          slot: slot,
          idempotencyKey: op!.idempotencyKey,
          token: t,
        ),
      );
      Parcel parcel = res.parcel;
      if (parcel.state == 'returned' || parcel.state == 'transferred') {
        await _notWritable(op);
        return;
      }
      if (parcel.state == 'arrived' && slot != null && parcel.slot == null) {
        final int version = op.baseVersion ?? parcel.version;
        try {
          parcel = await _withAuth(
            (String t) => api.patch(
              id: parcel.id,
              version: version,
              changes: <String, dynamic>{'slot': slot},
              token: t,
            ),
          );
          if (parcel.state == 'returned' || parcel.state == 'transferred') {
            await _notWritable(op);
            return;
          }
          await _finishIntake(op, parcel, created: res.created, mutated: true);
        } on ApiException catch (e) {
          await _handleIntakePatchError(op, e, parcel.slot);
        }
        return;
      }
      await _finishIntake(op, parcel, created: res.created, mutated: false);
    } on ApiException catch (e) {
      await _handleIntakeError(op, e);
    } on TimeoutException {
      _setNotice('intake_unknown', '入库结果未知：' + waybill + '，已保留待提交记录与幂等键');
      await _reconcileIntake(op);
    } catch (_) {
      _setNotice('intake_unknown', '网络异常：' + waybill + '，已保留待提交记录与幂等键');
    }
  }

  Future<void> _reconcilePending() async {
    final List<String> keys = await store.keys('pending:');
    for (final String key in keys) {
      final String? raw = await store.read(key);
      if (raw == null) continue;
      PendingOp op;
      try {
        op = PendingOp.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        await store.remove(key);
        continue;
      }
      try {
        if (op.kind == 'intake') {
          await _reconcileIntake(op);
        } else {
          await _reconcilePickup(op);
        }
      } catch (_) {
        // Keep the pending record when the outcome is still unknown.
      }
    }
  }

  Future<void> _reconcileIntake(PendingOp op) async {
    final ParcelPage page = await _withAuth(
      (String t) => api.list(token: t, state: '', q: op.waybill),
    );
    Parcel? found;
    for (final Parcel p in page.items) {
      if (p.waybill == op.waybill) {
        found = p;
        break;
      }
    }
    if (found == null) {
      final IntakeResult res = await _withAuth(
        (String t) => api.intake(
          waybill: op.waybill,
          slot: op.slot,
          idempotencyKey: op.idempotencyKey,
          token: t,
        ),
      );
      Parcel parcel = res.parcel;
      if (parcel.state == 'returned' || parcel.state == 'transferred') {
        await _notWritable(op);
        return;
      }
      bool mutated = false;
      if (parcel.state == 'arrived' && op.slot != null && parcel.slot == null) {
        final int version = op.baseVersion ?? parcel.version;
        try {
          parcel = await _withAuth(
            (String t) => api.patch(
              id: parcel.id,
              version: version,
              changes: <String, dynamic>{'slot': op.slot},
              token: t,
            ),
          );
          mutated = true;
        } on ApiException catch (e) {
          await _handleIntakePatchError(op, e, parcel.slot);
          return;
        }
      }
      await _finishIntake(op, parcel, created: res.created, mutated: mutated);
      return;
    }
    if (found.state == 'returned' || found.state == 'transferred') {
      await _notWritable(op);
      return;
    }
    if (found.state == 'arrived' && op.slot != null && found.slot == null) {
      final Parcel current = found;
      try {
        final Parcel updated = await _withAuth(
          (String t) => api.patch(
            id: current.id,
            version: current.version,
            changes: <String, dynamic>{'slot': op.slot},
            token: t,
          ),
        );
        await _finishIntake(op, updated, created: false, mutated: true);
      } on ApiException catch (e) {
        await _handleIntakePatchError(op, e, current.slot);
      }
      return;
    }
    await _finishIntake(op, found, created: false, mutated: false);
  }

  Future<Parcel?> fetchDetail(String id) async {
    try {
      final Parcel p = await _withAuth((String t) => api.detail(id: id, token: t));
      _applyParcel(p);
      _notify();
      return p;
    } on ApiException catch (e) {
      _setNotice('detail_failed', '详情加载失败：' + e.message);
      return null;
    } catch (_) {
      _setNotice('detail_failed', '详情加载失败');
      return null;
    }
  }

  Future<void> pickup(Parcel parcel, String code) async {
    final String trimmed = code.trim();
    if (trimmed.isEmpty || parcel.pickupCode == null || trimmed != parcel.pickupCode) {
      _setNotice('pickup_invalid_code', '取件失败：取件码不符');
      return;
    }
    final String key = _pickupKey(parcel.id);
    PendingOp? op;
    final String? raw = await store.read(key);
    if (raw != null) {
      try {
        op = PendingOp.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        op = null;
      }
    }
    if (op == null) {
      op = PendingOp(
        kind: 'pickup',
        waybill: parcel.waybill,
        parcelId: parcel.id,
        pickupCode: trimmed,
        idempotencyKey: _newKey(),
      );
    }
    op.pickupCode = trimmed;
    await store.write(key, jsonEncode(op.toJson()));
    await _sendPickup(op, attempts: 0);
  }

  Future<void> _sendPickup(PendingOp op, {int attempts = 0}) async {
    try {
      final Parcel p = await _withAuth(
        (String t) => api.pickup(
          id: op.parcelId!,
          pickupCode: op.pickupCode!,
          idempotencyKey: op.idempotencyKey,
          token: t,
        ),
      );
      await _finishPickup(op, p);
    } on ApiException catch (e) {
      if (e.statusCode == 429) {
        final int wait = e.retryAfterSeconds ?? 1;
        if (attempts < 3) {
          _setNotice('pickup_retry', '网络繁忙：按 Retry-After 等待后重试（沿用同一幂等键）');
          await _delay(Duration(seconds: wait));
          await _sendPickup(op, attempts: attempts + 1);
          return;
        }
        _setNotice('pickup_unknown', '取件结果未知：' + op.waybill + '，已保留幂等键');
        return;
      }
      if (e.statusCode == 409 && e.code == 'already_picked') {
        await store.remove(_pickupKey(op.parcelId!));
        _removeParcel(op.waybill);
        _setNotice('pickup_already_picked', '已被取件：' + op.waybill + '，未核销成功');
        return;
      }
      if (e.statusCode == 409) {
        await store.remove(_pickupKey(op.parcelId!));
        _removeParcel(op.waybill);
        _setNotice('pickup_failed', '取件失败：' + op.waybill + ' 当前状态不可取件');
        return;
      }
      if (e.statusCode == 422) {
        await store.remove(_pickupKey(op.parcelId!));
        _setNotice('pickup_failed', '取件失败：取件码不符');
        return;
      }
      if (e.statusCode == 404) {
        await store.remove(_pickupKey(op.parcelId!));
        _removeParcel(op.waybill);
        _setNotice('pickup_failed', '取件失败：包裹不存在');
        return;
      }
      if (e.statusCode >= 500) {
        _setNotice('pickup_unknown', '取件结果未知：' + op.waybill + '，已保留幂等键');
        await _reconcilePickup(op);
        return;
      }
      _setNotice('pickup_failed', '取件失败：' + e.message);
    } on TimeoutException {
      _setNotice('pickup_unknown', '取件结果未知：' + op.waybill + '，已保留幂等键');
      await _reconcilePickup(op);
    } catch (_) {
      _setNotice('pickup_unknown', '取件结果未知：' + op.waybill + '，已保留幂等键');
    }
  }

  Future<void> _finishPickup(PendingOp op, Parcel parcel) async {
    await store.remove(_pickupKey(op.parcelId!));
    _removeParcel(op.waybill);
    _setNotice('pickup_success', '取件成功：' + op.waybill);
  }

  Future<void> _reconcilePickup(PendingOp op) async {
    try {
      final Parcel p = await _withAuth((String t) => api.detail(id: op.parcelId!, token: t));
      if (p.state == 'picked') {
        await store.remove(_pickupKey(op.parcelId!));
        _removeParcel(op.waybill);
        _setNotice('pickup_success', '取件成功：' + op.waybill + '（已续提）');
        return;
      }
      if (p.state == 'returned' || p.state == 'transferred') {
        await store.remove(_pickupKey(op.parcelId!));
        _removeParcel(op.waybill);
        _setNotice('not_writable', '已退回/转件不可取件：' + op.waybill);
        return;
      }
      if (p.state == 'shelved') {
        try {
          final Parcel done = await _withAuth(
            (String t) => api.pickup(
              id: op.parcelId!,
              pickupCode: op.pickupCode!,
              idempotencyKey: op.idempotencyKey,
              token: t,
            ),
          );
          await _finishPickup(op, done);
          return;
        } on ApiException catch (e) {
          if (e.statusCode == 409 && e.code == 'already_picked') {
            await store.remove(_pickupKey(op.parcelId!));
            _removeParcel(op.waybill);
            _setNotice('pickup_already_picked', '已被取件：' + op.waybill + '，未核销成功');
            return;
          }
          _setNotice('pickup_unknown', '取件结果未知：' + op.waybill + '，已保留幂等键');
        }
      }
    } on ApiException catch (_) {
      _setNotice('pickup_unknown', '取件结果未知：' + op.waybill + '，已保留幂等键');
    } catch (_) {
      _setNotice('pickup_unknown', '取件结果未知：' + op.waybill + '，已保留幂等键');
    }
  }
}