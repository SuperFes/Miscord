import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n.dart';
import '../widgets/language_picker.dart';
import '../blocking.dart';
import '../vip.dart';
import '../about.dart';
import '../app_icon.dart';
import '../downloads.dart';
import '../upload_settings.dart';
import '../appearance.dart';
import '../message_header.dart' show Flair;
import 'message_header_screen.dart';
import '../appearance_sync.dart' show ClientAccountSettings;
import '../rust/api/activity.dart' show runningPrograms;
import '../widgets/activity_settings.dart';
import '../widgets/desktop_settings.dart';
import '../widgets/scrobble_settings.dart';
import '../widgets/reaction_notify_setting.dart';
import '../dirs.dart';
import '../emoji_style.dart';
import '../incoming.dart';
import '../timeline/uploads.dart' show PendingUpload;
import '../themes.dart';
import '../session_store.dart' show AccountInfo;
import '../widgets/account_switcher.dart';
import '../widgets/proxy_settings.dart';
import '../widgets/delete_account.dart';
import '../widgets/chat_preview.dart';
import '../widgets/notify_menu.dart' show cadenceDetails, cadenceLabels, notifyLevelLabels;
import '../widgets/avatar.dart' show parseHexColor;
import '../widgets/verify_session.dart' show RecoveryDialog;
import 'profile_editor.dart' show AccentPicker;
import '../background.dart';
import '../call_platform.dart' show allowRingingFullScreen, canRingFullScreen;
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../notification_privacy.dart';
import '../screen_security.dart';
import '../sensitive.dart';
import '../widgets/app_lock_settings.dart';
import '../quiet_hours.dart';
import '../rust/api/spelling.dart';
import '../timeline/code_cards.dart' show codeCardsEnabled, setCodeCardsEnabled;
import '../timeline/linked_media.dart' show linkedMediaEnabled, setLinkedMediaEnabled;
import '../timeline/receipts.dart' show showReadReceipts, setShowReadReceipts;
import '../site_keys.dart';
import '../timeline/post_cards.dart'
    show
        blueskyPostsEnabled,
        cardVideosAutoplay,
        setCardVideosAutoplay,
        fediversePostsEnabled,
        setBlueskyPostsEnabled,
        setFediversePostsEnabled,
        embedCardsEnabled,
        setEmbedCardsEnabled,
        embedPlayers,
        setEmbedPlayers,
        setStreamableEnabled,
        setXPostsEnabled,
        setXViaFxTwitter,
        streamableEnabled,
        xPostsEnabled,
        xViaFxTwitter,
        instagramPostsEnabled,
        setInstagramPostsEnabled,
        tumblrPostsEnabled,
        setTumblrPostsEnabled,
        artCardsEnabled,
        setArtCardsEnabled,
        pixivViaProxy,
        setPixivViaProxy,
        storeCardsEnabled,
        setStoreCardsEnabled,
        appCardsEnabled,
        setAppCardsEnabled;
import '../gifs.dart';
import '../spelling.dart';
import '../theme.dart';
import '../web_player.dart' show WebPages;
import '../tray.dart';
import 'sessions_screen.dart';
import 'voice_settings.dart';
import '../voice.dart';
import '../timeline/timeline_controller.dart' show privacyVersion;
import '../errors.dart';
import 'account_data.dart';
import 'handover.dart';
import 'linked_accounts.dart';
import '../merged_dms.dart';
import '../share_origin.dart';
import '../widgets/fit_segments.dart';
import '../widgets/identity_warnings.dart' show VerifiedSessionsOnlyTile;
import '../widgets/invite_rules.dart';

/// User settings: profile, emoji, sessions, notifications and privacy.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.client,
    this.onEditProfile,
    this.onManageEmoji,
    this.onVerify,
    this.voice,
    this.recovery,
    this.accounts,
    this.onAccountDeleted,
  });

  /// The account's deleted: Miscord forgets it here. No way to delete it
  /// without this.
  final VoidCallback? onAccountDeleted;

  /// The accounts signed in here, first on the page so switching is where
  /// you'd look.
  final AccountChoices? accounts;

  /// Whether the account has secure backup; the entry sets it up or makes
  /// a new key. None while unknown.
  final Recovery? recovery;

  final MiscordClient client;

  /// Voice & Video's settings live here; no entry without it.
  final Voice? voice;
  final VoidCallback? onEditProfile;
  final VoidCallback? onManageEmoji;

  /// Verifies this session, offered on the Sessions page.
  final VoidCallback? onVerify;

  /// Opens a page of settings under this one.
  static void _open(BuildContext context, String title, List<Widget> children) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SettingsPage(title: title, children: children),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final appearance = AppearanceScope.maybeOf(context);
    final client = this.client;
    final recovery = this.recovery;
    return SettingsPage(
      title: context.l.settings,
      children: [
        if (accounts case final accounts?) ...[
          _sectionHeading(context, 'Accounts', small: true),
          AccountList(choices: accounts),
          if (Platform.isAndroid && accounts.accounts.length > 1) ShareAccountsList(choices: accounts),
          if (accounts.accounts.length > 1 && accounts.onOpenRoom != null)
            ValueListenableBuilder<bool>(
              valueListenable: mergedDms,
              builder: (context, merged, _) => SwitchListTile(
                key: const ValueKey('merged-dms'),
                title: Text(context.l.allAccountsDirectMessagesTogether),
                subtitle: Text(context.l.eachAccountsConversationsInOneList),
                value: merged,
                onChanged: setMergedDms,
              ),
            ),
        ],
        _sectionHeading(context, 'User settings', small: true),
        if (onEditProfile case final onEdit?)
          _LinkTile(
            icon: Icons.badge_outlined,
            title: context.l.profile,
            subtitle: context.l.nameAvatarBannerAccentColourStatus,
            onTap: onEdit,
          ),
        if (onManageEmoji case final onEmoji?)
          _LinkTile(
            icon: Icons.emoji_emotions_outlined,
            title: context.l.yourEmoji,
            subtitle: context.l.customEmojiAndStickersYouCan,
            onTap: onEmoji,
          ),
        _LinkTile(
          icon: Icons.headphones_rounded,
          title: context.l.activity,
          subtitle: context.l.shareWhatYoureListeningToAnd,
          onTap: () => _open(context, 'Activity', [
            ActivitySettings(
              account: ClientAccountSettings(client, activitySettingsKind),
              programs: Platform.isLinux || Platform.isWindows ? runningPrograms : null,
              servers: () => activityServers(client),
            ),
            // Phones don't see what other apps play, but can show what a
            // scrobbler says.
            ScrobbleSettings(scrobbling: ClientScrobbling(client), playersHere: Platform.isLinux || Platform.isWindows),
          ]),
        ),
        _LinkTile(
          icon: Icons.shield_outlined,
          title: context.l.accountSecurity,
          subtitle: context.l.whereYoureSignedInSecureBackup,
          onTap: () => _open(context, 'Account & security', [
            _LinkTile(
              icon: Icons.devices_rounded,
              title: context.l.sessions,
              subtitle: context.l.whereYoureSignedInVerifyRename,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SessionsScreen(client: client, onVerify: onVerify),
                ),
              ),
            ),
            if (recovery case final recovery? when recovery != Recovery.unknown)
              _LinkTile(
                icon: Icons.key_rounded,
                title: context.l.secureBackup,
                subtitle: recovery == Recovery.disabled
                    ? 'Off: set it up to keep your encrypted messages when you sign in somewhere new'
                    : 'On. Make a new recovery key if you lost yours or think someone else has it',
                onTap: () => showDialog<void>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => RecoveryDialog(client: client, replacing: recovery != Recovery.disabled),
                ),
              ),
            _LinkTile(
              icon: Icons.drive_file_move_outlined,
              title: context.l.yourData,
              subtitle: context.l.downloadItBringItInOr,
              onTap: () => _open(context, 'Your data', [
                AccountDataSection(client: client),
                const SizedBox(height: 32),
                HandoverSection(
                  client: client,
                  ownUserId: client.userId() ?? '',
                  ownAccounts: [
                    for (final a in accounts?.accounts ?? const <AccountInfo>[])
                      if (a.id != accounts!.current) a.userId,
                  ],
                ),
                if (accounts case AccountChoices(:final clientOf?, accounts: final all) when all.length > 1) ...[
                  const SizedBox(height: 32),
                  LinkedAccountsSection(accounts: all, clientOf: clientOf),
                ],
              ]),
            ),
            _AccountPageTile(client: client),
            if (onAccountDeleted case final deleted?) _DeleteAccountTile(client: client, onDeleted: deleted),
          ]),
        ),
        const SizedBox(height: 16),
        _sectionHeading(context, 'App settings', small: true),
        if (appearance != null)
          _LinkTile(
            icon: Icons.palette_outlined,
            title: context.l.appearance,
            subtitle: context.l.themeAccentColourAppIconShapes,
            onTap: () => _open(context, 'Appearance', [AppearanceSection(appearance: appearance)]),
          ),
        if (LanguageScope.maybeOf(context) case final language?)
          _LinkTile(
            icon: Icons.translate_rounded,
            title: context.l.language,
            subtitle: context.l.languageSubtitle,
            onTap: () => _open(context, context.l.language, [LanguagePicker(language: language)]),
          ),
        _LinkTile(
          icon: Icons.notifications_none_rounded,
          title: context.l.notifications,
          subtitle: context.l.howTheyArriveWhileMiscordIs,
          onTap: () => _open(context, 'Notifications', [NotificationSettings(client: client)]),
        ),
        _LinkTile(
          icon: Icons.visibility_off_outlined,
          title: context.l.privacy,
          subtitle: context.l.typingReadReceiptsAndLinkPreviews,
          onTap: () => _open(context, 'Privacy', [PrivacySection(client: client)]),
        ),
        _LinkTile(
          icon: Icons.vpn_lock_outlined,
          title: context.l.proxy,
          subtitle: context.l.aSocksOrHttpProxyOr,
          onTap: () => _open(context, 'Proxy', [ProxySection(server: serverNameOf(client.userId() ?? ''))]),
        ),
        if (voice case final voice?)
          _LinkTile(
            icon: Icons.headset_mic_outlined,
            title: context.l.voiceVideo,
            subtitle: context.l.microphoneSpeakersAndCameraVolumesMic,
            onTap: () =>
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VoiceSettingsScreen(voice: voice))),
          ),
        if (Platform.isLinux || Platform.isWindows)
          _LinkTile(
            icon: Icons.power_settings_new_rounded,
            title: context.l.startupTray,
            subtitle: context.l.openingMiscordWhenYouLogIn,
            onTap: () => _open(context, 'Startup & tray', [const TraySection()]),
          ),
        if (Platform.isLinux || Platform.isWindows)
          _LinkTile(
            icon: Icons.terminal_rounded,
            title: context.l.desktop,
            subtitle: context.l.scriptsAndShortcutsPhoneCallsStaying,
            onTap: () => _open(context, 'Desktop', [const DesktopSection()]),
          ),
        _LinkTile(
          icon: Icons.chat_bubble_outline_rounded,
          title: context.l.messages,
          subtitle: Platform.isAndroid
              ? 'Uploads, where downloads go, and spelling and grammar in the message box'
              : 'Uploads, and spelling and grammar in the message box',
          onTap: () => _open(context, 'Messages', [
            const UploadSection(),
            if (Platform.isAndroid) ...[const SizedBox(height: 32), const DownloadSection()],
            const SizedBox(height: 32),
            const SpellingSection(),
          ]),
        ),
        _LinkTile(
          icon: Icons.bug_report_outlined,
          title: context.l.troubleshooting,
          subtitle: context.l.theLogToSendAlongWhen,
          onTap: () => _open(context, 'Troubleshooting', [const LogSection()]),
        ),
        _LinkTile(
          icon: Icons.info_outline_rounded,
          title: context.l.about,
          subtitle: context.l.versionSourceCodeReleaseNotesAnd,
          onTap: () => _open(context, 'About', [const AboutSection()]),
        ),
        const VersionFooter(),
      ],
    );
  }
}

