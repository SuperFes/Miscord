import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../downloads.dart';
import '../errors.dart';
import '../jobs.dart';
import '../rust/api/account_export.dart';
import '../rust/api/client.dart';
import '../share_origin.dart';
import '../theme.dart';
import 'archive_reader.dart';
import 'linked_accounts.dart' show IdentityKeys;

/// Unlocks an export: the bridge's, or a test's stand-in.
typedef OpenExport = Future<AccountExport> Function(String path, String passphrase);

Future<AccountExport> _openExport(String path, String passphrase) =>
    openAccountExport(path: path, passphrase: passphrase);

/// Puts `file` where the person wants it, as `name`: the Save dialog on a
/// computer, Downloads (asking where) on Android, the share sheet on iOS.
/// Where it went, or null when cancelled.
Future<String?> placeFile(BuildContext context, String file, String name) async {
  if (Platform.isAndroid) return placeDownload(place: DownloadPlace.ask, file: file, name: name);
  if (Platform.isIOS) {
    final origin = shareOrigin(context);
    final result = await SharePlus.instance.share(
      ShareParams(files: [XFile(file)], fileNameOverrides: [name], sharePositionOrigin: origin),
    );
    return result.status == ShareResultStatus.dismissed ? null : name;
  }
  final target = (await getSaveLocation(suggestedName: name))?.path;
  if (target == null) return null;
  await File(file).copy(target);
  return target;
}

Future<File> _tempFile(String name) async {
  Directory dir;
  try {
    dir = await getTemporaryDirectory();
  } catch (_) {
    dir = Directory.systemTemp;
  }
  return File('${dir.path}${Platform.pathSeparator}$name');
}

String _today() {
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${now.year}-${two(now.month)}-${two(now.day)}';
}

/// Taking your data to another account: downloading it as one file locked
/// with a passphrase, and bringing such a file in.
class AccountDataSection extends StatefulWidget {
  const AccountDataSection({
    super.key,
    required this.client,
    this.open = _openExport,
    this.pickFile,
    this.save,
    this.newProgress = ExportProgress.new,
    this.keys,
  });

  /// Where this device's linking key is kept; the keychain by default.
  final IdentityKeys? keys;

  final MiscordClient client;
  final OpenExport open;

  /// What shows how far an export has got: the bridge's, or a test's.
  final ExportProgress Function() newProgress;

  /// Picks an export to bring in; the system's file picker by default.
  final Future<String?> Function()? pickFile;

  /// Puts a finished export where the person wants it, as `name`: where it
  /// went, or null when cancelled. The system's Save dialog by default.
  final Future<String?> Function(String file, String name)? save;

  @override
  State<AccountDataSection> createState() => _AccountDataSectionState();
}

/// A finished export, waiting to be put where it's wanted.
typedef ExportFile = ({String path, String name, ExportSummary summary});

/// The account's export, carrying on when Settings is left: its file is
/// kept until it's saved, from here on coming back.
final accountExport = Job<ExportProgress, ExportFile>();

class _AccountDataSectionState extends State<AccountDataSection> {
  final _passphrase = TextEditingController();
  final _again = TextEditingController();
  bool _keys = true;
  bool get _busy => accountExport.running;
  String? _done;
  String? _ownError;
  String? get _error =>
      _ownError ??
      switch (accountExport.error) {
        final e? => errorText(e),
        null => null,
      };
  set _error(String? e) => _ownError = e;

  /// The conversations whose messages can go in, and those picked: direct
  /// messages all at once, channels one by one.
  late final List<HistoryChoice> _choices = () {
    try {
      return widget.client.historyChoices();
    } catch (_) {
      return <HistoryChoice>[];
    }
  }();
  bool _dms = true;
  final Set<String> _channels = {};
  ExportProgress? get _progress => accountExport.progress;

  @override
  void initState() {
    super.initState();
    accountExport.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    accountExport.removeListener(_changed);
    _passphrase.dispose();
    _again.dispose();
    super.dispose();
  }

  List<String> get _history => [
    for (final c in _choices)
      if (c.direct ? _dms : _channels.contains(c.roomId)) c.roomId,
  ];

