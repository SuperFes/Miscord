import 'dart:async';

import 'dart:math' as math;

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../read_aloud.dart';
import '../screen_security.dart';
import '../disappearing.dart';
import '../sensitive.dart';
import '../appearance.dart' show AppearanceSettings, ChatFont, MessageDensity, chatLook, chatTextSizes;
import '../blocking.dart';
import '../message_header.dart';
import '../profiles.dart';
import '../gifs.dart' show gifsEnabled;
import '../media.dart';
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../emoji.dart' show emojiForGlyph;
import '../recent_emoji.dart';
import '../theme.dart';
import '../themes.dart' show legible;
import '../widgets/game_server_card.dart';
import '../widgets/avatar.dart';
import '../widgets/zoomable_image.dart';
import '../widgets/decorations.dart';
import '../widgets/scroll_through.dart';
import '../widgets/emoji_picker.dart';
import '../widgets/playing_now.dart' show playingLine;
import '../widgets/profile_card.dart' show statusLine;
import '../widgets/roles.dart';
import '../user_tags.dart' show UserTagChips, showUserTagEditor, UserTagScope;
import '../widgets/server_tags.dart';
import '../links.dart';
import '../favourite_gifs.dart';
import 'attachments.dart';
import 'edit_history.dart';
import 'emotes.dart';
import 'media_gallery.dart';
import 'swipe_to_reply.dart';
import 'code_block.dart';
import 'message_body.dart';
import 'link_preview.dart';
import 'open_link.dart' as open_link;
import 'mentions.dart';
import 'receipts.dart';
import 'location_card.dart';
import 'pins.dart';
import 'bot_prompts.dart';
import 'checklists.dart' show ChecklistActions, ChecklistCard;
import 'lfg.dart' show LfgActions, LfgCard;
import 'polls.dart' show AnonymousPollActions, AnonymousPollCard, PollCard;
import 'thread_reads.dart';
import 'threads.dart';
import 'uploads.dart';
import 'code_cards.dart';
import 'gif_player.dart';
import 'linked_media.dart';
import 'post_cards.dart';
import 'super_reactions.dart';

import 'package:share_plus/share_plus.dart';

import '../widgets/notify_menu.dart' show showContextMenu;
import '../share_origin.dart';
import 'message_speech.dart';
import '../widgets/pressable.dart';
import '../l10n.dart';
import '../errors.dart' show friendlyText;
import '../widgets/hover_tip.dart';
import '../data_saver.dart';

/// Reactions offered in the hover bar and long-press sheet.
const quickReactions = ['👍', '❤️', '😂', '🎉', '😮', '😢', '🔥', '👀'];

/// Callbacks a message can trigger.
class MessageActions {
  const MessageActions({
    required this.onReact,
    this.onSuperReact,
    required this.onReply,
    required this.onEdit,
    required this.onDelete,
    required this.onNeedReply,
    required this.roomName,
    this.memberOf,
    this.onMatrixLink,
    this.onShowEvent,
    this.onOpenThread,
    this.threadReads,
    this.onShowProfile,
    this.linkPreviews = false,
    this.bundledPreviews = false,
    this.onRemovePreviews,
    this.packs = const [],
    this.pins,
    this.deleteOthers = false,
    this.onReport,
    this.onWave,
    this.saved,
    this.onForward,
    this.onVote,
    this.onEndPoll,
    this.onAnswerPrompt,
    this.anonymousPolls,
    this.checklists,
    this.lfg,
    this.onError,
    this.messageLink,
    this.eventCard,
    this.verificationCard,
    this.onEmote,
    this.editHistory,
    this.blurMedia = false,
    this.roomId,
  });

  /// The room's ID, where something needs it said: opening a view-once
  /// message.
  final String? roomId;

  /// Pictures and videos blurred till tapped: in a channel for adults, or
  /// a DM from someone you share no server with, if chosen.
  final bool blurMedia;

  /// Fetches an edited message's versions, oldest first; null leaves
  /// "(edited)" a plain mark.
  final Future<List<EditVersion>> Function(EventEntry event)? editHistory;

  /// Opens a custom emoji's or sticker's card, to see its pack and take
  /// it for your own; null leaves them plain pictures.
  final void Function(BuildContext context, PackImage image)? onEmote;

  /// A request to verify's card, for its message: who it's to.
  final Widget Function(EventEntry event, String to)? verificationCard;

  /// A matrix.to link to a message, to copy or share.
  final String? Function(EventEntry event)? messageLink;

  /// An announced server event's card, for its message.
  final Widget Function(String serverId, String eventId, String body)? eventCard;

  /// Asks anonymous polls' counters; without it, they can't be voted in.
  final AnonymousPollActions? anonymousPolls;

  /// Ticks checklists and asks where they stand; without it, they're
  /// shown unticked.
  final ChecklistActions? checklists;

  /// Joins groups and asks who's in; without it, they're only shown.
  final LfgActions? lfg;

  /// Says something went wrong.
  final ValueChanged<String>? onError;

  /// Votes in a poll with the answers picked; null where we can't.
  final void Function(EventEntry event, List<String> answers)? onVote;

  /// Answers a bot's prompt on a message (MSC4139); null shows its
  /// buttons without letting them be used.
  final Future<void> Function(EventEntry event, String promptId, PromptAnswer answer)? onAnswerPrompt;

  /// Ends a poll of ours.
  final ValueChanged<EventEntry>? onEndPoll;

  /// Forwards a message to other channels and DMs; null leaves it out.
  final ValueChanged<EventEntry>? onForward;

  /// Saving messages for later and reminders of them; null leaves them out.
  final ({
    bool Function(String eventId) isSaved,
    void Function(String eventId) onToggle,
    void Function(String eventId) onRemind,
  })?
  saved;

  /// Whether [event] is a sent message, of a kind that can be forwarded.
  bool forwardable(EventEntry event) =>
      event.id is ItemId_Event &&
      event.sendState is SendState_Sent &&
      switch (event.content) {
        EntryContent_Text() || EntryContent_Media() || EntryContent_Sticker() || EntryContent_Gif() => true,
        _ => false,
      };

  /// [event]'s ID, if it's a sent message that can be saved.
  String? savable(EventEntry event) => switch ((saved, event.id, event.sendState, event.content)) {
    (null, _, _, _) || (_, _, _, EntryContent_Notice() || EntryContent_Joined() || EntryContent_Redacted()) => null,
    (_, ItemId_Event(:final field0), SendState_Sent(), _) => field0,
    _ => null,
  };

  final void Function(EventEntry event, String key) onReact;

  /// Reacts with a super reaction, bursting on everyone's screen; null
  /// leaves them out.
  final void Function(EventEntry event, String key)? onSuperReact;
  final ValueChanged<EventEntry> onReply;
  final ValueChanged<EventEntry> onEdit;
  final ValueChanged<EventEntry> onDelete;

  /// The replied-to event isn't loaded yet; ask for it.
  final ValueChanged<String> onNeedReply;

  /// Name of a room a notice refers to, if known.
  final String? Function(String roomId) roomName;

  /// A room member's profile and role, for name badges and read receipts.
  final Member? Function(String userId)? memberOf;

  /// Show a Matrix room or user a link points to; false if we can't.
  final bool Function(MatrixLink link)? onMatrixLink;

  /// Scroll to an earlier message in this room, such as the one a reply
  /// quotes.
  final ValueChanged<String>? onShowEvent;

  /// Open the thread a message starts, or start one. Null inside a thread.
  final ValueChanged<EventEntry>? onOpenThread;

  /// Which threads have replies we haven't read, for their chips.
  final ThreadReads? threadReads;

  /// Show someone's profile card beside where they were clicked.
  final void Function(String userId, Offset at)? onShowProfile;

  /// Preview linked pages; off in encrypted rooms.
  final bool linkPreviews;

  /// Show the previews senders bundle in their messages; on unless
  /// previews are off.
  final bool bundledPreviews;

  /// Takes the previews off one of our messages, for everyone.
  final ValueChanged<EventEntry>? onRemovePreviews;

  /// No previews at all, as an earlier version of a message shows.
  static const noPreviews = (
    bundled: <LinkPreview>[],
    urls: <String>[],
    code: <String>[],
    media: <String>[],
    posts: <String>[],
  );

  /// The previews [event] shows: the ones its sender bundled, or else the
  /// pages it links to, fetched by the homeserver; its links to code, which
  /// get cards of their own instead; and its links straight to videos and
  /// songs, which get players.
  ({List<LinkPreview> bundled, List<String> urls, List<String> code, List<String> media, List<String> posts})
  previewsOf(EventEntry event) {
    const none = noPreviews;
    if (event.content case EntryContent_Text(:final body, :final html)) {
      final links = previewUrls(
        body,
        extra: messageDoc(body: body, html: html).links,
      );
      final code = codeCardsEnabled.value
          ? [
              for (final url in links)
                if (isCodeLink(url)) url,
            ]
          : const <String>[];
      final media = linkedMediaEnabled.value
          ? [
              for (final url in links)
                if (linkedMediaKind(url) != null) url,
            ]
          : const <String>[];
      final posts = [
        for (final url in links)
          if (wantsPostCard(url)) url,
      ];
      bool notCode(String url) => !code.contains(url) && !media.contains(url) && !posts.contains(url);
      // A sender's preview may name the link otherwise than the message
      // does (Discord's, through the bridge, the site's own address for a
      // youtu.be link): one for a site whose links here have a card goes.
      final carded = {for (final url in posts) postLinkNetwork(url)};
      bool notCarded(String url) => notCode(url) && !(wantsPostCard(url) && carded.contains(postLinkNetwork(url)));
      if (event.bundledPreviews case final bundled?) {
        return (
          bundled: bundledPreviews
              ? [
                  for (final p in bundled)
                    if (notCarded(p.url)) p,
                ]
              : const [],
          urls: const [],
          code: code,
          media: media,
          posts: posts,
        );
      }
      return (
        bundled: const [],
        urls: linkPreviews ? links.where(notCode).toList() : const [],
        code: code,
        media: media,
        posts: posts,
      );
    }
    return none;
  }

  /// Whether [event] is ours and shows previews we could take off.
  bool canRemovePreviews(EventEntry event) {
    if (onRemovePreviews == null || !event.isOwn || !event.editable || event.id is! ItemId_Event) return false;
    final shown = previewsOf(event);
    return shown.bundled.isNotEmpty || shown.urls.isNotEmpty;
  }

  /// Custom emoji packs, for reacting with them and naming custom reactions.
  final List<ImagePack> packs;

  /// The room's pinned messages; null leaves pinning out.
  final PinActions? pins;

  /// Whether we may delete others' messages, as moderators do.
  final bool deleteOthers;

  /// Reports someone else's message to the homeserver's admins; null
  /// leaves reporting out.
  final ValueChanged<EventEntry>? onReport;

  /// Waves at someone who just joined, from their join line; null leaves
  /// the button out (outside a welcome channel).
  final void Function(String userId, String name)? onWave;

  /// Whether [event] is someone else's sent message, to report.
  bool canReport(EventEntry event) =>
      onReport != null &&
      !event.isOwn &&
      event.id is ItemId_Event &&
      event.content is! EntryContent_Redacted &&
      event.content is! EntryContent_Notice &&
      event.content is! EntryContent_Joined;

  /// Whether [event] is one we may delete: our own, or anyone's sent
  /// message when we moderate.
  bool canDelete(EventEntry event) =>
      event.isOwn ||
      deleteOthers &&
          event.id is ItemId_Event &&
          event.content is! EntryContent_Redacted &&
          event.content is! EntryContent_Notice &&
          event.content is! EntryContent_Joined;

  /// [event]'s ID, if it's a sent message that can be pinned and we may.
  String? pinnable(EventEntry event) => switch ((pins?.onPin, event.id, event.sendState, event.content)) {
    (null, _, _, _) || (_, _, _, EntryContent_Notice() || EntryContent_Joined() || EntryContent_Redacted()) => null,
    (_, ItemId_Event(:final field0), SendState_Sent(), _) => field0,
    _ => null,
  };

  /// Pins [event], or unpins it if it's pinned.
  void togglePin(EventEntry event) {
    final id = pinnable(event);
    if (id != null) pins!.onPin!(id, !pins!.pinned.contains(id));
  }

  bool isPinned(EventEntry event) => switch (event.id) {
    ItemId_Event(:final field0) => pins?.pinned.contains(field0) ?? false,
    _ => false,
  };