/// A page of settings: [children] in one column, as wide as reads well.
/// A section's heading that only repeats the page's [title] is left out.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(backgroundColor: c.sidebar, foregroundColor: c.text, title: Text(title)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          // One column, not a list that drops sections out of sight: some
          // load as they're built and would change height on the way back,
          // jolting the scroll.
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
            child: _PageTitle(
              title: title,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ),
      ),
    );
  }
}

class _PageTitle extends InheritedWidget {
  const _PageTitle({required this.title, required super.child});

  final String title;

  @override
  bool updateShouldNotify(_PageTitle old) => title != old.title;
}

/// How notifications arrive while Miscord is closed, and where the
/// per-channel levels live.
class NotificationSettings extends StatefulWidget {
  const NotificationSettings({
    super.key,
    required this.client,
    this.supported,
    this.distributors,
    this.fullScreenCalls,
    this.allowFullScreenCalls,
  });

  final MiscordClient client;

  /// Overrides for tests: whether background delivery exists here, which
  /// UnifiedPush distributors are installed, and whether calls may ring
  /// full screen and how to allow it.
  final bool? supported;
  final Future<List<String>> Function()? distributors;
  final Future<bool> Function()? fullScreenCalls;
  final VoidCallback? allowFullScreenCalls;

  @override
  State<NotificationSettings> createState() => _NotificationSettingsState();
}

class _NotificationSettingsState extends State<NotificationSettings> {
  Delivery? _delivery;
  List<String> _distributors = const [];
  String? _distributor;
  bool _applying = false;
  bool _fullScreenCalls = true;
  // Back from Android's settings, perhaps having allowed it.
  late final _lifecycle = AppLifecycleListener(onResume: _checkFullScreenCalls);

  bool get _supported => widget.supported ?? backgroundDeliverySupported;

  @override
  void initState() {
    super.initState();
    _load();
    _lifecycle;
    _checkFullScreenCalls();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _checkFullScreenCalls() async {
    if (!_supported) return;
    final allowed = await (widget.fullScreenCalls ?? canRingFullScreen)();
    if (mounted && allowed != _fullScreenCalls) setState(() => _fullScreenCalls = allowed);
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
      await applyDelivery(delivery, distributor: delivery == Delivery.unifiedPush ? _distributor : null);
    } catch (e) {
      if (mounted) {
        setState(() => _delivery = previous);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.couldntChangeIt(errorText(e)))));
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
        Text(context.l.chooseWhatNotifiesYouPerChannel, style: TextStyle(color: c.textMuted, height: 1.4)),
        const SizedBox(height: 24),
        _NotifyDefaults(client: widget.client),
        const SizedBox(height: 24),
        const _QuietHoursSetting(),
        if (_supported) ...[const SizedBox(height: 8), const _QuietWhileActiveSetting()],
        const SizedBox(height: 24),
        const _NotificationPrivacySetting(),
        const SizedBox(height: 24),
        _VipList(client: widget.client),
        const SizedBox(height: 24),
        _heading(context, 'When Miscord is closed', small: true),
        if (!_supported)
          Text(
            !kIsWeb && Platform.isIOS
                ? 'On iPhone, messages notify you while Miscord is open, and for a little while after you leave '
                      'it, until iOS puts it to sleep. Event reminders still come, as they\'re set ahead of time.'
                : 'On this device notifications show while Miscord is running.',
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
                        Text(context.l.distributor, style: TextStyle(color: c.textMuted)),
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
                if (delivery == Delivery.unifiedPush && !_fullScreenCalls)
                  Padding(
                    padding: const EdgeInsets.only(left: 48, top: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.l.callsRingAsAPopUp, style: TextStyle(color: c.textMuted, height: 1.3)),
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: widget.allowFullScreenCalls ?? () => unawaited(allowRingingFullScreen()),
                          child: Text(context.l.allowFullScreenCalls),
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

/// What DMs and group rooms notify for when they have no level of their
/// own, and the words that notify like a mention: push rules, in the
/// account.
class _NotifyDefaults extends StatefulWidget {
  const _NotifyDefaults({required this.client});

  final MiscordClient client;

  @override
  State<_NotifyDefaults> createState() => _NotifyDefaultsState();
}

class _NotifyDefaultsState extends State<_NotifyDefaults> {
  NotifyDefaults? _defaults;
  CadenceSettings? _cadence;
  final _keyword = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
    _loadCadence();
  }

  Future<void> _loadCadence() async {
    try {
      final cadence = await widget.client.cadenceSettings();
      if (mounted) setState(() => _cadence = cadence);
    } catch (e) {
      debugPrint('cadence: $e');
    }
  }

  Future<void> _setCadence(bool direct, NotifyCadence cadence) async {
    final before = _cadence;
    if (before == null) return;
    setState(
      () => _cadence = CadenceSettings(
        default_: direct ? before.default_ : cadence,
        direct: direct ? cadence : before.direct,
        servers: before.servers,
        rooms: before.rooms,
      ),
    );
    try {
      await widget.client.setCadence(target: direct ? 'direct' : 'default', server: false, cadence: cadence);
    } catch (e) {
      if (!mounted) return;
      setState(() => _cadence = before);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.couldntChangeIt(errorText(e)))));
    }
  }

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final defaults = await widget.client.notifyDefaults();
      if (mounted) setState(() => _defaults = defaults);
    } catch (e) {
      debugPrint('notify defaults: $e');
    }
  }

  Future<void> _change(NotifyDefaults next, Future<void> Function() save) async {
    final before = _defaults;
    setState(() => _defaults = next);
    try {
      await save();
    } catch (e) {
      if (!mounted) return;
      setState(() => _defaults = before);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.couldntChangeIt(errorText(e)))));
    }
  }

  void _setLevel(bool direct, NotifyLevel level) {
    final d = _defaults!;
    _change(
      NotifyDefaults(direct: direct ? level : d.direct, group: direct ? d.group : level, keywords: d.keywords),
      () => widget.client.setDefaultNotifyLevel(direct: direct, level: level),
    );
  }

  void _setKeywords(List<String> keywords) {
    final d = _defaults!;
    _change(
      NotifyDefaults(direct: d.direct, group: d.group, keywords: keywords),
      () => widget.client.setNotifyKeywords(keywords: keywords),
    );
  }

  void _addKeyword() {
    final word = _keyword.text.trim();
    _keyword.clear();
    final keywords = _defaults?.keywords ?? const [];
    if (word.isEmpty || keywords.contains(word)) return;
    _setKeywords([...keywords, word]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = _defaults;
    if (d == null) return const SizedBox.shrink();
    Widget level(String label, bool direct, NotifyLevel value) => Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
          ),
        ),
        DropdownButton<NotifyLevel>(
          // Push rules have no muted default.
          value: value == NotifyLevel.mute ? NotifyLevel.mentions : value,
          dropdownColor: c.panel,
          items: [
            for (final l in [NotifyLevel.all, NotifyLevel.mentions])
              DropdownMenuItem(
                value: l,
                child: Text(notifyLevelLabels[l]!, style: TextStyle(color: c.text)),
              ),
          ],
          onChanged: (l) {
            if (l != null && l != value) _setLevel(direct, l);
          },
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeading(context, 'Defaults', small: true),
        Text(context.l.forConversationsYouHaventChosenA, style: TextStyle(color: c.textMuted, height: 1.4)),
        const SizedBox(height: 8),
        level('Direct messages', true, d.direct),
        level('Group DMs and channels', false, d.group),
        const SizedBox(height: 8),
        ReactionNotifySetting(account: ClientAccountSettings(widget.client, reactionNotifyKind)),
        if (_cadence case final cadence?) ...[
          const SizedBox(height: 24),
          _sectionHeading(context, 'How often', small: true),
          Text(context.l.whetherEachMessageAlertsOrA, style: TextStyle(color: c.textMuted, height: 1.4)),
          const SizedBox(height: 8),
          for (final (label, direct, value) in [
            ('Direct messages', true, cadence.direct),
            ('Group DMs and channels', false, cadence.default_),
          ])
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                  ),
                ),
                DropdownButton<NotifyCadence>(
                  key: ValueKey('cadence-${direct ? 'direct' : 'default'}'),
                  value: value,
                  dropdownColor: c.panel,
                  items: [
                    for (final MapEntry(key: k, value: name) in cadenceLabels.entries)
                      DropdownMenuItem(
                        value: k,
                        child: Tooltip(
                          message: cadenceDetails[k]!,
                          child: Text(name, style: TextStyle(color: c.text)),
                        ),
                      ),
                  ],
                  onChanged: (k) {
                    if (k != null && k != value) _setCadence(direct, k);
                  },
                ),
              ],
            ),
        ],
        const SizedBox(height: 24),
        _sectionHeading(context, 'Keywords', small: true),
        Text(context.l.messagesWithTheseWordsNotifyYou, style: TextStyle(color: c.textMuted, height: 1.4)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final word in d.keywords)
              InputChip(
                label: Text(word),
                onDeleted: () => _setKeywords([...d.keywords]..remove(word)),
                deleteButtonTooltipMessage: 'Remove $word',
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _keyword,
          decoration: InputDecoration(
            hintText: context.l.addAKeyword,
            suffixIcon: IconButton(
              tooltip: context.l.add2,
              icon: const Icon(Icons.add_rounded),
              onPressed: _addKeyword,
            ),
          ),
          onSubmitted: (_) => _addKeyword(),
        ),
      ],
    );
  }
}