  Future<void> _pickChannels() async {
    final picked = await showDialog<Set<String>>(
      context: context,
      builder: (_) => _ChannelPicker(choices: _choices.where((c) => !c.direct).toList(), picked: _channels),
    );
    if (picked != null && mounted) {
      setState(
        () => _channels
          ..clear()
          ..addAll(picked),
      );
    }
  }

  String? get _problem {
    final p = _passphrase.text;
    if (p.isEmpty) return null;
    if (p.length < 8) return 'At least 8 characters';
    if (_again.text.isNotEmpty && _again.text != p) return 'The two don\'t match';
    return null;
  }

  bool get _ready => _passphrase.text.length >= 8 && _again.text == _passphrase.text && !_busy;

  Future<String?> _place(BuildContext context, String file, String name) async {
    if (widget.save case final save?) return save(file, name);
    return placeFile(context, file, name);
  }

  Future<void> _export() async {
    setState(() {
      _done = null;
      _error = null;
    });
    accountExport.clear();
    final name = 'miscord-export-${_today()}.miscord';
    final (client, keys, passphrase, withKeys, history) = (
      widget.client,
      widget.keys,
      _passphrase.text,
      _keys,
      _history,
    );
    final file = await accountExport.run(progress: widget.newProgress(), () async {
      final temp = await _tempFile(name);
      try {
        String? identityKey;
        try {
          identityKey = await (keys ?? IdentityKeys.device).read();
        } catch (_) {}
        final summary = await client.exportAccount(
          identityKey: identityKey,
          path: temp.path,
          passphrase: passphrase,
          keys: withKeys,
          history: history,
          progress: accountExport.progress!,
        );
        return (path: temp.path, name: name, summary: summary);
      } catch (_) {
        _forget(temp.path);
        rethrow;
      }
    });
    if (file == null) return;
    if (!mounted) {
      tellApp('Your account export is ready. Save it from Settings → Account data.');
      return;
    }
    await _save(file);
  }

