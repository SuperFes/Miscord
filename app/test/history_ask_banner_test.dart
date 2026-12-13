import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/history.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/history_ask_banner.dart';

void main() {
  Future<List<bool>> open(WidgetTester tester, HistoryAsk ask) async {
    final answers = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: HistoryAskBanner(ask: ask, answer: (send) async => answers.add(send)),
        ),
      ),
    );
    return answers;
  }

  testWidgets('names who asks and where, and sends on a yes', (tester) async {
    final answers = await open(
      tester,
      const HistoryAsk(
        requestId: 'r1',
        roomId: '!c',
        roomName: 'general',
        userId: '@nie:matrix.org',
        userName: 'Nieminen',
      ),
    );
    expect(find.textContaining('Nieminen asked for general\'s history', findRichText: true), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('history-ask-send')));
    await tester.pump();
    expect(answers, [true]);
  });

  testWidgets('without names, the user ID; and not now says no', (tester) async {
    final answers = await open(tester, const HistoryAsk(requestId: 'r2', roomId: '!c', userId: '@nie:matrix.org'));
    expect(find.textContaining('@nie:matrix.org asked for a channel\'s history', findRichText: true), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('history-ask-decline')));
    await tester.pump();
    expect(answers, [false]);
  });
}
