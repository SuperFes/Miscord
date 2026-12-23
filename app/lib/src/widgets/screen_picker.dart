import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../limits.dart';
import '../rust/api/screen.dart' show ScreenSound, ShareSource, SoundApp;
import '../rust/api/types.dart' show ServerLimits;
import '../theme.dart';
import '../voice.dart' show GoLive, goLivePresets;

/// What was picked to share: a screen or window, whose sound goes with
/// it, and how sharp and smooth.
typedef ScreenPick = ({ShareSource source, ScreenSound sound, GoLive goLive});

/// [goLive] as it's picked: "1080p, 60 fps", "Source, 60 fps".
String goLiveName(BuildContext context, GoLive goLive) =>
    goLive.height == 0 ? context.l.goLiveSource(goLive.fps) : context.l.goLiveResolution(goLive.height, goLive.fps);

/// [wanted], or where the server streams less sharply, the sharpest preset
/// it allows.
GoLive allowedGoLive(GoLive wanted, ServerLimits? limits) {
  if (streamAllowed(wanted.height, wanted.fps, limits)) return wanted;
  return goLivePresets.lastWhere((p) => streamAllowed(p.height, p.fps, limits), orElse: () => goLivePresets.first);
}

/// "This server streams up to 1080p, 60 fps.", where it says a limit.
String? goLiveLimitNote(BuildContext context, ServerLimits? limits) {
  final (height, fps) = (limits?.streamHeight, limits?.streamFps);
  if (height == null || fps == null) return null;
  return context.l.streamsUpToOnThisServer(goLiveName(context, (height: height, fps: fps)));
}

/// Asks which screen or window to share, as Discord's picker does, where
/// the desktop doesn't ask itself (X11 and Windows): a tab each for screens
/// and windows, with a picture of each. [soundApps], where sound can go
/// with the screen (Linux), offers none, everything's or one app's.
Future<ScreenPick?> pickScreen(
  BuildContext context, {
  required List<ShareSource> sources,
  required Future<Uint8List?> Function(ShareSource) picture,
  List<SoundApp>? soundApps,
  GoLive goLive = (height: 1080, fps: 30),
}) => showDialog<ScreenPick>(
  context: context,
  builder: (_) => ScreenPicker(sources: sources, picture: picture, soundApps: soundApps, goLive: goLive),
);

class ScreenPicker extends StatefulWidget {
  const ScreenPicker({
    super.key,
    required this.sources,
    required this.picture,
    this.soundApps,
    this.goLive = (height: 1080, fps: 30),
  });

  final List<ShareSource> sources;
  final Future<Uint8List?> Function(ShareSource) picture;

  /// Apps whose sound can go with the screen; null where none can.
  final List<SoundApp>? soundApps;

  /// Picked to start with: as last shared.
  final GoLive goLive;

  @override
  State<ScreenPicker> createState() => _ScreenPickerState();
}

class _ScreenPickerState extends State<ScreenPicker> {
  final _pictures = <BigInt, Uint8List?>{};
  ShareSource? _picked;
  bool _windows = false;
  ScreenSound _sound = const ScreenSound.none();
  late GoLive _goLive = allowedGoLive(widget.goLive, serverLimits.value);

  List<ShareSource> get _screens => [
    for (final s in widget.sources)
      if (!s.window) s,
  ];
  List<ShareSource> get _windowList => [
    for (final s in widget.sources)
      if (s.window) s,
  ];

  @override
  void initState() {
    super.initState();
    // A single screen is what's meant most often; with none, the windows.
    final screens = _screens;
    if (screens.isEmpty) _windows = true;
    if (screens.length == 1) _picked = screens.first;
    _loadPictures();
  }

  /// One at a time, as each is a capture of its own: screens first, as
  /// they're shown first.
  Future<void> _loadPictures() async {
    for (final source in [..._screens, ..._windowList]) {
      final picture = await widget.picture(source);
      if (!mounted) return;
      setState(() => _pictures[source.id] = picture);
    }
  }

  void _share([ShareSource? source]) {
    final picked = source ?? _picked;
    if (picked == null) return;
    Navigator.of(context).pop<ScreenPick>((source: picked, sound: _sound, goLive: _goLive));
  }