  /// Puts [file] where it's wanted; until then it's kept, to save later.
  Future<void> _save(ExportFile file) async {
    final summary = file.summary;
    try {
      final where = await _place(context, file.path, file.name);
      if (where == null || !mounted) return;
      _forget(file.path);
      accountExport.clear();
      final parts = [
        _count(summary.servers, 'server'),
        _count(summary.rooms, 'room'),
        _count(summary.direct, 'direct message'),
      ].where((p) => p.isNotEmpty);
      setState(() {
        final extras = [
          if (summary.conversations > 0)
            'the messages of ${_count(summary.conversations, 'conversation')} (${_number(summary.messages)})',
          if (summary.keys) 'your message keys',
        ];
        final list = [parts.join(', '), ...extras];
        final said = list.length == 1 ? list.single : '${list.take(list.length - 1).join(', ')}, and ${list.last}';
        _done =
            'Saved to $where: your profile, ${summary.settings} settings, $said. Keep the passphrase: the file '
            'can\'t be opened without it.';
        _passphrase.clear();
        _again.clear();
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  static void _forget(String path) {
    try {
      final file = File(path);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }

  /// What the export is doing, while it runs.
  String get _status {
    final p = _progress;
    if (p == null || p.conversation == 0) return 'Getting it ready…';
    return 'Saving messages: conversation ${p.conversation} of ${p.conversations}, '
        '${_number(p.messages.toInt())} so far';
  }

  Future<void> _bringIn() async {
    setState(() => _error = null);
    final String? path;
    if (widget.pickFile case final pick?) {
      path = await pick();
    } else {
      path = (await openFile())?.path;
    }
    if (path == null || !mounted) return;
    final unlocked = await showDialog<(AccountExport, String)>(
      context: context,
      builder: (_) => _UnlockDialog(path: path!, open: widget.open),
    );
    if (unlocked == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ImportScreen(
          client: widget.client,
          export: unlocked.$1,
          passphrase: unlocked.$2,
          save: widget.save,
          keys: widget.keys,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final muted = TextStyle(color: c.textMuted, height: 1.4);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'Download your data'),
        Text(
          'One file with your profile, your settings, the servers, rooms and direct messages you\'re in, the '
          'keys to your encrypted messages, and the messages themselves if you like. Bring it into another '
          'account, on any Matrix server, to pick up where you left off.',
          style: muted,
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          key: const ValueKey('export-keys'),
          contentPadding: EdgeInsets.zero,
          title: Text('Include message keys', style: TextStyle(color: c.text)),
          subtitle: Text('So the other account can read your encrypted history', style: TextStyle(color: c.textMuted)),
          value: _keys,
          onChanged: _busy ? null : (on) => setState(() => _keys = on),
        ),
        SwitchListTile(
          key: const ValueKey('export-history-dms'),
          contentPadding: EdgeInsets.zero,
          title: Text('Keep your direct messages', style: TextStyle(color: c.text)),
          subtitle: Text(
            'Every message of ${_count(_choices.where((c) => c.direct).length, 'conversation').ifEmpty('your conversations')}, '
            'to read later in Miscord or as a web page',
            style: TextStyle(color: c.textMuted),
          ),
          value: _dms,
          onChanged: _busy ? null : (on) => setState(() => _dms = on),
        ),
        if (_choices.any((c) => !c.direct))
          ListTile(
            key: const ValueKey('export-history-channels'),
            contentPadding: EdgeInsets.zero,
            title: Text('Keep channels\' messages too', style: TextStyle(color: c.text)),
            subtitle: Text(
              _channels.isEmpty ? 'None picked' : '${_count(_channels.length, 'channel')} picked',
              style: TextStyle(color: c.textMuted),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            enabled: !_busy,
            onTap: _pickChannels,
          ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('export-passphrase'),
          controller: _passphrase,
          obscureText: true,
          enabled: !_busy,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Passphrase to lock it with'),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('export-again'),
          controller: _again,
          obscureText: true,
          enabled: !_busy,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: 'The passphrase again', errorText: _problem),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const ValueKey('export-download'),
            onPressed: _ready ? _export : null,
            icon: _busy
                ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.download_rounded, size: 18),
            label: Text(_busy ? 'Getting it ready…' : 'Download'),
          ),
        ),
        if (_busy && _history.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            _status,
            key: const ValueKey('export-status'),
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
        ],
        if (accountExport.result case final file? when !_busy) ...[
          const SizedBox(height: 12),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              Text('Your export is ready.', style: TextStyle(color: c.text)),
              FilledButton.icon(
                key: const ValueKey('export-save'),
                onPressed: () => _save(file),
                icon: const Icon(Icons.save_alt_rounded, size: 18),
                label: const Text('Save it'),
              ),
            ],
          ),
        ],
        if (_done case final done?) ...[
          const SizedBox(height: 12),
          Text(
            done,
            key: const ValueKey('export-done'),
            style: TextStyle(color: c.text, height: 1.4),
          ),
        ],
        const SizedBox(height: 32),
        _heading(context, 'Bring in your data'),
        Text(
          'From a file downloaded from another account. Your profile and settings come over, Miscord joins the '
          'servers and rooms it can by itself, and tells you who to ask about the rest.',
          style: muted,
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const ValueKey('import-choose'),
            onPressed: _busy ? null : _bringIn,
            icon: const Icon(Icons.upload_file_rounded, size: 18),
            label: const Text('Choose a file…'),
          ),
        ),
        if (_error case final error?) ...[const SizedBox(height: 12), Text(error, style: TextStyle(color: c.mention))],
      ],
    );
  }
}

String _count(int n, String what) => switch (n) {
  0 => '',
  1 => '1 $what',
  _ => '${_number(n)} ${what}s',
};

