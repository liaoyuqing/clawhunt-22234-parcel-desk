import 'package:flutter_test/flutter_test.dart';
import 'package:parcel_desk/parcel_desk.dart';

import 'support/fake_backend.dart';
import 'support/harness.dart';

void main() {
  testWidgets('new intake creates once and a rescan returns the original record', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-1', 'W-EXIST', 'shelved', slot: 'A-01', pickupCode: '111111'),
      ],
      pageSize: 10,
    );
    final MemoryLocalStore store = MemoryLocalStore();
    await pumpDesk(tester, backend, store);
    expect(find.text('W-EXIST'), findsOneWidget);

    await scanWaybill(tester, 'W-EXIST');
    await tapIntake(tester);
    expect(noticeText(tester), contains('重复入库'));
    expect(backend.parcels.length, 1);

    await scanWaybill(tester, 'W-EXIST');
    await tapIntake(tester);
    expect(noticeText(tester), contains('重复入库'));
    expect(backend.parcels.length, 1);

    await scanWaybill(tester, 'W-NEW-001');
    await chooseSlot(tester, 'A-02');
    await tapIntake(tester);
    expect(noticeText(tester), contains('入库成功'));
    expect(backend.parcels.length, 2);
    final Map<String, dynamic> created = backend.parcels.values
        .firstWhere((Map<String, dynamic> p) => p['waybill'] == 'W-NEW-001');
    expect(created['slot'], 'A-02');
    expect(created['state'], 'shelved');
    expect(find.text('W-NEW-001'), findsOneWidget);
    expect(scanFieldText(tester), isEmpty);
  });

  testWidgets('occupied shelf slot keeps scan value and reuses the pending idempotency key', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-1', 'W-OCC-001', 'shelved', slot: 'A-01', pickupCode: '111111'),
      ],
      pageSize: 10,
    );
    final MemoryLocalStore store = MemoryLocalStore();
    await pumpDesk(tester, backend, store);

    await scanWaybill(tester, 'W-NEW-002');
    await chooseSlot(tester, 'A-01');
    await tapIntake(tester);
    expect(noticeText(tester), contains('格口被占用'));
    expect(noticeText(tester), contains('W-OCC-001'));
    expect(scanFieldText(tester), 'W-NEW-002');
    expect(selectedSlotValue(tester), 'A-01');
    expect(backend.parcels.length, 1);

    await chooseSlot(tester, 'A-03');
    await tapIntake(tester);
    expect(noticeText(tester), contains('入库成功'));
    expect(backend.parcels.length, 2);
    expect(scanFieldText(tester), isEmpty);

    final List<Map<String, dynamic>> posts = backend.log
        .where((Map<String, dynamic> e) =>
            e['path'] == '/v1/parcels/intake' &&
            e['method'] == 'POST' &&
            (e['body'] as Map<String, dynamic>?)?['waybill'] == 'W-NEW-002')
        .toList();
    expect(posts.length, 2);
    expect(posts[0]['status'], 409);
    expect(posts[1]['status'], 201);
    expect(posts[0]['key'], isNotNull);
    expect(posts[0]['key'], posts[1]['key']);
  });

  testWidgets('412 updates version, keeps the draft, and a retry succeeds', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-1', 'W-ARR-001', 'arrived', pickupCode: '111111', version: 1),
      ],
      pageSize: 10,
    );
    final MemoryLocalStore store = MemoryLocalStore();
    await pumpDesk(tester, backend, store);

    await scanWaybill(tester, 'W-ARR-001');
    await chooseSlot(tester, 'A-04');
    backend.force412NextPatch = 1;
    await tapIntake(tester);

    expect(noticeText(tester), contains('版本冲突'));
    expect(scanFieldText(tester), 'W-ARR-001');
    expect(selectedSlotValue(tester), 'A-04');
    expect(backend.parcels['P-1']!['state'], 'arrived');

    await tapIntake(tester);
    expect(noticeText(tester), contains('入库成功'));
    expect(scanFieldText(tester), isEmpty);
    expect(backend.parcels['P-1']!['state'], 'shelved');
    expect(backend.parcels['P-1']!['slot'], 'A-04');

    final List<Map<String, dynamic>> patches = backend.log
        .where((Map<String, dynamic> e) => e['method'] == 'PATCH' && e['path'] == '/v1/parcels/P-1')
        .toList();
    expect(patches.length, 2);
    expect(patches[0]['if_match'], '1');
    expect(patches[0]['status'], 412);
    expect(patches[1]['if_match'], '2');
    expect(patches[1]['status'], 200);
    final List<Map<String, dynamic>> intakes = backend.log
        .where((Map<String, dynamic> e) => e['path'] == '/v1/parcels/intake')
        .toList();
    expect(intakes.length, 2);
    expect(intakes[0]['key'], intakes[1]['key']);
  });

  testWidgets('dropped intake response is reconciled by query without a second create', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(parcels: <Map<String, dynamic>>[], pageSize: 10);
    final MemoryLocalStore store = MemoryLocalStore();
    await pumpDesk(tester, backend, store);

    await scanWaybill(tester, 'W-UNK-001');
    await chooseSlot(tester, 'A-05');
    backend.dropNextIntakeResponse = true;
    await tapIntake(tester);

    expect(noticeText(tester), contains('W-UNK-001'));
    expect(noticeText(tester), contains('重复入库'));
    expect(scanFieldText(tester), isEmpty);
    expect(backend.parcels.values.where((Map<String, dynamic> p) => p['waybill'] == 'W-UNK-001').length, 1);
    final int createdCount = backend.log
        .where((Map<String, dynamic> e) =>
            e['path'] == '/v1/parcels/intake' && e['status'] == 201)
        .length;
    expect(createdCount, 1);
    final bool queried = backend.log.any((Map<String, dynamic> e) =>
        e['method'] == 'GET' &&
        e['path'] == '/v1/parcels' &&
        (e['query'] as Map<String, dynamic>?)?['q'] == 'W-UNK-001');
    expect(queried, isTrue);
  });

  testWidgets('returned parcel is never written back during intake', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-RET-001', 'W-RET-001', 'returned', pickupCode: '111111', version: 3),
      ],
      pageSize: 10,
    );
    final MemoryLocalStore store = MemoryLocalStore();
    await pumpDesk(tester, backend, store);

    await scanWaybill(tester, 'W-RET-001');
    await chooseSlot(tester, 'A-06');
    await tapIntake(tester);

    expect(noticeText(tester), contains('不可回写'));
    expect(scanFieldText(tester), isEmpty);
    expect(backend.parcels['P-RET-001']!['state'], 'returned');
    expect(backend.parcels['P-RET-001']!['version'], 3);
    expect(backend.parcels['P-RET-001']!['slot'], isNull);
    final int patches = backend.log
        .where((Map<String, dynamic> e) => e['method'] == 'PATCH' && e['path'] == '/v1/parcels/P-RET-001')
        .length;
    expect(patches, 0);
  });
}