  /// Makes [child] open [userId]'s profile card when tapped.
  Widget profileTap(String userId, Widget child) {
    final show = onShowProfile;
    if (show == null) return child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTapUp: (d) => show(userId, d.globalPosition), child: child),
    );
  }

  /// Whether [event] can start a thread here: a sent message, outside a thread.
  bool canThread(EventEntry event) =>
      onOpenThread != null && event.canReply && event.id is ItemId_Event && event.sendState is SendState_Sent;

  void openLink(BuildContext context, String href, {String? text}) =>
      open_link.openLink(context, href, text: text, onMatrix: onMatrixLink);
}

/// Android and iOS, where long-press opens the message menu.
bool touchPlatform(BuildContext context) =>
    Theme.of(context).platform == TargetPlatform.android || Theme.of(context).platform == TargetPlatform.iOS;

/// The time of day of [timestampMs], 12 or 24 hours as the settings have it.
String formatTime(BuildContext context, BigInt timestampMs) =>
    chatLook(context).clock.format(context, DateTime.fromMillisecondsSinceEpoch(timestampMs.toInt()));

/// [timestampMs]'s time, with the day when it isn't today.
String formatStamp(BuildContext context, BigInt timestampMs) => formatStampAs(
  context,
  DateTime.fromMillisecondsSinceEpoch(timestampMs.toInt()),
  StampStyle.day,
  chatLook(context).clock,
);

class MessageTile extends StatefulWidget {
  /// How long a burst waits for its reaction to come back from the server
  /// before bursting anyway.
  static const burstWait = Duration(seconds: 4);

  const MessageTile({
    super.key,
    required this.event,
    required this.grouped,
    required this.actions,
    this.menu = true,
    this.sentTick = false,
    this.mosaic,
  });

  final EventEntry event;

  /// This message and the pictures and videos sent after it, shown
  /// together in its place (see [mediaRuns]); each has its own menu.
  final List<EventEntry>? mosaic;

  /// Our message in a DM with one person that's gone out but isn't seen
  /// yet. (There, receipts show only on what they've seen last.)
  final bool sentTick;

  /// Offers the hover bar and long-press menu; off where a message is only
  /// shown, such as the pinned list.
  final bool menu;

  /// Continues the previous message's group: no avatar or name.
  final bool grouped;
  final MessageActions actions;

  @override
  State<MessageTile> createState() => _MessageTileState();
}

/// The message whose hover bar has a reaction picker open, if any: no
/// other shows its bar meanwhile, or one under the picker would take the
/// pointer and the reaction would go to the wrong message.
final _pickingTile = ValueNotifier<Object?>(null);

class _MessageTileState extends State<MessageTile> {
  bool _hover = false;

  /// The hover bar floats in the overlay, pinned to the message's corner:
  /// where it reaches over the message above, the pointer is still on it,
  /// not on that message, which would take the click.
  final _bar = OverlayPortalController();

  /// The pointer is on the hover bar, which keeps it up.
  bool _onBar = false;

  /// The top of the scrolling list the message is in, in the overlay's
  /// coordinates, if it's in one.
  double? _listTop(BuildContext overlayChild) {
    final list = Scrollable.maybeOf(context)?.context.findRenderObject();
    final overlay = Overlay.maybeOf(overlayChild)?.context.findRenderObject();
    if (list is! RenderBox || overlay is! RenderBox || !list.attached || !list.hasSize) return null;
    final rect = MatrixUtils.transformRect(list.getTransformTo(overlay), Offset.zero & list.size);
    return rect.top;
  }

  bool get _showBar => (((_hover || _onBar) && !_otherPicking) || _picking) && _hasActions;

  /// A reaction picker from the hover bar is open: the bar stays while the
  /// pointer goes over to it.
  bool _picking = false;

