import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../profiles.dart' show nameColorOn;
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../themes.dart' show legible;
import '../widgets/avatar.dart';
import '../widgets/decorations.dart';
import '../widgets/profile_effects.dart';
import '../widgets/nameplates.dart';
import '../widgets/emoji_picker.dart';
import '../widgets/profile_card.dart';
import '../widgets/server_setup.dart' show pickPicture;
import '../widgets/server_tags.dart' show WornTagPicker;
import '../widgets/status_dialog.dart';
import '../appearance_sync.dart' show ClientAccountSettings;
import '../errors.dart';
import '../picture_formats.dart';
import '../picture_edit/edit.dart';
import '../picture_edit/editor.dart';
import '../l10n.dart';
import '../connections.dart';

export '../widgets/status_dialog.dart' show statusLasts, statusClears, statusExpiry;

/// Accent colours offered as swatches; any `#rrggbb` can be typed too.
const accentSwatches = [
  '#5865f2', '#7c5cff', '#eb459e', '#ed4245', '#f47b67', //
  '#faa61a', '#fee75c', '#57f287', '#3ba55d', '#45ddc0', '#00b0f4',
];

/// Ready-made profile themes, top colour then bottom.
const themeSwatches = [
  ('Sunset', ['#ff7a59', '#8e2de2']),
  ('Ocean', ['#00c6ff', '#0040c0']),
  ('Forest', ['#1d5e4a', '#8cc152']),
  ('Candy', ['#f857a6', '#ff9a5a']),
  ('Dusk', ['#2c3e70', '#fd746c']),
  ('Mint', ['#2bc48a', '#38d9f9']),
  ('Grape', ['#5b00c8', '#e100ff']),
  ('Ember', ['#c31432', '#f5af19']),
  ('Nebula', ['#3a1c71', '#d76d77']),
  ('Steel', ['#5a6b7d', '#1f262e']),
];

/// Ready-made name colours: a light one for dark themes and a dark one for
/// light themes, each pair the same hue.
const nameColorSwatches = [
  ('Rose', NameColor(onDark: '#ff9ccf', onLight: '#a8125f')),
  ('Coral', NameColor(onDark: '#ff8f80', onLight: '#b3261e')),
  ('Peach', NameColor(onDark: '#ffb38a', onLight: '#a84300')),
  ('Gold', NameColor(onDark: '#ffd866', onLight: '#8a6100')),
  ('Spring', NameColor(onDark: '#7ff2b0', onLight: '#0d7a44')),
  ('Teal', NameColor(onDark: '#6ff0e0', onLight: '#00756b')),
  ('Sky', NameColor(onDark: '#8fd3ff', onLight: '#0b5f99')),
  ('Lavender', NameColor(onDark: '#c9a8ff', onLight: '#5b2bd1')),
];

/// Matches `BIO_MAX` in `miscord_core::profiles`.
const bioMax = 400;

/// Below this width the preview sits above the form instead of beside it.
const _sideBySide = 820.0;

/// A picture chosen in the editor: new bytes, or removed.
sealed class _Picture {}

class _NewPicture extends _Picture {
  _NewPicture(this.bytes, this.filename);
  final Uint8List bytes;
  final String filename;
}

class _Removed extends _Picture {}

/// Edit your own profile card, with a live preview.
class ProfileEditor extends StatefulWidget {
  const ProfileEditor({super.key, required this.client, this.pickImage});

  final MiscordClient client;

