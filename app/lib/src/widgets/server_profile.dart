import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../profiles.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../screens/profile_editor.dart' show NameColorPicker, bioMax;
import '../theme.dart';
import 'avatar.dart';
import 'profile_card.dart';
import 'server_setup.dart';
import 'server_tags.dart';
import '../errors.dart';
import '../picture_formats.dart';
import '../picture_edit/edit.dart';
import '../picture_edit/editor.dart';
import '../l10n.dart';

/// How you look in one server: a nickname, avatar, banner, bio and name
/// colour of its own over your profile's, and whether you wear its tag
/// everywhere.
Future<void> showServerProfileDialog(BuildContext context, MiscordClient client, Server server) => showDialog<void>(
  context: context,
  builder: (_) => ServerProfileDialog(client: client, server: server, profiles: ProfileScope.read(context)),
);

class ServerProfileDialog extends StatefulWidget {
  const ServerProfileDialog({super.key, required this.client, required this.server, this.profiles, this.pickImage});

  final MiscordClient client;
  final Server server;

  /// Overrides the file picker, for tests.
  final PickImage? pickImage;

  /// For your name in the samples.
  final ProfileStore? profiles;

  @override
  State<ServerProfileDialog> createState() => _ServerProfileDialogState();
}

/// A picture being changed: a new one, or back to the profile's.
sealed class _Picture {}

class _NewPicture extends _Picture {
  _NewPicture(this.bytes, this.filename);
  final Uint8List bytes;
  final String filename;
}

class _ProfilesPicture extends _Picture {}

class _ServerProfileDialogState extends State<ServerProfileDialog> {
  ServerProfile _savedProfile = const ServerProfile();
  final _nickname = TextEditingController();
  final _bio = TextEditingController();
  final _label = TextEditingController();
  _Picture? _avatar;
  _Picture? _banner;
  NameColor? _saved;
  NameColor? _color;
  ServerTagState? _tag;
  bool _wear = false;
  bool _loading = true;
  bool _working = false;
  String? _error;

  String get _me => widget.client.userId() ?? '';

  @override
  void initState() {
    super.initState();
    for (final c in [_nickname, _bio, _label]) {
      c.addListener(() => setState(() {}));
    }
    _load();
  }

