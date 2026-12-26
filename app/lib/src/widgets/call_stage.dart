/// The call we're in, as Discord's voice channel view: a tile for everyone
/// in it (their camera, or their avatar ringed while they speak), screens
/// as tiles of their own, and the call's controls beneath, with whatever
/// went wrong said there rather than only in a tooltip.
library;

import 'dart:async';
import 'dart:io' show Platform;

import 'clip_dialog.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../call_drawing.dart';
import '../call_platform.dart';
import '../call_window.dart';
import '../sailfish.dart' show isSailfish;
import '../profiles.dart';
import '../rust/api/calls.dart';
import '../theme.dart';
import 'pressable.dart';
import '../voice.dart';
import '../watch_together.dart';
import 'avatar.dart';
import 'call_settings.dart';
import 'call_drawing_view.dart';
import 'call_video.dart';
import 'panel_sizes.dart';
import 'voice_widgets.dart';
import '../errors.dart';
import '../l10n.dart';

/// One tile: a person, their camera, or a screen.
@immutable
class _Tile {
  const _Tile(this.userId, {this.video, this.own = false, this.screen = false, this.board});

  final String userId;

  /// Their camera or screen; null for an avatar.
  final CallVideo? video;

  /// Our own camera or screen, drawn from here rather than the call.
  final bool own;
  final bool screen;

  /// Someone's board to draw on.
  final InkBoard? board;

  String get key =>
      board != null ? 'board:${board!.owner}' : '${screen ? 'screen' : 'person'}:$userId:${video?.trackSid ?? ''}';
}

/// [roomId]'s call, while we're in it; nothing otherwise.
class CallStage extends StatefulWidget {
  const CallStage({
    super.key,
    required this.voice,
    required this.roomId,
    this.textures = const VideoTextures(),
    this.sizes,
    this.inWindow = false,
    this.pictureInPicture = false,
    this.fullScreen = false,
    this.onLeaveFullScreen,
    this.place,
  });

  /// A phone turned sideways: the call takes the whole screen, its video
  /// as big as it'll go, with the controls under it.
  final bool fullScreen;

  /// Back to the app around it, from [fullScreen].
  final VoidCallback? onLeaveFullScreen;

  /// Shrunk into a window over other apps: only what's being watched
  /// (a screen first, then a camera), with no controls, filling it.
  final bool pictureInPicture;

  final Voice voice;
  final String roomId;
  final VideoTextures textures;

  /// In the call's own window, filling it; see [CallWindow].
  final bool inWindow;

  /// The call's channel and server, for its window's title.
  final String? place;

  /// Where the height it's dragged to is kept; the app's, unless a test's.
  final PanelSizes? sizes;

  @override
  State<CallStage> createState() => _CallStageState();
}

class _CallStageState extends State<CallStage> {
  String? _focused;
  final _box = GlobalKey();

  PanelSizes get _sizes => widget.sizes ?? PanelSizes.instance;

  void _resized() => setState(() {});

  @override
  void initState() {
    super.initState();
    _sizes.addListener(_resized);
    CallWindow.instance.addListener(_resized);
  }

  @override
  void didUpdateWidget(CallStage old) {
    super.didUpdateWidget(old);
    if ((old.sizes ?? PanelSizes.instance) != _sizes) {
      (old.sizes ?? PanelSizes.instance).removeListener(_resized);
      _sizes.addListener(_resized);
    }
  }

  @override
  void dispose() {
    _sizes.removeListener(_resized);
    CallWindow.instance.removeListener(_resized);
    _watched?.layout.removeListener(_resized);
    super.dispose();
  }

  CallDrawing? _watched;

  /// Boards come and go, and the pen's taken out, with the call's drawing,
  /// which changes from call to call.
  void _watchDrawing() {
    final drawing = widget.voice.drawing;
    if (identical(drawing, _watched)) return;
    _watched?.layout.removeListener(_resized);
    _watched = drawing;
    drawing?.layout.addListener(_resized);
  }

  /// What can be drawn on among [tiles].
  List<String> _surfaces(List<_Tile> tiles) => [
    for (final t in tiles)
      if (t.board case final board?)
        CallDrawing.boardOf(board.owner)
      else if (t.own && t.screen)
        if (widget.voice.drawing case final drawing?) CallDrawing.screenOf(drawing.me) else ''
      else if (t.screen && t.video != null)
        CallDrawing.screenOf(t.video!.participant),
  ]..remove('');

  void _popOut() => CallWindow.instance.popOut(callWindowTitle(widget.place));

  List<_Tile> _tiles() {
    final voice = widget.voice;
    final state = voice.state;
    final videos = voice.videos;
    final others = <String>{for (final p in state?.participants ?? const <CallParticipant>[]) p.userId}
      ..remove(voice.ownId);
    CallVideo? camera(String userId) => videos.where((v) => !v.screen && v.userId == userId).firstOrNull;
    return [
      for (final board in voice.drawing?.boards ?? const <InkBoard>[])
        _Tile(userOfParticipant(board.owner), board: board),
      if (voice.screenShared) _Tile(voice.ownId, own: true, screen: true),
      // On a stage, only its speakers get tiles; the audience is listed
      // beneath them.
      if (voice.onStage(voice.ownId)) _Tile(voice.ownId, own: voice.cameraOn),
      for (final userId in others)
        if (voice.onStage(userId)) _Tile(userId, video: camera(userId)),
      for (final screen in videos.where((v) => v.screen)) _Tile(screen.userId, video: screen, screen: true),
    ];
  }

