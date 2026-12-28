import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'local_store.dart';
import 'models.dart';

/// Initial workspace controller: an in-memory demo only.
///
/// Known gaps (the task): search filters only the current in-memory page,
/// scanning the same waybill twice creates two records, pickup only removes
/// the local row, and nothing survives closing the page or switching shifts.
class ParcelController extends ChangeNotifier {
  ParcelController({
    required this.api,
    required this.store,
    DateTime Function()? now,
    Future<void> Function(Duration)? delay,
  });

  final ParcelApi api;
  final LocalStore store;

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

  final List<Parcel> _all = <Parcel>[];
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

  bool _started = false;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    _all.addAll(const <Parcel>[
      Parcel(id: 'D-0001', waybill: 'NH1322101001', state: 'shelved', slot: 'A-01', pickupCode: '135790', version: 1, station: 'NH01'),
      Parcel(id: 'D-0002', waybill: 'NH1322101002', state: 'arrived', slot: null, pickupCode: '246801', version: 1, station: 'NH01'),
      Parcel(id: 'D-0003', waybill: 'NH1322101003', state: 'shelved', slot: 'A-02', pickupCode: '112233', version: 1, station: 'NH01'),
      Parcel(id: 'D-0004', waybill: 'NH1322101004', state: 'shelved', slot: 'A-03', pickupCode: '445566', version: 1, station: 'NH01'),
    ]);
    await applyQuery();
  }

  Future<void> applyQuery({String? query, String? state}) async {
    if (query != null) this.query = query.trim();
    if (state != null) stateFilter = state;
    loading = true;
    error = null;
    notifyListeners();
    final String needle = this.query.toLowerCase();
    items
      ..clear()
      ..addAll(_all.where((Parcel p) =>
          p.state == stateFilter &&
          (needle.isEmpty ||
              p.waybill.toLowerCase().contains(needle) ||
              (p.slot ?? '').toLowerCase() == needle)));
    nextCursor = null; // demo: no cursor pagination yet
    loading = false;
    notifyListeners();
  }

  Future<void> loadMore() async {
    // demo: has no next page to load
  }

  void onScanChanged(String value) {
    scanValue = value;
  }

  void selectSlot(String? slot) {
    selectedSlot = slot;
    notifyListeners();
  }

  Future<void> intake(String rawWaybill, String? slot) async {
    final String waybill = rawWaybill.trim();
    if (waybill.isEmpty) {
      _setNotice('intake_failed', '入库失败：请先扫码输入运单号');
      return;
    }
    // demo: duplicate waybills and occupied slots are not checked.
    _all.add(Parcel(
      id: 'D-' + (_all.length + 1).toString(),
      waybill: waybill,
      state: slot == null ? 'arrived' : 'shelved',
      slot: slot,
      pickupCode: '000000',
      version: 1,
      station: 'NH01',
    ));
    scanValue = null;
    selectedSlot = null;
    _setNotice('intake_success', '入库成功：' + waybill + ' → ' + (slot ?? '待上架'));
    await applyQuery();
  }

  Future<void> pickup(Parcel parcel, String code) async {
    // demo: deletes the local row only; no idempotency, retry or server check.
    _all.removeWhere((Parcel p) => p.id == parcel.id);
    _setNotice('pickup_success', '取件成功：' + parcel.waybill);
    await applyQuery();
  }

  Future<Parcel?> fetchDetail(String id) async {
    for (final Parcel p in _all) {
      if (p.id == id) return p;
    }
    return null;
  }

  void _setNotice(String kind, String text) {
    noticeKind = kind;
    notice = text;
    notifyListeners();
  }
}
