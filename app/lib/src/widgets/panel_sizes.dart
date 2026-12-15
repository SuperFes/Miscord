import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme.dart';
import '../l10n.dart';

/// A panel whose size can be dragged: its default, and how small and big it goes.
enum Panel {
  /// The channel list, beside the server rail.
  channels(256, 200, 420),

  /// The member list, with its margin.
  members(256, 208, 388),

  /// Threads, pins and search, which share one width.
  side(420, 300, 680),

  /// The profile beside a one-to-one conversation, with its margin.
  profile(308, 268, 448),

  /// A call above its chat, as a share of the window's height. Unset, it
  /// takes what it needs, up to 0.6 with video and 0.4 without.
  call(0.5, 0.2, 0.8);

  const Panel(this.standard, this.least, this.most);

  final double standard;
  final double least;
  final double most;

  String get _key => 'panel_size.$name';
}

/// The sizes the panels were dragged to on this device, until double-clicked
/// back to their defaults.
class PanelSizes extends ChangeNotifier {
  /// Sizes as last kept on this device, once they've loaded.
  PanelSizes() {
    loaded = _load();
  }

  static final instance = PanelSizes();

  late final Future<void> loaded;

  final _sizes = <Panel, double>{};

  /// What [panel] was dragged to, if it has been.
  double? chosen(Panel panel) => _sizes[panel];

  double of(Panel panel) => _sizes[panel] ?? panel.standard;

  void set(Panel panel, double size) {
    final clamped = size.clamp(panel.least, panel.most);
    if (_sizes[panel] == clamped) return;
    _sizes[panel] = clamped;
    notifyListeners();
  }

  void reset(Panel panel) {
    if (_sizes.remove(panel) != null) notifyListeners();
    _save(panel);
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final panel in Panel.values) {
        if (prefs.getDouble(panel._key) case final size?) _sizes[panel] = size.clamp(panel.least, panel.most);
      }
      notifyListeners();
    } catch (e) {
      debugPrint('panel sizes: $e');
    }
  }

  Future<void> _save(Panel panel) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      switch (_sizes[panel]) {
        case final size?:
          await prefs.setDouble(panel._key, size);
        case null:
          await prefs.remove(panel._key);
      }
    } catch (e) {
      debugPrint('panel sizes: $e');
    }
  }

  /// Keeps what a drag ended on.
  void settle(Panel panel) => _save(panel);
}

/// A grip along one edge of a panel: drag it to size the panel, double-click
/// it for the panel's default. Lies just inside the panel's edge, so place
/// it in a [Stack] with the panel.
class PanelEdge extends StatefulWidget {
  const PanelEdge({super.key, required this.panel, required this.edge, this.scale = 1, this.measure, this.sizes});

  final Panel panel;

  /// Which side of the panel the grip is on; dragging away from the panel
  /// makes it bigger.
  final AxisDirection edge;

  /// Pixels per unit of size, for a panel sized as a share (of the window).
  final double scale;

  /// The panel's size as it shows, for a drag to start from when it hasn't
  /// been sized yet and so isn't at its default.
  final double Function()? measure;

  final PanelSizes? sizes;

  static const thickness = 8.0;

  @override
  State<PanelEdge> createState() => _PanelEdgeState();
}

class _PanelEdgeState extends State<PanelEdge> {
  var _hovered = false;
  var _dragging = false;

  PanelSizes get _sizes => widget.sizes ?? PanelSizes.instance;

  bool get _horizontal => widget.edge == AxisDirection.left || widget.edge == AxisDirection.right;

  void _start() {
    setState(() => _dragging = true);
    if (_sizes.chosen(widget.panel) == null) {
      if (widget.measure?.call() case final size?) _sizes.set(widget.panel, size);
    }
  }

  void _drag(DragUpdateDetails details) {
    final delta = switch (widget.edge) {
      AxisDirection.right => details.delta.dx,
      AxisDirection.left => -details.delta.dx,
      AxisDirection.down => details.delta.dy,
      AxisDirection.up => -details.delta.dy,
    };
    final panel = widget.panel;
    _sizes.set(panel, _sizes.of(panel) + delta / widget.scale);
  }

  void _end() {
    setState(() => _dragging = false);
    _sizes.settle(widget.panel);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final lit = _hovered || _dragging;
    final line = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: _horizontal ? 2 : null,
      height: _horizontal ? null : 2,
      color: lit ? c.accent : Colors.transparent,
    );
    return Semantics(
      label: context.l.resize,
      child: MouseRegion(
        cursor: _horizontal ? SystemMouseCursors.resizeColumn : SystemMouseCursors.resizeRow,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onDoubleTap: () => _sizes.reset(widget.panel),
          onHorizontalDragStart: _horizontal ? (_) => _start() : null,
          onHorizontalDragUpdate: _horizontal ? _drag : null,
          onHorizontalDragEnd: _horizontal ? (_) => _end() : null,
          onHorizontalDragCancel: _horizontal ? _end : null,
          onVerticalDragStart: _horizontal ? null : (_) => _start(),
          onVerticalDragUpdate: _horizontal ? null : _drag,
          onVerticalDragEnd: _horizontal ? null : (_) => _end(),
          onVerticalDragCancel: _horizontal ? null : _end,
          child: SizedBox(
            width: _horizontal ? PanelEdge.thickness : null,
            height: _horizontal ? null : PanelEdge.thickness,
            child: Center(child: line),
          ),
        ),
      ),
    );
  }
}

/// [child] at [panel]'s width, with a grip on its [edge].
class SizedPanel extends StatelessWidget {
  const SizedPanel({
    super.key,
    required this.panel,
    required this.edge,
    required this.child,
    this.extra = 0,
    this.sizes,
  }) : assert(edge == AxisDirection.left || edge == AxisDirection.right);

  final Panel panel;
  final AxisDirection edge;
  final Widget child;

  /// Width beyond the panel's own, such as the server rail beside the channel list.
  final double extra;

  final PanelSizes? sizes;

  @override
  Widget build(BuildContext context) {
    final sizes = this.sizes ?? PanelSizes.instance;
    return ListenableBuilder(
      listenable: sizes,
      builder: (context, child) => SizedBox(width: sizes.of(panel) + extra, child: child),
      child: Stack(
        children: [
          Positioned.fill(child: child),
          Positioned(
            top: 0,
            bottom: 0,
            left: edge == AxisDirection.left ? 0 : null,
            right: edge == AxisDirection.right ? 0 : null,
            child: PanelEdge(panel: panel, edge: edge, sizes: sizes),
          ),
        ],
      ),
    );
  }
}
