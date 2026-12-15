/// Settings → Proxy, and the same before signing in: off, Tor on this
/// device, or a SOCKS5 or HTTP proxy, tried before it's saved.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../proxy.dart';
import '../theme.dart';
import '../l10n.dart';

/// The server in a Matrix ID, which Test asks.
String serverNameOf(String userId) {
  final colon = userId.indexOf(':');
  return colon < 0 ? 'matrix.org' : userId.substring(colon + 1);
}

class ProxySection extends StatefulWidget {
  const ProxySection({
    super.key,
    required this.server,
    this.appliesNow = false,
    this.load = ProxySettings.load,
    this.save = _save,
    this.check = checkProxy,
    this.inUse,
  });

  /// Asked through it by Test: the homeserver, or the one being signed in to.
  final String server;

  /// Before signing in: saved is put in place at once. Otherwise it waits
  /// for a restart, as the session's connection was made through the old.
  final bool appliesNow;

  final Future<ProxySettings> Function() load;
  final Future<void> Function(ProxySettings settings, {required bool now}) save;
  final Future<Duration> Function(ProxySettings settings, String server) check;

  /// The one in use; [proxyInUse] when not given.
  final ProxySettings? inUse;

  static Future<void> _save(ProxySettings settings, {required bool now}) async {
    await settings.save();
    if (now) await useProxy(settings);
  }

  @override
  State<ProxySection> createState() => _ProxySectionState();
}

class _ProxySectionState extends State<ProxySection> {
  ProxySettings? _saved;
  ProxySettings _settings = const ProxySettings();
  final _host = TextEditingController();
  final _port = TextEditingController();
  final _torPort = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  ({bool ok, String text})? _status;

  @override
  void initState() {
    super.initState();
    widget.load().then((s) {
      if (!mounted) return;
      _host.text = s.host;
      _port.text = s.port?.toString() ?? '';
      _torPort.text = '${s.torPort}';
      _user.text = s.user;
      _password.text = s.password;
      setState(() => _saved = _settings = s);
    });
  }

