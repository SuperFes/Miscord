import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../background.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'sessions_screen.dart';
import '../timeline/timeline_controller.dart' show privacyVersion;

/// User settings: profile, emoji, sessions, notifications and privacy.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.client, this.onEditProfile, this.onManageEmoji, this.onVerify});

  final MiscordClient client;
  final VoidCallback? onEditProfile;
  final VoidCallback? onManageEmoji;

  /// Verifies this session, offered on the Sessions page.
  final VoidCallback? onVerify;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(backgroundColor: c.sidebar, foregroundColor: c.text, title: const Text('Settings')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
            children: [
              if (onEditProfile case final onEdit?)
                _LinkTile(
                  icon: Icons.badge_outlined,
                  title: 'Profile',
                  subtitle: 'Name, avatar, banner, accent colour, status and about me',
                  onTap: onEdit,
                ),
              if (onManageEmoji case final onEmoji?)
                _LinkTile(
                  icon: Icons.emoji_emotions_outlined,
                  title: 'Your emoji',
                  subtitle: 'Custom emoji and stickers you can use in every room',
                  onTap: onEmoji,
                ),
              _LinkTile(
                icon: Icons.devices_rounded,
                title: 'Sessions',
                subtitle: 'Where you\'re signed in: verify, rename or sign out',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SessionsScreen(client: client, onVerify: onVerify),
                  ),
                ),
              ),
              _AccountPageTile(client: client),
              NotificationSettings(client: client),
              const SizedBox(height: 32),
              PrivacySection(client: client),
            ],
          ),
        ),
      ),
    );
  }
}

/// How notifications arrive while Miscord is closed, and where the
/// per-channel levels live.
class NotificationSettings extends StatefulWidget {
  const NotificationSettings({super.key, required this.client, this.supported, this.distributors});

  final MiscordClient client;

  /// Overrides for tests: whether background delivery exists here, and
  /// which UnifiedPush distributors are installed.
  final bool? supported;
  final Future<List<String>> Function()? distributors;

  @override
  State<NotificationSettings> createState() => _NotificationSettingsState();
}

class _NotificationSettingsState extends State<NotificationSettings> {
  Delivery? _delivery;
  List<String> _distributors = const [];
  String? _distributor;
  bool _applying = false;

