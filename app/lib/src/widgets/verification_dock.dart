import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../rust/api/verification.dart';
import '../theme.dart';
import 'emoji_verification.dart';
import '../l10n.dart';

/// Verifications with people, kept to one side so the chat (or call) they
/// need stays usable: each a card over the corner, put aside into a pill
/// and brought back with a tap.
class VerificationDock extends ChangeNotifier {
  VerificationDock({this.stoppedStays = const Duration(seconds: 10)});

  /// How long one that stopped stays while put aside, before it goes by
  /// itself; its pill can be closed before then.
  final Duration stoppedStays;

  final _open = <DockedVerification>[];

  List<DockedVerification> get open => List.unmodifiable(_open);

  /// The one here with [id], or still going with [userId].
  DockedVerification? find({String? id, String? userId}) {
    for (final d in _open) {
      if (id != null && d.id == id) return d;
    }
    for (final d in _open) {
      if (userId != null && d.userId == userId && !d.over) return d;
    }
    return null;
  }

  /// Shows a verification with [other], or brings back the one here
  /// already: the same request ([id]), or one still going with the same
  /// person ([userId]). Only one with someone at a time: a second request
  /// would have both sides cancel both.
  DockedVerification show({
    required Future<VerificationFlow> flow,
    required String other,
    String? id,
    String? userId,
  }) => verify(start: () => flow, other: other, id: id, userId: userId);

  /// As [show], with the verification asked for by [start] only when
  /// there's none here to bring back.
  DockedVerification verify({
    required Future<VerificationFlow> Function() start,
    required String other,
    String? id,
    String? userId,
  }) {
    if (find(id: id, userId: userId) case final here?) {
      expand(here);
      return here;
    }
    final flow = start();
    final docked = DockedVerification._(flow: flow, other: other, id: id, userId: userId);
    _open.add(docked);
    notifyListeners();
    // Once it's known which request it is: if that's one here already
    // (asked for again from elsewhere), that one stays.
    unawaited(
      flow.then((f) {
        final flowId = f.flowId;
        if (flowId == null || docked.id != null) return;
        final twin = _open.where((d) => d != docked && d.id == flowId).firstOrNull;
        if (twin != null) {
          close(docked);
          expand(twin);
        } else {
          docked.id = flowId;
        }
      }, onError: (Object _) {}),
    );
    return docked;
  }

  /// Whether one with [id] is here.
  bool has(String id) => _open.any((d) => d.id == id);

  void putAside(DockedVerification d) {
    if (d.aside) return;
    d.aside = true;
    _goSoonIfStopped(d);
    notifyListeners();
  }

  void expand(DockedVerification d) {
    d._going?.cancel();
    if (!d.aside) return;
    d.aside = false;
    notifyListeners();
  }

  void close(DockedVerification d) {
    d._going?.cancel();
    if (_open.remove(d)) notifyListeners();
  }

  void _stepped(DockedVerification d, VerificationStep? step, {required bool over}) {
    d
      ..step = step
      ..over = over;
    _goSoonIfStopped(d);
    notifyListeners();
  }

  /// One that stopped, put aside, has nothing left to do: it goes soon.
  void _goSoonIfStopped(DockedVerification d) {
    if (!d.aside || !d.over || d.step is VerificationStep_Done || d._going != null) return;
    d._going = Timer(stoppedStays, () => close(d));
  }

  /// Takes them all away, cancelling those still going: another account's
  /// screen is opening.
  void clear() {
    for (final d in _open) {
      d._going?.cancel();
      if (!d.over) unawaited(d.flow.then((f) => f.cancel()).catchError((_) {}));
    }
    _open.clear();
    notifyListeners();
  }
}

/// The dock the app's verifications with people go in.
final verificationDock = VerificationDock();

/// One verification in the [VerificationDock].
class DockedVerification {
  DockedVerification._({required this.flow, required this.other, this.id, this.userId});

  final Future<VerificationFlow> flow;

  /// Who it's with, by name.
  final String other;

  /// Its request's flow, when known, so it isn't shown twice.
  String? id;

  /// Who it's with, so there's one at a time with them.
  final String? userId;

  /// Taking it away, once it's stopped and put aside.
  Timer? _going;

  /// Put aside into a pill.
  bool aside = false;
  VerificationStep? step;
  bool over = false;

  /// Whether it's waiting on us: to accept, or to compare the emoji.
  bool get needsYou =>
      !over &&
      (step is VerificationStep_Incoming ||
          step is VerificationStep_Emojis ||
          step is VerificationStep_ShowQr ||
          step is VerificationStep_ScanQr ||
          step is VerificationStep_QrScanned);
}

