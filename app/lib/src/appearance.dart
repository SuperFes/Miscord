import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'desktop_theme.dart';
import 'dirs.dart';
import 'message_header.dart';
import 'theme.dart';
import 'themes.dart';
import 'l10n.dart';
import 'widgets/avatar.dart' show parseHexColor;
import 'window_title.dart';
import 'sailfish.dart' show isSailfish;

const _shapeKey = 'appearance.shape';
const _themeKey = 'appearance.theme';
const _darkThemeKey = 'appearance.dark_theme';
const _lightThemeKey = 'appearance.light_theme';
const _accentKey = 'appearance.accent';
const _reduceMotionKey = 'appearance.reduce_motion';
const _effectsKey = 'appearance.message_effects';
const _chatTextSizeKey = 'appearance.chat_text_size';
const _densityKey = 'appearance.message_density';
const _groupSpacingKey = 'appearance.group_spacing';
const _chatFontKey = 'appearance.chat_font';
const _saturationKey = 'appearance.saturation';
const _cozyHeaderKey = 'appearance.header_cozy';
const _compactHeaderKey = 'appearance.header_compact';
const _clockKey = 'appearance.clock';
const _secondsKey = 'appearance.clock_seconds';
const _hiddenFlairKey = 'appearance.hidden_flair';
const _otherHeadersKey = 'appearance.headers_other';
const _backgroundsKey = 'appearance.channel_backgrounds';
const _titlePartsKey = 'appearance.title_parts';

/// How messages are laid out: Discord's cozy (avatars, names above the
/// text) or compact (one line each, name beside the text).
enum MessageDensity { cozy, compact }

/// The chat's text sizes there are to pick from, in logical pixels.
const chatTextSizes = (min: 12.0, standard: 15.0, max: 20.0);

/// Space above each group of messages, in logical pixels.
const groupSpacings = (min: 0.0, standard: 14.0, max: 24.0);

/// The typeface messages are set in: Miscord's own, or one of the
/// system's, found by the generic names Android and fontconfig both know.
enum ChatFont {
  inter('Inter'),
  sans('sans-serif'),
  serif('serif'),
  mono('monospace');

  const ChatFont(this.family);

  String get label => switch (this) {
    ChatFont.inter => words.inter,
    ChatFont.sans => words.yourSystems,
    ChatFont.serif => words.serif,
    ChatFont.mono => words.monospace,
  };
  final String family;
}

/// The theme setting that follows the desktop between a dark and a light
/// theme.
const syncTheme = 'sync';

/// Where the accent colour comes from.
enum AccentSource { theme, desktop, custom }

/// Which channel backgrounds are shown: all, only those set for yourself,
/// or none.
enum ShownBackgrounds { all, mine, none }

/// How the app looks on this device.
@immutable
class AppearanceSettings {
  const AppearanceSettings({
    this.shape = ShapeStyle.rounded,
    this.theme = syncTheme,
    this.darkTheme = 'miscord-dark',
    this.lightTheme = 'miscord-light',
    this.accent = AccentSource.theme,
    this.customAccent,
    this.reduceMotion = false,
    this.effects = true,
    this.chatTextSize = 15,
    this.density = MessageDensity.cozy,
    this.groupSpacing = 14,
    this.chatFont = ChatFont.inter,
    this.saturation = 1,
    this.cozyHeader = HeaderLayout.cozy,
    this.compactHeader = HeaderLayout.compact,
    this.clock = const ClockLook(),
    this.hiddenFlair = const {},
    this.backgrounds = ShownBackgrounds.all,
    this.titleParts = TitlePart.standard,
  });

  final ShapeStyle shape;

  /// A theme's id, or [syncTheme] to follow the desktop.
  final String theme;

  /// The themes used while following the desktop.
  final String darkTheme;
  final String lightTheme;
  final AccentSource accent;
  final Color? customAccent;

  /// Keeps things still, such as avatar decorations, as the system's
  /// reduce-motion setting does.
  final bool reduceMotion;

  /// Plays message effects (`/confetti` and the rest) as they come in;
  /// [reduceMotion] stops them too.
  final bool effects;

  /// Messages' text size, in logical pixels; names and times follow it.
  final double chatTextSize;
  final MessageDensity density;

