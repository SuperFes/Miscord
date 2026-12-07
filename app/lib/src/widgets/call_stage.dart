/// The call we're in, as Discord's voice channel view: a tile for everyone
/// in it (their camera, or their avatar ringed while they speak), screens
/// as tiles of their own, and the call's controls beneath, with whatever
/// went wrong said there rather than only in a tooltip.
library;

import 'package:material_ui/material_ui.dart';

import '../call_window.dart';
import '../profiles.dart';
import '../rust/api/calls.dart';
import '../theme.dart';
import '../voice.dart';
import 'avatar.dart';
import 'call_settings.dart';
import 'call_video.dart';
import 'panel_sizes.dart';
import 'voice_widgets.dart';
import '../errors.dart';

/// One tile: a person, their camera, or a screen.
@immutable
class _Tile {
  const _Tile(this.userId, {this.video, this.own = false, this.screen = false});

  final String userId;

  /// Their camera or screen; null for an avatar.
  final CallVideo? video;

  /// Our own camera or screen, drawn from here rather than the call.
  final bool own;
  final bool screen;

  String get key => '${screen ? 'screen' : 'person'}:$userId:${video?.trackSid ?? ''}';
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
    this.place,
  });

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
    super.dispose();
  }

  void _popOut() => CallWindow.instance.popOut(callWindowTitle(widget.place));

  List<_Tile> _tiles() {
    final voice = widget.voice;
    final state = voice.state;
    final videos = voice.videos;
    final others = <String>{for (final p in state?.participants ?? const <CallParticipant>[]) p.userId}
      ..remove(voice.ownId);
    CallVideo? camera(String userId) => videos.where((v) => !v.screen && v.userId == userId).firstOrNull;
    return [
      if (voice.screenShared) _Tile(voice.ownId, own: true, screen: true),
      _Tile(voice.ownId, own: voice.cameraOn),
      for (final userId in others) _Tile(userId, video: camera(userId)),
      for (final screen in videos.where((v) => v.screen)) _Tile(screen.userId, video: screen, screen: true),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final voice = widget.voice;
    if (voice.roomId != widget.roomId) return const SizedBox.shrink();
    final c = context.colors;
    final window = CallWindow.instance;
    final fill = widget.inWindow;
    if (!fill && window.isOpen) return _PoppedOut(voice: voice, onShow: _popOut);
    final tiles = _tiles();
    final focused = tiles.where((t) => t.key == _focused).firstOrNull;
    final video = tiles.any((t) => t.own || t.video != null);
    final errors = [
      if (voice.cameraError case final e?) 'Camera: ${errorText(e)}',
      if (voice.screenError case final e?) 'Screen: ${errorText(e)}',
      if (voice.screenSoundError case final e?) 'Screen\'s sound: ${errorText(e)}',
      if (window.error case final e? when !fill) 'Couldn\'t open a window for the call: ${errorText(e)}',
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
              child: focused != null
                  ? AspectRatio(
                      aspectRatio: 16 / 9,
                      child: _tile(context, focused, onTap: () => setState(() => _focused = null)),
                    )
                  : _grid(context, tiles),
            ),
          ),
          _Controls(
            voice: voice,
            onPopOut: fill || !window.supported ? null : _popOut,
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
    final speaking = !tile.screen && voice.speaking(tile.userId);
    final muted = !tile.screen && voice.micOff(tile.userId);
    final mine = tile.userId == voice.ownId;
    final Widget picture;
    if (tile.own && tile.screen) {
      picture = CallVideoView.ownScreen(key: const ValueKey(#ownScreen), voice: voice, textures: widget.textures);
    } else if (tile.own) {
      picture = CallVideoView.own(key: const ValueKey(#own), voice: voice, textures: widget.textures);
    } else if (tile.video case final video?) {
      picture = CallVideoView(
        key: ValueKey(video.trackSid),
        voice: voice,
        trackSid: video.trackSid,
        textures: widget.textures,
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
    final label = mine
        ? (stream
              ? 'Your stream'
              : tile.screen
              ? 'Your screen'
              : tile.own
              ? 'Your camera'
              : 'You')
        : stream
        ? '$name\'s stream'
        : tile.screen
        ? '$name\'s screen'
        : name;
    return Semantics(
      label: label,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        onSecondaryTapUp: mine
            ? null
            : (details) => tile.screen
                  ? showStreamVolume(context, voice, tile.userId, details.globalPosition)
                  : showPersonVolume(context, voice, tile.userId, details.globalPosition),
        onLongPressStart: mine
            ? null
            : (details) => tile.screen
                  ? showStreamVolume(context, voice, tile.userId, details.globalPosition)
                  : showPersonVolume(context, voice, tile.userId, details.globalPosition),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            color: tile.video != null || tile.own ? Colors.black : c.panel,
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
              if (!mine)
                Positioned.fill(
                  child: _OnHover(
                    child: Builder(
                      builder: (button) => IconButton.filled(
                        tooltip: tile.screen ? 'Stream volume' : 'Volume',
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
                  ),
                ),
              Positioned(
                left: 8,
                bottom: 8,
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
                      if (tile.video?.unencrypted ?? false) ...[
                        const Tooltip(
                          message: 'Not end-to-end encrypted: it comes in through the server',
                          child: Icon(
                            Icons.lock_open_rounded,
                            size: 14,
                            color: Colors.white,
                            semanticLabel: 'Not end-to-end encrypted',
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        mine && !tile.screen ? name : label,
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                      ),
                      if (muted) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.mic_off_rounded, size: 14, color: c.mention, semanticLabel: 'Muted'),
                      ],
                    ],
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
class _Controls extends StatelessWidget {
  const _Controls({required this.voice, this.onPopOut, this.onBringBack});

  final Voice voice;

  /// Into a window of its own, where calls can.
  final VoidCallback? onPopOut;

  /// From its window back into Miscord.
  final VoidCallback? onBringBack;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final connected = voice.state?.phase == CallPhase.connected;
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
          round(
            IconButton(
              tooltip: muted ? 'Unmute' : 'Mute',
              onPressed: () => voice.setMuted(!muted),
              icon: Icon(muted ? Icons.mic_off_rounded : Icons.mic_rounded, color: muted ? c.mention : c.text),
            ),
          ),
          round(
            IconButton(
              tooltip: voice.deafened ? 'Undeafen' : 'Deafen',
              onPressed: () => voice.setDeafened(!voice.deafened),
              icon: Icon(
                voice.deafened ? Icons.headset_off_rounded : Icons.headset_rounded,
                color: voice.deafened ? c.mention : c.text,
              ),
            ),
          ),
          if (connected) ...[round(CameraButton(voice: voice)), round(ScreenButton(voice: voice))],
          if (connected)
            round(
              IconButton(
                tooltip: 'Soundboard',
                onPressed: () => showSoundboard(context, voice),
                icon: Icon(Icons.campaign_rounded, color: c.text),
              ),
            ),
          round(
            IconButton(
              tooltip: 'Call settings',
              onPressed: () => showCallSettings(context, voice),
              icon: Icon(Icons.tune_rounded, color: c.text),
            ),
          ),
          if (onPopOut case final popOut?)
            round(
              IconButton(
                tooltip: 'Pop out',
                onPressed: popOut,
                icon: Icon(Icons.open_in_new_rounded, color: c.text),
              ),
            ),
          if (onBringBack case final back?)
            round(
              IconButton(
                tooltip: 'Back into Miscord',
                onPressed: back,
                icon: Icon(Icons.close_fullscreen_rounded, color: c.text),
              ),
            ),
          round(
            IconButton(
              tooltip: 'Disconnect',
              onPressed: voice.leave,
              icon: const Icon(Icons.call_end_rounded, color: Colors.white),
            ),
            color: c.mention,
          ),
        ],
      ),
    );
  }
}

/// The call's window's title.
String callWindowTitle(String? place) => place == null ? 'Call · Miscord' : '$place · Miscord';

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
                child: Text('The call is in its own window', style: TextStyle(color: c.textMuted)),
              ),
              const SizedBox(width: 12),
              TextButton(onPressed: onShow, child: const Text('Show it')),
              TextButton(onPressed: CallWindow.instance.bringBack, child: const Text('Bring it back')),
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
                              tooltip: 'Pop out',
                              visualDensity: VisualDensity.compact,
                              onPressed: popOut,
                              icon: Icon(Icons.open_in_new_rounded, size: 18, color: c.textMuted),
                            ),
                          IconButton(
                            tooltip: 'Back to the call',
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
                      tooltip: muted ? 'Unmute' : 'Mute',
                      onPressed: () => voice.setMuted(!muted),
                      icon: Icon(muted ? Icons.mic_off_rounded : Icons.mic_rounded, color: muted ? c.mention : c.text),
                    ),
                    IconButton(
                      tooltip: voice.deafened ? 'Undeafen' : 'Deafen',
                      onPressed: () => voice.setDeafened(!voice.deafened),
                      icon: Icon(
                        voice.deafened ? Icons.headset_off_rounded : Icons.headset_rounded,
                        color: voice.deafened ? c.mention : c.text,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Disconnect',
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
