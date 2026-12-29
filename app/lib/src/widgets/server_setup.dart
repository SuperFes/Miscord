import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../channel_symbols.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'avatar.dart';
import 'discord_bring_over.dart';
import 'discord_moving.dart';
import 'invite_links.dart';
import 'new_message_dialog.dart';
import '../errors.dart';
import '../share_origin.dart';
import '../picture_formats.dart';
import '../picture_edit/edit.dart';
import '../picture_edit/editor.dart';
import '../l10n.dart';
import '../streamer_mode.dart';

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
    this.turnIntoForum,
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

  /// Makes text [channel] a forum, asking first.
  final void Function(Server server, Channel channel)? turnIntoForum;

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
  final file = await openFile(acceptedTypeGroups: [pictureTypes(label: words.images)]);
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
Map<ServerTemplate, (String, IconData, String)> get serverTemplates => <ServerTemplate, (String, IconData, String)>{
  ServerTemplate.starter: (words.createMyOwn, Icons.add_home_work_outlined, '#general and a voice channel'),
  ServerTemplate.gaming: (
    words.gaming,
    Icons.sports_esports_outlined,
    '#clips-and-highlights, #looking-for-group, squads',
  ),
  ServerTemplate.friends: (words.friends, Icons.favorite_outline_rounded, '#memes, #plans and a movie night'),
  ServerTemplate.study: (words.studyGroup, Icons.menu_book_outlined, '#homework-help, #resources, study rooms'),
  ServerTemplate.club: (words.club, Icons.groups_outlined, '#announcements, #events, a meeting room'),
  ServerTemplate.creators: (
    words.artistsAndCreators,
    Icons.palette_outlined,
    '#showcase, #feedback, #collabs, a studio',
  ),
  ServerTemplate.community: (
    words.localCommunity,
    Icons.location_city_outlined,
    '#introductions, #events, a town hall',
  ),
  ServerTemplate.developers: (words.developers, Icons.code_rounded, '#help, #showcase, pairing and standup'),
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
  late final _name = TextEditingController(text: context.l.sServer(widget.ownerName));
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
      context.l.couldntCreateTheServer,
    );
  }

  void _join() {
    final address = _address.text.trim();
    if (address.isEmpty) return;
    // An invite link, from this homeserver or another.
    if (inviteLinkCode(address) != null) {
      _run(() async => (await widget.client.useInviteLink(link: address)).space, context.l.couldntJoin4);
      return;
    }
    // A Discord person's own link, from a Discord server that moved here.
    if (discordJoinCode(address) case final code?) {
      _run(() async => (await widget.client.claimDiscordLink(code: code)).space, context.l.couldntJoin4);
      return;
    }
    _run(() => widget.client.joinServer(space: address, via: const []), context.l.couldntJoin4);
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
      _Step.choose => context.l.addAServer,
      _Step.create => context.l.customizeYourServer,
      _Step.join => context.l.joinAServer,
    },
    subtitle: switch (_step) {
      _Step.choose => context.l.yourServerIsWhereYouAnd,
      _Step.create => switch (serverTemplates[_template]) {
        (final title, _, final channels) when _template != ServerTemplate.starter => context.l.giveItANameAndAn(
          title,
          channels,
        ),
        _ => context.l.giveYourNewServerAPersonality,
      },
      _Step.join => context.l.enterAnInviteLinkOrA,
    },
    error: _error,
    body: switch (_step) {
      _Step.choose => _chooser(),
      _Step.create => _creator(),
      _Step.join => _joiner(),
    },
    actions: switch (_step) {
      _Step.choose => [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel))],
      _Step.create => [
        TextButton(onPressed: _working ? null : () => _go(_Step.choose), child: Text(context.l.back)),
        WorkingButton(label: context.l.create, working: _working, onPressed: _create),
      ],
      _Step.join => [
        TextButton(onPressed: _working ? null : () => _go(_Step.choose), child: Text(context.l.back)),
        WorkingButton(label: context.l.joinServer, working: _working, onPressed: _join),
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
          title: context.l.createMyOwn,
          subtitle: context.l.startsWithGeneralAndAVoice,
          onTap: () {
            _template = ServerTemplate.starter;
            _go(_Step.create);
          },
        ),
        const SizedBox(height: 16),
        Text(
          context.l.haveAnInviteAlready,
          textAlign: TextAlign.center,
          style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        FilledButton.tonal(onPressed: () => _go(_Step.join), child: Text(context.l.joinAServer)),
        if (_discord) ...[
          const SizedBox(height: 16),
          ChoiceTile(
            key: const Key('bring-over-discord'),
            icon: Icons.move_down_rounded,
            title: context.l.bringOverADiscordServer,
            subtitle: context.l.itsChannelsAndHistoryStillTalking,
            onTap: _bringOverDiscord,
          ),
        ],
        const SizedBox(height: 20),
        Text(
          context.l.startFromATemplate,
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
            message: icon == null ? context.l.chooseAnIcon : context.l.changeTheIcon,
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
                            context.l.upload2,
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
        FieldLabel(context.l.serverName),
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
        FieldLabel(context.l.whoCanJoin),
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
                title: context.l.onlyPeopleIInvite,
                subtitle: context.l.channelsAreEndToEndEncrypted,
              ),
              const SizedBox(height: 8),
              OptionTile(
                value: ServerAccess.link,
                selected: _access == ServerAccess.link,
                icon: Icons.link_rounded,
                title: context.l.anyoneWithTheLink,
                subtitle: context.l.forCommunitiesChannelsArentEncrypted,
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
        FieldLabel(context.l.inviteLinkOrAddress),
        TextField(
          controller: _address,
          autofocus: true,
          enabled: !_working,
          onSubmitted: (_) => _join(),
          decoration: const InputDecoration(hintText: 'https://matrix.to/#/#community:example.org'),
        ),
        const SizedBox(height: 12),
        FieldLabel(context.l.theyLookLike),
        for (final example in const ['https://matrix.to/#/#community:example.org', '#community:example.org'])
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(example, style: TextStyle(color: c.textMuted, fontSize: 13)),
          ),
        if (_discord)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(context.l.orYourOwnLinkFromMiscord, style: TextStyle(color: c.textMuted, fontSize: 13)),
          ),
      ],
    );
  }
}

