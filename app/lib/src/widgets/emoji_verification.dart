import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../rust/api/verification.dart';
import '../theme.dart';
import '../errors.dart';
import '../l10n.dart';
import '../screens/qr_login_dialog.dart' show QrPainter;
import '../voice.dart';
import 'call_stage.dart' show onPhone;
import 'qr_scanner.dart';

/// A verification under way, as the dialog needs it; a fake in tests.
abstract interface class VerificationFlow {
  /// Which request it is, when known: the same for every look at it.
  String? get flowId;
  Stream<VerificationStep> get steps;
  Future<void> accept();
  Future<void> confirm();
  Future<void> mismatch();

  /// Emoji in place of the QR code shown.
  Future<void> compareEmoji();

  /// The code the other side shows, as the camera read it.
  Future<void> scanQr(Uint8List code);
  Future<void> cancel();
}

class RustVerificationFlow implements VerificationFlow {
  RustVerificationFlow(this._inner);

  final SessionVerification _inner;

  @override
  String? get flowId => _inner.flowId();

  @override
  late final Stream<VerificationStep> steps = _inner.steps().asBroadcastStream();

  @override
  Future<void> accept() => _inner.accept();

  @override
  Future<void> confirm() => _inner.confirm();

  @override
  Future<void> mismatch() => _inner.mismatch();

  @override
  Future<void> compareEmoji() => _inner.compareEmoji();

  @override
  Future<void> scanQr(Uint8List code) => _inner.scanQr(code: code);

  @override
  Future<void> cancel() => _inner.cancel();
}

/// Verifying by comparing emoji, in a dialog: with another session of ours,
/// or someone else. [flow] is still being asked for when it's outgoing.
class EmojiVerificationDialog extends StatelessWidget {
  const EmojiVerificationDialog({
    super.key,
    required this.flow,
    this.other,
    this.person = false,
    this.trusted,
    this.canVouch,
  });

  final Future<VerificationFlow> flow;
  final String? other;
  final bool person;
  final Stream<bool>? trusted;
  final Future<bool>? canVouch;

  /// How long trust has to arrive after a match before it's explained.
  static const trustWait = EmojiVerificationView.trustWait;

  @override
  Widget build(BuildContext context) => EmojiVerificationView(
    flow: flow,
    other: other,
    person: person,
    trusted: trusted,
    canVouch: canVouch,
    onClose: () => Navigator.pop(context),
    frame: (context, body, actions) => AlertDialog(
      // A short screen, or the buttons stacked, scrolls rather than cuts off.
      scrollable: true,
      backgroundColor: context.colors.sidebar,
      title: Text(context.l.verifyByComparingEmoji),
      content: SizedBox(width: 440, child: body),
      actions: actions,
    ),
  );
}

/// Lays out a verification's [body] and its [actions].
typedef VerificationFrame = Widget Function(BuildContext context, Widget body, List<Widget> actions);

/// A verification by comparing emoji, from the request to done, in whatever
/// [frame] holds it: a dialog, or a card set to one side of the chat.
class EmojiVerificationView extends StatefulWidget {
  const EmojiVerificationView({
    super.key,
    required this.flow,
    required this.onClose,
    required this.frame,
    this.other,
    this.person = false,
    this.trusted,
    this.canVouch,
    this.onStep,
  });

  /// Takes it away; closing before it's over cancels it first.
  final VoidCallback onClose;
  final VerificationFrame frame;

  /// Each step as it comes, and whether it's over (an error ends it too).
  final void Function(VerificationStep? step, {required bool over})? onStep;

  final Future<VerificationFlow> flow;

  /// Who or what's on the other side, by name: a session we picked, or a
  /// person.
  final String? other;

  /// Verifying someone else, not a session of ours.
  final bool person;

  /// Whether this session is trusted, as it changes, when it's this one
  /// being verified: matching emoji only makes it so if the other session
  /// holds the account's keys to vouch for it.
  final Stream<bool>? trusted;

