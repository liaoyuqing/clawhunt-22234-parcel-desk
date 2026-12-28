import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parcel_desk/parcel_desk.dart';

import 'support/fake_backend.dart';
import 'support/harness.dart';

void main() {
  testWidgets('pickup code validation disables confirm until the code matches', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-1', 'W-PICK-001', 'shelved', slot: 'A-01', pickupCode: '654321'),
      ],
      pageSize: 10,
    );
    await pumpDesk(tester, backend, MemoryLocalStore());

    await tester.tap(find.byKey(const Key('pickup-W-PICK-001')));
    await tester.pumpAndSettle();
    FilledButton confirm() => tester.widget<FilledButton>(find.byKey(const Key('pickup-confirm')));
    expect(confirm().onPressed, isNull);

    await tester.enterText(find.byKey(const Key('pickup-code')), '000000');
    await tester.pump();
    expect(find.text('取件码不符'), findsOneWidget);
    expect(confirm().onPressed, isNull);

    await tester.enterText(find.byKey(const Key('pickup-code')), '654321');
    await tester.pump();
    expect(confirm().onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('pickup-confirm')));
    await tester.pumpAndSettle();
    expect(noticeText(tester), contains('取件成功'));
    expect(find.text('W-PICK-001'), findsNothing);
    expect(backend.parcels['P-1']!['state'], 'picked');
    final List<Map<String, dynamic>> pickups = backend.log
        .where((Map<String, dynamic> e) =>
            e['method'] == 'POST' && e['path'] == '/v1/parcels/P-1/pickup')
        .toList();
    expect(pickups.length, 1);
    expect(pickups.first['status'], 201);
  });

  testWidgets('429 Retry-After retries pickup once with the same idempotency key', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-2', 'W-PICK-002', 'shelved', slot: 'A-02', pickupCode: '222222'),
      ],
      pageSize: 10,
    );
    final MemoryLocalStore store = MemoryLocalStore();
    await pumpDesk(tester, backend, store);
    backend.rateLimitNextPickup = 1;
    backend.retryAfter = 0;

    await tapPickupAndConfirm(tester, 'W-PICK-002', '222222');
    expect(noticeText(tester), contains('取件成功'));
    expect(backend.parcels['P-2']!['state'], 'picked');
    final List<Map<String, dynamic>> pickups = backend.log
        .where((Map<String, dynamic> e) =>
            e['method'] == 'POST' && e['path'] == '/v1/parcels/P-2/pickup')
        .toList();
    expect(pickups.length, 2);
    expect(pickups[0]['status'], 429);
    expect(pickups[1]['status'], 201);
    expect(pickups[0]['key'], pickups[1]['key']);
  });

  testWidgets('409 already picked is not shown as a successful pickup', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-3', 'W-PICK-003', 'shelved', slot: 'A-03', pickupCode: '333333'),
      ],
      pageSize: 10,
    );
    await pumpDesk(tester, backend, MemoryLocalStore());
    backend.alreadyPickedOnNextPickup = true;

    await tapPickupAndConfirm(tester, 'W-PICK-003', '333333');
    expect(noticeText(tester), contains('已被取件'));
    expect(noticeText(tester).contains('取件成功'), isFalse);
    expect(find.text('W-PICK-003'), findsNothing);
    expect(backend.parcels['P-3']!['state'], 'picked');
  });

  testWidgets('dropped pickup response is confirmed by detail query, not by a second success', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-4', 'W-PICK-004', 'shelved', slot: 'A-04', pickupCode: '444444'),
      ],
      pageSize: 10,
    );
    final MemoryLocalStore store = MemoryLocalStore();
    await pumpDesk(tester, backend, store);
    backend.dropNextPickupResponse = true;

    await tapPickupAndConfirm(tester, 'W-PICK-004', '444444');
    expect(noticeText(tester), contains('取件成功'));
    expect(backend.parcels['P-4']!['state'], 'picked');
    final bool queried = backend.log.any((Map<String, dynamic> e) =>
        e['method'] == 'GET' && e['path'] == '/v1/parcels/P-4' && e['status'] == 200);
    expect(queried, isTrue);
    final int created = backend.log
        .where((Map<String, dynamic> e) =>
            e['method'] == 'POST' && e['path'] == '/v1/parcels/P-4/pickup' && e['status'] == 201)
        .length;
    expect(created, 1);
    final List<Map<String, dynamic>> pickups = backend.log
        .where((Map<String, dynamic> e) =>
            e['method'] == 'POST' && e['path'] == '/v1/parcels/P-4/pickup')
        .toList();
    expect(pickups.length, 1);
  });
}