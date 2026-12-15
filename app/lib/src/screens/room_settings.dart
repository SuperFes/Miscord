import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../channel_symbols.dart';
import '../profiles.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../rust/api/upgrades.dart';
import '../theme.dart';
import '../widgets/activity_settings.dart' show ServerActivitySwitch;
import '../widgets/automod.dart' show AutoModDialog;
import '../widgets/avatar.dart';
import '../widgets/bots.dart';
import '../widgets/discord_moving.dart';
import '../widgets/lockdown.dart';
import '../widgets/moderation.dart';
import '../widgets/ownership.dart';
import '../widgets/server_setup.dart';
import '../widgets/server_tags.dart';
import '../media.dart';
import 'channel_permissions.dart';
import 'profile_editor.dart' show AccentPicker, UnsavedBar;
import '../errors.dart';
import '../jobs.dart';
import '../picture_formats.dart';
import '../picture_edit/edit.dart';
import '../picture_edit/editor.dart';
import '../channel_backgrounds.dart';

/// Slow modes to pick from, as Discord offers: seconds, and what to call it.
const slowModeChoices = [
  (0, 'Off'),
  (5, '5 seconds'),
  (10, '10 seconds'),
  (15, '15 seconds'),
  (30, '30 seconds'),
  (60, '1 minute'),
  (120, '2 minutes'),
  (300, '5 minutes'),
  (600, '10 minutes'),
  (900, '15 minutes'),
  (1800, '30 minutes'),
  (3600, '1 hour'),
  (7200, '2 hours'),
  (21600, '6 hours'),
];

/// What a settings page is for, which decides what it offers.
enum SettingsKind { server, textChannel, voiceChannel, category }

/// A picture chosen on the page: new bytes, or removed.
sealed class _Icon {}

class _NewIcon extends _Icon {
  _NewIcon(this.bytes, this.filename);
  final Uint8List bytes;
  final String filename;
}

class _NoIcon extends _Icon {}

/// Where in its server a channel can go: a category, or loose at the top.
/// Picking one is moving it without dragging, which is fiddly on a phone.
class ChannelPlaces {
  const ChannelPlaces({required this.current, required this.categories, required this.top, required this.move});

  /// The category it's in; none at the top of the server.
  final String? current;

  /// The categories it can go in, as (id, name).
  final List<(String, String)> categories;

  /// It may go loose at the top of the server.
  final bool top;

  /// Moves it into a category, or to the top when none; last there.
  final Future<void> Function(String? category) move;
}

/// How a channel is listed in its category or server, which keeps it:
/// whether new members join it straight away, and its symbol.
class ChannelListing {
  const ChannelListing({
    required this.parentId,
    required this.joinsNew,
    this.symbol,
    this.nsfw = false,
    required this.canEdit,
  });

  /// Its category, or its server when it's loose at the top.
  final String parentId;
  final bool joinsNew;

  /// Its symbol's name (see [channelSymbols]); none for its kind's own.
  final String? symbol;

  /// For adults: behind an "18 or over" the first time, pictures blurred.
  final bool nsfw;

  /// We may change how its category or server lists it.
  final bool canEdit;
}

/// A server's, channel's or category's settings: name, and as fits its
/// kind a description or topic, an icon, and who can join.
class RoomSettingsScreen extends StatefulWidget {
  const RoomSettingsScreen({
    super.key,
    required this.client,
    required this.roomId,
    required this.kind,
    this.serverId,
    this.onEmoji,
    this.onDelete,
    this.onAddMembers,
    this.onRoles,
    this.places,
    this.listing,
    this.welcomeChoices = const [],
    this.onAuditLog,
    this.pickImage = pickPicture,
  });

  final MiscordClient client;
  final String roomId;
  final SettingsKind kind;

  /// The server a channel or category is in; it can't be made private
  /// without it.
  final String? serverId;

  /// Opens the server's emoji and stickers.
  final VoidCallback? onEmoji;

  /// Deletes the channel or category, once confirmed; the page closes first.
  final VoidCallback? onDelete;

  /// Adds people to a private channel or category.
  final VoidCallback? onAddMembers;

  /// Opens the server's roles.
  final VoidCallback? onRoles;

  /// The categories a channel can move to; none when it can't move.
  final ChannelPlaces? places;

  /// How a channel is listed; none outside a server.
  final ChannelListing? listing;

  /// A server's text channels, ID and name, to pick its welcome channel
  /// from.
  final List<(String, String)> welcomeChoices;

  /// Opens the server's audit log.
  final VoidCallback? onAuditLog;

  final PickImage pickImage;

  @override
  State<RoomSettingsScreen> createState() => _RoomSettingsScreenState();
}

class _RoomSettingsScreenState extends State<RoomSettingsScreen> {
  RoomSettings? _saved;
  Object? _loadError;
  bool _saving = false;

  final _name = TextEditingController();
  final _topic = TextEditingController();
  _Icon? _icon;
  _Icon? _banner;
  _Icon? _splash;
  final _tagline = TextEditingController();
  String? _accent;
  final _accentText = TextEditingController();
  final _tagText = TextEditingController();
  final _address = TextEditingController();
  String? _tagBadge;
  List<String> _tagColors = const [];
  ServerAccess _access = ServerAccess.invite;

  /// Anyone may join, or ask to: not just people invited.
  bool get _findable => _access != ServerAccess.invite;
  bool _listed = false;
  bool _private = false;
  bool _previews = true;

  /// The category picked for a channel; none for the top of the server.
  String? _category;

  /// A channel's slow mode, in seconds.
  int _slowMode = 0;

  /// How a channel is listed, as saved and as changed here.
  late (bool, String?, bool) _savedListing = (
    widget.listing?.joinsNew ?? true,
    widget.listing?.symbol,
    widget.listing?.nsfw ?? false,
  );
  bool _joinsNew = true;
  String? _symbol;
  bool _nsfw = false;

  /// A channel's overrides, when it's in a server: kept as they are, but
  /// for @everyone's posting, which the announcement switch changes.
  ChannelOverrides? _overrides;
  bool _announcement = false;

  /// A server's welcome channel; none for its first.
  String? _welcome;

  /// What a server's channels notify for until members choose; none for
  /// their own default.
  NotifyLevel? _defaultNotify;

  /// The roles whose members may join a private channel or category.
  Set<String> _roles = {};

  /// The server's roles, for opening a private channel to them.
  List<ServerRole> _serverRoles = const [];

  /// The bots our homeserver offers; a server's page lists them if any.
  List<ServerBot> _bots = const [];

  /// We brought this server over from Discord: it has a moving page.
  bool _fromDiscord = false;

