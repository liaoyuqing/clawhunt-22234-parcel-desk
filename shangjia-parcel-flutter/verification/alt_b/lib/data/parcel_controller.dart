import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'local_store.dart';
import 'models.dart';

const Object _sentinel = Object();

/// Alternate correct implementation (alt_b).
///
/// Differences from the reference solution:
/// - state is an immutable snapshot published through a ValueNotifier,
///   wrapped in a Listenable so widgets keep the same surface;
/// - pending operations and drafts live in single JSON documents;
/// - list cache is one JSON document keyed by filter;
/// - token refresh shares a Future instead of a Completer.
class ParcelDeskState {
  const ParcelDeskState({
    this.items = const <Parcel>[],
    this.query = '',
    this.stateFilter = 'shelved',
    this.nextCursor,
    this.loading = false,
    this.loadingMore = false,
    this.error,
    this.scanValue,
    this.selectedSlot,
    this.notice,
    this.noticeKind,
  });

  final List<Parcel> items;
  final String query;
  final String stateFilter;
  final String? nextCursor;
  final bool loading;
  final bool loadingMore;
  final String? error;
  final String? scanValue;
  final String? selectedSlot;
  final String? notice;
  final String? noticeKind;

  ParcelDeskState copyWith({
    List<Parcel>? items,
    String? query,
    String? stateFilter,
    Object? nextCursor = _sentinel,
    bool? loading,
    bool? loadingMore,
    String? error,
    String? scanValue,
    String? selectedSlot,
    String? notice,
    String? noticeKind,
    Set<String> clear = const <String>{},
  }) {
    return ParcelDeskState(
      items: items ?? this.items,
      query: query ?? this.query,
      stateFilter: stateFilter ?? this.stateFilter,
      nextCursor: clear.contains('nextCursor') ? null : (identical(nextCursor, _sentinel) ? this.nextCursor : nextCursor as String?),
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      error: clear.contains('error') ? null : (error ?? this.error),
      scanValue: clear.contains('scanValue') ? null : (scanValue ?? this.scanValue),
      selectedSlot: clear.contains('selectedSlot') ? null : (selectedSlot ?? this.selectedSlot),
      notice: clear.contains('notice') ? null : (notice ?? this.notice),
      noticeKind: clear.contains('noticeKind') ? null : (noticeKind ?? this.noticeKind),
    );
  }
}

class ParcelController implements Listenable {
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

  final ValueNotifier<ParcelDeskState> _notifier = ValueNotifier<ParcelDeskState>(const ParcelDeskState());
  ParcelDeskState get state => _notifier.value;
  List<Parcel> get items => state.items;
  String get query => state.query;
  String get stateFilter => state.stateFilter;
  String? get nextCursor => state.nextCursor;
  bool get loading => state.loading;
  bool get loadingMore => state.loadingMore;
  String? get error => state.error;
  String? get scanValue => state.scanValue;
  String? get selectedSlot => state.selectedSlot;
  String? get notice => state.notice;
  String? get noticeKind => state.noticeKind;

  @override
  void addListener(VoidCallback listener) => _notifier.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _notifier.removeListener(listener);

  void dispose() {
    _notifier.dispose();
  }

  int _generation = 0;
  String? _token;
  DateTime? _expiry;
  Future<void>? _refreshTask;
  bool _started = false;
  final Random _random = Random();
  Map<String, PendingOp> _pending = <String, PendingOp>{};
  Map<String, dynamic> _cacheDoc = <String, dynamic>{};

  void _set(ParcelDeskState next) {
    _notifier.value = next;
  }