  /// Space above each group of messages.
  final double groupSpacing;
  final ChatFont chatFont;

  /// How much colour the whole app keeps, from 0 (grey) to 1 (all of it).
  final double saturation;

  /// The line above each message, cozy, and beside it, compact.
  final HeaderLayout cozyHeader;
  final HeaderLayout compactHeader;

  /// 12 or 24 hours, and seconds, for every time shown.
  final ClockLook clock;

  /// The flair other people chose that isn't shown here.
  final Set<Flair> hiddenFlair;

  /// Which channel backgrounds are shown.
  final ShownBackgrounds backgrounds;

  /// What the window's title says (desktops; this device's own).
  final Set<TitlePart> titleParts;

  /// The header for the [density] in use.
  HeaderLayout get header => density == MessageDensity.compact ? compactHeader : cozyHeader;

  bool showsFlair(Flair flair) => !hiddenFlair.contains(flair);

  AppearanceSettings copyWith({
    ShapeStyle? shape,
    String? theme,
    String? darkTheme,
    String? lightTheme,
    AccentSource? accent,
    Color? customAccent,
    bool? reduceMotion,
    bool? effects,
    double? chatTextSize,
    MessageDensity? density,
    double? groupSpacing,
    ChatFont? chatFont,
    double? saturation,
    HeaderLayout? cozyHeader,
    HeaderLayout? compactHeader,
    ClockLook? clock,
    Set<Flair>? hiddenFlair,
    ShownBackgrounds? backgrounds,
    Set<TitlePart>? titleParts,
  }) => AppearanceSettings(
    shape: shape ?? this.shape,
    theme: theme ?? this.theme,
    darkTheme: darkTheme ?? this.darkTheme,
    lightTheme: lightTheme ?? this.lightTheme,
    accent: accent ?? this.accent,
    customAccent: customAccent ?? this.customAccent,
    reduceMotion: reduceMotion ?? this.reduceMotion,
    effects: effects ?? this.effects,
    chatTextSize: chatTextSize ?? this.chatTextSize,
    density: density ?? this.density,
    groupSpacing: groupSpacing ?? this.groupSpacing,
    chatFont: chatFont ?? this.chatFont,
    saturation: saturation ?? this.saturation,
    cozyHeader: cozyHeader ?? this.cozyHeader,
    compactHeader: compactHeader ?? this.compactHeader,
    clock: clock ?? this.clock,
    hiddenFlair: hiddenFlair ?? this.hiddenFlair,
    backgrounds: backgrounds ?? this.backgrounds,
    titleParts: titleParts ?? this.titleParts,
  );
}

/// The appearance settings, the themes there are to pick from and the
/// desktop's accent; [build] turns them into the app's themes.
class Appearance extends ValueNotifier<AppearanceSettings> {
  Appearance([super.settings = const AppearanceSettings(), this.desktop]) {
    desktop?.addListener(notifyListeners);
  }

  final DesktopTheme? desktop;

  /// Whether this is a phone. Phones and computers each keep their own
  /// message headers in the account, as a line laid out for a wide window
  /// is too much for a phone's.
  bool phone = Platform.isAndroid || Platform.isIOS || isSailfish;

  String get _headersHere => phone ? 'phone' : 'desktop';
  String get _headersThere => phone ? 'desktop' : 'phone';

  /// The other kind's headers as the account last had them, sent back as
  /// they were.
  Object? _otherHeaders;

  /// Themes read from files in the themes folder.
  List<AppTheme> custom = const [];

  List<AppTheme> get themes => [...builtInThemes, ...custom];