  void _setPicking(bool open) {
    if (open) {
      _pickingTile.value = this;
      if (mounted) setState(() => _picking = true);
      return;
    }
    // Closing can come while the tree is being built or torn down.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pickingTile.value == this) _pickingTile.value = null;
      if (mounted && _picking) setState(() => _picking = false);
    });
  }

  static bool _mouse(PointerDeviceKind kind) => kind == PointerDeviceKind.mouse || kind == PointerDeviceKind.trackpad;

  /// Another message's picker is open.
  bool get _otherPicking => _pickingTile.value != null && _pickingTile.value != this;

  bool _requestedReply = false;
  StreamSubscription<SuperReaction>? _bursts;
  StreamSubscription<Set<String>>? _remembered;
  SuperReactions? _supers;

  /// Super reactions bursting over the message now: an ID, the emoji and
  /// where in the message it bursts from, its reaction.
  final _bursting = <(int, String, Offset, bool)>[];
  int _burstCount = 0;
  final _tileKey = GlobalKey();

  /// Each reaction's chip, to burst from.
  final _chipKeys = <String, GlobalKey>{};

  /// Bursts waiting for their reaction to show: the key, whether it's an
  /// upgrade, and how long it's waited for.
  final _waiting = <String, (bool, Timer)>{};

  /// Bursts [key] from its reaction: at once when it's showing, otherwise
  /// once it comes in (ours waits on the server), so the reaction shows
  /// first and bursts.
  void _burstWhenShown(String key, {bool upgrade = false}) {
    if (widget.event.reactions.any((r) => r.key == key)) {
      _burst(key, upgrade: upgrade);
      return;
    }
    _waiting.remove(key)?.$2.cancel();
    _waiting[key] = (
      upgrade,
      Timer(MessageTile.burstWait, () {
        if (_waiting.remove(key) != null && mounted) _burst(key, upgrade: upgrade);
      }),
    );
    setState(() {});
  }

  @override
  void didUpdateWidget(covariant MessageTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final r in widget.event.reactions) {
      if (_waiting.remove(r.key) case (final upgrade, final timer)?) {
        timer.cancel();
        _burst(r.key, upgrade: upgrade);
      }
    }
  }

  /// Bursts [key] from its reaction once it's laid out (a new one may not
  /// be yet), or from the message's left side if it can't be found.
  void _burst(String key, {bool upgrade = false}) {
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final tile = _tileKey.currentContext?.findRenderObject() as RenderBox?;
      final chip = _chipKeys[key]?.currentContext?.findRenderObject() as RenderBox?;
      if (tile == null || !tile.hasSize) return;
      final at = chip != null && chip.attached
          ? tile.globalToLocal(chip.localToGlobal(chip.size.center(Offset.zero)))
          : Offset(math.min(120, tile.size.width / 2), tile.size.height / 2);
      setState(() => _bursting.add((_burstCount++, key, at, upgrade)));
    });
  }

  /// The message a menu or sheet opened for: this one, or one of the
  /// pictures in its mosaic.
  EventEntry? _menuFor;
  EventEntry get _menuEvent => _menuFor ?? widget.event;

  String? get _eventId => switch (widget.event.id) {
    ItemId_Event(:final field0) => field0,
    _ => null,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final supers = SuperReactionScope.maybeOf(context);
    if (supers == _supers) return;
    _supers = supers;
    _bursts?.cancel();
    _remembered?.cancel();
    _remembered = supers?.remembered.listen((ids) {
      if (mounted && ids.contains(_eventId)) setState(() {});
    });
    _bursts = supers?.bursts.listen((r) {
      if (r.eventId != _eventId || !mounted) return;
      // Less motion: the reaction's sparkle shows it without the burst.
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        setState(() {});
        return;
      }
      _burstWhenShown(r.key, upgrade: r.upgraded);
    });
  }

  @override
  void initState() {
    super.initState();
    _pickingTile.addListener(_pickingChanged);
    // Always showing; it draws nothing while the bar's down.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _bar.show();
    });
  }

  void _pickingChanged() {
    if (_hover && mounted) setState(() {});
  }

  @override
  void dispose() {
    _pickingTile.removeListener(_pickingChanged);
    if (_pickingTile.value == this) _pickingTile.value = null;
    _bursts?.cancel();
    _remembered?.cancel();
    for (final (_, timer) in _waiting.values) {
      timer.cancel();
    }
    super.dispose();
  }

  /// Reacting with [key]: as a super reaction when [superReaction] and we may.
  void _react(String key, {bool superReaction = false}) {
    final e = _menuEvent;
    final onSuper = widget.actions.onSuperReact;
    if (superReaction && onSuper != null && e.id is ItemId_Event) {
      onSuper(e, key);
    } else {
      widget.actions.onReact(e, key);
    }
  }

  bool get _hasActions => widget.menu && widget.event.content is! EntryContent_Redacted;

  /// What can be done with the message, for its sheet on a phone and its
  /// right-click menu: reacting aside, which each shows its own way.
  List<_MenuAction> _menuActions({FavouriteGifs? favourites, String? selection}) {
    final e = _menuEvent;
    final a = widget.actions;
    final body = switch (e.content) {
      EntryContent_Text(:final body) => body,
      _ => null,
    };
    final gif = switch (e.content) {
      EntryContent_Gif(field0: final gif) => gif,
      _ => null,
    };
    final link = a.messageLink?.call(e);
    final phone = touchPlatform(context);
    return [
      if (selection != null && selection.isNotEmpty)
        _MenuAction(Icons.copy_rounded, 'Copy', () => Clipboard.setData(ClipboardData(text: selection))),
      if (e.canReply) _MenuAction(Icons.reply_rounded, 'Reply', () => a.onReply(e)),
      if (a.canThread(e))
        _MenuAction(
          threadIcon,
          e.thread == null ? context.l.createThread : context.l.openThread,
          () => a.onOpenThread!(e),
        ),
      if (e.editable) _MenuAction(Icons.edit_rounded, 'Edit', () => a.onEdit(e)),
      if (a.onForward != null && a.forwardable(e))
        _MenuAction(Icons.shortcut_rounded, 'Forward', () => a.onForward!(e)),
      if (phone && (body != null || link != null))
        _MenuAction(
          Icons.share_rounded,
          'Share…',
          () => SharePlus.instance.share(
            ShareParams(text: [?body, ?link].join('\n\n'), sharePositionOrigin: shareOrigin()),
          ),
        ),
      if (a.pinnable(e) != null)
        _MenuAction(
          a.isPinned(e) ? unpinIcon : pinIcon,
          a.isPinned(e) ? context.l.unpinMessage : context.l.pinMessage,
          () => a.togglePin(e),
        ),
      if (a.savable(e) case final id?) ...[
        _MenuAction(
          a.saved!.isSaved(id) ? Icons.bookmark_remove_rounded : Icons.bookmark_add_outlined,
          a.saved!.isSaved(id) ? context.l.removeFromSaved : context.l.saveForLater,
          () => a.saved!.onToggle(id),
        ),
        _MenuAction(Icons.alarm_rounded, context.l.remindMe2, () => a.saved!.onRemind(id)),
      ],
      if ((favourites, gif) case (final favourites?, final gif?))
        _MenuAction(
          favourites.contains(gif) ? Icons.star_rounded : Icons.star_outline_rounded,
          favourites.contains(gif)
              ? 'Remove from favourite ${gif.sticker ? 'stickers' : 'GIFs'}'
              : 'Add to favourite ${gif.sticker ? 'stickers' : 'GIFs'}',
          () => favourites.toggle(gif).catchError((Object _) {}),
        ),
      if (!e.isOwn && context.getInheritedWidgetOfExactType<UserTagScope>()?.notifier?.locked == false)
        _MenuAction(
          Icons.sell_outlined,
          'Tag ${displayName(e.sender, e.senderName)}…',
          () => showUserTagEditor(context, userId: e.sender, name: displayName(e.sender, e.senderName)),
        ),
      if (a.canRemovePreviews(e))
        _MenuAction(Icons.link_off_rounded, context.l.removeEmbeds, () => a.onRemovePreviews!(e)),
      if (body != null)
        _MenuAction(Icons.copy_all_rounded, context.l.copyText, () => Clipboard.setData(ClipboardData(text: body))),
      if (body != null && body.trim().isNotEmpty)
        _MenuAction(
          Icons.record_voice_over_outlined,
          context.l.readAloud,
          () => ReadAloud.instance.say(body, from: e.isOwn ? null : displayName(e.sender, e.senderName)),
        ),
      // A phone's text isn't selectable in the list, where a long press is
      // for this menu: here it is, to pick out a part.
      if (body != null && phone) _MenuAction(Icons.text_fields_rounded, context.l.selectText, () => _selectText(body)),
      if (link != null)
        _MenuAction(Icons.link_rounded, context.l.copyMessageLink, () => Clipboard.setData(ClipboardData(text: link))),
      if (a.canReport(e))
        _MenuAction(Icons.flag_outlined, context.l.reportMessage2, () => a.onReport!(e), danger: true),
      if (!e.isOwn && blocking.canBlock(e.sender))
        _MenuAction(
          Icons.block_rounded,
          blocking.has(e.sender)
              ? context.l.unblock3(displayName(e.sender, e.senderName))
              : 'Block ${displayName(e.sender, e.senderName)}',
          () => toggleBlock(context, e.sender, displayName(e.sender, e.senderName)),
          danger: !blocking.has(e.sender),
        ),
      if (a.canDelete(e)) _MenuAction(Icons.delete_rounded, 'Delete', () => a.onDelete(e), danger: true),
    ];
  }

  /// The message's text to select from, full screen.
  void _selectText(String body) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (page) => Scaffold(
        backgroundColor: page.colors.chat,
        appBar: AppBar(backgroundColor: page.colors.chat, title: Text(context.l.selectText)),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              body,
              style: TextStyle(color: page.colors.text, fontSize: 16, height: 1.4),
              contextMenuBuilder: (context, state) =>
                  AdaptiveTextSelectionToolbar.editableText(editableTextState: state),
            ),
          ),
        ),
      ),
    ),
  );

  /// The message as one item for a screen reader: who, when and what it
  /// answers, then what it says, with what can be done to it as actions,
  /// as its menu has them.
  Widget _speech(EventEntry e, String name, Widget child) {
    final a = widget.actions;
    final show = a.onShowProfile;
    Offset middle() {
      final box = _tileKey.currentContext?.findRenderObject() as RenderBox?;
      return box == null ? Offset.zero : box.localToGlobal(box.size.center(Offset.zero));
    }

    return Semantics(
      container: true,
      onLongPress: _hasActions && touchPlatform(context) ? _showSheet : null,
      label: messageSpeech(
        e,
        name: name,
        when: formatStamp(context, e.timestampMs),
        warning: switch (MessageShield.shown(e.shield)) {
          final shield? => MessageShield.explain(shield.reason),
          null => null,
        },
      ),
      customSemanticsActions: {
        if (_hasActions) ...{
          CustomSemanticsAction(label: context.l.addReaction): () => showEmojiSheet(
            context,
            packs: a.packs,
            onPick: (r) => a.onReact(e, r),
            onPickImage: (image) => a.onReact(e, image.url),
          ),
          for (final action in _menuActions(favourites: FavouriteGifsScope.read(context)))
            CustomSemanticsAction(label: action.label): action.onTap,
        },
        if (show != null) CustomSemanticsAction(label: context.l.sProfile(name)): () => show(e.sender, middle()),
        if (e.replyTo case final reply? when a.onShowEvent != null)
          CustomSemanticsAction(label: context.l.goToTheMessageItAnswers): () => a.onShowEvent!(reply.eventId),
      },
      child: child,
    );
  }

  /// A right-click on the message: reacting, then the rest of the sheet.
  void _showMenu(Offset at, {EventEntry? of}) {
    if (!_hasActions) return;
    _menuFor = of;
    final e = _menuEvent;
    final a = widget.actions;
    final c = context.colors;
    Widget item(IconData icon, String label, VoidCallback onTap, {bool danger = false}) => MenuItemButton(
      onPressed: onTap,
      leadingIcon: Icon(icon, size: 18, color: danger ? c.mention : c.textMuted),
      style: MenuItemButton.styleFrom(minimumSize: const Size(220, 36)),
      child: Text(label, style: danger ? TextStyle(color: c.mention) : null),
    );
    showContextMenu(context, at, [
      item(Icons.add_reaction_outlined, context.l.addReaction, () {
        showEmojiSheet(
          context,
          packs: a.packs,
          onPick: (r) => a.onReact(e, r),
          onPickImage: (image) => a.onReact(e, image.url),
        );
      }),
      if (a.onSuperReact != null && _eventId != null)
        item(Icons.auto_awesome_rounded, context.l.superReaction, () {
          showEmojiSheet(
            context,
            packs: a.packs,
            onPick: (r) => a.onSuperReact!(e, r),
            onPickImage: (image) => a.onSuperReact!(e, image.url),
          );
        }),
      const Divider(height: 8),
      for (final action in _menuActions(favourites: FavouriteGifsScope.read(context)))
        item(action.icon, action.label, action.onTap, danger: action.danger),
    ]);
  }

  /// Selected text's menu: copying it, and what the message's own has.
  Widget _selectionMenu(BuildContext context, EditableTextState state) {
    final selection = state.textEditingValue.selection;
    final text = selection.isValid && !selection.isCollapsed ? selection.textInside(state.textEditingValue.text) : null;
    void close(VoidCallback f) {
      state.hideToolbar();
      f();
    }

    final actions = _hasActions ? _menuActions(favourites: FavouriteGifsScope.read(context)) : const <_MenuAction>[];
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: [
        if (text != null && text.isNotEmpty)
          ContextMenuButtonItem(
            label: context.l.copy,
            onPressed: () => close(() => Clipboard.setData(ClipboardData(text: text))),
          ),
        ContextMenuButtonItem(
          label: context.l.selectAll,
          onPressed: () => state.selectAll(SelectionChangedCause.toolbar),
        ),
        for (final action in actions.where((a) => a.label != context.l.copyText))
          ContextMenuButtonItem(label: action.label, onPressed: () => close(action.onTap)),
      ],
    );
  }

  /// One of the mosaic's pictures' menu: a sheet without a place to open at.
  void _mosaicMenu(EventEntry of, Offset? at) => at == null ? _showSheet(of: of) : _showMenu(at, of: of);

  void _showSheet({EventEntry? of}) {
    if (!_hasActions) return;
    _menuFor = of;
    final e = _menuEvent;
    final a = widget.actions;
    // The sheet is outside the home screen's scope.
    final favourites = FavouriteGifsScope.read(context);
    final recent = RecentEmojiScope.read(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.sidebar,
      showDragHandle: true,
      // As tall as it needs, scrolling past most of the screen.
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
      // Our most used reactions, should they come in while it's open.
      builder: (sheet) => ListenableBuilder(
        listenable: recent ?? const _Never(),
        builder: (sheet, _) {
          void run(VoidCallback f) {
            Navigator.pop(sheet);
            f();
          }

          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        for (final r in quickReactionsFor(context, 6, quickReactions, listen: false))
                          IconButton(
                            tooltip: context.l.reactWith(r),
                            onPressed: () => run(() {
                              RecentEmojiScope.read(context)?.use(r);
                              a.onReact(e, r);
                            }),
                            icon: Text(r, style: const TextStyle(fontSize: 26)),
                          ),
                        // Every emoji, and the server's, as the hover bar's button.
                        IconButton(
                          tooltip: context.l.addReaction,
                          onPressed: () => run(
                            () => showEmojiSheet(
                              context,
                              packs: a.packs,
                              onPick: (r) => a.onReact(e, r),
                              onPickImage: (image) => a.onReact(e, image.url),
                            ),
                          ),
                          icon: Icon(Icons.add_reaction_outlined, size: 26, color: context.colors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (a.onSuperReact != null && _eventId != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
                      child: Row(
                        children: [
                          ShaderMask(
                            shaderCallback: (rect) => const LinearGradient(colors: superColors).createShader(rect),
                            child: const Icon(Icons.auto_awesome_rounded, size: 20, color: Colors.white),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            context.l.superLabel,
                            style: TextStyle(color: context.colors.textMuted, fontWeight: FontWeight.w600),
                          ),
                          Expanded(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                for (final r in quickReactionsFor(context, 4, quickReactions, listen: false))
                                  IconButton(
                                    tooltip: context.l.superReaction,
                                    onPressed: () => run(() {
                                      RecentEmojiScope.read(context)?.use(r);
                                      a.onSuperReact!(e, r);
                                    }),
                                    icon: Text(r, style: const TextStyle(fontSize: 22)),
                                  ),
                                IconButton(
                                  tooltip: context.l.superReactionWithAnyEmoji,
                                  onPressed: () => run(
                                    () => showEmojiSheet(
                                      context,
                                      packs: a.packs,
                                      onPick: (r) => a.onSuperReact!(e, r),
                                      onPickImage: (image) => a.onSuperReact!(e, image.url),
                                    ),
                                  ),
                                  icon: Icon(Icons.add_reaction_outlined, size: 22, color: context.colors.textMuted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  for (final item in _menuActions(favourites: favourites))
                    ListTile(
                      leading: Icon(item.icon, color: item.danger ? context.colors.mention : null),
                      title: Text(item.label, style: item.danger ? TextStyle(color: context.colors.mention) : null),
                      onTap: () => run(item.onTap),
                    ),
                  // Shields too common to put on the message are explained here.
                  if (e.shield case final shield?)
                    ListTile(
                      leading: Icon(
                        shield.red ? Icons.gpp_bad_rounded : Icons.gpp_maybe_rounded,
                        color: shield.red ? context.colors.mention : context.colors.textFaint,
                      ),
                      title: Text(context.l.encryption),
                      subtitle: Text(MessageShield.explain(shield.reason)),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Faces of who has read this far, for the right-hand gutter.
  Widget? _receipts() {
    if (widget.sentTick) return const SentTick();
    final readBy = widget.event.readBy;
    if (readBy.isEmpty) return null;
    return ReadReceipts(userIds: readBy, memberOf: widget.actions.memberOf);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final e = widget.event;
    final receipts = _receipts();

    if (e.content is EntryContent_Joined) {
      final name = widget.actions.memberOf?.call(e.sender)?.name ?? displayName(e.sender, e.senderName);
      final onWave = widget.actions.onWave;
      return _SystemLine(
        text: welcomeLine(name, e.timestampMs.toInt()),
        stamp: formatStamp(context, e.timestampMs),
        receipts: _receipts(),
        action: onWave == null || e.isOwn
            ? null
            : TextButton.icon(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: () => onWave(e.sender, name),
                icon: const Text('👋'),
                label: Text(context.l.waveToSayHi),
              ),
      );
    }
    if (e.content case EntryContent_Notice(:final text, :final room)) {
      final subject = room == null ? null : widget.actions.roomName(room);
      return _SystemLine(
        text: room == null ? text : '$text ${subject == null ? context.l.aChannel : '#$subject'}',
        stamp: formatStamp(context, e.timestampMs),
        receipts: _receipts(),
      );
    }

    final reply = e.replyTo;
    if (reply != null && reply.body == null && !_requestedReply) {
      _requestedReply = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.actions.onNeedReply(reply.eventId));
    }

    final look = chatLook(context);
    final compact = look.density == MessageDensity.compact;
    final layout = look.header;
    // Compact lines each carry their name, IRC-style.
    final named = !widget.grouped || compact;
    final member = widget.actions.memberOf?.call(e.sender);
    // The name as it was when they sent it; failing that, as the room has
    // it now (a bridge's users, whose names the timeline may not have).
    final name = displayName(e.sender, e.senderName ?? member?.name);
    final role = member?.role;
    // Like Discord, a role colours the name; without one, the colour they
    // picked for this server, then for their profile (MSC4522), else a
    // stable per-user colour.
    final nameColor = role != null
        ? roleColor(context, role)
        : !named
        ? c.text
        : pickedNameColor(context, member?.nameColor, e.sender) ?? legible(userColor(e.sender), c.chat);
    final nameLine = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: widget.actions.profileTap(
            e.sender,
            Text(
              name,
              maxLines: compact ? 1 : null,
              overflow: compact ? TextOverflow.ellipsis : null,
              style: TextStyle(color: nameColor, fontWeight: FontWeight.w600, fontSize: 15),
            ),
          ),
        ),
        FlairTag(userId: e.sender, worn: false),
        if (member?.nowKnownAs case final now?)
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Tooltip(
                message: context.l.movedOverFromDiscord,
                child: widget.actions.profileTap(
                  now,
                  Text(
                    context.l.nowKnownAs(
                      widget.actions.memberOf?.call(now)?.name ??
                          displayName(now, ProfileScope.maybeOf(context)?.of(now)?.displayName),
                    ),
                    key: const ValueKey('now-known-as'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    Widget? headerPiece(HeaderPiece piece) => switch (piece) {
      HeaderPiece.name => nameLine,
      HeaderPiece.serverTag =>
        FlairTag.wornBy(context, e.sender) == null ? null : FlairTag(userId: e.sender, ghost: false, leading: 0),
      HeaderPiece.pronouns => switch (ProfileScope.maybeOf(context)?.of(e.sender)?.pronouns?.trim()) {
        final pronouns? when pronouns.isNotEmpty => Text(
          pronouns,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: c.textMuted, fontSize: 12),
        ),
        _ => null,
      },
      HeaderPiece.role => role == null ? null : RoleBadge(role: role),
      HeaderPiece.memberLabel => switch (member?.label) {
        final label? => MemberLabel(label: label),
        null => null,
      },
      HeaderPiece.tags =>
        UserTagChips.shownFor(context, e.sender).isEmpty
            ? null
            : UserTagChips(userId: e.sender, leading: 0, markOnly: compact),
      HeaderPiece.time => MessageStamp(timestampMs: e.timestampMs, style: layout.stamp),
      HeaderPiece.localTime => switch (e.localTime) {
        final t? when SenderClock.differs(e.timestampMs, t) => SenderClock(timestampMs: e.timestampMs, time: t),
        _ => null,
      },
      HeaderPiece.status => switch (e.status) {
        final status? => SentStatus(status: status),
        null => null,
      },
      HeaderPiece.playing => e.playing.isEmpty ? null : SentPlaying(playing: e.playing),
    };
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!widget.grouped && !compact)
          Padding(
            padding: const EdgeInsets.only(bottom: 1),
            // Said in the message's own words (see [_speech]).
            child: ExcludeSemantics(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 2,
                children: [for (final piece in layout.shown) ?headerPiece(piece)],
              ),
            ),
          ),
        if (e.forwarded case final f?)
          ExcludeSemantics(
            child: _ForwardedLabel(forwarded: f, actions: widget.actions),
          ),
        Opacity(
          opacity: e.sendState is SendState_Sending ? 0.55 : 1,
          child: switch (MessageShield.shown(e.shield)) {
            null => _Content(
              event: e,
              name: name,
              actions: widget.actions,
              selectionMenu: _selectionMenu,
              mosaic: widget.mosaic,
              onMosaicMenu: _hasActions ? _mosaicMenu : null,
            ),
            // In one place on every message, at the right beside its first
            // line, so a column of them reads at a glance rather than
            // following each message's length.
            final shield => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _Content(
                    event: e,
                    name: name,
                    actions: widget.actions,
                    selectionMenu: _selectionMenu,
                    mosaic: widget.mosaic,
                    onMosaicMenu: _hasActions ? _mosaicMenu : null,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 3),
                  child: MessageShield(shield: shield, size: 14),
                ),
              ],
            ),
          },
        ),
        if (e.sendState case SendState_Sending(:final sent, :final total) when total > BigInt.zero)
          _UploadProgress(sent: sent.toInt(), total: total.toInt()),
        if (e.sendState case SendState_Failed(:final message))
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              context.l.failedToSend(friendlyText(message)),
              style: TextStyle(color: c.mention, fontSize: 12),
            ),
          ),
        if (e.reactions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final r in e.reactions)
                  _ReactionChip(
                    key: _chipKeys.putIfAbsent(r.key, GlobalKey.new),
                    reaction: r,
                    packs: widget.actions.packs,
                    nameOf: (id) => displayName(id, widget.actions.memberOf?.call(id)?.name),
                    superReaction: _eventId != null && (_supers?.isSuper(_eventId!, r.key) ?? false),
                    // Joining in on a super reaction makes ours super too.
                    onTap: () => _react(
                      r.key,
                      superReaction: !r.byMe && _eventId != null && (_supers?.isSuper(_eventId!, r.key) ?? false),
                    ),
                  ),
                if (widget.menu)
                  _AddReactionChip(packs: widget.actions.packs, onPick: (key) => widget.actions.onReact(e, key)),
              ],
            ),
          ),
        if (e.thread case final thread? when widget.actions.onOpenThread != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: ListenableBuilder(
              listenable: widget.actions.threadReads ?? const _Never(),
              builder: (context, _) => ThreadChip(
                thread: thread,
                news: switch ((widget.actions.threadReads, _eventId)) {
                  (final reads?, final root?) => reads.of(root, thread.latest),
                  _ => null,
                },
                memberOf: widget.actions.memberOf,
                onTap: () => widget.actions.onOpenThread!(e),
              ),
            ),
          ),
      ],
    );

    final Widget line;
    if (compact) {
      // A time of day alone, first, keeps a column of its own, so the
      // names line up; anything longer goes in with the rest.
      final shown = [...layout.shown];
      final timeColumn = shown.firstOrNull == HeaderPiece.time && layout.stamp == StampStyle.time;
      line = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (timeColumn)
            SizedBox(
              width: 66,
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: ExcludeSemantics(
                  child: MessageStamp(timestampMs: e.timestampMs, style: layout.stamp, size: 11),
                ),
              ),
            ),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: math.min(280, MediaQuery.sizeOf(context).width * 0.4)),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ExcludeSemantics(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 2,
                  children: [for (final piece in timeColumn ? shown.skip(1) : shown) ?headerPiece(piece)],
                ),
              ),
            ),
          ),
          Expanded(child: body),
        ],
      );
    } else {
      line = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 58,
            child: ExcludeSemantics(
              child: widget.grouped
                  ? Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        _hover ? formatTime(context, e.timestampMs) : '',
                        style: TextStyle(color: c.textFaint, fontSize: 10.5),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: widget.actions.profileTap(
                          e.sender,
                          FlairAvatar(
                            userId: e.sender,
                            name: name,
                            mxc: e.senderAvatar ?? member?.avatarUrl,
                            play: _hover,
                            // As the message lands, not as history scrolls by.
                            playOnShow: landing(e.timestampMs.toInt()),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
          Expanded(child: body),
        ],
      );
    }
    final danger = MessageShield.shown(e.shield)?.red ?? false;
    // Compact groups sit closer together.
    final spacing = compact ? look.groupSpacing / 2 : look.groupSpacing;

    Widget tile = MouseRegion(
      key: _tileKey,
      // A mouse's hover only: a stylus near a phone's screen hovers too,
      // and the hover bar (and the time beside grouped messages) is no
      // phone's; the long press is.
      onEnter: (e) {
        if (_mouse(e.kind)) setState(() => _hover = true);
      },
      onHover: (e) {
        if (!_hover && _mouse(e.kind)) setState(() => _hover = true);
      },
      onExit: (_) {
        if (_hover) setState(() => _hover = false);
      },
      child: GestureDetector(
        // The long press is the message's own, in [_speech].
        excludeFromSemantics: true,
        onLongPress: touchPlatform(context) ? _showSheet : null,
        onSecondaryTapUp: touchPlatform(context) ? null : (d) => _showMenu(d.globalPosition),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              margin: EdgeInsets.only(top: widget.grouped ? 0 : spacing),
              padding: EdgeInsets.fromLTRB(16, compact ? 1 : 2, 48, compact ? 1 : 2),
              // Mentions in yellow; messages that may not be what they seem
              // in red, as well as their shield.
              decoration: BoxDecoration(
                color: e.highlighted
                    ? c.warning.withValues(alpha: 0.12)
                    : danger
                    ? c.mention.withValues(alpha: _hover ? 0.14 : 0.08)
                    : (_hover ? c.hover : null),
                border: e.highlighted || danger
                    ? Border(left: BorderSide(color: e.highlighted ? c.warning : c.mention, width: 2))
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (reply != null)
                    ExcludeSemantics(
                      child: _ReplyLine(
                        reply: reply,
                        onTap: switch (widget.actions.onShowEvent) {
                          final show? => () => show(reply.eventId),
                          null => null,
                        },
                      ),
                    ),
                  line,
                ],
              ),
            ),
            if (receipts != null) Positioned(right: 6, bottom: 3, child: receipts),
          ],
        ),
      ),
    );
    final lift = widget.grouped || compact ? -14.0 : 0.0;
    tile = OverlayPortal.overlayChildLayoutBuilder(
      controller: _bar,
      overlayChildBuilder: (context, info) {
        if (!_showBar) return const SizedBox.shrink();
        // The message's top right, in the overlay.
        final corner = MatrixUtils.transformPoint(info.childPaintTransform, Offset(info.childSize.width, 0));
        // Kept within the list, as the list clipped it when it was inside:
        // not over the channel's header, nor up for a message out of sight.
        var top = corner.dy + lift;
        final list = _listTop(context);
        if (list != null) {
          if (corner.dy + info.childSize.height <= list) return const SizedBox.shrink();
          top = math.max(top, list);
        }
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              right: info.overlaySize.width - corner.dx + 16,
              top: top,
              child: MouseRegion(
                onEnter: (_) => setState(() => _onBar = true),
                onExit: (_) => setState(() => _onBar = false),
                // The wheel over the bar scrolls the messages under it.
                child: ScrollThrough(
                  list: () => mounted ? Scrollable.maybeOf(this.context) : null,
                  child: _HoverBar(event: e, actions: widget.actions, onPicking: _setPicking, onMore: _showMenu),
                ),
              ),
            ),
          ],
        );
      },
      child: tile,
    );
    // Animated avatars and emoji in the message move while it's hovered.
    tile = Playing(play: _hover, child: tile);
    // Always a stack, so a burst starting doesn't rebuild the message.
    tile = Stack(
      clipBehavior: Clip.none,
      children: [
        tile,
        for (final (id, key, at, upgrade) in _bursting)
          Positioned(
            key: ValueKey(id),
            left: at.dx - SuperBurst.size.width / 2,
            top: at.dy - SuperBurst.size.height / 2,
            width: SuperBurst.size.width,
            height: SuperBurst.size.height,
            child: SuperBurst(
              emoji: key,
              upgrade: upgrade,
              onDone: () => setState(() => _bursting.removeWhere((b) => b.$1 == id)),
            ),
          ),
      ],
    );
    // On a touch screen, a swipe left replies.
    if (e.canReply) tile = SwipeToReply(onReply: () => widget.actions.onReply(e), child: tile);
    tile = _speech(e, name, tile);
    if (look.chatFont != ChatFont.inter) {
      tile = DefaultTextStyle.merge(
        style: TextStyle(fontFamily: look.chatFont.family),
        child: tile,
      );
    }
    // Scaled over the whole list already, where it's in one.
    if (look.chatTextSize == chatTextSizes.standard || context.getInheritedWidgetOfExactType<_ChatScaled>() != null) {
      return tile;
    }
    return _scaledText(context, look, tile);
  }
}