  bool get _server => widget.kind == SettingsKind.server;
  bool get _channel => widget.kind == SettingsKind.textChannel || widget.kind == SettingsKind.voiceChannel;

  /// @everyone may not post: only roles allowed to can.
  bool get _savedAnnouncement =>
      _overrides?.overrides.any((o) => o.roleId == 'everyone' && o.deny.contains(Permission.sendMessages)) ?? false;
  bool get _hasTopic => widget.kind != SettingsKind.category;

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _topic, _tagText, _address, _tagline]) {
      c.addListener(() => setState(() {}));
    }
    _load();
    _loadUpgrade();
    upgrading.addListener(_upgradesChanged);
  }

  void _upgradesChanged() {
    if (mounted) setState(() {});
  }

  /// The room's version, and whether there's a newer one to move to.
  RoomUpgrade? _roomUpgrade;

  /// Rooms being upgraded, from any settings page, still while it's
  /// closed: so it's not started twice.
  static final upgrading = ValueNotifier<Set<String>>(const {});
  bool get _upgrading => upgrading.value.contains(widget.roomId);

  Future<void> _loadUpgrade() async {
    try {
      final upgrade = await widget.client.roomUpgrade(roomId: widget.roomId);
      if (mounted) setState(() => _roomUpgrade = upgrade);
    } catch (e) {
      debugPrint('room upgrade: $e');
    }
  }

  Future<void> _upgrade(String version) async {
    final what = switch (widget.kind) {
      SettingsKind.server => 'server',
      SettingsKind.category => 'category',
      _ => 'channel',
    };
    final ok = await confirmDanger(
      context,
      title: 'Upgrade the $what',
      action: 'Upgrade',
      body:
          'A new $what on room version $version takes this one\'s place, with its settings, roles and emoji'
          '${what == 'server' ? ' and channels' : ''}. Everyone moves to it with one click; what was said '
          'before stays readable from its start. This can\'t be undone.',
    );
    if (!ok || !mounted || _upgrading) return;
    final roomId = widget.roomId;
    final messenger = ScaffoldMessenger.of(context);
    upgrading.value = {...upgrading.value, roomId};
    try {
      await widget.client.upgradeRoom(roomId: roomId, version: version);
      if (mounted) {
        Navigator.pop(context);
      } else {
        tellApp('The $what is upgraded. Its new version is in its place.');
      }
    } catch (e) {
      final text = 'Couldn\'t upgrade the $what: ${errorText(e)}';
      mounted ? messenger.showSnackBar(SnackBar(content: Text(text))) : tellApp(text);
    } finally {
      upgrading.value = {...upgrading.value}..remove(roomId);
    }
  }

  @override
  void dispose() {
    upgrading.removeListener(_upgradesChanged);
    _name.dispose();
    _topic.dispose();
    _accentText.dispose();
    _tagText.dispose();
    _tagline.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final settings = await widget.client.roomSettings(roomId: widget.roomId);
      final serverId = widget.serverId;
      final roles = serverId == null || _server
          ? null
          : await widget.client.serverRoles(serverId: serverId).then<ServerRoles?>((r) => r, onError: (_) => null);
      final overrides = serverId == null || !_channel
          ? null
          : await widget.client
                .channelOverrides(channelId: widget.roomId)
                .then<ChannelOverrides?>((o) => o, onError: (_) => null);
      final bots = _server ? await offeredBots(widget.client, widget.roomId) : const <ServerBot>[];
      final fromDiscord =
          _server && settings.canChangeLook && await broughtOverFromDiscord(widget.client, widget.roomId);
      if (!mounted) return;
      setState(() {
        _saved = settings;
        _bots = bots;
        _fromDiscord = fromDiscord;
        _overrides = overrides;
        _serverRoles = [...?roles?.roles.where((r) => !r.everyone)];
        _reset();
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _reset() {
    final saved = _saved;
    _name.text = saved?.name ?? '';
    _topic.text = saved?.topic ?? '';
    _icon = null;
    _banner = null;
    _splash = null;
    _tagline.text = saved?.tagline ?? '';
    _accent = saved?.accentColor;
    _accentText.text = _accent ?? '';
    _tagText.text = saved?.tag?.text ?? '';
    _tagBadge = saved?.tag?.badge ?? (saved?.tag == null ? 'star' : null);
    _tagColors = saved?.tag?.colors ?? const [];
    _access = _savedAccess;
    _listed = saved?.listed ?? false;
    _private = saved?.private ?? false;
    _roles = {...?saved?.roles};
    _previews = saved?.linkPreviews ?? true;
    _address.text = _savedAddressName;
    _category = _placed;
    _welcome = saved?.welcomeChannel;
    _slowMode = saved?.slowMode ?? 0;
    _joinsNew = _savedListing.$1;
    _symbol = _savedListing.$2;
    _nsfw = _savedListing.$3;
    _announcement = _savedAnnouncement;
    _defaultNotify = saved?.defaultNotify;
  }

  String get _nameValue => _name.text.trim();
  String get _topicValue => _topic.text.trim();

  bool get _nameChanged => _nameValue.isNotEmpty && _nameValue != (_saved?.name ?? '');
  bool get _topicChanged => _hasTopic && _topicValue != (_saved?.topic ?? '');
  ServerAccess get _savedAccess => switch (_saved) {
    RoomSettings(open: true) => ServerAccess.link,
    RoomSettings(knock: true) => ServerAccess.knock,
    _ => ServerAccess.invite,
  };

  bool get _accessChanged => _server && _access != _savedAccess;
  bool get _listedChanged => _server && _listed != _saved?.listed;
  bool get _accentChanged => _server && _accent != _saved?.accentColor;
  String? get _taglineValue => _tagline.text.trim().isEmpty ? null : _tagline.text.trim();
  bool get _taglineChanged => _server && _taglineValue != _saved?.tagline;

  /// The tag as set on the page; none while it has no letters.
  ServerTag? get _tag {
    final text = _tagText.text.trim();
    return text.isEmpty ? null : ServerTag(text: text, badge: _tagBadge, colors: _tagColors);
  }

  /// Our homeserver, where addresses are made.
  String get _homeserver => (widget.client.userId() ?? '').split(':').skip(1).join(':');

  /// The name in the saved address, when it's on our homeserver.
  String get _savedAddressName {
    final address = _saved?.address;
    if (address == null) return '';
    final i = address.indexOf(':');
    return address.substring(i + 1) == _homeserver ? address.substring(1, i) : '';
  }

  String get _addressValue => _address.text.trim().replaceFirst(RegExp('^#'), '').toLowerCase();
  bool get _addressChanged => _server && _addressValue != _savedAddressName;

  bool get _tagChanged => _server && !sameTag(_tag, _saved?.tag);
  bool get _welcomeChanged => _server && _welcome != _saved?.welcomeChannel;
  bool get _listingChanged => widget.listing != null && (_joinsNew, _symbol, _nsfw) != _savedListing;
  bool get _slowModeChanged => _textChannel && _slowMode != (_saved?.slowMode ?? 0);
  bool get _announcementChanged => _overrides != null && _announcement != _savedAnnouncement;
  bool get _defaultNotifyChanged => _server && _defaultNotify != _saved?.defaultNotify;
  bool get _textChannel => widget.kind == SettingsKind.textChannel;
  bool get _previewsChanged => _textChannel && _previews != _saved?.linkPreviews;
  bool get _privateChanged => !_server && widget.serverId != null && _private != _saved?.private;

  /// Where it's been moved to from this page, since [ChannelPlaces.current]
  /// is where it was when the page opened.
  (String?,)? _moved;
  String? get _placed => _moved != null ? _moved!.$1 : widget.places?.current;
  bool get _categoryChanged => widget.places != null && _category != _placed;
  bool get _rolesChanged {
    final saved = _saved?.roles ?? const [];
    return _private && (_roles.length != saved.length || !_roles.containsAll(saved));
  }

  bool get _dirty =>
      _saved != null &&
      (_nameChanged ||
          _topicChanged ||
          _icon != null ||
          _accessChanged ||
          _listedChanged ||
          _banner != null ||
          _splash != null ||
          _taglineChanged ||
          _accentChanged ||
          _tagChanged ||
          _privateChanged ||
          _rolesChanged ||
          _previewsChanged ||
          _addressChanged ||
          _welcomeChanged ||
          _slowModeChanged ||
          _listingChanged ||
          _announcementChanged ||
          _defaultNotifyChanged ||
          _categoryChanged);

  Future<void> _save() async {
    final saved = _saved;
    if (saved == null) return;
    setState(() => _saving = true);
    final client = widget.client;
    final id = widget.roomId;
    final failures = <String>[];
    Future<bool> attempt(String what, Future<void> Function() f) async {
      try {
        await f();
        return true;
      } catch (e) {
        failures.add('$what: ${errorText(e)}');
        return false;
      }
    }

    // What went through is kept here: sync brings it back a moment later.
    var name = saved.name;
    var topic = saved.topic;
    var avatarUrl = saved.avatarUrl;
    var open = saved.open;
    if (_nameChanged && await attempt('Name', () => client.renameRoom(roomId: id, name: _nameValue))) {
      name = _nameValue;
    }
    if (_topicChanged && await attempt('Topic', () => client.setTopic(roomId: id, topic: _topicValue))) {
      topic = _topicValue.isEmpty ? null : _topicValue;
    }
    var shownIcon = _shownIcon;
    switch (_icon) {
      case final _NewIcon icon:
        final ok = await attempt(
          'Icon',
          () => client.setRoomIcon(roomId: id, data: icon.bytes, filename: icon.filename),
        );
        if (ok) shownIcon = icon;
      case _NoIcon():
        if (await attempt('Icon', () => client.setRoomIcon(roomId: id, data: null, filename: ''))) {
          avatarUrl = null;
          shownIcon = null;
        }
      case null:
    }
    var knock = saved.knock;
    final access = _access;
    if (_accessChanged && await attempt('Who can join', () => client.setServerAccess(serverId: id, access: access))) {
      open = access == ServerAccess.link;
      knock = access == ServerAccess.knock;
    }
    var bannerUrl = saved.bannerUrl;
    var shownBanner = _shownBanner;
    switch (_banner) {
      case final _NewIcon banner:
        final ok = await attempt(
          'Banner',
          () => client.setServerBanner(serverId: id, data: banner.bytes, filename: banner.filename),
        );
        if (ok) shownBanner = banner;
      case _NoIcon():
        if (await attempt('Banner', () => client.setServerBanner(serverId: id, data: null, filename: ''))) {
          bannerUrl = null;
          shownBanner = null;
        }
      case null:
    }
    var splashUrl = saved.splashUrl;
    var shownSplash = _shownSplash;
    switch (_splash) {
      case final _NewIcon splash:
        final ok = await attempt(
          'Invite splash',
          () => client.setServerSplash(serverId: id, data: splash.bytes, filename: splash.filename),
        );
        if (ok) shownSplash = splash;
      case _NoIcon():
        if (await attempt('Invite splash', () => client.setServerSplash(serverId: id, data: null, filename: ''))) {
          splashUrl = null;
          shownSplash = null;
        }
      case null:
    }
    var tagline = saved.tagline;
    final newTagline = _taglineValue;
    if (_taglineChanged && await attempt('Tagline', () => client.setServerTagline(serverId: id, tagline: newTagline))) {
      tagline = newTagline;
    }
    var accent = saved.accentColor;
    if (_accentChanged && await attempt('Accent colour', () => client.setServerAccent(serverId: id, color: _accent))) {
      accent = _accent;
    }
    var tag = saved.tag;
    if (_tagChanged && await attempt('Server tag', () => client.setServerTag(serverId: id, tag: _tag))) {
      tag = _tag;
    }
    var private = saved.private;
    var roles = saved.roles;
    final chosen = [
      for (final r in _serverRoles)
        if (_private && _roles.contains(r.id)) r.id,
    ];
    if ((_privateChanged || _rolesChanged) &&
        await attempt(
          'Private',
          () => client.setPrivate(serverId: widget.serverId!, roomId: id, private: _private, roles: chosen),
        )) {
      private = _private;
      roles = chosen;
    }
    var listed = saved.listed;
    if (_listedChanged && await attempt('Discover', () => client.setServerListed(serverId: id, listed: _listed))) {
      listed = _listed;
    }
    var address = saved.address;
    if (_addressChanged) {
      final name = _addressValue;
      try {
        address = await client.setAddress(roomId: id, name: name.isEmpty ? null : name);
      } catch (e) {
        failures.add('Address: ${errorText(e)}');
      }
    }
    var slowMode = saved.slowMode;
    if (_slowModeChanged && await attempt('Slow mode', () => client.setSlowMode(roomId: id, seconds: _slowMode))) {
      slowMode = _slowMode;
    }
    final before = _overrides;
    if (_announcementChanged && before != null) {
      final announcement = _announcement;
      final others = [...before.overrides.where((o) => o.roleId != 'everyone')];
      final everyone = before.overrides.where((o) => o.roleId == 'everyone').firstOrNull;
      final deny = {...?everyone?.deny};
      announcement ? deny.add(Permission.sendMessages) : deny.remove(Permission.sendMessages);
      final next = [
        ...others,
        ChannelOverride(
          roleId: 'everyone',
          allow: [...?everyone?.allow.where((p) => p != Permission.sendMessages || !announcement)],
          deny: deny.toList(),
        ),
      ];
      final ok = await attempt(
        'Announcement channel',
        () => client.setChannelOverrides(serverId: widget.serverId!, channelId: id, overrides: next),
      );
      if (ok) _overrides = ChannelOverrides(overrides: next, canEdit: before.canEdit);
    }
    var welcome = saved.welcomeChannel;
    if (_welcomeChanged &&
        await attempt('Welcome channel', () => client.setWelcomeChannel(serverId: id, channelId: _welcome))) {
      welcome = _welcome;
    }
    var defaultNotify = saved.defaultNotify;
    if (_defaultNotifyChanged &&
        await attempt(
          'Default notifications',
          () => client.setServerDefaultNotify(serverId: id, level: _defaultNotify),
        )) {
      defaultNotify = _defaultNotify;
    }
    var previews = saved.linkPreviews;
    if (_previewsChanged &&
        await attempt('Link previews', () => client.setRoomLinkPreviews(roomId: id, enabled: _previews))) {
      previews = _previews;
    }
    // Before moving it, as where it's listed is where it moves from.
    if (widget.listing case final listing? when _listingChanged) {
      final (joinsNew, symbol, nsfw) = (_joinsNew, _symbol, _nsfw);
      if (await attempt(
        'Channel list',
        () => client.setChannelListing(
          parentId: listing.parentId,
          channelId: id,
          suggested: joinsNew,
          symbol: symbol,
          nsfw: nsfw,
        ),
      )) {
        _savedListing = (joinsNew, symbol, nsfw);
      }
    }
    final places = widget.places;
    final category = _category;
    if (places != null && _categoryChanged && await attempt('Category', () => places.move(category))) {
      _moved = (category,);
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _saved = RoomSettings(
        name: name,
        topic: topic,
        avatarUrl: avatarUrl,
        open: open,
        knock: knock,
        encrypted: saved.encrypted,
        listed: listed,
        canRename: saved.canRename,
        canChangeTopic: saved.canChangeTopic,
        canChangeAvatar: saved.canChangeAvatar,
        canChangeAccess: saved.canChangeAccess,
        private: private,
        canInvite: saved.canInvite,
        roles: roles,
        bannerUrl: bannerUrl,
        accentColor: accent,
        tag: tag,
        canChangeLook: saved.canChangeLook,
        linkPreviews: previews,
        canChangeLinkPreviews: saved.canChangeLinkPreviews,
        canChangeBackground: saved.canChangeBackground,
        address: address,
        canChangeAddress: saved.canChangeAddress,
        slowMode: slowMode,
        canChangeSlowMode: saved.canChangeSlowMode,
        welcomeChannel: welcome,
        defaultNotify: defaultNotify,
        tagline: tagline,
        splashUrl: splashUrl,
        guide: saved.guide,
        owner: saved.owner,
        creator: saved.creator,
      );
      _reset();
      _shownBanner = shownBanner;
      _shownSplash = shownSplash;
      _shownIcon = shownIcon;
    });
    if (failures.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failures.join('\n'))));
    }
  }

  /// The last icon saved from this page, shown from its bytes since the
  /// settings loaded before it don't have its address.
  _NewIcon? _shownIcon;
  _NewIcon? _shownBanner;
  _NewIcon? _shownSplash;

  /// A picture picked and fitted to [frame] in the editor.
  Future<_NewIcon?> _choose(PictureFrame frame) async {
    final chosen = await widget.pickImage();
    if (chosen == null || !mounted) return null;
    final picked = await fitPicture(context, chosen, frame);
    return picked == null || !mounted ? null : _NewIcon(picked.$1, picked.$2);
  }

  Future<void> _chooseIcon() async {
    final picked = await _choose(PictureFrame.icon);
    if (picked != null) setState(() => _icon = picked);
  }

  Future<void> _chooseBanner() async {
    final picked = await _choose(PictureFrame.serverBanner);
    if (picked != null) setState(() => _banner = picked);
  }

  Future<void> _chooseSplash() async {
    final picked = await _choose(PictureFrame.splash);
    if (picked != null) setState(() => _splash = picked);
  }

  String get _title => switch (widget.kind) {
    SettingsKind.server => 'Server settings',
    SettingsKind.category => 'Category settings',
    _ => 'Channel settings',
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final saved = _saved;
    final Widget body;
    if (_loadError != null) {
      body = Center(
        child: Text('Couldn\'t load the settings: $_loadError', style: TextStyle(color: c.textMuted)),
      );
    } else if (saved == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 96), children: _form(c, saved)),
        ),
      );
    }
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(backgroundColor: c.sidebar, foregroundColor: c.text, title: Text(_title)),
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

  List<Widget> _form(MiscordColors c, RoomSettings saved) {
    Widget gap() => const SizedBox(height: 20);
    Widget why(bool allowed) => allowed
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'You don\'t have permission to change this.',
              style: TextStyle(color: c.textFaint, fontSize: 12),
            ),
          );
    return [
      if (_channel) ...[_iconRow(c, saved), gap()],
      if (_server) ...[
        Text(
          'Overview',
          style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
        ),
        gap(),
        _iconRow(c, saved),
        gap(),
        gap(),
      ],
      FieldLabel(switch (widget.kind) {
        SettingsKind.server => 'Server name',
        SettingsKind.category => 'Category name',
        _ => 'Channel name',
      }),
      TextField(
        controller: _name,
        enabled: saved.canRename && !_saving,
        maxLength: 100,
        decoration: InputDecoration(
          counterText: '',
          prefixIcon: switch (widget.kind) {
            SettingsKind.textChannel => Icon(Icons.tag_rounded, size: 18, color: c.textMuted),
            SettingsKind.voiceChannel => Icon(Icons.volume_up_rounded, size: 18, color: c.textMuted),
            _ => null,
          },
        ),
      ),
      why(saved.canRename),
      if (_hasTopic) ...[
        gap(),
        FieldLabel(_server ? 'Description' : 'Channel topic'),
        TextField(
          controller: _topic,
          enabled: saved.canChangeTopic && !_saving,
          minLines: 2,
          maxLines: 5,
          maxLength: 1024,
          decoration: InputDecoration(
            counterText: '',
            hintText: _server ? 'What\'s this server about?' : 'Let everyone know how to use this channel',
          ),
        ),
        why(saved.canChangeTopic),
      ],
      if (widget.listing case final listing?) ...[
        gap(),
        FieldLabel('Symbol'),
        Text(
          'Shown in place of ${widget.kind == SettingsKind.voiceChannel ? 'the speaker' : '#'} in the channel list, '
          'in the app\'s own style. A channel\'s own icon, if it has one, still comes first.',
          style: TextStyle(color: c.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 8),
        _SymbolPicker(
          kind: widget.kind == SettingsKind.voiceChannel ? ChannelKind.voice : ChannelKind.text,
          value: _symbol,
          onChanged: listing.canEdit && !_saving ? (v) => setState(() => _symbol = v) : null,
        ),
        why(listing.canEdit),
        gap(),
        SwitchListTile(
          value: _joinsNew,
          onChanged: listing.canEdit && !_saving ? (v) => setState(() => _joinsNew = v) : null,
          tileColor: c.sidebar,
          secondary: Icon(Icons.person_add_alt_1_rounded, color: c.textMuted),
          title: Text(
            'Join new members to this channel',
            style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            'Newcomers are in it as soon as they join the server. Turned off, it waits in the channel list for them '
            'to join themselves. The welcome channel is always joined.',
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
        ),
        why(listing.canEdit),
        gap(),
        SwitchListTile(
          key: const ValueKey('channel-nsfw'),
          value: _nsfw,
          onChanged: listing.canEdit && !_saving ? (v) => setState(() => _nsfw = v) : null,
          tileColor: c.sidebar,
          secondary: Icon(Icons.eighteen_up_rating_outlined, color: c.textMuted),
          title: Text(
            'Age-restricted channel',
            style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            'For adults: members say they\'re 18 or over before it opens the first time, and its pictures and '
            'videos are blurred till tapped. Shown in Miscord; other Matrix apps don\'t know the mark.',
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
        ),
        why(listing.canEdit),
      ],
      if (widget.places case final places?) ...[
        gap(),
        FieldLabel('Category'),
        DropdownButtonFormField<String?>(
          initialValue: _category,
          key: ValueKey(_category),
          dropdownColor: c.panel,
          isExpanded: true,
          items: [
            if (places.top || places.current == null)
              DropdownMenuItem(
                value: null,
                child: Text('No category', style: TextStyle(color: c.text)),
              ),
            for (final (id, name) in places.categories)
              DropdownMenuItem(
                value: id,
                child: Text(
                  name,
                  style: TextStyle(color: c.text),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _saving ? null : (id) => setState(() => _category = id),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'It goes at the bottom of the category. Drag it in the channel list to put it somewhere else.',
            style: TextStyle(color: c.textFaint, fontSize: 12),
          ),
        ),
      ],
      if (!_server && widget.serverId != null) ...[
        gap(),
        FieldLabel('Permissions'),
        PrivateSwitch(
          title: widget.kind == SettingsKind.category ? 'Private category' : 'Private channel',
          subtitle: widget.kind == SettingsKind.category
              ? 'Only people you add, and the roles you pick, can see this category and its channels that '
                    'aren\'t private themselves.'
              : 'Only people you add, and the roles you pick, can see and join this channel.',
          value: _private,
          onChanged: saved.canChangeAccess && !_saving ? (v) => setState(() => _private = v) : null,
        ),
        why(saved.canChangeAccess),
        if (_private && _serverRoles.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Roles that can see it',
            style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'Everyone with these roles is let in, and anyone given one later.',
            style: TextStyle(color: c.textMuted, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final role in _serverRoles)
                FilterChip(
                  avatar: Icon(Icons.shield_rounded, size: 16, color: parseHexColor(role.color) ?? c.textMuted),
                  label: Text(role.name),
                  selected: _roles.contains(role.id),
                  showCheckmark: false,
                  onSelected: saved.canChangeAccess && !_saving
                      ? (on) => setState(() => on ? _roles.add(role.id) : _roles.remove(role.id))
                      : null,
                ),
            ],
          ),
        ],
        if (_privateChanged)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _private
                  ? 'People already in it keep it. Add anyone else who should see it once it\'s saved.'
                  : 'Everyone in the server will be able to see and join it.',
              style: TextStyle(color: c.warning, fontSize: 13),
            ),
          ),
        if (saved.private && !_privateChanged && saved.canInvite)
          if (widget.onAddMembers case final add?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: add,
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: const Text('Add members'),
                ),
              ),
            ),
      ],
      if (widget.kind != SettingsKind.category && widget.serverId != null) ...[
        gap(),
        ListTile(
          tileColor: c.sidebar,
          shape: context.shapes.surface(8),
          leading: Icon(Icons.tune_rounded, color: c.textMuted),
          title: Text('Role permissions', style: TextStyle(color: c.text)),
          subtitle: Text(
            'What each role can do here: who can post, react, mention @room and manage messages',
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ChannelPermissionsScreen(
                client: widget.client,
                serverId: widget.serverId!,
                channelId: widget.roomId,
                channelName: switch (widget.kind) {
                  SettingsKind.textChannel => '#${saved.name ?? 'channel'}',
                  _ => saved.name ?? 'channel',
                },
                voice: widget.kind == SettingsKind.voiceChannel,
              ),
            ),
          ),
        ),
      ],
      if (_textChannel) ...[
        gap(),
        SwitchListTile(
          value: _previews,
          onChanged: saved.canChangeLinkPreviews && !_saving ? (v) => setState(() => _previews = v) : null,
          tileColor: c.sidebar,
          title: Text(
            'Link previews',
            style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            'Show what linked pages are about, for everyone whose settings allow it here. Anyone can still '
            'choose for themselves from the channel\'s menu.',
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
        ),
        why(saved.canChangeLinkPreviews),
        gap(),
        ListTile(
          key: const ValueKey('channel-background'),
          tileColor: c.sidebar,
          enabled: saved.canChangeBackground,
          leading: Icon(Icons.wallpaper_rounded, color: c.textMuted),
          title: Text(
            'Background',
            style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            'A picture behind the channel\'s messages, for everyone in Miscord. Anyone can set their own instead '
            'from the channel\'s menu, or turn them off in Settings → Appearance.',
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
          onTap: () => editBackground(
            context,
            roomId: widget.roomId,
            roomName: '#${saved.name ?? 'this channel'}',
            everyone: true,
            calls: BackgroundCalls.of(widget.client),
            pickImage: widget.pickImage,
          ),
        ),
        why(saved.canChangeBackground),
        gap(),
        FieldLabel('Slow mode'),
        DropdownButtonFormField<int>(
          initialValue: _slowModeValue,
          key: ValueKey(('slow', _slowModeValue)),
          dropdownColor: c.panel,
          isExpanded: true,
          items: [
            for (final (seconds, label) in slowModeChoices)
              DropdownMenuItem(
                value: seconds,
                child: Text(label, style: TextStyle(color: c.text)),
              ),
          ],
          onChanged: saved.canChangeSlowMode && !_saving ? (v) => setState(() => _slowMode = v ?? 0) : null,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'How long everyone waits between messages, unless they can manage messages. Miscord holds it; other '
            'Matrix apps don\'t know of it.',
            style: TextStyle(color: c.textFaint, fontSize: 12),
          ),
        ),
        why(saved.canChangeSlowMode),
        if (_overrides case final overrides?) ...[
          gap(),
          SwitchListTile(
            value: _announcement,
            onChanged: overrides.canEdit && !_saving ? (v) => setState(() => _announcement = v) : null,
            tileColor: c.sidebar,
            secondary: Icon(Icons.campaign_rounded, color: c.textMuted),
            title: Text(
              'Announcement channel',
              style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              'Only roles allowed to post here can, under Role permissions; everyone else reads.',
              style: TextStyle(color: c.textMuted, fontSize: 12),
            ),
          ),
          why(overrides.canEdit),
        ],
      ],
      if (_server) ...[
        gap(),
        FieldLabel('Banner'),
        _wideRow(
          c,
          saved,
          shown: _banner ?? _shownBanner,
          url: saved.bannerUrl,
          hint: 'Shown above the channels',
          noun: 'banner',
          choose: _chooseBanner,
          remove: () => setState(() => _banner = _NoIcon()),
        ),
        why(saved.canChangeLook),
        gap(),
        FieldLabel('Tagline'),
        Text(
          'A line under the server\'s name on its invites and guide.',
          style: TextStyle(color: c.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _tagline,
          enabled: saved.canChangeLook && !_saving,
          maxLength: 120,
          decoration: const InputDecoration(hintText: 'What the server is about, in a line'),
        ),
        gap(),
        FieldLabel('Invite splash'),
        Text(
          'Behind the server\'s guide, and its invites and links when anyone can read the server (Matrix shows '
          'others nothing more of a server they aren\'t in).',
          style: TextStyle(color: c.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 8),
        _wideRow(
          c,
          saved,
          shown: _splash ?? _shownSplash,
          url: saved.splashUrl,
          hint: 'Shown behind invites',
          noun: 'splash',
          choose: _chooseSplash,
          remove: () => setState(() => _splash = _NoIcon()),
        ),
        gap(),
        FieldLabel('Accent colour'),
        Text(
          'Tints the server\'s channel list for everyone using Miscord.',
          style: TextStyle(color: c.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 8),
        AccentPicker(
          enabled: saved.canChangeLook && !_saving,
          value: _accent,
          text: _accentText,
          onChanged: (hex) => setState(() => _accent = hex),
        ),
        gap(),
        FieldLabel('Server tag'),
        Text(
          'Up to $tagMax letters members can wear beside their name everywhere, with a badge in the server\'s '
          'colours. Clear the letters to remove it.',
          style: TextStyle(color: c.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 8),
        ServerTagEditor(
          enabled: saved.canChangeLook && !_saving,
          text: _tagText,
          badge: _tagBadge,
          colors: _tagColors,
          sampleName: displayName(
            widget.client.userId() ?? '',
            ProfileScope.maybeOf(context)?.of(widget.client.userId() ?? '')?.displayName,
          ),
          onBadge: (b) => setState(() => _tagBadge = b),
          onColors: (colors) => setState(() => _tagColors = colors),
        ),
      ],
      if (_server) ...[
        gap(),
        FieldLabel('Who can join'),
        IgnorePointer(
          ignoring: !saved.canChangeAccess || _saving,
          child: Opacity(
            opacity: saved.canChangeAccess ? 1 : 0.5,
            child: RadioGroup<ServerAccess>(
              groupValue: _access,
              onChanged: (v) {
                if (v != null) setState(() => _access = v);
              },
              child: Column(
                children: [
                  OptionTile(
                    value: ServerAccess.invite,
                    selected: _access == ServerAccess.invite,
                    icon: Icons.lock_outline_rounded,
                    title: 'Only people invited',
                    subtitle: 'Members invite whoever they like; nobody else gets in',
                  ),
                  const SizedBox(height: 8),
                  OptionTile(
                    value: ServerAccess.knock,
                    selected: _access == ServerAccess.knock,
                    icon: Icons.front_hand_outlined,
                    title: 'Anyone can ask to join',
                    subtitle: 'People with the link ask, and anyone who can invite lets them in',
                  ),
                  const SizedBox(height: 8),
                  OptionTile(
                    value: ServerAccess.link,
                    selected: _access == ServerAccess.link,
                    icon: Icons.link_rounded,
                    title: 'Anyone with the link',
                    subtitle: 'The server\'s link or address is all anyone needs',
                  ),
                ],
              ),
            ),
          ),
        ),
        why(saved.canChangeAccess),
        if (_server && (_access == ServerAccess.link) != (_savedAccess == ServerAccess.link))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _access == ServerAccess.link
                  ? 'Channels made from now on won\'t be encrypted. Ones that already are stay that way.'
                  : 'Channels made from now on will be encrypted. Ones that aren\'t stay that way.',
              style: TextStyle(color: c.warning, fontSize: 13),
            ),
          ),
        gap(),
        SwitchListTile(
          value: _listed && _findable,
          onChanged: !_findable || !saved.canChangeAccess || _saving ? null : (v) => setState(() => _listed = v),
          tileColor: c.sidebar,
          title: Text(
            'Show in Discover',
            style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            _findable
                ? 'List it in your homeserver\'s directory, where anyone can find it. Some homeservers only '
                      'let their admins do this.'
                : 'Only servers anyone can join, or ask to, can be listed.',
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
        ),
        gap(),
        FieldLabel('Address'),
        TextField(
          controller: _address,
          enabled: saved.canChangeAddress && !_saving,
          autocorrect: false,
          decoration: InputDecoration(
            prefixText: '#',
            suffixText: ':$_homeserver',
            hintText: 'name',
            helperText: saved.address != null && _savedAddressName.isEmpty
                ? 'Now ${saved.address}. Give it one on your homeserver here.'
                : 'People can join by this address, and the server\'s link uses it. Leave it empty for none.',
            helperMaxLines: 2,
          ),
        ),
        why(saved.canChangeAddress),
        gap(),
        FieldLabel('Welcome channel'),
        DropdownButtonFormField<String?>(
          initialValue: _welcomeValue,
          key: ValueKey(('welcome', _welcomeValue)),
          dropdownColor: c.panel,
          isExpanded: true,
          items: [
            DropdownMenuItem(
              value: null,
              child: Text('The first channel', style: TextStyle(color: c.text)),
            ),
            for (final (id, name) in widget.welcomeChoices)
              DropdownMenuItem(
                value: id,
                child: Text(
                  '#$name',
                  style: TextStyle(color: c.text),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: saved.canChangeLook && !_saving ? (id) => setState(() => _welcome = id) : null,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Where people land when they join, even if it isn\'t one everyone joins.',
            style: TextStyle(color: c.textFaint, fontSize: 12),
          ),
        ),
        why(saved.canChangeLook),
        gap(),
        FieldLabel('Default notifications'),
        DropdownButtonFormField<NotifyLevel?>(
          initialValue: _defaultNotify,
          key: ValueKey(('notify', _defaultNotify)),
          dropdownColor: c.panel,
          isExpanded: true,
          items: [
            DropdownMenuItem(
              value: null,
              child: Text('Each member\'s own default', style: TextStyle(color: c.text)),
            ),
            DropdownMenuItem(
              value: NotifyLevel.all,
              child: Text('All messages', style: TextStyle(color: c.text)),
            ),
            DropdownMenuItem(
              value: NotifyLevel.mentions,
              child: Text('Only @mentions', style: TextStyle(color: c.text)),
            ),
          ],
          onChanged: saved.canChangeLook && !_saving ? (v) => setState(() => _defaultNotify = v) : null,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'What the server\'s channels notify members for until they choose for themselves. Busy servers are '
            'quieter on mentions only.',
            style: TextStyle(color: c.textFaint, fontSize: 12),
          ),
        ),
        why(saved.canChangeLook),
        if (saved.canChangeLook) ...[
          gap(),
          ServerActivitySwitch(
            load: () => widget.client.activityAllowed(serverId: widget.roomId),
            set: (on) => widget.client.allowActivity(serverId: widget.roomId, on_: on),
          ),
        ],
        if (widget.onRoles case final onRoles?) ...[
          gap(),
          ListTile(
            tileColor: c.sidebar,
            shape: context.shapes.surface(8),
            leading: Icon(Icons.shield_outlined, color: c.textMuted),
            title: Text('Roles', style: TextStyle(color: c.text)),
            subtitle: Text(
              'Group members, give them permissions and open private channels to them',
              style: TextStyle(color: c.textMuted, fontSize: 12),
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
            onTap: onRoles,
          ),
        ],
        if (_saved?.canBan ?? false) ...[
          gap(),
          ListTile(
            tileColor: c.sidebar,
            shape: context.shapes.surface(8),
            leading: Icon(Icons.block_rounded, color: c.textMuted),
            title: Text('Bans', style: TextStyle(color: c.text)),
            subtitle: Text(
              'People banned from the server, and lifting a ban',
              style: TextStyle(color: c.textMuted, fontSize: 12),
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) =>
                  BansDialog(client: widget.client, serverId: widget.roomId, serverName: _saved?.name ?? 'the server'),
            ),
          ),
        ],
        if (saved.canChangeLook) ...[
          gap(),
          ListTile(
            tileColor: c.sidebar,
            shape: context.shapes.surface(8),
            leading: Icon(Icons.shield_outlined, color: c.textMuted),
            title: Text('AutoMod and join gate', style: TextStyle(color: c.text)),
            subtitle: Text(
              'Blocked words, links, invites and mass mentions; newcomers agree to the rules before posting',
              style: TextStyle(color: c.textMuted, fontSize: 12),
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) =>
                  AutoModDialog(client: widget.client, serverId: widget.roomId, channels: widget.welcomeChoices),
            ),
          ),
          gap(),
          ListTile(
            key: const ValueKey('lockdown'),
            tileColor: c.sidebar,
            shape: context.shapes.surface(8),
            leading: Icon(Icons.lock_outline_rounded, color: c.textMuted),
            title: Text('Lockdown', style: TextStyle(color: c.text)),
            subtitle: Text(
              'During a raid: nobody new joins, and newcomers can\'t post until it\'s lifted',
              style: TextStyle(color: c.textMuted, fontSize: 12),
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => LockdownDialog(
                client: widget.client,
                serverId: widget.roomId,
                serverName: _saved?.name ?? 'the server',
              ),
            ),
          ),
        ],
        if (_fromDiscord) ...[
          gap(),
          ListTile(
            tileColor: c.sidebar,
            shape: context.shapes.surface(8),
            leading: Icon(Icons.moving_rounded, color: c.textMuted),
            title: Text('Moving from Discord', style: TextStyle(color: c.text)),
            subtitle: Text(
              'Who has come over, telling everyone how, and making Discord\'s side read only',
              style: TextStyle(color: c.textMuted, fontSize: 12),
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
            onTap: () => showDiscordMoveDialog(
              context,
              calls: DiscordMoveCalls.of(widget.client, widget.roomId),
              serverName: _saved?.name ?? 'the server',
            ),
          ),
        ],
        if (_bots.isNotEmpty && saved.canChangeLook) ...[
          gap(),
          ListTile(
            tileColor: c.sidebar,
            shape: context.shapes.surface(8),
            leading: Icon(Icons.smart_toy_outlined, color: c.textMuted),
            title: Text('Bots', style: TextStyle(color: c.text)),
            subtitle: Text(
              'Add your homeserver\'s bots to channels: ${_bots.map((b) => b.name).join(', ')}',
              style: TextStyle(color: c.textMuted, fontSize: 12),
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => BotsDialog(
                client: widget.client,
                serverId: widget.roomId,
                serverName: _saved?.name ?? 'the server',
                channels: widget.welcomeChoices,
              ),
            ),
          ),
        ],
        if (widget.onAuditLog case final onAuditLog? when saved.canBan || saved.canChangeLook) ...[
          gap(),
          ListTile(
            tileColor: c.sidebar,
            shape: context.shapes.surface(8),
            leading: Icon(Icons.history_rounded, color: c.textMuted),
            title: Text('Audit log', style: TextStyle(color: c.text)),
            subtitle: Text(
              'Who kicked, banned, deleted messages and changed roles and settings',
              style: TextStyle(color: c.textMuted, fontSize: 12),
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
            onTap: onAuditLog,
          ),
        ],
        if (widget.onEmoji case final onEmoji?) ...[
          gap(),
          ListTile(
            tileColor: c.sidebar,
            shape: context.shapes.surface(8),
            leading: Icon(Icons.emoji_emotions_outlined, color: c.textMuted),
            title: Text('Emoji and stickers', style: TextStyle(color: c.text)),
            trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
            onTap: onEmoji,
          ),
        ],
      ],
      if (_server && saved.owner) ...[
        gap(),
        ListTile(
          tileColor: c.sidebar,
          shape: context.shapes.surface(8),
          leading: Icon(Icons.key_rounded, color: c.textMuted),
          title: Text('Transfer ownership', style: TextStyle(color: c.text)),
          subtitle: Text(
            'Make someone else an owner of the server, and step down if you like',
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
          onTap: _saving ? null : _handOver,
        ),
      ],
      if (_roomUpgrade case RoomUpgrade(canUpgrade: true, recommended: final version?, successor: null)) ...[
        gap(),
        ListTile(
          key: const ValueKey('upgrade-room'),
          tileColor: c.sidebar,
          shape: context.shapes.surface(8),
          leading: Icon(Icons.upgrade_rounded, color: c.textMuted),
          title: Text('Upgrade to room version $version', style: TextStyle(color: c.text)),
          subtitle: Text(
            'It\'s on version ${_roomUpgrade!.version}; your homeserver makes new rooms on $version.',
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
          trailing: _upgrading
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(Icons.chevron_right_rounded, color: c.textMuted),
          onTap: _upgrading ? null : () => _upgrade(version),
        ),
      ],
      if (widget.onDelete case final onDelete? when !_server || saved.owner) ...[
        const SizedBox(height: 32),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: c.mention,
              side: BorderSide(color: c.mention),
            ),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: Text(switch (widget.kind) {
              SettingsKind.server => 'Delete server',
              SettingsKind.category => 'Delete category',
              _ => 'Delete channel',
            }),
            onPressed: () {
              Navigator.pop(context);
              onDelete();
            },
          ),
        ),
      ],
    ];
  }

  /// The slow mode picked, as one of [slowModeChoices].
  int get _slowModeValue => slowModeChoices.any((c) => c.$1 == _slowMode) ? _slowMode : 0;

  /// The welcome channel picked, when it's still one of the server's.
  String? get _welcomeValue => widget.welcomeChoices.any((c) => c.$1 == _welcome) ? _welcome : null;

  Future<void> _handOver() async {
    final saved = _saved;
    if (saved == null) return;
    final server = saved.name ?? 'the server';
    final picked = await pickNewOwner(
      context,
      widget.client,
      serverId: widget.roomId,
      server: server,
      creator: saved.creator,
    );
    if (picked == null || !mounted) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.client.handOverServer(serverId: widget.roomId, userId: picked.userId, stepDown: picked.stepDown);
      messenger.showSnackBar(SnackBar(content: Text('$server has a new owner')));
      if (!mounted) return;
      // Stepped down, there's little left here we may change.
      if (picked.stepDown) {
        Navigator.pop(context);
        return;
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Couldn\'t transfer ownership: ${errorText(e)}')));
    }
    if (mounted) setState(() => _saving = false);
  }

  /// A wide picture of the server's, [shown] as picked here or at [url],
  /// with buttons to change and remove it.
  Widget _wideRow(
    MiscordColors c,
    RoomSettings saved, {
    required _Icon? shown,
    required String? url,
    required String hint,
    required String noun,
    required VoidCallback choose,
    required VoidCallback remove,
  }) {
    final hasPicture = shown is _NewIcon || (shown is! _NoIcon && url != null);
    final allowed = saved.canChangeLook && !_saving;
    final picture = switch (shown) {
      _NewIcon(:final bytes) => Image(
        image: AnyPicture.memory(bytes, maxSide: 512),
        fit: BoxFit.cover,
        errorBuilder: brokenPicture(48),
      ),
      _NoIcon() => null,
      null => switch (url) {
        final url? => MxcImage(
          mxc: url,
          size: 480,
          placeholder: ColoredBox(color: c.elevated),
        ),
        null => null,
      },
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ShapeClip(
          shape: context.shapes.surface(),
          child: SizedBox(
            height: 140,
            width: double.infinity,
            child:
                picture ??
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        parseHexColor(_accent) ?? c.accent,
                        (parseHexColor(_accent) ?? c.accent).withValues(alpha: 0.3),
                      ],
                    ),
                  ),
                  child: Center(
                    child: Text(
                      hint,
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: allowed ? choose : null,
              child: Text(hasPicture ? 'Change $noun' : 'Upload $noun'),
            ),
            if (hasPicture) TextButton(onPressed: allowed ? remove : null, child: const Text('Remove')),
          ],
        ),
      ],
    );
  }

  Widget _iconRow(MiscordColors c, RoomSettings saved) {
    final icon = _icon;
    final shown = icon ?? _shownIcon;
    final iconShape = context.shapes.icon(88, active: true);
    final picture = switch (shown) {
      _NewIcon(:final bytes) => ShapeClip(
        shape: iconShape,
        child: Image(
          image: AnyPicture.memory(bytes, maxSide: 256),
          width: 88,
          height: 88,
          fit: BoxFit.cover,
          errorBuilder: brokenPicture(88),
        ),
      ),
      _ => Avatar(
        userId: widget.roomId,
        name: _nameValue.isEmpty ? '?' : _nameValue,
        mxc: shown is _NoIcon ? null : saved.avatarUrl,
        size: 88,
        shape: iconShape,
      ),
    };
    final hasIcon = shown is _NewIcon || (shown is! _NoIcon && saved.avatarUrl != null);
    final allowed = saved.canChangeAvatar && !_saving;
    return Row(
      children: [
        picture,
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('We recommend an image of at least 512×512.', style: TextStyle(color: c.textMuted, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                    onPressed: allowed ? _chooseIcon : null,
                    child: Text(hasIcon ? 'Change icon' : 'Upload icon'),
                  ),
                  if (hasIcon)
                    TextButton(
                      onPressed: allowed ? () => setState(() => _icon = _NoIcon()) : null,
                      child: const Text('Remove'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Picks a channel's symbol: its kind's own, or one of [channelSymbols].
class _SymbolPicker extends StatelessWidget {
  const _SymbolPicker({required this.kind, required this.value, required this.onChanged});

  final ChannelKind kind;
  final String? value;
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final onChanged = this.onChanged;
    Widget choice(String? name, String label, IconData icon) {
      final selected = name == value;
      return Tooltip(
        message: label,
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: InkWell(
            onTap: onChanged == null ? null : () => onChanged(name),
            customBorder: context.shapes.surface(8),
            child: Container(
              width: 44,
              height: 44,
              decoration: ShapeDecoration(
                color: selected ? c.hover : c.sidebar,
                shape: context.shapes
                    .surface(8)
                    .copyWith(side: BorderSide(color: selected ? c.accent : Colors.transparent, width: 2)),
              ),
              child: Icon(icon, size: 22, color: selected ? c.text : c.textMuted),
            ),
          ),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        choice(null, kind == ChannelKind.voice ? 'Speaker' : '#', channelGlyph(kind, null)),
        for (final s in channelSymbols) choice(s.name, s.label, s.icon),
      ],
    );
  }
}
