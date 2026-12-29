import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../clock.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../widgets/close_settings.dart';
import '../timeline/threads.dart' show ago;
import '../widgets/emoji_verification.dart';
import '../widgets/link_device_dialog.dart';
import '../errors.dart';
import '../l10n.dart';

/// Sessions not seen for this long are marked inactive, as in Element.
const inactiveAfter = Duration(days: 90);

/// How long since [device] was last seen, if the homeserver says.
Duration? _away(DeviceInfo device) {
  final seen = device.lastSeenTs;
  return seen == null ? null : clock().difference(DateTime.fromMillisecondsSinceEpoch(seen.toInt()));
}

/// Another session, not seen for [inactiveAfter].
bool isInactive(DeviceInfo device) => !device.current && (_away(device) ?? Duration.zero) > inactiveAfter;

Future<bool> _openExternally(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);

/// The account's signed-in sessions: this one, then the others, with
/// renaming and signing out.
class SessionsScreen extends StatefulWidget {
  const SessionsScreen({super.key, required this.client, this.onVerify, this.openUrl = _openExternally});

  final MiscordClient client;

  /// Verifies this session, when it isn't yet.
  final VoidCallback? onVerify;

  /// Opens the account's page in the browser.
  final Future<bool> Function(Uri) openUrl;

