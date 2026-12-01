import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../profiles.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/moderation.dart';
import '../widgets/server_setup.dart';
import '../widgets/server_tags.dart';
import '../media.dart';
import 'profile_editor.dart' show AccentPicker, UnsavedBar;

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

  /// The roles whose members may join a private channel or category.
  Set<String> _roles = {};

  /// The server's roles, for opening a private channel to them.
  List<ServerRole> _serverRoles = const [];

  bool get _server => widget.kind == SettingsKind.server;
  bool get _hasTopic => widget.kind != SettingsKind.category;

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _topic, _tagText, _address]) {
      c.addListener(() => setState(() {}));
    }
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _topic.dispose();
    _accentText.dispose();
    _tagText.dispose();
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
      if (!mounted) return;
      setState(() {
        _saved = settings;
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
          _accentChanged ||
          _tagChanged ||
          _privateChanged ||
          _rolesChanged ||
          _previewsChanged ||
          _addressChanged ||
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
        failures.add('$what: $e');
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
        failures.add('Address: $e');
      }
    }
    var previews = saved.linkPreviews;
    if (_previewsChanged &&
        await attempt('Link previews', () => client.setRoomLinkPreviews(roomId: id, enabled: _previews))) {
      previews = _previews;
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
        address: address,
        canChangeAddress: saved.canChangeAddress,
      );
      _reset();
      _shownBanner = shownBanner;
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

  Future<void> _chooseIcon() async {
    final picked = await widget.pickImage();
    if (picked != null && mounted) setState(() => _icon = _NewIcon(picked.$1, picked.$2));
  }

  Future<void> _chooseBanner() async {
    final picked = await widget.pickImage();
    if (picked != null && mounted) setState(() => _banner = _NewIcon(picked.$1, picked.$2));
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
            child: UnsavedBar(saving: _saving, onReset: () => setState(_reset), onSave: _save),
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
      ],
      if (_server) ...[
        gap(),
        FieldLabel('Banner'),
        _bannerRow(c, saved),
        why(saved.canChangeLook),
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
      if (widget.onDelete case final onDelete?) ...[
        const SizedBox(height: 32),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: c.mention,
              side: BorderSide(color: c.mention),
            ),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: Text(widget.kind == SettingsKind.category ? 'Delete category' : 'Delete channel'),
            onPressed: () {
              Navigator.pop(context);
              onDelete();
            },
          ),
        ),
      ],
    ];
  }

  Widget _bannerRow(MiscordColors c, RoomSettings saved) {
    final shown = _banner ?? _shownBanner;
    final hasBanner = shown is _NewIcon || (shown is! _NoIcon && saved.bannerUrl != null);
    final allowed = saved.canChangeLook && !_saving;
    final picture = switch (shown) {
      _NewIcon(:final bytes) => Image.memory(bytes, fit: BoxFit.cover),
      _NoIcon() => null,
      null => switch (saved.bannerUrl) {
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
                      'Shown above the channels',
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
              onPressed: allowed ? _chooseBanner : null,
              child: Text(hasBanner ? 'Change banner' : 'Upload banner'),
            ),
            if (hasBanner)
              TextButton(
                onPressed: allowed ? () => setState(() => _banner = _NoIcon()) : null,
                child: const Text('Remove'),
              ),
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
        child: Image.memory(bytes, width: 88, height: 88, fit: BoxFit.cover),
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
