import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/composer.dart';
import 'package:miscord/src/timeline/drafts.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Timeline implements RoomTimeline {
  final sent = <String>[];

  @override
  Stream<List<TimelineDiff>> watch() => const Stream.empty();

  @override
  Stream<List<String>> watchTyping() => const Stream.empty();

  @override
  Future<void> setTyping({required bool typing}) async {}

  @override
  Future<bool> previewsAllowed() async => false;

  @override
  Future<bool> bundledPreviewsAllowed() async => false;

  @override
  Future<void> send({required Draft draft, String? replyTo}) async => sent.add(draft.text);

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> room(WidgetTester tester, String id) async {
    final controller = TimelineController(_Timeline());
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Composer(
              key: ValueKey(id),
              controller: controller,
              roomId: id,
              draftKey: id,
              roomName: id,
              onError: (e) => fail(e.toString()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  String boxText(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField)).controller!.text;

  testWidgets('what\'s left in a room\'s box is there on coming back, and not elsewhere', (tester) async {
    await room(tester, '!a');
    await tester.enterText(find.byType(TextField), 'half a thought');
    await room(tester, '!b');
    expect(boxText(tester), isEmpty);
    await room(tester, '!a');
    expect(boxText(tester), 'half a thought');
  });

  testWidgets('a draft\'s text outlasts a restart', (tester) async {
    await room(tester, '!a');
    await tester.enterText(find.byType(TextField), 'kept on the device');
    await room(tester, '!b');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    composerDrafts.clear();
    await room(tester, '!a');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    expect(boxText(tester), 'kept on the device');
  });

  testWidgets('an emptied box forgets its draft', (tester) async {
    await room(tester, '!a');
    await tester.enterText(find.byType(TextField), 'never mind');
    await room(tester, '!b');
    await room(tester, '!a');
    await tester.enterText(find.byType(TextField), '');
    await room(tester, '!b');
    expect(composerDrafts['!a'], isNull);
  });
}