/// Text in the message, its name and times, scaled together to the chat
/// text size, over the system's own text scale.
Widget _scaledText(BuildContext context, AppearanceSettings look, Widget child) {
  final scale = look.chatTextSize / chatTextSizes.standard;
  final system = MediaQuery.textScalerOf(context);
  return MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: _Scaled(system, scale)),
    child: child,
  );
}

/// The chat text size put on a whole list of messages at once, rather than
/// on each: a tile that copies the screen's MediaQuery is built again
/// whenever any of it changes, as each frame of a phone's keyboard opening.
class ChatTextScale extends StatelessWidget {
  const ChatTextScale({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final look = chatLook(context);
    final marked = _ChatScaled(child: child);
    if (look.chatTextSize == chatTextSizes.standard) return marked;
    return _scaledText(context, look, marked);
  }
}

class _ChatScaled extends InheritedWidget {
  const _ChatScaled({required super.child});

  @override
  bool updateShouldNotify(_ChatScaled old) => false;
}

/// [base] then a linear [factor].
class _Scaled extends TextScaler {
  const _Scaled(this.base, this.factor);

  final TextScaler base;
  final double factor;

  @override
  double scale(double fontSize) => base.scale(fontSize) * factor;

  @override
  double get textScaleFactor => base.scale(1) * factor;

  @override
  bool operator ==(Object other) => other is _Scaled && other.base == base && other.factor == factor;

  @override
  int get hashCode => Object.hash(base, factor);
}

/// A picture with its sender's description: read by screen readers, shown
/// on hover, and behind the "ALT" badge on its corner for a tap.
class AltText extends StatelessWidget {
  const AltText({super.key, required this.alt, required this.child});

  final String alt;
  final Widget child;