  @override
  void dispose() {
    for (final c in [_host, _port, _torPort, _user, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  void _change(ProxySettings settings) => setState(() {
    _settings = settings;
    _status = null;
  });

  Future<void> _test() async {
    final problem = _settings.problem;
    if (problem != null || !_settings.on) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final took = await widget.check(_settings, widget.server);
      final text = 'Reached ${widget.server} through it in ${took.inMilliseconds} ms.';
      if (mounted) setState(() => _status = (ok: true, text: text));
    } catch (e) {
      final text = 'Couldn\'t reach ${widget.server} through it: ${errorText(e)}';
      if (mounted) setState(() => _status = (ok: false, text: text));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_settings.problem != null) return;
    setState(() => _busy = true);
    try {
      await widget.save(_settings, now: widget.appliesNow);
      if (!mounted) return;
      final restart = !widget.appliesNow && _settings != (widget.inUse ?? proxyInUse);
      setState(() {
        _saved = _settings;
        _status = (
          ok: true,
          text: restart
              ? 'Saved. Restart Miscord to use it: the connection to your homeserver was made without it.'
              : 'Saved.',
        );
      });
    } catch (e) {
      if (mounted) setState(() => _status = (ok: false, text: context.l.couldntSaveIt(errorText(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (_saved == null) return const Center(child: CircularProgressIndicator());
    final s = _settings;
    Text title(String text) => Text(
      text,
      style: TextStyle(color: c.text, fontSize: 15, fontWeight: FontWeight.w600),
    );
    Text detail(String text) => Text(text, style: TextStyle(color: c.textMuted, fontSize: 13));
    Widget field(
      TextEditingController controller,
      String label,
      ValueChanged<String> onChanged, {
      Key? key,
      bool number = false,
      bool secret = false,
      String? hint,
    }) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: TextField(
        key: key,
        controller: controller,
        enabled: !_busy,
        autocorrect: false,
        obscureText: secret,
        keyboardType: number ? TextInputType.number : TextInputType.url,
        inputFormatters: number ? [FilteringTextInputFormatter.digitsOnly] : null,
        decoration: InputDecoration(labelText: label, hintText: hint),
        onChanged: onChanged,
      ),
    );
    final problem = s.problem;
    final problemShown = problem != null && (s.mode == ProxyMode.tor ? _torPort.text : _host.text).isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        detail(
          'Everything Miscord sends can go through a proxy: for networks that block Matrix, or to use Tor. '
          'Your homeserver then sees the proxy\'s address instead of yours.',
        ),
        const SizedBox(height: 8),
        RadioGroup<ProxyMode>(
          groupValue: s.mode,
          onChanged: (m) {
            if (!_busy && m != null) _change(s.copyWith(mode: m));
          },
          child: Column(
            children: [
              RadioListTile<ProxyMode>(
                key: const ValueKey('proxy-off'),
                contentPadding: EdgeInsets.zero,
                value: ProxyMode.off,
                title: title('Off'),
                subtitle: detail('Connect directly.'),
              ),
              RadioListTile<ProxyMode>(
                key: const ValueKey('proxy-tor'),
                contentPadding: EdgeInsets.zero,
                value: ProxyMode.tor,
                title: title('Tor'),
                subtitle: detail(
                  'Through Tor running on this device: the Tor service, or Orbot on Android. Tor Browser\'s '
                  'port is 9150.',
                ),
              ),
              RadioListTile<ProxyMode>(
                key: const ValueKey('proxy-other'),
                contentPadding: EdgeInsets.zero,
                value: ProxyMode.other,
                title: title('Another proxy'),
                subtitle: detail('A SOCKS5 or HTTP proxy.'),
              ),
            ],
          ),
        ),
        if (s.mode == ProxyMode.tor)
          field(
            _torPort,
            'Tor\'s port',
            (v) => _change(s.copyWith(torPort: int.tryParse(v) ?? 0)),
            key: const ValueKey('tor-port'),
            number: true,
          ),
        if (s.mode == ProxyMode.other) ...[
          const SizedBox(height: 6),
          SegmentedButton<ProxyKind>(
            segments: [
              ButtonSegment(value: ProxyKind.socks5, label: Text('SOCKS5')),
              ButtonSegment(value: ProxyKind.http, label: Text('HTTP')),
            ],
            selected: {s.kind},
            onSelectionChanged: _busy ? null : (k) => _change(s.copyWith(kind: k.first)),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: field(
                  _host,
                  'Address',
                  (v) => _change(s.copyWith(host: v)),
                  key: const ValueKey('proxy-host'),
                  hint: 'proxy.example.org',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: field(
                  _port,
                  'Port',
                  (v) => _change(s.copyWith(port: () => int.tryParse(v))),
                  key: const ValueKey('proxy-port'),
                  number: true,
                ),
              ),
            ],
          ),
          field(_user, 'Username (if it asks for one)', (v) => _change(s.copyWith(user: v))),
          field(_password, 'Password', (v) => _change(s.copyWith(password: v)), secret: true),
        ],
        if (s.on) ...[
          const SizedBox(height: 10),
          SwitchListTile(
            key: const ValueKey('calls-direct'),
            contentPadding: EdgeInsets.zero,
            value: s.callsDirect,
            onChanged: _busy ? null : (on) => _change(s.copyWith(callsDirect: on)),
            title: title('Let calls connect directly'),
            subtitle: detail(
              'Calls can\'t go through a proxy. Off, they don\'t connect while it\'s on; on, the call server '
              'sees your device\'s address.',
            ),
          ),
          detail(
            'While it\'s on, the sites\' own players don\'t play in messages (play opens the site), and pages '
            'that open in your browser, such as signing in, go the browser\'s own way.',
          ),
        ],
        if (problemShown) ...[
          const SizedBox(height: 10),
          Text(problem, style: TextStyle(color: c.mention, fontSize: 13)),
        ],
        if (_status case final status?) ...[
          const SizedBox(height: 10),
          Text(
            status.text,
            key: const ValueKey('proxy-status'),
            style: TextStyle(color: status.ok ? c.online : c.mention, fontSize: 13),
          ),
        ],
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            if (s.on) OutlinedButton(onPressed: _busy || problem != null ? null : _test, child: Text(context.l.test)),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: _busy || problem != null || s == _saved ? null : _save,
              child: _busy
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(context.l.save),
            ),
          ],
        ),
      ],
    );
  }
}