/// Asks for a new channel's kind and name, then [create]s it.
Future<String?> showCreateChannelDialog(
  BuildContext context, {
  String? categoryName,
  required Future<String> Function(String name, ChannelKind kind, bool private, Duration? lasts) create,
}) => showDialog<String>(
  context: context,
  builder: (_) => CreateChannelDialog(categoryName: categoryName, create: create),
);

/// How long a new channel can last: for good, or a while.
const channelLengths = <Duration?>[null, Duration(hours: 1), Duration(hours: 4), Duration(days: 1), Duration(days: 7)];

String channelLengthLabel(L l, Duration? lasts) => switch (lasts) {
  null => l.lastsForGood,
  final d when d.inDays == 7 => l.lastsWeek,
  final d when d.inDays >= 1 => l.lastsDays(d.inDays),
  final d => l.lastsHours(d.inHours),
};

/// When a temporary channel ends, as a time today or a day and time.
String formatEnd(BuildContext context, DateTime at) {
  final now = DateTime.now();
  final time = TimeOfDay.fromDateTime(at).format(context);
  final today = at.year == now.year && at.month == now.month && at.day == now.day;
  return today ? time : '${MaterialLocalizations.of(context).formatMediumDate(at)}, $time';
}

class CreateChannelDialog extends StatefulWidget {
  const CreateChannelDialog({super.key, this.categoryName, required this.create});

  /// The category it goes in; none for the top of the server.
  final String? categoryName;

  /// [lasts] is how long a temporary channel lasts; none for good.
  final Future<String> Function(String name, ChannelKind kind, bool private, Duration? lasts) create;