  void _show(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.l.description),
      content: SizedBox(width: 400, child: SelectableText(alt)),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.done))],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: alt,
      image: true,
      excludeSemantics: true,
      child: Tooltip(
        message: alt,
        triggerMode: hoverOnly(context),
        waitDuration: const Duration(milliseconds: 600),
        child: Stack(
          children: [
            child,
            Positioned(
              left: 6,
              bottom: 6,
              child: GestureDetector(
                key: const ValueKey('alt-badge'),
                onTap: () => _show(context),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      context.l.alt,
                      style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One earlier version of [event], as its edit history shows it: [content]
/// drawn as the message is, without its link previews.
class MessageVersion extends StatelessWidget {
  const MessageVersion({super.key, required this.event, required this.content, required this.actions});

  final EventEntry event;
  final EntryContent content;
  final MessageActions actions;

  @override
  Widget build(BuildContext context) =>
      _Content(event: event, name: displayName(event.sender, event.senderName), actions: actions, version: content);
}

class _Content extends StatelessWidget {
  const _Content({
    required this.event,
    required this.name,
    required this.actions,
    this.selectionMenu,
    this.version,
    this.mosaic,
    this.onMosaicMenu,
  });

  final EventEntry event;

  /// Drawn instead of the message's own picture: it and those sent with it.
  final List<EventEntry>? mosaic;

  /// Opens one of [mosaic]'s menus: as a sheet without a place to open at.
  final void Function(EventEntry of, Offset? at)? onMosaicMenu;
  final String name;
  final MessageActions actions;

  /// An earlier version's content to draw instead of what [event] says now.
  final EntryContent? version;

  /// Selected text's menu, with the message's actions.
  final EditableTextContextMenuBuilder? selectionMenu;

  /// A message's text, from its [html] body when it has one, else its
  /// plain [body]; see [messageDoc]. [lead] starts it (an emote's sender
  /// name).
  Widget _text(BuildContext context, {required String body, String? html, String? lead, required TextStyle style}) {
    final c = context.colors;
    final doc = messageDoc(body: body, html: html);
    final nodes = doc.withLead([
      if (lead != null) ...[md.Element.text('em', lead), md.Text(' ')],
    ]);
    final styleSheet = _markdownStyle(context, style);
    final emotes = EmoteBuilder(
      size: doc.onlyEmotes ? 48 : 22,
      onTap: switch (actions.onEmote) {
        null => null,
        final open => (url, alt) => open(context, emoteImage(actions.packs, url: url, alt: alt)),
      },
    );
    // Only custom emoji: big, like jumbo emoji, and outside the Markdown
    // renderer, which holds every line to the text's height.
    if (doc.onlyEmotes && lead == null) {
      if (doc.blocks.single case md.Element(tag: 'p', :final children?)) {
        return Wrap(
          spacing: 4,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final node in children)
              if (node case md.Element(tag: 'emote'))
                emotes.emote(node)
              else if (node.textContent.trim() case final text when text.isNotEmpty)
                Text(text, style: const TextStyle(fontSize: 40, height: 1.2)),
          ],
        );
      }
    }
    final builders = <String, MarkdownElementBuilder>{
      'pre': CodeBlockBuilder(
        style: styleSheet.code ?? const TextStyle(fontFamily: 'monospace'),
        padding: styleSheet.codeblockPadding ?? const EdgeInsets.all(10),
        selectable: !touchPlatform(context),
      ),
      'emote': emotes,
      'math': MathBuilder(code: styleSheet.code ?? const TextStyle(fontFamily: 'monospace')),
      'mention': MentionBuilder(
        colors: c,
        userName: (id) => actions.memberOf?.call(id)?.name,
        roomName: actions.roomName,
        onTap: (target) => actions.openLink(context, matrixToUrl(target)),
      ),
    };
    return _Spoilers(
      builder: (revealed, reveal) {
        final formatting = FormattingBuilder(
          colors: c,
          code: styleSheet.code ?? const TextStyle(fontFamily: 'monospace'),
          builders: builders,
          onTapLink: (text, href) => actions.openLink(context, href, text: text),
          revealed: revealed,
          onReveal: reveal,
        );
        for (final tag in formattingTags) {
          builders[tag] = formatting;
        }
        return MarkdownBody(
          // Built again when a spoiler opens or the text changes (an edit):
          // the renderer only redraws for new source, and the source is the
          // same placeholder for every message of one paragraph.
          key: ValueKey((doc, lead, revealed.length)),
          data: NodesSyntax.source(nodes),
          blockSyntaxes: [NodesSyntax(nodes)],
          // Touch screens long-press for the message menu (it has "Copy text").
          selectable: !touchPlatform(context),
          // The package's default menu comes from Flutter's material library,
          // which finds no localizations under material_ui's MaterialApp.
          contextMenuBuilder:
              selectionMenu ?? (context, state) => AdaptiveTextSelectionToolbar.editableText(editableTextState: state),
          builders: builders,
          onTapLink: (text, href, _) {
            if (href != null) actions.openLink(context, href, text: text);
          },
          styleSheet: styleSheet,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Markdown renders RichText, which doesn't pick up the theme font on its own.
    final base = DefaultTextStyle.of(context).style.merge(TextStyle(color: c.text, fontSize: 15, height: 1.375));
    final faint = TextStyle(color: c.textFaint, fontStyle: FontStyle.italic, fontSize: 14);

    final content = version ?? event.content;
    switch (content) {
      case EntryContent_Text(:final body, :final html, :final emote, :final notice, :final edited, :final emojiOnly):
        final editMark = !edited || version != null
            ? null
            : switch (actions.editHistory) {
                null => Text(context.l.edited, style: TextStyle(color: c.textFaint, fontSize: 11)),
                _ => Pressable(
                  key: const ValueKey('edited'),
                  onTap: () => showEditHistory(context, event, actions),
                  label: context.l.editedSeeEarlierVersions,
                  child: ExcludeSemantics(
                    child: Tooltip(
                      message: context.l.seeEarlierVersions,
                      child: Text(context.l.edited, style: TextStyle(color: c.textFaint, fontSize: 11)),
                    ),
                  ),
                ),
              };
        // When it disappears, beside "edited".
        final gone = version == null ? event.expiresMs : null;
        final timer = gone == null ? null : DisappearsMark(expiresMs: gone);
        final edit = editMark != null && timer != null
            ? Row(mainAxisSize: MainAxisSize.min, children: [editMark, const SizedBox(width: 4), timer])
            : editMark ?? timer;
        if (emojiOnly) {
          return Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              Text(body, style: const TextStyle(fontSize: 44, height: 1.2)),
              ?edit,
            ],
          );
        }
        final previews = version != null ? MessageActions.noPreviews : actions.previewsOf(event);
        // A bot's prompts come with what to say in the message's place.
        final prompts = version == null ? event.prompts : null;
        final (shownBody, shownHtml) = switch (prompts?.intro) {
          final intro? => (intro, prompts!.introHtml),
          null => (body, html),
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _text(
              context,
              body: shownBody,
              html: shownHtml,
              lead: emote ? name : null,
              // An emote is italic throughout, its sender's name and all.
              style: switch ((notice, emote)) {
                (true, _) => base.copyWith(color: c.textMuted),
                (_, true) => base.copyWith(fontStyle: FontStyle.italic),
                _ => base,
              },
            ),
            ?edit,
            if (previews.code.isNotEmpty)
              CodeCards(urls: previews.code, onOpen: (url) => actions.openLink(context, url)),
            if (previews.media.isNotEmpty)
              LinkedMedia(urls: previews.media, onOpen: (url) => actions.openLink(context, url)),
            if (previews.posts.isNotEmpty)
              PostCards(
                urls: previews.posts,
                onOpen: (url) => actions.openLink(context, url),
                // A post that can't be had gets its page's preview instead.
                fallback: actions.linkPreviews
                    ? (url) => LinkPreviews(urls: [url], onOpen: (url) => actions.openLink(context, url))
                    : null,
              ),
            if ((prompts, event.id) case (final prompts?, ItemId_Event(field0: final eventId)))
              BotPromptsView(
                prompts: prompts,
                eventId: eventId,
                onAnswer: switch (actions.onAnswerPrompt) {
                  final answer? => (id, a) => answer(event, id, a),
                  null => (_, _) async {},
                },
                onOpenLink: (url, label) => actions.openLink(context, url, text: label),
                onError: actions.onError,
              ),
            if (previews.bundled.isNotEmpty || previews.urls.isNotEmpty)
              LinkPreviews(
                urls: previews.urls,
                bundled: previews.bundled,
                onOpen: (url) => actions.openLink(context, url),
                onRemove: actions.canRemovePreviews(event) ? () => actions.onRemovePreviews!(event) : null,
              ),
          ],
        );
      case EntryContent_Media(
        :final kind,
        :final filename,
        :final caption,
        :final captionHtml,
        :final size,
        :final sourceJson,
        :final width,
        :final height,
        :final animated,
        :final thumbnailJson,
        :final alt,
      ):
        if (mosaic case final events? when version == null && events.length > 1) {
          final shown = [
            for (final e in events)
              if (GalleryItem.of(e) case final item?) (e, item),
          ];
          return MediaMosaic(
            items: [for (final (_, item) in shown) item],
            onMenu: switch (onMosaicMenu) {
              null => null,
              final open => (i, at) => open(shown[i].$1, at),
            },
          );
        }
        final picture = kind == MediaKind.image && sourceJson != null
            ? _ImageAttachment(
                sourceJson: sourceJson,
                thumbnailJson: thumbnailJson,
                filename: filename,
                width: width,
                height: height,
                // Thumbnails don't move, so GIFs come whole, unless they're huge.
                whole: animated && (size == null || size < BigInt.from(_ImageAttachment.wholeLimit)),
                animated: animated,
                sent: event.sendState is SendState_Sent,
                bytes: size?.toInt(),
              )
            : null;
        // Opens once, full screen, with nothing to save it by.
        if (event.viewOnce && version == null && (kind == MediaKind.image || kind == MediaKind.video)) {
          final opened = OpenedOnceScope.maybeOf(context);
          final id = switch (event.id) {
            ItemId_Event(:final field0) => field0,
            _ => null,
          };
          return ViewOnceCard(
            video: kind == MediaKind.video,
            own: event.isOwn,
            opened: id != null && (opened?.has(id) ?? false),
            onOpen: id == null || opened == null || actions.roomId == null
                ? null
                : () => secureWhile(() async {
                    unawaited(opened.open(actions.roomId!, id));
                    if (kind == MediaKind.image && sourceJson != null) {
                      final full = MediaScope.maybeOf(context)?.attachment(sourceJson, null);
                      if (full != null) await showImageViewer(context, full, filename: filename);
                    } else {
                      await showDialog<void>(
                        context: context,
                        barrierColor: Colors.black87,
                        builder: (_) => Center(child: mediaAttachment(content, sent: true)),
                      );
                    }
                  }),
          );
        }
        var attachment = switch ((picture, alt)) {
          (final picture?, final alt?) => AltText(alt: alt, child: picture),
          (final picture?, null) => picture,
          _ => mediaAttachment(content, sent: event.sendState is SendState_Sent),
        };
        if (actions.blurMedia && version == null && (kind == MediaKind.image || kind == MediaKind.video)) {
          attachment = SensitiveMedia(id: '${event.id}', child: attachment);
        }
        if (caption == null || caption.trim().isEmpty) return attachment;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _text(context, body: caption, html: captionHtml, style: base),
            attachment,
          ],
        );
      case EntryContent_Gallery(:final caption, :final captionHtml, :final items):
        // Its pictures and videos as one mosaic, its other files under it.
        final shown = GalleryItem.allOf(event);
        final sent = event.sendState is SendState_Sent;
        Widget mosaic = MediaMosaic(items: shown);
        if (actions.blurMedia && version == null) mosaic = SensitiveMedia(id: '${event.id}', child: mosaic);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (caption != null && caption.trim().isNotEmpty)
              _text(context, body: caption, html: captionHtml, style: base),
            if (shown.isNotEmpty) mosaic,
            for (final part in items)
              if (part.kind != MediaKind.image && part.kind != MediaKind.video || part.sourceJson == null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: mediaAttachment(
                    EntryContent_Media(
                      kind: part.kind,
                      filename: part.filename,
                      size: part.size,
                      sourceJson: part.sourceJson,
                      width: part.width,
                      height: part.height,
                      mimetype: part.mimetype,
                      durationMs: part.durationMs,
                      thumbnailJson: part.thumbnailJson,
                      animated: part.animated,
                      voice: false,
                      alt: part.alt,
                    ),
                    sent: sent,
                  ),
                ),
          ],
        );
      case EntryContent_Sticker(:final body, :final sourceJson, :final width, :final height):
        if (sourceJson == null) return Text(context.l.sticker(body), style: faint);
        final url = plainMxc(sourceJson);
        return _ImageAttachment(
          sourceJson: sourceJson,
          filename: body,
          width: width,
          height: height,
          max: const Size(160, 160),
          fallback: const Size(160, 160),
          whole: true,
          sticker: true,
          // Only a picture that isn't encrypted can go in a pack.
          onTap: switch ((actions.onEmote, url)) {
            (final open?, final url?) => () => open(
              context,
              stickerImage(actions.packs, url: url, body: body, width: width, height: height),
            ),
            _ => null,
          },
        );
      case EntryContent_Gif(field0: final gif):
        return ValueListenableBuilder(
          valueListenable: gifsEnabled,
          builder: (context, shown, _) => switch (shown) {
            false => _text(context, body: gif.link, style: base),
            true when actions.blurMedia => SensitiveMedia(
              id: '${event.id}',
              child: ExternalGifView(gif: gif),
            ),
            true => ExternalGifView(gif: gif),
          },
        );
      case EntryContent_EventAnnouncement(:final serverId, event: final id, :final body):
        return actions.eventCard?.call(serverId, id, body) ?? _text(context, body: body, style: base);
      case EntryContent_VerificationRequest(:final to):
        return actions.verificationCard?.call(event, to) ?? Text(context.l.askedToVerify(to), style: faint);
      case EntryContent_Location(field0: final place):
        return LocationCard(location: place, sender: name, onOpenLink: (href) => actions.openLink(context, href));
      case EntryContent_Poll(field0: final poll)
          when poll.anonymous != null && actions.anonymousPolls != null && event.id is ItemId_Event:
        return AnonymousPollCard(
          poll: poll,
          eventId: (event.id as ItemId_Event).field0,
          mine: event.isOwn,
          actions: actions.anonymousPolls!,
          onError: actions.onError,
        );
      case EntryContent_Poll(field0: final poll):
        return PollCard(
          poll: poll,
          mine: event.isOwn,
          onVote: switch (actions.onVote) {
            final vote? when event.id is ItemId_Event => (answers) => vote(event, answers),
            _ => null,
          },
          onEnd: switch (actions.onEndPoll) {
            final end? when event.id is ItemId_Event => () => end(event),
            _ => null,
          },
        );
      case EntryContent_Checklist(field0: final list) when event.id is ItemId_Event:
        return ChecklistCard(
          list: list,
          eventId: (event.id as ItemId_Event).field0,
          mine: event.isOwn,
          sender: name,
          actions: actions.checklists,
          onError: actions.onError,
          nameOf: (id) => displayName(id, actions.memberOf?.call(id)?.name),
        );
      case EntryContent_Checklist(field0: final list):
        return ChecklistCard(list: list, eventId: '', mine: event.isOwn, sender: name);
      case EntryContent_Lfg(field0: final group):
        return LfgCard(
          group: group,
          eventId: switch (event.id) {
            ItemId_Event(:final field0) => field0,
            _ => '',
          },
          postedMs: event.timestampMs.toInt(),
          mine: event.isOwn,
          nameOf: (id) => displayName(id, actions.memberOf?.call(id)?.name),
          actions: actions.lfg,
          onError: actions.onError,
        );
      case EntryContent_GameServer(field0: final status):
        return GameServerCard(status: status);
      case EntryContent_Redacted():
        return Text(context.l.messageDeleted, style: faint);
      case EntryContent_UnableToDecrypt(:final reason):
        final (icon, text) = switch (reason) {
          Undecryptable.waiting => (Icons.lock_clock_rounded, context.l.waitingForTheKeyToDecrypt),
          Undecryptable.beforeJoined => (Icons.lock_rounded, context.l.sentBeforeYouJoinedWaitingFor),
          Undecryptable.notMarkedShared => (Icons.lock_rounded, context.l.sentBeforeYouJoinedAndNot),
          Undecryptable.historyNotShared => (Icons.lock_rounded, context.l.sentBeforeYouJoinedHistoryHere),
          Undecryptable.nobodyHasKeys => (Icons.lock_rounded, context.l.sentBeforeYouJoinedThoseWho),
          Undecryptable.nobodyToAsk => (Icons.lock_rounded, context.l.sentBeforeYouJoinedNobodyWho),
          Undecryptable.verifyThisSession => (Icons.gpp_maybe_rounded, context.l.verifyThisSessionToReadMessages),
          Undecryptable.noBackup => (Icons.lock_rounded, context.l.fromBeforeThisSessionSignedIn),
          Undecryptable.withheldUnverified => (Icons.gpp_maybe_rounded, context.l.theSenderOnlySharesKeysWith),
          Undecryptable.withheld => (Icons.lock_rounded, context.l.theSenderDidntShareThisMessage),
          Undecryptable.untrustedSender => (Icons.gpp_bad_rounded, context.l.hiddenSentFromADeviceIts),
          Undecryptable.notFromSender => (Icons.gpp_bad_rounded, context.l.hiddenNotFromItsSender),
        };
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: c.textFaint),
            const SizedBox(width: 6),
            Flexible(child: Text(text, style: faint)),
          ],
        );
      case EntryContent_Notice(:final text):
        return Text(text, style: faint);
      case EntryContent_Joined():
        return Text('${displayName(event.sender, event.senderName)} joined', style: faint);
      case EntryContent_Unsupported(:final description):
        return Text(description, style: faint);
    }
  }
}

