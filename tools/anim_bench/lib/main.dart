/// What Miscord's animations cost: each shown alone in a real window, in
/// turn, with this process's CPU (per thread, from /proc), the GPU's time
/// (from the DRM device's fdinfo) and Flutter's own frame timings recorded
/// for a few seconds of it. Run in profile mode (`./run.sh`); the table goes
/// to stdout and to ANIM_BENCH_OUT if set. ANIM_BENCH_ONLY picks scenarios
/// whose name contains it. Signs nothing in and touches no Miscord data: it
/// only draws the app's widgets.
// The app's widgets aren't a public library; this only measures them.
// ignore_for_file: implementation_imports
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/l10n.dart' show appLocalizations, appLocales;
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/themes.dart';
import 'package:miscord/src/timeline/effects.dart';
import 'package:miscord/src/timeline/super_reactions.dart';
import 'package:miscord/src/timeline/typing.dart';
import 'package:miscord/src/widgets/decorations.dart';
import 'package:miscord/src/widgets/nameplates.dart';
import 'package:miscord/src/widgets/profile_effects.dart';

/// How long each scenario settles, then is measured.
const _settle = Duration(milliseconds: 1500);
const _measure = Duration(seconds: 6);

/// Kernel clock ticks a second, for /proc's CPU times.
const _ticksPerSecond = 100;

void main() => runApp(const Bench());

/// One thing to measure: [build] draws it, [dark] or the gradient theme.
class Scenario {
  const Scenario(this.name, this.build, {this.gradient = false, this.away = false});

  final String name;
  final Widget Function() build;
  final bool gradient;

  /// Measured as if the window were out of focus; the rest as if in it,
  /// whatever the desktop says, so a window opened behind others still
  /// measures what's seen.
  final bool away;
}

const _accent = Color(0xFF5865F2);
final _colors = decorationColors(fallback: _accent);

List<Scenario> get _scenarios => [
  Scenario('idle: a still chat', () => const _Chat()),
  Scenario('typing dots, alone', () => const Center(child: TypingDots())),
  Scenario('typing dots under a chat', () => const _Chat(footer: TypingDots())),
  Scenario('typing dots under a chat, window out of focus', () => const _Chat(footer: TypingDots()), away: true),
  Scenario(
    'typing dots under a chat, own repaint boundary',
    () => const _Chat(footer: RepaintBoundary(child: TypingDots())),
  ),
  Scenario(
    'typing dots under a chat, gradient theme',
    () => const ThemeWash(child: _Chat(footer: TypingDots())),
    gradient: true,
  ),
  Scenario(
    'typing dots under a chat, gradient theme, own repaint boundary',
    () => const ThemeWash(
      child: _Chat(footer: RepaintBoundary(child: TypingDots())),
    ),
    gradient: true,
  ),
  for (final d in avatarDecorations)
    Scenario(
      'avatar decoration: ${d.id}',
      () => _Again(
        every: const Duration(seconds: 3),
        child: () => Center(
          child: DecoratedAvatar(decoration: d.id, size: 80, colors: _colors, playOnShow: true, child: const _Face(80)),
        ),
      ),
    ),
  Scenario(
    'avatar decorations: a member list of 20',
    () => _Again(
      every: const Duration(seconds: 3),
      child: () => ListView(
        children: [
          for (var i = 0; i < 20; i++)
            ListTile(
              leading: DecoratedAvatar(
                decoration: avatarDecorations[i % avatarDecorations.length].id,
                size: 32,
                colors: _colors,
                playOnShow: true,
                child: const _Face(32),
              ),
              title: Text('Member $i'),
            ),
        ],
      ),
    ),
  ),
  for (final n in nameplates)
    Scenario(
      'nameplate: ${n.id}',
      () => _Again(
        every: const Duration(seconds: 3),
        child: () => Center(
          child: SizedBox(
            width: 240,
            height: 44,
            child: NameplateBackdrop(
              nameplate: n.id,
              colors: _colors,
              playOnShow: true,
              child: const Align(alignment: Alignment.centerLeft, child: Text('  Someone')),
            ),
          ),
        ),
      ),
    ),
  for (final e in profileEffects)
    Scenario(
      'profile effect: ${e.id}',
      () => _Again(
        every: ProfileEffectLayer.length + const Duration(milliseconds: 300),
        child: () => Center(
          child: SizedBox(
            width: 340,
            height: 500,
            child: ColoredBox(
              color: const Color(0xFF232428),
              child: ProfileEffectLayer(effect: e.id, colors: _colors),
            ),
          ),
        ),
      ),
    ),
  for (final effect in const ['confetti', 'fireworks', 'rainfall', 'snowfall', 'spaceinvaders', 'hearts'])
    Scenario('message effect: $effect', () => _Effect(effect)),
  Scenario(
    'super reaction burst',
    () => _Again(
      every: const Duration(seconds: 2),
      child: () => Center(
        child: SuperBurst(emoji: '🔥', onDone: () {}),
      ),
    ),
  ),
  Scenario('animated GIF, one', () => Center(child: Image.asset('assets/animated.gif', width: 160))),
  Scenario(
    'animated GIFs, twelve',
    () =>
        GridView.count(crossAxisCount: 4, children: [for (var i = 0; i < 12; i++) Image.asset('assets/animated.gif')]),
  ),
];