  /// When another of our sessions asks: whether this one can vouch for it,
  /// holding the account's keys. One that can't says so rather than
  /// matching emoji for nothing.
  final Future<bool>? canVouch;

  /// How long trust has to arrive after a match before it's explained.
  static const trustWait = Duration(seconds: 15);

  /// Whether this is a phone, which scans first when both sides could:
  /// it's the one that's easy to point. Tests say.
  static bool Function() scanFirstHere = () => onPhone;

  @override
  State<EmojiVerificationView> createState() => _EmojiVerificationViewState();
}

class _EmojiVerificationViewState extends State<EmojiVerificationView> {
  VerificationFlow? _flow;
  VerificationStep? _step;
  StreamSubscription<VerificationStep>? _sub;
  String? _error;
  bool _busy = false;

  /// The camera's up, reading the code they show.
  bool _scanning = false;

  /// It opened on the camera by itself, once: from then on it's as chosen.
  bool _scannedFirst = false;

  /// Why the last code read wasn't taken: scanning goes on, unless it
  /// stopped verifying, which then says this.
  String? _scanError;

  /// After a match: this session became trusted, or didn't in time; none
  /// while waiting.
  bool? _trusted;

  /// This session can vouch for the one asking; null until known.
  bool? _canVouch;
  StreamSubscription<bool>? _trust;
  Timer? _trustTimer;

  @override
  void initState() {
    super.initState();
    widget.canVouch?.then((can) {
      if (mounted) setState(() => _canVouch = can);
    }, onError: (Object e) => debugPrint('can vouch: $e'));
    widget.flow.then(
      (flow) {
        if (!mounted) {
          unawaited(flow.cancel().catchError((_) {}));
          return;
        }
        _flow = flow;
        _sub = flow.steps.listen((step) {
          setState(() {
            _step = step;
            if (_scansFirst(step)) _scanning = true;
          });
          if (step is VerificationStep_Done) _awaitTrust();
          _told();
        }, onError: (Object e) => _failed(errorText(e)));
      },
      onError: (Object e) {
        if (mounted) _failed(errorText(e));
      },
    );
  }

  /// Whether to open on the camera rather than both sides showing a code:
  /// when they can't scan ours, or both can and this is a phone.
  bool _scansFirst(VerificationStep step) {
    if (_scannedFirst || VoiceScope.read(context) == null) return false;
    final first = switch (step) {
      VerificationStep_ScanQr() => true,
      VerificationStep_ShowQr(:final canScan, :final theyScan) =>
        canScan && (!theyScan || EmojiVerificationView.scanFirstHere()),
      _ => false,
    };
    if (first) _scannedFirst = true;
    return first;
  }

  void _failed(String error) {
    setState(() => _error = error);
    _told();
  }

  void _told() => widget.onStep?.call(_step, over: _over);