/// Which of a message's spoilers are open, for [builder] to draw.
class _Spoilers extends StatefulWidget {
  const _Spoilers({required this.builder});

  final Widget Function(Set<int> revealed, ValueChanged<int> reveal) builder;

  @override
  State<_Spoilers> createState() => _SpoilersState();
}

class _SpoilersState extends State<_Spoilers> {
  final _revealed = <int>{};

  @override
  Widget build(BuildContext context) => widget.builder(_revealed, (i) => setState(() => _revealed.add(i)));
}

MarkdownStyleSheet _markdownStyle(BuildContext context, TextStyle base) {
  final c = context.colors;
  final mono = base.copyWith(fontFamily: 'monospace', fontSize: 13.5, backgroundColor: c.rail);
  return MarkdownStyleSheet(
    p: base,
    a: base.copyWith(color: c.link),
    code: mono,
    codeblockDecoration: ShapeDecoration(
      color: c.rail,
      shape: context.shapes.control(6).copyWith(side: BorderSide(color: c.elevated)),
    ),
    codeblockPadding: const EdgeInsets.all(10),
    blockquoteDecoration: BoxDecoration(
      border: Border(left: BorderSide(color: c.textFaint, width: 4)),
    ),
    blockquotePadding: const EdgeInsets.only(left: 12),
    blockquote: base.copyWith(color: c.textMuted),
    h1: base.copyWith(fontSize: 24, fontWeight: FontWeight.w800),
    h2: base.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
    h3: base.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
    listBullet: base,
    strong: const TextStyle(fontWeight: FontWeight.w700),
    tableHead: base.copyWith(fontWeight: FontWeight.w700),
    tableBody: base,
    tableBorder: TableBorder.all(color: c.elevated),
    tableHeadCellsDecoration: BoxDecoration(color: c.rail),
    tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    tableColumnWidth: const IntrinsicColumnWidth(),
  );
}

/// The small "replying to" line above a reply, with Discord's curved connector.
class _ReplyLine extends StatelessWidget {
  const _ReplyLine({required this.reply, this.onTap});

  final ReplyPreview reply;

  /// Shows the quoted message.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final sender = reply.sender;
    final line = Padding(
      padding: const EdgeInsets.only(left: 20, bottom: 2),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 12,
            margin: const EdgeInsets.only(top: 8, right: 4),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: c.textFaint, width: 2),
                left: BorderSide(color: c.textFaint, width: 2),
              ),
              borderRadius: const BorderRadius.only(topLeft: Radius.circular(6)),
            ),
          ),
          if (sender != null) ...[
            Avatar(userId: sender, name: displayName(sender, reply.senderName), size: 16),
            const SizedBox(width: 4),
            Text(
              displayName(sender, reply.senderName),
              style: TextStyle(color: userColor(sender), fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              (reply.body ?? context.l.loadingMessage).replaceAll('\n', ' '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.textMuted, fontSize: 13),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return line;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: line),
    );
  }
}

class _ReactionChip extends StatelessWidget {
  const _ReactionChip({
    super.key,
    required this.reaction,
    required this.onTap,
    this.packs = const [],
    this.superReaction = false,
    this.nameOf,
  });

  final Reaction reaction;
  final VoidCallback onTap;
  final List<ImagePack> packs;

  /// Who someone is, by name, for who reacted.
  final String Function(String userId)? nameOf;

  /// Names shown before "and N others".
  static const _named = 3;