/// Hours this device keeps notifications quiet.
/// Quiet on this phone while the account's active on another device.
/// People and conversations that always get through, each with its name.
class _VipList extends StatelessWidget {
  const _VipList({required this.client});

  final MiscordClient client;

  Future<String> _name(String id) async {
    try {
      if (id.startsWith('@')) return (await client.userCard(userId: id)).displayName ?? id;
      return (await client.roomSettings(roomId: id)).name ?? id;
    } catch (_) {
      return id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeading(context, 'VIPs', small: true),
        Text(context.l.peopleAndConversationsThatAlwaysNotify, style: TextStyle(color: c.textMuted, height: 1.4)),
        const SizedBox(height: 8),
        ValueListenableBuilder(
          valueListenable: vips,
          builder: (context, list, _) => list.isEmpty
              ? Text(context.l.nobodyYetMakeSomeoneAVip, style: TextStyle(color: c.textFaint, height: 1.4))
              : Column(
                  children: [
                    for (final id in [...list]..sort())
                      FutureBuilder(
                        key: ValueKey('vip-$id'),
                        future: _name(id),
                        builder: (context, name) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(id.startsWith('@') ? Icons.person_rounded : Icons.tag_rounded, color: c.accent),
                          title: Text(name.data ?? id, style: TextStyle(color: c.text)),
                          subtitle: name.data == null || name.data == id
                              ? null
                              : Text(id, style: TextStyle(color: c.textFaint, fontSize: 12)),
                          trailing: TextButton(
                            onPressed: () => toggleVip(context, id, name.data ?? id),
                            child: Text(context.l.remove2),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _QuietWhileActiveSetting extends StatefulWidget {
  const _QuietWhileActiveSetting();

  @override
  State<_QuietWhileActiveSetting> createState() => _QuietWhileActiveSettingState();
}

class _QuietWhileActiveSettingState extends State<_QuietWhileActiveSetting> {
  int _minutes = 0;

  @override
  void initState() {
    super.initState();
    QuietWhileActive.load().then((m) {
      if (mounted) setState(() => _minutes = m);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l.quietWhileImAtTheComputer,
                style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
              ),
              Text(
                context.l.notificationsHereWhileMiscordIsClosed,
                style: TextStyle(color: c.textMuted, fontSize: 12, height: 1.3),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        DropdownButton<int>(
          key: const ValueKey('quiet-while-active'),
          value: QuietWhileActive.choices.contains(_minutes) ? _minutes : 0,
          dropdownColor: c.panel,
          items: [
            for (final m in QuietWhileActive.choices)
              DropdownMenuItem(
                value: m,
                child: Text(m == 0 ? 'Off' : 'Active in the last $m min', style: TextStyle(color: c.text)),
              ),
          ],
          onChanged: (m) {
            if (m == null) return;
            setState(() => _minutes = m);
            QuietWhileActive.save(m).catchError((Object e) => debugPrint('quiet while active: $e'));
          },
        ),
      ],
    );
  }
}

/// How much notifications give away, and whether they show on a phone's
/// lock screen.
class _NotificationPrivacySetting extends StatefulWidget {
  const _NotificationPrivacySetting();

  @override
  State<_NotificationPrivacySetting> createState() => _NotificationPrivacySettingState();
}

class _NotificationPrivacySettingState extends State<_NotificationPrivacySetting> {
  NotificationPrivacy _privacy = const NotificationPrivacy();

  @override
  void initState() {
    super.initState();
    NotificationPrivacy.load().then((p) {
      if (mounted) setState(() => _privacy = p);
    });
  }

  void _set(NotificationPrivacy privacy) {
    setState(() => _privacy = privacy);
    privacy.save().catchError((Object e) => debugPrint('notification privacy: $e'));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = _privacy;
    final platform = Theme.of(context).platform;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.l.whatNotificationsShow,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
        ),
        Text(context.l.forScreensOthersCanSeeKept, style: TextStyle(color: c.textMuted, fontSize: 12, height: 1.3)),
        const SizedBox(height: 4),
        RadioGroup<NotificationContent>(
          groupValue: p.content,
          onChanged: (v) {
            if (v != null) _set(p.copyWith(content: v));
          },
          child: Column(
            children: [
              for (final choice in NotificationContent.values)
                RadioListTile<NotificationContent>(
                  key: ValueKey('notification-content-${choice.name}'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: choice,
                  title: Text(choice.label, style: TextStyle(color: c.text)),
                  subtitle: Text(choice.example, style: TextStyle(color: c.textFaint, fontSize: 12)),
                ),
            ],
          ),
        ),
        if (platform == TargetPlatform.android)
          SwitchListTile(
            key: const ValueKey('notification-lock-screen'),
            contentPadding: EdgeInsets.zero,
            value: p.hideOnLockScreen,
            onChanged: (on) => _set(p.copyWith(hideOnLockScreen: on)),
            title: Text(
              context.l.keepMessagesOffTheLockScreen,
              style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
            ),
            subtitle: Text(context.l.theyStillSoundAndShowOnce, style: TextStyle(color: c.textMuted, height: 1.3)),
          ),
        if (platform == TargetPlatform.iOS)
          Text(context.l.toHideThemOnTheLock, style: TextStyle(color: c.textMuted, fontSize: 12, height: 1.3)),
      ],
    );
  }
}

class _QuietHoursSetting extends StatefulWidget {
  const _QuietHoursSetting();

  @override
  State<_QuietHoursSetting> createState() => _QuietHoursSettingState();
}

class _QuietHoursSettingState extends State<_QuietHoursSetting> {
  QuietHours _hours = const QuietHours();

  @override
  void initState() {
    super.initState();
    QuietHours.load().then((h) {
      if (mounted) setState(() => _hours = h);
    });
  }

  void _set(QuietHours hours) {
    setState(() => _hours = hours);
    hours.save().catchError((Object e) => debugPrint('quiet hours: $e'));
  }

  Future<void> _pick(bool start) async {
    final picked = await showTimePicker(context: context, initialTime: start ? _hours.start : _hours.end);
    if (picked != null) _set(start ? _hours.copyWith(start: picked) : _hours.copyWith(end: picked));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final h = _hours;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: h.on,
          onChanged: (on) => _set(h.copyWith(on: on)),
          title: Text(
            context.l.quietHours,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
          ),
          subtitle: Text(
            context.l.noNotificationsOnThisDeviceBetween,
            style: TextStyle(color: c.textMuted, height: 1.3),
          ),
        ),
        if (h.on)
          Row(
            children: [
              Text(context.l.from, style: TextStyle(color: c.textMuted)),
              TextButton(onPressed: () => _pick(true), child: Text(h.start.format(context))),
              Text('to', style: TextStyle(color: c.textMuted)),
              TextButton(onPressed: () => _pick(false), child: Text(h.end.format(context))),
            ],
          ),
      ],
    );
  }
}

/// How the app looks: the colour theme, its accent, and the shape of
/// icons, buttons and panels.
class AppearanceSection extends StatefulWidget {
  AppearanceSection({super.key, required this.appearance, AppIconSetter? appIcons})
    : appIcons = appIcons ?? AppIconSetter.forPlatform();

  final Appearance appearance;

  /// Changes the launcher icon; none where the system can't.
  final AppIconSetter? appIcons;

  @override
  State<AppearanceSection> createState() => _AppearanceSectionState();
}

class _AppearanceSectionState extends State<AppearanceSection> {
  late final _accentText = TextEditingController(
    text: switch (widget.appearance.value.customAccent) {
      final color? => hexColor(color),
      null => '',
    },
  );

  @override
  void initState() {
    super.initState();
    widget.appearance.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    widget.appearance.removeListener(_changed);
    _accentText.dispose();
    super.dispose();
  }

  Future<void> _addThemeFile() async {
    final messenger = ScaffoldMessenger.of(context);
    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(label: 'Themes', extensions: ['json'], mimeTypes: ['application/json']),
      ],
    );
    if (file == null) return;
    try {
      final theme = await widget.appearance.addThemeFile(file.path);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            theme == null
                ? 'That isn\'t a theme Miscord can read: it needs a background (or a gradient), foreground and accent.'
                : 'Added ${theme.name}.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Couldn\'t add it: ${errorText(e)}')));
    }
  }

  Future<void> _openThemesFolder() async {
    final dir = await Dirs.themes();
    await dir.create(recursive: true);
    await launchUrl(Uri.directory(dir.path));
  }

  @override
  Widget build(BuildContext context) {
    final appearance = widget.appearance;
    final c = context.colors;
    final s = appearance.value;
    final syncing = s.theme == syncTheme;
    final showing = Theme.of(context).brightness;
    final desktopAccent = appearance.desktop?.value;
    Text detail(String text) => Text(text, style: TextStyle(color: c.textMuted, height: 1.4));

    bool selected(AppTheme theme) =>
        syncing ? theme.id == (theme.brightness == Brightness.dark ? s.darkTheme : s.lightTheme) : theme.id == s.theme;
    void pick(AppTheme theme) {
      if (!syncing) {
        appearance.setTheme(theme.id);
      } else if (theme.brightness == Brightness.dark) {
        appearance.setDarkTheme(theme.id);
      } else {
        appearance.setLightTheme(theme.id);
      }
    }

    Widget gallery(String heading, Brightness brightness) {
      final themes = [
        for (final t in appearance.themes)
          if (t.brightness == brightness) t,
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          _sectionHeading(context, heading, small: true),
          LayoutBuilder(
            builder: (context, constraints) {
              final across = (constraints.maxWidth / 130).floor().clamp(2, 6);
              final width = (constraints.maxWidth - 10 * (across - 1)) / across;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final theme in themes)
                    SizedBox(
                      width: width,
                      child: ThemeChoice(theme: theme, selected: selected(theme), onTap: () => pick(theme)),
                    ),
                ],
              );
            },
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeading(context, 'Appearance'),
        _sectionHeading(context, 'Theme', small: true),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: syncing,
          onChanged: (on) =>
              appearance.setTheme(on ? syncTheme : (showing == Brightness.dark ? s.darkTheme : s.lightTheme)),
          title: Text(
            context.l.syncWithDesktop,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
          ),
          subtitle: detail(
            syncing
                ? 'Dark or light as your desktop is. Pick a theme for each.'
                : 'Turn on to go dark or light with your desktop.',
          ),
        ),
        gallery(syncing ? 'When it\'s dark' : 'Dark', Brightness.dark),
        gallery(syncing ? 'When it\'s light' : 'Light', Brightness.light),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: detail(
                'Add your own themes as JSON files in the themes folder: a name and colours, at least '
                'background, foreground and accent, or a gradient.',
              ),
            ),
            const SizedBox(width: 12),
            TextButton.icon(
              onPressed: _addThemeFile,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(context.l.addThemeFile),
            ),
            if (!Platform.isAndroid && !Platform.isIOS)
              IconButton(
                tooltip: context.l.openThemesFolder,
                onPressed: _openThemesFolder,
                icon: const Icon(Icons.folder_open_rounded, size: 20),
              ),
            IconButton(
              tooltip: context.l.reloadThemes,
              onPressed: appearance.loadThemeFiles,
              icon: const Icon(Icons.refresh_rounded, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _sectionHeading(context, 'Accent colour', small: true),
        RadioGroup<AccentSource>(
          groupValue: s.accent,
          onChanged: (source) {
            if (source != null) {
              appearance.setAccent(source, custom: parseHexColor(_accentText.text.trim()) ?? c.accent);
              if (source == AccentSource.custom && _accentText.text.isEmpty) _accentText.text = hexColor(c.accent);
            }
          },
          child: Column(
            children: [
              RadioListTile<AccentSource>(
                contentPadding: EdgeInsets.zero,
                value: AccentSource.theme,
                title: Text(context.l.theThemes, style: TextStyle(color: c.text)),
              ),
              RadioListTile<AccentSource>(
                contentPadding: EdgeInsets.zero,
                value: AccentSource.desktop,
                enabled: desktopAccent != null,
                title: Text(context.l.yourDesktops, style: TextStyle(color: c.text)),
                subtitle: desktopAccent == null ? detail('Your desktop doesn\'t share an accent colour.') : null,
                secondary: desktopAccent == null ? null : _Dot(color: desktopAccent),
              ),
              RadioListTile<AccentSource>(
                contentPadding: EdgeInsets.zero,
                value: AccentSource.custom,
                title: Text(context.l.yourOwn, style: TextStyle(color: c.text)),
              ),
            ],
          ),
        ),
        if (s.accent == AccentSource.custom)
          Padding(
            padding: const EdgeInsets.only(left: 8, top: 4),
            child: AccentPicker(
              enabled: true,
              value: s.customAccent == null ? null : hexColor(s.customAccent!),
              text: _accentText,
              noneLabel: 'The theme\'s',
              onChanged: (hex) => switch (parseHexColor(hex)) {
                final color? => appearance.setAccent(AccentSource.custom, custom: color),
                null => appearance.setAccent(AccentSource.theme),
              },
            ),
          ),
        if (widget.appIcons case final setter?) ...[
          const SizedBox(height: 20),
          _sectionHeading(context, 'App icon', small: true),
          detail('How Miscord looks in your app menu and launcher.'),
          const SizedBox(height: 12),
          AppIconPicker(setter: setter),
        ],
        const SizedBox(height: 20),
        _sectionHeading(context, 'Shapes', small: true),
        detail('How icons, avatars, buttons and panels are cut, on this device.'),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            // Five across where they fit, otherwise as many as do.
            final across = (constraints.maxWidth / 120).floor().clamp(2, 5);
            final width = (constraints.maxWidth - 10 * (across - 1)) / across;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final (style, name, like) in const [
                  (ShapeStyle.round, 'Round', 'Like Element'),
                  (ShapeStyle.rounded, 'Rounded', 'Like Discord'),
                  (ShapeStyle.squircle, 'Squircle', 'Smooth corners'),
                  (ShapeStyle.clipped, 'Clipped', 'Like Armada'),
                  (ShapeStyle.sharp, 'Sharp', 'Square cut'),
                ])
                  SizedBox(
                    width: width,
                    child: _ShapeChoice(
                      style: style,
                      name: name,
                      like: like,
                      selected: s.shape == style,
                      onTap: () => appearance.setShape(style),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        _sectionHeading(context, 'Chat', small: true),
        detail('How messages are laid out, on this device.'),
        const SizedBox(height: 12),
        const ChatPreview(),
        const SizedBox(height: 12),
        Text(
          context.l.messageDisplay,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
        ),
        RadioGroup<MessageDensity>(
          groupValue: s.density,
          onChanged: (density) {
            if (density != null) appearance.setDensity(density);
          },
          child: Column(
            children: [
              RadioListTile<MessageDensity>(
                contentPadding: EdgeInsets.zero,
                value: MessageDensity.cozy,
                title: Text(context.l.cozy, style: TextStyle(color: c.text)),
                subtitle: detail('Avatars, with names above the messages.'),
              ),
              RadioListTile<MessageDensity>(
                contentPadding: EdgeInsets.zero,
                value: MessageDensity.compact,
                title: Text(context.l.compact, style: TextStyle(color: c.text)),
                subtitle: detail('More on screen: a line each, with the time and name beside it.'),
              ),
            ],
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            context.l.messageHeader,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
          ),
          subtitle: detail(headerSummary(s.header)),
          trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
          onTap: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => MessageHeaderScreen(appearance: appearance))),
        ),
        const SizedBox(height: 8),
        Text(
          context.l.chatFont,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final font in ChatFont.values)
              ChoiceChip(
                label: Text(font.label, style: TextStyle(fontFamily: font.family)),
                selected: s.chatFont == font,
                onSelected: (_) => appearance.setChatFont(font),
              ),
          ],
        ),
        const SizedBox(height: 16),
        const EmojiStyleSetting(),
        const SizedBox(height: 12),
        _SliderSetting(
          label: context.l.chatTextSize,
          value: s.chatTextSize,
          min: chatTextSizes.min,
          max: chatTextSizes.max,
          standard: chatTextSizes.standard,
          onChanged: appearance.setChatTextSize,
        ),
        _SliderSetting(
          label: context.l.spaceBetweenMessageGroups,
          value: s.groupSpacing,
          min: groupSpacings.min,
          max: groupSpacings.max,
          standard: groupSpacings.standard,
          onChanged: appearance.setGroupSpacing,
        ),
        const SizedBox(height: 20),
        _sectionHeading(context, 'Other people\'s flair', small: true),
        detail('What people choose to stand out with. Turned off, it isn\'t shown to you, anywhere in Miscord.'),
        for (final flair in Flair.values)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: s.showsFlair(flair),
            onChanged: (on) => appearance.setFlairShown(flair, on),
            title: Text(flair.label, style: TextStyle(color: c.text)),
            subtitle: detail(flair.detail),
          ),
        const SizedBox(height: 20),
        _sectionHeading(context, 'Accessibility', small: true),
        _SliderSetting(
          label: context.l.saturation,
          detail: 'Less colour everywhere in Miscord: names, roles, themes and pictures.',
          value: s.saturation * 100,
          min: 0,
          max: 100,
          standard: 100,
          step: 5,
          unit: '%',
          onChanged: (v) => appearance.setSaturation(v / 100),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: s.reduceMotion || (MediaQuery.maybeDisableAnimationsOf(context) ?? false),
          // The system's setting can't be overruled from here.
          onChanged: !s.reduceMotion && (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
              ? null
              : appearance.setReduceMotion,
          title: Text(
            context.l.reduceMotion,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
          ),
          subtitle: Text(
            !s.reduceMotion && (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
                ? 'On, because your system asks for less motion.'
                : 'Avatar decorations and other flair stay still, and fewer things slide and fade.',
            style: TextStyle(color: c.textMuted),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: s.effects,
          onChanged: appearance.setEffects,
          title: Text(
            context.l.messageEffects,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
          ),
          subtitle: Text(context.l.confettiSnowAndTheRestPlay, style: TextStyle(color: c.textMuted)),
        ),
        const SizedBox(height: 12),
        Text(
          context.l.channelBackgrounds,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 4),
        Text(context.l.picturesBehindChannelsMessagesSetBy, style: TextStyle(color: c.textMuted)),
        const SizedBox(height: 8),
        FitSegments<ShownBackgrounds>(
          key: const ValueKey('shown-backgrounds'),
          segments: [
            (value: ShownBackgrounds.all, label: 'All', icon: null),
            (value: ShownBackgrounds.mine, label: 'Only mine', icon: null),
            (value: ShownBackgrounds.none, label: 'None', icon: null),
          ],
          selected: s.backgrounds,
          onChanged: appearance.setBackgrounds,
        ),
      ],
    );
  }
}

