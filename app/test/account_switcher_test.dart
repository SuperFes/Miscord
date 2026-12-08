import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/background_accounts.dart' show Waiting;
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/session_store.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/account_switcher.dart';
import 'package:miscord/src/widgets/user_panel.dart';

void main() {
  final switched = <String>[];
  var added = 0;
  setUp(() {
    switched.clear();
    added = 0;
  });

  final orders = <List<String>>[];
  setUp(orders.clear);

  AccountChoices choices({Map<String, Waiting> waiting = const {}}) => AccountChoices(
    current: '',
    accounts: const [
      AccountInfo(id: '', userId: '@me:example.org', name: 'Me'),
      AccountInfo(id: 'b2', userId: '@me:work.example'),
    ],
    onSwitch: switched.add,
    onAdd: () => added++,
    waiting: waiting,
    onReorder: orders.add,
  );

  Widget app(Widget child, {Size size = const Size(400, 800)}) => MediaQuery(
    data: MediaQueryData(size: size),
    child: MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(body: child),
    ),
  );

  testWidgets('the accounts, the open one ticked; another switches, and Add adds', (tester) async {
    await tester.pumpWidget(app(AccountList(choices: choices())));
    expect(find.text('Me'), findsOneWidget);
    expect(find.text('@me:example.org'), findsOneWidget, reason: 'its ID under its name');
    expect(find.text('@me:work.example'), findsOneWidget, reason: 'no name: its ID alone');
    expect(
      find.descendant(of: find.byKey(const ValueKey('account-')), matching: find.byIcon(Icons.check_rounded)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const ValueKey('account-b2')), matching: find.byIcon(Icons.check_rounded)),
      findsNothing,
    );

    await tester.tap(find.text('Me'));
    expect(switched, isEmpty, reason: 'already open');
    await tester.tap(find.text('@me:work.example'));
    expect(switched, ['b2']);
    await tester.tap(find.text('Add account'));
    expect(added, 1);
  });

  testWidgets('on a phone it comes up from the bottom, and goes before switching', (tester) async {
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) =>
              TextButton(onPressed: () => showAccountSwitcher(context, choices()), child: const Text('open')),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Switch accounts'), findsOneWidget);
    await tester.tap(find.text('@me:work.example'));
    await tester.pumpAndSettle();
    expect(switched, ['b2']);
    expect(find.byType(BottomSheet), findsNothing);
  });

  group('the profile box', () {
    var asked = 0;
    setUp(() => asked = 0);

    Widget panel() => app(
      Align(
        alignment: Alignment.bottomCenter,
        child: UserPanel(
          userId: '@me:example.org',
          profile: const Profile(userId: '@me:example.org', displayName: 'Me'),
          verified: true,
          onVerify: () {},
          onLogout: () {},
          onSwitchAccount: () => asked++,
        ),
      ),
    );

    testWidgets('swiped up, it brings the accounts; a nudge doesn\'t', (tester) async {
      await tester.pumpWidget(panel());
      await tester.timedDrag(find.text('Me'), const Offset(0, -10), const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(asked, 0);
      await tester.drag(find.text('Me'), const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(asked, 1);
    });

    testWidgets('a long-press on the avatar and name, or its menu, brings them too', (tester) async {
      await tester.pumpWidget(panel());
      await tester.longPress(find.text('Me'));
      expect(asked, 1);
      await tester.tap(find.byTooltip('User settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Switch accounts'));
      await tester.pumpAndSettle();
      expect(asked, 2);
    });
  });

  test('accounts in the order they were put in; those it misses after, as they were', () {
    expect(Accounts.ordered(['', 'a', 'b', 'c'], ['c', '', 'gone']), ['c', '', 'a', 'b']);
    expect(Accounts.ordered(['', 'a'], []), ['', 'a']);
  });

  testWidgets('accounts are dragged into another order by the handle', (tester) async {
    await tester.pumpWidget(app(AccountList(choices: choices())));
    final handle = find.descendant(
      of: find.byKey(const ValueKey('order-b2')),
      matching: find.byIcon(Icons.drag_indicator_rounded),
    );
    final gesture = await tester.startGesture(tester.getCenter(handle));
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(orders, [
      ['b2', ''],
    ]);
    expect(
      tester.getTopLeft(find.text('@me:work.example')).dy,
      lessThan(tester.getTopLeft(find.text('Me')).dy),
      reason: 'shown at once',
    );
  });

  testWidgets('on the rail, the open account, the others\' mentions on it, one tap from them', (tester) async {
    await tester.pumpWidget(
      app(AccountRailButton(choices: choices(waiting: {'b2': const Waiting(mentions: 3, unread: true)}))),
    );
    expect(find.text('M'), findsOneWidget, reason: 'its initials, no picture kept');
    expect(find.text('3'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('account-rail')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tap(find.text('@me:work.example'));
    await tester.pumpAndSettle();
    expect(switched, ['b2']);
  });
}