  void _awaitTrust() {
    final trusted = widget.trusted;
    if (trusted == null || _trust != null) return;
    _trustTimer = Timer(EmojiVerificationView.trustWait, () {
      if (mounted && _trusted == null) setState(() => _trusted = false);
    });
    _trust = trusted.listen((t) {
      if (t && mounted) setState(() => _trusted = true);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _trust?.cancel();
    _trustTimer?.cancel();
    super.dispose();
  }

  bool get _over => _error != null || _step is VerificationStep_Done || _step is VerificationStep_Cancelled;

  Future<void> _do(Future<void> Function(VerificationFlow flow) action) async {
    final flow = _flow;
    if (flow == null) return;
    setState(() => _busy = true);
    try {
      await action(flow);
    } catch (e) {
      if (mounted) _failed(errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// A code the camera read: taken, or why not, and scanning goes on.
  Future<void> _scanned(Uint8List code) async {
    final flow = _flow;
    if (flow == null || _busy) return;
    setState(() => _busy = true);
    try {
      await flow.scanQr(code);
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _scanError = null;
      });
    } catch (e) {
      if (mounted) setState(() => _scanError = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Closing before it's over cancels it, so the other side knows.
  void _close() {
    if (!_over) unawaited(_flow?.cancel().catchError((_) {}));
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final person = widget.person;
    final other = widget.other ?? (person ? context.l.they : context.l.yourOtherSession);
    // The camera's, for scanning their code; not before signing in.
    final voice = VoiceScope.read(context);
    Widget text(String s) => Text(s, style: TextStyle(color: c.textMuted, height: 1.4));
    Widget waiting(String s) => Row(
      children: [
        const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        const SizedBox(width: 16),
        Expanded(child: text(s)),
      ],
    );
    final (Widget body, List<Widget> actions) = switch ((_error, _step)) {
      (final String error, _) => (
        Text(context.l.couldntVerify(errorText(error)), style: TextStyle(color: c.mention)),
        [FilledButton(onPressed: () => widget.onClose(), child: Text(context.l.close))],
      ),
      (_, null || VerificationStep_Waiting()) => (
        waiting(person ? context.l.waitingForToAcceptTheRequest(other) : context.l.openMiscordOrElementOnAnd(other)),
        [TextButton(onPressed: _close, child: Text(context.l.cancel))],
      ),
      (_, VerificationStep_Incoming()) when !person && _canVouch == false => (
        text(context.l.anotherOfYourSessionsAsksTo),
        [TextButton(onPressed: _busy ? null : () => _do((f) => f.cancel()), child: Text(context.l.decline))],
      ),
      (_, VerificationStep_Incoming()) => (
        text(person ? context.l.wantsToVerifyYouCompareThe(other) : context.l.anotherOfYourSessionsAsksTo2),
        [
          TextButton(onPressed: _busy ? null : () => _do((f) => f.cancel()), child: Text(context.l.decline)),
          FilledButton(onPressed: _busy ? null : () => _do((f) => f.accept()), child: Text(context.l.accept)),
        ],
      ),
      (_, VerificationStep_Ready()) => (
        waiting(context.l.gettingTheEmoji),
        [TextButton(onPressed: _close, child: Text(context.l.cancel))],
      ),
      (_, VerificationStep_ShowQr(canScan: true) || VerificationStep_ScanQr()) when _scanning && voice != null => (
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            text(context.l.pointYourCameraAtTheCode(other)),
            const SizedBox(height: 16),
            QrScanner(voice: voice, onCode: _scanned),
            if (_scanError case final error?) ...[
              const SizedBox(height: 12),
              Text(error, style: TextStyle(color: c.mention, height: 1.4)),
            ],
          ],
        ),
        [
          TextButton(
            onPressed: () => setState(() {
              _scanning = false;
              _scanError = null;
            }),
            child: Text(_step is VerificationStep_ShowQr ? context.l.showMyCodeInstead : context.l.back),
          ),
          TextButton(
            onPressed: _busy ? null : () => _do((f) => f.compareEmoji()),
            child: Text(context.l.compareEmojiInstead),
          ),
        ],
      ),
      (_, VerificationStep_ScanQr()) => (
        text(context.l.canShowACodeScanIt(other)),
        [
          TextButton(onPressed: _close, child: Text(context.l.cancel)),
          TextButton(
            onPressed: _busy ? null : () => _do((f) => f.compareEmoji()),
            child: Text(context.l.compareEmojiInstead),
          ),
          if (voice != null)
            FilledButton(onPressed: () => setState(() => _scanning = true), child: Text(context.l.scanTheirCode)),
        ],
      ),
      (_, VerificationStep_QrReciprocated()) => (
        waiting(context.l.codeScannedWaitingFor(other)),
        [TextButton(onPressed: _close, child: Text(context.l.cancel))],
      ),
      (_, VerificationStep_ShowQr(:final modules, :final width, :final canScan)) => (
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            text(person ? context.l.askToScanThisCode(other) : context.l.scanThisCodeWithYourPhone(other)),
            const SizedBox(height: 20),
            Center(
              child: Container(
                key: const ValueKey('verification qr'),
                color: Colors.white,
                padding: const EdgeInsets.all(12),
                child: SizedBox.square(
                  dimension: 220,
                  child: CustomPaint(
                    painter: QrPainter(modules: modules, width: width),
                  ),
                ),
              ),
            ),
          ],
        ),
        [
          TextButton(onPressed: _close, child: Text(context.l.cancel)),
          TextButton(
            onPressed: _busy ? null : () => _do((f) => f.compareEmoji()),
            child: Text(context.l.compareEmojiInstead),
          ),
          if (canScan && voice != null)
            FilledButton(onPressed: () => setState(() => _scanning = true), child: Text(context.l.scanTheirCode)),
        ],
      ),
      (_, VerificationStep_QrScanned()) => (
        text(context.l.theCodeWasScannedDoesSay(other)),
        [
          TextButton(
            onPressed: _busy ? null : () => _do((f) => f.mismatch()),
            child: Text(context.l.itDidnt, style: TextStyle(color: c.mention)),
          ),
          FilledButton(onPressed: _busy ? null : () => _do((f) => f.confirm()), child: Text(context.l.itWorked)),
        ],
      ),
      (_, VerificationStep_Emojis(:final field0)) => (
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            text(person ? context.l.checkThatSeesTheseEmojiIn(other) : context.l.checkThatShowsTheseEmojiIn(other)),
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 16,
              children: [for (final emoji in field0) _Emoji(emoji: emoji)],
            ),
          ],
        ),
        [
          TextButton(
            onPressed: _busy ? null : () => _do((f) => f.mismatch()),
            // The dialog's button theme outranks a style's colour.
            child: Text(context.l.theyDontMatch, style: TextStyle(color: c.mention)),
          ),
          FilledButton(onPressed: _busy ? null : () => _do((f) => f.confirm()), child: Text(context.l.theyMatch)),
        ],
      ),
      (_, VerificationStep_Confirmed()) => (
        waiting(context.l.waitingForToSayTheyMatch(other)),
        [TextButton(onPressed: _close, child: Text(context.l.cancel))],
      ),
      (_, VerificationStep_Done()) when widget.trusted != null && _trusted == null => (
        waiting(context.l.theyMatchWaitingForYourOther),
        [TextButton(onPressed: () => widget.onClose(), child: Text(context.l.close))],
      ),
      (_, VerificationStep_Done()) when _trusted == false => (
        text(context.l.theEmojiMatchedButThisSession),
        [FilledButton(onPressed: () => widget.onClose(), child: Text(context.l.close))],
      ),
      (_, VerificationStep_Done()) => (
        Row(
          children: [
            Icon(Icons.verified_user_rounded, color: c.online, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                person
                    ? context.l.isVerifiedTheirSessionsAreTrusted(other)
                    : context.l.verifiedYourSessionsTrustEachOther,
                style: TextStyle(color: c.text, height: 1.4),
              ),
            ),
          ],
        ),
        [FilledButton(onPressed: () => widget.onClose(), child: Text(context.l.done))],
      ),
      (_, VerificationStep_Cancelled()) when _scanError != null => (
        Text(context.l.couldntVerify(_scanError!), style: TextStyle(color: c.mention)),
        [FilledButton(onPressed: () => widget.onClose(), child: Text(context.l.close))],
      ),
      (_, VerificationStep_Cancelled(:final field0)) => (
        text(field0.isEmpty ? context.l.verificationStoppedCancelled : context.l.verificationStoppedBecause(field0)),
        [FilledButton(onPressed: () => widget.onClose(), child: Text(context.l.close))],
      ),
    };
    return widget.frame(context, body, actions);
  }
}

class _Emoji extends StatelessWidget {
  const _Emoji({required this.emoji});

  final VerificationEmoji emoji;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 88,
      child: Column(
        children: [
          Text(emoji.symbol, style: const TextStyle(fontSize: 40)),
          const SizedBox(height: 4),
          Text(
            emoji.name,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.colors.textMuted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
