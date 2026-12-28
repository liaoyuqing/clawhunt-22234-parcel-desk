import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parcel_desk/parcel_desk.dart';

import 'support/fake_backend.dart';
import 'support/harness.dart';

void main() {
  testWidgets('stale search response cannot overwrite a newer search', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-1', 'WAAA0001', 'shelved', slot: 'A-01', pickupCode: '111111'),
        parcel('P-2', 'WBBB0002', 'shelved', slot: 'A-02', pickupCode: '222222'),
      ],
      pageSize: 10,
    );
    await pumpDesk(tester, backend, MemoryLocalStore());
    expect(find.text('WAAA0001'), findsOneWidget);
    expect(find.text('WBBB0002'), findsOneWidget);

    final Completer<void> gateA = Completer<void>();
    final Completer<void> gateB = Completer<void>();
    backend.listGates['AAA|shelved'] = gateA;
    backend.listGates['BBB|shelved'] = gateB;

    await submitSearch(tester, 'AAA', settle: false);
    await tester.pump(const Duration(milliseconds: 10));
    await submitSearch(tester, 'BBB', settle: false);
    await tester.pump(const Duration(milliseconds: 10));

    gateB.complete();
    await tester.pumpAndSettle();
    expect(find.text('WBBB0002'), findsOneWidget);
    expect(find.text('WAAA0001'), findsNothing);

    gateA.complete();
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pumpAndSettle();
    // A UI action forces a rebuild so a silently applied stale response is exposed.
    await chooseSlot(tester, 'A-02');
    expect(find.text('WBBB0002'), findsOneWidget);
    expect(find.text('WAAA0001'), findsNothing);
  });

  testWidgets('stale state filter response cannot overwrite the newer filter', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-1', 'WS0001', 'shelved', slot: 'A-01', pickupCode: '111111'),
        parcel('P-2', 'WA0001', 'arrived', pickupCode: '222222'),
      ],
      pageSize: 10,
    );
    await pumpDesk(tester, backend, MemoryLocalStore());
    expect(find.text('WS0001'), findsOneWidget);

    final Completer<void> gateArrived = Completer<void>();
    final Completer<void> gateShelved = Completer<void>();
    backend.listGates['|arrived'] = gateArrived;
    backend.listGates['|shelved'] = gateShelved;

    await tester.tap(find.byKey(const Key('state-arrived')));
    await tester.pump(const Duration(milliseconds: 10));
    await tester.tap(find.byKey(const Key('state-shelved')));
    await tester.pump(const Duration(milliseconds: 10));

    gateShelved.complete();
    await tester.pumpAndSettle();
    expect(find.text('WS0001'), findsOneWidget);

    gateArrived.complete();
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pumpAndSettle();
    await chooseSlot(tester, 'A-02');
    expect(find.text('WS0001'), findsOneWidget);
    expect(find.text('WA0001'), findsNothing);
  });

  testWidgets('pagination deduplicates waybills repeated across pages', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-1', 'W0001', 'shelved', slot: 'A-01', pickupCode: '111111'),
        parcel('P-2', 'W0002', 'shelved', slot: 'A-02', pickupCode: '222222'),
        parcel('P-3', 'W0003', 'shelved', slot: 'A-03', pickupCode: '333333'),
        parcel('P-4', 'W0004', 'shelved', slot: 'A-04', pickupCode: '444444'),
        parcel('P-5', 'W0005', 'shelved', slot: 'A-05', pickupCode: '555555'),
      ],
      pageSize: 2,
    );
    final MemoryLocalStore store = MemoryLocalStore();
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpDesk(tester, backend, store);
    expect(find.text('W0001'), findsOneWidget);
    expect(find.text('W0002'), findsOneWidget);
    expect(find.byKey(const Key('load-more')), findsOneWidget);

    backend.duplicateNextPage = true;
    await tester.tap(find.byKey(const Key('load-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('load-more')));
    await tester.pumpAndSettle();

    for (final String w in <String>['W0001', 'W0002', 'W0003', 'W0004', 'W0005']) {
      expect(find.text(w), findsOneWidget, reason: w + ' must appear exactly once');
    }
    expect(find.byKey(const Key('load-more')), findsNothing);
  });
}