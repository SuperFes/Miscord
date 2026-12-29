import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/streamer_mode.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/streamer_mode_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: StreamerScope(
    child: Material(child: SingleChildScrollView(child: child)),
  ),
);

class _Id extends StatelessWidget {
  const _Id();

  @override
  Widget build(BuildContext context) => Text(streamerId(context, '@kai:nerd.haven'));
}

void main() {
  final mode = StreamerMode.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mode.reset();
  });

  test('streaming apps are found by their programs\' names, any case', () {
    expect(streamingAppIn(['firefox', 'obs']), 'OBS');
    expect(streamingAppIn(['Streamlabs OBS']), 'Streamlabs');
    expect(streamingAppIn(['xsplit.core', 'steam']), 'XSplit');
    expect(streamingAppIn(['firefox', 'obsidian', 'kobs']), isNull);
  });

  test('sharing a screen turns it on by itself, and stopping turns it off', () {
    final call = Object();
    mode.sharingScreen(call, true);
    expect(mode.on, isTrue);
    expect(mode.hiding(StreamerHides.personal), isTrue);
    mode.sharingScreen(call, false);
    expect(mode.on, isFalse);
  });

  test('turned on by hand, it stays on when the stream ends', () {
    final call = Object();
    mode.set(true);
    mode.sharingScreen(call, true);
    mode.sharingScreen(call, false);
    expect(mode.on, isTrue);
  });

  test('a streaming app turns it on while it runs', () {
    mode.programsFound(['code', 'obs64']);
    expect(mode.on, isTrue);
    expect(mode.streamingApp, 'OBS');
    mode.programsFound(['code']);
    expect(mode.on, isFalse);
  });

  test('nothing turns it on when that isn\'t chosen, or when asked first', () {
    mode.setTrigger(StreamerTrigger.streamingApp, false);
    mode.programsFound(['obs']);
    expect(mode.on, isFalse);

    mode.setAskFirst(true);
    mode.sharingScreen(Object(), true);
    expect(mode.on, isFalse, reason: 'asked, not yet answered');
  });

  test('each thing it hides is its own choice, and notifications stay quiet', () {
    mode.set(true);
    mode.setHides(StreamerHides.links, false);
    expect(mode.hiding(StreamerHides.links), isFalse);
    expect(mode.hiding(StreamerHides.messages), isTrue);
    expect(mode.silencing, isTrue);
    mode.setQuiet(false);
    expect(mode.silencing, isFalse);
    mode.set(false);
    expect(mode.hiding(StreamerHides.messages), isFalse);
  });

  test('a masked ID keeps its sigil and nothing else', () {
    expect(maskedId('@kai:nerd.haven'), '@••••••:••••');
    expect(maskedId('#general:nerd.haven'), '#••••••:••••');
  });

  testWidgets('IDs and links are hidden while it\'s on, a link shown when tapped', (tester) async {
    await tester.pumpWidget(
      _app(
        const Column(
          children: [
            _Id(),
            StreamerHidden(what: StreamerHides.links, child: Text('https://miscord.me/invite/secret')),
          ],
        ),
      ),
    );
    expect(find.text('@kai:nerd.haven'), findsOneWidget);
    expect(find.text('https://miscord.me/invite/secret'), findsOneWidget);

    mode.set(true);
    await tester.pump();
    expect(find.text('@kai:nerd.haven'), findsNothing);
    expect(find.text('@••••••:••••'), findsOneWidget);
    expect(find.text('https://miscord.me/invite/secret'), findsNothing);
    expect(find.text('Hidden while streaming'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('streamer-hidden')));
    await tester.pump();
    expect(find.text('https://miscord.me/invite/secret'), findsOneWidget);

    mode.set(false);
    await tester.pump();
    expect(find.text('@kai:nerd.haven'), findsOneWidget);
  });

  testWidgets('the settings turn it on and choose what it hides', (tester) async {
    await tester.pumpWidget(_app(StreamerModeSettings()));
    await tester.tap(find.byKey(const ValueKey('streamer-on')));
    await tester.pump();
    expect(mode.on, isTrue);

    await tester.tap(find.byKey(const ValueKey('streamer-hide-messages')));
    await tester.pump();
    expect(mode.hides, isNot(contains(StreamerHides.messages)));

    await tester.tap(find.byKey(const ValueKey('streamer-when-sharing')));
    await tester.pump();
    expect(mode.triggers, isNot(contains(StreamerTrigger.screenShare)));
    expect((await SharedPreferences.getInstance()).getStringList('streamer.triggers'), isNot(contains('screenShare')));
  });
}