  /// Overrides the file picker, for tests.
  final Future<(Uint8List, String)?> Function()? pickImage;

  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor> {
  UserCard? _saved;
  bool? _extras;
  Object? _loadError;
  bool _saving = false;

  final _name = TextEditingController();
  final _pronouns = TextEditingController();
  List<LinkedAccount> _links = const [];
  final _bio = TextEditingController();
  final _statusText = TextEditingController();
  final _accentText = TextEditingController();
  String _statusEmoji = '';

  /// When the status clears itself, in ms since the epoch.
  BigInt? _statusExpires;
  String? _accent;
  List<String> _theme = const [];
  String? _decoration;
  String? _nameplate;
  String? _effect;
  NameColor? _nameColor;
  List<WearableTag> _tags = const [];
  String? _wornServer;
  _Picture? _avatar;
  _Picture? _banner;

  /// Our time zone on our profile, so people see our local time.
  bool _shareZone = false;

  String get _me => widget.client.userId() ?? '';

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _pronouns, _bio, _statusText]) {
      c.addListener(() => setState(() {}));
    }
    _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _pronouns, _bio, _statusText, _accentText]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final (card, extras, tags) = await (
        widget.client.userCard(userId: _me),
        widget.client.canEditProfileExtras(),
        widget.client.wearableTags(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _saved = card;
        _extras = extras;
        _tags = tags;
        _reset();
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _reset() {
    final card = _saved;
    _name.text = card?.displayName ?? '';
    _pronouns.text = card?.pronouns ?? '';
    _bio.text = card?.bio ?? '';
    _statusText.text = card?.status?.text ?? '';
    _statusEmoji = card?.status?.emoji ?? '';
    _statusExpires = card?.status?.expiresTs;
    _accent = card?.accentColor;
    _accentText.text = _accent ?? '';
    _theme = card?.themeColors ?? const [];
    _decoration = card?.avatarDecoration;
    _nameplate = card?.nameplate;
    _effect = card?.profileEffect;
    _nameColor = card?.nameColor;
    _wornServer = card?.serverTag?.serverId;
    _avatar = null;
    _banner = null;
    _shareZone = card?.timeZone != null;
    _links = card?.links ?? const [];
  }

  String? _value(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  UserStatus? get _status {
    final text = _statusText.text.trim();
    return text.isEmpty && _statusEmoji.isEmpty
        ? null
        : UserStatus(emoji: _statusEmoji, text: text, expiresTs: _statusExpires);
  }

  /// The edits that differ from what's saved.
  List<ProfileEdit> get _edits {
    final saved = _saved;
    if (saved == null) return const [];
    final status = _status;
    return [
      if (_value(_name) != saved.displayName) ProfileEdit.displayName(_value(_name)),
      if (_extras == true) ...[
        if (_value(_pronouns) != saved.pronouns) ProfileEdit.pronouns(_value(_pronouns)),
        if (_value(_bio) != saved.bio) ProfileEdit.bio(_value(_bio)),
        if (_accent != saved.accentColor) ProfileEdit.accentColor(_accent),
        if (!listEquals(_theme, saved.themeColors)) ProfileEdit.themeColors(_theme),
        if (_decoration != saved.avatarDecoration) ProfileEdit.avatarDecoration(_decoration),
        if (_nameplate != saved.nameplate) ProfileEdit.nameplate(_nameplate),
        if (_effect != saved.profileEffect) ProfileEdit.profileEffect(_effect),
        if (_nameColor != saved.nameColor) ProfileEdit.nameColor(_nameColor),
        if (status != saved.status) ProfileEdit.status(status),
        if (_shareZone != (saved.timeZone != null)) ProfileEdit.shareTimeZone(_shareZone),
        if (!listEquals(_links, saved.links)) ProfileEdit.links(_links),
      ],
    ];
  }

  bool get _wearChanged => _wornServer != _saved?.serverTag?.serverId;

  bool get _dirty => _edits.isNotEmpty || _avatar != null || _banner != null || _wearChanged;

  /// The tag picked to wear: one of the servers', or the one worn now.
  WornTag? get _worn {
    final id = _wornServer;
    if (id == null) return null;
    final saved = _saved?.serverTag;
    if (saved?.serverId == id) return saved;
    final tag = _tags.where((t) => t.serverId == id).firstOrNull?.tag;
    return tag == null ? null : WornTag(serverId: id, tag: tag);
  }

  Future<(Uint8List, String)?> _pick() => (widget.pickImage ?? pickPicture)();

  Future<void> _choose({required bool banner}) async {
    final chosen = await _pick();
    if (chosen == null || !mounted) return;
    final picked = await fitPicture(context, chosen, banner ? PictureFrame.profileBanner : PictureFrame.avatar);
    if (picked == null || !mounted) return;
    setState(() {
      final picture = _NewPicture(picked.$1, picked.$2);
      if (banner) {
        _banner = picture;
      } else {
        _avatar = picture;
      }
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final client = widget.client;
    final failures = <String>[];
    Future<void> attempt(String what, Future<void> Function() f) async {
      try {
        await f();
      } catch (e) {
        failures.add('$what: ${errorText(e)}');
      }
    }

    for (final edit in _edits) {
      await attempt('Profile', () => client.editProfile(edit: edit));
    }
    if (_wearChanged) await attempt(words.serverTag, () => client.wearServerTag(serverId: _wornServer));
    for (final (which, picture) in [(ProfileImage.avatar, _avatar), (ProfileImage.banner, _banner)]) {
      final what = which == ProfileImage.avatar ? words.avatar : words.banner;
      switch (picture) {
        case _NewPicture(:final bytes, :final filename):
          await attempt(what, () => client.setProfileImage(which: which, data: bytes, filename: filename));
        case _Removed():
          await attempt(what, () => client.setProfileImage(which: which, data: null, filename: ''));
        case null:
      }
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (failures.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failures.join('\n'))));
    }
    await _load();
  }

  /// What the card will look like once saved.
  Widget _preview() {
    final saved = _saved;
    final status = _status;
    final card = UserCard(
      links: _links,
      playing: const [],
      userId: _me,
      displayName: _value(_name),
      avatarUrl: _avatar == null ? saved?.avatarUrl : null,
      pronouns: _value(_pronouns),
      bio: _value(_bio),
      bannerUrl: _banner == null ? saved?.bannerUrl : null,
      accentColor: _accent,
      themeColors: _theme,
      avatarDecoration: _decoration,
      nameplate: _nameplate,
      profileEffect: _effect,
      serverTag: _worn,
      nameColor: _nameColor,
      status: status,
      timeZone: _shareZone ? saved?.timeZone : null,
      utcOffsetMinutes: _shareZone ? saved?.utcOffsetMinutes : null,
    );
    return ProfileCardView(
      userId: _me,
      name: card.displayName,
      avatarUrl: card.avatarUrl,
      card: card,
      avatar: switch (_avatar) {
        _NewPicture(:final bytes) => AnyPicture.memory(bytes, maxSide: 1024),
        _ => null,
      },
      banner: switch (_banner) {
        _NewPicture(:final bytes) => AnyPicture.memory(bytes, maxSide: 1024),
        _ => null,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final Widget body;
    if (_loadError != null) {
      body = Center(
        child: Text('Couldn\'t load your profile: $_loadError', style: TextStyle(color: c.textMuted)),
      );
    } else if (_saved == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= _sideBySide;
          final form = _form(c);
          final preview = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l.preview,
                style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
              ),
              const SizedBox(height: 8),
              _preview(),
            ],
          );
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
                children: [
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: form),
                        const SizedBox(width: 32),
                        SizedBox(width: profileCardWidth, child: preview),
                      ],
                    )
                  else ...[
                    Center(
                      child: SizedBox(width: profileCardWidth, child: preview),
                    ),
                    const SizedBox(height: 24),
                    form,
                  ],
                ],
              ),
            ),
          );
        },
      );
    }
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(backgroundColor: c.sidebar, foregroundColor: c.text, title: Text(context.l.profile)),
      body: Stack(
        children: [
          Positioned.fill(child: body),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            left: 16,
            right: 16,
            bottom: _dirty ? 16 : -80,
            child: UnsavedBar(dirty: _dirty, saving: _saving, onReset: () => setState(_reset), onSave: _save),
          ),
        ],
      ),
    );
  }

  Widget _form(MiscordColors c) {
    final extras = _extras == true;
    Widget label(String text, {String? hint}) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 6),
      child: Row(
        children: [
          Text(
            text,
            style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
          ),
          if (hint != null) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Text(hint, style: TextStyle(color: c.textFaint, fontSize: 12)),
            ),
          ],
        ],
      ),
    );
    InputDecoration field(String hint) => InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: c.sidebar,
      isDense: true,
      border: ShapeInputBorder(context.shapes.field()),
    );
    Widget pictureButtons({required bool banner}) {
      final current = banner ? _banner : _avatar;
      final hasOne = switch (current) {
        _NewPicture() => true,
        _Removed() => false,
        null => banner ? _saved?.bannerUrl != null : _saved?.avatarUrl != null,
      };
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.tonal(
            // The theme's filled buttons stretch to fill their row.
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: banner && !extras ? null : () => _choose(banner: banner),
            child: Text(banner ? context.l.changeBanner : context.l.changeAvatar),
          ),
          if (hasOne)
            TextButton(
              onPressed: () => setState(() {
                if (banner) {
                  _banner = _Removed();
                } else {
                  _avatar = _Removed();
                }
              }),
              child: Text(banner ? context.l.removeBanner : context.l.removeAvatar),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!extras)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: ShapeDecoration(
              color: c.warning.withValues(alpha: 0.12),
              shape: context.shapes.control().copyWith(side: BorderSide(color: c.warning.withValues(alpha: 0.4))),
            ),
            child: Text(context.l.yourHomeserverDoesntSupportExtendedProfiles, style: TextStyle(color: c.text)),
          ),
        label(context.l.displayName),
        TextField(controller: _name, maxLength: 64, decoration: field(displayName(_me, null))),
        label('PRONOUNS'),
        TextField(controller: _pronouns, enabled: extras, maxLength: 40, decoration: field('they/them')),
        label('AVATAR'),
        pictureButtons(banner: false),
        label('BANNER', hint: context.l.aWidePictureAcrossTheTop),
        pictureButtons(banner: true),
        label(context.l.accentColour, hint: context.l.tintsYourCard),
        AccentPicker(
          enabled: extras,
          value: _accent,
          text: _accentText,
          onChanged: (hex) => setState(() => _accent = hex),
        ),
        label(context.l.nameColour, hint: context.l.yourNameInChatsUnlessA),
        NameColorPicker(
          enabled: extras,
          userId: _me,
          name: displayName(_me, _value(_name)),
          value: _nameColor,
          onChanged: (color) => setState(() => _nameColor = color),
        ),
        label(context.l.profileTheme, hint: context.l.twoColoursDownYourCard),
        ThemeColorsPicker(enabled: extras, value: _theme, onChanged: (colors) => setState(() => _theme = colors)),
        label(context.l.avatarDecoration, hint: context.l.playsWhenSomeoneOpensYourCard),
        DecorationPicker(
          enabled: extras,
          userId: _me,
          name: displayName(_me, _value(_name)),
          avatarUrl: _avatar == null ? _saved?.avatarUrl : null,
          colors: decorationColors(theme: _theme, accent: _accent, fallback: c.accent),
          value: _decoration,
          onChanged: (id) => setState(() => _decoration = id),
        ),
        label(context.l.profileEffect, hint: context.l.playsAcrossYourCardWhenSomeone),
        ProfileEffectPicker(
          enabled: extras,
          colors: decorationColors(theme: _theme, accent: _accent, fallback: c.accent),
          value: _effect,
          onChanged: (id) => setState(() => _effect = id),
        ),
        label('NAMEPLATE', hint: context.l.behindYourNameInMemberLists),
        NameplatePicker(
          enabled: extras,
          userId: _me,
          name: displayName(_me, _value(_name)),
          avatarUrl: _avatar == null ? _saved?.avatarUrl : null,
          nameColor: nameColorOn(_nameColor, c.chat),
          colors: decorationColors(theme: _theme, accent: _accent, fallback: c.accent),
          value: _nameplate,
          onChanged: (id) => setState(() => _nameplate = id),
        ),
        label(context.l.serverTag2, hint: context.l.besideYourNameEverywhere),
        WornTagPicker(
          enabled: extras,
          tags: [
            // The one worn now, even from a server not in the list.
            if (_saved?.serverTag case final worn? when !_tags.any((t) => t.serverId == worn.serverId))
              WearableTag(serverId: worn.serverId, tag: worn.tag),
            ..._tags,
          ],
          value: _wornServer,
          onChanged: (id) => setState(() => _wornServer = id),
        ),
        label('STATUS'),
        Row(
          children: [
            EmojiPickerAnchor(
              onPick: (emoji) => setState(() => _statusEmoji = emoji),
              builder: (context, toggle, _) => IconButton(
                tooltip: context.l.statusEmoji,
                onPressed: extras ? toggle : null,
                icon: _statusEmoji.isEmpty
                    ? Icon(Icons.add_reaction_outlined, color: c.textMuted)
                    : Text(_statusEmoji, style: const TextStyle(fontSize: 22)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _statusText,
                enabled: extras,
                maxLength: 128,
                decoration: field(context.l.whatsUp),
              ),
            ),
            if (_status != null)
              IconButton(
                tooltip: context.l.clearStatus,
                onPressed: () => setState(() {
                  _statusEmoji = '';
                  _statusText.clear();
                  _statusExpires = null;
                }),
                icon: Icon(Icons.close_rounded, color: c.textMuted),
              ),
          ],
        ),
        if (_status != null)
          Row(
            children: [
              Text(context.l.clearAfter, style: TextStyle(color: c.textMuted)),
              const SizedBox(width: 12),
              DropdownButton<Duration?>(
                value: _statusExpires == null ? Duration.zero : null,
                hint: Text(
                  statusExpiry(DateTime.fromMillisecondsSinceEpoch(_statusExpires?.toInt() ?? 0), context),
                  style: TextStyle(color: c.text),
                ),
                dropdownColor: c.panel,
                items: [
                  for (final (lasts, label) in statusLasts)
                    DropdownMenuItem(
                      value: lasts,
                      child: Text(label, style: TextStyle(color: c.text)),
                    ),
                ],
                onChanged: extras
                    ? (lasts) => setState(() {
                        _statusExpires = switch (lasts) {
                          null || Duration.zero => null,
                          final d => BigInt.from(statusClears(d).millisecondsSinceEpoch),
                        };
                      })
                    : null,
              ),
            ],
          ),
        StatusOnMessagesSwitch(account: ClientAccountSettings(widget.client, messageStatusKind)),
        label(context.l.aboutMe),
        TextField(
          controller: _bio,
          enabled: extras,
          minLines: 3,
          maxLines: 8,
          maxLength: bioMax,
          decoration: field(context.l.tellPeopleALittleAboutYourself),
        ),
        label(context.l.connections, hint: context.l.connectionsHint),
        LinkedAccountsEditor(links: _links, enabled: extras, onChanged: (links) => setState(() => _links = links)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _shareZone,
          onChanged: extras ? (on) => setState(() => _shareZone = on) : null,
          title: Text(
            context.l.showMyLocalTime,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
          ),
          subtitle: Text(context.l.putsThisDevicesTimeZoneOn, style: TextStyle(color: c.textMuted, height: 1.3)),
        ),
      ],
    );
  }
}