class Bench extends StatefulWidget {
  const Bench({super.key});

  @override
  State<Bench> createState() => _BenchState();
}

class _BenchState extends State<Bench> {
  late final List<Scenario> _run = [
    for (final s in _scenarios)
      if (Platform.environment['ANIM_BENCH_ONLY'] case final only? when only.isNotEmpty)
        if (s.name.contains(only)) s else ...[]
      else
        s,
  ];
  int _at = 0;
  final _results = <String>[];
  final _timings = <FrameTiming>[];

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_timings.addAll);
    unawaited(_go());
  }

  Future<void> _go() async {
    _results.add(_Sample.header);
    for (var i = 0; i < _run.length; i++) {
      setState(() => _at = i);
      WidgetsBinding.instance.handleAppLifecycleStateChanged(
        _run[i].away ? AppLifecycleState.inactive : AppLifecycleState.resumed,
      );
      await Future<void>.delayed(_settle);
      _timings.clear();
      final before = _Sample.take();
      await Future<void>.delayed(_measure);
      final after = _Sample.take();
      final line = after.since(before, _run[i].name, List.of(_timings));
      _results.add(line);
      stdout.writeln(line);
    }
    final report = _results.join('\n');
    if (Platform.environment['ANIM_BENCH_OUT'] case final out? when out.isNotEmpty) {
      File(out).writeAsStringSync('$report\n');
    }
    stdout.writeln('\n$report');
    exit(0);
  }

  @override
  Widget build(BuildContext context) {
    final scenario = _run.isEmpty ? null : _run[_at];
    final colors = scenario?.gradient == true ? gradientPalettes.first.colors : MiscordColors.dark;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.dark, colors: colors),
      localizationsDelegates: appLocalizations,
      supportedLocales: appLocales,
      home: Builder(
        builder: (context) => Scaffold(
          backgroundColor: context.colors.chat,
          body: scenario == null
              ? const Text('Nothing picked')
              : KeyedSubtree(key: ValueKey(_at), child: scenario.build()),
        ),
      ),
    );
  }
}

/// CPU per thread and the GPU's time, as the kernel counts them.
class _Sample {
  _Sample(this.at, this.threads, this.gpuNs);

  final DateTime at;
  final Map<String, int> threads;
  final int gpuNs;

  static const header =
      'scenario | cpu % | ui % | raster % | other % | gpu % | frames/s | build ms | raster ms\n'
      '--- | --: | --: | --: | --: | --: | --: | --: | --:';

  static _Sample take() {
    final threads = <String, int>{};
    for (final task in Directory('/proc/self/task').listSync()) {
      try {
        final stat = File('${task.path}/stat').readAsStringSync();
        final comm = stat.substring(stat.indexOf('(') + 1, stat.lastIndexOf(')'));
        final rest = stat.substring(stat.lastIndexOf(')') + 2).split(' ');
        // utime and stime: fields 14 and 15, counted from the state (3).
        final ticks = int.parse(rest[11]) + int.parse(rest[12]);
        // Thread ids aren't kept: a group of a name together.
        threads[comm] = (threads[comm] ?? 0) + ticks;
      } catch (_) {
        // Gone as it was read.
      }
    }
    return _Sample(DateTime.now(), threads, _gpuNs());
  }

