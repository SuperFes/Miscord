import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/polls.dart';

import 'screenshots/fake_client.dart';

Poll _poll({int max = 1, bool disclosed = true, bool ended = false, List<bool> mine = const [false, false, false]}) =>
    Poll(
      question: 'Lunch?',
      answers: [
        for (final (i, text) in ['Pizza', 'Tacos', 'Sushi'].indexed)
          PollAnswer(id: 'a${i + 1}', text: text, votes: [3, 1, 0][i], mine: mine[i]),
      ],
      maxSelections: max,
      disclosed: disclosed,
      ended: ended,
      voters: 4,
    );

class _Polling extends FakeClient {
  final sent = <({String question, List<String> answers, int max, bool disclosed, bool timed})>[];

  @override
  Future<String> sendPoll({
    required String roomId,
    String? thread,
    required String question,
    required List<String> answers,
    required int maxSelections,
    required bool disclosed,
    BigInt? endsAt,
    required bool anonymous,
  }) async {
    sent.add((question: question, answers: answers, max: maxSelections, disclosed: disclosed, timed: endsAt != null));
    return r'$poll';
  }
}

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  test('a tap picks one, or toggles one of several up to the most allowed', () {
    expect(voteAfterTap(_poll(), 'a2'), ['a2']);
    expect(voteAfterTap(_poll(mine: [false, true, false]), 'a2'), isEmpty, reason: 'taken back');
    expect(voteAfterTap(_poll(mine: [false, true, false]), 'a1'), ['a1'], reason: 'changed');
    expect(voteAfterTap(_poll(max: 2, mine: [true, false, false]), 'a3'), ['a1', 'a3']);
    expect(voteAfterTap(_poll(max: 2, mine: [true, false, true]), 'a2'), isNull, reason: 'two at most');
    expect(voteAfterTap(_poll(max: 2, mine: [true, false, true]), 'a1'), ['a3']);
  });

  testWidgets('votes from the card; results hidden until it ends when asked', (tester) async {
    final votes = <List<String>>[];
    await tester.pumpWidget(_app(PollCard(poll: _poll(), mine: true, onVote: votes.add, onEnd: () {})));
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('End poll'), findsOneWidget);
    await tester.tap(find.text('Tacos'));
    expect(votes, [
      ['a2'],
    ]);

    await tester.pumpWidget(_app(PollCard(poll: _poll(disclosed: false), mine: false, onVote: votes.add)));
    expect(find.text('75%'), findsNothing);
    expect(find.textContaining('results show when it ends'), findsOneWidget);
    expect(find.text('End poll'), findsNothing, reason: 'not ours');

    await tester.pumpWidget(_app(PollCard(poll: _poll(disclosed: false, ended: true), mine: true, onVote: votes.add)));
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('Final results'), findsOneWidget);
    await tester.tap(find.text('Sushi'));
    expect(votes.length, 1, reason: 'no voting once it\'s over');
  });

  testWidgets('a poll made in the dialog is sent', (tester) async {
    final client = _Polling();
    await tester.pumpWidget(_app(CreatePollDialog(client: client, roomId: '!r')));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Movie night?');
    await tester.enterText(fields.at(1), 'Friday');
    await tester.enterText(fields.at(2), 'Saturday');
    await tester.tap(find.text('Add another answer'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(3), 'Sunday');
    await tester.tap(find.text('Allow more than one answer'));
    await tester.pump();
    await tester.ensureVisible(find.text('Post'));
    await tester.tap(find.text('Post'));
    await tester.pump();
    expect(client.sent.single.question, 'Movie night?');
    expect(client.sent.single.answers, ['Friday', 'Saturday', 'Sunday']);
    expect(client.sent.single.max, 3);
    expect(client.sent.single.disclosed, isTrue);
    expect(client.sent.single.timed, isTrue, reason: '24 hours by default');
  });

  testWidgets('an anonymous poll shows its counter\'s totals and votes there', (tester) async {
    final anonymous = Poll(
      question: 'Rename?',
      answers: const [
        PollAnswer(id: 'a1', text: 'Yes', votes: 5, mine: false),
        PollAnswer(id: 'a2', text: 'No', votes: 0, mine: false),
      ],
      maxSelections: 1,
      disclosed: true,
      ended: false,
      voters: 5,
      anonymous: 'https://matrix.example.org/polls',
    );
    final votes = <List<String>>[];
    var tally = const PollTally(answers: {'a1': 1, 'a2': 3}, voters: 4, ended: false, mine: []);
    final AnonymousPollActions actions = (
      tally: (eventId, counter) async => tally,
      vote: (eventId, counter, answers) async {
        votes.add(answers);
        return tally = PollTally(answers: const {'a1': 2, 'a2': 3}, voters: 5, ended: false, mine: answers);
      },
      end: (eventId, counter) async => tally,
    );
    await tester.pumpWidget(_app(AnonymousPollCard(poll: anonymous, eventId: r'$p', mine: false, actions: actions)));
    await tester.pump();
    expect(find.text('75%'), findsOneWidget, reason: 'the counter\'s 3 of 4, not the room\'s votes');
    expect(find.text('4 votes'), findsOneWidget);
    expect(find.textContaining('Anonymous'), findsOneWidget);
    await tester.tap(find.text('Yes'));
    await tester.pump();
    expect(votes, [
      ['a1'],
    ]);
    expect(find.text('5 votes'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_checked_rounded), findsOneWidget);
  });
}