  /// Someone sent it as a super reaction: it sparkles.
  final bool superReaction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final mine = reaction.byMe;
    final custom = reaction.key.startsWith('mxc://');
    final shortcode = custom
        ? emoteByUrl(packs, reaction.key)?.shortcode
        : emojiForGlyph(reaction.key)?.shortcodes.first;
    final names = [for (final s in reaction.senders) (nameOf ?? (id) => displayName(id, null))(s)];
    final shown = names.take(_named).toList();
    final others = reaction.count - shown.length;
    final who = switch ((shown.length, others)) {
      (0, _) => words.nPeople(reaction.count),
      (1, <= 0) => shown.single,
      (_, <= 0) => '${shown.sublist(0, shown.length - 1).join(', ')} and ${shown.last}',
      _ => words.andOthers(shown.join(', '), words.nOthers(others)),
    };
    final what = shortcode == null ? null : ':$shortcode:';
    final strong = TextStyle(color: c.text, fontWeight: FontWeight.w600);
    // Said as one: the emoji, how many, and who, as the tooltip shows.
    final glyph = custom ? (what ?? 'a custom emoji') : reaction.key;
    final spoken = [if (superReaction) 'super reaction', '$glyph ${reaction.count}', 'reacted by $who'].join(', ');
    return Pressable(
      onTap: onTap,
      selected: mine,
      label: spoken,
      child: ExcludeSemantics(
        child: Tooltip(
          // Long-pressed on a phone, a moment to read who.
          showDuration: const Duration(seconds: 3),
          richMessage: TextSpan(
            style: TextStyle(color: c.textMuted, fontSize: 13, height: 1.35),
            children: [
              // The emoji large, as Discord's card has it.
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: custom
                      ? EmoteImage(url: reaction.key, alt: what ?? '', size: 32)
                      : Text(reaction.key, style: const TextStyle(fontSize: 28, height: 1.1)),
                ),
              ),
              if (superReaction)
                TextSpan(
                  text: context.l.superReaction2,
                  style: TextStyle(color: superColors[0], fontWeight: FontWeight.w700),
                ),
              if (what != null) TextSpan(text: '$what ', style: strong),
              TextSpan(text: context.l.reactedBy),
              TextSpan(text: who, style: strong),
            ],
          ),
          child: InkWell(
            // The press and its focus are the Pressable's.
            canRequestFocus: false,
            onTap: onTap,
            customBorder: context.shapes.control(),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: ShapeDecoration(
                color: superReaction ? null : (mine ? c.accent.withValues(alpha: 0.18) : c.panel),
                gradient: superReaction
                    ? LinearGradient(colors: [for (final s in superColors) s.withValues(alpha: mine ? 0.32 : 0.2)])
                    : null,
                shape: context.shapes.control().copyWith(
                  side: BorderSide(color: superReaction ? superColors[0] : (mine ? c.accent : c.border)),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (custom)
                    EmoteImage(url: reaction.key, alt: shortcode == null ? '' : ':$shortcode:', size: 18)
                  else
                    Text(reaction.key, style: const TextStyle(fontSize: 15)),
                  const SizedBox(width: 5),
                  Text(
                    '${reaction.count}',
                    style: TextStyle(color: mine ? c.text : c.textMuted, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating action bar shown on hover, top-right of the message.
class _HoverBar extends StatelessWidget {
  const _HoverBar({required this.event, required this.actions, this.onPicking, this.onMore});

  final EventEntry event;
  final MessageActions actions;
  final ValueChanged<bool>? onPicking;

  /// Opens the whole message menu.
  /// Opens the message's menu at the button.
  final ValueChanged<Offset>? onMore;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget button(IconData icon, String tip, VoidCallback onTap, {Color? color}) => Tooltip(
      message: tip,
      child: InkWell(
        onTap: onTap,
        customBorder: context.shapes.control(4),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 19, color: color ?? c.textMuted),
        ),
      ),
    );

    return Material(
      color: c.elevated,
      elevation: 4,
      shadowColor: Colors.black54,
      shape: context.shapes.control(),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final r in quickReactionsFor(context, 3, quickReactions))
              InkWell(
                onTap: () {
                  RecentEmojiScope.read(context)?.use(r);
                  actions.onReact(event, r);
                },
                customBorder: context.shapes.control(4),
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Text(r, style: const TextStyle(fontSize: 17)),
                ),
              ),
            _ReactionMenu(packs: actions.packs, onOpenChanged: onPicking, onPick: (r) => actions.onReact(event, r)),
            if (actions.onSuperReact != null && event.id is ItemId_Event)
              _ReactionMenu(
                packs: actions.packs,
                superReaction: true,
                onOpenChanged: onPicking,
                onPick: (r) => actions.onSuperReact!(event, r),
              ),
            if (event.canReply) button(Icons.reply_rounded, 'Reply', () => actions.onReply(event)),
            if (actions.canThread(event))
              button(
                threadIcon,
                event.thread == null ? context.l.createThread : context.l.openThread,
                () => actions.onOpenThread!(event),
              ),
            if (event.editable) button(Icons.edit_rounded, 'Edit', () => actions.onEdit(event)),
            if (actions.pinnable(event) != null)
              actions.isPinned(event)
                  ? button(unpinIcon, context.l.unpinMessage, () => actions.togglePin(event))
                  : button(pinIcon, context.l.pinMessage, () => actions.togglePin(event)),
            if (actions.canDelete(event))
              button(Icons.delete_rounded, 'Delete', () => actions.onDelete(event), color: c.mention),
            if (onMore case final onMore?)
              Builder(
                builder: (more) => button(Icons.more_horiz_rounded, 'More', () {
                  final box = more.findRenderObject() as RenderBox?;
                  onMore(box == null ? Offset.zero : box.localToGlobal(box.size.bottomLeft(Offset.zero)));
                }),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReactionMenu extends StatelessWidget {
  const _ReactionMenu({required this.onPick, this.packs = const [], this.superReaction = false, this.onOpenChanged});

  /// Called with an emoji, or a custom emoji's `mxc://` URI.
  final ValueChanged<String> onPick;
  final ValueChanged<bool>? onOpenChanged;
  final List<ImagePack> packs;
  final bool superReaction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return EmojiPickerAnchor(
      onPick: onPick,
      packs: packs,
      onPickImage: (image) => onPick(image.url),
      onOpenChanged: onOpenChanged,
      builder: (context, toggle, _) => Tooltip(
        message: superReaction ? context.l.superReaction : context.l.addReaction,
        child: InkWell(
          onTap: toggle,
          customBorder: context.shapes.control(4),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: superReaction
                ? ShaderMask(
                    shaderCallback: (rect) => const LinearGradient(colors: superColors).createShader(rect),
                    child: const Icon(Icons.auto_awesome_rounded, size: 19, color: Colors.white),
                  )
                : Icon(Icons.add_reaction_outlined, size: 19, color: c.textMuted),
          ),
        ),
      ),
    );
  }
}

/// The faint smiley after a message's reactions, for adding another.
class _AddReactionChip extends StatelessWidget {
  const _AddReactionChip({required this.onPick, this.packs = const []});

  /// Called with an emoji, or a custom emoji's `mxc://` URI.
  final ValueChanged<String> onPick;
  final List<ImagePack> packs;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return EmojiPickerAnchor(
      onPick: onPick,
      packs: packs,
      onPickImage: (image) => onPick(image.url),
      builder: (context, toggle, open) => Semantics(
        container: true,
        child: Tooltip(
          message: context.l.addReaction,
          child: InkWell(
            onTap: toggle,
            customBorder: context.shapes.control(),
            child: Container(
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 7),
              decoration: ShapeDecoration(
                color: open ? c.elevated : c.panel,
                shape: context.shapes.control().copyWith(side: BorderSide(color: c.border)),
              ),
              child: Icon(Icons.add_reaction_outlined, size: 17, color: c.textMuted),
            ),
          ),
        ),
      ),
    );
  }
}

/// An inline image, sized from the event's dimensions so the list doesn't
/// jump when it loads. Tap to view it full size.
class _ImageAttachment extends StatefulWidget {
  const _ImageAttachment({
    required this.sourceJson,
    required this.filename,
    this.width,
    this.height,
    this.max = const Size(420, 320),
    this.fallback = const Size(320, 200),
    this.whole = false,
    this.animated = false,
    this.sticker = false,
    this.sent = true,
    this.thumbnailJson,
    this.onTap,
    this.bytes,
  });

  final String sourceJson;

  /// The file's size, if the message says, for data saver's "Tap to load".
  final int? bytes;

  /// A sticker's tap; others open the viewer.
  final VoidCallback? onTap;

  /// The sender's own thumbnail, which encrypted pictures need: the
  /// homeserver can't make one of what it can't read.
  final String? thumbnailJson;
  final String filename;
  final int? width;
  final int? height;
  final Size max;
  final Size fallback;

  /// Show the original file rather than a thumbnail, as for GIFs.
  final bool whole;
  final bool animated;

  /// Stickers have no frame and don't open the viewer.
  final bool sticker;

  /// Finished uploading, so it can be saved.
  final bool sent;

  /// Bytes up to which an animated image is shown whole.
  static const wholeLimit = 15 * 1000 * 1000;

  @override
  State<_ImageAttachment> createState() => _ImageAttachmentState();
}

class _ImageAttachmentState extends State<_ImageAttachment> {
  Future<ImageProvider?>? _image;

  /// Loaded as data saver would have it: a small still picture, or none
  /// until tapped ([_waiting]).
  bool _saved = false;
  bool _waiting = false;

  /// Tapped to load in full despite data saver.
  bool _tapped = false;

  bool get _saving => !widget.sticker && !_tapped && DataSaverScope.saving(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final media = MediaScope.maybeOf(context);
    if (media == null) return;
    final saving = _saving;
    // Loaded already: again only for more than data saver let it have.
    if ((_image != null || _waiting) && !(_saved && !saving)) return;
    _load(media, saving);
  }

  void _load(MediaCache media, bool saving) {
    _saved = saving;
    _waiting = false;
    if (saving) {
      // The sender's thumbnail, else the homeserver's small one of a file
      // it can read; an encrypted picture with neither waits for a tap.
      final shown = (widget.max.longestSide * MediaQuery.devicePixelRatioOf(context)).clamp(200, 400).toInt();
      _image = switch ((widget.thumbnailJson, plainMxc(widget.sourceJson))) {
        (final thumbnail?, _) => media.attachment(thumbnail, null, decodeTo: shown),
        (null, _?) => media.attachment(widget.sourceJson, 320, decodeTo: shown),
        (null, null) => null,
      };
      _waiting = _image == null;
      return;
    }
    final original = widget.whole ? null : 800;
    // Decoded to the most the box shows, in steps so sizes share: an
    // encrypted photo (no server thumbnail) was decoded whole, thousands of
    // pixels across, for a box a few hundred wide.
    final shown = widget.max.longestSide * MediaQuery.devicePixelRatioOf(context);
    final decodeTo = widget.whole ? null : ((shown / 200).ceil() * 200).clamp(200, 1600);
    _image = switch (widget.thumbnailJson) {
      // A failure comes back as null: then the picture itself.
      final thumbnail? when !widget.whole =>
        media
            .attachment(thumbnail, null, decodeTo: decodeTo)
            .then((t) => t ?? media.attachment(widget.sourceJson, original, decodeTo: decodeTo)),
      _ => media.attachment(widget.sourceJson, original, decodeTo: decodeTo),
    };
  }

  /// Loads it in full, despite data saver.
  void _loadWhole() {
    final media = MediaScope.maybeOf(context);
    if (media == null) return;
    setState(() {
      _tapped = true;
      _load(media, false);
    });
  }

  void _open() {
    // Data saver: a GIF plays, and a picture not yet loaded loads, here first.
    if (_saved && (_waiting || widget.animated)) return _loadWhole();
    // Sent: in the viewer that goes on through the channel's media.
    if (widget.sent && !widget.animated) {
      openInGallery(context, GalleryItem(sourceJson: widget.sourceJson, filename: widget.filename));
      return;
    }
    final full = MediaScope.maybeOf(context)?.attachment(widget.sourceJson, null);
    if (full == null) return;
    showImageViewer(context, full, filename: widget.filename, sourceJson: widget.sent ? widget.sourceJson : null);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final size = fitSize(widget.width, widget.height, widget.max, fallback: widget.fallback);
    final placeholder = widget.sticker
        ? const SizedBox()
        : Container(
            color: c.panel,
            alignment: Alignment.center,
            child: Icon(Icons.image_outlined, color: c.textFaint, size: 32),
          );
    final image = SizedBox.fromSize(
      size: size,
      child: _waiting
          ? Container(
              key: const ValueKey('tap-to-load'),
              color: c.panel,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.download_rounded, color: c.textMuted, size: 28),
                  const SizedBox(height: 4),
                  Text(
                    switch (widget.bytes) {
                      final b? => context.l.tapToLoadSize(formatBytes(b)),
                      null => context.l.tapToLoad,
                    },
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.textMuted, fontSize: 13),
                  ),
                ],
              ),
            )
          : FutureBuilder<ImageProvider?>(
              future: _image,
              builder: (context, snap) => snap.data == null
                  ? placeholder
                  // A GIF's still frame, till tapped to play.
                  : _saved && widget.animated
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        Image(image: snap.data!, fit: BoxFit.cover, gaplessPlayback: true),
                        const Positioned(left: 6, bottom: 6, child: GifBadge(paused: true)),
                      ],
                    )
                  : widget.animated
                  ? GifPlayer(
                      image: snap.data!,
                      fit: widget.sticker ? BoxFit.contain : BoxFit.cover,
                      badge: !widget.sticker,
                      onOpen: widget.sticker ? null : _open,
                    )
                  : Image(
                      image: snap.data!,
                      fit: widget.sticker ? BoxFit.contain : BoxFit.cover,
                      gaplessPlayback: true,
                    ),
            ),
    );
    if (widget.sticker) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Tooltip(
          message: widget.filename,
          triggerMode: hoverOnly(context),
          waitDuration: const Duration(milliseconds: 800),
          child: switch (widget.onTap) {
            null => image,
            final tap => Pressable(onTap: tap, label: context.l.sticker2(widget.filename), child: image),
          },
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Pressable(
        onTap: _open,
        label: context.l.picture2(widget.filename),
        shape: context.shapes.surface(8),
        child: ExcludeSemantics(
          child: Tooltip(
            message: widget.filename,
            triggerMode: hoverOnly(context),
            waitDuration: const Duration(milliseconds: 800),
            child: ShapeClip(
              shape: context.shapes.surface(8),
              child: Stack(children: [image]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A GIF or sticker from the GIF search; see `miscord_core::gifs`. Plays a
/// few times, then rests until tapped.
class ExternalGifView extends StatelessWidget {
  const ExternalGifView({super.key, required this.gif});

  final ExternalGif gif;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final size = fitSize(gif.width, gif.height, gif.sticker ? const Size(160, 160) : const Size(300, 250));
    final label = gif.title.isEmpty ? (gif.sticker ? context.l.sticker3 : 'GIF') : gif.title;
    void open() => showImageViewer(context, Future.value(NetworkImage(gif.url)), filename: label);
    final image = SizedBox.fromSize(
      size: size,
      child: FutureBuilder<ImageProvider?>(
        future: MediaScope.maybeOf(context)?.network(gif.url),
        builder: (context, snap) => switch (snap) {
          AsyncSnapshot(data: final provider?) => GifPlayer(
            image: provider,
            fit: gif.sticker ? BoxFit.contain : BoxFit.cover,
            semanticLabel: label,
            badge: !gif.sticker,
            onOpen: gif.sticker ? null : open,
          ),
          AsyncSnapshot(connectionState: ConnectionState.done) => Container(
            color: gif.sticker ? null : c.panel,
            alignment: Alignment.center,
            child: Icon(Icons.broken_image_outlined, color: c.textFaint),
          ),
          _ => gif.sticker ? const SizedBox() : ColoredBox(color: c.panel),
        },
      ),
    );
    final tip = Tooltip(
      message: label,
      triggerMode: hoverOnly(context),
      waitDuration: const Duration(milliseconds: 800),
      child: image,
    );
    if (gif.sticker) return Padding(padding: const EdgeInsets.only(top: 4), child: tip);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: ShapeClip(shape: context.shapes.surface(8), child: tip),
      ),
    );
  }
}

/// The full-size image over a dark backdrop, zoomable, with its name and
/// buttons to open, save and close along the top. Tap outside to close.
Future<void> showImageViewer(
  BuildContext context,
  Future<ImageProvider?> image, {
  required String filename,
  String? sourceJson,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (dialog) {
      Widget button(IconData icon, String tooltip, VoidCallback onPressed) => IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: Colors.white),
      );
      return Stack(
        children: [
          Positioned.fill(child: GestureDetector(onTap: () => Navigator.pop(dialog))),
          Positioned.fill(
            child: FutureBuilder<ImageProvider?>(
              future: image,
              builder: (context, snap) => switch (snap) {
                AsyncSnapshot(connectionState: ConnectionState.waiting) => const Center(
                  child: CircularProgressIndicator(),
                ),
                AsyncSnapshot(data: final image?) => Padding(
                  padding: const EdgeInsets.fromLTRB(24, 56, 24, 24),
                  // The viewer fills the screen, so a tap beside the picture
                  // lands on it, not the backdrop: it closes from here, and
                  // the picture's own tap (innermost, so it wins) keeps it.
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.pop(dialog),
                    child: ZoomableImage(
                      image: image,
                      // Swiped away with a finger; a mouse has the close button.
                      onDismiss: touchPlatform(context) ? () => Navigator.pop(dialog) : null,
                    ),
                  ),
                ),
                _ => Center(
                  child: Text(context.l.couldntLoadTheImage, style: TextStyle(color: Colors.white70)),
                ),
              },
            ),
          ),
          Positioned(
            top: 8,
            left: 16,
            right: 8,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    filename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
                if (sourceJson != null) ...[
                  button(
                    Icons.open_in_new_rounded,
                    context.l.open,
                    () => openAttachment(context, sourceJson, filename),
                  ),
                  button(
                    Icons.download_rounded,
                    context.l.download,
                    () => saveAttachment(context, sourceJson, filename),
                  ),
                ],
                button(Icons.close_rounded, context.l.close, () => Navigator.pop(dialog)),
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// Progress of a file we're uploading, under its local echo.
class _UploadProgress extends StatelessWidget {
  const _UploadProgress({required this.sent, required this.total});

  final int sent;
  final int total;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fraction = (sent / total).clamp(0.0, 1.0);
    return Container(
      margin: const EdgeInsets.only(top: 6),
      constraints: const BoxConstraints(maxWidth: 432),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l.uploadingOf(formatBytes(sent), formatBytes(total)),
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(value: fraction, minHeight: 4, color: c.accent, backgroundColor: c.panel),
          ),
        ],
      ),
    );
  }
}

/// Joins, leaves and other state changes: one compact line.
class _SystemLine extends StatelessWidget {
  const _SystemLine({required this.text, required this.stamp, this.receipts, this.action});

  final String text;
  final String stamp;
  final Widget? receipts;

  /// A button under the line, such as a wave for someone who joined.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 2),
      child: Row(
        children: [
          SizedBox(width: 58, child: Icon(Icons.arrow_forward_rounded, size: 16, color: c.online)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: text,
                        style: TextStyle(color: c.textMuted, fontSize: 14),
                      ),
                      TextSpan(
                        text: '  $stamp',
                        style: TextStyle(color: c.textFaint, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                ?action,
              ],
            ),
          ),
          SizedBox(
            width: 42,
            child: Align(alignment: Alignment.centerRight, child: receipts),
          ),
        ],
      ),
    );
  }
}