  /// The saved choices; defaults for any there are none of or that can't be read.
  static Future<Appearance> load({DesktopTheme? desktop}) async {
    var settings = const AppearanceSettings();
    try {
      final prefs = await SharedPreferences.getInstance();
      final accent = prefs.getString(_accentKey);
      final custom = accent == null ? null : parseHexColor(accent);
      settings = AppearanceSettings(
        shape: ShapeStyle.values.asNameMap()[prefs.getString(_shapeKey)] ?? ShapeStyle.rounded,
        theme: prefs.getString(_themeKey) ?? syncTheme,
        darkTheme: prefs.getString(_darkThemeKey) ?? 'miscord-dark',
        lightTheme: prefs.getString(_lightThemeKey) ?? 'miscord-light',
        accent: custom != null ? AccentSource.custom : AccentSource.values.asNameMap()[accent] ?? AccentSource.theme,
        customAccent: custom,
        reduceMotion: prefs.getBool(_reduceMotionKey) ?? false,
        effects: prefs.getBool(_effectsKey) ?? true,
        chatTextSize: (prefs.getDouble(_chatTextSizeKey) ?? chatTextSizes.standard).clamp(
          chatTextSizes.min,
          chatTextSizes.max,
        ),
        density: MessageDensity.values.asNameMap()[prefs.getString(_densityKey)] ?? MessageDensity.cozy,
        groupSpacing: (prefs.getDouble(_groupSpacingKey) ?? groupSpacings.standard).clamp(
          groupSpacings.min,
          groupSpacings.max,
        ),
        chatFont: ChatFont.values.asNameMap()[prefs.getString(_chatFontKey)] ?? ChatFont.inter,
        saturation: (prefs.getDouble(_saturationKey) ?? 1).clamp(0, 1),
        cozyHeader: HeaderLayout.decode(prefs.getString(_cozyHeaderKey), HeaderLayout.cozy),
        compactHeader: HeaderLayout.decode(prefs.getString(_compactHeaderKey), HeaderLayout.compact),
        clock: ClockLook(
          style: ClockStyle.byKey[prefs.getString(_clockKey)] ?? ClockStyle.system,
          seconds: prefs.getBool(_secondsKey) ?? false,
        ),
        hiddenFlair: decodeFlair(prefs.getString(_hiddenFlairKey)),
        backgrounds: ShownBackgrounds.values.asNameMap()[prefs.getString(_backgroundsKey)] ?? ShownBackgrounds.all,
        titleParts: TitlePart.decode(prefs.getString(_titlePartsKey)),
      );
    } catch (e) {
      debugPrint('appearance: $e');
    }
    final appearance = Appearance(settings, desktop);
    try {
      final other = (await SharedPreferences.getInstance()).getString(_otherHeadersKey);
      if (other != null) appearance._otherHeaders = jsonDecode(other);
    } catch (e) {
      debugPrint('appearance: $e');
    }
    await appearance.loadThemeFiles();
    return appearance;
  }

  /// Reads the `.json` themes in the themes folder; ones that can't be read
  /// are skipped.
  Future<void> loadThemeFiles() async {
    try {
      final dir = await Dirs.themes();
      if (!await dir.exists()) return;
      final found = <AppTheme>[];
      await for (final entry in dir.list()) {
        if (entry is! File || !entry.path.endsWith('.json')) continue;
        final id = 'file:${entry.uri.pathSegments.last}';
        final theme = AppTheme.fromJson(id, await entry.readAsString(), file: entry.path);
        if (theme == null) {
          debugPrint('theme ${entry.path} could not be read');
        } else {
          found.add(theme);
        }
      }
      custom = found..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      notifyListeners();
    } catch (e) {
      debugPrint('themes folder: $e');
    }
  }

  /// Copies a theme file into the themes folder and picks it. Returns null
  /// when it isn't a theme Miscord can read.
  Future<AppTheme?> addThemeFile(String path) async {
    final source = File(path);
    final name = source.uri.pathSegments.last;
    final theme = AppTheme.fromJson('file:$name', await source.readAsString());
    if (theme == null) return null;
    final dir = await Dirs.themes();
    await dir.create(recursive: true);
    await source.copy('${dir.path}${Platform.pathSeparator}$name');
    await loadThemeFiles();
    await setTheme(theme.id);
    return theme;
  }

  AppTheme themeById(String id, Brightness fallback) =>
      themes.where((t) => t.id == id).firstOrNull ??
      (fallback == Brightness.dark ? AppTheme.miscordDark : AppTheme.miscordLight);

  /// The accent the settings ask for, when it isn't the theme's own.
  Color? get accentOverride => switch (value.accent) {
    AccentSource.theme => null,
    AccentSource.desktop => desktop?.value,
    AccentSource.custom => value.customAccent,
  };

