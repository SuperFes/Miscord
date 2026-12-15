import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/appearance.dart';
import 'package:miscord/src/desktop_theme.dart';
import 'package:miscord/src/screens/settings_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/themes.dart';
import 'package:miscord/src/widgets/avatar.dart' show Avatar;
import 'package:miscord/src/widgets/chat_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the shape is saved and loaded again', () async {
    SharedPreferences.setMockInitialValues({});
    expect((await Appearance.load()).value.shape, ShapeStyle.rounded);
    await (await Appearance.load()).setShape(ShapeStyle.clipped);
    expect((await Appearance.load()).value.shape, ShapeStyle.clipped);
  });

  test('reduce motion is saved and survives changing the accent', () async {
    SharedPreferences.setMockInitialValues({});
    final appearance = await Appearance.load();
    expect(appearance.value.reduceMotion, isFalse);
    await appearance.setReduceMotion(true);
    await appearance.setAccent(AccentSource.desktop);
    expect(appearance.value.reduceMotion, isTrue);
    expect((await Appearance.load()).value.reduceMotion, isTrue);
  });

  test('chat layout is saved, kept in range, and survives changing the accent', () async {
    SharedPreferences.setMockInitialValues({});
    final appearance = await Appearance.load();
    expect(
      (appearance.value.density, appearance.value.chatTextSize, appearance.value.groupSpacing),
      (MessageDensity.cozy, 15.0, 14.0),
    );
    await appearance.setDensity(MessageDensity.compact);
    await appearance.setChatTextSize(18);
    await appearance.setGroupSpacing(4);
    await appearance.setAccent(AccentSource.desktop);
    final again = (await Appearance.load()).value;
    expect((again.density, again.chatTextSize, again.groupSpacing), (MessageDensity.compact, 18.0, 4.0));

    SharedPreferences.setMockInitialValues({
      'appearance.chat_text_size': 99.0,
      'appearance.group_spacing': -3.0,
      'appearance.message_density': 'roomy',
    });
    final odd = (await Appearance.load()).value;
    expect((odd.density, odd.chatTextSize, odd.groupSpacing), (MessageDensity.cozy, 20.0, 0.0));
  });

  test('chat font and saturation are saved, kept in range, and survive changing the accent', () async {
    SharedPreferences.setMockInitialValues({});
    final appearance = await Appearance.load();
    expect((appearance.value.chatFont, appearance.value.saturation), (ChatFont.inter, 1.0));
    await appearance.setChatFont(ChatFont.serif);
    await appearance.setSaturation(0.4);
    await appearance.setAccent(AccentSource.desktop);
    final again = (await Appearance.load()).value;
    expect((again.chatFont, again.saturation), (ChatFont.serif, 0.4));

    SharedPreferences.setMockInitialValues({'appearance.chat_font': 'comic', 'appearance.saturation': 3.0});
    final odd = (await Appearance.load()).value;
    expect((odd.chatFont, odd.saturation), (ChatFont.inter, 1.0));
  });

  test('saturation greys colours by how bright they look', () {
    List<double> apply(double saturation, List<double> rgb) {
      final m = saturationMatrix(saturation);
      return [
        for (var row = 0; row < 3; row++) [for (var i = 0; i < 3; i++) m[row * 5 + i] * rgb[i]].reduce((a, b) => a + b),
      ];
    }

    expect(apply(1, [1, 0, 0]), [closeTo(1, 1e-9), closeTo(0, 1e-9), closeTo(0, 1e-9)]);
    // Grey: pure green looks far brighter than pure blue.
    final green = apply(0, [0, 1, 0]);
    final blue = apply(0, [0, 0, 1]);
    expect(green[0], closeTo(green[2], 1e-9));
    expect(green[0], greaterThan(blue[0] * 5));
    // White stays white at any saturation.
    for (final v in apply(0.3, [1, 1, 1])) {
      expect(v, closeTo(1, 1e-9));
    }
  });

  testWidgets('messages are set in the chat font', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: AppearanceScope(
          appearance: Appearance(const AppearanceSettings(chatFont: ChatFont.mono)),
          child: const Scaffold(body: ChatPreview()),
        ),
      ),
    );
    final text = tester.element(find.text('Thinking around eight.'));
    expect(DefaultTextStyle.of(text).style.fontFamily, 'monospace');
  });

  testWidgets('compact messages put the time and name on every line', (tester) async {
    Future<void> show(AppearanceSettings look) => tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: AppearanceScope(
          appearance: Appearance(look),
          child: const Scaffold(body: ChatPreview()),
        ),
      ),
    );
    await show(const AppearanceSettings());
    // Cozy: Robin's second message joins the first, under one name.
    expect(find.text('Robin'), findsOneWidget);
    expect(find.byType(Avatar), findsNWidgets(2));

    await show(const AppearanceSettings(density: MessageDensity.compact));
    expect(find.text('Robin'), findsNWidgets(2));
    expect(find.byType(Avatar), findsNothing);

    await show(const AppearanceSettings(chatTextSize: 20));
    final text = tester.element(find.text('Thinking around eight.'));
    expect(MediaQuery.textScalerOf(text).scale(15), closeTo(20, 0.01));
  });

  test('an unknown saved shape falls back to rounded', () async {
    SharedPreferences.setMockInitialValues({'appearance.shape': 'wobbly'});
    expect((await Appearance.load()).value.shape, ShapeStyle.rounded);
  });

  test('themes and accents are saved and loaded again', () async {
    SharedPreferences.setMockInitialValues({});
    final first = await Appearance.load();
    expect(first.value.theme, syncTheme);
    await first.setTheme('nord');
    await first.setLightTheme('one-light');
    await first.setAccent(AccentSource.custom, custom: const Color(0xFFEB459E));
    final again = await Appearance.load();
    expect(again.value.theme, 'nord');
    expect(again.value.lightTheme, 'one-light');
    expect(again.value.accent, AccentSource.custom);
    expect(again.value.customAccent, const Color(0xFFEB459E));
    await again.setAccent(AccentSource.desktop);
    expect((await Appearance.load()).value.accent, AccentSource.desktop);
  });

  test('syncing uses a dark and a light theme, and an accent goes on both', () {
    final appearance = Appearance(
      const AppearanceSettings(
        darkTheme: 'dracula',
        lightTheme: 'solarized-light',
        accent: AccentSource.custom,
        customAccent: Color(0xFF00FF00),
      ),
    );
    final themes = appearance.build();
    expect(themes.mode, ThemeMode.system);
    final dark = themes.dark.extension<MiscordColors>()!;
    final light = themes.light.extension<MiscordColors>()!;
    expect(dark.chat, const Color(0xFF282A36));
    expect(light.chat, const Color(0xFFFDF6E3));
    expect(dark.accent, const Color(0xFF00FF00));
    expect(light.accent, const Color(0xFF00FF00));
    expect(dark.onAccent, const Color(0xFF16171D));
    // More contrast, when the system asks for it.
    expect(themes.highDark.extension<MiscordColors>()!.chat, const Color(0xFF000000));
    expect(themes.highLight.extension<MiscordColors>()!.chat, const Color(0xFFFFFFFF));
  });

  test('a picked theme shows whatever the desktop is, and unknown ones fall back', () {
    expect(Appearance(const AppearanceSettings(theme: 'catppuccin-latte')).build().mode, ThemeMode.light);
    final missing = Appearance(const AppearanceSettings(theme: 'gone')).build();
    expect(missing.mode, ThemeMode.dark);
    expect(missing.dark.extension<MiscordColors>()!.chat, MiscordColors.dark.chat);
  });

  test('the desktop accent follows the desktop', () {
    final desktop = DesktopTheme();
    final appearance = Appearance(const AppearanceSettings(accent: AccentSource.desktop), desktop);
    var changes = 0;
    appearance.addListener(() => changes++);
    expect(appearance.accentOverride, isNull);
    desktop.value = const Color(0xFF3584E4);
    expect(changes, 1);
    expect(appearance.build().dark.extension<MiscordColors>()!.accent, const Color(0xFF3584E4));
  });

  test('every built-in theme reads well', () {
    for (final theme in builtInThemes) {
      final c = theme.colors;
      // Solarized is low contrast by design, at about 4.1.
      expect(contrast(c.text, c.chat), greaterThan(4), reason: '${theme.name} text');
      expect(contrast(c.textMuted, c.chat), greaterThan(3), reason: '${theme.name} muted text');
      expect(contrast(c.onAccent, c.accent), greaterThan(3), reason: '${theme.name} accent');
      // A gradient's text reads on every part of it, not only its average.
      for (final color in c.wash?.colors ?? const <Color>[]) {
        expect(contrast(c.text, color), greaterThan(7), reason: '${theme.name} text on $color');
        expect(contrast(c.textMuted, color), greaterThan(3), reason: '${theme.name} muted text on $color');
      }
      // Surfaces step away from the conversation in order.
      if (theme.brightness == Brightness.dark) {
        expect(c.rail.computeLuminance(), lessThanOrEqualTo(c.sidebar.computeLuminance()), reason: theme.name);
        // Black backgrounds (high contrast) stay black throughout.
        expect(c.sidebar.computeLuminance(), lessThanOrEqualTo(c.chat.computeLuminance()), reason: theme.name);
      } else {
        expect(c.rail.computeLuminance(), lessThan(c.chat.computeLuminance()), reason: theme.name);
      }
    }
    expect(builtInThemes.map((t) => t.id).toSet(), hasLength(builtInThemes.length));
  });

  test('theme files need a background, foreground and accent', () {
    final theme = AppTheme.fromJson(
      'file:mine.json',
      '{"name": "Mine", "colors": {"background": "#101820", "foreground": "#F2AA4C", "accent": "#F2AA4C", '
          '"mention": "#ff0000", "rail": "#000000", "nonsense": "blue"}}',
    )!;
    expect(theme.name, 'Mine');
    expect(theme.brightness, Brightness.dark);
    expect(theme.colors.chat, const Color(0xFF101820));
    expect(theme.colors.rail, const Color(0xFF000000));
    expect(theme.colors.mention, const Color(0xFFFF0000));
    expect(AppTheme.fromJson('x', '{"colors": {"background": "#ffffff"}}'), isNull);
    expect(AppTheme.fromJson('x', 'not json'), isNull);
    expect(AppTheme.fromJson('x', '[]'), isNull);
  });

  test('a theme file can have a gradient, and its background is then optional', () {
    final theme = AppTheme.fromJson(
      'file:wash.json',
      '{"name": "Wash", "gradient": ["#200020", "#002020", "bad", 4], '
          '"colors": {"foreground": "#ffffff", "accent": "#ff8800"}}',
    )!;
    final c = theme.colors;
    expect(c.wash!.colors, const [Color(0xFF200020), Color(0xFF002020)]);
    expect(theme.brightness, Brightness.dark);
    // The panes veil the wash; everything else stays solid.
    expect(c.chatFill.a, 0);
    expect(c.railFill.a, lessThan(1));
    expect(c.chat.a, 1);
    expect(c.rail.a, 1);
    // An accent of the user's keeps the gradient.
    expect(c.withAccent(const Color(0xFF00FF00)).wash, c.wash);
    // One colour isn't a gradient.
    expect(
      AppTheme.fromJson('x', '{"gradient": ["#000000"], "colors": {"foreground": "#ffffff", "accent": "#ff8800"}}'),
      isNull,
    );
    expect(AppTheme.miscordDark.colors.wash, isNull);
    expect(AppTheme.miscordDark.colors.chatFill, AppTheme.miscordDark.colors.chat);
  });

  test('pastel colours are darkened on light backgrounds until readable', () {
    const pastel = Color(0xFF7FB8F4);
    final onLight = legible(pastel, const Color(0xFFFFFFFF));
    expect(contrast(onLight, const Color(0xFFFFFFFF)), greaterThanOrEqualTo(3));
    expect(hueDistance(onLight, pastel), lessThan(2));
    expect(legible(pastel, const Color(0xFF1B1C22)), pastel);
  });

  test('a server colour is pulled towards the theme but keeps its hue', () {
    const neon = Color(0xFF00FF40);
    const pastel = Color(0xFFC6A0F6);
    final mixed = harmonize(neon, pastel);
    expect(hueDistance(mixed, neon), lessThanOrEqualTo(15.5));
    expect(HSLColor.fromColor(mixed).lightness, greaterThan(HSLColor.fromColor(neon).lightness));
    expect(harmonize(pastel, pastel), pastel);
  });

  test('desktop accents are read from the portal, GNOME and Plasma', () {
    expect(
      portalAccent(DBusVariant(DBusStruct([DBusDouble(1), DBusDouble(0.5), DBusDouble(0)]))),
      const Color(0xFFFF8000),
    );
    expect(portalAccent(DBusStruct([DBusDouble(-1), DBusDouble(-1), DBusDouble(-1)])), isNull);
    expect(portalAccent(const DBusUint32(1)), isNull);
    expect(gnomeAccent('teal'), const Color(0xFF2190A4));
    expect(gnomeAccent('beige'), isNull);
    expect(kdeAccent('[General]\nColorScheme=BreezeDark\nAccentColor=61,174,233\n'), const Color(0xFF3DAEE9));
    expect(kdeAccent('[Colors:Selection]\nBackgroundNormal=1,2,3\n'), const Color(0xFF010203));
    expect(kdeAccent('[General]\nAccentColor=nope\n'), isNull);
  });

  testWidgets('picking a shape changes the theme', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final appearance = Appearance();
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: appearance,
        builder: (context, _) => MaterialApp(
          theme: buildTheme(Brightness.dark, shape: appearance.value.shape),
          home: Scaffold(
            body: SingleChildScrollView(child: AppearanceSection(appearance: appearance)),
          ),
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('Squircle'), 200);
    await tester.tap(find.text('Squircle'));
    await tester.pump();
    // MaterialApp eases from one theme to the next.
    await tester.pump(const Duration(milliseconds: 300));
    expect(appearance.value.shape, ShapeStyle.squircle);
    final context = tester.element(find.byType(AppearanceSection));
    expect(context.shapes.style, ShapeStyle.squircle);
    expect(context.shapes.control(), isA<ContinuousRectangleBorder>());
  });

  test('every style gives every shape', () {
    for (final style in ShapeStyle.values) {
      final s = MiscordShapes(style);
      for (final border in [
        s.avatar(40),
        s.icon(48),
        s.icon(48, active: true),
        s.control(),
        s.field(),
        s.surface(),
        s.corners(const BorderRadius.vertical(top: Radius.circular(8))),
      ]) {
        expect(border.getOuterPath(const Rect.fromLTWH(0, 0, 40, 40)).getBounds().isEmpty, isFalse);
      }
    }
  });

  testWidgets('picking themes while syncing sets the dark or light one', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final appearance = Appearance();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SingleChildScrollView(child: AppearanceSection(appearance: appearance)),
        ),
      ),
    );
    expect(find.text('WHEN IT\'S DARK'), findsOneWidget);
    await tester.tap(find.text('Nord'));
    await tester.scrollUntilVisible(find.text('Gruvbox Light'), 200);
    await tester.tap(find.text('Gruvbox Light'));
    await tester.pump();
    expect(appearance.value.darkTheme, 'nord');
    expect(appearance.value.lightTheme, 'gruvbox-light');
    expect(appearance.value.theme, syncTheme);

    // Turning sync off keeps the theme showing (dark here), and picks set it.
    await tester.scrollUntilVisible(find.text('Sync with desktop'), -200);
    await tester.tap(find.text('Sync with desktop'));
    await tester.pump();
    expect(appearance.value.theme, 'nord');
    expect(find.text('DARK'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Gruvbox Light'), 200);
    await tester.tap(find.text('Gruvbox Light'));
    await tester.pump();
    expect(appearance.value.theme, 'gruvbox-light');
  });

  testWidgets('the desktop accent is offered only when there is one', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final desktop = DesktopTheme();
    final appearance = Appearance(const AppearanceSettings(), desktop);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SingleChildScrollView(child: AppearanceSection(appearance: appearance)),
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('Your desktop\'s'), 200);
    expect(find.text('Your desktop doesn\'t share an accent colour.'), findsOneWidget);
    desktop.value = const Color(0xFFE62D42);
    await tester.pump();
    expect(find.text('Your desktop doesn\'t share an accent colour.'), findsNothing);
    await tester.tap(find.text('Your desktop\'s'));
    await tester.pump();
    expect(appearance.value.accent, AccentSource.desktop);

    await tester.tap(find.text('Your own'));
    await tester.pump();
    expect(appearance.value.accent, AccentSource.custom);
    // Started from the accent as shown, made readable under white.
    final shown = hexColor(legibleAccent(MiscordColors.dark.accent).$1);
    await tester.enterText(find.widgetWithText(TextField, shown), '#123456');
    expect(appearance.value.customAccent, const Color(0xFF123456));
  });
}