/// 12,345.
String _number(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// Picking the channels whose messages go in an export, by server.
class _ChannelPicker extends StatefulWidget {
  const _ChannelPicker({required this.choices, required this.picked});

  final List<HistoryChoice> choices;
  final Set<String> picked;

  @override
  State<_ChannelPicker> createState() => _ChannelPickerState();
}

class _ChannelPickerState extends State<_ChannelPicker> {
  late final Set<String> _picked = {...widget.picked};

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final rows = <Widget>[];
    String? group;
    for (final choice in widget.choices) {
      final server = choice.server ?? 'Other rooms';
      if (server != group) {
        group = server;
        rows.add(Padding(padding: const EdgeInsets.only(top: 12), child: _heading(context, server)));
      }
      rows.add(
        CheckboxListTile(
          key: ValueKey('history-pick-${choice.roomId}'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(
            choice.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.text),
          ),
          value: _picked.contains(choice.roomId),
          onChanged: (on) => setState(() => on == true ? _picked.add(choice.roomId) : _picked.remove(choice.roomId)),
        ),
      );
    }
    return AlertDialog(
      title: const Text('Channels to keep'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Their messages are saved as far back as the server has them. A busy channel can take a while.',
              style: TextStyle(color: c.textMuted, height: 1.4),
            ),
            Flexible(child: ListView(shrinkWrap: true, children: rows)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const ValueKey('history-pick-done'),
          onPressed: () => Navigator.pop(context, _picked),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

Widget _heading(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: Text(
    text.toUpperCase(),
    style: TextStyle(color: context.colors.textFaint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
  ),
);

class _UnlockDialog extends StatefulWidget {
  const _UnlockDialog({required this.path, required this.open});

  final String path;
  final OpenExport open;

  @override
  State<_UnlockDialog> createState() => _UnlockDialogState();
}

class _UnlockDialogState extends State<_UnlockDialog> {
  final _passphrase = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _passphrase.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final export = await widget.open(widget.path, _passphrase.text);
      if (mounted) Navigator.pop(context, (export, _passphrase.text));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Unlock your data'),
    content: TextField(
      key: const ValueKey('import-passphrase'),
      controller: _passphrase,
      obscureText: true,
      autofocus: true,
      enabled: !_busy,
      onSubmitted: (_) => _unlock(),
      decoration: InputDecoration(labelText: 'The passphrase it was locked with', errorText: _error),
    ),
    actions: [
      TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        key: const ValueKey('import-unlock'),
        onPressed: _busy ? null : _unlock,
        child: Text(_busy ? 'Unlocking…' : 'Unlock'),
      ),
    ],
  );
}

enum _Stage { choosing, running, done }

/// Choosing what of an export to bring in, bringing it in step by step,
/// and what came of each part.
class ImportScreen extends StatefulWidget {
  const ImportScreen({
    super.key,
    required this.client,
    required this.export,
    required this.passphrase,
    this.save,
    this.keys,
  });

  /// Where this device's linking key is kept; the keychain by default.
  final IdentityKeys? keys;

  final MiscordClient client;
  final AccountExport export;
  final String passphrase;

  /// Puts a saved web page where the person wants it; see
  /// [AccountDataSection.save].
  final Future<String?> Function(String file, String name)? save;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  late final List<ExportedRoom> _rooms = widget.export.rooms;
  late final Set<String> _picked = {for (final r in _rooms) r.id};
  bool _profile = true;
  bool _settings = true;
  late bool _keys = widget.export.hasKeys;

  /// The linking key the export brought, if any.
  late final String? _identityKey = () {
    try {
      return widget.export.identityKey;
    } catch (_) {
      return null;
    }
  }();
  late bool _link = _identityKey != null;
  String? _linkResult;
  _Stage _stage = _Stage.choosing;

  /// Told to stop, by leaving while it ran.
  bool _stopped = false;

  // What came of each part.
  String? _profileResult;
  String? _settingsResult;
  String? _keysResult;
  final Map<String, RoomComeback> _outcomes = {};
  final Set<String> _dmsStarted = {};
  late final List<ExportedHistory> _histories = widget.export.histories;
  bool _savingPage = false;

  /// Whether the export's account and this one are linked (signed links),
  /// so a direct message's person can be asked to let this one back in.
  bool _linked = false;
  final Set<String> _askedBack = {};

  @override
  void initState() {
    super.initState();
    final me = widget.client.userId();
    if (me != null && me != widget.export.userId) {
      Future.sync(() => widget.client.samePerson(a: widget.export.userId, b: me))
          .then((linked) {
            if (mounted) setState(() => _linked = linked);
          })
          .catchError((Object e) => debugPrint('linked to the export\'s account: $e'));
    }
  }

  Future<void> _askBack(ExportedRoom room) async {
    try {
      await widget.client.askHandoff(roomId: room.id, old: widget.export.userId, people: room.dmWith);
      if (mounted) setState(() => _askedBack.add(room.id));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t: ${errorText(e)}')));
      }
    }
  }

  Future<void> _saveWebPage() async {
    setState(() => _savingPage = true);
    final messenger = ScaffoldMessenger.of(context);
    final name = 'miscord-messages-${_today()}.html';
    File? temp;
    try {
      temp = await _tempFile(name);
      await widget.export.saveWebPage(path: temp.path);
      if (!mounted) return;
      final where = widget.save != null
          ? await widget.save!(temp.path, name)
          : await placeFile(context, temp.path, name);
      if (where != null) messenger.showSnackBar(SnackBar(content: Text('Saved to $where')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Couldn\'t: ${errorText(e)}')));
    } finally {
      try {
        if (temp != null && temp.existsSync()) temp.deleteSync();
      } catch (_) {}
      if (mounted) setState(() => _savingPage = false);
    }
  }

  Future<void> _run() async {
    setState(() => _stage = _Stage.running);
    final client = widget.client;
    final export = widget.export;
    String failed(Object e) => 'Couldn\'t: ${errorText(e)}';
    if (_profile) {
      try {
        final n = await client.importAccountProfile(from: export);
        _profileResult = n == 0 ? 'Nothing to set' : 'Set';
      } catch (e) {
        _profileResult = failed(e);
      }
      if (mounted) setState(() {});
    }
    if (_settings) {
      try {
        final n = await client.importAccountSettings(from: export);
        _settingsResult = '$n brought in';
      } catch (e) {
        _settingsResult = failed(e);
      }
      if (mounted) setState(() {});
    }
    // Keys before rooms, so their messages can be read as they arrive.
    if (_keys) {
      try {
        final keys = await client.importAccountKeys(from: export, passphrase: widget.passphrase);
        _keysResult = '${_number(keys.total.toInt())} brought in';
      } catch (e) {
        _keysResult = failed(e);
      }
      if (mounted) setState(() {});
    }
    if (_link && _identityKey != null) {
      _linkResult = await _linkUp(_identityKey);
      if (mounted) setState(() {});
    }
    for (final room in _rooms.where((r) => _picked.contains(r.id))) {
      if (_stopped) return;
      final outcome = await client.importAccountRoom(from: export, roomId: room.id);
      if (mounted) setState(() => _outcomes[room.id] = outcome);
    }
    if (mounted) setState(() => _stage = _Stage.done);
  }

  /// Keeps the export's linking key on this device (unless it has one of
  /// its own) and links this account with the export's.
  Future<String> _linkUp(String key) async {
    final keys = widget.keys ?? IdentityKeys.device;
    try {
      final here = await keys.read();
      if (here != null && keys.publicOf(here) != keys.publicOf(key)) {
        return 'Couldn\'t: this device already has a linking key of its own';
      }
      if (here == null) await keys.write(key);
      await widget.client.linkIdentity(key: key, others: [widget.export.userId]);
      final me = widget.client.userId();
      final linked = me != null && await widget.client.samePerson(a: widget.export.userId, b: me);
      if (linked) {
        setState(() => _linked = true);
        return 'Linked with ${widget.export.userId}';
      }
      return 'Ready, but ${widget.export.userId} doesn\'t show the link: link it from its own Your data';
    } catch (e) {
      return 'Couldn\'t: ${errorText(e)}';
    }
  }

  Future<void> _startDm(ExportedRoom room) async {
    try {
      await widget.client.startDm(userIds: room.dmWith);
      if (mounted) setState(() => _dmsStarted.add(room.id));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t: ${errorText(e)}')));
      }
    }
  }

  String _roomName(ExportedRoom r) => r.name ?? (r.dmWith.isNotEmpty ? r.dmWith.join(', ') : 'Unnamed room');

  Widget _check(String title, bool value, ValueChanged<bool>? onChanged, {String? result, Key? key}) {
    final c = context.colors;
    if (_stage == _Stage.choosing) {
      return CheckboxListTile(
        key: key,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(title, style: TextStyle(color: c.text)),
        value: value,
        onChanged: onChanged == null ? null : (v) => onChanged(v ?? false),
      );
    }
    if (!value) return const SizedBox.shrink();
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: result == null
          ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : Icon(
              result.startsWith('Couldn\'t') ? Icons.error_outline_rounded : Icons.check_circle_rounded,
              color: result.startsWith('Couldn\'t') ? c.mention : c.online,
            ),
      title: Text(title, style: TextStyle(color: c.text)),
      subtitle: result == null ? null : Text(result, style: TextStyle(color: c.textMuted)),
    );
  }

  Widget _room(ExportedRoom r) {
    final c = context.colors;
    final icon = switch (r.kind) {
      ExportedRoomKind.server => Icons.dns_rounded,
      ExportedRoomKind.direct => Icons.person_rounded,
      ExportedRoomKind.room => Icons.tag_rounded,
    };
    final title = Text(
      _roomName(r),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: c.text),
    );
    if (_stage == _Stage.choosing) {
      return CheckboxListTile(
        key: ValueKey('import-room-${r.id}'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        secondary: Icon(icon, color: c.textMuted, size: 20),
        title: title,
        value: _picked.contains(r.id),
        onChanged: (on) => setState(() => on == true ? _picked.add(r.id) : _picked.remove(r.id)),
      );
    }
    if (!_picked.contains(r.id)) return const SizedBox.shrink();
    final outcome = _outcomes[r.id];
    final (Widget lead, String? note) = switch (outcome) {
      null => (const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)), null),
      RoomComeback_Joined() => (Icon(Icons.check_circle_rounded, color: c.online), 'Joined'),
      RoomComeback_AlreadyIn() => (Icon(Icons.check_circle_rounded, color: c.online), 'Already in'),
      RoomComeback_NeedsInvite() => (
        Icon(Icons.mail_outline_rounded, color: c.warning),
        r.kind == ExportedRoomKind.direct
            ? (_askedBack.contains(r.id)
                  ? 'Asked them to let you back in'
                  : _dmsStarted.contains(r.id)
                  ? 'Asked them to a new conversation'
                  : 'Takes an invite from them')
            : 'Takes an invite: ask someone in it',
      ),
      RoomComeback_Failed(:final field0) => (Icon(Icons.error_outline_rounded, color: c.mention), field0),
    };
    return ListTile(
      key: ValueKey('import-room-${r.id}'),
      contentPadding: EdgeInsets.zero,
      leading: lead,
      title: title,
      subtitle: note == null ? null : Text(note, style: TextStyle(color: c.textMuted)),
      trailing:
          outcome is RoomComeback_NeedsInvite &&
              r.kind == ExportedRoomKind.direct &&
              !_dmsStarted.contains(r.id) &&
              !_askedBack.contains(r.id)
          ? (_linked
                // The same conversation, if they let the new account in.
                ? TextButton(
                    key: ValueKey('import-handoff-${r.id}'),
                    onPressed: () => _askBack(r),
                    child: const Text('Ask back in'),
                  )
                : TextButton(
                    key: ValueKey('import-dm-${r.id}'),
                    onPressed: () => _startDm(r),
                    child: const Text('Message them'),
                  ))
          : null,
    );
  }

  @override
  Widget build(BuildContext context) => LeaveGuard(
    running: _stage == _Stage.running,
    title: 'Stop bringing it in?',
    body:
        'What\'s been brought in so far stays. The rest of the rooms you picked won\'t be, unless you open the '
        'export again.',
    onStop: () => _stopped = true,
    child: _page(context),
  );

  Widget _page(BuildContext context) {
    final c = context.colors;
    final export = widget.export;
    final when = DateTime.fromMillisecondsSinceEpoch(export.exportedAtMs.toInt());
    final who = export.displayName == null ? export.userId : '${export.displayName} (${export.userId})';
    final total = _picked.length;
    final finished = _outcomes.length;
    return SettingsPageScaffold(
      title: 'Bring in your data',
      action: switch (_stage) {
        _Stage.choosing => FilledButton(
          key: const ValueKey('import-start'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: _run,
          child: const Text('Bring it in'),
        ),
        _Stage.running => null,
        _Stage.done => FilledButton(
          key: const ValueKey('import-close'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      },
      children: [
        Text(
          'From $who, saved ${MaterialLocalizations.of(context).formatFullDate(when)}.',
          style: TextStyle(color: c.textMuted, height: 1.4),
        ),
        if (_stage == _Stage.running && total > 0) ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(value: finished / total),
          const SizedBox(height: 4),
          Text('Rooms: $finished of $total', style: TextStyle(color: c.textMuted, fontSize: 12)),
        ],
        const SizedBox(height: 16),
        _heading(context, 'You'),
        _check(
          'Profile: name, avatar, about me',
          _profile,
          (v) => setState(() => _profile = v),
          result: _profileResult,
          key: const ValueKey('import-profile'),
        ),
        _check(
          'Settings: ${export.settings} of them, from notifications to emoji',
          _settings,
          (v) => setState(() => _settings = v),
          result: _settingsResult,
          key: const ValueKey('import-settings'),
        ),
        if (_identityKey != null)
          _check(
            'Link this account with ${export.userId}, to show they\'re the same person',
            _link,
            (v) => setState(() => _link = v),
            result: _linkResult,
            key: const ValueKey('import-link'),
          ),
        if (export.hasKeys)
          _check(
            'Message keys, to read your encrypted history',
            _keys,
            (v) => setState(() => _keys = v),
            result: _keysResult,
            key: const ValueKey('import-keys'),
          ),
        if (_rooms.isNotEmpty) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _heading(context, 'Servers, rooms and direct messages')),
              if (_stage == _Stage.choosing)
                TextButton(
                  onPressed: () => setState(() {
                    if (_picked.length == _rooms.length) {
                      _picked.clear();
                    } else {
                      _picked.addAll(_rooms.map((r) => r.id));
                    }
                  }),
                  child: Text(_picked.length == _rooms.length ? 'None' : 'All'),
                ),
            ],
          ),
          for (final r in _rooms) _room(r),
        ],
        if (_histories.isNotEmpty) ...[
          const SizedBox(height: 16),
          _heading(context, 'Messages kept'),
          Text(
            'To read here, or keep as a web page. They stay the old account\'s: they can\'t be posted again from '
            'this one.',
            style: TextStyle(color: c.textMuted, height: 1.4),
          ),
          const SizedBox(height: 4),
          for (final h in _histories)
            ListTile(
              key: ValueKey('import-history-${h.roomId}'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(h.direct ? Icons.person_rounded : Icons.tag_rounded, color: c.textMuted, size: 20),
              title: Text(
                h.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.text),
              ),
              subtitle: Text(
                '${_count(h.messages, 'message').ifEmpty('No messages')}${h.complete ? '' : ', the later ones'}',
                style: TextStyle(color: c.textMuted),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ArchiveReader(export: export, history: h),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('import-web-page'),
              onPressed: _savingPage ? null : _saveWebPage,
              icon: const Icon(Icons.save_alt_rounded, size: 18),
              label: const Text('Save as a web page'),
            ),
          ),
        ],
        if (_stage == _Stage.done && _outcomes.values.any((o) => o is RoomComeback_NeedsInvite)) ...[
          const SizedBox(height: 16),
          Text(
            'Private rooms and direct messages take an invite: the old account is a different person to them. '
            'Ask someone in each to invite you, or message the people you talked with from here.',
            style: TextStyle(color: c.textMuted, height: 1.4),
          ),
        ],
      ],
    );
  }
}

/// A settings page with a button at the top right, for a screen that's a
/// task to finish rather than settings to change.
class SettingsPageScaffold extends StatelessWidget {
  const SettingsPageScaffold({super.key, required this.title, required this.children, this.action});

  final String title;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(
        backgroundColor: c.sidebar,
        foregroundColor: c.text,
        title: Text(title),
        actions: [if (action case final action?) Padding(padding: const EdgeInsets.only(right: 12), child: action)],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 32), children: children),
        ),
      ),
    );
  }
}