  // Who's speaking lights tiles and picks the one shown large, so the
  // stage follows it too, beside the rest of the call.
  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: widget.voice.speakingChanged, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final voice = widget.voice;
    if (voice.roomId != widget.roomId) return const SizedBox.shrink();
    _watchDrawing();
    final c = context.colors;
    final window = CallWindow.instance;
    if (widget.pictureInPicture) return _shrunk(context);
    if (widget.fullScreen) return _whole(context);
    final fill = widget.inWindow;
    if (!fill && window.isOpen) return _PoppedOut(voice: voice, onShow: _popOut);
    // Typing on a phone: the keyboard takes half the screen, and the call
    // would take the rest, leaving the chat nowhere to be seen. It steps
    // aside until the keyboard goes; the voice bar's still there to mute
    // or leave.
    if (!fill && MediaQuery.viewInsetsOf(context).bottom > 0) return const SizedBox.shrink();
    final tiles = _tiles();
    final focused = tiles.where((t) => t.key == _focused).firstOrNull;
    final video = tiles.any((t) => t.own || t.video != null);
    final errors = [
      if (voice.cameraError case final e?) 'Camera: ${errorText(e)}',
      if (voice.screenError case final e?) 'Screen: ${errorText(e)}',
      if (voice.screenSoundError case final e?) context.l.screensSound(errorText(e)),
      if (window.error case final e? when !fill) context.l.couldntOpenAWindowForThe(errorText(e)),
    ];
    // Dragged to a share of the window, it keeps it; otherwise it takes
    // what it needs, up to a share that leaves the chat room.
    final height = MediaQuery.sizeOf(context).height;
    final sizes = _sizes;
    final chosen = sizes.chosen(Panel.call);
    return Container(
      key: _box,
      color: c.chat,
      height: fill || chosen == null ? null : height * chosen,
      constraints: !fill && chosen == null ? BoxConstraints(maxHeight: height * (video ? 0.6 : 0.4)) : null,
      child: Column(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            fit: fill || chosen != null ? FlexFit.tight : FlexFit.loose,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Column(
                children: [
                  // What's watched together, first and biggest.
                  if (voice.together case final watch? when watch.state != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 960),
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: ShapeClip(
                              shape: context.shapes.surface(8),
                              child: WatchTile(watch: watch),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (focused != null)
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: _tile(context, focused, onTap: () => setState(() => _focused = null)),
                    )
                  else
                    _grid(context, tiles),
                  if (voice.stage case final stage?) _Audience(voice: voice, stage: stage),
                ],
              ),
            ),
          ),
          if (voice.drawing case final drawing?) DrawTools(drawing: drawing, surfaces: _surfaces(tiles)),
          _Controls(
            voice: voice,
            canDraw: _surfaces(tiles).isNotEmpty,
            onPopOut: fill || !window.supported ? null : _popOut,
            // A phone has no windows to pop out to: the whole screen instead.
            onFullScreen: fill || !onPhone ? null : () => callFullScreen.value = true,
            onBringBack: fill ? window.bringBack : null,
          ),
          if (errors.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                errors.join('\n'),
                textAlign: TextAlign.center,
                style: TextStyle(color: c.warning, fontSize: 13),
              ),
            ),
          if (!fill)
            PanelEdge(
              panel: Panel.call,
              edge: AxisDirection.down,
              scale: height,
              sizes: sizes,
              measure: () => (_box.currentContext?.size?.height ?? 0) / height,
            ),
        ],
      ),
    );
  }

  /// [CallStage.fullScreen]'s: what's watched together, or the one picked,
  /// or everyone, as big as fits, and the controls.
  Widget _whole(BuildContext context) {
    final voice = widget.voice;
    final tiles = _tiles();
    final focused = tiles.where((t) => t.key == _focused).firstOrNull;
    final Widget shown;
    if (focused != null) {
      shown = Center(
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: _tile(context, focused, onTap: () => setState(() => _focused = null)),
        ),
      );
    } else if (voice.together case final watch? when watch.state != null) {
      shown = Center(
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: WatchTile(watch: watch),
        ),
      );
    } else {
      shown = _fitted(context, tiles);
    }
    return ColoredBox(
      color: Colors.black,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(padding: const EdgeInsets.all(4), child: shown),
          ),
          if (voice.drawing case final drawing?) DrawTools(drawing: drawing, surfaces: _surfaces(tiles)),
          _Controls(voice: voice, canDraw: _surfaces(tiles).isNotEmpty, onLeaveFullScreen: widget.onLeaveFullScreen),
        ],
      ),
    );
  }

  /// Every tile, the same size and as big as lets them all fit, with no
  /// scrolling: the columns are whichever many give the biggest.
  Widget _fitted(BuildContext context, List<_Tile> tiles) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 6.0;
      final width = fittedTileWidth(tiles.length, constraints.biggest, gap: gap);
      return Center(
        child: Wrap(
          alignment: WrapAlignment.center,
          runAlignment: WrapAlignment.center,
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final tile in tiles)
              SizedBox(
                key: ValueKey(tile.key),
                width: width,
                height: width * 9 / 16,
                child: _tile(context, tile, onTap: () => setState(() => _focused = tile.key)),
              ),
          ],
        ),
      );
    },
  );

  /// [CallStage.pictureInPicture]'s: the one picked, else whoever's there.
  Widget _shrunk(BuildContext context) {
    if (widget.voice.together case final watch? when watch.state != null) {
      return ColoredBox(
        color: Colors.black,
        child: WatchTile(watch: watch, compact: true),
      );
    }
    final tiles = _tiles();
    final shown =
        tiles.where((t) => t.key == _focused && t.video != null).firstOrNull ??
        tiles.where((t) => t.screen && t.video != null && !t.own).firstOrNull ??
        tiles.where((t) => t.video != null && !t.own).firstOrNull ??
        tiles.where((t) => t.video != null).firstOrNull;
    return ColoredBox(
      color: Colors.black,
      child: shown != null
          ? Center(
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: _tile(context, shown, onTap: () {}),
              ),
            )
          : SingleChildScrollView(padding: const EdgeInsets.all(4), child: _grid(context, tiles)),
    );
  }

  Widget _grid(BuildContext context, List<_Tile> tiles) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 8.0;
      // Voices alone get small tiles, so a call of a few fits at a glance;
      // with video, tiles are as big as the space allows.
      final video = tiles.any((t) => t.own || t.video != null);
      final (least, most) = video ? (280.0, 640.0) : (150.0, 200.0);
      final fit = ((constraints.maxWidth + gap) / (least + gap)).floor().clamp(1, 6);
      final columns = tiles.length < fit ? tiles.length : fit;
      final width = ((constraints.maxWidth - gap * (columns - 1)) / columns).clamp(0.0, most);
      return Wrap(
        alignment: WrapAlignment.center,
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final tile in tiles)
            SizedBox(
              key: ValueKey(tile.key),
              width: width,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: _tile(context, tile, onTap: () => setState(() => _focused = tile.key)),
              ),
            ),
        ],
      );
    },
  );

  Widget _tile(BuildContext context, _Tile tile, {required VoidCallback onTap}) {
    final c = context.colors;
    final voice = widget.voice;
    final profile = ProfileScope.maybeOf(context)?.of(tile.userId);
    final name = voice.guestName(tile.userId) ?? displayName(tile.userId, profile?.displayName);
    final person = !tile.screen && tile.board == null;
    final speaking = person && voice.speaking(tile.userId);
    final muted = person && voice.micOff(tile.userId);
    final mine = tile.userId == voice.ownId;
    final drawing = voice.drawing;
    final Widget picture;
    if (tile.board case final board? when drawing != null) {
      picture = BoardView(drawing: drawing, board: board);
    } else if (tile.own && tile.screen) {
      picture = CallVideoView.ownScreen(
        key: const ValueKey(#ownScreen),
        voice: voice,
        textures: widget.textures,
        overlay: drawing == null ? null : InkLayer(drawing: drawing, surface: CallDrawing.screenOf(drawing.me)),
      );
    } else if (tile.own) {
      picture = CallVideoView.own(key: const ValueKey(#own), voice: voice, textures: widget.textures);
    } else if (tile.video case final video?) {
      picture = CallVideoView(
        key: ValueKey(video.trackSid),
        voice: voice,
        trackSid: video.trackSid,
        textures: widget.textures,
        overlay: drawing == null || !tile.screen
            ? null
            : InkLayer(drawing: drawing, surface: CallDrawing.screenOf(video.participant)),
      );
    } else {
      picture = Center(
        child: LayoutBuilder(
          builder: (context, constraints) => Avatar(
            userId: tile.userId,
            name: name,
            mxc: profile?.avatarUrl,
            size: (constraints.maxHeight * 0.45).clamp(32.0, 96.0),
          ),
        ),
      );
    }
    // A stream from OBS (going live), through the server.
    final stream = tile.video?.participant.endsWith(':obs') ?? false;
    final label = tile.board != null
        ? (mine ? context.l.yourBoard : context.l.someonesBoard(name))
        : mine
        ? (stream
              ? context.l.yourStream
              : tile.screen
              ? context.l.yourScreen
              : tile.own
              ? context.l.yourCamera
              : 'You')
        : stream
        ? '$name\'s stream'
        : tile.screen
        ? '$name\'s screen'
        : name;
    // With the pen out, touching a screen or board draws on it rather than
    // bringing it to the front.
    final drawingHere = (drawing?.pen ?? false) && (tile.screen || tile.board != null);
    return Pressable(
      label: label,
      shape: context.shapes.surface(),
      onTap: drawingHere ? () {} : onTap,
      onMenu: mine || tile.board != null
          ? (person && (voice.stage?.moderator ?? false) ? (at) => _stageMenu(context, voice, tile.userId, at) : null)
          : (at) => tile.screen
                ? showStreamVolume(context, voice, tile.userId, at)
                : person && (voice.stage?.moderator ?? false)
                ? _stageMenu(context, voice, tile.userId, at)
                : showPersonVolume(context, voice, tile.userId, at),
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            color: tile.video != null || tile.own || tile.board != null ? Colors.black : c.panel,
            shape: context.shapes.surface().copyWith(
              side: BorderSide(color: speaking ? c.online : Colors.transparent, width: 2),
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              picture,
              // The pointer over someone's tile offers their volume, as
              // right-click and long-press do.
              if (!mine && tile.board == null)
                Positioned.fill(
                  child: _OnHover(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        // A stream's last 30 seconds, as Discord's clips.
                        if (tile.screen && tile.video != null)
                          IconButton.filled(
                            key: const ValueKey('clip-stream'),
                            tooltip: context.l.clipStream,
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black54,
                              foregroundColor: Colors.white,
                              visualDensity: VisualDensity.compact,
                            ),
                            iconSize: 18,
                            onPressed: () => clipStream(context, voice, tile.video!.participant, name),
                            icon: const Icon(Icons.movie_creation_outlined),
                          ),
                        Builder(
                          builder: (button) => IconButton.filled(
                            tooltip: tile.screen ? context.l.streamVolume : context.l.volume,
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black54,
                              foregroundColor: Colors.white,
                              visualDensity: VisualDensity.compact,
                            ),
                            iconSize: 18,
                            onPressed: () {
                              final box = button.findRenderObject() as RenderBox;
                              final at = box.localToGlobal(box.size.bottomLeft(Offset.zero));
                              tile.screen
                                  ? showStreamVolume(context, voice, tile.userId, at)
                                  : showPersonVolume(context, voice, tile.userId, at);
                            },
                            icon: const Icon(Icons.volume_up_rounded),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (person) ...[
                if (voice.handOf(tile.userId) case final place?)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: IgnorePointer(child: _HandBadge(place: place)),
                  ),
                Positioned(
                  right: 8,
                  top: 4,
                  child: IgnorePointer(child: _ReactionPop(reaction: voice.reactionOf(tile.userId))),
                ),
              ],
              Positioned(
                left: 8,
                bottom: 8,
                // Over a screen or board being drawn on, it lets the pen through.
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: ShapeDecoration(color: Colors.black54, shape: context.shapes.control()),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (tile.screen) ...[
                          Icon(stream ? Icons.cast_rounded : Icons.screen_share_rounded, size: 14, color: Colors.white),
                          const SizedBox(width: 4),
                        ],
                        if (tile.board != null) ...[
                          const Icon(Icons.dashboard_customize_rounded, size: 14, color: Colors.white),
                          const SizedBox(width: 4),
                        ],
                        if (tile.video?.unencrypted ?? false) ...[
                          Tooltip(
                            message: context.l.notEndToEndEncryptedIt,
                            child: Icon(
                              Icons.lock_open_rounded,
                              size: 14,
                              color: Colors.white,
                              semanticLabel: context.l.notEndToEndEncrypted,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          mine && !tile.screen && tile.board == null ? name : label,
                          style: const TextStyle(color: Colors.white, fontSize: 12),
                        ),
                        if (muted) ...[
                          const SizedBox(width: 4),
                          Icon(Icons.mic_off_rounded, size: 14, color: c.mention, semanticLabel: context.l.muted),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [child] in the top corner of the box it fills, shown while a mouse is
/// over that box; touch has long-press instead.
class _OnHover extends StatefulWidget {
  const _OnHover({required this.child});

  final Widget child;

  @override
  State<_OnHover> createState() => _OnHoverState();
}

class _OnHoverState extends State<_OnHover> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    hitTestBehavior: HitTestBehavior.translucent,
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: Align(
      alignment: AlignmentDirectional.topEnd,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: AnimatedOpacity(
          opacity: _hover ? 1 : 0,
          duration: const Duration(milliseconds: 120),
          child: IgnorePointer(ignoring: !_hover, child: widget.child),
        ),
      ),
    ),
  );
}

/// The call's controls, as Discord's bar under a voice channel: microphone,
/// deafen, camera, screen and leaving.
/// A moderator's menu for someone on stage: their volume, or sending
/// them (or ourselves) back to the audience.
Future<void> _stageMenu(BuildContext context, Voice voice, String userId, Offset at) async {
  final mine = userId == voice.ownId;
  final picked = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
    items: [
      if (!mine) PopupMenuItem(value: 'volume', child: Text(context.l.volume)),
      PopupMenuItem(value: 'down', child: Text(mine ? context.l.leaveTheStage : context.l.moveToAudience)),
    ],
  );
  if (!context.mounted) return;
  switch (picked) {
    case 'volume':
      showPersonVolume(context, voice, userId, at);
    case 'down':
      _changeStage(context, voice.setSpeaker(userId, false));
  }
}

/// Says so when changing who's on stage fails.
void _changeStage(BuildContext context, Future<void> changing) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l = context.l;
  changing.catchError((Object e) {
    messenger?.showSnackBar(SnackBar(content: Text(l.couldntChangeTheStage(errorText(e)))));
  });
}

/// A stage's audience, under its speakers: hands raised first, in the
/// order they went up, and for moderators a way to bring each up.
class _Audience extends StatelessWidget {
  const _Audience({required this.voice, required this.stage});

  final Voice voice;
  final StageState stage;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final people = <String>{
      voice.ownId,
      for (final p in voice.state?.participants ?? const <CallParticipant>[]) p.userId,
    }.where((u) => !stage.speakers.contains(u)).toList();
    // Hands up first, the first raised first; then everyone else as they came.
    int place(String u) => voice.handOf(u) ?? 1 << 20;
    people.sort((a, b) => place(a).compareTo(place(b)));
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l.stageAudience(people.length),
            style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final userId in people) _listener(context, userId)]),
        ],
      ),
    );
  }

  Widget _listener(BuildContext context, String userId) {
    final c = context.colors;
    final profile = ProfileScope.maybeOf(context)?.of(userId);
    final mine = userId == voice.ownId;
    final name = mine ? 'You' : voice.guestName(userId) ?? displayName(userId, profile?.displayName);
    final hand = voice.handOf(userId);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 8, 4),
      decoration: ShapeDecoration(color: c.panel, shape: context.shapes.control()),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Avatar(userId: userId, name: name, mxc: profile?.avatarUrl, size: 24),
          const SizedBox(width: 6),
          Text(name, style: TextStyle(color: c.text, fontSize: 13)),
          if (hand != null) ...[
            const SizedBox(width: 4),
            Icon(Icons.back_hand_rounded, size: 14, color: c.warning, semanticLabel: context.l.lowerHand),
          ],
          if (stage.moderator) ...[
            const SizedBox(width: 2),
            IconButton(
              tooltip: mine ? context.l.speakOnStage : context.l.inviteToSpeak,
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              onPressed: () => _changeStage(context, voice.setSpeaker(userId, true)),
              icon: Icon(Icons.mic_rounded, color: c.text),
            ),
          ],
        ],
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.voice,
    this.canDraw = false,
    this.onPopOut,
    this.onBringBack,
    this.onLeaveFullScreen,
    this.onFullScreen,
  });

  final Voice voice;

  /// Whether there's a screen or board to draw on.
  final bool canDraw;

  /// Into a window of its own, where calls can.
  final VoidCallback? onPopOut;

  /// From its window back into Miscord.
  final VoidCallback? onBringBack;

  /// From the whole screen back to the app around the call.
  final VoidCallback? onLeaveFullScreen;

  /// Onto the whole screen, on a phone.
  final VoidCallback? onFullScreen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final connected = voice.state?.phase == CallPhase.connected;
    final audience = voice.inAudience;
    final muted = voice.muted || voice.deafened;
    Widget round(Widget child, {Color? color}) => Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: ShapeDecoration(color: color ?? c.panel, shape: const CircleBorder()),
      child: child,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (audience)
            round(
              IconButton(
                tooltip: context.l.youreInTheAudience,
                onPressed: null,
                icon: Icon(Icons.mic_off_rounded, color: c.textFaint),
              ),
            )
          else
            round(
              IconButton(
                tooltip: muted ? context.l.unmute2 : context.l.mute,
                onPressed: () => voice.setMuted(!muted),
                icon: Icon(muted ? Icons.mic_off_rounded : Icons.mic_rounded, color: muted ? c.mention : c.text),
              ),
            ),
          round(
            IconButton(
              tooltip: voice.deafened ? context.l.undeafen : context.l.deafen,
              onPressed: () => voice.setDeafened(!voice.deafened),
              icon: Icon(
                voice.deafened ? Icons.headset_off_rounded : Icons.headset_rounded,
                color: voice.deafened ? c.mention : c.text,
              ),
            ),
          ),
          // A phone's: the earpiece, the speaker, a headset or Bluetooth.
          ValueListenableBuilder(
            valueListenable: callOutputs,
            builder: (context, outputs, _) =>
                outputs.isEmpty ? const SizedBox.shrink() : round(OutputButton(outputs: outputs)),
          ),
          if (connected) ...[round(CameraButton(voice: voice)), round(ScreenButton(voice: voice))],
          if (connected && voice.drawing != null) ...[
            round(BoardButton(drawing: voice.drawing!)),
            if (canDraw) round(DrawButton(drawing: voice.drawing!)),
          ],
          if (connected) ...[
            round(
              IconButton(
                tooltip: audience
                    ? (voice.handRaised ? context.l.stopAskingToSpeak : context.l.askToSpeak)
                    : voice.handRaised
                    ? context.l.lowerHand
                    : context.l.raiseHand,
                isSelected: voice.handRaised,
                onPressed: () => _tell(context, voice.setHand(!voice.handRaised)),
                icon: Icon(Icons.back_hand_rounded, color: voice.handRaised ? c.warning : c.text),
              ),
            ),
            round(ReactButton(voice: voice)),
          ],
          if (connected && voice.together != null)
            round(
              IconButton(
                tooltip: context.l.watchTogether,
                onPressed: () => showWatchTogetherDialog(context, voice.together!),
                icon: Icon(Icons.live_tv_rounded, color: c.text),
              ),
            ),
          if (connected)
            round(
              IconButton(
                tooltip: context.l.soundboard,
                onPressed: () => showSoundboard(context, voice),
                icon: Icon(Icons.campaign_rounded, color: c.text),
              ),
            ),
          round(
            IconButton(
              tooltip: context.l.callSettings,
              onPressed: () => showCallSettings(context, voice),
              icon: Icon(Icons.tune_rounded, color: c.text),
            ),
          ),
          if (onPopOut case final popOut?)
            round(
              IconButton(
                tooltip: context.l.popOut,
                onPressed: popOut,
                icon: Icon(Icons.open_in_new_rounded, color: c.text),
              ),
            ),
          if (onFullScreen case final full?)
            round(
              IconButton(
                tooltip: context.l.fullScreen,
                onPressed: full,
                icon: Icon(Icons.fullscreen_rounded, color: c.text),
              ),
            ),
          if (onLeaveFullScreen case final leave?)
            round(
              IconButton(
                tooltip: context.l.leaveFullScreen,
                onPressed: leave,
                icon: Icon(Icons.fullscreen_exit_rounded, color: c.text),
              ),
            ),
          if (onBringBack case final back?)
            round(
              IconButton(
                tooltip: context.l.backIntoMiscord,
                onPressed: back,
                icon: Icon(Icons.close_fullscreen_rounded, color: c.text),
              ),
            ),
          round(
            IconButton(
              tooltip: context.l.disconnect,
              onPressed: voice.leave,
              icon: const Icon(Icons.call_end_rounded, color: Colors.white),
            ),
            color: c.mentionFill,
          ),
        ],
      ),
    );
  }
}