  @override
  State<CreateChannelDialog> createState() => _CreateChannelDialogState();
}

class _CreateChannelDialogState extends State<CreateChannelDialog> {
  final _name = TextEditingController();
  var _kind = ChannelKind.text;
  var _private = false;
  Duration? _lasts;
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
      final id = await widget.create(name, _kind, _private, _lasts);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = context.l.couldntCreateTheChannel(errorText(e));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = _kind != ChannelKind.voice;
    return SetupDialog(
      busy: _working,
      title: context.l.createChannel,
      subtitle: widget.categoryName == null ? null : 'in ${widget.categoryName}',
      error: _error,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(context.l.channelType),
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
                  selected: _kind == ChannelKind.text,
                  icon: Icons.tag_rounded,
                  title: context.l.text,
                  subtitle: context.l.sendMessagesImagesGifsEmojiOpinions,
                ),
                const SizedBox(height: 8),
                OptionTile(
                  value: ChannelKind.voice,
                  selected: _kind == ChannelKind.voice,
                  icon: Icons.volume_up_rounded,
                  title: context.l.voice,
                  subtitle: context.l.hangOutTogetherByVoiceVideo,
                ),
                const SizedBox(height: 8),
                OptionTile(
                  value: ChannelKind.forum,
                  selected: _kind == ChannelKind.forum,
                  icon: Icons.forum_outlined,
                  title: context.l.forum,
                  subtitle: context.l.postsEachWithATitleTagsAnd,
                ),
                const SizedBox(height: 8),
                OptionTile(
                  value: ChannelKind.docs,
                  selected: _kind == ChannelKind.docs,
                  icon: Icons.description_outlined,
                  title: context.l.docs,
                  subtitle: context.l.pagesInMarkdownForRulesGuides,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FieldLabel(context.l.channelName),
          TextField(
            controller: _name,
            autofocus: true,
            enabled: !_working,
            maxLength: 100,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _create(),
            decoration: InputDecoration(
              counterText: '',
              hintText: text ? 'new-channel' : context.l.newChannel,
              prefixIcon: Icon(channelGlyph(_kind, null), size: 18, color: c.textMuted),
            ),
          ),
          const SizedBox(height: 16),
          PrivateSwitch(
            title: context.l.privateChannel,
            subtitle: context.l.onlyPeopleYouAddWillBe,
            value: _private,
            onChanged: _working ? null : (v) => setState(() => _private = v),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.timer_outlined, size: 20, color: c.textMuted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l.channelLasts,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                    ),
                    Text(context.l.channelLastsHelp, style: TextStyle(color: c.textMuted, fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<Duration?>(
                key: const ValueKey('channel-lasts'),
                value: _lasts,
                underline: const SizedBox.shrink(),
                onChanged: _working ? null : (v) => setState(() => _lasts = v),
                items: [
                  for (final lasts in channelLengths)
                    DropdownMenuItem(value: lasts, child: Text(channelLengthLabel(context.l, lasts))),
                ],
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: _working ? null : () => Navigator.pop(context), child: Text(context.l.cancel)),
        WorkingButton(
          label: context.l.createChannel,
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
          _error = context.l.couldntCreateTheCategory(errorText(e));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SetupDialog(
    busy: _working,
    title: context.l.createCategory,
    error: _error,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(context.l.categoryName),
        TextField(
          controller: _name,
          autofocus: true,
          enabled: !_working,
          maxLength: 100,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _create(),
          decoration: InputDecoration(counterText: '', hintText: context.l.newCategory),
        ),
        const SizedBox(height: 16),
        PrivateSwitch(
          title: context.l.privateCategory,
          subtitle: context.l.onlyPeopleYouAddWillBe2,
          value: _private,
          onChanged: _working ? null : (v) => setState(() => _private = v),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: _working ? null : () => Navigator.pop(context), child: Text(context.l.cancel)),
      WorkingButton(
        label: context.l.createCategory,
        working: _working,
        onPressed: _name.text.trim().isEmpty ? null : _create,
      ),
    ],
  );
}

/// Phones share links through the system's share sheet (Sailfish's too,
/// lib/src/sailfish.dart); desktops copy them.
bool sharesLinks(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.android || TargetPlatform.iOS => true,
  _ => false,
};

/// Hands [link] to another app on phones, or copies it, saying so.
Future<void> shareLink(BuildContext context, String link, {required String name}) async {
  if (sharesLinks(context)) {
    await SharePlus.instance.share(
      ShareParams(text: context.l.joinOnMatrix(name, link), subject: name, sharePositionOrigin: shareOrigin(context)),
    );
    return;
  }
  await Clipboard.setData(ClipboardData(text: link));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.linkToCopied(name))));
  }
}