  /// The GPU's drawing time for this process, each client once.
  static int _gpuNs() {
    final clients = <String, int>{};
    for (final fd in Directory('/proc/self/fdinfo').listSync()) {
      try {
        final info = File(fd.path).readAsStringSync();
        final client = RegExp(r'drm-client-id:\s*(\d+)').firstMatch(info)?.group(1);
        if (client == null) continue;
        var ns = 0;
        for (final m in RegExp(r'drm-engine-[a-z]+:\s*(\d+) ns').allMatches(info)) {
          ns += int.parse(m.group(1)!);
        }
        clients[client] = ns;
      } catch (_) {}
    }
    return clients.values.fold(0, (a, b) => a + b);
  }

  String since(_Sample before, String name, List<FrameTiming> timings) {
    final seconds = at.difference(before.at).inMicroseconds / 1e6;
    double pct(int ticks) => 100 * ticks / _ticksPerSecond / seconds;
    int delta(bool Function(String name) which) =>
        threads.entries.where((e) => which(e.key)).fold(0, (sum, e) => sum + e.value - (before.threads[e.key] ?? 0));
    // The UI and platform threads are one on Linux: the main thread, by the binary's name.
    bool ui(String n) => n == 'anim_bench';
    bool raster(String n) => n.startsWith('io.flutter.rast');
    final all = delta((_) => true);
    final gpu = 100 * (gpuNs - before.gpuNs) / 1e9 / seconds;
    double avg(Duration Function(FrameTiming t) of) =>
        timings.isEmpty ? 0 : timings.map((t) => of(t).inMicroseconds).reduce((a, b) => a + b) / timings.length / 1000;
    String f(double v) => v.toStringAsFixed(1);
    return '$name | ${f(pct(all))} | ${f(pct(delta(ui)))} | ${f(pct(delta(raster)))} | '
        '${f(pct(all - delta(ui) - delta(raster)))} | ${f(gpu)} | ${f(timings.length / seconds)} | '
        '${avg((t) => t.buildDuration).toStringAsFixed(2)} | ${avg((t) => t.rasterDuration).toStringAsFixed(2)}';
  }
}

/// A chat's worth of still messages, with [footer] under them.
class _Chat extends StatelessWidget {
  const _Chat({this.footer});

  final Widget? footer;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < 14; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _Face(40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Someone $i  ·  Today at 12:${i.toString().padLeft(2, '0')}\n'
                        'A message that goes on for a while, so the row has some text to lay out and paint, '
                        'as a chat has.',
                        style: TextStyle(color: context.colors.text, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      if (footer case final footer?) Padding(padding: const EdgeInsets.all(12), child: footer),
    ],
  );
}

class _Face extends StatelessWidget {
  const _Face(this.size);

  final double size;

  @override
  Widget build(BuildContext context) =>
      CircleAvatar(radius: size / 2, backgroundColor: const Color(0xFF5865F2), child: const Text('S'));
}

/// [child] made afresh every [every], so what plays as it appears plays again.
class _Again extends StatefulWidget {
  const _Again({required this.every, required this.child});

  final Duration every;
  final Widget Function() child;

  @override
  State<_Again> createState() => _AgainState();
}

class _AgainState extends State<_Again> {
  late final Timer _timer = Timer.periodic(widget.every, (_) => setState(() => _n++));
  int _n = 0;

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => KeyedSubtree(key: ValueKey(_n), child: widget.child());
}

/// A message effect over a chat, fired again as each ends.
class _Effect extends StatefulWidget {
  const _Effect(this.effect);

  final String effect;

  @override
  State<_Effect> createState() => _EffectState();
}

class _EffectState extends State<_Effect> {
  final _effects = ValueNotifier<({String effect, int n})?>(null);
  Timer? _timer;
  int _n = 0;

  @override
  void initState() {
    super.initState();
    _fire();
    _timer = Timer.periodic(effectLength(widget.effect) + const Duration(milliseconds: 200), (_) => _fire());
  }

  void _fire() => _effects.value = (effect: widget.effect, n: _n++);

  @override
  void dispose() {
    _timer?.cancel();
    _effects.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EffectOverlay(effects: _effects, child: const _Chat());
}
