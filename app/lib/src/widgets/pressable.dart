/// Something to press that isn't one of Material's buttons (a channel, a
/// member, a server on the rail): reached with Tab, pressed with Enter or
/// Space, its menu opened with the Menu key or Shift+F10, ringed while the
/// keyboard is on it, and a button to screen readers.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Opens the menu of what's focused, as a right-click would.
class OpenMenuIntent extends Intent {
  const OpenMenuIntent();
}

/// The keys that open the menu of what's focused.
const menuKeys = <ShortcutActivator, Intent>{
  SingleActivator(LogicalKeyboardKey.contextMenu): OpenMenuIntent(),
  SingleActivator(LogicalKeyboardKey.f10, shift: true): OpenMenuIntent(),
};

class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    required this.child,
    this.onTapAt,
    this.onMenu,
    this.onLongPress,
    this.onHover,
    this.shape,
    this.selected,
    this.label,
    this.focusNode,
    this.autofocus = false,
  });

  final VoidCallback? onTap;

  /// Instead of [onTap], for what opens where it was pressed: from the
  /// keyboard, its middle.
  final ValueChanged<Offset>? onTapAt;

  /// Right-click or long press, with where; from the keyboard, the middle.
  final ValueChanged<Offset>? onMenu;

  /// A long press of its own, when it isn't the menu.
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onHover;

  /// The ring's shape: the control shape when left out.
  final OutlinedBorder? shape;

  /// Picked, for those with a state (a channel open, a server shown).
  final bool? selected;

  /// What a screen reader says, when the child's text isn't it.
  final String? label;
  final FocusNode? focusNode;
  final bool autofocus;
  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _ring = false;

  Offset? get _middle {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  void _menuFromKeyboard() {
    if (_middle case final at?) widget.onMenu?.call(at);
  }

  @override
  Widget build(BuildContext context) {
    final onTapAt = widget.onTapAt;
    final onTap =
        widget.onTap ??
        switch (onTapAt) {
          null => null,
          _ => () {
            if (_middle case final at?) onTapAt(at);
          },
        };
    final onMenu = widget.onMenu;
    Widget child = GestureDetector(
      // Said by the Semantics below, once.
      excludeFromSemantics: true,
      // The whole of it, padding and all.
      behavior: HitTestBehavior.opaque,
      onTap: onTapAt == null ? onTap : null,
      onTapUp: onTapAt == null ? null : (d) => onTapAt(d.globalPosition),
      onSecondaryTapUp: onMenu == null ? null : (d) => onMenu(d.globalPosition),
      onLongPressStart: onMenu == null ? null : (d) => onMenu(d.globalPosition),
      onLongPress: onMenu == null ? widget.onLongPress : null,
      child: widget.child,
    );
    if (_ring) {
      child = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(
          shape: (widget.shape ?? context.shapes.control()).copyWith(
            side: BorderSide(color: context.colors.link, width: 2, strokeAlign: BorderSide.strokeAlignOutside),
          ),
        ),
        child: child,
      );
    }
    // Outside the focus, so the button, its focus and its name are one node.
    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      label: widget.label,
      onTap: onTap,
      onLongPress: onMenu == null ? widget.onLongPress : _menuFromKeyboard,
      child: FocusableActionDetector(
        enabled: onTap != null || onMenu != null,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        mouseCursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        shortcuts: onMenu == null ? null : menuKeys,
        actions: {
          if (onTap != null) ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => onTap()),
          if (onMenu != null) OpenMenuIntent: CallbackAction<OpenMenuIntent>(onInvoke: (_) => _menuFromKeyboard()),
        },
        onShowFocusHighlight: (on) => setState(() => _ring = on),
        onShowHoverHighlight: widget.onHover,
        child: child,
      ),
    );
  }
}
