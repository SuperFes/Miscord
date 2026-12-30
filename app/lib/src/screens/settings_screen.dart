import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../event_reminders.dart';
import '../l10n.dart';
import '../settings_search.dart';
import '../away.dart';
import '../widgets/close_settings.dart';
import '../widgets/sound_scheme_settings.dart';
import '../widgets/away_settings.dart';
import '../widgets/chat_apps_settings.dart';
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
import '../widgets/link_device_dialog.dart';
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
        embedSites,
        embedSitesOff,
        setEmbedSite,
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
import '../problem_reports.dart';
import '../widgets/problem_reports_view.dart' show showLogReport;
import 'account_data.dart';
import 'handover.dart';
import 'linked_accounts.dart';
import '../merged_dms.dart';
import '../share_origin.dart';
import '../widgets/fit_segments.dart';
import '../widgets/identity_warnings.dart' show VerifiedSessionsOnlyTile;
import '../widgets/invite_rules.dart';
import '../window_title.dart';
import '../timeline/transcripts.dart';
import '../connections.dart';
import '../limits.dart';
import '../sailfish.dart' show isSailfish;
import '../streamer_mode.dart';
import '../widgets/streamer_mode_settings.dart';
import '../widgets/data_saver_settings.dart';
import '../widgets/read_aloud_settings.dart';