/// Accent colour swatches, "none", and a box for any `#rrggbb`.
class AccentPicker extends StatelessWidget {
  const AccentPicker({
    super.key,
    required this.enabled,
    required this.value,
    required this.text,
    required this.onChanged,
    this.noneLabel,
  });

  final bool enabled;
  final String? value;
  final TextEditingController text;
  final ValueChanged<String?> onChanged;

  /// The tooltip of the swatch for no colour.
  final String? noneLabel;

  static final _hex = RegExp(r'^#[0-9a-fA-F]{6}$');

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    void pick(String? hex) {
      text.text = hex ?? '';
      onChanged(hex);
    }

    Widget swatch(String? hex) {
      final selected = value == hex;
      final color = parseHexColor(hex);
      return Tooltip(
        message: hex ?? noneLabel ?? context.l.noAccent,
        child: InkWell(
          onTap: enabled ? () => pick(hex) : null,
          customBorder: const CircleBorder(),
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color ?? c.sidebar,
              shape: BoxShape.circle,
              border: Border.all(color: selected ? c.text : c.border, width: selected ? 2.5 : 1),
            ),
            child: color == null ? Icon(Icons.block_rounded, size: 16, color: c.textFaint) : null,
          ),
        ),
      );
    }

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          swatch(null),
          for (final hex in accentSwatches) swatch(hex),
          SizedBox(
            width: 110,
            child: TextField(
              controller: text,
              enabled: enabled,
              decoration: InputDecoration(
                hintText: '#rrggbb',
                isDense: true,
                filled: true,
                fillColor: c.sidebar,
                border: ShapeInputBorder(context.shapes.field()),
              ),
              onChanged: (typed) {
                final t = typed.trim();
                if (t.isEmpty) {
                  onChanged(null);
                } else if (_hex.hasMatch(t)) {
                  onChanged(t.toLowerCase());
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The ready-made profile themes, "none", and two colours of your own.
class ThemeColorsPicker extends StatefulWidget {
  const ThemeColorsPicker({
    super.key,
    required this.enabled,
    required this.value,
    required this.onChanged,
    this.across = false,
    this.noneLabel,
  });

  final bool enabled;

  /// Start to end, as on a server tag, rather than top to bottom.
  final bool across;
  final String? noneLabel;

  /// Two `#rrggbb` colours, or none.
  final List<String> value;
  final ValueChanged<List<String>> onChanged;

  @override
  State<ThemeColorsPicker> createState() => _ThemeColorsPickerState();
}

class _ThemeColorsPickerState extends State<ThemeColorsPicker> {
  final _top = TextEditingController();
  final _bottom = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fill();
  }

  @override
  void didUpdateWidget(ThemeColorsPicker old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.value, widget.value) && !listEquals(widget.value, _typed)) _fill();
  }

  void _fill() {
    _top.text = widget.value.firstOrNull ?? '';
    _bottom.text = widget.value.length == 2 ? widget.value.last : '';
  }

  /// The two boxes' colours, when both hold one.
  List<String>? get _typed {
    final top = _top.text.trim().toLowerCase();
    final bottom = _bottom.text.trim().toLowerCase();
    return AccentPicker._hex.hasMatch(top) && AccentPicker._hex.hasMatch(bottom) ? [top, bottom] : null;
  }

  @override
  void dispose() {
    _top.dispose();
    _bottom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    void pick(List<String> colors) {
      widget.onChanged(colors);
      setState(_fill);
    }

    Widget swatch(String name, List<String> colors) {
      final selected = listEquals(widget.value, colors);
      final shown = [...colors.map(parseHexColor).nonNulls];
      return Tooltip(
        message: name,
        child: InkWell(
          onTap: widget.enabled ? () => pick(colors) : null,
          customBorder: context.shapes.control(8),
          child: Container(
            width: 44,
            height: 30,
            decoration: ShapeDecoration(
              color: shown.isEmpty ? c.sidebar : null,
              gradient: shown.length == 2
                  ? LinearGradient(
                      begin: widget.across ? Alignment.centerLeft : Alignment.topCenter,
                      end: widget.across ? Alignment.centerRight : Alignment.bottomCenter,
                      colors: shown,
                    )
                  : null,
              shape: context.shapes
                  .control(8)
                  .copyWith(
                    side: BorderSide(color: selected ? c.text : c.border, width: selected ? 2.5 : 1),
                  ),
            ),
            child: shown.isEmpty ? Icon(Icons.block_rounded, size: 16, color: c.textFaint) : null,
          ),
        ),
      );
    }

    Widget box(TextEditingController controller, String hint) => SizedBox(
      width: 110,
      child: TextField(
        controller: controller,
        enabled: widget.enabled,
        decoration: InputDecoration(
          hintText: hint,
          isDense: true,
          filled: true,
          fillColor: c.sidebar,
          border: ShapeInputBorder(context.shapes.field()),
        ),
        onChanged: (_) {
          if (_typed case final typed?) widget.onChanged(typed);
          if (_top.text.trim().isEmpty && _bottom.text.trim().isEmpty) widget.onChanged(const []);
        },
      ),
    );

    return Opacity(
      opacity: widget.enabled ? 1 : 0.5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              swatch(widget.noneLabel ?? context.l.noTheme, const []),
              for (final (name, colors) in themeSwatches) swatch(name, colors),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              box(_top, widget.across ? context.l.start : context.l.top),
              Icon(
                widget.across ? Icons.arrow_forward_rounded : Icons.arrow_downward_rounded,
                size: 16,
                color: c.textFaint,
              ),
              box(_bottom, widget.across ? context.l.end : context.l.bottom),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ready-made name colours, "none", and boxes for your own, with your name
/// shown on a dark and a light background.
class NameColorPicker extends StatefulWidget {
  const NameColorPicker({
    super.key,
    required this.enabled,
    required this.userId,
    required this.name,
    required this.value,
    required this.onChanged,
    this.noneLabel,
    this.fallback,
  });

  final bool enabled;

  /// The tooltip of the swatch for no colour.
  final String? noneLabel;

  /// The colour shown in the samples with none picked, such as your
  /// profile's for a server's.
  final NameColor? fallback;

  /// You, for the colour your name has without one of its own.
  final String userId;

  /// Your display name, for the samples.
  final String name;
  final NameColor? value;
  final ValueChanged<NameColor?> onChanged;

  @override
  State<NameColorPicker> createState() => _NameColorPickerState();
}

class _NameColorPickerState extends State<NameColorPicker> {
  final _onDark = TextEditingController();
  final _onLight = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fill();
  }

  @override
  void didUpdateWidget(NameColorPicker old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && widget.value != _typed) _fill();
  }

  void _fill() {
    _onDark.text = widget.value?.onDark ?? '';
    _onLight.text = widget.value?.onLight ?? '';
  }

  /// What the boxes hold: null when both are empty, and the boxes are left
  /// alone (`false`) while either holds something that isn't a colour yet.
  Object? get _typed {
    String? side(TextEditingController box) => box.text.trim().isEmpty ? null : box.text.trim().toLowerCase();
    final (dark, light) = (side(_onDark), side(_onLight));
    if (dark == null && light == null) return null;
    final ok = [dark, light].nonNulls.every(AccentPicker._hex.hasMatch);
    return ok ? NameColor(onDark: dark, onLight: light) : false;
  }

  @override
  void dispose() {
    _onDark.dispose();
    _onLight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    void pick(NameColor? color) {
      widget.onChanged(color);
      setState(_fill);
    }

    Widget swatch(String name, NameColor? color) {
      final selected = widget.value == color;
      final shown = parseHexColor(dark ? color?.onDark : color?.onLight);
      return Tooltip(
        message: name,
        child: InkWell(
          onTap: widget.enabled ? () => pick(color) : null,
          customBorder: const CircleBorder(),
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: shown ?? c.sidebar,
              shape: BoxShape.circle,
              border: Border.all(color: selected ? c.text : c.border, width: selected ? 2.5 : 1),
            ),
            child: shown == null ? Icon(Icons.block_rounded, size: 16, color: c.textFaint) : null,
          ),
        ),
      );
    }

    Widget box(TextEditingController controller, String hint) => SizedBox(
      width: 110,
      child: TextField(
        controller: controller,
        enabled: widget.enabled,
        decoration: InputDecoration(
          hintText: hint,
          isDense: true,
          filled: true,
          fillColor: c.sidebar,
          border: ShapeInputBorder(context.shapes.field()),
        ),
        onChanged: (_) {
          switch (_typed) {
            case final NameColor color:
              widget.onChanged(color);
            case null:
              widget.onChanged(null);
          }
          setState(() {});
        },
      ),
    );

    // How the name looks to people on dark and light themes.
    Widget sample(Color background) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: ShapeDecoration(
        color: background,
        shape: context.shapes.control(8).copyWith(side: BorderSide(color: c.border)),
      ),
      child: Text(
        widget.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color:
              nameColorOn(widget.value ?? widget.fallback, background) ?? legible(userColor(widget.userId), background),
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
      ),
    );

    return Opacity(
      opacity: widget.enabled ? 1 : 0.5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              swatch(widget.noneLabel ?? context.l.noColour, null),
              for (final (name, color) in nameColorSwatches) swatch(name, color),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              box(_onDark, context.l.onDark),
              box(_onLight, context.l.onLight),
              sample(const Color(0xFF313338)),
              sample(const Color(0xFFFFFFFF)),
            ],
          ),
        ],
      ),
    );
  }
}

