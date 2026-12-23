import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/call_window.dart';
import 'package:miscord/src/room_windows.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/room_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshots/fake_client.dart';

Future<void> _home(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: HomeScreen(
        client: FakeClient(),
        media: FixtureMedia(),
        onSessionChanged: () {},
        onLogout: () {},
        initialServer: '!haven',
        initialRoom: '!miscord',
      ),
    ),
  );
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  final windows = RoomWindows.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CallWindow.instance.supported = true;
    windows.fake = true;
  });

  tearDown(() {
    windows.closeAll(forget: true);
    windows.takeRestore((_) => false);
    CallWindow.instance.supported = false;
    windows.fake = false;
  });

  test('which rooms have windows is kept, and only those still ours open again', () async {
    expect(windows.openRoom('!a', 'A'), isTrue);
    expect(windows.openRoom('!b', 'B'), isTrue);
    expect(windows.openRoom('!a', 'A'), isTrue, reason: 'brought forward, not opened twice');
    expect(windows.open, ['!a', '!b']);
    windows.close('!b');
    expect(windows.open, ['!a']);
    await pumpEventQueue();

    // Next start: !a's window opens again, if !a's still ours.
    windows.closeAll();
    await pumpEventQueue();
    await windows.load();
    expect(windows.takeRestore((id) => false), isEmpty, reason: 'left meanwhile');
    await windows.load();
    expect(windows.takeRestore((id) => true), ['!a']);
    expect(windows.takeRestore((id) => true), isEmpty, reason: 'once');
  });

  test('where windows can\'t open, nothing offers them', () {
    CallWindow.instance.supported = false;
    windows.opener = (_) => true;
    expect(windows.canOpenFromMenu, isFalse);
    expect(windows.openRoom('!a', 'A'), isFalse);
    windows.opener = null;
  });

  testWidgets('Shift+click opens a channel in a window of its own, leaving the one on screen', (tester) async {
    await _home(tester);
    expect(tester.widget<RoomView>(find.byType(RoomView)).roomId, '!miscord');
    expect(windows.canOpenFromMenu, isTrue);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.tap(find.text('general').first);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump(const Duration(milliseconds: 300));
    expect(windows.open, ['!general']);
    expect(tester.widget<RoomView>(find.byType(RoomView)).roomId, '!miscord', reason: 'this one stays');

    // A plain click opens it here, as ever.
    await tester.tap(find.text('general').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.widget<RoomView>(find.byType(RoomView)).roomId, '!general');

    // Leaving the account closes its windows.
    await tester.pumpWidget(const SizedBox());
    expect(windows.open, isEmpty);
    expect(windows.opener, isNull);
  });

  test('windows are on under Wayland, and on Windows and X11 only for testers who ask', () {
    expect(CallWindow.wanted('linux', {'WAYLAND_DISPLAY': 'wayland-0'}), isTrue);
    expect(CallWindow.wanted('linux', {'WAYLAND_DISPLAY': 'wayland-0', 'GDK_BACKEND': 'x11'}), isFalse);
    expect(CallWindow.wanted('linux', {'DISPLAY': ':0'}), isFalse);
    expect(CallWindow.wanted('linux', {'WAYLAND_DISPLAY': 'wayland-0', 'MISCORD_SAILFISH': '1'}), isFalse);
    expect(CallWindow.wanted('linux', {'DISPLAY': ':0', CallWindow.triedHere: '1'}), isTrue);
    expect(CallWindow.wanted('windows', {}), isFalse);
    expect(CallWindow.wanted('windows', {CallWindow.triedHere: '1'}), isTrue);
    expect(CallWindow.wanted('macos', {CallWindow.triedHere: '1'}), isFalse);
  });
}
