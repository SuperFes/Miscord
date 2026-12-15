import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'avatar.dart';
import 'discord_bring_over.dart';
import 'discord_moving.dart';
import 'new_message_dialog.dart';
import '../errors.dart';
import '../share_origin.dart';
import '../picture_formats.dart';
import '../picture_edit/edit.dart';
import '../picture_edit/editor.dart';

/// What a server's menus can do to the server itself, for those allowed.
class ServerActions {
  const ServerActions({
    required this.invite,
    required this.createChannel,
    required this.createCategory,
    required this.deleteChannel,
    required this.deleteCategory,
    required this.leave,
    required this.settings,
    required this.editChannel,
    required this.editCategory,
    this.arrange,
    this.addMembers,
    this.inviteToChannel,
    this.streamFromObs,
    this.canGoLive,
    this.callLink,
    this.canMakeCallLinks,
    this.leaveChannel,
    this.serverProfile,
    this.joinRequests,
    this.share,
    this.editGuide,
    this.privacy,
  });

  /// What of ours the server's shown: what we're playing.
  final void Function(Server server)? privacy;

  final void Function(Server server) invite;

  /// Edits the server's guide for newcomers.
  final void Function(Server server)? editGuide;

  /// Hands on the link of a server anyone can join or ask to.
  final void Function(Server server)? share;

  /// Lists the people asking to join, to let them in or turn them away.
  final void Function(Server server)? joinRequests;

  /// A new channel in [category], or loose at the top of the server.
  final void Function(Server server, Category? category) createChannel;
  final void Function(Server server) createCategory;

  /// Deletes [channel], which is in [category] or loose in the server.
  final void Function(Server server, Category? category, Channel channel) deleteChannel;
  final void Function(Server server, Category category) deleteCategory;
  final void Function(Server server) leave;

  /// Opens a settings page.
  final void Function(Server server) settings;
  final void Function(Server server, Category? category, Channel channel) editChannel;
  final void Function(Server server, Category category) editCategory;

  /// Moves a channel or category by dragging: into [into] (the server
  /// itself when null), just before [before], or last.
  final Future<void> Function(Server server, String item, {String? into, String? before})? arrange;

  /// Adds people to the private channel or category [roomId], called [name].
  final void Function(Server server, String roomId, String name)? addMembers;

  /// Invites people to [channel], landing them in it: to the server first,
  /// for those not in it.
  final void Function(Server server, Channel channel)? inviteToChannel;

  /// Gives a stream key for going live in voice [channel] from OBS; none
  /// offered when it says the server can't take streams.
  final void Function(Server server, Channel channel)? streamFromObs;
  final bool Function()? canGoLive;

  /// Makes a link anyone can join voice [channel]'s call from; none offered
  /// when it says the server can't make them.
  final void Function(Server server, Channel channel)? callLink;
  final bool Function()? canMakeCallLinks;

  /// Leaves [channel], which stays listed to join again (unless private).
  final void Function(Server server, Channel channel)? leaveChannel;

  /// Edits how you look in the server.
  final void Function(Server server)? serverProfile;
}

/// Picks a picture file: its bytes and name.
typedef PickImage = Future<(Uint8List, String)?> Function();

Future<(Uint8List, String)?> pickPicture() async {
  final file = await openFile(acceptedTypeGroups: [pictureTypes(label: 'Images')]);
  if (file == null) return null;
  return (await file.readAsBytes(), file.name);
}

/// The rail's "+": make a server, or join one by its link or address.
/// Returns the server's ID.
Future<String?> showAddServerDialog(
  BuildContext context,
  MiscordClient client, {
  required String ownerName,
  PickImage pickImage = pickPicture,
}) => showDialog<String>(
  context: context,
  builder: (_) => AddServerDialog(client: client, ownerName: ownerName, pickImage: pickImage),
);

enum _Step { choose, create, join }