/// User settings: profile, emoji, sessions, notifications and privacy.
class SettingsScreen extends StatefulWidget {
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
    this.meetings,
    this.onSignOut,
  });

  /// Signs this account out of this device, once asked to be sure.
  final VoidCallback? onSignOut;

  /// Our status from the calendar, told when its settings change.
  final MeetingStatus? meetings;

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

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _search = TextEditingController();
  String _query = '';

  ModalRoute<Object?>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    settingsOpenedAt(_route);
  }

  @override
  void dispose() {
    settingsClosedAt(_route);
    _search.dispose();
    super.dispose();
  }

  /// Phones scan codes from Settings; computers show theirs, in Sessions.
  static bool get _onPhone => !kIsWeb && (Platform.isAndroid || Platform.isIOS || isSailfish);

  /// Signed in through its server's page, so it can link a new device.
  static bool _canLink(MiscordClient client) {
    try {
      return client.canLinkDevices();
    } catch (_) {
      return false;
    }
  }

  /// Opens a page of settings under this one.
  static void _open(BuildContext context, String title, List<Widget> children) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SettingsPage(title: title, children: children),
    ),
  );

  /// The pages this device shows, in order, with how each opens.
  Map<SettingsPlace, SettingsPlaceInfo> _places(BuildContext context) {
    final appearance = AppearanceScope.maybeOf(context);
    final widget = this.widget;
    final client = widget.client;
    final recovery = widget.recovery;
    final accounts = widget.accounts;
    final onVerify = widget.onVerify;
    return {
      if (widget.onEditProfile case final onEdit?)
        SettingsPlace.profile: SettingsPlaceInfo(
          icon: Icons.badge_outlined,
          title: context.l.profile,
          subtitle: context.l.nameAvatarBannerAccentColourStatus,
          open: onEdit,
        ),
      if (widget.onManageEmoji case final onEmoji?)
        SettingsPlace.emoji: SettingsPlaceInfo(
          icon: Icons.emoji_emotions_outlined,
          title: context.l.yourEmoji,
          subtitle: context.l.customEmojiAndStickersYouCan,
          open: onEmoji,
        ),
      // Phones scan the code a new device shows, as Discord's settings do.
      if (_onPhone)
        SettingsPlace.scanCode: SettingsPlaceInfo(
          icon: Icons.qr_code_scanner_rounded,
          title: context.l.scanAQrCode,
          subtitle: context.l.scanAQrCodeSubtitle,
          // Where this device can't link others, it says why.
          open: () => _canLink(client)
              ? showDialog<bool>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => LinkDeviceDialog(start: client.linkDevice, scanFirst: true),
                )
              : showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    backgroundColor: context.colors.sidebar,
                    title: Text(context.l.scanAQrCode),
                    content: Text(context.l.linkNeedsBrowserSignIn),
                    actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.ok))],
                  ),
                ),
        ),
      SettingsPlace.activity: SettingsPlaceInfo(
        icon: Icons.headphones_rounded,
        title: context.l.activity,
        subtitle: context.l.shareWhatYoureListeningToAnd,
        open: () => _open(context, 'Activity', [
          ActivitySettings(
            account: ClientAccountSettings(client, activitySettingsKind),
            programs: Platform.isLinux || Platform.isWindows ? runningPrograms : null,
            servers: () => activityServers(client),
            obs: Platform.isLinux || Platform.isWindows ? obsControls(client) : null,
          ),
          // Phones don't see what other apps play, but can show what a
          // scrobbler says.
          ScrobbleSettings(scrobbling: ClientScrobbling(client), playersHere: Platform.isLinux || Platform.isWindows),
        ]),
      ),
      SettingsPlace.away: SettingsPlaceInfo(
        icon: Icons.beach_access_outlined,
        title: context.l.outOfOffice,
        subtitle: context.l.anAutomaticReplyToDmsAnd,
        open: () => _open(context, context.l.outOfOffice, [AwaySettings(client: client, meetings: widget.meetings)]),
      ),
      SettingsPlace.chatApps: SettingsPlaceInfo(
        icon: Icons.hub_outlined,
        title: context.l.otherChatApps,
        subtitle: context.l.yourWhatsAppSignalTelegramChats,
        open: () => _open(context, context.l.otherChatApps, [ChatAppsSettings(client: client)]),
      ),
      SettingsPlace.security: SettingsPlaceInfo(
        icon: Icons.shield_outlined,
        title: context.l.accountSecurity,
        subtitle: context.l.whereYoureSignedInSecureBackup,
        open: () => _open(context, context.l.accountSecurity, [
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
          // There while Miscord's still finding out whether there's a
          // backup (or offline), saying so, so it's never out of sight.
          switch (recovery) {
            final recovery? when recovery != Recovery.unknown => _LinkTile(
              icon: Icons.key_rounded,
              title: context.l.secureBackup,
              subtitle: recovery == Recovery.disabled ? context.l.offSetItUpToKeep : context.l.onMakeANewRecoveryKey,
              onTap: () => showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => RecoveryDialog(client: client, replacing: recovery != Recovery.disabled),
              ),
            ),
            _ => _LinkTile(
              icon: Icons.key_rounded,
              title: context.l.secureBackup,
              subtitle: context.l.checkingForABackup,
              onTap: null,
            ),
          },
          _LinkTile(
            icon: Icons.drive_file_move_outlined,
            title: context.l.yourData,
            subtitle: context.l.downloadItBringItInOr,
            onTap: () => _open(context, context.l.yourData, [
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
          if (widget.onAccountDeleted case final deleted?) _DeleteAccountTile(client: client, onDeleted: deleted),
        ]),
      ),
      if (appearance != null)
        SettingsPlace.appearance: SettingsPlaceInfo(
          icon: Icons.palette_outlined,
          title: context.l.appearance,
          subtitle: context.l.themeAccentColourAppIconShapes,
          open: () => _open(context, 'Appearance', [AppearanceSection(appearance: appearance)]),
        ),
      if (LanguageScope.maybeOf(context) case final language?)
        SettingsPlace.language: SettingsPlaceInfo(
          icon: Icons.translate_rounded,
          title: context.l.language,
          subtitle: context.l.languageSubtitle,
          open: () => _open(context, context.l.language, [LanguagePicker(language: language)]),
        ),
      SettingsPlace.notifications: SettingsPlaceInfo(
        icon: Icons.notifications_none_rounded,
        title: context.l.notifications,
        subtitle: context.l.howTheyArriveWhileMiscordIs,
        open: () => _open(context, 'Notifications', [NotificationSettings(client: client)]),
      ),
      SettingsPlace.privacy: SettingsPlaceInfo(
        icon: Icons.visibility_off_outlined,
        title: context.l.privacy,
        subtitle: context.l.typingReadReceiptsAndLinkPreviews,
        open: () => _open(context, 'Privacy', [PrivacySection(client: client)]),
      ),
      SettingsPlace.streamer: SettingsPlaceInfo(
        icon: Icons.live_tv_rounded,
        title: context.l.streamerMode,
        subtitle: context.l.streamerModeSubtitle,
        open: () => _open(context, context.l.streamerMode, [StreamerModeSettings()]),
      ),
      SettingsPlace.dataSaver: SettingsPlaceInfo(
        icon: Icons.data_saver_on_rounded,
        title: context.l.dataSaver,
        subtitle: context.l.dataSaverSubtitle,
        open: () => _open(context, context.l.dataSaver, [DataSaverSettings()]),
      ),
      SettingsPlace.proxy: SettingsPlaceInfo(
        icon: Icons.vpn_lock_outlined,
        title: context.l.proxy,
        subtitle: context.l.aSocksOrHttpProxyOr,
        open: () => _open(context, 'Proxy', [ProxySection(server: serverNameOf(client.userId() ?? ''))]),
      ),
      if (widget.voice case final voice?)
        SettingsPlace.voice: SettingsPlaceInfo(
          icon: Icons.headset_mic_outlined,
          title: context.l.voiceVideo,
          subtitle: context.l.microphoneSpeakersAndCameraVolumesMic,
          open: () =>
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VoiceSettingsScreen(voice: voice))),
        ),
      SettingsPlace.readAloud: SettingsPlaceInfo(
        icon: Icons.record_voice_over_outlined,
        title: context.l.readAloud,
        subtitle: context.l.readAloudSubtitle,
        open: () => _open(context, context.l.readAloud, [ReadAloudSettings()]),
      ),
      if (Platform.isLinux || Platform.isWindows)
        SettingsPlace.startup: SettingsPlaceInfo(
          icon: Icons.power_settings_new_rounded,
          title: context.l.startupTray,
          subtitle: context.l.openingMiscordWhenYouLogIn,
          open: () => _open(context, context.l.startupTray, [const TraySection()]),
        ),
      if (Platform.isLinux || Platform.isWindows)
        SettingsPlace.desktop: SettingsPlaceInfo(
          icon: Icons.terminal_rounded,
          title: context.l.desktop,
          subtitle: context.l.scriptsAndShortcutsPhoneCallsStaying,
          open: () => _open(context, 'Desktop', [const DesktopSection()]),
        ),
      SettingsPlace.messages: SettingsPlaceInfo(
        icon: Icons.chat_bubble_outline_rounded,
        title: context.l.messages,
        subtitle: Platform.isAndroid
            ? context.l.uploadsWhereDownloadsGoAndSpelling
            : context.l.uploadsAndSpellingAndGrammarIn,
        open: () => _open(context, 'Messages', [
          const UploadSection(),
          if (Platform.isAndroid) ...[const SizedBox(height: 32), const DownloadSection()],
          const SizedBox(height: 32),
          const SpellingSection(),
          const SizedBox(height: 32),
          TranscriptSection(source: ClientTranscripts(widget.client)),
        ]),
      ),
      SettingsPlace.troubleshooting: SettingsPlaceInfo(
        icon: Icons.bug_report_outlined,
        title: context.l.troubleshooting,
        subtitle: context.l.theLogToSendAlongWhen,
        open: () => _open(context, 'Troubleshooting', [const LogSection()]),
      ),
      SettingsPlace.about: SettingsPlaceInfo(
        icon: Icons.info_outline_rounded,
        title: context.l.about,
        subtitle: context.l.versionSourceCodeReleaseNotesAnd,
        open: () => _open(context, 'About', [const AboutSection()]),
      ),
    };
  }

  static const _userPlaces = [
    SettingsPlace.profile,
    SettingsPlace.emoji,
    SettingsPlace.scanCode,
    SettingsPlace.activity,
    SettingsPlace.away,
    SettingsPlace.chatApps,
    SettingsPlace.security,
  ];

  /// Asks first: signing out takes this device's keys with it.
  static Future<void> _signOut(BuildContext context, VoidCallback signOut) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.colors.sidebar,
        title: Text(context.l.signOutQuestion),
        content: Text(context.l.signOutQuestionBody),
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
    if (sure != true || !context.mounted) return;
    // Settings, and anything over it, go with the account.
    Navigator.of(context).popUntil((route) => route.isFirst);
    signOut();
  }

  Widget _tile(SettingsPlaceInfo info) =>
      _LinkTile(icon: info.icon, title: info.title, subtitle: info.subtitle, onTap: info.open);

  @override
  Widget build(BuildContext context) {
    final places = _places(context);
    final c = context.colors;
    final searching = _query.trim().isNotEmpty;
    return SettingsPage(
      title: context.l.settings,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: TextField(
            key: const ValueKey('settings-search'),
            controller: _search,
            onChanged: (q) => setState(() => _query = q),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: context.l.searchSettings,
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: searching
                  ? IconButton(
                      tooltip: context.l.clear,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() {
                        _search.clear();
                        _query = '';
                      }),
                    )
                  : null,
              filled: true,
              fillColor: c.sidebar,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
            ),
          ),
        ),
        if (searching)
          ..._results(context, places)
        else ...[
          if (widget.accounts case final accounts?) ...[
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
          _sectionHeading(context, context.l.userSettings, small: true),
          for (final place in _userPlaces)
            if (places[place] case final info?) _tile(info),
          if (widget.onSignOut case final signOut?)
            ListTile(
              key: const ValueKey('sign out'),
              leading: Icon(Icons.logout_rounded, color: c.mention),
              title: Text(
                context.l.signOut,
                style: TextStyle(color: c.mention, fontWeight: FontWeight.w600),
              ),
              onTap: () => _signOut(context, signOut),
            ),
          const SizedBox(height: 16),
          _sectionHeading(context, context.l.appSettings, small: true),
          for (final MapEntry(key: place, value: info) in places.entries)
            if (!_userPlaces.contains(place)) _tile(info),
          const VersionFooter(),
        ],
      ],
    );
  }

  List<Widget> _results(BuildContext context, Map<SettingsPlace, SettingsPlaceInfo> places) {
    final c = context.colors;
    final hits = searchSettings(context.l, _query, places);
    if (hits.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            context.l.noSettingsMatch(_query.trim()),
            textAlign: TextAlign.center,
            style: TextStyle(color: c.textMuted),
          ),
        ),
      ];
    }
    return [
      for (final hit in hits)
        if (places[hit.place] case final info?)
          if (hit.title case final title?)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: ListTile(
                key: ValueKey('setting-hit-${hit.place.name}-$title'),
                shape: context.shapes.surface(),
                leading: Icon(info.icon, color: c.textMuted),
                title: Text(title, style: TextStyle(color: c.text)),
                subtitle: Text(
                  [info.title, ?hit.section].join(' › '),
                  style: TextStyle(color: c.textMuted, fontSize: 12),
                ),
                onTap: () {
                  info.open();
                  unawaited(revealSetting(title));
                },
              ),
            )
          else
            _tile(info),
    ];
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
      appBar: AppBar(
        backgroundColor: c.sidebar,
        foregroundColor: c.text,
        title: Text(title),
        actions: const [CloseSettingsButton()],
      ),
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

  bool get _supported => widget.supported ?? deliveryChoiceOffered;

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
        if (_supported && !isSailfish) ...[const SizedBox(height: 8), const _QuietWhileActiveSetting()],
        const SizedBox(height: 24),
        const _EventRemindersSetting(),
        const SizedBox(height: 24),
        const _NotificationPrivacySetting(),
        const SizedBox(height: 24),
        _VipList(client: widget.client),
        const SizedBox(height: 24),
        const SoundSchemeSettings(),
        const SizedBox(height: 24),
        _heading(context, context.l.whenMiscordIsClosed, small: true),
        if (!_supported)
          Text(
            !kIsWeb && Platform.isIOS
                ? context.l.onIphoneMessagesNotifyYouWhile
                : context.l.onThisDeviceNotificationsShowWhile,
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
                for (final d in deliveryChoices)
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
                          ? context.l.installAUnifiedpushDistributorSuchAs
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
        level(context.l.directMessages, true, d.direct),
        level(context.l.groupDmsAndChannels, false, d.group),
        const SizedBox(height: 8),
        ReactionNotifySetting(account: ClientAccountSettings(widget.client, reactionNotifyKind)),
        if (_cadence case final cadence?) ...[
          const SizedBox(height: 24),
          _sectionHeading(context, context.l.howOften, small: true),
          Text(context.l.whetherEachMessageAlertsOrA, style: TextStyle(color: c.textMuted, height: 1.4)),
          const SizedBox(height: 8),
          for (final (label, direct, value) in [
            (context.l.directMessages, true, cadence.direct),
            (context.l.groupDmsAndChannels, false, cadence.default_),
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
                child: Text(m == 0 ? context.l.off : context.l.activeInTheLastMin(m), style: TextStyle(color: c.text)),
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
        // Android's own lock screen setting; Sailfish (themed as Android) hasn't it.
        if (platform == TargetPlatform.android && !isSailfish)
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

/// When to be reminded of events, unless an event's card picks otherwise.
class _EventRemindersSetting extends StatefulWidget {
  const _EventRemindersSetting();

  @override
  State<_EventRemindersSetting> createState() => _EventRemindersSettingState();
}

class _EventRemindersSettingState extends State<_EventRemindersSetting> {
  int? _minutes;

  static int _of(Duration? lead) => lead?.inMinutes ?? -1;

  @override
  void initState() {
    super.initState();
    ReminderChoices.all().then((lead) {
      if (mounted) setState(() => _minutes = _of(lead));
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
                context.l.eventReminders,
                style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
              ),
              Text(context.l.eventRemindersHelp, style: TextStyle(color: c.textMuted, height: 1.3)),
            ],
          ),
        ),
        const SizedBox(width: 16),
        DropdownButton<int>(
          key: const ValueKey('event-reminders'),
          value: _minutes,
          dropdownColor: c.panel,
          items: [
            for (final lead in reminderLeads)
              DropdownMenuItem(
                value: _of(lead),
                child: Text(reminderChoice(context.l, lead), style: TextStyle(color: c.text)),
              ),
          ],
          onChanged: (minutes) {
            if (minutes == null || minutes == _minutes) return;
            setState(() => _minutes = minutes);
            unawaited(ReminderChoices.setAll(reminderLeads.firstWhere((l) => _of(l) == minutes)));
          },
        ),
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
        SnackBar(content: Text(theme == null ? words.thatIsntAThemeMiscordCan : 'Added ${theme.name}.')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(words.couldntAddIt(errorText(e)))));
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
          subtitle: detail(syncing ? context.l.darkOrLightAsYourDesktop : context.l.turnOnToGoDarkOr),
        ),
        gallery(syncing ? context.l.whenItsDark : context.l.dark, Brightness.dark),
        gallery(syncing ? context.l.whenItsLight : context.l.light, Brightness.light),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: detail(context.l.addYourOwnThemesAsJson)),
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
        _sectionHeading(context, context.l.accentColour2, small: true),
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
                subtitle: desktopAccent == null ? detail(context.l.yourDesktopDoesntShareAnAccent) : null,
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
              noneLabel: context.l.theThemes,
              onChanged: (hex) => switch (parseHexColor(hex)) {
                final color? => appearance.setAccent(AccentSource.custom, custom: color),
                null => appearance.setAccent(AccentSource.theme),
              },
            ),
          ),
        if (widget.appIcons case final setter?) ...[
          const SizedBox(height: 20),
          _sectionHeading(context, context.l.appIcon, small: true),
          detail(context.l.howMiscordLooksInYourApp),
          const SizedBox(height: 12),
          AppIconPicker(setter: setter),
        ],
        const SizedBox(height: 20),
        _sectionHeading(context, 'Shapes', small: true),
        detail(context.l.howIconsAvatarsButtonsAndPanels),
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
                for (final (style, name, like) in [
                  (ShapeStyle.round, 'Round', words.likeElement),
                  (ShapeStyle.rounded, 'Rounded', words.likeDiscord),
                  (ShapeStyle.squircle, 'Squircle', words.smoothCorners),
                  (ShapeStyle.clipped, 'Clipped', words.likeArmada),
                  (ShapeStyle.sharp, 'Sharp', words.squareCut),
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
        detail(context.l.howMessagesAreLaidOutOn),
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
                subtitle: detail(context.l.avatarsWithNamesAboveTheMessages),
              ),
              RadioListTile<MessageDensity>(
                contentPadding: EdgeInsets.zero,
                value: MessageDensity.compact,
                title: Text(context.l.compact, style: TextStyle(color: c.text)),
                subtitle: detail(context.l.moreOnScreenALineEach),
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
        _sectionHeading(context, context.l.otherPeoplesFlair, small: true),
        detail(context.l.whatPeopleChooseToStandOut),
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
          detail: context.l.lessColourEverywhereInMiscordNames,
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
                ? context.l.onBecauseYourSystemAsksFor
                : context.l.avatarDecorationsAndOtherFlairStay,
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
            (value: ShownBackgrounds.mine, label: context.l.onlyMine, icon: null),
            (value: ShownBackgrounds.none, label: 'None', icon: null),
          ],
          selected: s.backgrounds,
          onChanged: appearance.setBackgrounds,
        ),
        if (Platform.isLinux || Platform.isWindows) ...[
          const SizedBox(height: 12),
          Text(
            context.l.windowTitle,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 4),
          Text(context.l.whatTheWindowsTitleSays, style: TextStyle(color: c.textMuted)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final part in TitlePart.values)
                FilterChip(
                  key: ValueKey('title-${part.key}'),
                  label: Text(_titlePartName(context, part)),
                  selected: s.titleParts.contains(part),
                  onSelected: (on) => appearance.setTitlePart(part, on),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

String _titlePartName(BuildContext context, TitlePart part) => switch (part) {
  TitlePart.unread => context.l.titleUnreadCount,
  TitlePart.channel => context.l.titleChannel,
  TitlePart.server => context.l.titleServer,
  TitlePart.call => context.l.titleCall,
  TitlePart.account => context.l.titleAccount,
};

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
        if (Theme.of(context).platform == TargetPlatform.android && !isSailfish)
          ValueListenableBuilder(
            valueListenable: secureScreen,
            builder: (context, on, _) => SwitchListTile(
              key: const ValueKey('secure-screen'),
              contentPadding: EdgeInsets.zero,
              value: on,
              onChanged: (on) => setSecureScreen(on),
              title: title(context.l.screenSecurity),
              subtitle: detail(context.l.noScreenshotsOrScreenRecordingsOf),
            ),
          ),
        if (Theme.of(context).platform case TargetPlatform.android || TargetPlatform.iOS when !isSailfish)
          ValueListenableBuilder(
            valueListenable: incognitoKeyboard,
            builder: (context, on, _) => SwitchListTile(
              key: const ValueKey('incognito-keyboard'),
              contentPadding: EdgeInsets.zero,
              value: on,
              onChanged: (on) => setIncognitoKeyboard(on),
              title: title(context.l.incognitoKeyboard),
              subtitle: detail(context.l.asksTheKeyboardNotToLearn),
            ),
          ),
        ValueListenableBuilder(
          valueListenable: blurStrangerPictures,
          builder: (context, on, _) => SwitchListTile(
            key: const ValueKey('blur-strangers'),
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setBlurStrangerPictures(on),
            title: title(context.l.blurPicturesFromStrangers),
            subtitle: detail(context.l.inDmsFromPeopleYouShare),
          ),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _settings.readReceipts,
          onChanged: (on) => _set(_with(readReceipts: on)),
          title: title(context.l.sendReadReceipts),
          subtitle: detail(context.l.othersSeeHowFarYouveRead),
        ),
        ValueListenableBuilder(
          valueListenable: showReadReceipts,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setShowReadReceipts(on),
            title: title(context.l.showReadReceipts),
            subtitle: detail(context.l.littleFacesBesideMessagesShowWho),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _settings.typing,
          onChanged: (on) => _set(_with(typing: on)),
          title: title(context.l.showWhenYoureTyping),
          subtitle: detail(context.l.othersSeeTypingWhileYouWrite),
        ),
        ListenableBuilder(
          listenable: Listenable.merge([gifsEnabled, chosenGifProvider]),
          builder: (context, _) {
            final on = gifsEnabled.value;
            final provider = gifProvider;
            final available = availableGifProviders;
            final what = provider == null
                ? context.l.seeTheGifsOthersSend
                : context.l.searchGifsAndStickersAndSee(provider.label);

            return Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: on,
                  onChanged: (on) => setGifsEnabled(on),
                  title: title(available.length == 1 ? context.l.gifsFrom(provider!.label) : 'GIFs'),
                  subtitle: detail(context.l.theSiteAGifComesFrom(what)),
                ),
                if (on && provider != null && available.length > 1)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: title(context.l.searchGifsOn),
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
            title: title(context.l.cardsForLinksToCode),
            subtitle: detail(context.l.issuesPullRequestsCommitsAndLines),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: linkChecksEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setLinkChecksEnabled(on),
            title: title(context.l.checkLinkedAccounts),
            subtitle: detail(context.l.checkLinkedAccountsDetail),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: linkedMediaEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setLinkedMediaEnabled(on),
            title: title(context.l.playLinkedVideosAndSongs),
            subtitle: detail(context.l.linksStraightToAVideoOr),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: cardVideosAutoplay,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setCardVideosAutoplay(on),
            title: title(context.l.playVideosInPostsByThemselves),
            subtitle: detail(context.l.videosPlayOnceAndGifsLoop),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: blueskyPostsEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setBlueskyPostsEnabled(on),
            title: title(context.l.blueskyPosts),
            subtitle: detail(context.l.linksToBlueskyPostsShowThe),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: fediversePostsEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setFediversePostsEnabled(on),
            title: title(context.l.fediversePostsMastodonLemmyMisskeyPixelfed),
            subtitle: detail(context.l.linksToPostsOnMastodonLemmy),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: streamableEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setStreamableEnabled(on),
            title: title(context.l.streamableVideos),
            subtitle: detail(context.l.linksToStreamableVideosPlayIn),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: embedCardsEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setEmbedCardsEnabled(on),
            title: title(context.l.youtubeVimeoTiktokTwitchMedalSpotify),
            subtitle: detail(context.l.linksShowTheVideoOrSongs),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: embedCardsEnabled,
          builder: (context, cardsOn, _) => ValueListenableBuilder(
            valueListenable: embedSitesOff,
            builder: (context, off, _) => Padding(
              padding: const EdgeInsets.only(left: 16, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  detail(context.l.embedSitesEach),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (site, name) in embedSites)
                        FilterChip(
                          key: ValueKey('embed-site-${site.name}'),
                          label: Text(name),
                          selected: !off.contains(site),
                          onSelected: cardsOn ? (on) => setEmbedSite(site, on) : null,
                        ),
                    ],
                  ),
                ],
              ),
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
                      title: title(context.l.playThemInMiscord),
                      subtitle: detail(context.l.playStartsTheSitesOwnPlayer),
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
            title: title(context.l.xTwitterPosts),
            subtitle: detail(context.l.linksToXPostsShowWho),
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
              title: title(context.l.picturesAndVideoThroughFxtwitter),
              subtitle: detail(context.l.xOnlySharesAPostsText),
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
            title: title(context.l.instagramPosts),
            subtitle: detail(context.l.linksToInstagramPostsAndReels),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: tumblrPostsEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setTumblrPostsEnabled(on),
            title: title(context.l.tumblrPosts),
            subtitle: detail(context.l.linksToTumblrPostsShowThe),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: artCardsEnabled,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setArtCardsEnabled(on),
            title: title(context.l.pinterestDeviantartAndPixiv),
            subtitle: detail(context.l.linksToPinsAndArtworkShow),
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
              subtitle: detail(context.l.pixivOnlyShowsItsPicturesOn),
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
            title: title(context.l.gameStores),
            subtitle: detail(context.l.linksToGamesOnSteamEpic),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: appCardsEnabled,
          builder: (context, on, _) => SwitchListTile(
            key: const ValueKey('app-cards'),
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: (on) => setAppCardsEnabled(on),
            title: title(context.l.appStores),
            subtitle: detail(context.l.linksToAppsOnTheApp),
          ),
        ),
        const SizedBox(height: 8),
        detail(context.l.redditAndImgurOnlyAnswerApps),
        _SiteKeyTile(
          site: 'Reddit',
          label: context.l.redditAppId,
          stored: redditClientId,
          onSave: setRedditClientId,
          help: context.l.redditKeyHelp,
        ),
        _SiteKeyTile(
          site: 'Imgur',
          label: context.l.imgurClientId,
          stored: imgurClientId,
          onSave: setImgurClientId,
          help: context.l.imgurKeyHelp,
        ),
        const SizedBox(height: 16),
        _sectionHeading(context, context.l.linkPreviews, small: true),
        RadioGroup<PreviewLinks>(
          groupValue: _settings.linkPreviews,
          onChanged: (p) {
            if (p != null) _set(_with(linkPreviews: p));
          },
          child: Column(
            children: [
              for (final (value, label, text) in [
                (PreviewLinks.off, 'Off', words.linksShowAsPlainLinks),
                (PreviewLinks.unencrypted, words.inRoomsThatArentEncrypted, words.yourHomeserverFetchesThePageFor),
                (PreviewLinks.everywhere, 'Everywhere', words.encryptedRoomsTooYourHomeserverThen),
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
        _sectionHeading(context, context.l.whoCanInviteYou, small: true),
        InviteRulesSection(client: widget.client),
        const SizedBox(height: 16),
        _sectionHeading(context, 'Encryption', small: true),
        VerifiedSessionsOnlyTile(client: widget.client),
        const SizedBox(height: 16),
        _sectionHeading(context, context.l.blockedPeople, small: true),
        ValueListenableBuilder(
          valueListenable: blocking,
          builder: (context, blocked, _) => blocked.isEmpty
              ? detail(context.l.nobodyBlockSomeoneFromTheirProfile)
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
        _sectionHeading(context, context.l.historyForNewcomers, small: true),
        detail(context.l.someoneWhoJoinsAChannelAfter),
        RadioGroup<SendHistory>(
          groupValue: _settings.sendHistory,
          onChanged: (h) {
            if (h != null) _set(_with(sendHistory: h));
          },
          child: Column(
            children: [
              for (final (value, label, text) in [
                (SendHistory.automatically, words.sendItAutomatically, words.theEarlierMessagesOpenForThem),
                (SendHistory.askFirst, words.askMeFirst, words.youreAskedWhoWantsWhichChannels),
                (SendHistory.never, 'Never', words.theyllHaveToAskSomeoneElse),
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
            title: title(context.l.openMiscordWhenYouLogIn),
            subtitle: detail(context.l.soMessagesAndCallsReachYou),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: start?.hidden ?? false,
            onChanged: start?.atLogin ?? false ? (on) => _setStart(hidden: on) : null,
            title: title(context.l.startInTheTray),
            subtitle: detail(tray ? context.l.whenItOpensAtLoginMiscord : context.l.whenItOpensAtLoginMiscord2),
          ),
          const SizedBox(height: 16),
          _sectionHeading(context, context.l.systemTray, small: true),
          ValueListenableBuilder(
            valueListenable: closeToTray,
            builder: (context, on, _) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: on,
              onChanged: setCloseToTray,
              title: title(context.l.closeToTheTray),
              subtitle: detail(context.l.closingTheWindowKeepsMiscordRunning),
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
        ValueListenableBuilder(
          valueListenable: serverLimits,
          builder: (context, limits, _) => switch (limits?.upload) {
            null => const SizedBox.shrink(),
            final upload => Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                context.l.yourServerTakesFilesUpTo(sizeText(upload.toInt())),
                style: TextStyle(color: c.textMuted, height: 1.3),
              ),
            ),
          },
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
              option(DownloadPlace.downloads, 'Download/Miscord', context.l.inYourDownloadsWhereYourFile),
              option(
                DownloadPlace.folder,
                context.l.aFolderYouPick,
                !folder
                    ? context.l.everyDownloadGoesThere
                    : _folder == null
                    ? context.l.theFolderIsGoneOrMiscord
                    : 'Now: $_folder',
              ),
              option(DownloadPlace.ask, context.l.askEachTime, context.l.chooseThePlaceForEveryFile),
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
              title: title(context.l.checkSpelling),
              subtitle: detail(
                !checksHere
                    ? context.l.misspelledWordsAreUnderlinedAsYou
                    : noDictionaries
                    ? context.l.noDictionariesAreInstalledInstallHunspell
                    : context.l.misspelledWordsAreUnderlinedInRed,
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
                title: title(context.l.checkGrammar),
                subtitle: detail(
                  _grammar ? context.l.grammarAndStyleAreUnderlinedIn : context.l.installHarperHarperLsToHave,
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
  const LogSection({super.key, this.path, this.dsn = problemsDsn, this.send});

  /// Where the log is; by default, where Miscord keeps it.
  final String? path;

  /// Miscord's collector: with one, the log is sent there; without (builds
  /// that aren't releases), in a message.
  final String dsn;

  /// Sends to the collector, for tests.
  final Future<bool> Function(String text, String version)? send;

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
        subject: words.miscordLog,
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
          StreamerHidden(
            what: StreamerHides.personal,
            child: SelectableText(
              log,
              style: TextStyle(color: c.text, fontFamily: 'monospace', fontSize: 13),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (dsn.isNotEmpty)
              FilledButton.icon(
                onPressed: () => showLogReport(
                  context,
                  reports: this.path == null ? null : ProblemReports(logPath: () => log),
                  send: send,
                ).catchError(failed),
                icon: const Icon(Icons.send_rounded, size: 18),
                label: Text(context.l.sendToMiscord),
              )
            else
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

  /// None while there's nowhere to go yet.
  final VoidCallback? onTap;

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
        trailing: onTap == null
            ? null
            : Icon(external ? Icons.open_in_new_rounded : Icons.chevron_right_rounded, color: c.textMuted),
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
  'org.unifiedpush.distributor.fcm' => words.fcmDistributor,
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
          value == null ? context.l.notSetLinksGetTheOrdinary(site) : context.l.setPostsShowAsCards(site),
          style: TextStyle(color: c.textMuted),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (value != null) TextButton(onPressed: () => onSave(null), child: Text(context.l.remove2)),
            TextButton(
              onPressed: () => _edit(context),
              child: Text(value == null ? context.l.add2 : context.l.change2),
            ),
          ],
        ),
      ),
    );
  }
}