/// Says so when [sending] a hand or reaction fails.
void _tell(BuildContext context, Future<Object?> sending) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final failed = context.l.couldntSendThatToTheCall;
  sending.catchError((Object e) {
    messenger?.showSnackBar(SnackBar(content: Text('$failed: ${errorText(e)}')));
    return null;
  });
}

/// Reactions to send to the call, Element Call's, a menu of them.
class ReactButton extends StatelessWidget {
  const ReactButton({super.key, required this.voice});

  final Voice voice;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      Padding(
        padding: const EdgeInsets.all(6),
        child: SizedBox(
          width: 6 * 44,
          child: Wrap(
            children: [
              for (final (name, emoji) in callReactions)
                SizedBox.square(
                  dimension: 44,
                  child: IconButton(
                    tooltip: callReactionName(context, name),
                    onPressed: () => _tell(context, voice.react(emoji, name)),
                    icon: Text(emoji, style: const TextStyle(fontSize: 22)),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
    builder: (context, menu, _) => IconButton(
      tooltip: context.l.react,
      onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      icon: Icon(Icons.add_reaction_rounded, color: context.colors.text),
    ),
  );
}

/// Element Call's reactions, by name, in its order: what it sends and
/// plays a sound for.
const callReactions = [
  ('thumbsup', '👍'),
  ('party', '🎉'),
  ('clapping', '👏'),
  ('dog', '🐶'),
  ('cat', '🐱'),
  ('lightbulb', '💡'),
  ('crickets', '🦗'),
  ('thumbsdown', '👎'),
  ('dizzy', '😵‍💫'),
  ('ok', '👌'),
  ('heart', '🥰'),
  ('laugh', '😄'),
  ('deer', '🦌'),
  ('rock', '🤘'),
  ('wave', '👋'),
  ('drum', '🥁'),
  ('bell', '🛎'),
];

/// What a reaction's called, to say on hover and to screen readers.
String callReactionName(BuildContext context, String name) => switch (name) {
  'thumbsup' => context.l.reactionThumbsUp,
  'party' => context.l.reactionParty,
  'clapping' => context.l.reactionClapping,
  'dog' => context.l.reactionDog,
  'cat' => context.l.reactionCat,
  'lightbulb' => context.l.reactionLightbulb,
  'crickets' => context.l.reactionCrickets,
  'thumbsdown' => context.l.reactionThumbsDown,
  'dizzy' => context.l.reactionDizzy,
  'ok' => context.l.reactionOk,
  'heart' => context.l.reactionHeart,
  'laugh' => context.l.reactionLaugh,
  'deer' => context.l.reactionDeer,
  'rock' => context.l.reactionRock,
  'wave' => context.l.reactionWave,
  'drum' => context.l.reactionDrum,
  'bell' => context.l.reactionBell,
  _ => name,
};

/// Someone's raised hand, and where it is in line, on their tile.
class _HandBadge extends StatelessWidget {
  const _HandBadge({required this.place});

  final int place;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: context.l.handRaisedNth(place),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: ShapeDecoration(color: context.colors.warning, shape: context.shapes.control()),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.back_hand_rounded, size: 14, color: Colors.black),
          const SizedBox(width: 4),
          Text(
            '$place',
            style: const TextStyle(color: Colors.black, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    ),
  );
}

/// A reaction someone sent, popping up on their tile while it shows.
class _ReactionPop extends StatelessWidget {
  const _ReactionPop({required this.reaction});

  final CallReaction? reaction;

  @override
  Widget build(BuildContext context) {
    final reaction = this.reaction;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: reaction == null
          ? const SizedBox.shrink()
          : Text(
              reaction.emoji,
              key: ValueKey(reaction.id),
              semanticsLabel: callReactionName(context, reaction.name),
              style: const TextStyle(fontSize: 40, shadows: [Shadow(blurRadius: 8, color: Colors.black54)]),
            ),
    );
  }
}

/// The call's window's title.
String callWindowTitle(String? place) => place == null ? words.callMiscord : '$place · Miscord';

/// Where the call was, while it's in its own window: saying so, a way to it
/// and back, and the controls.
class _PoppedOut extends StatelessWidget {
  const _PoppedOut({required this.voice, required this.onShow});

  final Voice voice;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      color: c.chat,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.open_in_new_rounded, size: 18, color: c.textMuted),
              const SizedBox(width: 8),
              Flexible(
                child: Text(context.l.theCallIsInItsOwn, style: TextStyle(color: c.textMuted)),
              ),
              const SizedBox(width: 12),
              TextButton(onPressed: onShow, child: Text(context.l.showIt)),
              TextButton(onPressed: CallWindow.instance.bringBack, child: Text(context.l.bringItBack)),
            ],
          ),
          _Controls(voice: voice),
        ],
      ),
    );
  }
}

