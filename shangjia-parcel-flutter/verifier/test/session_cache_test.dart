import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parcel_desk/parcel_desk.dart';

import 'support/fake_backend.dart';
import 'support/harness.dart';

void main() {
  testWidgets('concurrent startup list and refresh tap share one token refresh', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-1', 'WA0001', 'shelved', slot: 'A-01', pickupCode: '111111'),
        parcel('P-2', 'WA0002', 'shelved', slot: 'A-02', pickupCode: '222222'),
      ],
      pageSize: 10,
    )
      ..refreshExpiresIn = 600
      ..refreshDelay = const Duration(milliseconds: 60);
    final MemoryLocalStore store = MemoryLocalStore();
    await tester.pumpWidget(
      ParcelDeskApp(
        api: apiFor(backend),
        store: store,
        delay: (Duration d) async {},
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const Key('refresh-button')));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(backend.refreshCount, 1);
    expect(find.text('WA0001'), findsOneWidget);
    expect(find.text('WA0002'), findsOneWidget);
  });

  testWidgets('cached list page is reused on 304 revalidation', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-1', 'WA0001', 'shelved', slot: 'A-01', pickupCode: '111111'),
        parcel('P-2', 'WA0002', 'shelved', slot: 'A-02', pickupCode: '222222'),
      ],
      pageSize: 10,
    );
    final MemoryLocalStore store = MemoryLocalStore();
    await pumpDesk(tester, backend, store);
    expect(find.text('WA0001'), findsOneWidget);
    expect(find.text('WA0002'), findsOneWidget);

    await tester.tap(find.byKey(const Key('refresh-button')));
    await tester.pumpAndSettle();

    final int notModified = backend.log
        .where((Map<String, dynamic> e) => e['path'] == '/v1/parcels' && e['status'] == 304)
        .length;
    expect(notModified, 1);
    expect(find.text('WA0001'), findsOneWidget);
    expect(find.text('WA0002'), findsOneWidget);
  });

  testWidgets('detail button fetches parcel detail over HTTP', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-10', 'WD0001', 'shelved', slot: 'A-03', pickupCode: '333333', version: 4),
      ],
      pageSize: 10,
    );
    await pumpDesk(tester, backend, MemoryLocalStore());
    await tester.tap(find.byKey(const Key('detail-WD0001')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detail-dialog')), findsOneWidget);
    expect(find.textContaining('WD0001'), findsWidgets);
    expect(find.textContaining('版本 v4'), findsOneWidget);
    final bool fetched = backend.log.any(
      (Map<String, dynamic> e) => e['method'] == 'GET' && e['path'] == '/v1/parcels/P-10' && e['status'] == 200,
    );
    expect(fetched, isTrue);
  });
}