/// The templates a server can start from: a name, an icon and what's in
/// it, as the core lays them out.
const serverTemplates = <ServerTemplate, (String, IconData, String)>{
  ServerTemplate.starter: ('Create my own', Icons.add_home_work_outlined, '#general and a voice channel'),
  ServerTemplate.gaming: ('Gaming', Icons.sports_esports_outlined, '#clips-and-highlights, #looking-for-group, squads'),
  ServerTemplate.friends: ('Friends', Icons.favorite_outline_rounded, '#memes, #plans and a movie night'),
  ServerTemplate.study: ('Study group', Icons.menu_book_outlined, '#homework-help, #resources, study rooms'),
  ServerTemplate.club: ('Club', Icons.groups_outlined, '#announcements, #events, a meeting room'),
  ServerTemplate.creators: ('Artists and creators', Icons.palette_outlined, '#showcase, #feedback, #collabs, a studio'),
  ServerTemplate.community: ('Local community', Icons.location_city_outlined, '#introductions, #events, a town hall'),
  ServerTemplate.developers: ('Developers', Icons.code_rounded, '#help, #showcase, pairing and standup'),
};

class AddServerDialog extends StatefulWidget {
  const AddServerDialog({super.key, required this.client, required this.ownerName, this.pickImage = pickPicture});

  final MiscordClient client;

  /// Whose server it is, for the name it starts with.
  final String ownerName;
  final PickImage pickImage;

  @override
  State<AddServerDialog> createState() => _AddServerDialogState();
}

class _AddServerDialogState extends State<AddServerDialog> {
  var _step = _Step.choose;
  late final _name = TextEditingController(text: '${widget.ownerName}\'s server');
  final _address = TextEditingController();
  var _access = ServerAccess.invite;
  var _template = ServerTemplate.starter;
  (Uint8List, String)? _icon;
  bool _working = false;
  String? _error;

  /// Our server can bring Discord servers over.
  bool _discord = false;

