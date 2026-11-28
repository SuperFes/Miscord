import 'package:material_ui/material_ui.dart';

import '../background.dart';
import '../rust/api/client.dart';
import '../theme.dart';

/// User settings: profile and notifications so far; privacy toggles
/// (typing, receipts, link previews) join it next.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.client, this.onEditProfile, this.onManageEmoji});

  final MiscordClient client;
  final VoidCallback? onEditProfile;
  final VoidCallback? onManageEmoji;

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
                Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: ListTile(
                    tileColor: c.sidebar,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    leading: Icon(Icons.badge_outlined, color: c.textMuted),
                    title: Text(
                      'Profile',
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      'Name, avatar, banner, accent colour, status and about me',
                      style: TextStyle(color: c.textMuted),
                    ),
                    trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
                    onTap: onEdit,
                  ),
                ),
              if (onManageEmoji case final onEmoji?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: ListTile(
                    tileColor: c.sidebar,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    leading: Icon(Icons.emoji_emotions_outlined, color: c.textMuted),
                    title: Text(
                      'Your emoji',
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      'Custom emoji and stickers you can use in every room',
                      style: TextStyle(color: c.textMuted),
                    ),
                    trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
                    onTap: onEmoji,
                  ),
                ),
              NotificationSettings(client: client),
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

  Widget _heading(BuildContext context, String text, {bool small = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      small ? text.toUpperCase() : text,
      style: small
          ? TextStyle(color: context.colors.textFaint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4)
          : TextStyle(color: context.colors.text, fontSize: 20, fontWeight: FontWeight.w700),
    ),
  );
}

/// A readable name for a distributor's Android package.
String distributorName(String package) => switch (package) {
  'io.heckel.ntfy' => 'ntfy',
  'org.unifiedpush.distributor.nextpush' => 'NextPush',
  'org.unifiedpush.distributor.fcm' => 'FCM distributor',
  'org.unifiedpush.distributor.sunup' => 'Sunup',
  _ => package.split('.').last,
};
