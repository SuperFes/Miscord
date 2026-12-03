import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/receipts.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _show(WidgetTester tester, Widget receipts) => tester.pumpWidget(
  MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: Scaffold(body: Center(child: receipts)),
  ),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    showReadReceipts.value = true;
  });

  testWidgets('who has read this far shows as faces, with their names on hover', (tester) async {
    await _show(tester, const ReadReceipts(userIds: ['@mira:example.org', '@theo:example.org']));
    expect(find.byTooltip('Read by mira and theo'), findsOneWidget);
    expect(find.text('Seen'), findsNothing);
  });

  testWidgets('our message in a one-to-one DM says Seen', (tester) async {
    await _show(tester, const ReadReceipts(userIds: ['@mira:example.org'], seen: true));
    expect(find.text('Seen'), findsOneWidget);
  });

  testWidgets('others\' receipts can be hidden on this device, and the choice is kept', (tester) async {
    await _show(tester, const ReadReceipts(userIds: ['@mira:example.org'], seen: true));
    await setShowReadReceipts(false);
    await tester.pump();
    expect(find.text('Seen'), findsNothing);
    expect(find.byType(Tooltip), findsNothing);

    showReadReceipts.value = true;
    await loadReceiptSettings();
    expect(showReadReceipts.value, isFalse);
  });
}
