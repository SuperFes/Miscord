import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/client.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/call_link_dialog.dart';

void main() {
  testWidgets('make a link for a while, copy it, end it', (tester) async {
    final made = <int>[];
    final ended = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: Scaffold(
          body: CallLinkDialog(
            channelName: 'Lounge',
            create: (hours) async {
              made.add(hours);
              return CallLink(
                url: 'https://rtc.example.org/call/#abc123def456',
                code: 'abc123def456',
                expiresAt: BigInt.from(DateTime(2030).millisecondsSinceEpoch),
              );
            },
            end: (code) async => ended.add(code),
          ),
        ),
      ),
    );
    expect(find.text('Call link for Lounge'), findsOneWidget);
    await tester.tap(find.text('A day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4 hours').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make a link'));
    await tester.pump();
    expect(made, [4]);
    expect(find.text('https://rtc.example.org/call/#abc123def456'), findsOneWidget);
    await tester.tap(find.text('Copy'));
    await tester.pump();
    expect(find.text('Copied'), findsOneWidget);
    await tester.tap(find.text('End the link'));
    await tester.pump();
    expect(ended, ['abc123def456']);
  });

  testWidgets('the links still going come back, rather than another being made', (tester) async {
    final made = <int>[];
    final ended = <String>[];
    CallLink link(String code) => CallLink(
      url: 'https://rtc.example.org/call/#$code',
      code: code,
      expiresAt: BigInt.from(DateTime(2030).millisecondsSinceEpoch),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: Scaffold(
          body: CallLinkDialog(
            channelName: 'Lounge',
            existing: () async => [link('first'), link('second')],
            create: (hours) async {
              made.add(hours);
              return link('third');
            },
            end: (code) async => ended.add(code),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('https://rtc.example.org/call/#first'), findsOneWidget);
    expect(find.text('https://rtc.example.org/call/#second'), findsOneWidget);
    expect(find.text('Make a link'), findsNothing);
    await tester.tap(find.text('End').first);
    await tester.pump();
    expect(ended, ['first']);
    expect(find.text('https://rtc.example.org/call/#first'), findsNothing);
    await tester.tap(find.text('Make another'));
    await tester.pump();
    await tester.tap(find.text('Make a link'));
    await tester.pump();
    expect(made, [24]);
    expect(find.text('https://rtc.example.org/call/#third'), findsOneWidget);
    expect(find.text('https://rtc.example.org/call/#second'), findsOneWidget);
  });
}