  @override
  void dispose() {
    _nickname.dispose();
    _bio.dispose();
    _label.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final id = widget.server.spaceId;
      final (profile, color, tag) = await (
        widget.client.serverProfile(spaceId: id),
        widget.client.serverNameColor(spaceId: id),
        widget.client.serverTag(serverId: id),
      ).wait;
      if (mounted) {
        setState(() {
          _savedProfile = profile;
          _nickname.text = profile.name ?? '';
          _bio.text = profile.bio ?? '';
          _label.text = profile.label ?? '';
          _saved = _color = color;
          _tag = tag;
          _wear = tag.wearing;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = context.l.couldntLoadYourServerProfile(errorText(e));
        });
      }
    }
  }

  Future<void> _save() async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final id = widget.server.spaceId;
      if (_profileChanged) {
        Future<String?> picture(_Picture? picture, String? saved) async => switch (picture) {
          _NewPicture(:final bytes, :final filename) => widget.client.uploadPicture(data: bytes, filename: filename),
          _ProfilesPicture() => null,
          null => saved,
        };
        final profile = ServerProfile(
          name: _value(_nickname),
          avatarUrl: await picture(_avatar, _savedProfile.avatarUrl),
          bio: _value(_bio),
          bannerUrl: await picture(_banner, _savedProfile.bannerUrl),
          label: _value(_label),
        );
        await widget.client.setServerProfile(spaceId: id, profile: profile);
      }
      if (_color != _saved) await widget.client.setServerNameColor(spaceId: id, color: _color);
      if (_wearChanged) {
        await widget.client.wearServerTag(serverId: _wear ? id : null);
        // Our own card shows it straight away.
        widget.profiles?.forget(_me);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = context.l.couldntSaveYourServerProfile(errorText(e));
        });
      }
    }
  }

  bool get _wearChanged => _tag != null && _wear != _tag!.wearing;

  String? _value(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  bool get _profileChanged =>
      _avatar != null ||
      _banner != null ||
      _value(_nickname) != _savedProfile.name ||
      _value(_bio) != _savedProfile.bio ||
      _value(_label) != _savedProfile.label;

  /// The picture shown for [picture]: a new one, the server's, or none to
  /// fall back to the profile's.
  String? _url(_Picture? picture, String? saved) => picture == null ? saved : null;

  Future<void> _choose({required bool banner}) async {
    final chosen = await (widget.pickImage ?? pickPicture)();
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

  /// How the server will show your card once saved.
  Widget _preview() {
    final own = widget.profiles?.of(_me);
    final avatarUrl = _url(_avatar, _savedProfile.avatarUrl) ?? (_avatar is _NewPicture ? null : own?.avatarUrl);
    final bannerUrl = _url(_banner, _savedProfile.bannerUrl) ?? (_banner is _NewPicture ? null : own?.bannerUrl);
    final card = UserCard(
      links: const [],
      playing: const [],
      userId: _me,
      displayName: own?.displayName,
      avatarUrl: avatarUrl,
      pronouns: own?.pronouns,
      bio: _value(_bio) ?? own?.bio,
      bannerUrl: bannerUrl,
      accentColor: own?.accentColor,
      themeColors: own?.themeColors ?? const [],
      avatarDecoration: own?.avatarDecoration,
      nameplate: own?.nameplate,
      serverTag: own?.serverTag,
      nameColor: own?.nameColor,
      status: own?.status,
      timeZone: own?.timeZone,
      utcOffsetMinutes: own?.utcOffsetMinutes,
    );
    return ProfileCardView(
      userId: _me,
      name: _value(_nickname) ?? own?.displayName,
      avatarUrl: avatarUrl,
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

  Widget _pictureButtons({required bool banner}) {
    final current = banner ? _banner : _avatar;
    final saved = banner ? _savedProfile.bannerUrl : _savedProfile.avatarUrl;
    final own = switch (current) {
      _NewPicture() => true,
      _ProfilesPicture() => false,
      null => saved != null,
    };
    final enabled = !_loading && !_working;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.tonal(
          // The theme's filled buttons stretch to fill their row.
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: enabled ? () => _choose(banner: banner) : null,
          child: Text(banner ? context.l.changeBanner : context.l.changeAvatar),
        ),
        if (own)
          TextButton(
            onPressed: enabled
                ? () => setState(() {
                    if (banner) {
                      _banner = _ProfilesPicture();
                    } else {
                      _avatar = _ProfilesPicture();
                    }
                  })
                : null,
            child: Text(context.l.useYourProfiles),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tag = _tag?.tag;
    final otherTag = widget.profiles?.of(_me)?.serverTag;
    final replaces =
        _wear && !(_tag?.wearing ?? false) && otherTag != null && otherTag.serverId != widget.server.spaceId;
    final serverName = widget.server.name ?? 'this server';
    return SetupDialog(
      title: context.l.serverProfile,
      subtitle: context.l.howYouLookInAnythingLeft(serverName),
      error: _error,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: SizedBox(width: profileCardWidth, child: _preview()),
          ),
          const SizedBox(height: 20),
          FieldLabel('Nickname'),
          TextField(
            controller: _nickname,
            enabled: !_loading && !_working,
            maxLength: 32,
            decoration: InputDecoration(
              hintText: displayName(_me, widget.profiles?.of(_me)?.displayName),
              counterText: '',
            ),
          ),
          const SizedBox(height: 16),
          FieldLabel(context.l.yourLabel),
          TextField(
            key: const ValueKey('server-profile-label'),
            controller: _label,
            enabled: !_loading && !_working,
            maxLength: 24,
            decoration: InputDecoration(hintText: context.l.aFewWordsBesideYourName, counterText: ''),
          ),
          const SizedBox(height: 16),
          FieldLabel('Avatar'),
          _pictureButtons(banner: false),
          const SizedBox(height: 16),
          FieldLabel('Banner'),
          _pictureButtons(banner: true),
          const SizedBox(height: 16),
          FieldLabel(context.l.aboutMe2),
          TextField(
            controller: _bio,
            enabled: !_loading && !_working,
            minLines: 2,
            maxLines: 5,
            maxLength: bioMax,
            decoration: InputDecoration(
              hintText: widget.profiles?.of(_me)?.bio ?? context.l.whatPeopleInThisServerShould,
              hintMaxLines: 2,
            ),
          ),
          const SizedBox(height: 16),
          FieldLabel(context.l.nameColour2),
          NameColorPicker(
            enabled: !_loading && !_working,
            userId: _me,
            name: _value(_nickname) ?? displayName(_me, widget.profiles?.of(_me)?.displayName),
            value: _color,
            noneLabel: context.l.yourProfilesColour,
            fallback: widget.profiles?.of(_me)?.nameColor,
            onChanged: (color) => setState(() => _color = color),
          ),
          if (tag != null) ...[
            const SizedBox(height: 16),
            FieldLabel(context.l.serverTag),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _wear,
                onChanged: _loading || _working ? null : (v) => setState(() => _wear = v),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(context.l.wear, style: TextStyle(color: c.text)),
                    ),
                    const SizedBox(width: 8),
                    ServerTagChip(tag: tag, size: 12),
                  ],
                ),
                subtitle: Text(
                  replaces ? context.l.besideYourNameEverywhereInPlace : context.l.besideYourNameEverywhereForEveryone,
                  style: TextStyle(color: replaces ? c.warning : c.textMuted, fontSize: 13),
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: _working ? null : () => Navigator.pop(context), child: Text(context.l.cancel)),
        WorkingButton(
          label: context.l.save,
          working: _working,
          onPressed: _loading || (_color == _saved && !_wearChanged && !_profileChanged) ? null : _save,
        ),
      ],
    );
  }
}