/// Where the pills and cards go: over the top right corner, out of the way
/// of the composer, under the header; across the top on a phone. Fills what it's in, letting
/// touches through everywhere but the cards.
class VerificationDockView extends StatefulWidget {
  const VerificationDockView({super.key, required this.dock});

  final VerificationDock dock;

  @override
  State<VerificationDockView> createState() => _VerificationDockViewState();
}

class _VerificationDockViewState extends State<VerificationDockView> {
  // Its own overlay, for tooltips: it sits above the app's navigator.
  late final _entry = OverlayEntry(builder: _build);

  Widget _build(BuildContext context) => ListenableBuilder(
    listenable: widget.dock,
    builder: (context, _) {
      final open = widget.dock.open;
      if (open.isEmpty) return const SizedBox.shrink();
      final media = MediaQuery.of(context);
      final phone = media.size.width < 600;
      return Stack(
        children: [
          Positioned(
            top: media.padding.top + 56,
            right: 12,
            left: phone ? 12 : null,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final d in open)
                    Padding(
                      key: ObjectKey(d),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _Docked(dock: widget.dock, docked: d, phone: phone),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [_entry]);
}

/// A docked verification: its card, or its pill while put aside. The card
/// stays built underneath, so nothing of it is lost while it's away.
class _Docked extends StatelessWidget {
  const _Docked({required this.dock, required this.docked, required this.phone});

  final VerificationDock dock;
  final DockedVerification docked;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = docked;
    final card = EmojiVerificationView(
      flow: d.flow,
      other: d.other,
      person: true,
      onClose: () => dock.close(d),
      onStep: (step, {required over}) => dock._stepped(d, step, over: over),
      frame: (context, body, actions) => Container(
        width: phone ? double.infinity : 400,
        decoration: ShapeDecoration(
          color: c.sidebar,
          shape: context.shapes.surface(12).copyWith(side: BorderSide(color: c.border)),
          shadows: const [BoxShadow(color: Color(0x59000000), blurRadius: 24, offset: Offset(0, 8))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
              child: Row(
                children: [
                  Icon(Icons.verified_user_outlined, size: 20, color: c.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.l.verifying(d.other),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                  ),
                  IconButton(
                    tooltip: context.l.putAside,
                    onPressed: () => dock.putAside(d),
                    icon: Icon(Icons.remove_rounded, size: 20, color: c.textMuted),
                  ),
                ],
              ),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: body),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 12, 12),
              child: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: actions),
            ),
          ],
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (d.aside) VerificationPill(docked: d, onTap: () => dock.expand(d), onClose: () => dock.close(d)),
        Visibility(visible: !d.aside, maintainState: true, child: card),
      ],
    );
  }
}

/// A verification put aside: who with and where it is, lit up when it
/// waits on you.
class VerificationPill extends StatelessWidget {
  const VerificationPill({super.key, required this.docked, required this.onTap, this.onClose});

  final DockedVerification docked;
  final VoidCallback onTap;

  /// Takes it away; offered once it's over.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = docked;
    final step = d.step;
    final done = step is VerificationStep_Done;
    final (String label, Color color) = switch (step) {
      _ when d.over && !done => (context.l.verificationStopped, c.textMuted),
      VerificationStep_Done() => (context.l.verified, c.online),
      VerificationStep_Incoming() => (context.l.wantsToVerifyYou, c.accent),
      VerificationStep_Emojis() => (context.l.compareTheEmoji, c.accent),
      VerificationStep_ShowQr() => (context.l.scanTheCode, c.accent),
      VerificationStep_QrScanned() => (context.l.didItWork, c.accent),
      VerificationStep_ScanQr() => (context.l.scanTheirCode, c.accent),
      VerificationStep_QrReciprocated() => (context.l.waitingForThem, c.textMuted),
      VerificationStep_Ready() => (context.l.gettingTheEmoji, c.textMuted),
      VerificationStep_Confirmed() => (context.l.waitingForThem, c.textMuted),
      _ => (context.l.waitingToAccept, c.textMuted),
    };
    return Material(
      key: const ValueKey('verification-pill'),
      color: d.needsYou ? Color.alphaBlend(c.accent.withValues(alpha: 0.18), c.elevated) : c.elevated,
      elevation: 6,
      shape: StadiumBorder(side: BorderSide(color: d.needsYou ? c.accent : c.border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(done ? Icons.verified_user_rounded : Icons.verified_user_outlined, size: 18, color: color),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(
                  d.other,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                ' · $label',
                style: TextStyle(color: color, fontWeight: FontWeight.w500),
              ),
              if (d.over && onClose != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: context.l.close,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                  onPressed: onClose,
                  icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