  String _newKey() => 'alt-' + _now().microsecondsSinceEpoch.toString() + '-' + _random.nextInt(1 << 30).toString();
  String _intakeKey(String waybill) => 'intake:' + waybill;
  String _pickupKey(String parcelId) => 'pickup:' + parcelId;
  String _filterKey(String state, String q) => state + '|' + q;
  static bool _visible(Parcel p) => p.state != 'returned' && p.state != 'transferred';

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
    final String? draftRaw = await store.read('alt:draft');
    if (draftRaw != null) {
      try {
        final Map<String, dynamic> m = jsonDecode(draftRaw) as Map<String, dynamic>;
        _set(state.copyWith(scanValue: m['waybill'] as String?, selectedSlot: m['slot'] as String?));
      } catch (_) {
        // Ignore corrupt draft.
      }
    }
    final String? pendingRaw = await store.read('alt:pending');
    if (pendingRaw != null) {
      try {
        final Map<String, dynamic> m = jsonDecode(pendingRaw) as Map<String, dynamic>;
        _pending = <String, PendingOp>{};
        m.forEach((String k, dynamic v) {
          _pending[k] = PendingOp.fromJson(v as Map<String, dynamic>);
        });
      } catch (_) {
        _pending = <String, PendingOp>{};
      }
    }
    final String? cacheRaw = await store.read('alt:cache');
    if (cacheRaw != null) {
      try {
        _cacheDoc = jsonDecode(cacheRaw) as Map<String, dynamic>;
      } catch (_) {
        _cacheDoc = <String, dynamic>{};
      }
    }
    await Future.wait<void>(<Future<void>>[applyQuery(), _reconcilePending()]);
  }

  Future<void> _savePending() async {
    final Map<String, dynamic> out = <String, dynamic>{};
    _pending.forEach((String k, PendingOp v) => out[k] = v.toJson());
    await store.write('alt:pending', jsonEncode(out));
  }

  Future<void> _saveDraft() async {
    await store.write(
      'alt:draft',
      jsonEncode(<String, dynamic>{'waybill': state.scanValue, 'slot': state.selectedSlot}),
    );
  }

  void onScanChanged(String value) {
    _set(state.copyWith(scanValue: value));
    _saveDraft();
  }

  void selectSlot(String? slot) {
    _set(state.copyWith(selectedSlot: slot, clear: slot == null ? <String>{'selectedSlot'} : <String>{}));
    _saveDraft();
  }

  Future<void> _doRefresh() async {
    final AuthSession s = await api.refresh();
    _token = s.accessToken;
    _expiry = _now().add(Duration(seconds: s.expiresIn));
    await store.write(
      'session',
      jsonEncode(<String, dynamic>{'access_token': _token, 'expires_at': _expiry!.toIso8601String()}),
    );
  }

  Future<void> _refreshIfNeeded({bool force = false}) async {
    if (!force &&
        _token != null &&
        _expiry != null &&
        _expiry!.difference(_now()) > const Duration(seconds: 30)) {
      return;
    }
    final Future<void>? running = _refreshTask;
    if (running != null) {
      await running;
      return;
    }
    final Future<void> task = _doRefresh();
    _refreshTask = task;
    try {
      await task;
    } finally {
      if (identical(_refreshTask, task)) _refreshTask = null;
    }
  }

  Future<T> _withAuth<T>(Future<T> Function(String token) call) async {
    await _refreshIfNeeded();
    try {
      return await call(_token!);
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        _token = null;
        _expiry = null;
        await _refreshIfNeeded(force: true);
        return await call(_token!);
      }
      rethrow;
    }
  }

  Future<void> _saveCacheDoc() async {
    await store.write('alt:cache', jsonEncode(_cacheDoc));
  }

  Future<void> applyQuery({String? query, String? state}) async {
    final String nextQuery = query == null ? this.query : query.trim();
    final String nextState = state ?? stateFilter;
    final int gen = ++_generation;
    api.cancelList();
    _set(this.state.copyWith(query: nextQuery, stateFilter: nextState, loading: true, error: null, clear: <String>{'error'}));
    try {
      final dynamic entry = _cacheDoc[_filterKey(nextState, nextQuery)];
      String? etag;
      List<Parcel> cachedItems = <Parcel>[];
      String? cachedCursor;
      if (entry is Map<String, dynamic>) {
        etag = entry['etag'] as String?;
        cachedItems = (entry['items'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<String, dynamic>>()
            .map(Parcel.fromJson)
            .toList();
        cachedCursor = entry['next'] as String?;
      }
      final ParcelPage page = await _withAuth(
        (String t) => api.list(token: t, state: nextState, q: nextQuery, cursor: null, etag: etag),
      );
      if (gen != _generation) return;
      if (page.notModified) {
        _set(this.state.copyWith(items: cachedItems.where(_visible).toList(), nextCursor: cachedCursor, loading: false));
      } else {
        _set(this.state.copyWith(items: page.items.where(_visible).toList(), nextCursor: page.nextCursor, loading: false));
        if (page.etag != null) {
          _cacheDoc[_filterKey(nextState, nextQuery)] = <String, dynamic>{
            'etag': page.etag,
            'items': page.items.map((Parcel p) => p.toJson()).toList(),
            'next': page.nextCursor,
          };
          await _saveCacheDoc();
        }
      }
    } on ApiException catch (e) {
      if (gen != _generation) return;
      _set(this.state.copyWith(loading: false, error: e.message));
    } catch (_) {
      if (gen != _generation) return;
      _set(this.state.copyWith(loading: false, error: '加载失败'));
    }
  }


  Future<void> loadMore() async {
    if (nextCursor == null || loadingMore) return;
    final int gen = _generation;
    _set(state.copyWith(loadingMore: true));
    try {
      final ParcelPage page = await _withAuth(
        (String t) => api.list(token: t, state: stateFilter, q: query, cursor: nextCursor),
      );
      if (gen != _generation) return;
      final LinkedHashMap<String, Parcel> merged = LinkedHashMap<String, Parcel>();
      for (final Parcel p in items) {
        merged[p.waybill] = p;
      }
      for (final Parcel p in page.items) {
        if (!_visible(p)) continue;
        merged.putIfAbsent(p.waybill, () => p);
      }
      _set(state.copyWith(items: merged.values.toList(), nextCursor: page.nextCursor, loadingMore: false));
    } on ApiException catch (e) {
      if (gen != _generation) return;
      _set(state.copyWith(loadingMore: false, error: e.message));
    } catch (_) {
      if (gen != _generation) return;
      _set(state.copyWith(loadingMore: false, error: '加载失败'));
    }
  }

  void _applyParcel(Parcel parcel) {
    final List<Parcel> next = List<Parcel>.from(items);
    final int index = next.indexWhere((Parcel p) => p.waybill == parcel.waybill);
    final bool show = _visible(parcel) &&
        (stateFilter.isEmpty || parcel.state == stateFilter) &&
        _matchesQuery(parcel, query);
    if (show) {
      if (index >= 0) {
        next[index] = parcel;
      } else {
        next.add(parcel);
      }
    } else if (index >= 0) {
      next.removeAt(index);
    }
    _set(state.copyWith(items: next));
  }

  bool _matchesQuery(Parcel parcel, String q) {
    if (q.isEmpty) return true;
    final String needle = q.toLowerCase();
    return parcel.waybill.toLowerCase().contains(needle) ||
        (parcel.pickupCode ?? '').contains(needle) ||
        (parcel.slot ?? '').toLowerCase() == needle;
  }

  void _removeParcel(String waybill) {
    final List<Parcel> next = items.where((Parcel p) => p.waybill != waybill).toList();
    _set(state.copyWith(items: next));
  }

  void _notice(String kind, String text) {
    _set(state.copyWith(noticeKind: kind, notice: text));
  }

  Future<void> _finishIntake(PendingOp op, Parcel parcel, {required bool created, required bool mutated}) async {
    _pending.remove(_intakeKey(op.waybill));
    await _savePending();
    final Set<String> clear = <String>{};
    if (state.scanValue == op.waybill) {
      clear.addAll(<String>{'scanValue', 'selectedSlot'});
      await store.remove('alt:draft');
    }
    _set(state.copyWith(clear: clear));
    _applyParcel(parcel);
    final String slotText = parcel.slot ?? '待上架';
    if (!created && !mutated) {
      _notice('intake_duplicate', '重复入库：' + parcel.waybill + ' 已在库，返回原记录（' + slotText + '）');
    } else {
      _notice('intake_success', '入库成功：' + parcel.waybill + ' → ' + slotText);
    }
  }

  Future<void> _notWritable(PendingOp op) async {
    _pending.remove(_intakeKey(op.waybill));
    if (op.parcelId != null) _pending.remove(_pickupKey(op.parcelId!));
    await _savePending();
    await store.remove('alt:draft');
    _removeParcel(op.waybill);
    _notice('not_writable', '已退回/转件不可回写：' + op.waybill);
    if (state.scanValue == op.waybill) {
      _set(state.copyWith(clear: <String>{'scanValue', 'selectedSlot'}));
    }
  }

  Future<void> _patchError(PendingOp op, ApiException e, String? currentSlot) async {
    if (e.statusCode == 412) {
      final int? v = (e.body['current_version'] as num?)?.toInt();
      if (v != null) {
        op.baseVersion = v;
        _pending[_intakeKey(op.waybill)] = op;
        await _savePending();
      }
      _notice('intake_version_conflict', '版本冲突：已更新版本到 v' + (v == null ? '?' : v.toString()) + '，已保留草稿，请重试');
      return;
    }
    if (e.statusCode == 409 && e.code == 'slot_occupied') {
      final dynamic occ = (e.body['error'] as Map<String, dynamic>?)?['occupant'];
      final String occupant = occ is Map ? (occ['waybill']?.toString() ?? '') : '';
      _notice('intake_slot_occupied', '格口被占用：' + (op.slot ?? currentSlot ?? '') + ' 已被 ' + (occupant.isEmpty ? '其他包裹' : occupant) + ' 占用，请换格口');
      return;
    }
    if (e.statusCode == 409 || e.statusCode == 422) {
      await _notWritable(op);
      return;
    }
    _notice('intake_failed', '入库失败：' + e.message);
  }

  Future<void> intake(String rawWaybill, String? slot) async {
    final String waybill = rawWaybill.trim();
    if (waybill.isEmpty) {
      _notice('intake_failed', '入库失败：请先扫码输入运单号');
      return;
    }
    _set(state.copyWith(scanValue: waybill, selectedSlot: slot));
    await _saveDraft();
    final String key = _intakeKey(waybill);
    PendingOp op = _pending[key] ?? PendingOp(kind: 'intake', waybill: waybill, slot: slot, idempotencyKey: _newKey());
    op.slot = slot;
    _pending[key] = op;
    await _savePending();
    try {
      final IntakeResult res = await _withAuth(
        (String t) => api.intake(waybill: waybill, slot: slot, idempotencyKey: op.idempotencyKey, token: t),
      );
      Parcel parcel = res.parcel;
      if (parcel.state == 'returned' || parcel.state == 'transferred') {
        await _notWritable(op);
        return;
      }
      if (parcel.state == 'arrived' && slot != null && parcel.slot == null) {
        final Parcel snapshot = parcel;
        final int version = op.baseVersion ?? snapshot.version;
        try {
          parcel = await _withAuth(
            (String t) => api.patch(id: snapshot.id, version: version, changes: <String, dynamic>{'slot': slot}, token: t),
          );
          if (parcel.state == 'returned' || parcel.state == 'transferred') {
            await _notWritable(op);
            return;
          }
          await _finishIntake(op, parcel, created: res.created, mutated: true);
        } on ApiException catch (e) {
          await _patchError(op, e, snapshot.slot);
        }
        return;
      }
      await _finishIntake(op, parcel, created: res.created, mutated: false);
    } on ApiException catch (e) {
      if (e.statusCode == 409 && e.code == 'slot_occupied') {
        final dynamic occ = (e.body['error'] as Map<String, dynamic>?)?['occupant'];
        final String occupant = occ is Map ? (occ['waybill']?.toString() ?? '') : '';
        _notice('intake_slot_occupied', '格口被占用：' + (slot ?? '') + ' 已被 ' + (occupant.isEmpty ? '其他包裹' : occupant) + ' 占用，请换格口');
      } else if (e.statusCode == 409 || e.statusCode == 422) {
        await _notWritable(op);
      } else {
        _notice('intake_failed', '入库失败：' + e.message);
      }
    } on TimeoutException {
      _notice('intake_unknown', '入库结果未知：' + waybill + '，已保留待提交记录与幂等键');
      await _reconcileIntake(op);
    } catch (_) {
      _notice('intake_unknown', '网络异常：' + waybill + '，已保留待提交记录与幂等键');
    }
  }

  Future<void> _reconcilePending() async {
    final List<PendingOp> ops = _pending.values.toList();
    for (final PendingOp op in ops) {
      try {
        if (op.kind == 'intake') {
          await _reconcileIntake(op);
        } else {
          await _reconcilePickup(op);
        }
      } catch (_) {
        // Keep the pending record while the outcome is unknown.
      }
    }
  }

  Future<void> _reconcileIntake(PendingOp op) async {
    final ParcelPage page = await _withAuth((String t) => api.list(token: t, state: '', q: op.waybill));
    Parcel? found;
    for (final Parcel p in page.items) {
      if (p.waybill == op.waybill) {
        found = p;
        break;
      }
    }
    if (found == null) {
      final IntakeResult res = await _withAuth(
        (String t) => api.intake(waybill: op.waybill, slot: op.slot, idempotencyKey: op.idempotencyKey, token: t),
      );
      Parcel parcel = res.parcel;
      if (parcel.state == 'returned' || parcel.state == 'transferred') {
        await _notWritable(op);
        return;
      }
      bool mutated = false;
      if (parcel.state == 'arrived' && op.slot != null && parcel.slot == null) {
        final Parcel snapshot = parcel;
        final int version = op.baseVersion ?? snapshot.version;
        try {
          parcel = await _withAuth(
            (String t) => api.patch(id: snapshot.id, version: version, changes: <String, dynamic>{'slot': op.slot}, token: t),
          );
          mutated = true;
        } on ApiException catch (e) {
          await _patchError(op, e, snapshot.slot);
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
      final Parcel snapshot = found;
      try {
        final Parcel updated = await _withAuth(
          (String t) => api.patch(id: snapshot.id, version: snapshot.version, changes: <String, dynamic>{'slot': op.slot}, token: t),
        );
        await _finishIntake(op, updated, created: false, mutated: true);
      } on ApiException catch (e) {
        await _patchError(op, e, snapshot.slot);
      }
      return;
    }
    await _finishIntake(op, found, created: false, mutated: false);
  }

  Future<Parcel?> fetchDetail(String id) async {
    try {
      final Parcel p = await _withAuth((String t) => api.detail(id: id, token: t));
      _applyParcel(p);
      return p;
    } on ApiException catch (e) {
      _notice('detail_failed', '详情加载失败：' + e.message);
      return null;
    } catch (_) {
      _notice('detail_failed', '详情加载失败');
      return null;
    }
  }

  Future<void> pickup(Parcel parcel, String code) async {
    final String trimmed = code.trim();
    if (trimmed.isEmpty || parcel.pickupCode == null || trimmed != parcel.pickupCode) {
      _notice('pickup_invalid_code', '取件失败：取件码不符');
      return;
    }
    final String key = _pickupKey(parcel.id);
    PendingOp op = _pending[key] ??
        PendingOp(kind: 'pickup', waybill: parcel.waybill, parcelId: parcel.id, pickupCode: trimmed, idempotencyKey: _newKey());
    op.pickupCode = trimmed;
    _pending[key] = op;
    await _savePending();
    await _sendPickup(op, attempts: 0);
  }

  Future<void> _sendPickup(PendingOp op, {int attempts = 0}) async {
    try {
      final Parcel p = await _withAuth(
        (String t) => api.pickup(id: op.parcelId!, pickupCode: op.pickupCode!, idempotencyKey: op.idempotencyKey, token: t),
      );
      await _finishPickup(op, p);
    } on ApiException catch (e) {
      if (e.statusCode == 429) {
        final int wait = e.retryAfterSeconds ?? 1;
        if (attempts < 3) {
          _notice('pickup_retry', '网络繁忙：按 Retry-After 等待后重试（沿用同一幂等键）');
          await _delay(Duration(seconds: wait));
          await _sendPickup(op, attempts: attempts + 1);
          return;
        }
        _notice('pickup_unknown', '取件结果未知：' + op.waybill + '，已保留幂等键');
        return;
      }
      if (e.statusCode == 409 && e.code == 'already_picked') {
        _pending.remove(_pickupKey(op.parcelId!));
        await _savePending();
        _removeParcel(op.waybill);
        _notice('pickup_already_picked', '已被取件：' + op.waybill + '，未核销成功');
        return;
      }
      if (e.statusCode == 409) {
        _pending.remove(_pickupKey(op.parcelId!));
        await _savePending();
        _removeParcel(op.waybill);
        _notice('pickup_failed', '取件失败：' + op.waybill + ' 当前状态不可取件');
        return;
      }
      if (e.statusCode == 422) {
        _pending.remove(_pickupKey(op.parcelId!));
        await _savePending();
        _notice('pickup_failed', '取件失败：取件码不符');
        return;
      }
      if (e.statusCode == 404) {
        _pending.remove(_pickupKey(op.parcelId!));
        await _savePending();
        _removeParcel(op.waybill);
        _notice('pickup_failed', '取件失败：包裹不存在');
        return;
      }
      if (e.statusCode >= 500) {
        _notice('pickup_unknown', '取件结果未知：' + op.waybill + '，已保留幂等键');
        await _reconcilePickup(op);
        return;
      }
      _notice('pickup_failed', '取件失败：' + e.message);
    } on TimeoutException {
      _notice('pickup_unknown', '取件结果未知：' + op.waybill + '，已保留幂等键');
      await _reconcilePickup(op);
    } catch (_) {
      _notice('pickup_unknown', '取件结果未知：' + op.waybill + '，已保留幂等键');
    }
  }

  Future<void> _finishPickup(PendingOp op, Parcel parcel) async {
    _pending.remove(_pickupKey(op.parcelId!));
    await _savePending();
    _removeParcel(op.waybill);
    _notice('pickup_success', '取件成功：' + op.waybill);
  }

  Future<void> _reconcilePickup(PendingOp op) async {
    try {
      final Parcel p = await _withAuth((String t) => api.detail(id: op.parcelId!, token: t));
      if (p.state == 'picked') {
        _pending.remove(_pickupKey(op.parcelId!));
        await _savePending();
        _removeParcel(op.waybill);
        _notice('pickup_success', '取件成功：' + op.waybill + '（已续提）');
        return;
      }
      if (p.state == 'returned' || p.state == 'transferred') {
        _pending.remove(_pickupKey(op.parcelId!));
        await _savePending();
        _removeParcel(op.waybill);
        _notice('not_writable', '已退回/转件不可取件：' + op.waybill);
        return;
      }
      if (p.state == 'shelved') {
        try {
          final Parcel done = await _withAuth(
            (String t) => api.pickup(id: op.parcelId!, pickupCode: op.pickupCode!, idempotencyKey: op.idempotencyKey, token: t),
          );
          await _finishPickup(op, done);
          return;
        } on ApiException catch (e) {
          if (e.statusCode == 409 && e.code == 'already_picked') {
            _pending.remove(_pickupKey(op.parcelId!));
            await _savePending();
            _removeParcel(op.waybill);
            _notice('pickup_already_picked', '已被取件：' + op.waybill + '，未核销成功');
            return;
          }
          _notice('pickup_unknown', '取件结果未知：' + op.waybill + '，已保留幂等键');
        }
      }
    } on ApiException catch (_) {
      _notice('pickup_unknown', '取件结果未知：' + op.waybill + '，已保留幂等键');
    } catch (_) {
      _notice('pickup_unknown', '取件结果未知：' + op.waybill + '，已保留幂等键');
    }
  }
}