  /// A window by its title; a screen by its place, as their own names are
  /// a device's (\\.\\DISPLAY1) or nothing.
  String _name(BuildContext context, ShareSource source) =>
      source.window ? source.title : context.l.shareScreenNumber(_screens.indexOf(source) + 1);

  Widget _tile(BuildContext context, ShareSource source) {
    final c = context.colors;
    final picked = _picked == source;
    final picture = _pictures[source.id];
    final loaded = _pictures.containsKey(source.id);
    return Semantics(
      button: true,
      selected: picked,
      label: _name(context, source),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _picked = source),
        onDoubleTap: () => _share(source),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: picked ? c.selected : c.panel,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: picked ? c.accent : Colors.transparent, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: ColoredBox(
                    color: c.rail,
                    child: picture != null
                        ? Image.memory(picture, fit: BoxFit.contain, gaplessPlayback: true)
                        : Center(
                            child: loaded
                                ? Icon(
                                    source.window ? Icons.web_asset_rounded : Icons.monitor_rounded,
                                    color: c.textFaint,
                                    size: 32,
                                  )
                                : const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _name(context, source),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.text, fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _soundChoice(BuildContext context, List<SoundApp> apps) {
    final c = context.colors;
    final choices = <(ScreenSound, String)>[
      (const ScreenSound.none(), context.l.withoutSound),
      (const ScreenSound.everything(), context.l.withAllSound),
      for (final app in apps) (ScreenSound.app(name: app.name), context.l.shareWithApp(app.name)),
    ];
    return DropdownButtonFormField<ScreenSound>(
      initialValue: _sound,
      dropdownColor: c.elevated,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: context.l.shareSound,
        filled: true,
        fillColor: c.panel,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final (sound, label) in choices)
          DropdownMenuItem(
            value: sound,
            child: Text(label, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (s) => setState(() => _sound = s ?? const ScreenSound.none()),
    );
  }

  Widget _goLiveChoice(BuildContext context) {
    final c = context.colors;
    final limits = serverLimits.value;
    return DropdownButtonFormField<GoLive>(
      initialValue: goLivePresets.contains(_goLive) ? _goLive : allowedGoLive(goLivePresets[1], limits),
      dropdownColor: c.elevated,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: context.l.goLiveQuality,
        helperText: goLiveLimitNote(context, limits),
        filled: true,
        fillColor: c.panel,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final preset in goLivePresets)
          DropdownMenuItem(
            value: preset,
            enabled: streamAllowed(preset.height, preset.fps, limits),
            child: Text(goLiveName(context, preset), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (g) => setState(() => _goLive = g ?? _goLive),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shown = _windows ? _windowList : _screens;
    final apps = widget.soundApps;
    Widget tab(String label, bool windows) => Expanded(
      child: TextButton(
        style: TextButton.styleFrom(
          backgroundColor: _windows == windows ? c.selected : null,
          foregroundColor: _windows == windows ? c.text : c.textMuted,
        ),
        onPressed: () => setState(() => _windows = windows),
        child: Text(label),
      ),
    );
    return Dialog(
      backgroundColor: c.sidebar,
      insetPadding: const EdgeInsets.all(16),
      shape: context.shapes.surface(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.l.shareYourScreen2,
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  tab(context.l.shareScreens, false),
                  const SizedBox(width: 8),
                  tab(context.l.shareWindows, true),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: shown.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Text(context.l.shareNothingThere, style: TextStyle(color: c.textMuted)),
                        ),
                      )
                    : GridView.builder(
                        shrinkWrap: true,
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 200,
                          childAspectRatio: 4 / 3.4,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                        ),
                        itemCount: shown.length,
                        itemBuilder: (context, i) => _tile(context, shown[i]),
                      ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _goLiveChoice(context)),
                  if (apps != null) ...[const SizedBox(width: 12), Expanded(child: _soundChoice(context, apps))],
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Spacer(),
                  TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.cancel)),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
                    onPressed: _picked == null ? null : _share,
                    child: Text(context.l.shareGoLive),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
