import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/verification.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/emoji_verification.dart';

class _FakeFlow implements VerificationFlow {
  @override
  String? get flowId => null;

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
  Future<void> compareEmoji() async => log.add('compareEmoji');

  @override
  Future<void> cancel() async => log.add('cancel');
}

const emoji = [
  VerificationEmoji(symbol: '🐶', name: 'Dog'),
  VerificationEmoji(symbol: '🔑', name: 'Key'),
  VerificationEmoji(symbol: '🎸', name: 'Guitar'),
  VerificationEmoji(symbol: '🌵', name: 'Cactus'),
  VerificationEmoji(symbol: '🚀', name: 'Rocket'),
  VerificationEmoji(symbol: '🍄', name: 'Mushroom'),
  VerificationEmoji(symbol: '⚓', name: 'Anchor'),
];

Future<_FakeFlow> _open(WidgetTester tester, {Stream<bool>? trusted, Future<bool>? canVouch}) async {
  final flow = _FakeFlow();
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) =>
                EmojiVerificationDialog(flow: Future.value(flow), other: 'Pixel', trusted: trusted, canVouch: canVouch),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  // The waiting spinner never settles.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return flow;
}

void main() {
  testWidgets('verifying this session: a match says so once it\'s trusted, and why not when it isn\'t', (tester) async {
    final trust = StreamController<bool>.broadcast();
    final flow = await _open(tester, trusted: trust.stream);
    flow.controller.add(const VerificationStep.done());
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Waiting for your other session to vouch'), findsOneWidget);
    trust.add(false);
    trust.add(true);
    await tester.pump();
    expect(find.textContaining('Your sessions trust each other'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Never trusted: the recovery key is the way.
    final again = await _open(tester, trusted: const Stream.empty());
    again.controller.add(const VerificationStep.done());
    await tester.pump();
    await tester.pump(EmojiVerificationDialog.trustWait);
    expect(find.textContaining('still isn\'t trusted'), findsOneWidget);
    expect(find.textContaining('recovery key'), findsOneWidget);
  });

  testWidgets('a request that came in: accepted, compared, confirmed, done', (tester) async {
    final flow = await _open(tester);
    flow.controller.add(const VerificationStep.incoming());
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Accept'));
    await tester.pump();
    expect(flow.log, ['accept']);

    flow.controller.add(const VerificationStep.emojis(emoji));
    await tester.pump();
    await tester.pump();
    for (final e in emoji) {
      expect(find.text(e.symbol), findsOneWidget);
      expect(find.text(e.name), findsOneWidget);
    }
    await tester.tap(find.text('They match'));
    await tester.pump();
    expect(flow.log, ['accept', 'confirm']);

    flow.controller.add(const VerificationStep.confirmed());
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Waiting for Pixel'), findsOneWidget);
    flow.controller.add(const VerificationStep.done());
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Verified.'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(EmojiVerificationDialog), findsNothing);
    expect(flow.log, ['accept', 'confirm'], reason: 'nothing cancelled after it was done');
  });

  testWidgets('a QR code for their phone to scan: confirmed once scanned, or emoji instead', (tester) async {
    final flow = await _open(tester);
    flow.controller.add(VerificationStep.showQr(modules: List.generate(21 * 21, (i) => i.isEven), width: 21));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('verification qr')), findsOneWidget);
    expect(find.textContaining('Scan this code with Pixel'), findsOneWidget);
    await tester.tap(find.text('Compare emoji instead'));
    await tester.pump();
    expect(flow.log, ['compareEmoji']);

    flow.controller.add(const VerificationStep.qrScanned());
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Does Pixel say it worked?'), findsOneWidget);
    await tester.tap(find.text('It worked'));
    await tester.pump();
    expect(flow.log, ['compareEmoji', 'confirm']);
  });

  testWidgets('a scan that didn\'t work stops it', (tester) async {
    final flow = await _open(tester);
    flow.controller.add(const VerificationStep.qrScanned());
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('It didn\'t'));
    await tester.pump();
    expect(flow.log, ['mismatch']);
  });

  testWidgets('emoji that don\'t match stop it', (tester) async {
    final flow = await _open(tester);
    flow.controller.add(const VerificationStep.emojis(emoji));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('They don\'t match'));
    await tester.pump();
    expect(flow.log, ['mismatch']);
    flow.controller.add(const VerificationStep.cancelled('The short auth string did not match'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('did not match'), findsOneWidget);
  });

  testWidgets('closing while it waits cancels it, so the other side knows', (tester) async {
    final waiting = await _open(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(waiting.log, ['cancel']);
  });

  testWidgets('a request this session can\'t vouch for says so, rather than matching emoji for nothing', (
    tester,
  ) async {
    final flow = await _open(tester, canVouch: Future.value(false));
    flow.controller.add(const VerificationStep.incoming());
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('can\'t vouch for it'), findsOneWidget);
    expect(find.text('Accept'), findsNothing);
    await tester.tap(find.text('Decline'));
    await tester.pump();
    expect(flow.log, ['cancel']);
  });
}