  /// The light and dark themes, and which of them shows.
  /// The themes picked, and the high contrast ones used instead while the
  /// system asks for more contrast.
  ({ThemeData light, ThemeData dark, ThemeMode mode, ThemeData highLight, ThemeData highDark}) build() {
    final s = value;
    final AppTheme light;
    final AppTheme dark;
    final ThemeMode mode;
    if (s.theme == syncTheme) {
      light = themeById(s.lightTheme, Brightness.light);
      dark = themeById(s.darkTheme, Brightness.dark);
      mode = ThemeMode.system;
    } else {
      final theme = themeById(s.theme, Brightness.dark);
      light = dark = theme;
      mode = theme.brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light;
    }
    ThemeData data(AppTheme theme) {
      final accent = accentOverride;
      return buildTheme(
        theme.brightness,
        shape: s.shape,
        colors: accent == null ? theme.colors : theme.colors.withAccent(accent),
      );
    }

    return (
      light: data(light),
      dark: data(dark),
      mode: mode,
      highLight: data(themeById('high-contrast-light', Brightness.light)),
      highDark: data(themeById('high-contrast-dark', Brightness.dark)),
    );
  }

  Future<void> setShape(ShapeStyle shape) => _save(value.copyWith(shape: shape), _shapeKey, shape.name);

  Future<void> setTheme(String id) => _save(value.copyWith(theme: id), _themeKey, id);

  Future<void> setDarkTheme(String id) => _save(value.copyWith(darkTheme: id), _darkThemeKey, id);

  Future<void> setLightTheme(String id) => _save(value.copyWith(lightTheme: id), _lightThemeKey, id);

  Future<void> setAccent(AccentSource source, {Color? custom}) {
    final settings = AppearanceSettings(
      shape: value.shape,
      theme: value.theme,
      darkTheme: value.darkTheme,
      lightTheme: value.lightTheme,
      accent: source,
      customAccent: source == AccentSource.custom ? custom ?? value.customAccent : value.customAccent,
      reduceMotion: value.reduceMotion,
      effects: value.effects,
      chatTextSize: value.chatTextSize,
      density: value.density,
      groupSpacing: value.groupSpacing,
      chatFont: value.chatFont,
      saturation: value.saturation,
      cozyHeader: value.cozyHeader,
      compactHeader: value.compactHeader,
      clock: value.clock,
      hiddenFlair: value.hiddenFlair,
      backgrounds: value.backgrounds,
    );
    final saved = source == AccentSource.custom && settings.customAccent != null
        ? hexColor(settings.customAccent!)
        : source.name;
    return _save(settings, _accentKey, saved);
  }

  Future<void> setReduceMotion(bool on) async {
    value = value.copyWith(reduceMotion: on);
    try {
      await (await SharedPreferences.getInstance()).setBool(_reduceMotionKey, on);
    } catch (e) {
      debugPrint('save appearance: $e');
    }
  }

  Future<void> setEffects(bool on) async {
    value = value.copyWith(effects: on);
    try {
      await (await SharedPreferences.getInstance()).setBool(_effectsKey, on);
    } catch (e) {
      debugPrint('save appearance: $e');
    }
  }

  Future<void> setChatTextSize(double size) => _saveDouble(value.copyWith(chatTextSize: size), _chatTextSizeKey, size);

  Future<void> setDensity(MessageDensity density) => _save(value.copyWith(density: density), _densityKey, density.name);

  Future<void> setGroupSpacing(double spacing) =>
      _saveDouble(value.copyWith(groupSpacing: spacing), _groupSpacingKey, spacing);

  Future<void> setChatFont(ChatFont font) => _save(value.copyWith(chatFont: font), _chatFontKey, font.name);

  Future<void> setSaturation(double saturation) =>
      _saveDouble(value.copyWith(saturation: saturation), _saturationKey, saturation);

  Future<void> setHeader(MessageDensity density, HeaderLayout layout) => density == MessageDensity.compact
      ? _save(value.copyWith(compactHeader: layout), _compactHeaderKey, layout.encode())
      : _save(value.copyWith(cozyHeader: layout), _cozyHeaderKey, layout.encode());

