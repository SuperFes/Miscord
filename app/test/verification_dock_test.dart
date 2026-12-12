import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/verification.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/emoji_verification.dart';
import 'package:miscord/src/widgets/verification_card.dart';
import 'package:miscord/src/widgets/verification_dock.dart';

import 'screenshots/fake_client.dart';

class _FakeFlow implements VerificationFlow {
  final controller = StreamController<VerificationStep>.broadcast();
  final log = <String>[];

  @override
  Stream<VerificationStep> get steps => controller.stream;

  @override
  Future<void> accept() async => log.add('accept');

  @override
  Future<void> confirm() async => log.add('confirm');

  @override
  Future<void> mismatch() async => log.add('mismatch');

  @override
  Future<void> cancel() async => log.add('cancel');
}

const _emoji = [
  VerificationEmoji(symbol: '🐶', name: 'Dog'),
  VerificationEmoji(symbol: '🔑', name: 'Key'),
  VerificationEmoji(symbol: '🎸', name: 'Guitar'),
  VerificationEmoji(symbol: '🌵', name: 'Cactus'),
  VerificationEmoji(symbol: '🚀', name: 'Rocket'),
  VerificationEmoji(symbol: '🍄', name: 'Mushroom'),
  VerificationEmoji(symbol: '⚓', name: 'Anchor'),
];

/// The app with a chat's text field under the dock.
Future<void> _app(WidgetTester tester, VerificationDock dock, {Size size = const Size(1200, 800)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      builder: (context, child) => Stack(
        children: [
          child!,
          Positioned.fill(child: VerificationDockView(dock: dock)),
        ],
      ),
      home: const Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: TextField(key: ValueKey('composer')),
        ),
      ),
    ),
  );
}

EventEntry _request({required String from, required String to, Duration ago = Duration.zero}) => EventEntry(
  id: const ItemId.event(r'$request'),
  sender: from,
  senderName: from == me ? 'Sam' : 'Kai',
  timestampMs: BigInt.from(DateTime.now().subtract(ago).millisecondsSinceEpoch),
  isOwn: from == me,
  editable: false,
  canReply: true,
  highlighted: false,
  content: VerificationRequest(to: to),
  reactions: const [],
  sendState: const SendState.sent(),
  readBy: const [],
  playing: const [],
);

// The generated variant's own name.
typedef VerificationRequest = EntryContent_VerificationRequest;

void main() {
  testWidgets('verifying someone sits to one side: the chat stays usable, and it\'s put aside and back', (
    tester,
  ) async {
    final dock = VerificationDock();
    final flow = _FakeFlow();
    await _app(tester, dock);
    dock.show(flow: Future.value(flow), other: 'Kai', id: 'f1');
    await tester.pump();
    expect(find.text('Verifying Kai'), findsOneWidget);
    expect(find.byType(ModalBarrier), findsNWidgets(1), reason: 'only the app\'s own: no dialog over the chat');

    await tester.enterText(find.byKey(const ValueKey('composer')), 'one sec, verifying');
    expect(find.text('one sec, verifying'), findsOneWidget, reason: 'typed while it\'s up');

    flow.controller.add(const VerificationStep.emojis(_emoji));
    await tester.pump();
    expect(find.text('Dog'), findsOneWidget);

    await tester.tap(find.byTooltip('Put aside'));
    await tester.pump();
    expect(find.text('Verifying Kai'), findsNothing);
    expect(find.text(' · Compare the emoji'), findsOneWidget, reason: 'the pill says it waits on you');

    await tester.tap(find.byKey(const ValueKey('verification-pill')));
    await tester.pump();
    expect(find.text('Dog'), findsOneWidget, reason: 'back as it was');
    await tester.tap(find.text('They match'));
    await tester.pump();
    expect(flow.log, ['confirm']);

    flow.controller.add(const VerificationStep.done());
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pump();
    expect(dock.open, isEmpty);
  });

  testWidgets('the same request shown again is brought back, not shown twice', (tester) async {
    final dock = VerificationDock();
    await _app(tester, dock);
    final first = dock.show(flow: Future.value(_FakeFlow()), other: 'Kai', id: 'f1');
    dock.putAside(first);
    dock.show(flow: Future.value(_FakeFlow()), other: 'Kai', id: 'f1');
    await tester.pump();
    expect(dock.open, hasLength(1));
    expect(first.aside, isFalse);
  });

  testWidgets('switching accounts cancels what\'s still going', (tester) async {
    final dock = VerificationDock();
    final going = _FakeFlow();
    await _app(tester, dock);
    dock.show(flow: Future.value(going), other: 'Kai');
    await tester.pump();
    dock.clear();
    await tester.pump();
    expect(going.log, ['cancel']);
    expect(find.text('Verifying Kai'), findsNothing);
  });

  group('a request in a chat', () {
    Future<void> card(WidgetTester tester, FakeClient client, EventEntry event, String to, VerificationDock dock) =>
        tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.dark),
            home: Scaffold(
              body: VerificationRequestCard(client: client, event: event, to: to, dock: dock),
            ),
          ),
        );

    testWidgets('someone asking us: who, and verifying them from it', (tester) async {
      final client = FakeClient();
      final dock = VerificationDock();
      await card(tester, client, _request(from: '@kai:example.org', to: me), me, dock);
      await tester.pump();
      expect(find.text('Kai wants to verify you'), findsOneWidget);
      expect(client.resumeAsked, [r'$request'], reason: 'just sent: maybe still going');
      await tester.tap(find.text('Verify'));
      await tester.pump();
      expect(client.verifyAsked, ['@kai:example.org'], reason: 'over: a new one');
      expect(dock.open.single.other, 'Kai');
    });

    testWidgets('an old one isn\'t asked after, and says when they\'re verified', (tester) async {
      final client = FakeClient()..verifiedUsers = {'@kai:example.org'};
      await card(
        tester,
        client,
        _request(from: me, to: '@kai:example.org', ago: const Duration(hours: 2)),
        '@kai:example.org',
        VerificationDock(),
      );
      await tester.pump();
      expect(find.textContaining('You asked'), findsOneWidget);
      expect(client.resumeAsked, isEmpty);
      expect(find.text('Verified'), findsOneWidget);
      expect(find.text('Verify'), findsNothing);
    });

    testWidgets('between two others, just what happened', (tester) async {
      final client = FakeClient();
      await card(
        tester,
        client,
        _request(from: '@kai:example.org', to: '@lee:example.org'),
        '@lee:example.org',
        VerificationDock(),
      );
      await tester.pump();
      expect(find.textContaining('Kai asked'), findsOneWidget);
      expect(find.byType(ButtonStyleButton), findsNothing);
    });
  });
}
