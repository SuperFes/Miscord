import 'package:flutter/services.dart';

import 'insights_screen.dart';

import 'package:material_ui/material_ui.dart';

import '../channel_symbols.dart';
import '../profiles.dart';
import '../disappearing.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../rust/api/upgrades.dart';
import '../theme.dart';
import '../widgets/channel_hooks.dart';
import '../widgets/activity_settings.dart' show ServerActivitySwitch;
import '../widgets/automod.dart' show AutoModDialog;
import '../widgets/workflows.dart' show WorkflowsDialog;
import '../widgets/avatar.dart';
import '../widgets/bots.dart';
import '../widgets/discord_moving.dart';
import '../widgets/invite_links.dart';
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
import '../l10n.dart';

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
    this.stage = false,
    required this.canEdit,
  });

  /// Its category, or its server when it's loose at the top.
  final String parentId;
  final bool joinsNew;

  /// Its symbol's name (see [channelSymbols]); none for its kind's own.
  final String? symbol;

  /// For adults: behind an "18 or over" the first time, pictures blurred.
  final bool nsfw;

  /// Voice channels: a stage, where a few speak and the rest listen.
  final bool stage;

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

  /// The disappearing-messages timer in milliseconds, 0 for off, as saved
  /// once it's been asked for, and as chosen.
  int? _savedTimer;
  int _timer = 0;

  /// Voice channels: their calls' quality; servers: the most their voice
  /// channels may be set to. In kbps, 0 for the default or no limit.
  int _voiceKbps = 0;
  int _streamKbps = 0;

  /// How a channel is listed, as saved and as changed here.
  late (bool, String?, bool) _savedListing = (
    widget.listing?.joinsNew ?? true,
    widget.listing?.symbol,
    widget.listing?.nsfw ?? false,
  );
  bool _joinsNew = true;
  String? _symbol;
  bool _nsfw = false;

  /// A voice channel's a stage, as saved and as chosen.
  late bool _savedStage = widget.listing?.stage ?? false;
  bool _stage = false;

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

  /// The homeserver makes invite links: the server has a page of them.
  bool _inviteLinks = false;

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
    _loadTimer();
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

  Future<void> _loadTimer() async {
    if (!_textChannel) return;
    try {
      final ms = (await widget.client.disappearingTimer(roomId: widget.roomId))?.toInt() ?? 0;
      if (mounted) setState(() => _savedTimer = _timer = ms);
    } catch (e) {
      debugPrint('disappearing timer: $e');
    }
  }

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
      title: context.l.upgradeThe(what),
      action: context.l.upgrade,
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
        tellApp(words.theIsUpgradedItsNewVersion(what));
      }
    } catch (e) {
      final text = words.couldntUpgradeThe(what, errorText(e));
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
      final inviteLinks = _server && await _canMakeInviteLinks();
      if (!mounted) return;
      setState(() {
        _saved = settings;
        _bots = bots;
        _fromDiscord = fromDiscord;
        _inviteLinks = inviteLinks;
        _overrides = overrides;
        _serverRoles = [...?roles?.roles.where((r) => !r.everyone)];
        _reset();
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  /// Whether the homeserver makes invite links; a failure only leaves the page out.
  Future<bool> _canMakeInviteLinks() async {
    try {
      return await widget.client.canMakeInviteLinks();
    } catch (_) {
      return false;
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
    _voiceKbps = saved?.voiceKbps ?? 0;
    _streamKbps = saved?.streamKbps ?? 0;
    _joinsNew = _savedListing.$1;
    _symbol = _savedListing.$2;
    _nsfw = _savedListing.$3;
    _stage = _savedStage;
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
  bool get _listingChanged =>
      widget.listing != null && ((_joinsNew, _symbol, _nsfw) != _savedListing || _stage != _savedStage);
  bool get _timerChanged => _savedTimer != null && _timer != _savedTimer;
  bool get _slowModeChanged => _textChannel && _slowMode != (_saved?.slowMode ?? 0);
  bool get _hasQuality => _server || widget.kind == SettingsKind.voiceChannel;
  bool get _qualityChanged =>
      _hasQuality && (_voiceKbps != (_saved?.voiceKbps ?? 0) || _streamKbps != (_saved?.streamKbps ?? 0));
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
          _timerChanged ||
          _qualityChanged ||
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
    if (_accessChanged && await attempt(words.whoCanJoin, () => client.setServerAccess(serverId: id, access: access))) {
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
          words.inviteSplash,
          () => client.setServerSplash(serverId: id, data: splash.bytes, filename: splash.filename),
        );
        if (ok) shownSplash = splash;
      case _NoIcon():
        if (await attempt(words.inviteSplash, () => client.setServerSplash(serverId: id, data: null, filename: ''))) {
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
    if (_accentChanged &&
        await attempt(words.accentColour2, () => client.setServerAccent(serverId: id, color: _accent))) {
      accent = _accent;
    }
    var tag = saved.tag;
    if (_tagChanged && await attempt(words.serverTag, () => client.setServerTag(serverId: id, tag: _tag))) {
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
    var (voiceKbps, streamKbps) = (saved.voiceKbps, saved.streamKbps);
    if (_qualityChanged &&
        await attempt(
          words.callQuality,
          () => client.setCallQuality(roomId: id, voiceKbps: _voiceKbps, streamKbps: _streamKbps),
        )) {
      (voiceKbps, streamKbps) = (_voiceKbps, _streamKbps);
    }
    var slowMode = saved.slowMode;
    if (_slowModeChanged && await attempt(words.slowMode, () => client.setSlowMode(roomId: id, seconds: _slowMode))) {
      slowMode = _slowMode;
    }
    if (_timerChanged &&
        await attempt(
          words.disappearingMessages,
          () => client.setDisappearingTimer(roomId: id, afterMs: _timer == 0 ? null : BigInt.from(_timer)),
        )) {
      _savedTimer = _timer;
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
        words.announcementChannel,
        () => client.setChannelOverrides(serverId: widget.serverId!, channelId: id, overrides: next),
      );
      if (ok) _overrides = ChannelOverrides(overrides: next, canEdit: before.canEdit);
    }
    var welcome = saved.welcomeChannel;
    if (_welcomeChanged &&
        await attempt(words.welcomeChannel, () => client.setWelcomeChannel(serverId: id, channelId: _welcome))) {
      welcome = _welcome;
    }
    var defaultNotify = saved.defaultNotify;
    if (_defaultNotifyChanged &&
        await attempt(
          words.defaultNotifications,
          () => client.setServerDefaultNotify(serverId: id, level: _defaultNotify),
        )) {
      defaultNotify = _defaultNotify;
    }
    var previews = saved.linkPreviews;
    if (_previewsChanged &&
        await attempt(words.linkPreviews, () => client.setRoomLinkPreviews(roomId: id, enabled: _previews))) {
      previews = _previews;
    }
    // Before moving it, as where it's listed is where it moves from.
    if (widget.listing case final listing? when (_joinsNew, _symbol, _nsfw) != _savedListing) {
      final (joinsNew, symbol, nsfw) = (_joinsNew, _symbol, _nsfw);
      if (await attempt(
        words.channelList,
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
    if (widget.listing case final listing? when _stage != _savedStage) {
      final stage = _stage;
      if (await attempt(
        words.stageChannel,
        () => client.setChannelStage(parentId: listing.parentId, channelId: id, stage: stage),
      )) {
        _savedStage = stage;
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
        voiceKbps: voiceKbps,
        streamKbps: streamKbps,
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
    SettingsKind.server => context.l.serverSettings,
    SettingsKind.category => context.l.categorySettings,
    _ => context.l.channelSettings,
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
            child: Text(context.l.youDontHavePermissionToChange, style: TextStyle(color: c.textFaint, fontSize: 12)),
          );
    return [
      if (_channel) ...[_iconRow(c, saved), gap()],
      if (_server) ...[
        Text(
          context.l.overview,
          style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
        ),
        gap(),
        _iconRow(c, saved),
        gap(),
        gap(),
      ],
      FieldLabel(switch (widget.kind) {
        SettingsKind.server => context.l.serverName,
        SettingsKind.category => context.l.categoryName,
        _ => context.l.channelName,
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
        FieldLabel(_server ? context.l.description : context.l.channelTopic),
        TextField(
          controller: _topic,
          enabled: saved.canChangeTopic && !_saving,
          minLines: 2,
          maxLines: 5,
          maxLength: 1024,
          decoration: InputDecoration(
            counterText: '',
            hintText: _server ? context.l.whatsThisServerAbout : context.l.letEveryoneKnowHowToUse,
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
            context.l.joinNewMembersToThisChannel,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(context.l.newcomersAreInItAsSoon, style: TextStyle(color: c.textMuted, fontSize: 12)),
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
            context.l.ageRestrictedChannel,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(context.l.forAdultsMembersSayTheyre18, style: TextStyle(color: c.textMuted, fontSize: 12)),
        ),
        why(listing.canEdit),
        if (widget.kind == SettingsKind.voiceChannel) ...[
          gap(),
          SwitchListTile(
            key: const ValueKey('channel-stage'),
            value: _stage,
            onChanged: listing.canEdit && !_saving ? (v) => setState(() => _stage = v) : null,
            tileColor: c.sidebar,
            secondary: Icon(Icons.podcasts_rounded, color: c.textMuted),
            title: Text(
              context.l.stageChannel,
              style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(context.l.stageChannelHelp, style: TextStyle(color: c.textMuted, fontSize: 12)),
          ),
          why(listing.canEdit),
        ],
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
                child: Text(context.l.noCategory, style: TextStyle(color: c.text)),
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
          child: Text(context.l.itGoesAtTheBottomOf, style: TextStyle(color: c.textFaint, fontSize: 12)),
        ),
      ],
      if (!_server && widget.serverId != null) ...[
        gap(),
        FieldLabel('Permissions'),
        PrivateSwitch(
          title: widget.kind == SettingsKind.category ? context.l.privateCategory : context.l.privateChannel,
          subtitle: widget.kind == SettingsKind.category
              ? context.l.onlyPeopleYouAddAndThe
              : context.l.onlyPeopleYouAddAndThe2,
          value: _private,
          onChanged: saved.canChangeAccess && !_saving ? (v) => setState(() => _private = v) : null,
        ),
        why(saved.canChangeAccess),
        if (_private && _serverRoles.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            context.l.rolesThatCanSeeIt,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(context.l.everyoneWithTheseRolesIsLet, style: TextStyle(color: c.textMuted, fontSize: 13)),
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
              _private ? context.l.peopleAlreadyInItKeepIt : context.l.everyoneInTheServerWillBe,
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
                  label: Text(context.l.addMembers),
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
          title: Text(context.l.rolePermissions, style: TextStyle(color: c.text)),
          subtitle: Text(context.l.whatEachRoleCanDoHere, style: TextStyle(color: c.textMuted, fontSize: 12)),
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
            context.l.linkPreviews,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(context.l.showWhatLinkedPagesAreAbout, style: TextStyle(color: c.textMuted, fontSize: 12)),
        ),
        why(saved.canChangeLinkPreviews),
        gap(),
        ListTile(
          key: const ValueKey('channel-background'),
          tileColor: c.sidebar,
          enabled: saved.canChangeBackground,
          leading: Icon(Icons.wallpaper_rounded, color: c.textMuted),
          title: Text(
            context.l.background,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            context.l.aPictureBehindTheChannelsMessages,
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
        if (widget.serverId case final serverId?) ...[
          gap(),
          ListTile(
            key: const ValueKey('channel-hooks'),
            tileColor: c.sidebar,
            leading: Icon(Icons.webhook_rounded, color: c.textMuted),
            title: Text(
              context.l.webhooksAndFeeds,
              style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(context.l.webhooksAndFeedsExplained, style: TextStyle(color: c.textMuted, fontSize: 12)),
            trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ChannelHooksPage(
                  client: widget.client,
                  serverId: serverId,
                  roomId: widget.roomId,
                  channelName: '#${saved.name ?? 'channel'}',
                ),
              ),
            ),
          ),
        ],
        gap(),
        FieldLabel(context.l.slowMode),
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
            context.l.howLongEveryoneWaitsBetweenMessages,
            style: TextStyle(color: c.textFaint, fontSize: 12),
          ),
        ),
        why(saved.canChangeSlowMode),
        if (_savedTimer != null) ...[
          gap(),
          FieldLabel(context.l.disappearingMessages),
          DropdownButtonFormField<int>(
            initialValue: _timer,
            key: ValueKey(('timer', _timer)),
            dropdownColor: c.panel,
            isExpanded: true,
            items: [
              for (final ms in [0, ...disappearingChoices().map((m) => m.toInt())])
                DropdownMenuItem(
                  value: ms,
                  child: Text(disappearingLabel(context, ms), style: TextStyle(color: c.text)),
                ),
            ],
            onChanged: saved.canChangeSlowMode && !_saving ? (v) => setState(() => _timer = v ?? 0) : null,
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(context.l.disappearingMessagesAbout, style: TextStyle(color: c.textFaint, fontSize: 12)),
          ),
        ],
        if (_overrides case final overrides?) ...[
          gap(),
          SwitchListTile(
            value: _announcement,
            onChanged: overrides.canEdit && !_saving ? (v) => setState(() => _announcement = v) : null,
            tileColor: c.sidebar,
            secondary: Icon(Icons.campaign_rounded, color: c.textMuted),
            title: Text(
              context.l.announcementChannel,
              style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(context.l.onlyRolesAllowedToPostHere, style: TextStyle(color: c.textMuted, fontSize: 12)),
          ),
          why(overrides.canEdit),
        ],
      ],
      if (widget.kind == SettingsKind.voiceChannel) ...[
        gap(),
        ..._quality(c, saved, allowed: saved.canChangeSlowMode),
        why(saved.canChangeSlowMode),
      ],
      if (_server) ...[
        gap(),
        FieldLabel('Banner'),
        _wideRow(
          c,
          saved,
          shown: _banner ?? _shownBanner,
          url: saved.bannerUrl,
          hint: context.l.shownAboveTheChannels,
          noun: 'banner',
          choose: _chooseBanner,
          remove: () => setState(() => _banner = _NoIcon()),
        ),
        why(saved.canChangeLook),
        gap(),
        FieldLabel('Tagline'),
        Text(context.l.aLineUnderTheServersName, style: TextStyle(color: c.textMuted, fontSize: 13)),
        const SizedBox(height: 8),
        TextField(
          controller: _tagline,
          enabled: saved.canChangeLook && !_saving,
          maxLength: 120,
          decoration: InputDecoration(hintText: context.l.whatTheServerIsAboutIn),
        ),
        gap(),
        FieldLabel(context.l.inviteSplash),
        Text(context.l.behindTheServersGuideAndIts, style: TextStyle(color: c.textMuted, fontSize: 13)),
        const SizedBox(height: 8),
        _wideRow(
          c,
          saved,
          shown: _splash ?? _shownSplash,
          url: saved.splashUrl,
          hint: context.l.shownBehindInvites,
          noun: 'splash',
          choose: _chooseSplash,
          remove: () => setState(() => _splash = _NoIcon()),
        ),
        gap(),
        FieldLabel(context.l.accentColour2),
        Text(context.l.tintsTheServersChannelListFor, style: TextStyle(color: c.textMuted, fontSize: 13)),
        const SizedBox(height: 8),
        AccentPicker(
          enabled: saved.canChangeLook && !_saving,
          value: _accent,
          text: _accentText,
          onChanged: (hex) => setState(() => _accent = hex),
        ),
        gap(),
        FieldLabel(context.l.serverTag),
        Text(context.l.upToLettersMembersCanWear(tagMax), style: TextStyle(color: c.textMuted, fontSize: 13)),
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
        FieldLabel(context.l.whoCanJoin),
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
                    title: context.l.onlyPeopleInvited,
                    subtitle: context.l.membersInviteWhoeverTheyLikeNobody,
                  ),
                  const SizedBox(height: 8),
                  OptionTile(
                    value: ServerAccess.knock,
                    selected: _access == ServerAccess.knock,
                    icon: Icons.front_hand_outlined,
                    title: context.l.anyoneCanAskToJoin,
                    subtitle: context.l.peopleWithTheLinkAskAnd,
                  ),
                  const SizedBox(height: 8),
                  OptionTile(
                    value: ServerAccess.link,
                    selected: _access == ServerAccess.link,
                    icon: Icons.link_rounded,
                    title: context.l.anyoneWithTheLink,
                    subtitle: context.l.theServersLinkOrAddressIs,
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
              _access == ServerAccess.link ? context.l.channelsMadeFromNowOnWont : context.l.channelsMadeFromNowOnWill,
              style: TextStyle(color: c.warning, fontSize: 13),
            ),
          ),
        gap(),
        SwitchListTile(
          value: _listed && _findable,
          onChanged: !_findable || !saved.canChangeAccess || _saving ? null : (v) => setState(() => _listed = v),
          tileColor: c.sidebar,
          title: Text(
            context.l.showInDiscover,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            _findable ? context.l.listItInYourHomeserversDirectory : context.l.onlyServersAnyoneCanJoinOr,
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
                : context.l.peopleCanJoinByThisAddress,
            helperMaxLines: 2,
          ),
        ),
        why(saved.canChangeAddress),
        gap(),
        FieldLabel(context.l.welcomeChannel),
        DropdownButtonFormField<String?>(
          initialValue: _welcomeValue,
          key: ValueKey(('welcome', _welcomeValue)),
          dropdownColor: c.panel,
          isExpanded: true,
          items: [
            DropdownMenuItem(
              value: null,
              child: Text(context.l.theFirstChannel, style: TextStyle(color: c.text)),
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
          child: Text(context.l.wherePeopleLandWhenTheyJoin, style: TextStyle(color: c.textFaint, fontSize: 12)),
        ),
        why(saved.canChangeLook),
        gap(),
        FieldLabel(context.l.defaultNotifications),
        DropdownButtonFormField<NotifyLevel?>(
          initialValue: _defaultNotify,
          key: ValueKey(('notify', _defaultNotify)),
          dropdownColor: c.panel,
          isExpanded: true,
          items: [
            DropdownMenuItem(
              value: null,
              child: Text(context.l.eachMembersOwnDefault, style: TextStyle(color: c.text)),
            ),
            DropdownMenuItem(
              value: NotifyLevel.all,
              child: Text(context.l.allMessages, style: TextStyle(color: c.text)),
            ),
            DropdownMenuItem(
              value: NotifyLevel.mentions,
              child: Text(context.l.onlyMentions, style: TextStyle(color: c.text)),
            ),
          ],
          onChanged: saved.canChangeLook && !_saving ? (v) => setState(() => _defaultNotify = v) : null,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            context.l.whatTheServersChannelsNotifyMembers,
            style: TextStyle(color: c.textFaint, fontSize: 12),
          ),
        ),
        why(saved.canChangeLook),
        gap(),
        ..._quality(c, saved, allowed: saved.canChangeLook),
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
            title: Text(context.l.roles, style: TextStyle(color: c.text)),
            subtitle: Text(
              context.l.groupMembersGiveThemPermissionsAnd,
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
            title: Text(context.l.bans, style: TextStyle(color: c.text)),
            subtitle: Text(context.l.peopleBannedFromTheServerAnd, style: TextStyle(color: c.textMuted, fontSize: 12)),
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
            title: Text(context.l.automodAndJoinGate, style: TextStyle(color: c.text)),
            subtitle: Text(
              context.l.blockedWordsLinksInvitesAndMass,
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
            key: const ValueKey('workflows'),
            tileColor: c.sidebar,
            shape: context.shapes.surface(8),
            leading: Icon(Icons.account_tree_outlined, color: c.textMuted),
            title: Text(context.l.workflows, style: TextStyle(color: c.text)),
            subtitle: Text(context.l.workflowsSubtitle, style: TextStyle(color: c.textMuted, fontSize: 12)),
            trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) =>
                  WorkflowsDialog(client: widget.client, serverId: widget.roomId, channels: widget.welcomeChoices),
            ),
          ),
          gap(),
          ListTile(
            key: const ValueKey('lockdown'),
            tileColor: c.sidebar,
            shape: context.shapes.surface(8),
            leading: Icon(Icons.lock_outline_rounded, color: c.textMuted),
            title: Text(context.l.lockdown, style: TextStyle(color: c.text)),
            subtitle: Text(context.l.duringARaidNobodyNewJoins, style: TextStyle(color: c.textMuted, fontSize: 12)),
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
        if (_inviteLinks) ...[
          gap(),
          ListTile(
            key: const ValueKey('invite links'),
            tileColor: c.sidebar,
            shape: context.shapes.surface(8),
            leading: Icon(Icons.link_rounded, color: c.textMuted),
            title: Text(context.l.inviteLinks, style: TextStyle(color: c.text)),
            subtitle: Text(context.l.inviteLinksSubtitle, style: TextStyle(color: c.textMuted, fontSize: 12)),
            trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => InviteLinksDialog(
                serverName: _saved?.name ?? 'the server',
                calls: InviteLinksCalls(
                  list: () => widget.client.inviteLinks(space: widget.roomId),
                  revoke: (code) => widget.client.revokeInviteLink(code: code),
                  nameOf: (id) => displayName(id, ProfileScope.maybeOf(context)?.of(id)?.displayName),
                ),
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
            title: Text(context.l.movingFromDiscord, style: TextStyle(color: c.text)),
            subtitle: Text(context.l.whoHasComeOverTellingEveryone, style: TextStyle(color: c.textMuted, fontSize: 12)),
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
            title: Text(context.l.bots, style: TextStyle(color: c.text)),
            subtitle: Text(
              context.l.addHomeserverBots(_bots.map((b) => b.name).join(', ')),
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
            title: Text(context.l.auditLog, style: TextStyle(color: c.text)),
            subtitle: Text(
              context.l.whoKickedBannedDeletedMessagesAnd,
              style: TextStyle(color: c.textMuted, fontSize: 12),
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
            onTap: onAuditLog,
          ),
          gap(),
          ListTile(
            key: const ValueKey('server-insights'),
            tileColor: c.sidebar,
            shape: context.shapes.surface(8),
            leading: Icon(Icons.insights_rounded, color: c.textMuted),
            title: Text(context.l.serverInsights, style: TextStyle(color: c.text)),
            subtitle: Text(context.l.whatsHappeningHereOver30Days, style: TextStyle(color: c.textMuted, fontSize: 12)),
            trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => InsightsScreen(
                  serverName: _saved?.name ?? '',
                  load: (offset) => widget.client.serverInsights(serverId: widget.roomId, offsetMinutes: offset),
                ),
              ),
            ),
          ),
        ],
        if (widget.onEmoji case final onEmoji?) ...[
          gap(),
          ListTile(
            tileColor: c.sidebar,
            shape: context.shapes.surface(8),
            leading: Icon(Icons.emoji_emotions_outlined, color: c.textMuted),
            title: Text(context.l.emojiAndStickers, style: TextStyle(color: c.text)),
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
          title: Text(context.l.transferOwnership, style: TextStyle(color: c.text)),
          subtitle: Text(context.l.makeSomeoneElseAnOwnerOf, style: TextStyle(color: c.textMuted, fontSize: 12)),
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
          title: Text(context.l.upgradeToRoomVersion(version), style: TextStyle(color: c.text)),
          subtitle: Text(
            context.l.itsOnVersionYourHomeserverMakes(_roomUpgrade!.version, version),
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
              SettingsKind.server => context.l.deleteServer,
              SettingsKind.category => context.l.deleteCategory,
              _ => context.l.deleteChannel,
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

  /// Call quality: for a voice channel, what its calls send at; for a
  /// server, the most its voice channels may be set to.
  List<Widget> _quality(MiscordColors c, RoomSettings saved, {required bool allowed}) {
    final l = context.l;
    final server = _server;
    String voice(int kbps) => kbps == 0 ? (server ? l.noLimit : l.standardVoiceQuality) : l.kbpsValue(kbps);
    // A screen goes at what its sharer picks; these are the most.
    String stream(int kbps) => kbps == 0 ? l.noLimit : l.mbpsValue((kbps / 1000).round());
    final voices = server ? const [0, 64, 96] : const [0, 64, 96, 128];
    const streams = [0, 3000, 6000, 10000, 15000];
    Widget pick(
      String label,
      String key,
      int value,
      List<int> choices,
      String Function(int) name,
      ValueChanged<int> set,
    ) {
      final shown = choices.contains(value) ? value : 0;
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: DropdownButtonFormField<int>(
          key: ValueKey((key, shown)),
          initialValue: shown,
          dropdownColor: c.panel,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [
            for (final kbps in choices)
              DropdownMenuItem(
                value: kbps,
                child: Text(name(kbps), style: TextStyle(color: c.text)),
              ),
          ],
          onChanged: allowed && !_saving ? (v) => setState(() => set(v ?? 0)) : null,
        ),
      );
    }

    return [
      FieldLabel(l.callQuality),
      pick(l.voiceQuality, 'voice-quality', _voiceKbps, voices, voice, (v) => _voiceKbps = v),
      pick(l.streamQuality, 'stream-quality', _streamKbps, streams, stream, (v) => _streamKbps = v),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          server ? l.serverCallQualityHint : l.callQualityHint,
          style: TextStyle(color: c.textFaint, fontSize: 12),
        ),
      ),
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
      messenger.showSnackBar(SnackBar(content: Text(context.l.couldntTransferOwnership(errorText(e)))));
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
              child: Text(hasPicture ? context.l.change(noun) : context.l.upload3(noun)),
            ),
            if (hasPicture) TextButton(onPressed: allowed ? remove : null, child: Text(context.l.remove2)),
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
              Text(context.l.weRecommendAnImageOfAt, style: TextStyle(color: c.textMuted, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                    onPressed: allowed ? _chooseIcon : null,
                    child: Text(hasIcon ? context.l.changeIcon : context.l.uploadIcon),
                  ),
                  if (hasIcon)
                    TextButton(
                      onPressed: allowed ? () => setState(() => _icon = _NoIcon()) : null,
                      child: Text(context.l.remove2),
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
        choice(null, kind == ChannelKind.voice ? context.l.speaker : '#', channelGlyph(kind, null)),
        for (final s in channelSymbols) choice(s.name, s.label, s.icon),
      ],
    );
  }
}