  Future<void> setClock(ClockLook clock) async {
    await _save(value.copyWith(clock: clock), _clockKey, clock.style.key);
    try {
      await (await SharedPreferences.getInstance()).setBool(_secondsKey, clock.seconds);
    } catch (e) {
      debugPrint('save appearance: $e');
    }
  }

  Future<void> setFlairShown(Flair flair, bool shown) {
    final hidden = shown ? ({...value.hiddenFlair}..remove(flair)) : {...value.hiddenFlair, flair};
    return _save(value.copyWith(hiddenFlair: hidden), _hiddenFlairKey, encodeFlair(hidden));
  }

  Future<void> setBackgrounds(ShownBackgrounds shown) =>
      _save(value.copyWith(backgrounds: shown), _backgroundsKey, shown.name);

  Future<void> setTitlePart(TitlePart part, bool shown) {
    final parts = shown ? {...value.titleParts, part} : ({...value.titleParts}..remove(part));
    return _save(value.copyWith(titleParts: parts), _titlePartsKey, TitlePart.encode(parts));
  }

  /// What follows the account to our other devices: the look, not what
  /// suits one screen (text size, density, spacing stay with the device).
  /// Message headers go to the devices of the same kind, phones or
  /// computers.
  Map<String, Object?> get synced {
    final v = value;
    return {
      'theme': v.theme,
      'dark_theme': v.darkTheme,
      'light_theme': v.lightTheme,
      'accent': v.accent == AccentSource.custom && v.customAccent != null ? hexColor(v.customAccent!) : v.accent.name,
      'shape': v.shape.name,
      'chat_font': v.chatFont.name,
      'saturation': v.saturation,
      'reduce_motion': v.reduceMotion,
      'headers': {
        _headersThere: ?_otherHeaders,
        _headersHere: {'cozy': v.cozyHeader.encode(), 'compact': v.compactHeader.encode()},
      },
      'clock': v.clock.style.key,
      'clock_seconds': v.clock.seconds,
      'hidden_flair': [for (final f in v.hiddenFlair) f.key],
      'channel_backgrounds': v.backgrounds.name,
    };
  }

