import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/forward_dialog.dart';

import 'screenshots/fake_client.dart';

class _Forwarding extends FakeClient {
  final forwards = <({String roomId, String eventId, List<String> to, String? comment})>[];

  @override
  Future<List<String>> forwardMessage({
    required String roomId,
    required String eventId,
    required List<String> to,
    Draft? comment,
  }) async {
    forwards.add((roomId: roomId, eventId: eventId, to: to, comment: comment?.text));
    return const [];
  }
}

void main() {
  test('every text channel joined, DMs and other rooms, but not where it is', () {
    final targets = forwardTargets(sampleServers, except: '!general');
    final ids = [for (final t in targets) t.roomId];
    expect(ids, isNot(contains('!general')));
    expect(targets.where((t) => t.direct), isNotEmpty);
    expect(targets.where((t) => t.name.startsWith('#')), isNotEmpty);
  });

  testWidgets('pick places, add a word, send', (tester) async {
    final client = _Forwarding();
    final targets = forwardTargets(sampleServers);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: Scaffold(
          body: ForwardDialog(client: client, targets: targets, roomId: '!src', eventId: r'$e', preview: 'ship it'),
        ),
      ),
    );
    expect(find.text('ship it'), findsOneWidget);
    final first = targets.firstWhere((t) => t.name.startsWith('#'));
    final dm = targets.firstWhere((t) => t.direct);
    await tester.enterText(find.byType(TextField).first, first.name.substring(1));
    await tester.pump();
    await tester.tap(find.widgetWithText(CheckboxListTile, first.name).first);
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, dm.name);
    await tester.pump();
    await tester.tap(find.widgetWithText(CheckboxListTile, dm.name));
    await tester.pump();
    expect(find.text('2 of 5 picked'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'look at this');
    await tester.tap(find.text('Send'));
    await tester.pump();
    expect(client.forwards.single.to, unorderedEquals([first.roomId, dm.roomId]));
    expect(client.forwards.single.comment, 'look at this');
    expect(client.forwards.single.eventId, r'$e');
  });
}
