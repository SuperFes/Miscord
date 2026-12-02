import 'package:material_ui/material_ui.dart';

import '../timeline/swipe_to_reply.dart' show LongSwipeLeft;

/// Something that happens, for widgets that listen for it: a swipe asking
/// for the member list.
class Pulse extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// A swipe faster than this (logical pixels a second) goes all the way.
const _flingVelocity = 700.0;

/// How far a swipe left in the conversation goes before it opens the side
/// panel, as a share of the width.
const _sidePanelSwipe = 0.2;

/// The phone layout, Discord-style: the conversation lies over the server
/// and channel list. Swipe right to slide it away to the list, left from the
/// list to bring it back; it follows the finger. A swipe left in the
/// conversation calls [onSwipeLeft] (the member list), unless it starts on
/// a message, where a short one replies and only a long one gets there (see
/// SwipeToReply). Both sides keep
/// their state while hidden.
class SwipePanes extends StatefulWidget {
  const SwipePanes({
    super.key,
    required this.sidebar,
    required this.chat,
    required this.showChat,
    required this.onShowChat,
    this.onSwipeLeft,
  });

  final Widget sidebar;

  /// Null while there's nothing open.
  final Widget? chat;
  final bool showChat;
  final ValueChanged<bool> onShowChat;
  final VoidCallback? onSwipeLeft;

  @override
  State<SwipePanes> createState() => _SwipePanesState();
}

class _SwipePanesState extends State<SwipePanes> with SingleTickerProviderStateMixin {
  /// 1 with the conversation in front, 0 with it slid away.
  late final _shown = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: _wantsChat ? 1 : 0,
  );
  bool _dragging = false;

  /// Holds whatever has focus in the conversation, such as the composer.
  final _chatFocus = FocusNode(debugLabel: 'conversation', canRequestFocus: false, skipTraversal: true);

  /// A swipe left that started with the conversation in front: it doesn't
  /// move the panes; past [_sidePanelSwipe] it opens the side panel.
  double? _leftward;

  bool get _wantsChat => widget.showChat && widget.chat != null;

  @override
  void didUpdateWidget(SwipePanes old) {
    super.didUpdateWidget(old);
    // Only a change of side moves the panes: the keyboard opening rebuilds
    // this too, and settling then would take its focus away again.
    if (!_dragging && _wantsChat != (old.showChat && old.chat != null)) _settle(_wantsChat);
  }

  @override
  void dispose() {
    _chatFocus.dispose();
    _shown.dispose();
    super.dispose();
  }

  void _settle(bool chat) {
    // The keyboard shouldn't stay up for a conversation slid away.
    // Fields elsewhere, like a dialog's, keep theirs.
    if (!chat && _chatFocus.hasFocus) FocusManager.instance.primaryFocus?.unfocus();
    _shown.animateTo(chat ? 1 : 0, curve: Curves.easeOutCubic);
  }

  void _start(DragStartDetails _) {
    if (widget.chat == null) return;
    setState(() => _dragging = true);
    _leftward = null;
  }

  void _update(DragUpdateDetails d, double width) {
    if (!_dragging) return;
    final dx = d.primaryDelta ?? 0;
    if (_leftward != null || (_shown.value == 1 && dx < 0 && widget.onSwipeLeft != null)) {
      _leftward = (_leftward ?? 0) + dx;
      return;
    }
    _shown.value -= dx / width;
  }

  void _end(DragEndDetails d, double width) {
    if (!_dragging) return;
    setState(() => _dragging = false);
    final velocity = d.primaryVelocity ?? 0;
    if (_leftward case final dx?) {
      _leftward = null;
      if (dx < -width * _sidePanelSwipe || velocity < -_flingVelocity) widget.onSwipeLeft?.call();
      return;
    }
    final chat = velocity > _flingVelocity
        ? false
        : velocity < -_flingVelocity
        ? true
        : _shown.value > 0.5;
    _settle(chat);
    if (chat != widget.showChat) widget.onShowChat(chat);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: _start,
          onHorizontalDragUpdate: (d) => _update(d, width),
          onHorizontalDragEnd: (d) => _end(d, width),
          onHorizontalDragCancel: () => _end(DragEndDetails(), width),
          child: AnimatedBuilder(
            animation: _shown,
            builder: (context, _) {
              final t = _shown.value;
              final moving = _dragging || _shown.isAnimating;
              final chat = widget.chat;
              return Stack(
                children: [
                  _Pane(hidden: t == 1 && !moving, child: widget.sidebar),
                  if (chat != null)
                    _Pane(
                      hidden: t == 0 && !moving,
                      child: Transform.translate(
                        offset: Offset(width * (1 - t), 0),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            boxShadow: [
                              if (t < 1) BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 12),
                            ],
                          ),
                          child: Focus(
                            focusNode: _chatFocus,
                            child: LongSwipeLeft(onSwipe: widget.onSwipeLeft, child: chat),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

/// A side kept alive while out of sight, without painting, taking taps or
/// running animations.
class _Pane extends StatelessWidget {
  const _Pane({required this.hidden, required this.child});

  final bool hidden;
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: Offstage(
      offstage: hidden,
      child: TickerMode(enabled: !hidden, child: child),
    ),
  );
}
