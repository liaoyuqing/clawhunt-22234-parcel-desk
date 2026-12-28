import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parcel_desk/parcel_desk.dart';

import 'support/fake_backend.dart';
import 'support/harness.dart';

void main() {
  testWidgets('old filter, detail and first intake keep working; returned stays hidden', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend(
      parcels: <Map<String, dynamic>>[
        parcel('P-1', 'W-S1', 'shelved', slot: 'A-01', pickupCode: '111111', version: 2),
        parcel('P-2', 'W-A1', 'arrived', pickupCode: '222222', version: 3),
        parcel('P-3', 'W-P1', 'picked', slot: 'A-02', pickupCode: '333333', version: 4),
      ],
      pageSize: 10,
    );
    backend.includeReturned = true;
    final MemoryLocalStore store = MemoryLocalStore();
    await pumpDesk(tester, backend, store);

    expect(find.text('W-S1'), findsOneWidget);
    expect(find.text('W-A1'), findsNothing);
    expect(find.text('WRET0001'), findsNothing);

    await tester.tap(find.byKey(const Key('state-arrived')));
    await tester.pumpAndSettle();
    expect(find.text('W-A1'), findsOneWidget);
    expect(find.text('W-S1'), findsNothing);

    await tester.tap(find.byKey(const Key('detail-W-A1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detail-dialog')), findsOneWidget);
    expect(find.textContaining('版本 v3'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('state-shelved')));
    await tester.pumpAndSettle();
    expect(find.text('W-S1'), findsOneWidget);
    expect(find.text('WRET0001'), findsNothing);

    await scanWaybill(tester, 'W-N1');
    await chooseSlot(tester, 'A-05');
    await tapIntake(tester);
    expect(noticeText(tester), contains('入库成功'));
    expect(find.text('W-N1'), findsOneWidget);
    expect(backend.parcels.length, 4);
  });
}