/// What the call's own window shows: the call, filling it, in Miscord's
/// look.
class CallWindowView extends StatelessWidget {
  const CallWindowView({super.key, required this.voice, required this.theme, this.place});

  final Voice voice;
  final ThemeData theme;
  final String? place;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: callWindowTitle(place),
    theme: theme,
    home: ListenableBuilder(
      listenable: voice,
      builder: (context, _) => Material(
        color: context.colors.chat,
        child: switch (voice.roomId) {
          final roomId? => CallStage(voice: voice, roomId: roomId, inWindow: true, place: place),
          null => const SizedBox.shrink(),
        },
      ),
    ),
  );
}

/// The call, kept in a corner while we look elsewhere, as Discord's
/// pop-out: what's being shown (a screen, a camera, or who's there), its
/// controls, and a way back. Dragged by its top to wherever it's least in
/// the way, within the space it's given.
class CallPopOut extends StatefulWidget {
  const CallPopOut({
    super.key,
    required this.voice,
    required this.place,
    required this.onOpen,
    this.onPopOut,
    this.textures = const VideoTextures(),
  });

  final Voice voice;

  /// The call's channel and server, e.g. "General / My Server".
  final String place;

  /// Back to the call's channel.
  final VoidCallback onOpen;

  /// Into a window of its own, where calls can.
  final VoidCallback? onPopOut;
  final VideoTextures textures;

