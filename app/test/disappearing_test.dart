import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/disappearing.dart';
import 'package:miscord/src/l10n.dart';
import 'package:miscord/src/theme.dart';

class _Source implements OpenedOnceSource {
  _Source(this.kept);
  final List<String> kept;
  final sent = <(String, String)>[];

  @override
  Future<List<String>> opened() async => kept;

  @override
  Future<void> open(String roomId, String eventId) async => sent.add((roomId, eventId));
}

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  localizationsDelegates: L.localizationsDelegates,
  supportedLocales: L.supportedLocales,
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('timers are named as people say them', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    const minute = 60 * 1000;
    expect(disappearingLabel(context, 0), 'Off');
    expect(disappearingLabel(context, 5 * minute), '5 minutes');
    expect(disappearingLabel(context, 60 * minute), '1 hour');
    expect(disappearingLabel(context, 24 * 60 * minute), '1 day');
    expect(disappearingLabel(context, 7 * 24 * 60 * minute), '1 week');
    expect(disappearingLabel(context, 28 * 24 * 60 * minute), '4 weeks');
  });

  test("what's due is gone, and the soonest still to come says when to look again", () {
    final now = DateTime.fromMillisecondsSinceEpoch(10000);
    expect(isGone(null, now: now), isFalse);
    expect(isGone(BigInt.from(9000), now: now), isTrue);
    expect(isGone(BigInt.from(10000), now: now), isTrue);
    expect(isGone(BigInt.from(11000), now: now), isFalse);
    expect(
      nextGone([null, BigInt.from(9000), BigInt.from(15000), BigInt.from(12000)], now: now),
      const Duration(seconds: 2),
    );
    expect(nextGone([null, BigInt.from(9000)], now: now), isNull);
  });

  test('opened ones are known from the account, and opening one says so', () async {
    final source = _Source(['\$old']);
    final opened = OpenedOnce(source);
    await Future<void>.delayed(Duration.zero);
    expect(opened.has('\$old'), isTrue);
    expect(opened.has('\$new'), isFalse);
    await opened.open('!room', '\$new');
    expect(opened.has('\$new'), isTrue);
    expect(source.sent, [('!room', '\$new')]);
  });

  testWidgets("a view-once picture opens with a tap, then doesn't; ours never does", (tester) async {
    var opens = 0;
    Future<void> show({required bool own, required bool opened}) =>
        tester.pumpWidget(_app(ViewOnceCard(video: false, own: own, opened: opened, onOpen: () => opens++)));
    await show(own: false, opened: false);
    expect(find.text('Photo · view once'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('view-once')));
    expect(opens, 1);

    await show(own: false, opened: true);
    expect(find.text('Opened'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('view-once')));
    expect(opens, 1);

    await show(own: true, opened: false);
    expect(find.text('You sent a view-once photo'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('view-once')));
    expect(opens, 1);
  });
}