  bool get _supported => widget.supported ?? backgroundDeliverySupported;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final delivery = await Delivery.load();
    final distributors = await (widget.distributors ?? pushDistributors)();
    final current = _supported && widget.distributors == null ? await pushDistributor() : null;
    if (!mounted) return;
    setState(() {
      _delivery = delivery;
      _distributors = distributors;
      _distributor = current ?? distributors.firstOrNull;
    });
  }

  Future<void> _choose(Delivery delivery, {String? distributor}) async {
    final previous = _delivery;
    setState(() {
      _delivery = delivery;
      if (distributor != null) _distributor = distributor;
      _applying = true;
    });
    try {
      await applyDelivery(delivery, widget.client, distributor: delivery == Delivery.unifiedPush ? _distributor : null);
    } catch (e) {
      if (mounted) {
        setState(() => _delivery = previous);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t change it: $e')));
      }
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final delivery = _delivery;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'Notifications'),
        Text(
          'Choose what notifies you per channel, DM or server from its menu: right-click it, or long-press on '
          'a phone. Those choices are saved to your account, so other Matrix apps follow them too.',
          style: TextStyle(color: c.textMuted, height: 1.4),
        ),
        const SizedBox(height: 24),
        _heading(context, 'When Miscord is closed', small: true),
        if (!_supported)
          Text(
            'On this device notifications show while Miscord is running.',
            style: TextStyle(color: c.textMuted, height: 1.4),
          )
        else if (delivery == null)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          RadioGroup<Delivery>(
            groupValue: delivery,
            onChanged: (d) {
              if (d != null && !_applying) _choose(d);
            },
            child: Column(
              children: [
                for (final d in Delivery.values)
                  RadioListTile<Delivery>(
                    value: d,
                    enabled: d != Delivery.unifiedPush || _distributors.isNotEmpty,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      d.label,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                    ),
                    subtitle: Text(
                      d == Delivery.unifiedPush && _distributors.isEmpty
                          ? 'Install a UnifiedPush distributor, such as ntfy from F-Droid or Google Play, to use this.'
                          : d.detail,
                      style: TextStyle(color: c.textMuted, height: 1.3),
                    ),
                  ),
                if (delivery == Delivery.unifiedPush && _distributors.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(left: 48, top: 4),
                    child: Row(
                      children: [
                        Text('Distributor', style: TextStyle(color: c.textMuted)),
                        const SizedBox(width: 12),
                        DropdownButton<String>(
                          value: _distributor,
                          dropdownColor: c.panel,
                          items: [
                            for (final d in _distributors)
                              DropdownMenuItem(
                                value: d,
                                child: Text(distributorName(d), style: TextStyle(color: c.text)),
                              ),
                          ],
                          onChanged: _applying
                              ? null
                              : (d) {
                                  if (d != null && d != _distributor) _choose(Delivery.unifiedPush, distributor: d);
                                },
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _heading(BuildContext context, String text, {bool small = false}) =>
      _sectionHeading(context, text, small: small);
}

/// What reading, typing and links tell other people and the homeserver.
class PrivacySection extends StatefulWidget {
  const PrivacySection({super.key, required this.client});

  final MiscordClient client;

  @override
  State<PrivacySection> createState() => _PrivacySectionState();
}

class _PrivacySectionState extends State<PrivacySection> {
  late var _settings = widget.client.privacy();

  void _set(PrivacySettings settings) {
    final previous = _settings;
    setState(() => _settings = settings);
    try {
      widget.client.setPrivacy(settings: settings);
      privacyVersion.value++;
    } catch (e) {
      setState(() => _settings = previous);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t change it: $e')));
    }
  }

  PrivacySettings _with({bool? readReceipts, bool? typing, PreviewLinks? linkPreviews}) => PrivacySettings(
    readReceipts: readReceipts ?? _settings.readReceipts,
    typing: typing ?? _settings.typing,
    linkPreviews: linkPreviews ?? _settings.linkPreviews,
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Text title(String text) => Text(
      text,
      style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
    );
    Text detail(String text) => Text(text, style: TextStyle(color: c.textMuted, height: 1.3));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeading(context, 'Privacy'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _settings.readReceipts,
          onChanged: (on) => _set(_with(readReceipts: on)),
          title: title('Send read receipts'),
          subtitle: detail(
            'Others see how far you\'ve read. Turned off, your receipts are private: your other devices still '
            'know what you\'ve read, nobody else does.',
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _settings.typing,
          onChanged: (on) => _set(_with(typing: on)),
          title: title('Show when you\'re typing'),
          subtitle: detail('Others see "typing…" while you write a message.'),
        ),
        const SizedBox(height: 16),
        _sectionHeading(context, 'Link previews', small: true),
        RadioGroup<PreviewLinks>(
          groupValue: _settings.linkPreviews,
          onChanged: (p) {
            if (p != null) _set(_with(linkPreviews: p));
          },
          child: Column(
            children: [
              for (final (value, label, text) in const [
                (PreviewLinks.off, 'Off', 'Links show as plain links.'),
                (
                  PreviewLinks.unencrypted,
                  'In rooms that aren\'t encrypted',
                  'Your homeserver fetches the page for you, so it sees the link; it could read those messages '
                      'anyway.',
                ),
                (
                  PreviewLinks.everywhere,
                  'Everywhere',
                  'Encrypted rooms too. Your homeserver then sees links sent there, which it otherwise couldn\'t '
                      'read.',
                ),
              ])
                RadioListTile<PreviewLinks>(
                  value: value,
                  contentPadding: EdgeInsets.zero,
                  title: title(label),
                  subtitle: detail(text),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A row leading to another page, like Profile and Your emoji.
class _LinkTile extends StatelessWidget {
  const _LinkTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.external = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// Opens in the browser rather than in the app.
  final bool external;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: ListTile(
        tileColor: c.sidebar,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        leading: Icon(icon, color: c.textMuted),
        title: Text(
          title,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle, style: TextStyle(color: c.textMuted)),
        trailing: Icon(external ? Icons.open_in_new_rounded : Icons.chevron_right_rounded, color: c.textMuted),
        onTap: onTap,
      ),
    );
  }
}

/// Email, password and the rest of the account, on the authentication
/// service's page; only there for accounts that sign in through one.
class _AccountPageTile extends StatefulWidget {
  const _AccountPageTile({required this.client});

  final MiscordClient client;

  @override
  State<_AccountPageTile> createState() => _AccountPageTileState();
}

class _AccountPageTileState extends State<_AccountPageTile> {
  String? _url;

  @override
  void initState() {
    super.initState();
    widget.client.accountPage(page: AccountPage.account).then((url) {
      if (mounted) setState(() => _url = url);
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = _url;
    if (url == null) return const SizedBox.shrink();
    return _LinkTile(
      icon: Icons.manage_accounts_outlined,
      title: 'Account',
      subtitle: 'Email, password and deleting your account, on your homeserver\'s page',
      external: true,
      onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
    );
  }
}

Widget _sectionHeading(BuildContext context, String text, {bool small = false}) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: Text(
    small ? text.toUpperCase() : text,
    style: small
        ? TextStyle(color: context.colors.textFaint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4)
        : TextStyle(color: context.colors.text, fontSize: 20, fontWeight: FontWeight.w700),
  ),
);

/// A readable name for a distributor's Android package.
String distributorName(String package) => switch (package) {
  'io.heckel.ntfy' => 'ntfy',
  'org.unifiedpush.distributor.nextpush' => 'NextPush',
  'org.unifiedpush.distributor.fcm' => 'FCM distributor',
  'org.unifiedpush.distributor.sunup' => 'Sunup',
  _ => package.split('.').last,
};
