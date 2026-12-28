import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parcel_desk/parcel_desk.dart';

void main() {
  testWidgets('workspace demo boots and filters the in-memory page', (WidgetTester tester) async {
    final ParcelApi api = ParcelApi(baseUrl: 'http://mock.local');
    final MemoryLocalStore store = MemoryLocalStore();
    await tester.pumpWidget(ParcelDeskApp(api: api, store: store));
    await tester.pumpAndSettle();

    expect(find.text('NH1322101001'), findsOneWidget);
    expect(find.text('NH1322101003'), findsOneWidget);
    expect(find.text('NH1322101002'), findsNothing);

    await tester.enterText(find.byKey(const Key('search-field')), '1003');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('NH1322101003'), findsOneWidget);
    expect(find.text('NH1322101001'), findsNothing);
  });
}