  /// Takes on what another device of ours chose (see [synced]); anything
  /// unknown here, such as a theme file this device hasn't got, stays as
  /// it is.
  Future<void> applySynced(Map<String, Object?> json) async {
    final known = {for (final t in themes) t.id};
    String? theme(Object? id) => id is String && (id == syncTheme || known.contains(id)) ? id : null;
    final accent = json['accent'];
    final custom = accent is String ? parseHexColor(accent) : null;
    final source = custom != null ? AccentSource.custom : AccentSource.values.asNameMap()[accent];
    final saturation = json['saturation'];
    final reduceMotion = json['reduce_motion'];
    final v = value;
    String? text(Object? o) => o is String ? o : null;
    final seconds = json['clock_seconds'];
    final headers = json['headers'];
    final here = headers is Map ? headers[_headersHere] : null;
    final mine = here is Map ? here : const {};
    if (headers is Map && headers[_headersThere] != null) _otherHeaders = headers[_headersThere];
    final next = AppearanceSettings(
      theme: theme(json['theme']) ?? v.theme,
      darkTheme: theme(json['dark_theme']) ?? v.darkTheme,
      lightTheme: theme(json['light_theme']) ?? v.lightTheme,
      accent: source ?? v.accent,
      customAccent: custom ?? v.customAccent,
      shape: ShapeStyle.values.asNameMap()[json['shape']] ?? v.shape,
      chatFont: ChatFont.values.asNameMap()[json['chat_font']] ?? v.chatFont,
      saturation: saturation is num ? saturation.toDouble().clamp(0, 1) : v.saturation,
      reduceMotion: reduceMotion is bool ? reduceMotion : v.reduceMotion,
      chatTextSize: v.chatTextSize,
      density: v.density,
      groupSpacing: v.groupSpacing,
      effects: v.effects,
      cozyHeader: switch (text(mine['cozy'])) {
        final saved? => HeaderLayout.decode(saved, v.cozyHeader),
        null => v.cozyHeader,
      },
      compactHeader: switch (text(mine['compact'])) {
        final saved? => HeaderLayout.decode(saved, v.compactHeader),
        null => v.compactHeader,
      },
      clock: ClockLook(
        style: ClockStyle.byKey[json['clock']] ?? v.clock.style,
        seconds: seconds is bool ? seconds : v.clock.seconds,
      ),
      hiddenFlair: json.containsKey('hidden_flair') ? decodeFlair(json['hidden_flair']) : v.hiddenFlair,
      backgrounds: ShownBackgrounds.values.asNameMap()[json['channel_backgrounds']] ?? v.backgrounds,
    );
    value = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themeKey, next.theme);
      await prefs.setString(_darkThemeKey, next.darkTheme);
      await prefs.setString(_lightThemeKey, next.lightTheme);
      await prefs.setString(
        _accentKey,
        next.accent == AccentSource.custom && next.customAccent != null
            ? hexColor(next.customAccent!)
            : next.accent.name,
      );
      await prefs.setString(_shapeKey, next.shape.name);
      await prefs.setString(_chatFontKey, next.chatFont.name);
      await prefs.setDouble(_saturationKey, next.saturation);
      await prefs.setBool(_reduceMotionKey, next.reduceMotion);
      await prefs.setString(_cozyHeaderKey, next.cozyHeader.encode());
      await prefs.setString(_compactHeaderKey, next.compactHeader.encode());
      if (_otherHeaders != null) await prefs.setString(_otherHeadersKey, jsonEncode(_otherHeaders));
      await prefs.setString(_clockKey, next.clock.style.key);
      await prefs.setBool(_secondsKey, next.clock.seconds);
      await prefs.setString(_hiddenFlairKey, encodeFlair(next.hiddenFlair));
      await prefs.setString(_backgroundsKey, next.backgrounds.name);
    } catch (e) {
      debugPrint('save appearance: $e');
    }
  }

  Future<void> _saveDouble(AppearanceSettings settings, String key, double saved) async {
    value = settings;
    try {
      await (await SharedPreferences.getInstance()).setDouble(key, saved);
    } catch (e) {
      debugPrint('save appearance: $e');
    }
  }

  Future<void> _save(AppearanceSettings settings, String key, String saved) async {
    value = settings;
    try {
      await (await SharedPreferences.getInstance()).setString(key, saved);
    } catch (e) {
      debugPrint('save appearance: $e');
    }
  }

  @override
  void dispose() {
    desktop?.removeListener(notifyListeners);
    super.dispose();
  }
}

/// `#rrggbb` for [color].
String hexColor(Color color) => '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Hands the [Appearance] down to the settings that change it.
class AppearanceScope extends InheritedNotifier<Appearance> {
  const AppearanceScope({super.key, required Appearance appearance, required super.child})
    : super(notifier: appearance);

  static Appearance? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppearanceScope>()?.notifier;
}

/// How the chat is laid out on this device, as the appearance settings
/// have it; the defaults outside an [AppearanceScope].
AppearanceSettings chatLook(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<ChatLookOverride>()?.look ??
    AppearanceScope.maybeOf(context)?.value ??
    const AppearanceSettings();

/// Lays the chat out below as [look] has it, whatever the settings say:
/// for previews of a choice not made yet.
class ChatLookOverride extends InheritedWidget {
  const ChatLookOverride({super.key, required this.look, required super.child});

  final AppearanceSettings look;

  @override
  bool updateShouldNotify(ChatLookOverride oldWidget) => oldWidget.look != look;
}

/// A colour filter keeping [saturation] of the colour, from 0 (grey) to 1.
ColorFilter saturationFilter(double saturation) => ColorFilter.matrix(saturationMatrix(saturation));

/// The colour matrix for [saturationFilter]: greys weighted by how bright
/// each channel looks.
List<double> saturationMatrix(double saturation) {
  final s = saturation;
  final (r, g, b) = (0.2126 * (1 - s), 0.7152 * (1 - s), 0.0722 * (1 - s));
  return [
    r + s, g, b, 0, 0, //
    r, g + s, b, 0, 0, //
    r, g, b + s, 0, 0, //
    0, 0, 0, 1, 0, //
  ];
}