  @override
  State<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends State<SessionsScreen> with WidgetsBindingObserver {
  /// The sessions listed last, per account, shown at once while they're
  /// asked for again.
  static final _lastSeen = <String, List<DeviceInfo>>{};

  late List<DeviceInfo>? _devices = _lastSeen[widget.client.userId() ?? ''];
  String? _error;
  String? _accountPage;

  /// Waiting to come back from the account page, to see what changed there.
  bool _awayOnAccountPage = false;

  /// The account signed in through its server's page, so it can link a
  /// new device by QR code.
  late final bool _canLink = () {
    try {
      return widget.client.canLinkDevices();
    } catch (_) {
      return false;
    }
  }();

  Future<void> _linkDevice() async {
    final linked = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => LinkDeviceDialog(start: widget.client.linkDevice),
    );
    if (linked == true) await _load();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    widget.client.accountPage(page: AccountPage.sessions).then((url) {
      if (mounted) setState(() => _accountPage = url);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awayOnAccountPage) {
      _awayOnAccountPage = false;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final devices = await widget.client.devices();
      _lastSeen[widget.client.userId() ?? ''] = devices;
      if (!mounted) return;
      setState(() {
        _devices = devices;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _openAccountPage(String url) async {
    _awayOnAccountPage = true;
    if (!await widget.openUrl(Uri.parse(url))) {
      _awayOnAccountPage = false;
      _say(words.couldntOpenYourAccountPage(url));
    }
  }

  /// Compares emoji with [device], then shows it verified.
  Future<void> _verify(DeviceInfo device) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EmojiVerificationDialog(
        flow: widget.client.verifySession(deviceId: device.deviceId).then(RustVerificationFlow.new),
        other: deviceLabel(device),
      ),
    );
    if (mounted) unawaited(_load());
  }

  /// Turns [device]'s notifications on or off.
  Future<void> _setNotifications(DeviceInfo device, bool on) async {
    try {
      await widget.client.setDeviceNotifications(deviceId: device.deviceId, enabled: on);
      await _load();
    } catch (e) {
      _say(words.couldntChangeItsNotifications(errorText(e)));
    }
  }

  Future<void> _rename(DeviceInfo device) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameSessionDialog(current: deviceLabel(device)),
    );
    if (name == null || name.trim().isEmpty || name.trim() == device.displayName) return;
    try {
      await widget.client.renameDevice(deviceId: device.deviceId, name: name);
      await _load();
    } catch (e) {
      _say(words.couldntRenameIt(errorText(e)));
    }
  }

  Future<void> _signOut(List<DeviceInfo> devices, {bool inactive = false}) async {
    final one = devices.length == 1;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          one
              ? context.l.signOut2(deviceLabel(devices.single))
              : 'Sign out ${devices.length}${inactive ? ' inactive' : ''} sessions?',
        ),
        content: Text(
          inactive && !one
              ? context.l.noneOfThemHasBeenUsed(inactiveAfter.inDays)
              : one
              ? context.l.itWillNeedToSignIn
              : context.l.eachOfThemWillNeedTo,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.l.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.colors.mention),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l.signOut),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final ids = [for (final d in devices) d.deviceId];
    try {
      var result = await widget.client.signOutDevices(deviceIds: ids);
      if (result is SignOut_NeedsPassword && mounted) {
        result =
            await showDialog<SignOut>(
              context: context,
              builder: (_) => PasswordDialog(
                attempt: (password) => widget.client.signOutDevices(deviceIds: ids, password: password),
              ),
            ) ??
            result;
      }
      if (!mounted) return;
      switch (result) {
        case SignOut_Done():
          _say(one ? context.l.signedOut(deviceLabel(devices.single)) : context.l.signedOutSessions(devices.length));
          await _load();
        case SignOut_AccountPage(field0: final url):
          _say(context.l.finishSigningOutOnYourAccount);
          await _openAccountPage(url);
        case SignOut_NeedsPassword() || SignOut_WrongPassword():
          break;
      }
    } catch (e) {
      _say(words.couldntSignOut(errorText(e)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final devices = _devices;
    final current = devices?.where((d) => d.current).firstOrNull;
    final others = devices?.where((d) => !d.current).toList() ?? const [];
    final inactive = others.where(isInactive).toList();
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(
        backgroundColor: c.sidebar,
        foregroundColor: c.text,
        title: Text(context.l.sessions),
        actions: const [CloseSettingsButton()],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
              children: [
                Text(context.l.everywhereYourAccountIsSignedIn, style: TextStyle(color: c.textMuted, height: 1.4)),
                const SizedBox(height: 20),
                if (devices == null && _error == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (_error case final error?)
                  Text(context.l.couldntLoadYourSessions(errorText(error)), style: TextStyle(color: c.mention)),
                if (current != null) ...[
                  _heading(context, context.l.thisSession),
                  _SessionTile(
                    device: current,
                    onRename: () => _rename(current),
                    onVerify: current.verified == true ? null : widget.onVerify,
                    onNotifications: (on) => _setNotifications(current, on),
                  ),
                  const SizedBox(height: 24),
                ],
                if (devices != null) ...[
                  _heading(context, context.l.otherSessions(others.length)),
                  if (others.isEmpty)
                    Text(context.l.youreNotSignedInAnywhereElse, style: TextStyle(color: c.textMuted)),
                  for (final device in others)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _SessionTile(
                        device: device,
                        onRename: () => _rename(device),
                        onSignOut: () => _signOut([device]),
                        onNotifications: (on) => _setNotifications(device, on),
                        // Only a verified session can vouch for another.
                        onVerify: device.verified == false && current?.verified == true ? () => _verify(device) : null,
                        verifyLabel: context.l.verify,
                      ),
                    ),
                  Wrap(
                    spacing: 8,
                    children: [
                      // When they're all inactive, that's all the others.
                      if (inactive.isNotEmpty && inactive.length < others.length)
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: c.mention),
                          onPressed: () => _signOut(inactive, inactive: true),
                          icon: const Icon(Icons.bedtime_outlined),
                          label: Text(
                            inactive.length == 1
                                ? context.l.signOutOfTheInactiveSession
                                : context.l.signOutOfInactiveSessions(inactive.length),
                          ),
                        ),
                      if (others.length > 1)
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: c.mention),
                          onPressed: () => _signOut(others),
                          icon: const Icon(Icons.logout_rounded),
                          label: Text(context.l.signOutOfAllOtherSessions),
                        ),
                    ],
                  ),
                ],
                ...[
                  const SizedBox(height: 24),
                  ListTile(
                    key: const ValueKey('link a new device'),
                    enabled: _canLink,
                    tileColor: c.sidebar,
                    shape: context.shapes.surface(),
                    leading: Icon(Icons.qr_code_2_rounded, color: c.textMuted),
                    title: Text(
                      context.l.linkANewDevice,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                    ),
                    // Where it can't, it says why rather than not being there.
                    subtitle: Text(
                      _canLink ? context.l.signInOnAPhoneOr : context.l.linkNeedsBrowserSignIn,
                      style: TextStyle(color: c.textMuted),
                    ),
                    onTap: _canLink ? _linkDevice : null,
                  ),
                ],
                if (_accountPage case final url?) ...[
                  const SizedBox(height: 24),
                  ListTile(
                    tileColor: c.sidebar,
                    shape: context.shapes.surface(),
                    leading: Icon(Icons.open_in_new_rounded, color: c.textMuted),
                    title: Text(
                      context.l.sessionsOnYourAccountPage,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(context.l.yourHomeserverSignsSessionsOutThere, style: TextStyle(color: c.textMuted)),
                    onTap: () => _openAccountPage(url),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(color: context.colors.textFaint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
    ),
  );
}

/// What to call a session: its name, or its ID when it has none.
String deviceLabel(DeviceInfo device) => device.displayName ?? device.deviceId;

/// The app behind a session and the system it runs on, as it says:
/// "Miscord 0.11.0 on Linux"; null when it doesn't.
String? deviceApp(DeviceInfo device) {
  final app = [?device.appName, ?device.appVersion].join(' ');
  if (app.isEmpty) return null;
  return device.os == null ? app : '$app on ${device.os}';
}

/// A guess at what kind of device a session is, from what it says it runs
/// on, whether it's woken by push, or its name.
IconData deviceIcon(DeviceInfo device) {
  final name = '${device.displayName ?? ''} ${device.os ?? ''} ${device.appName ?? ''}'.toLowerCase();
  if (device.pushed) return Icons.smartphone_rounded;
  if (name.contains('android') || name.contains('ios') || name.contains('iphone') || name.contains('mobile')) {
    return Icons.smartphone_rounded;
  }
  if (name.contains('web') ||
      name.contains('firefox') ||
      name.contains('chrome') ||
      name.contains('safari') ||
      name.contains('browser')) {
    return Icons.language_rounded;
  }
  return Icons.computer_rounded;
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({
    required this.device,
    required this.onRename,
    this.onSignOut,
    this.onVerify,
    this.verifyLabel,
    this.onNotifications,
  });

  final String? verifyLabel;

  /// Turns its notifications on or off.
  final ValueChanged<bool>? onNotifications;

  final DeviceInfo device;
  final VoidCallback onRename;
  final VoidCallback? onSignOut;
  final VoidCallback? onVerify;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final seen = device.lastSeenTs;
    final away = _away(device);
    final inactive = isInactive(device);
    final (badge, badgeColor, badgeIcon) = switch (device.verified) {
      true => ('Verified', c.online, Icons.verified_user_rounded),
      false => (context.l.notVerified, c.warning, Icons.gpp_maybe_rounded),
      null => (context.l.noEncryption, c.textFaint, Icons.no_encryption_outlined),
    };
    final details = [
      if (device.current)
        context.l.activeNow
      else if (inactive)
        context.l.inactiveForMonths(away!.inDays ~/ 30)
      else if (seen != null)
        context.l.lastActive(ago(context, seen)),
      ?device.lastSeenIp,
      // Named after its ID already when it has no name.
      if (device.displayName != null) device.deviceId,
    ].join(' · ');
    return Container(
      decoration: ShapeDecoration(color: c.sidebar, shape: context.shapes.surface(10)),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          Icon(inactive ? Icons.bedtime_outlined : deviceIcon(device), color: c.textMuted, size: 32),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  deviceLabel(device),
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                ),
                if (deviceApp(device) case final app?) Text(app, style: TextStyle(color: c.textMuted, fontSize: 13)),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(badgeIcon, size: 14, color: badgeColor),
                    const SizedBox(width: 4),
                    Text(
                      badge,
                      style: TextStyle(color: badgeColor, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(details, style: TextStyle(color: c.textMuted, fontSize: 12)),
                if (onNotifications case final onNotifications?)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        Icon(
                          device.notifications ? Icons.notifications_none_rounded : Icons.notifications_off_outlined,
                          size: 16,
                          color: c.textMuted,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            device.pushed ? context.l.pushNotifications : context.l.notifications,
                            style: TextStyle(color: c.textMuted, fontSize: 12),
                          ),
                        ),
                        Transform.scale(
                          scale: 0.8,
                          child: Switch(
                            value: device.notifications,
                            onChanged: onNotifications,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (onVerify case final verify?)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OutlinedButton(onPressed: verify, child: Text(verifyLabel ?? context.l.verifyThisSession)),
                  ),
              ],
            ),
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: context.l.sessionOptions,
            icon: Icon(Icons.more_vert_rounded, color: c.textMuted),
            color: c.panel,
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              PopupMenuItem(value: onRename, child: Text(context.l.rename2)),
              if (onSignOut case final signOut?)
                PopupMenuItem(
                  value: signOut,
                  child: Text(context.l.signOut, style: TextStyle(color: c.mention)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RenameSessionDialog extends StatefulWidget {
  const _RenameSessionDialog({required this.current});

  final String current;

  @override
  State<_RenameSessionDialog> createState() => _RenameSessionDialogState();
}

class _RenameSessionDialogState extends State<_RenameSessionDialog> {
  late final _name = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.l.renameSession),
    content: TextField(
      controller: _name,
      autofocus: true,
      maxLength: 100,
      decoration: InputDecoration(helperText: context.l.everyoneCheckingYourKeysCanSee),
      onSubmitted: (name) => Navigator.pop(context, name),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
      FilledButton(onPressed: () => Navigator.pop(context, _name.text), child: Text(context.l.save)),
    ],
  );
}

/// Asks for the account's password, to sign sessions out or for [action],
/// and tries it; a wrong one keeps the dialog open.
class PasswordDialog extends StatefulWidget {
  const PasswordDialog({super.key, required this.attempt, this.prompt, this.action, this.danger = false});

  final Future<SignOut> Function(String password) attempt;
  final String? prompt;
  final String? action;

  /// The button's red, for what can't be undone.
  final bool danger;

  @override
  State<PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<PasswordDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_password.text.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.attempt(_password.text);
      if (!mounted) return;
      if (result is SignOut_WrongPassword) {
        setState(() {
          _busy = false;
          _error = context.l.thatPasswordIsntRight;
        });
      } else {
        Navigator.pop(context, result);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.l.confirmItsYou),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.prompt ?? context.l.enterYourAccountPasswordToSign),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          autofocus: true,
          obscureText: true,
          enabled: !_busy,
          decoration: InputDecoration(labelText: context.l.password, errorText: _error),
          onSubmitted: (_) => _submit(),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(context.l.cancel)),
      FilledButton(
        style: widget.danger ? FilledButton.styleFrom(backgroundColor: context.colors.mention) : null,
        onPressed: _busy ? null : _submit,
        child: Text(widget.action ?? context.l.signOut),
      ),
    ],
  );
}
