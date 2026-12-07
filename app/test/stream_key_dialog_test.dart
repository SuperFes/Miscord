import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/stream_key_dialog.dart';

void main() {
  testWidgets('the stream key: hidden till shown, copied, made anew, or removed', (tester) async {
    final asked = <bool>[];
    var removed = false;
    var n = 0;
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: StreamKeyDialog(
            channelName: 'Gaming',
            fetch: (reset) async {
              asked.add(reset);
              n++;
              return StreamKey(url: 'https://rtc.example.org/w', key: 'key$n');
            },
            remove: () async => removed = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(asked, [false]);
    expect(find.text('https://rtc.example.org/w'), findsOneWidget);
    expect(find.text('key1'), findsNothing, reason: 'hidden, as good as a password');

    await tester.tap(find.byTooltip('Show'));
    await tester.pump();
    expect(find.text('key1'), findsOneWidget);

    await tester.tap(find.text('Copy').last);
    await tester.pump();
    expect(copied, 'key1');
    expect(find.text('Copied'), findsOneWidget);

    await tester.tap(find.text('New key'));
    await tester.pumpAndSettle();
    expect(asked, [false, true]);
    expect(find.text('key2'), findsOneWidget);

    await tester.tap(find.text('Remove key'));
    await tester.pumpAndSettle();
    expect(removed, isTrue);
  });

  testWidgets('a server that can\'t take streams says so', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: StreamKeyDialog(
            channelName: 'Gaming',
            fetch: (_) async => throw Exception('this server can\'t take streams'),
            remove: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('This server can\'t take streams.'), findsOneWidget);
    expect(find.text('New key'), findsNothing);
  });
}