/// Ways to greet someone who joined, as Discord's system channel varies
/// them.
List<String Function(String name)> get welcomeLines => [
  words.welcome1,
  words.welcome2,
  words.welcome3,
  words.welcome4,
  words.welcome5,
  words.welcome6,
  words.welcome7,
  words.welcome8,
];

/// The greeting for someone who joined at [seed] (their join's time), the
/// same each time it's drawn.
String welcomeLine(String name, int seed) => welcomeLines[seed % welcomeLines.length](name);

/// A warning about who really sent a message: red to be suspicious of,
/// grey when it just can't be proven. Says why on hover, or on a tap.
class MessageShield extends StatelessWidget {
  const MessageShield({super.key, required this.shield, this.size = 15});

  final Shield shield;
  final double size;

  /// [shield] if it goes on the message. Keys from a backup, or shared
  /// later, are how a new sign-in reads its history, so most older messages
  /// would carry that one: it's left to the message's details instead.
  static Shield? shown(Shield? shield) =>
      shield != null && !shield.red && shield.reason == ShieldReason.authenticityNotGuaranteed ? null : shield;

  static String explain(ShieldReason reason) => switch (reason) {
    ShieldReason.authenticityNotGuaranteed => words.itsKeyCameFromABackup,
    ShieldReason.unknownDevice => words.encryptedByADeviceMiscordDoesnt,
    ShieldReason.unsignedDevice => words.encryptedByADeviceItsOwner,
    ShieldReason.unverifiedIdentity => words.fromSomeoneYouHaventVerified,
    ShieldReason.verificationViolation => words.theirIdentityHasChangedSinceYou,
    ShieldReason.mismatchedSender => words.theSenderDoesntMatchTheDevice,
    ShieldReason.sentInClear => words.sentWithoutEncryptionInAnEncrypted,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Said with the message (see [messageSpeech]).
    return Tooltip(
      message: explain(shield.reason),
      excludeFromSemantics: true,
      triggerMode: TooltipTriggerMode.tap,
      child: Icon(
        shield.red ? Icons.gpp_bad_rounded : Icons.gpp_maybe_rounded,
        size: size,
        color: shield.red ? c.mention : c.textFaint,
      ),
    );
  }
}

/// A listenable that never changes, for builders with nothing to follow.
class _Never implements Listenable {
  const _Never();

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

/// "Forwarded from Mira in #general", over a forwarded message.
class _ForwardedLabel extends StatelessWidget {
  const _ForwardedLabel({required this.forwarded, required this.actions});

  final Forwarded forwarded;
  final MessageActions actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final member = actions.memberOf?.call(forwarded.sender);
    final who = displayName(forwarded.sender, member?.name);
    final room = actions.roomName(forwarded.roomId);
    return Padding(
      padding: const EdgeInsets.only(top: 1, bottom: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.shortcut_rounded, size: 14, color: c.textFaint),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              room == null ? context.l.forwardedFrom(who) : context.l.forwardedFromIn(who, room),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.textFaint, fontSize: 12.5, fontStyle: FontStyle.italic),
            ),
          ),
        ],
      ),
    );
  }
}

/// One thing to do with a message, in its sheet or menu.
class _MenuAction {
  const _MenuAction(this.icon, this.label, this.onTap, {this.danger = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Reporting and deleting, in red.
  final bool danger;
}

/// When a message was sent, written as the header's layout asks, with
/// the full date and time on hover; one written as how long ago keeps up.
class MessageStamp extends StatefulWidget {
  const MessageStamp({super.key, required this.timestampMs, required this.style, this.size = 12});

  final BigInt timestampMs;
  final StampStyle style;
  final double size;

  @override
  State<MessageStamp> createState() => _MessageStampState();
}

/// One clock for every stamp written as how long ago, ticking while any
/// is shown: they move on together, in one frame a minute, rather than each
/// on its own timer.
class _Minutes extends ChangeNotifier {
  Timer? _timer;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _timer ??= Timer.periodic(const Duration(minutes: 1), (_) => notifyListeners());
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) {
      _timer?.cancel();
      _timer = null;
    }
  }
}

final _minutes = _Minutes();

class _MessageStampState extends State<MessageStamp> {
  bool _following = false;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(MessageStamp old) {
    super.didUpdateWidget(old);
    if (old.style != widget.style) _follow();
  }

  void _follow() {
    final follow = widget.style == StampStyle.relative;
    if (follow == _following) return;
    _following = follow;
    follow ? _minutes.addListener(_moved) : _minutes.removeListener(_moved);
  }

  void _moved() => setState(() {});

  @override
  void dispose() {
    if (_following) _minutes.removeListener(_moved);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final time = DateTime.fromMillisecondsSinceEpoch(widget.timestampMs.toInt());
    final clockLook = chatLook(context).clock;
    final full = '${MaterialLocalizations.of(context).formatFullDate(time)}, ${clockLook.format(context, time)}';
    return Tooltip(
      message: full,
      waitDuration: const Duration(milliseconds: 500),
      child: Text(
        formatStampAs(context, time, widget.style, clockLook),
        maxLines: 1,
        style: TextStyle(color: context.colors.textFaint, fontSize: widget.size),
      ),
    );
  }
}

/// The sender's clock when they sent the message, "3:10 AM their time",
/// with the weekday when it was another day there. Their zone and offset
/// on hover.
class SenderClock extends StatelessWidget {
  const SenderClock({super.key, required this.timestampMs, required this.time, this.size = 12});

  final BigInt timestampMs;
  final SenderTime time;
  final double size;

  /// Whether their clock read differently from ours then; when it didn't,
  /// there's nothing to add.
  static bool differs(BigInt timestampMs, SenderTime time) =>
      DateTime.fromMillisecondsSinceEpoch(timestampMs.toInt()).timeZoneOffset.inMinutes != time.offsetMinutes;

  /// Their wall clock then, as a [DateTime] whose fields read as theirs.
  static DateTime wallClock(BigInt timestampMs, SenderTime time) =>
      DateTime.fromMillisecondsSinceEpoch(timestampMs.toInt(), isUtc: true).add(Duration(minutes: time.offsetMinutes));

  /// "UTC+5:45", "UTC−6".
  static String offsetLabel(int minutes) {
    final sign = minutes < 0 ? '−' : '+';
    final m = minutes.abs();
    return 'UTC$sign${m ~/ 60}${m % 60 == 0 ? '' : ':${(m % 60).toString().padLeft(2, '0')}'}';
  }

  /// What's shown: "3:10 AM their time", or "Fri 3:10 AM their time".
  static String line(BuildContext context, BigInt timestampMs, SenderTime time, ClockLook look) {
    final theirs = wallClock(timestampMs, time);
    final ours = DateTime.fromMillisecondsSinceEpoch(timestampMs.toInt());
    final sameDay = theirs.year == ours.year && theirs.month == ours.month && theirs.day == ours.day;
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final at = look.format(context, theirs);
    return '${sameDay ? '' : '${days[theirs.weekday - 1]} '}$at their time';
  }

  @override
  Widget build(BuildContext context) {
    final look = chatLook(context).clock;
    final theirs = wallClock(timestampMs, time);
    final where = [?time.zone?.replaceAll('_', ' '), offsetLabel(time.offsetMinutes)].join(', ');
    return Tooltip(
      message: context.l.theirTimeWhenTheySentIt(
        MaterialLocalizations.of(context).formatFullDate(theirs),
        look.format(context, theirs),
        where,
      ),
      waitDuration: const Duration(milliseconds: 500),
      child: Text(
        line(context, timestampMs, time, look),
        maxLines: 1,
        style: TextStyle(color: context.colors.textFaint, fontSize: size),
      ),
    );
  }
}

/// What the sender had on when they sent the message: the game, or the
/// track, with what kind it is, muted, cut short, in full on hover.
class SentPlaying extends StatelessWidget {
  const SentPlaying({super.key, required this.playing});

  /// A game first.
  final List<PlayingNow> playing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final first = playing.first;
    final style = TextStyle(color: c.textFaint, fontSize: 12);
    return Tooltip(
      message: playing.map(playingLine).join('\n'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              first.game ? Icons.sports_esports_rounded : Icons.music_note_rounded,
              size: 13,
              color: c.textFaint,
              semanticLabel: first.game ? context.l.playing2 : context.l.listeningTo2,
            ),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                first.game || first.artist == null ? first.name : '${first.name} · ${first.artist}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The sender's status when they sent the message, after its time: muted,
/// cut short, in full on hover.
class SentStatus extends StatelessWidget {
  const SentStatus({super.key, required this.status});

  final UserStatus status;

  @override
  Widget build(BuildContext context) {
    final line = statusLine(status);
    return Tooltip(
      message: line,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: Text(
          line,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: context.colors.textFaint, fontSize: 12, fontStyle: FontStyle.italic),
        ),
      ),
    );
  }
}