/// A setting picked on a slider in whole steps of [unit], with its value beside the
/// label and a way back to the standard one.
class _SliderSetting extends StatelessWidget {
  const _SliderSetting({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.standard,
    required this.onChanged,
    this.detail,
    this.step = 1,
    this.unit = 'px',
  });

  final String label;
  final String? detail;
  final double value;
  final double min;
  final double max;
  final double standard;
  final double step;
  final String unit;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
              ),
            ),
            Text('${value.round()}$unit', style: TextStyle(color: c.textMuted)),
            if (value != standard) TextButton(onPressed: () => onChanged(standard), child: Text(context.l.reset)),
          ],
        ),
        if (detail != null) Text(detail!, style: TextStyle(color: c.textMuted)),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: ((max - min) / step).round(),
          label: '${value.round()}$unit',
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// A theme as a little window of Miscord in its colours: the rail, the
/// channel list with the selected channel, and messages beside an accent
/// button.
class ThemeChoice extends StatelessWidget {
  const ThemeChoice({super.key, required this.theme, required this.selected, required this.onTap});

  final AppTheme theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = theme.colors;
    final shapes = context.shapes;
    Widget line(double width, Color color) => Container(
      width: width,
      height: 5,
      margin: const EdgeInsets.only(bottom: 4),
      decoration: ShapeDecoration(color: color, shape: shapes.control(3)),
    );
    return Semantics(
      selected: selected,
      button: true,
      label: '${theme.name} theme',
      child: Material(
        color: c.sidebar,
        shape: shapes.surface().copyWith(side: BorderSide(color: selected ? c.accent : c.border, width: 2)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 64,
                child: CustomPaint(
                  painter: switch (t.wash) {
                    final wash? => WashPainter(wash.colors),
                    null => null,
                  },
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: 14,
                        color: t.railFill,
                        padding: const EdgeInsets.only(top: 6),
                        alignment: Alignment.topCenter,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: ShapeDecoration(color: t.accent, shape: shapes.icon(8)),
                        ),
                      ),
                      Container(
                        width: 30,
                        color: t.sidebarFill,
                        padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [line(18, t.textFaint), line(22, t.selected), line(16, t.textFaint)],
                        ),
                      ),
                      Expanded(
                        child: Container(
                          color: t.chatFill,
                          padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              line(28, t.text),
                              line(44, t.textMuted),
                              line(20, t.link),
                              const Spacer(),
                              Row(
                                children: [
                                  Expanded(child: line(double.infinity, t.panel)),
                                  const SizedBox(width: 4),
                                  line(12, t.accent),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                child: Text(
                  theme.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One shape style, drawn in its own shapes: a server icon, an avatar and
/// a button.
class _ShapeChoice extends StatelessWidget {
  const _ShapeChoice({
    required this.style,
    required this.name,
    required this.like,
    required this.selected,
    required this.onTap,
  });

  final ShapeStyle style;
  final String name;
  final String like;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shapes = MiscordShapes(style);
    return Semantics(
      selected: selected,
      button: true,
      label: '$name shapes',
      child: Material(
        color: c.sidebar,
        shape: shapes.surface().copyWith(side: BorderSide(color: selected ? c.accent : c.border, width: 2)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: ShapeDecoration(color: c.accent, shape: shapes.icon(36, active: true)),
                      child: Icon(Icons.videogame_asset_rounded, size: 20, color: c.onAccent),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: ShapeDecoration(color: c.online, shape: shapes.avatar(28)),
                      alignment: Alignment.center,
                      child: const Text(
                        'S',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  height: 24,
                  width: 72,
                  decoration: ShapeDecoration(color: c.elevated, shape: shapes.control(6)),
                ),
                const SizedBox(height: 10),
                Text(
                  name,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w700),
                ),
                Text(like, style: TextStyle(color: c.textMuted, fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What reading, typing and links tell other people and the homeserver.
class PrivacySection extends StatefulWidget {
  const PrivacySection({super.key, required this.client, this.webPages = const WebPages()});

  final MiscordClient client;

  /// Whether the sites' own players can play here (web_player.dart).
  final WebPages webPages;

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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.couldntChangeIt(errorText(e)))));
    }
  }

  PrivacySettings _with({bool? readReceipts, bool? typing, PreviewLinks? linkPreviews, SendHistory? sendHistory}) =>
      PrivacySettings(
        readReceipts: readReceipts ?? _settings.readReceipts,
        typing: typing ?? _settings.typing,
        linkPreviews: linkPreviews ?? _settings.linkPreviews,
        sendHistory: sendHistory ?? _settings.sendHistory,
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
        AppLockSettings(),
        if (Theme.of(context).platform == TargetPlatform.android)
          ValueListenableBuilder(
            valueListenable: secureScreen,
            builder: (context, on, _) => SwitchListTile(
              key: const ValueKey('secure-screen'),
              contentPadding: EdgeInsets.zero,
              value: on,
              onChanged: (on) => setSecureScreen(on),
              title: title('Screen security'),
              subtitle: detail(
                'No screenshots or screen recordings of Miscord, and a blank card for it in the app switcher.',
              ),
            ),
          ),
        if (Theme.of(context).platform case TargetPlatform.android || TargetPlatform.iOS)
          ValueListenableBuilder(
            valueListenable: incognitoKeyboard,
            builder: (context, on, _) => SwitchListTile(
              key: const ValueKey('incognito-keyboard'),
              contentPadding: EdgeInsets.zero,
              value: on,
              onChanged: (on) => setIncognitoKeyboard(on),
              title: title('Incognito keyboard'),
              subtitle: detail(
                'Asks the keyboard not to learn from or suggest what you type in messages and searches. Most '
                'keyboards go along with it.',
              ),
            ),
          ),
        ValueListenableBuilder(
          valueListenable: blurStrangerPictures,
          builder: (context, on, _) => SwitchListTile(
            key: const ValueKey('blur-strangers'),
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setBlurStrangerPictures(on),
            title: title('Blur pictures from strangers'),
            subtitle: detail(
              'In DMs from people you share no server with, pictures and videos stay blurred till you tap them. '
              'Kept on this device.',
            ),
          ),
        ),
        const SizedBox(height: 8),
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
        ValueListenableBuilder(
          valueListenable: showReadReceipts,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setShowReadReceipts(on),
            title: title('Show read receipts'),
            subtitle: detail(
              'Little faces beside messages show who has read up to there. Just on this device; it doesn\'t '
              'change what others see of you.',
            ),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _settings.typing,
          onChanged: (on) => _set(_with(typing: on)),
          title: title('Show when you\'re typing'),
          subtitle: detail('Others see "typing…" while you write a message.'),
        ),
        ListenableBuilder(
          listenable: Listenable.merge([gifsEnabled, chosenGifProvider]),
          builder: (context, _) {
            final on = gifsEnabled.value;
            final provider = gifProvider;
            final available = availableGifProviders;
            final what = provider == null
                ? 'See the GIFs others send.'
                : 'Search GIFs and stickers, and see the ones others send. What you search for goes to '
                      '${provider.label}.';

            return Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: on,
                  onChanged: (on) => setGifsEnabled(on),
                  title: title(available.length == 1 ? 'GIFs from ${provider!.label}' : 'GIFs'),
                  subtitle: detail(
                    '$what The site a GIF comes from sees your device\'s address when it loads. Turned off, GIFs '
                    'show as links.',
                  ),
                ),
                if (on && provider != null && available.length > 1)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: title('Search GIFs on'),
                    trailing: DropdownButton<GifProvider>(
                      key: const ValueKey('gif-provider'),
                      value: provider,
                      onChanged: (p) {
                        if (p != null) setGifProvider(p);
                      },
                      items: [for (final p in available) DropdownMenuItem(value: p, child: Text(p.label))],
                    ),
                  ),
              ],
            );
          },
        ),
        ValueListenableBuilder(
          valueListenable: codeCardsEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setCodeCardsEnabled(on),
            title: title('Cards for links to code'),
            subtitle: detail(
              'Issues, pull requests, commits and lines of code on GitHub, GitLab and Codeberg show as cards. '
              'Miscord asks the site about each link itself, so it sees your device\'s address and the link.',
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: linkedMediaEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setLinkedMediaEnabled(on),
            title: title('Play linked videos and songs'),
            subtitle: detail(
              'Links straight to a video or audio file (.mp4, .webm, .mp3…) get a player in the message. '
              'Nothing is fetched until you press play; then the site sees your device\'s address.',
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: cardVideosAutoplay,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setCardVideosAutoplay(on),
            title: title('Play videos in posts by themselves'),
            subtitle: detail(
              'Videos play once and GIFs loop, without sound, while they\'re on screen; tap one for sound. Store trailers wait for play. '
              'Off, nothing is fetched until you press play.',
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: blueskyPostsEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setBlueskyPostsEnabled(on),
            title: title('Bluesky posts'),
            subtitle: detail(
              'Links to Bluesky posts show the post, its pictures and video. '
              'Miscord asks Bluesky about each link itself, so it sees your device\'s address and the link.',
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: fediversePostsEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setFediversePostsEnabled(on),
            title: title('Fediverse posts: Mastodon, Lemmy, Misskey, Pixelfed, PeerTube'),
            subtitle: detail(
              'Links to posts on Mastodon, Lemmy, PieFed, Misskey, Pixelfed and servers like them, and to PeerTube videos, '
              'show the post, its pictures and video. '
              'Miscord asks the post\'s server about each link itself, so it sees your device\'s address and the link.',
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: streamableEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setStreamableEnabled(on),
            title: title('Streamable videos'),
            subtitle: detail(
              'Links to Streamable videos play in the message. '
              'Miscord asks Streamable about each link itself, so it sees your device\'s address and the link.',
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: embedCardsEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setEmbedCardsEnabled(on),
            title: title('YouTube, Vimeo, TikTok, Twitch, Medal, Spotify, SoundCloud and Bandcamp'),
            subtitle: detail(
              'Links show the video or song\'s picture, title and who made it; play opens it on the site. '
              'Miscord asks the site about each link itself, so it sees your device\'s address and the link.',
            ),
          ),
        ),
        FutureBuilder<bool>(
          future: widget.webPages.available(),
          builder: (context, can) => can.data != true
              ? const SizedBox.shrink()
              : ValueListenableBuilder(
                  valueListenable: embedCardsEnabled,
                  builder: (context, cardsOn, _) => ValueListenableBuilder(
                    valueListenable: embedPlayers,
                    builder: (context, on, _) => SwitchListTile(
                      key: const ValueKey('embed-players'),
                      contentPadding: const EdgeInsets.only(left: 16),
                      value: on,
                      onChanged: cardsOn ? (on) => setEmbedPlayers(on) : null,
                      title: title('Play them in Miscord'),
                      subtitle: detail(
                        'Play starts the site\'s own player in the message instead of opening the site. The site '
                        'sees your device\'s address, as it would in a browser; nothing it stores is kept from one '
                        'play to the next.',
                      ),
                    ),
                  ),
                ),
        ),
        ValueListenableBuilder(
          valueListenable: xPostsEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setXPostsEnabled(on),
            title: title('X (Twitter) posts'),
            subtitle: detail(
              'Links to X posts show who wrote them and what they say. '
              'Miscord asks about each link itself, so whoever it asks sees your device\'s address and the link.',
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: xPostsEnabled,
          builder: (context, xOn, _) => ValueListenableBuilder(
            valueListenable: xViaFxTwitter,
            builder: (context, on, _) => SwitchListTile(
              contentPadding: const EdgeInsets.only(left: 16),
              value: on,
              onChanged: xOn ? (on) => setXViaFxTwitter(on) : null,
              title: title('Pictures and video through FxTwitter'),
              subtitle: detail(
                'X only shares a post\'s text for free. FxTwitter, a third-party service, has its pictures, video and '
                'counts, so Miscord asks it first; off, only X is asked.',
              ),
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: instagramPostsEnabled,
          builder: (context, on, _) => SwitchListTile(
            key: const ValueKey('instagram-posts'),
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setInstagramPostsEnabled(on),
            title: title('Instagram posts'),
            subtitle: detail(
              'Links to Instagram posts and reels show who posted them, the caption, pictures and video, from the page '
              'Instagram makes for other sites to show a post on. Miscord asks Instagram about each link itself, so '
              'Instagram sees your device\'s address and the link.',
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: tumblrPostsEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setTumblrPostsEnabled(on),
            title: title('Tumblr posts'),
            subtitle: detail(
              'Links to Tumblr posts show the post, its pictures and video. '
              'Miscord asks Tumblr about each link itself, so it sees your device\'s address and the link.',
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: artCardsEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setArtCardsEnabled(on),
            title: title('Pinterest, DeviantArt and pixiv'),
            subtitle: detail(
              'Links to pins and artwork show the picture, its title and who made it. '
              'Miscord asks the site about each link itself, so it sees your device\'s address and the link.',
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: artCardsEnabled,
          builder: (context, artOn, _) => ValueListenableBuilder(
            valueListenable: pixivViaProxy,
            builder: (context, on, _) => SwitchListTile(
              key: const ValueKey('pixiv-proxy'),
              contentPadding: const EdgeInsets.only(left: 16),
              value: on,
              onChanged: artOn ? (on) => setPixivViaProxy(on) : null,
              title: title('pixiv pictures through pixiv.re'),
              subtitle: detail(
                'pixiv only shows its pictures on its own pages. pixiv.re, a third-party service, fetches them for '
                'other apps, so it sees your device\'s address and the picture; off, pixiv cards have no pictures.',
              ),
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: storeCardsEnabled,
          builder: (context, on, _) => SwitchListTile(
            key: const ValueKey('store-cards'),
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setStoreCardsEnabled(on),
            title: title('Game stores'),
            subtitle: detail(
              'Links to games on Steam, Epic, GOG, Xbox, PlayStation, Nintendo, Humble, itch.io and GamersGate show '
              'the price where you are, a sale and when it ends, the reviews and where it plays. Miscord asks the '
              'store about each link itself, so it sees your device\'s address and the link.',
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: appCardsEnabled,
          builder: (context, on, _) => SwitchListTile(
            key: const ValueKey('app-cards'),
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setAppCardsEnabled(on),
            title: title('App stores'),
            subtitle: detail(
              'Links to apps on the App Store, Flathub, the Snap Store, F-Droid, IzzyOnDroid, Homebrew, the AUR, '
              'Open VSX and JetBrains Marketplace show the app\'s icon, who makes it, its version, rating and '
              'screenshots, and how to install it. Miscord asks the store about each link itself, so it sees your '
              'device\'s address and the link. Microsoft Store apps come with the game stores.',
            ),
          ),
        ),
        const SizedBox(height: 8),
        detail(
          'Reddit and Imgur only answer apps with a key of their own. Bring yours and their posts show as cards '
          'too, asked from your device with your key; without one, their links get the ordinary preview.',
        ),
        _SiteKeyTile(
          site: 'Reddit',
          label: context.l.redditAppId,
          stored: redditClientId,
          onSave: setRedditClientId,
          help:
              'Make an "installed app" at reddit.com/prefs/apps (any redirect address will do) and paste the ID shown '
              'under its name. Installed apps have no secret. Reddit may ask you to apply for API access first.',
        ),
        _SiteKeyTile(
          site: 'Imgur',
          label: context.l.imgurClientId,
          stored: imgurClientId,
          onSave: setImgurClientId,
          help:
              'Register an application at api.imgur.com/oauth2/addclient ("without a callback URL" is fine) and paste '
              'its Client ID. The client secret isn\'t needed.',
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
        const SizedBox(height: 16),
        _sectionHeading(context, 'Who can invite you', small: true),
        InviteRulesSection(client: widget.client),
        const SizedBox(height: 16),
        _sectionHeading(context, 'Encryption', small: true),
        VerifiedSessionsOnlyTile(client: widget.client),
        const SizedBox(height: 16),
        _sectionHeading(context, 'Blocked people', small: true),
        ValueListenableBuilder(
          valueListenable: blocking,
          builder: (context, blocked, _) => blocked.isEmpty
              ? detail('Nobody. Block someone from their profile, the member list or one of their messages.')
              : Column(
                  children: [
                    for (final userId in [...blocked]..sort())
                      ListTile(
                        key: ValueKey('blocked-$userId'),
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.block_rounded, color: c.textMuted),
                        title: title(userId),
                        trailing: TextButton(
                          onPressed: () => toggleBlock(context, userId, userId),
                          child: Text(context.l.unblock),
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 16),
        _sectionHeading(context, 'History for newcomers', small: true),
        detail(
          'Someone who joins a channel after you can\'t read what was said before. Their Miscord asks the people who '
          'were there for it, and yours can send it: only for channels that share history with new members, and only '
          'to a device its owner has verified.',
        ),
        RadioGroup<SendHistory>(
          groupValue: _settings.sendHistory,
          onChanged: (h) {
            if (h != null) _set(_with(sendHistory: h));
          },
          child: Column(
            children: [
              for (final (value, label, text) in const [
                (
                  SendHistory.automatically,
                  'Send it automatically',
                  'The earlier messages open for them by themselves.',
                ),
                (SendHistory.askFirst, 'Ask me first', 'You\'re asked who wants which channel\'s history.'),
                (SendHistory.never, 'Never', 'They\'ll have to ask someone else who was there.'),
              ])
                RadioListTile<SendHistory>(
                  key: ValueKey('send-history-${value.name}'),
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

/// Opening Miscord at login, and closing it to the system tray, as
/// Discord's Linux settings.
class TraySection extends StatefulWidget {
  const TraySection({super.key, this.autostart, this.live});

  /// For tests: where the login entry goes, and whether there's a tray.
  final Autostart? autostart;
  final ValueListenable<bool>? live;

  @override
  State<TraySection> createState() => _TraySectionState();
}

final _noTray = ValueNotifier(false);

class _TraySectionState extends State<TraySection> {
  late final _autostart = widget.autostart ?? Autostart();
  ({bool atLogin, bool hidden})? _start;

  @override
  void initState() {
    super.initState();
    _autostart.read().then((s) {
      if (mounted) setState(() => _start = s);
    });
  }

  Future<void> _setStart({bool? atLogin, bool? hidden}) async {
    final before = _start ?? (atLogin: false, hidden: false);
    final after = (atLogin: atLogin ?? before.atLogin, hidden: hidden ?? before.hidden);
    setState(() => _start = after);
    try {
      await _autostart.write(atLogin: after.atLogin, hidden: after.hidden);
    } catch (e) {
      if (!mounted) return;
      setState(() => _start = before);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.couldntChangeIt(errorText(e)))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Text title(String text) => Text(
      text,
      style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
    );
    Text detail(String text) => Text(text, style: TextStyle(color: c.textMuted, height: 1.3));
    final start = _start;
    final live = widget.live ?? Tray.instance?.live ?? _noTray;
    return ValueListenableBuilder(
      valueListenable: live,
      builder: (context, tray, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeading(context, 'Startup'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: start?.atLogin ?? false,
            onChanged: start == null ? null : (on) => _setStart(atLogin: on),
            title: title('Open Miscord when you log in'),
            subtitle: detail('So messages and calls reach you without opening it.'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: start?.hidden ?? false,
            onChanged: start?.atLogin ?? false ? (on) => _setStart(hidden: on) : null,
            title: title('Start in the tray'),
            subtitle: detail(
              tray
                  ? 'When it opens at login, Miscord waits in the system tray instead of opening a window.'
                  : 'When it opens at login, Miscord waits in the system tray instead of opening a window, '
                        'once there\'s a tray.',
            ),
          ),
          const SizedBox(height: 16),
          _sectionHeading(context, 'System tray', small: true),
          ValueListenableBuilder(
            valueListenable: closeToTray,
            builder: (context, on, _) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: on,
              onChanged: setCloseToTray,
              title: title('Close to the tray'),
              subtitle: detail(
                'Closing the window keeps Miscord running in the system tray, for notifications and calls. '
                'Quit from the tray\'s menu.',
              ),
            ),
          ),
          if (!tray)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: c.textFaint),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(context.l.theresNoSystemTrayHereSo, style: TextStyle(color: c.textFaint, height: 1.3)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// How files are sent.
class UploadSection extends StatefulWidget {
  const UploadSection({super.key});

  @override
  State<UploadSection> createState() => _UploadSectionState();
}

class _UploadSectionState extends State<UploadSection> {
  bool _compress = false;

  @override
  void initState() {
    super.initState();
    compressPictures().then((on) {
      if (mounted) setState(() => _compress = on);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeading(context, 'Uploads'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _compress,
          onChanged: (on) {
            setState(() => _compress = on);
            setCompressPictures(on);
          },
          title: Text(
            context.l.sendSmallerPictures,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
          ),
          subtitle: Text(context.l.bigPhotosGoAsASmaller, style: TextStyle(color: c.textMuted, height: 1.3)),
        ),
      ],
    );
  }
}

/// Where downloads go, on Android.
class DownloadSection extends StatefulWidget {
  const DownloadSection({super.key});

  @override
  State<DownloadSection> createState() => _DownloadSectionState();
}

class _DownloadSectionState extends State<DownloadSection> {
  DownloadPlace? _place;
  String? _folder;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final chosen = await downloadPlace();
    String? folder;
    if (chosen case (DownloadPlace.folder, final tree?)) folder = await downloadFolderName(tree);
    if (!mounted) return;
    setState(() {
      _place = chosen?.$1;
      _folder = folder;
    });
  }

  Future<void> _choose(DownloadPlace place) async {
    String? tree;
    if (place == DownloadPlace.folder) {
      final picked = await pickDownloadFolder();
      if (picked == null) return;
      tree = picked.tree;
    }
    await setDownloadPlace(place, tree: tree);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget option(DownloadPlace place, String title, String subtitle) => RadioListTile<DownloadPlace>(
      contentPadding: EdgeInsets.zero,
      value: place,
      title: Text(
        title,
        style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
      ),
      subtitle: Text(subtitle, style: TextStyle(color: c.textMuted, height: 1.3)),
    );
    final folder = _place == DownloadPlace.folder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeading(context, 'Downloads'),
        if (_place == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(context.l.notChosenYetMiscordAsksOn, style: TextStyle(color: c.textMuted, height: 1.3)),
          ),
        RadioGroup<DownloadPlace>(
          groupValue: _place,
          onChanged: (place) {
            if (place != null) _choose(place);
          },
          child: Column(
            children: [
              option(
                DownloadPlace.downloads,
                'Download/Miscord',
                'In your Downloads, where your file manager finds them',
              ),
              option(
                DownloadPlace.folder,
                'A folder you pick',
                !folder
                    ? 'Every download goes there'
                    : _folder == null
                    ? 'The folder is gone, or Miscord may no longer use it: pick another'
                    : 'Now: $_folder',
              ),
              option(DownloadPlace.ask, 'Ask each time', 'Choose the place for every file'),
            ],
          ),
        ),
        if (folder)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _choose(DownloadPlace.folder),
              icon: const Icon(Icons.folder_open_rounded, size: 18),
              label: Text(context.l.pickAnotherFolder),
            ),
          ),
      ],
    );
  }
}

/// Spelling and grammar in the message box.
class SpellingSection extends StatefulWidget {
  const SpellingSection({super.key});

  @override
  State<SpellingSection> createState() => _SpellingSectionState();
}

class _SpellingSectionState extends State<SpellingSection> {
  List<String> _languages = const [];
  bool _grammar = false;

  @override
  void initState() {
    super.initState();
    if (checksHere) _find();
  }

  Future<void> _find() async {
    try {
      final (languages, grammar) = (await spellingLanguages(), await grammarAvailable());
      if (mounted) {
        setState(() {
          _languages = languages;
          _grammar = grammar;
        });
      }
    } catch (e) {
      debugPrint('spelling: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Text title(String text) => Text(
      text,
      style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
    );
    Text detail(String text) => Text(text, style: TextStyle(color: c.textMuted, height: 1.3));
    return ValueListenableBuilder(
      valueListenable: spellingSettings,
      builder: (context, settings, _) {
        final noDictionaries = checksHere && _languages.isEmpty;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sectionHeading(context, 'Spelling'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: settings.spelling && !noDictionaries,
              onChanged: noDictionaries ? null : (on) => setSpellingSettings(settings.copyWith(spelling: on)),
              title: title('Check spelling'),
              subtitle: detail(
                !checksHere
                    ? 'Misspelled words are underlined as you type, by your keyboard\'s spell checker.'
                    : noDictionaries
                    ? 'No dictionaries are installed. Install Hunspell dictionaries for your language (often a '
                          'package called hunspell-en or similar), then restart Miscord.'
                    : 'Misspelled words are underlined in red as you type; right-click one for suggestions.',
              ),
            ),
            if (checksHere && _languages.length > 1)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: title('Language'),
                trailing: DropdownButton<String?>(
                  value: _languages.contains(settings.language) ? settings.language : null,
                  onChanged: (l) => setSpellingSettings(settings.copyWith(language: () => l)),
                  items: [
                    DropdownMenuItem(value: null, child: Text(context.l.systemLanguage)),
                    for (final l in _languages) DropdownMenuItem(value: l, child: Text(l.replaceAll('_', '-'))),
                  ],
                ),
              ),
            if (checksHere)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: settings.grammar && _grammar,
                onChanged: _grammar ? (on) => setSpellingSettings(settings.copyWith(grammar: on)) : null,
                title: title('Check grammar'),
                subtitle: detail(
                  _grammar
                      ? 'Grammar and style are underlined in blue, by Harper, in English. It runs on this '
                            'computer; nothing is sent anywhere.'
                      : 'Install Harper (harper-ls) to have grammar checked too, in English. It runs on this '
                            'computer; nothing is sent anywhere.',
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The log, for sending along with a problem: in a message, from any
/// device; through the share sheet on phones; or found in its folder on
/// desktops.
/// What a log is called when it's sent or saved.
@visibleForTesting
String logFileName(String platform, DateTime now) {
  String two(int n) => '$n'.padLeft(2, '0');
  return 'miscord-log-$platform-${now.year}-${two(now.month)}-${two(now.day)}-'
      '${two(now.hour)}${two(now.minute)}${two(now.second)}.txt';
}

class LogSection extends StatelessWidget {
  const LogSection({super.key, this.path});

  /// Where the log is; by default, where Miscord keeps it.
  final String? path;

  /// The log as a file to attach, named for the device and the moment, so
  /// saved logs don't replace each other: `miscord-log-android-2026-12-01-114512.txt`.
  static Future<PendingUpload> _attachment(String path) async {
    final name = logFileName(Platform.operatingSystem, DateTime.now());
    return PendingUpload.bytes(await File(path).readAsBytes(), name: name);
  }

  /// Opens "Share to" with the log attached, to send to whoever's helping.
  static Future<void> _sendInMessage(String path) async =>
      IncomingHub.instance.deliver(IncomingShare(files: [await _attachment(path)]));

  static Future<void> _share(String path) async {
    final log = await _attachment(path);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(log.bytes!, name: log.name, mimeType: 'text/plain')],
        fileNameOverrides: [log.name],
        subject: 'Miscord log',
        sharePositionOrigin: shareOrigin(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    var path = this.path;
    try {
      path ??= logFilePath();
    } catch (e) {
      debugPrint('log: $e');
    }
    if (path == null) return const SizedBox.shrink();
    final log = path;
    final c = context.colors;
    final phone = Platform.isAndroid || Platform.isIOS;
    void failed(Object e) =>
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.couldntReadTheLog(errorText(e)))));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeading(context, 'Troubleshooting'),
        Text(context.l.miscordKeepsALogOfWhat, style: TextStyle(color: c.textMuted, height: 1.3)),
        const SizedBox(height: 8),
        if (!phone) ...[
          SelectableText(
            log,
            style: TextStyle(color: c.text, fontFamily: 'monospace', fontSize: 13),
          ),
          const SizedBox(height: 8),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => _sendInMessage(log).catchError(failed),
              icon: const Icon(Icons.send_rounded, size: 18),
              label: Text(context.l.sendInAMessage),
            ),
            if (phone)
              OutlinedButton.icon(
                onPressed: () => _share(log).catchError(failed),
                icon: const Icon(Icons.share_rounded, size: 18),
                label: Text(context.l.share),
              )
            else ...[
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.file(File(log).parent.path)),
                icon: const Icon(Icons.folder_open_rounded, size: 18),
                label: Text(context.l.openFolder),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: log));
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.pathCopied)));
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: Text(context.l.copyPath),
              ),
            ],
          ],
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
      padding: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        tileColor: c.sidebar,
        shape: context.shapes.surface(),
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
      title: context.l.account,
      subtitle: context.l.emailAndPasswordOnYourHomeservers,
      external: true,
      onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
    );
  }
}

/// Deleting the account, said plainly first.
class _DeleteAccountTile extends StatelessWidget {
  const _DeleteAccountTile({required this.client, required this.onDeleted});

  final MiscordClient client;
  final VoidCallback onDeleted;

  Future<void> _delete(BuildContext context) async {
    final page = await client.accountPage(page: AccountPage.account);
    if (!context.mounted) return;
    final outcome = await showDialog<DeleteAccountOutcome>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DeleteAccountDialog(
        userId: client.userId() ?? '',
        onServicePage: page != null,
        delete: (password, erase) => client.deleteAccount(password: password, erase: erase),
        open: (url) => launchUrl(url, mode: LaunchMode.externalApplication),
      ),
    );
    if (!context.mounted) return;
    switch (outcome) {
      case DeleteAccountOutcome.deleted:
        Navigator.of(context).popUntil((route) => route.isFirst);
        onDeleted();
      case DeleteAccountOutcome.onAccountPage:
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.finishOnYourAccountPageMiscord)));
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => _LinkTile(
    icon: Icons.person_remove_outlined,
    title: context.l.deleteAccount,
    subtitle: context.l.forGoodWhatGoesAndWhat,
    onTap: () => _delete(context),
  );
}

Widget _sectionHeading(BuildContext context, String text, {bool small = false}) {
  // Already the page's title.
  if (!small && context.dependOnInheritedWidgetOfExactType<_PageTitle>()?.title == text) {
    return const SizedBox.shrink();
  }
  return _headingText(context, text, small: small);
}

Widget _headingText(BuildContext context, String text, {bool small = false}) => Padding(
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

/// Appearance → Emoji: the device's own, or a set downloaded when picked.
/// Says so when the device's own aren't in colour.
class EmojiStyleSetting extends StatefulWidget {
  const EmojiStyleSetting({super.key});

  @override
  State<EmojiStyleSetting> createState() => _EmojiStyleSettingState();
}

class _EmojiStyleSettingState extends State<EmojiStyleSetting> {
  /// Whether the device's own emoji come out in colour; null until known.
  bool? _systemInColour;

  @override
  void initState() {
    super.initState();
    if (emojiStyle.value == EmojiStyle.system) _check();
  }

  Future<void> _check() async {
    try {
      final colour = await emojiInColour();
      if (mounted) setState(() => _systemInColour = colour);
    } catch (e) {
      debugPrint('emoji colour: $e');
    }
  }

  Future<void> _pick(EmojiStyle style) async {
    try {
      await setEmojiStyle(style);
      if (style == EmojiStyle.system) await _check();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.l.couldntGetThoseEmoji(errorText(e)))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: Listenable.merge([emojiStyle, emojiDownload]),
      builder: (context, _) {
        final picked = emojiStyle.value;
        final progress = emojiDownload.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l.emoji,
              style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 2),
            Text(context.l.howEmojiLookToYouOthers, style: TextStyle(color: c.textMuted, fontSize: 13)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final style in EmojiStyle.values)
                  ChoiceChip(
                    label: Text(style == EmojiStyle.system ? style.label : '${style.label} · ${style.megabytes} MB'),
                    selected: picked == style,
                    onSelected: progress != null ? null : (_) => _pick(style),
                  ),
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: progress, color: c.accent, backgroundColor: c.elevated),
            ],
            if (picked == EmojiStyle.system && _systemInColour == false) ...[
              const SizedBox(height: 8),
              Text(context.l.thisDevicesEmojiArentAllIn, style: TextStyle(color: c.textMuted, fontSize: 13)),
            ],
          ],
        );
      },
    );
  }
}

/// A site's key that the user brings: whether there's one, and a dialog to
/// paste or take it out.
class _SiteKeyTile extends StatelessWidget {
  const _SiteKeyTile({
    required this.site,
    required this.label,
    required this.stored,
    required this.onSave,
    required this.help,
  });

  final String site;
  final String label;
  final ValueNotifier<String?> stored;
  final Future<void> Function(String?) onSave;
  final String help;

  Future<void> _edit(BuildContext context) async {
    final field = TextEditingController(text: stored.value ?? '');
    final saved = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(label),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(help, style: TextStyle(color: dialog.colors.textMuted, height: 1.4)),
              const SizedBox(height: 12),
              TextField(
                controller: field,
                autofocus: true,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(labelText: label),
                onSubmitted: (value) => Navigator.pop(dialog, value),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: Text(context.l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(dialog, field.text), child: Text(context.l.save)),
        ],
      ),
    );
    field.dispose();
    if (saved != null) await onSave(saved);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ValueListenableBuilder(
      valueListenable: stored,
      builder: (context, value, _) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        subtitle: Text(
          value == null ? 'Not set: $site links get the ordinary preview' : 'Set: $site posts show as cards',
          style: TextStyle(color: c.textMuted),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (value != null) TextButton(onPressed: () => onSave(null), child: Text(context.l.remove2)),
            TextButton(onPressed: () => _edit(context), child: Text(value == null ? 'Add' : 'Change')),
          ],
        ),
      ),
    );
  }
}