/// Shares [server]'s link, for anyone in it, when its link lets people in.
Future<void> shareServer(BuildContext context, MiscordClient client, Server server) async {
  final name = server.name ?? 'the server';
  void say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  try {
    final link = await client.serverInviteLink(serverId: server.spaceId);
    if (!context.mounted) return;
    if (link == null) return say(context.l.onlyPeopleWhoAreInvitedCan(name));
    await shareLink(context, link, name: name);
  } catch (e) {
    if (context.mounted) say(context.l.couldntGetItsLink(errorText(e)));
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
        roomName: channel.kind != ChannelKind.voice ? '#${channel.name ?? 'channel'}' : channel.name ?? 'the channel',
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
    this.inviteLinkCalls,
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

  /// The homeserver's invite links for a space, for tests.
  final InviteLinkCalls Function(String space)? inviteLinkCalls;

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
      title: adding ? context.l.addMembersTo2(name) : context.l.inviteFriendsTo(name),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: query,
            autofocus: true,
            onChanged: onQueryChanged,
            decoration: InputDecoration(
              hintText: context.l.searchForFriendsOrUserServer,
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
          if (widget.server != null && !adding)
            InviteLinkSection(
              calls: widget.inviteLinkCalls?.call(_target) ?? InviteLinkCalls.of(widget.client, _target),
              name: widget.server!.name ?? name,
              fallback: _matrixLink(c, adding, name),
            )
          else
            _matrixLink(c, adding, name),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.done))],
    );
  }

  /// The server's or room's own link, for anyone to join it with when it's
  /// open to them.
  Widget _matrixLink(MiscordColors c, bool adding, String name) => FutureBuilder<String?>(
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
                adding ? context.l.onlyPeopleYouAddCanSee(name) : context.l.onlyPeopleYouInviteCanJoin(name),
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
                ? context.l.orSendItsLink
                : widget.channel
                ? context.l.orSendALinkTo(name)
                : context.l.orSendAServerInviteLink,
          ),
          Container(
            padding: const EdgeInsets.only(left: 12),
            decoration: ShapeDecoration(color: c.elevated, shape: context.shapes.field()),
            child: Row(
              children: [
                Expanded(
                  child: StreamerHidden(
                    what: StreamerHides.links,
                    compact: true,
                    child: SelectableText(link, maxLines: 1, style: TextStyle(color: c.text, fontSize: 14)),
                  ),
                ),
                if (sharesLinks(context))
                  IconButton(
                    tooltip: context.l.share,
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
                    child: Text(_copied ? context.l.copied : context.l.copy),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget _results(MiscordColors c) {
    final term = query.text.trim();
    if (term.isEmpty || (!searching && results.isEmpty)) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          term.isEmpty ? context.l.findPeopleYouShareARoom : context.l.nobodyFoundTryTheirFullMatrix,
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
        child: Text(_adding ? context.l.added : context.l.invited, style: TextStyle(color: c.textMuted)),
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
        child: Text(failed != null ? context.l.retry : (_adding ? context.l.add2 : context.l.invite)),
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
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(context.l.cancel)),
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
