import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:parcel_desk/parcel_desk.dart';

import 'fake_backend.dart';

ParcelApi apiFor(FakeBackend backend) {
  return ParcelApi(
    baseUrl: 'http://mock.local',
    clientFactory: () => MockClient(backend.handle),
    timeout: const Duration(seconds: 2),
  );
}

Future<void> pumpDesk(WidgetTester tester, FakeBackend backend, LocalStore store) async {
  await tester.pumpWidget(
    ParcelDeskApp(
      api: apiFor(backend),
      store: store,
      delay: (Duration d) async {},
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> submitSearch(WidgetTester tester, String text, {bool settle = true}) async {
  await tester.enterText(find.byKey(const Key('search-field')), text);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> scanWaybill(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('scan-field')), text);
  await tester.pump();
}

Future<void> chooseSlot(WidgetTester tester, String slot) async {
  await tester.tap(find.byKey(const Key('slot-field')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(slot).last);
  await tester.pumpAndSettle();
}

Future<void> tapIntake(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('intake-button')));
  await tester.pumpAndSettle();
}

Future<void> tapPickupAndConfirm(WidgetTester tester, String waybill, String code) async {
  await tester.tap(find.byKey(Key('pickup-' + waybill)));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('pickup-code')), code);
  await tester.pump();
  await tester.tap(find.byKey(const Key('pickup-confirm')));
  await tester.pumpAndSettle();
}

String scanFieldText(WidgetTester tester) {
  return tester.widget<TextField>(find.byKey(const Key('scan-field'))).controller!.text;
}

String? selectedSlotValue(WidgetTester tester) {
  return tester.widget<DropdownButton<String>>(find.byKey(const Key('slot-field'))).value;
}

String noticeText(WidgetTester tester) {
  final Finder f = find.byKey(const Key('operation-notice'));
  if (f.evaluate().isEmpty) return '';
  final Text t = tester.widget<Text>(find.descendant(of: f, matching: find.byType(Text)));
  return t.data ?? '';
}
