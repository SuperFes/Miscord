import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/receipts.dart';
import 'package:shared_preferences/shared_preferences.dart';

TimelineEntry _message(String id, {required bool own, List<String> readBy = const [], SendState? state}) =>
    TimelineEntry.event(
      EventEntry(
        id: ItemId.event(id),
        sender: own ? '@sam:example.org' : '@mira:example.org',
        timestampMs: BigInt.zero,
        isOwn: own,
        viewOnce: false,
        editable: own,
        canReply: true,
        highlighted: false,
        content: EntryContent.text(body: id, emote: false, notice: false, edited: false, emojiOnly: false),
        reactions: const [],
        sendState: state ?? const SendState.sent(),
        readBy: readBy,
        playing: const [],
      ),
    );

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

  test('in a one-to-one DM, ours not seen yet are ticked and the newest they saw stands out', () {
    // They read yesterday's; today's two went out since.
    var marks = dmMarks([
      _message('older', own: true),
      _message('yesterday', own: true, readBy: ['@mira:example.org']),
      _message('today', own: true),
      _message('now', own: true),
    ]);
    expect(marks.seen, 'yesterday');
    expect(marks.readers, ['@mira:example.org']);
    expect(marks.sent, {'today', 'now'});

    // A message of theirs since: they've seen everything, nothing to mark.
    marks = dmMarks([_message('mine', own: true), _message('reply', own: false), _message('next', own: true)]);
    expect(marks.seen, isNull);
    expect(marks.sent, {'next'});

    // Still sending: no tick yet.
    marks = dmMarks([
      _message(
        'mine',
        own: true,
        state: SendState.sending(sent: BigInt.zero, total: BigInt.zero),
      ),
    ]);
    expect(marks.sent, isEmpty);
  });

  testWidgets('a sent message shows one tick', (tester) async {
    await _show(tester, const SentTick());
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.byTooltip('Sent'), findsOneWidget);
  });

  testWidgets('others\' receipts can be hidden on this device, and the choice is kept', (tester) async {
    await _show(tester, const ReadReceipts(userIds: ['@mira:example.org']));
    await setShowReadReceipts(false);
    await tester.pump();
    expect(find.byTooltip('Read by mira'), findsNothing);

    showReadReceipts.value = true;
    await loadReceiptSettings();
    expect(showReadReceipts.value, isFalse);
  });
}