  @override
  State<CallPopOut> createState() => _CallPopOutState();
}

class _CallPopOutState extends State<CallPopOut> {
  static const _width = 280.0;
  static const _margin = 16.0;

  /// From the top right; null until dragged.
  Offset? _at;

  /// What to show: a screen first, then someone speaking on camera, then any camera.
  CallVideo? _featured() {
    final videos = widget.voice.videos;
    return videos.where((v) => v.screen).firstOrNull ??
        videos.where((v) => widget.voice.speaking(v.userId)).firstOrNull ??
        videos.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final voice = widget.voice;
    final c = context.colors;
    final featured = _featured();
    final people = [
      voice.ownId,
      ...{for (final p in voice.state?.participants ?? const <CallParticipant>[]) p.userId},
    ]..removeWhere((id) => id == voice.ownId && voice.state == null);
    final profiles = ProfileScope.maybeOf(context);
    final muted = voice.muted || voice.deafened;
    return LayoutBuilder(
      builder: (context, constraints) {
        final at = _at ?? Offset(constraints.maxWidth - _width - _margin, _margin);
        final card = Material(
          color: c.elevated,
          elevation: 8,
          shape: context.shapes.surface(12).copyWith(side: BorderSide(color: c.border)),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: _width,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GestureDetector(
                  onPanUpdate: (d) => setState(() {
                    final next = (_at ?? at) + d.delta;
                    _at = Offset(
                      next.dx.clamp(0, (constraints.maxWidth - _width).clamp(0, double.infinity)),
                      next.dy.clamp(0, (constraints.maxHeight - 80).clamp(0, double.infinity)),
                    );
                  }),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.move,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                      child: Row(
                        children: [
                          Icon(Icons.graphic_eq_rounded, size: 16, color: c.online),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              widget.place,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: c.text, fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (widget.onPopOut case final popOut?)
                            IconButton(
                              tooltip: context.l.popOut,
                              visualDensity: VisualDensity.compact,
                              onPressed: popOut,
                              icon: Icon(Icons.open_in_new_rounded, size: 18, color: c.textMuted),
                            ),
                          IconButton(
                            tooltip: context.l.backToTheCall,
                            visualDensity: VisualDensity.compact,
                            onPressed: widget.onOpen,
                            icon: Icon(Icons.open_in_full_rounded, size: 18, color: c.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: widget.onOpen,
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: ColoredBox(
                      color: featured != null ? Colors.black : c.panel,
                      child: featured != null
                          ? CallVideoView(
                              key: ValueKey(featured.trackSid),
                              voice: voice,
                              trackSid: featured.trackSid,
                              textures: widget.textures,
                            )
                          : Center(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                alignment: WrapAlignment.center,
                                children: [
                                  for (final userId in people.take(8))
                                    AnimatedContainer(
                                      duration: const Duration(milliseconds: 120),
                                      padding: const EdgeInsets.all(2),
                                      decoration: ShapeDecoration(
                                        shape: context.shapes
                                            .avatar(40)
                                            .copyWith(
                                              side: BorderSide(
                                                color: voice.speaking(userId) ? c.online : Colors.transparent,
                                                width: 2,
                                              ),
                                            ),
                                      ),
                                      child: Avatar(
                                        userId: userId,
                                        name:
                                            voice.guestName(userId) ??
                                            displayName(userId, profiles?.of(userId)?.displayName),
                                        mxc: profiles?.of(userId)?.avatarUrl,
                                        size: 36,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: muted ? context.l.unmute2 : context.l.mute,
                      onPressed: () => voice.setMuted(!muted),
                      icon: Icon(muted ? Icons.mic_off_rounded : Icons.mic_rounded, color: muted ? c.mention : c.text),
                    ),
                    IconButton(
                      tooltip: voice.deafened ? context.l.undeafen : context.l.deafen,
                      onPressed: () => voice.setDeafened(!voice.deafened),
                      icon: Icon(
                        voice.deafened ? Icons.headset_off_rounded : Icons.headset_rounded,
                        color: voice.deafened ? c.mention : c.text,
                      ),
                    ),
                    IconButton(
                      tooltip: context.l.disconnect,
                      onPressed: voice.leave,
                      icon: Icon(Icons.call_end_rounded, color: c.mention),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
        return Stack(
          children: [Positioned(left: at.dx, top: at.dy, child: card)],
        );
      },
    );
  }
}

/// Whether this is a phone, with no windows to pop a call out to.
bool get onPhone => Platform.isAndroid || Platform.isIOS || isSailfish;

/// The call's asked onto the whole screen, with its Full screen button.
final callFullScreen = ValueNotifier<bool>(false);

/// The width of each of [count] 16:9 tiles, as big as lets all of them fit
/// in [space] [gap] apart.
double fittedTileWidth(int count, Size space, {double gap = 6}) {
  if (count == 0) return 0;
  var best = 0.0;
  for (var columns = 1; columns <= count; columns++) {
    final rows = (count + columns - 1) ~/ columns;
    final byWidth = (space.width - gap * (columns - 1)) / columns;
    final byHeight = (space.height - gap * (rows - 1)) / rows * 16 / 9;
    final width = byWidth < byHeight ? byWidth : byHeight;
    if (width > best) best = width;
  }
  return best < 0 ? 0 : best;
}

/// The app, or, on a phone turned sideways in a call with video, the call
/// over all of it: a phone's width is all a call has, and sideways it's
/// the height too. Turned back upright, or left, the app's back as it was.
class SidewaysCall extends StatefulWidget {
  const SidewaysCall({super.key, required this.voice, required this.phone, required this.child});

  final Voice voice;

  /// A phone's screen, not a tablet's or a computer's.
  final bool phone;
  final Widget child;

  @override
  State<SidewaysCall> createState() => _SidewaysCallState();
}

class _SidewaysCallState extends State<SidewaysCall> {
  /// Left with its button: the app, until the phone's upright again.
  bool _left = false;
  bool _whole = false;

  @override
  void initState() {
    super.initState();
    widget.voice.addListener(_callOver);
  }

  @override
  void dispose() {
    widget.voice.removeListener(_callOver);
    if (_whole) _systemBars(true);
    super.dispose();
  }

  /// Asked onto the whole screen lasts as long as the call.
  void _callOver() {
    if (widget.voice.roomId == null) callFullScreen.value = false;
  }

  void _systemBars(bool shown) {
    if (!Platform.isAndroid) return;
    unawaited(SystemChrome.setEnabledSystemUIMode(shown ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky));
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final sideways = widget.phone && size.width > size.height && size.shortestSide < 600;
    if (!sideways) _left = false;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.voice, callFullScreen]),
      child: widget.child,
      builder: (context, app) {
        final voice = widget.voice;
        final roomId = voice.roomId;
        final whole = roomId != null && (callFullScreen.value || (sideways && !_left && voice.keepsScreenOn));
        if (whole != _whole) {
          _whole = whole;
          _systemBars(!whole);
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            // Kept, as it was, under the call.
            Offstage(
              offstage: whole,
              child: TickerMode(enabled: !whole, child: app!),
            ),
            if (whole)
              SafeArea(
                child: CallStage(
                  voice: voice,
                  roomId: roomId,
                  fullScreen: true,
                  onLeaveFullScreen: () {
                    callFullScreen.value = false;
                    setState(() => _left = sideways);
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

/// What the call plays through on a phone, and a choice of the others.
class OutputButton extends StatelessWidget {
  const OutputButton({super.key, required this.outputs});

  final List<AudioOutput> outputs;

  static IconData icon(AudioOutputKind kind) => switch (kind) {
    AudioOutputKind.earpiece => Icons.phone_in_talk_rounded,
    AudioOutputKind.speaker => Icons.volume_up_rounded,
    AudioOutputKind.wired => Icons.headphones_rounded,
    AudioOutputKind.usb => Icons.headset_rounded,
    AudioOutputKind.bluetooth => Icons.bluetooth_audio_rounded,
    AudioOutputKind.hearingAid => Icons.hearing_rounded,
  };

  static String name(BuildContext context, AudioOutput output) => switch (output.kind) {
    AudioOutputKind.earpiece => context.l.phoneEarpiece,
    AudioOutputKind.speaker => context.l.speaker,
    AudioOutputKind.wired => context.l.headphones,
    AudioOutputKind.usb => context.l.usbHeadset,
    AudioOutputKind.bluetooth => output.name?.trim().isNotEmpty == true ? output.name!.trim() : context.l.bluetooth,
    AudioOutputKind.hearingAid => context.l.hearingAid,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final playing = outputs.where((o) => o.playing).firstOrNull;
    return IconButton(
      tooltip: playing == null ? context.l.playCallThrough : '${context.l.playCallThrough}: ${name(context, playing)}',
      onPressed: () => _choose(context),
      icon: Icon(icon(playing?.kind ?? AudioOutputKind.speaker), color: c.text),
    );
  }

  Future<void> _choose(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => ValueListenableBuilder(
      valueListenable: callOutputs,
      builder: (sheet, outputs, _) {
        final chosen = outputs.any((o) => o.chosen);
        Widget tick(bool on) => on ? Icon(Icons.check_rounded, color: sheet.colors.accent) : const SizedBox(width: 24);
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(sheet.l.playCallThrough, style: Theme.of(sheet).textTheme.titleMedium),
              ),
              ListTile(
                leading: const Icon(Icons.auto_awesome_rounded),
                title: Text(sheet.l.automaticOutput),
                subtitle: Text(sheet.l.automaticOutputExplained),
                trailing: tick(!chosen),
                onTap: () {
                  unawaited(chooseCallOutput(null));
                  Navigator.pop(sheet);
                },
              ),
              for (final output in outputs)
                ListTile(
                  leading: Icon(icon(output.kind)),
                  title: Text(name(sheet, output)),
                  trailing: tick(chosen ? output.chosen : output.playing),
                  onTap: () {
                    unawaited(chooseCallOutput(output.id));
                    Navigator.pop(sheet);
                  },
                ),
            ],
          ),
        );
      },
    ),
  );
}