  @override
  void initState() {
    super.initState();
    widget.client.canBringOverDiscord().then((can) {
      if (can && mounted) setState(() => _discord = true);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _bringOverDiscord() async {
    final space = await showDiscordBringOverDialog(context, widget.client);
    if (space != null && mounted) Navigator.pop(context, space);
  }

  void _go(_Step step) => setState(() {
    _step = step;
    _error = null;
  });

  Future<void> _run(Future<String> Function() action, String failure) async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final id = await action();
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = '$failure: ${errorText(e)}';
        });
      }
    }
  }

  void _create() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    _run(
      () => widget.client.createServer(
        name: name,
        icon: _icon?.$1,
        iconName: _icon?.$2 ?? '',
        access: _access,
        template: _template,
      ),
      'Couldn\'t create the server',
    );
  }

  void _join() {
    final address = _address.text.trim();
    if (address.isEmpty) return;
    // A Discord person's own link, from a Discord server that moved here.
    if (discordJoinCode(address) case final code?) {
      _run(() async => (await widget.client.claimDiscordLink(code: code)).space, 'Couldn\'t join');
      return;
    }
    _run(() => widget.client.joinServer(space: address, via: const []), 'Couldn\'t join');
  }

  Future<void> _chooseIcon() async {
    final chosen = await widget.pickImage();
    if (chosen == null || !mounted) return;
    final picked = await fitPicture(context, chosen, PictureFrame.icon);
    if (picked != null && mounted) setState(() => _icon = picked);
  }

  @override
  Widget build(BuildContext context) => SetupDialog(
    busy: _working,
    title: switch (_step) {
      _Step.choose => 'Add a server',
      _Step.create => 'Customize your server',
      _Step.join => 'Join a server',
    },
    subtitle: switch (_step) {
      _Step.choose =>
        'Your server is where you and your friends hang out. Make your own, or join one you\'ve been sent.',
      _Step.create => switch (serverTemplates[_template]) {
        (final title, _, final channels) when _template != ServerTemplate.starter =>
          '$title: $channels. Give it a name and an icon.',
        _ => 'Give your new server a personality with a name and an icon.',
      },
      _Step.join => 'Enter an invite link or a server\'s address.',
    },
    error: _error,
    body: switch (_step) {
      _Step.choose => _chooser(),
      _Step.create => _creator(),
      _Step.join => _joiner(),
    },
    actions: switch (_step) {
      _Step.choose => [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
      _Step.create => [
        TextButton(onPressed: _working ? null : () => _go(_Step.choose), child: const Text('Back')),
        WorkingButton(label: 'Create', working: _working, onPressed: _create),
      ],
      _Step.join => [
        TextButton(onPressed: _working ? null : () => _go(_Step.choose), child: const Text('Back')),
        WorkingButton(label: 'Join server', working: _working, onPressed: _join),
      ],
    },
  );

  Widget _chooser() {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChoiceTile(
          icon: Icons.add_home_work_outlined,
          title: 'Create my own',
          subtitle: 'Starts with #general and a voice channel',
          onTap: () {
            _template = ServerTemplate.starter;
            _go(_Step.create);
          },
        ),
        const SizedBox(height: 16),
        Text(
          'Have an invite already?',
          textAlign: TextAlign.center,
          style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        FilledButton.tonal(onPressed: () => _go(_Step.join), child: const Text('Join a server')),
        if (_discord) ...[
          const SizedBox(height: 16),
          ChoiceTile(
            key: const Key('bring-over-discord'),
            icon: Icons.move_down_rounded,
            title: 'Bring over a Discord server',
            subtitle: 'Its channels and history, still talking with Discord while people move',
            onTap: _bringOverDiscord,
          ),
        ],
        const SizedBox(height: 20),
        Text(
          'START FROM A TEMPLATE',
          style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        for (final MapEntry(key: template, value: (title, icon, channels)) in serverTemplates.entries)
          if (template != ServerTemplate.starter)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ChoiceTile(
                icon: icon,
                title: title,
                subtitle: channels,
                onTap: () {
                  _template = template;
                  _go(_Step.create);
                },
              ),
            ),
      ],
    );
  }

  Widget _creator() {
    final c = context.colors;
    final icon = _icon;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Tooltip(
            message: icon == null ? 'Choose an icon' : 'Change the icon',
            child: InkWell(
              key: const Key('server-icon'),
              onTap: _working ? null : _chooseIcon,
              customBorder: context.shapes.icon(80, active: true),
              child: icon == null
                  ? Container(
                      width: 80,
                      height: 80,
                      decoration: ShapeDecoration(
                        shape: context.shapes
                            .icon(80, active: true)
                            .copyWith(side: BorderSide(color: c.textFaint, width: 2)),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.photo_camera_outlined, color: c.textMuted),
                          const SizedBox(height: 2),
                          Text(
                            'UPLOAD',
                            style: TextStyle(color: c.textMuted, fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    )
                  : ShapeClip(
                      shape: context.shapes.icon(80, active: true),
                      child: Image(
                        image: AnyPicture.memory(icon.$1, maxSide: 256),
                        width: 80,
                        height: 80,
                        fit: BoxFit.cover,
                        errorBuilder: brokenPicture(80),
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FieldLabel('Server name'),
        TextField(
          controller: _name,
          autofocus: true,
          enabled: !_working,
          maxLength: 100,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _create(),
          decoration: const InputDecoration(counterText: ''),
        ),
        const SizedBox(height: 16),
        FieldLabel('Who can join'),
        RadioGroup<ServerAccess>(
          groupValue: _access,
          onChanged: (v) {
            if (v != null && !_working) setState(() => _access = v);
          },
          child: Column(
            children: [
              OptionTile(
                value: ServerAccess.invite,
                selected: _access == ServerAccess.invite,
                icon: Icons.lock_outline_rounded,
                title: 'Only people I invite',
                subtitle: 'Channels are end-to-end encrypted',
              ),
              const SizedBox(height: 8),
              OptionTile(
                value: ServerAccess.link,
                selected: _access == ServerAccess.link,
                icon: Icons.link_rounded,
                title: 'Anyone with the link',
                subtitle: 'For communities: channels aren\'t encrypted',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _joiner() {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel('Invite link or address'),
        TextField(
          controller: _address,
          autofocus: true,
          enabled: !_working,
          onSubmitted: (_) => _join(),
          decoration: const InputDecoration(hintText: 'https://matrix.to/#/#community:example.org'),
        ),
        const SizedBox(height: 12),
        FieldLabel('They look like'),
        for (final example in const ['https://matrix.to/#/#community:example.org', '#community:example.org'])
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(example, style: TextStyle(color: c.textMuted, fontSize: 13)),
          ),
        if (_discord)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'or your own link from /miscord, in a Discord server that moved here',
              style: TextStyle(color: c.textMuted, fontSize: 13),
            ),
          ),
      ],
    );
  }
}

/// Asks for a new channel's kind and name, then [create]s it.
Future<String?> showCreateChannelDialog(
  BuildContext context, {
  String? categoryName,
  required Future<String> Function(String name, ChannelKind kind, bool private) create,
}) => showDialog<String>(
  context: context,
  builder: (_) => CreateChannelDialog(categoryName: categoryName, create: create),
);

class CreateChannelDialog extends StatefulWidget {
  const CreateChannelDialog({super.key, this.categoryName, required this.create});

  /// The category it goes in; none for the top of the server.
  final String? categoryName;
  final Future<String> Function(String name, ChannelKind kind, bool private) create;

  @override
  State<CreateChannelDialog> createState() => _CreateChannelDialogState();
}

class _CreateChannelDialogState extends State<CreateChannelDialog> {
  final _name = TextEditingController();
  var _kind = ChannelKind.text;
  var _private = false;
  bool _working = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty || _working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final id = await widget.create(name, _kind, _private);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = 'Couldn\'t create the channel: ${errorText(e)}';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = _kind == ChannelKind.text;
    return SetupDialog(
      busy: _working,
      title: 'Create channel',
      subtitle: widget.categoryName == null ? null : 'in ${widget.categoryName}',
      error: _error,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel('Channel type'),
          RadioGroup<ChannelKind>(
            groupValue: _kind,
            onChanged: (v) {
              if (v == null || _working) return;
              setState(() => _kind = v);
            },
            child: Column(
              children: [
                OptionTile(
                  value: ChannelKind.text,
                  selected: text,
                  icon: Icons.tag_rounded,
                  title: 'Text',
                  subtitle: 'Send messages, images, GIFs, emoji, opinions and puns',
                ),
                const SizedBox(height: 8),
                OptionTile(
                  value: ChannelKind.voice,
                  selected: !text,
                  icon: Icons.volume_up_rounded,
                  title: 'Voice',
                  subtitle: 'Hang out together by voice, video and screen sharing',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FieldLabel('Channel name'),
          TextField(
            controller: _name,
            autofocus: true,
            enabled: !_working,
            maxLength: 100,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _create(),
            decoration: InputDecoration(
              counterText: '',
              hintText: text ? 'new-channel' : 'New Channel',
              prefixIcon: Icon(text ? Icons.tag_rounded : Icons.volume_up_rounded, size: 18, color: c.textMuted),
            ),
          ),
          const SizedBox(height: 16),
          PrivateSwitch(
            title: 'Private channel',
            subtitle: 'Only people you add will be able to see and join this channel.',
            value: _private,
            onChanged: _working ? null : (v) => setState(() => _private = v),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: _working ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        WorkingButton(
          label: 'Create channel',
          working: _working,
          onPressed: _name.text.trim().isEmpty ? null : _create,
        ),
      ],
    );
  }
}

/// Asks for a new category's name, then [create]s it.
Future<String?> showCreateCategoryDialog(
  BuildContext context, {
  required Future<String> Function(String name, bool private) create,
}) => showDialog<String>(
  context: context,
  builder: (_) => _CreateCategoryDialog(create: create),
);

class _CreateCategoryDialog extends StatefulWidget {
  const _CreateCategoryDialog({required this.create});

  final Future<String> Function(String name, bool private) create;

  @override
  State<_CreateCategoryDialog> createState() => _CreateCategoryDialogState();
}

class _CreateCategoryDialogState extends State<_CreateCategoryDialog> {
  final _name = TextEditingController();
  var _private = false;
  bool _working = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty || _working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final id = await widget.create(name, _private);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = 'Couldn\'t create the category: ${errorText(e)}';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SetupDialog(
    busy: _working,
    title: 'Create category',
    error: _error,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel('Category name'),
        TextField(
          controller: _name,
          autofocus: true,
          enabled: !_working,
          maxLength: 100,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _create(),
          decoration: const InputDecoration(counterText: '', hintText: 'New Category'),
        ),
        const SizedBox(height: 16),
        PrivateSwitch(
          title: 'Private category',
          subtitle: 'Only people you add will be able to see this category and the channels you make in it.',
          value: _private,
          onChanged: _working ? null : (v) => setState(() => _private = v),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: _working ? null : () => Navigator.pop(context), child: const Text('Cancel')),
      WorkingButton(label: 'Create category', working: _working, onPressed: _name.text.trim().isEmpty ? null : _create),
    ],
  );
}

/// Phones share links through the system's share sheet; desktops copy them.
bool sharesLinks(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.android || TargetPlatform.iOS => true,
  _ => false,
};

/// Hands [link] to another app on phones, or copies it, saying so.
Future<void> shareLink(BuildContext context, String link, {required String name}) async {
  if (sharesLinks(context)) {
    await SharePlus.instance.share(
      ShareParams(text: 'Join $name on Matrix: $link', subject: name, sharePositionOrigin: shareOrigin(context)),
    );
    return;
  }
  await Clipboard.setData(ClipboardData(text: link));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Link to $name copied')));
  }
}

/// Shares [server]'s link, for anyone in it, when its link lets people in.
Future<void> shareServer(BuildContext context, MiscordClient client, Server server) async {
  final name = server.name ?? 'the server';
  void say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  try {
    final link = await client.serverInviteLink(serverId: server.spaceId);
    if (!context.mounted) return;
    if (link == null) return say('Only people who are invited can join $name.');
    await shareLink(context, link, name: name);
  } catch (e) {
    if (context.mounted) say('Couldn\'t get its link: ${errorText(e)}');
  }
}

/// Invites people to a server one by one, and offers its link when anyone
/// may join with it.
Future<void> showInviteDialog(BuildContext context, MiscordClient client, Server server) => showDialog<void>(
  context: context,
  builder: (_) => InviteDialog(client: client, server: server),
);

/// Adds people to a private channel or category, [roomId], called [name].
Future<void> showAddMembersDialog(
  BuildContext context,
  MiscordClient client,
  Server server, {
  required String roomId,
  required String name,
}) => showDialog<void>(
  context: context,
  builder: (_) => InviteDialog(client: client, server: server, roomId: roomId, roomName: name),
);

/// Invites people to [channel] of [server], and to the server when they
/// aren't in it, with a link that lands in the channel when the server has
/// one.
Future<void> showChannelInviteDialog(BuildContext context, MiscordClient client, Server server, Channel channel) =>
    showDialog<void>(
      context: context,
      builder: (_) => InviteDialog(
        client: client,
        server: server,
        roomId: channel.roomId,
        roomName: channel.kind == ChannelKind.text ? '#${channel.name ?? 'channel'}' : channel.name ?? 'the channel',
        channel: true,
      ),
    );

/// Invites people to a room or group DM outside any server, [roomId],
/// called [name], and offers its link when anyone may join with it.
Future<void> showRoomInviteDialog(
  BuildContext context,
  MiscordClient client, {
  required String roomId,
  required String name,
}) => showDialog<void>(
  context: context,
  builder: (_) => InviteDialog(client: client, roomId: roomId, roomName: name),
);

class InviteDialog extends StatefulWidget {
  const InviteDialog({
    super.key,
    required this.client,
    this.server,
    this.roomId,
    this.roomName,
    this.channel = false,
    this.debounce = const Duration(milliseconds: 300),
  }) : assert(server != null || roomId != null),
       assert(!channel || (server != null && roomId != null));

  final MiscordClient client;

  /// The server to invite people to, or that [roomId] is in; none for a
  /// room outside any server.
  final Server? server;

  /// A private channel or category to add people to, instead of inviting
  /// them to the server; or, without a server, a room to invite them to.
  final String? roomId;
  final String? roomName;

  /// [roomId] is a channel of [server] to invite people to, rather than a
  /// private one to add them to.
  final bool channel;
  final Duration debounce;

  @override
  State<InviteDialog> createState() => _InviteDialogState();
}

enum _Invited { sending, sent }

class _InviteDialogState extends State<InviteDialog> with UserSearch {
  final _invited = <String, _Invited>{};
  final _failed = <String, String>{};

  /// Adding people to a private channel or category, not inviting them.
  bool get _adding => widget.server != null && widget.roomId != null && !widget.channel;

  /// Where an invite takes people: the server, or the room outside one.
  String get _target => widget.server?.spaceId ?? widget.roomId!;

  late final Future<String?> _link = _adding
      ? Future.value()
      : widget.channel
      ? widget.client.channelInviteLink(serverId: _target, roomId: widget.roomId!)
      : widget.client.serverInviteLink(serverId: _target);
  bool _copied = false;

  @override
  MiscordClient get searchClient => widget.client;

  @override
  Duration get searchDebounce => widget.debounce;

  Future<void> _invite(Profile p) async {
    setState(() {
      _invited[p.userId] = _Invited.sending;
      _failed.remove(p.userId);
    });
    try {
      if (widget.server == null || _adding) {
        await widget.client.addMembers(roomId: widget.roomId!, userIds: [p.userId]);
      } else if (widget.channel) {
        await widget.client.inviteToChannel(serverId: _target, roomId: widget.roomId!, userIds: [p.userId]);
      } else {
        await widget.client.inviteToServer(serverId: _target, userIds: [p.userId]);
      }
      if (mounted) setState(() => _invited[p.userId] = _Invited.sent);
    } catch (e) {
      if (mounted) {
        setState(() {
          _invited.remove(p.userId);
          _failed[p.userId] = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final adding = _adding;
    final name = widget.roomName ?? widget.server?.name ?? 'the server';
    return SetupDialog(
      title: adding ? 'Add members to $name' : 'Invite friends to $name',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: query,
            autofocus: true,
            onChanged: onQueryChanged,
            decoration: InputDecoration(
              hintText: 'Search for friends, or @user:server',
              prefixIcon: Icon(Icons.search_rounded, color: c.textFaint, size: 20),
              suffixIcon: searching
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 8),
          Flexible(child: _results(c)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: c.border),
          ),
          FutureBuilder<String?>(
            future: _link,
            builder: (context, snapshot) {
              final link = snapshot.data;
              if (snapshot.connectionState != ConnectionState.done) return const SizedBox(height: 40);
              if (link == null) {
                return Row(
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 16, color: c.textFaint),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        adding ? 'Only people you add can see $name.' : 'Only people you invite can join $name.',
                        style: TextStyle(color: c.textMuted, fontSize: 13),
                      ),
                    ),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FieldLabel(
                    widget.server == null
                        ? 'Or send its link'
                        : widget.channel
                        ? 'Or send a link to $name'
                        : 'Or send a server invite link',
                  ),
                  Container(
                    padding: const EdgeInsets.only(left: 12),
                    decoration: ShapeDecoration(color: c.elevated, shape: context.shapes.field()),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(link, maxLines: 1, style: TextStyle(color: c.text, fontSize: 14)),
                        ),
                        if (sharesLinks(context))
                          IconButton(
                            tooltip: 'Share',
                            onPressed: () => shareLink(context, link, name: name),
                            icon: Icon(Icons.share_rounded, color: c.textMuted, size: 20),
                          ),
                        Padding(
                          padding: const EdgeInsets.all(4),
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(80, 36),
                              backgroundColor: _copied ? c.online : null,
                            ),
                            onPressed: () async {
                              await Clipboard.setData(ClipboardData(text: link));
                              if (mounted) setState(() => _copied = true);
                            },
                            child: Text(_copied ? 'Copied' : 'Copy'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
    );
  }

  Widget _results(MiscordColors c) {
    final term = query.text.trim();
    if (term.isEmpty || (!searching && results.isEmpty)) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          term.isEmpty
              ? 'Find people you share a room with, or type someone\'s full Matrix ID.'
              : 'Nobody found. Try their full Matrix ID, like @name:example.org.',
          textAlign: TextAlign.center,
          style: TextStyle(color: c.textFaint, fontSize: 13),
        ),
      );
    }
    return ListView(
      shrinkWrap: true,
      children: [
        for (final p in results)
          PersonRow(profile: p, name: displayName(p.userId, p.displayName), trailing: _inviteButton(c, p)),
      ],
    );
  }

  Widget _inviteButton(MiscordColors c, Profile p) {
    final state = _invited[p.userId];
    final failed = _failed[p.userId];
    final button = switch (state) {
      _Invited.sent => TextButton(
        onPressed: null,
        child: Text(_adding ? 'Added' : 'Invited', style: TextStyle(color: c.textMuted)),
      ),
      _Invited.sending => const SizedBox(
        width: 80,
        child: Center(child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))),
      ),
      null => OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: failed == null ? c.online : c.mention,
          side: BorderSide(color: failed == null ? c.online : c.mention),
          minimumSize: const Size(80, 32),
        ),
        onPressed: () => _invite(p),
        child: Text(failed != null ? 'Retry' : (_adding ? 'Add' : 'Invite')),
      ),
    };
    return failed == null ? button : Tooltip(message: failed, child: button);
  }
}

/// Discord's "Private Channel" switch: a lock, what it means, and the toggle.
class PrivateSwitch extends StatelessWidget {
  const PrivateSwitch({super.key, required this.title, required this.subtitle, required this.value, this.onChanged});

  final String title;
  final String subtitle;
  final bool value;

  /// None while it can't change.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        customBorder: context.shapes.control(),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Icon(Icons.lock_outline_rounded, size: 20, color: c.textMuted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: TextStyle(color: c.textMuted, fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Switch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks before something that can't be undone, such as deleting a
/// channel. True when confirmed.
Future<bool> confirmDanger(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: dialog.colors.sidebar,
        title: Text(title),
        content: SizedBox(width: 400, child: Text(body)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: dialog.colors.mention),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// The frame the server dialogs share: title, a line under it, the body,
/// any error, and the buttons.
class SetupDialog extends StatelessWidget {
  const SetupDialog({
    super.key,
    required this.title,
    this.subtitle,
    required this.body,
    required this.actions,
    this.error,
    this.busy = false,
  });

  final String title;
  final String? subtitle;
  final Widget body;
  final List<Widget> actions;
  final String? error;

  /// Working on what it was asked: it stays open till that's done, so what
  /// comes of it isn't lost.
  final bool busy;

  @override
  Widget build(BuildContext context) => PopScope(canPop: !busy, child: _dialog(context));

  Widget _dialog(BuildContext context) {
    final c = context.colors;
    return Dialog(
      backgroundColor: c.sidebar,
      insetPadding: const EdgeInsets.all(16),
      shape: context.shapes.surface(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
              if (subtitle case final subtitle?) ...[
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textMuted, fontSize: 14),
                ),
              ],
              const SizedBox(height: 18),
              Flexible(child: SingleChildScrollView(child: body)),
              if (error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(error, style: TextStyle(color: c.mention, fontSize: 13)),
                ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  for (final (i, action) in actions.indexed) ...[if (i > 0) const SizedBox(width: 8), action],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small upper-case label above a field, as Discord's forms have.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(color: context.colors.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
    ),
  );
}

/// The main button of a dialog, with a spinner while its work runs.
class WorkingButton extends StatelessWidget {
  const WorkingButton({super.key, required this.label, required this.working, required this.onPressed});

  final String label;
  final bool working;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: working ? null : onPressed,
    style: FilledButton.styleFrom(minimumSize: const Size(120, 40)),
    child: working
        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : Text(label),
  );
}

/// A big button for one way forward, like "Create my own".
class ChoiceTile extends StatelessWidget {
  const ChoiceTile({super.key, required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.elevated,
      shape: context.shapes.surface(),
      child: InkWell(
        onTap: onTap,
        customBorder: context.shapes.surface(),
        hoverColor: c.hover,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: c.accent.withValues(alpha: 0.15), shape: BoxShape.circle),
                child: Icon(icon, color: c.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    Text(subtitle, style: TextStyle(color: c.textMuted, fontSize: 13)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// One of a few choices, as a card with a radio button.
class OptionTile<T> extends StatelessWidget {
  const OptionTile({
    super.key,
    required this.value,
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final T value;
  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // One item to a screen reader: the choice, what it means, and whether
    // it's picked.
    return MergeSemantics(
      child: Material(
        color: selected ? c.hover : c.elevated,
        shape: context.shapes.control(),
        child: InkWell(
          onTap: () => RadioGroup.maybeOf<T>(context)?.onChanged(value),
          customBorder: context.shapes.control(),
          hoverColor: c.hover,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            child: Row(
              children: [
                Icon(icon, color: c.textMuted, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                      ),
                      Text(subtitle, style: TextStyle(color: c.textMuted, fontSize: 12)),
                    ],
                  ),
                ),
                Radio<T>(value: value),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