/// The built-in avatar decorations, each tried on your own avatar.
class DecorationPicker extends StatelessWidget {
  const DecorationPicker({
    super.key,
    required this.enabled,
    required this.userId,
    required this.name,
    required this.avatarUrl,
    required this.colors,
    required this.value,
    required this.onChanged,
  });

  final bool enabled;
  final String userId;
  final String name;
  final String? avatarUrl;
  final List<Color> colors;
  final String? value;
  final ValueChanged<String?> onChanged;

  static const _avatar = 40.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget tile(AvatarDecoration? decoration) {
      final selected = value == decoration?.id;
      return Tooltip(
        message: decoration?.name ?? context.l.noDecoration,
        child: Material(
          color: selected ? c.selected : c.sidebar,
          shape: context.shapes
              .control(10)
              .copyWith(
                side: BorderSide(color: selected ? c.accent : c.border, width: selected ? 2 : 1),
              ),
          child: InkWell(
            onTap: enabled ? () => onChanged(decoration?.id) : null,
            customBorder: context.shapes.control(10),
            child: SizedBox(
              width: 76,
              height: 84,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  DecoratedAvatar(
                    // Each tile is its own sample, so a new pick plays at once.
                    key: ValueKey((decoration?.id, selected)),
                    decoration: decoration?.id,
                    size: _avatar,
                    colors: colors,
                    playOnShow: selected,
                    child: Avatar(userId: userId, name: name, mxc: avatarUrl, size: _avatar),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    decoration?.name ?? context.l.none,
                    style: TextStyle(color: selected ? c.text : c.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Wrap(spacing: 8, runSpacing: 8, children: [tile(null), for (final d in avatarDecorations) tile(d)]),
    );
  }
}

/// The built-in profile effects, each playing over a little card in your
/// colours: the picked one when picked, any of them when hovered.
class ProfileEffectPicker extends StatelessWidget {
  const ProfileEffectPicker({
    super.key,
    required this.enabled,
    required this.colors,
    required this.value,
    required this.onChanged,
  });

  final bool enabled;
  final List<Color> colors;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget tile(ProfileEffect? effect) {
      final selected = value == effect?.id;
      final shape = context.shapes.control(10);
      return Tooltip(
        message: effect?.name ?? context.l.noEffect,
        child: Material(
          color: selected ? c.selected : c.sidebar,
          shape: shape.copyWith(
            side: BorderSide(color: selected ? c.accent : c.border, width: selected ? 2 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? () => onChanged(effect?.id) : null,
            customBorder: shape,
            child: SizedBox(
              width: 76,
              height: 84,
              child: Column(
                children: [
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                      clipBehavior: Clip.antiAlias,
                      decoration: ShapeDecoration(
                        shape: context.shapes.control(6),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color.alphaBlend(colors.first.withValues(alpha: 0.35), c.panel),
                            Color.alphaBlend(colors.last.withValues(alpha: 0.2), c.panel),
                          ],
                        ),
                      ),
                      child: effect == null
                          ? Icon(Icons.block_rounded, size: 18, color: c.textFaint)
                          : ProfileEffectLayer(
                              // Each tile is its own sample, so a new pick plays at once.
                              key: ValueKey((effect.id, selected)),
                              effect: effect.id,
                              playOnShow: selected,
                              still: true,
                              colors: colors,
                            ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    effect?.name ?? context.l.none,
                    style: TextStyle(color: selected ? c.text : c.textMuted, fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Wrap(spacing: 8, runSpacing: 8, children: [tile(null), for (final e in profileEffects) tile(e)]),
    );
  }
}

/// The built-in nameplates, each behind your own name as the member list
/// shows it.
class NameplatePicker extends StatelessWidget {
  const NameplatePicker({
    super.key,
    required this.enabled,
    required this.userId,
    required this.name,
    required this.avatarUrl,
    required this.nameColor,
    required this.colors,
    required this.value,
    required this.onChanged,
  });

  final bool enabled;
  final String userId;
  final String name;
  final String? avatarUrl;
  final Color? nameColor;
  final List<Color> colors;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget tile(Nameplate? plate) {
      final selected = value == plate?.id;
      final shape = context.shapes.control(10);
      return Tooltip(
        message: plate?.name ?? context.l.noNameplate,
        child: Material(
          color: selected ? c.selected : c.sidebar,
          shape: shape.copyWith(
            side: BorderSide(color: selected ? c.accent : c.border, width: selected ? 2 : 1),
          ),
          child: InkWell(
            onTap: enabled ? () => onChanged(plate?.id) : null,
            customBorder: shape,
            child: SizedBox(
              width: 196,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NameplateBackdrop(
                      // Each tile is its own sample, so a new pick plays at once.
                      key: ValueKey((plate?.id, selected)),
                      nameplate: plate?.id,
                      colors: colors,
                      playOnShow: selected,
                      child: SizedBox(
                        height: 44,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            children: [
                              Avatar(userId: userId, name: name, mxc: avatarUrl, size: 32),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: nameColor ?? c.text,
                                    fontWeight: FontWeight.w500,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
                      child: Text(
                        plate?.name ?? context.l.none,
                        style: TextStyle(color: selected ? c.text : c.textMuted, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Wrap(spacing: 8, runSpacing: 8, children: [tile(null), for (final p in nameplates) tile(p)]),
    );
  }
}

/// Discord's "Careful, you have unsaved changes!" bar.
/// Discord's bar along the bottom of a settings page with unsaved edits.
class UnsavedBar extends StatelessWidget {
  const UnsavedBar({super.key, this.dirty = true, required this.saving, required this.onReset, required this.onSave});

  /// Whether there are changes unsaved: then Back asks first.
  final bool dirty;
  final bool saving;
  final VoidCallback onReset;
  final VoidCallback onSave;

  /// Back, with changes unsaved: asks whether to throw them away, and
  /// leaves only once they are.
  Future<void> _leaving(BuildContext context) async {
    final navigator = Navigator.of(context);
    final discard =
        await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            backgroundColor: dialog.colors.sidebar,
            title: Text(context.l.discardYourChanges),
            content: SizedBox(width: 400, child: Text(context.l.youHaventSavedThemAndTheyll)),
            actions: [
              TextButton(
                key: const ValueKey('unsaved-keep'),
                onPressed: () => Navigator.pop(dialog, false),
                child: Text(context.l.keepEditing),
              ),
              FilledButton(
                key: const ValueKey('unsaved-discard'),
                style: FilledButton.styleFrom(backgroundColor: dialog.colors.mention),
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(context.l.discard),
              ),
            ],
          ),
        ) ??
        false;
    if (!discard) return;
    onReset();
    // Once this bar, and with it what holds Back, has gone.
    WidgetsBinding.instance.addPostFrameCallback((_) => navigator.maybePop());
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !dirty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leaving(context);
    },
    child: _bar(context),
  );

  Widget _bar(BuildContext context) {
    final c = context.colors;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Material(
          color: c.elevated,
          elevation: 2,
          shadowColor: Colors.black26,
          shape: context.shapes.surface(10).copyWith(side: BorderSide(color: c.border)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l.carefulYouHaveUnsavedChanges,
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(onPressed: saving ? null : onReset, child: Text(context.l.reset)),
                const SizedBox(width: 4),
                FilledButton(
                  onPressed: saving ? null : onSave,
                  style: FilledButton.styleFrom(backgroundColor: c.online, minimumSize: const Size(0, 40)),
                  child: saving
                      ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(context.l.saveChanges),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
