import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'src/streamer_mode.dart';
import 'src/data_saver.dart';
import 'src/read_aloud.dart';
import 'src/l10n.dart';
import 'src/widgets/escape_pages.dart';
import 'src/app_lock.dart';
import 'src/screen_security.dart';
import 'src/sensitive.dart';
import 'src/widgets/lock_screen.dart';
import 'src/about.dart';
import 'src/account_prefs.dart';
import 'src/appearance.dart';
import 'src/appearance_sync.dart';
import 'src/desktop_theme.dart';
import 'src/dirs.dart';
import 'src/emoji_font.dart';
import 'src/emoji_style.dart';
import 'src/background.dart';
import 'src/background_accounts.dart';
import 'src/last_place.dart';
import 'src/media.dart';
import 'src/notification_hub.dart';
import 'src/rust/api/client.dart';
import 'src/rust/api/types.dart';
import 'src/rust/frb_generated.dart';
import 'src/screens/home_screen.dart';
import 'src/app_icon.dart';
import 'src/app_log.dart';
import 'src/appimage_entry.dart';
import 'src/share_accounts.dart';
import 'src/widgets/verification_dock.dart';
import 'src/taskbar_icon.dart';
import 'src/screens/reauth_screen.dart';
import 'src/screens/login_screen.dart';
import 'src/session_store.dart';
import 'src/incoming.dart';
import 'src/widgets/account_switcher.dart';
import 'src/gifs.dart';
import 'src/timeline/code_cards.dart' show loadCodeCardSettings;
import 'src/timeline/linked_media.dart' show loadLinkedMediaSettings;
import 'src/sailfish.dart' show isSailfish, setUpSailfish, withSailfishCutout;
import 'src/timeline/now_playing.dart' show mediaPlayersReady;
import 'src/site_keys.dart' show loadSiteKeys;
import 'src/timeline/post_cards.dart' show loadPostCardSettings;
import 'src/widgets/catch_up.dart' show loadCatchUpSettings;
import 'src/timeline/receipts.dart' show loadReceiptSettings;
import 'src/chat_folders.dart';
import 'src/server_folders.dart' show loadOpenFolders;
import 'src/spelling.dart';
import 'src/call_window.dart';
import 'src/room_windows.dart';
import 'src/theme.dart';
import 'src/title_bar.dart';
import 'src/tray.dart';
import 'src/voice.dart' show callInProgress;
import 'src/errors.dart';
import 'src/proxy.dart' show startProxy;
import 'src/jobs.dart' show appMessenger, appNavigator;
import 'src/problem_reports.dart';
import 'src/widgets/problem_reports_view.dart';
import 'src/connections.dart';
import 'src/sound_schemes.dart' show loadSoundScheme;

Future<void> main(List<String> args) async {
  // Before the binding starts, which looks once for windowing.
  CallWindow.enable();
  WidgetsFlutterBinding.ensureInitialized();
  // Before anything uses the plugins it stands in for.
  setUpSailfish();
  await RustLib.init();
  // Before anything is sent.
  await startProxy();
  await useDirs();
  startAppLog();
  // What breaks is kept on this device, scrubbed, for the person to send
  // if they like (problem_reports.dart).
  unawaited(AppVersion.current().then((v) => setReportVersion(version: v.report)).catchError((Object _) {}));
  final flutterError = FlutterError.onError;
  FlutterError.onError = (details) {
    flutterError?.call(details);
    unawaited(problemReports.keep(details.exception, details.stack));
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(problemReports.keep(error, stack));
    return false;
  };
  await initBackgroundDelivery();
  // A push woke the app to fetch a message; there's no window to show.
  if (args.contains('--unifiedpush-bg')) return;
  // On Sailfish, libmpv comes with the package and the runner draws its frames.
  MediaKit.ensureInitialized();
  mediaPlayersReady = true;
  registerLicenses();
  unawaited(clearMediaFiles());
  unawaited(loadSpelling());
  unawaited(loadAndroidEmojiFont());
  unawaited(loadEmojiStyle());
  unawaited(loadGifSettings());
  unawaited(loadCodeCardSettings());
  unawaited(loadLinkCheckSettings());
  unawaited(loadLinkedMediaSettings());
  unawaited(loadPostCardSettings());
  unawaited(loadCatchUpSettings());
  unawaited(loadReceiptSettings());
  unawaited(loadSoundScheme());
  unawaited(loadSiteKeys());
  unawaited(loadOpenFolders());
  unawaited(loadOpenChatFolder());
  unawaited(CallWindow.instance.loadSize());
  unawaited(RoomWindows.instance.load());
  unawaited(ShareAccounts.load());
  unawaited(IncomingHub.instance.start());
  final desktop = DesktopTheme();
  unawaited(desktop.start());
  // Before the first frame, so nothing shows unlocked.
  unawaited(AppLock.instance.load());
  unawaited(loadScreenSecurity());
  unawaited(loadBlurStrangerPictures());
  unawaited(StreamerMode.instance.load());
  unawaited(DataSaver.instance.load());
  unawaited(ReadAloud.instance.load());
  runApp(
    MiscordApp(
      appearance: await Appearance.load(desktop: desktop),
      language: await Language.load(),
    ),
  );
  // A Sailfish phone has no AppImage, taskbar or tray.
  if (Platform.isLinux && !isSailfish) unawaited(AppImageEntry().refresh());
  if (Platform.isLinux && !isSailfish) unawaited(LinuxAppIcon().current().then(TaskbarIcon.show));
  if (Platform.isLinux) AppWindow.listen();
  if (Platform.isMacOS || Platform.isWindows) unawaited(PictureAppIcon().restore());
  if (!isSailfish) unawaited(Tray.start());
  // What broke last time, offered once the app's up.
  unawaited(Future<void>.delayed(const Duration(seconds: 4), offerProblemReports));
}

class MiscordApp extends StatelessWidget {
  const MiscordApp({super.key, required this.appearance, required this.language});

  final Appearance appearance;
  final Language language;

  @override
  Widget build(BuildContext context) => AppearanceScope(
    appearance: appearance,
    child: LanguageScope(
      language: language,
      child: ListenableBuilder(
        // A new emoji style is a new font fallback, in the theme.
        listenable: Listenable.merge([appearance, emojiStyleFamily, language]),
        builder: (context, _) {
          final themes = appearance.build();
          return MaterialApp(
            title: 'Miscord',
            debugShowCheckedModeBanner: false,
            // The language picked in Settings, else the system's.
            locale: language.value,
            supportedLocales: appLocales,
            localizationsDelegates: appLocalizations,
            scaffoldMessengerKey: appMessenger,
            navigatorKey: appNavigator,
            theme: themes.light,
            darkTheme: themes.dark,
            // When the system asks for more contrast, as GNOME's, Android's
            // and Windows' settings can.
            highContrastTheme: themes.highLight,
            highContrastDarkTheme: themes.highDark,
            themeMode: themes.mode,
            builder: (context, child) {
              // The words for code with no context of its own, as on screen.
              wordsFrom(context);
              // Windows' title bar in the theme's colours.
              TitleBar.follow(context);
              final s = appearance.value;
              // Verifications with people float over every screen and dialog;
              // the app lock over them all.
              Widget app = AppLockGate(
                lock: AppLock.instance,
                child: Stack(
                  children: [
                    EscapeLeavesPages(child: child!),
                    Positioned.fill(child: VerificationDockView(dock: verificationDock)),
                  ],
                ),
              );
              // Asking for less motion here does what the system's setting does;
              // on Sailfish, the runner's notch is kept clear as padding.
              if (s.reduceMotion || isSailfish) {
                var data = withSailfishCutout(MediaQuery.of(context));
                if (s.reduceMotion) data = data.copyWith(disableAnimations: true);
                app = MediaQuery(data: data, child: app);
              }
              if (s.saturation < 1) app = ColorFiltered(colorFilter: saturationFilter(s.saturation), child: app);
              return DataSaverScope(child: StreamerScope(child: app));
            },
            home: const AuthGate(),
          );
        },
      ),
    ),
  );
}

/// Restores the saved session on launch, otherwise shows the login screen.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  /// The open account's.
  SessionStore _store = SessionStore();
  MiscordClient? _client;
  bool _restoring = true;

  /// Every account opened since launch, open or not: each keeps syncing,
  /// and its refreshed tokens are saved, or it would be signed out when it
  /// next opens.
  final _opened = <String, ({MiscordClient client, StreamSubscription<SessionEvent> events})>{};

  /// Each open account's own name and avatar changing, here or on another
  /// device, for the switcher to show the new ones.
  final _ownChanges = <String, StreamSubscription<String>>{};

  /// Those the server soft-logged out while another was open, waiting for
  /// their password when switched to.
  final _expiredAway = <String, MiscordClient>{};

  /// The accounts signed in here, for the switcher.
  List<AccountInfo> _accounts = const [];

  /// Every account's notifications, telling them apart.
  late final _hub = NotificationHub(
    open: _switchTo,
    clientFor: (account) => _opened[account]?.client,
    labelFor: (account) => _accounts.length < 2 ? null : _accounts.where((a) => a.id == account).firstOrNull?.userId,
  );

  /// The accounts signed in but not open, syncing and notifying while the
  /// app's up, and what's waiting in each.
  final _background = <String, BackgroundAccount>{};
  final _waiting = <String, Waiting>{};

  /// Whether the first account to open has been picked: the one a tapped
  /// notification launched the app for, at first.
  bool _launched = false;

  /// Where another account is being signed in to.
  SessionStore? _adding;

  /// Why the login screen is showing, when it isn't a fresh start.
  String? _notice;

  /// A session the server soft-logged out, waiting for its password.
  MiscordClient? _expired;

  /// Signs [client] back in as the same device and opens the session anew.
  Future<void> _reauthenticate(MiscordClient client, String password) async {
    final session = await client.reauthenticate(password: password);
    await _store.saveJson(session);
    await _opened.remove(_store.account)?.events.cancel();
    await _ownChanges.remove(_store.account)?.cancel();
    _expiredAway.remove(_store.account);
    setState(() {
      _expired = null;
      _client = null;
    });
    await _restore();
  }

  /// The saved session wouldn't open. It's kept, so a passing problem
  /// doesn't sign anyone out; they can try again or sign out.
  Object? _restoreError;

  @override
  void initState() {
    super.initState();
    AppLock.instance.signOutEverywhere = _signOutEverywhere;
    _restore();
  }

  /// Every account here signed out, for a forgotten app lock PIN.
  Future<void> _signOutEverywhere() async {
    for (var i = 0; i < 20 && _client != null; i++) {
      await _logout();
    }
  }

  /// Opens the account last open, or another still signed in.
  Future<void> _restore() async {
    setState(() {
      _restoring = true;
      _restoreError = null;
    });
    var id = await Accounts.active();
    if (!_launched) {
      _launched = true;
      if (await _hub.launchAccount() case final launch? when await SessionStore(launch).savedSession() != null) {
        id = launch;
      }
    }
    if (await SessionStore(id).savedSession() == null) {
      final signedIn = await Accounts.all();
      if (signedIn.isNotEmpty) id = signedIn.first;
    }
    _store = SessionStore(id);
    Object? error;
    try {
      if (_expiredAway.remove(id) case final expired?) {
        _expired = expired;
      } else {
        final client = _opened[id]?.client ?? await _store.restore();
        if (client != null) _signedIn(client);
      }
    } catch (e) {
      debugPrint('session restore failed: $e');
      if ('$e'.contains('encrypted data is missing')) {
        // Restoring would make new keys under the old session, which no
        // other session would trust: a new sign-in makes a new one.
        await _store.clear();
        _notice =
            'This device\'s encrypted data was missing, so sign in again: it starts a new session. '
            'The old one can be signed out from Settings → Sessions.';
      } else {
        error = e;
      }
    }
    if (mounted) {
      setState(() {
        _restoring = false;
        _restoreError = error;
      });
    }
  }

  /// Gives up on a session that won't open: forgets it and its local data.
  Future<void> _forgetSession() async {
    try {
      await _store.clear();
      await _store.forgetLocalData();
    } catch (e) {
      debugPrint('forget session: $e');
    }
    if (mounted) setState(() => _restoreError = null);
  }

  @override
  void dispose() {
    for (final opened in _opened.values) {
      opened.events.cancel();
    }
    for (final account in _background.values) {
      account.stop();
    }
    _appearanceSync?.dispose();
    _dictionarySync?.dispose();
    super.dispose();
  }

  /// The look, and the words added to the dictionary, following the
  /// account across our devices.
  AppearanceSync? _appearanceSync;
  DictionarySync? _dictionarySync;

  void _signedIn(MiscordClient client) {
    _client = client;
    _notice = null;
    final id = _store.account;
    final userId = client.userId() ?? '';
    // Settings saved before there could be more accounts are the first's.
    final adopted = id == Accounts.first ? adoptSettingsFromBefore(userId) : null;
    _dictionarySync?.dispose();
    _dictionarySync = DictionarySync(
      ClientAccountSettings(client, DictionarySync.kind),
      userId: userId,
      ready: adopted,
    );
    _appearanceSync?.dispose();
    _appearanceSync = switch (AppearanceScope.maybeOf(context)) {
      final appearance? => AppearanceSync(appearance, ClientAccountSettings(client, AppearanceSync.kind)),
      null => null,
    };
    if (_opened[id]?.client != client) _watch(id, client);
    _hub.current = id;
    // Its home screen notifies for it now.
    _background.remove(id)?.stop();
    _waiting.remove(id);
    unawaited(Accounts.setActive(id));
    unawaited(_remember(id, client));
    unawaited(_openOthers());
  }

  /// Keeps every other account signed in here syncing and notifying.
  Future<void> _openOthers() async {
    for (final id in await Accounts.all()) {
      if (id == _store.account || _background.containsKey(id) || _expiredAway.containsKey(id)) continue;
      MiscordClient? client = _opened[id]?.client;
      try {
        client ??= await SessionStore(id).restore();
      } catch (e) {
        debugPrint('opening another account: $e');
      }
      // Opened meanwhile, or gone.
      if (client == null || !mounted || id == _store.account || _background.containsKey(id)) continue;
      if (_opened[id]?.client != client) _watch(id, client);
      final account = BackgroundAccount(
        account: id,
        client: client,
        hub: _hub,
        onWaiting: (waiting) {
          if (mounted && _background.containsKey(id)) setState(() => _waiting[id] = waiting);
        },
      );
      _background[id] = account;
      unawaited(account.start());
    }
  }

  /// Stops following [id] in the background, as it goes.
  void _stopBackground(String id) {
    _background.remove(id)?.stop();
    _waiting.remove(id);
  }

  /// Follows [client]'s session while it's signed in, open or not.
  void _watch(String id, MiscordClient client) {
    _opened.remove(id)?.events.cancel();
    _ownChanges.remove(id)?.cancel();
    Timer? soon;
    _ownChanges[id] = client.watchProfileChanges().listen((user) {
      if (user != client.userId()) return;
      // The homeserver rewrites our membership in every room: once for all.
      soon?.cancel();
      soon = Timer(const Duration(seconds: 2), () => unawaited(_remember(id, client)));
    }, onError: (Object e) => debugPrint('own profile: $e'));
    final store = SessionStore(id);
    final events = client.watchSession().listen((event) {
      final open = id == _store.account && _client == client;
      switch (event) {
        // Browser sign-ins use short-lived tokens; the old ones stop working.
        case SessionEvent_TokensRefreshed():
          store.save(client);
        // The device is kept: signing back in carries on where it was.
        case SessionEvent_SignedOut(softLogout: true) when client.signedInWithPassword():
          if (open) {
            setState(() => _expired = client);
          } else {
            _expiredAway[id] = client;
          }
        case SessionEvent_SignedOut():
          if (open) {
            _logout(
              notice:
                  'You were signed out, perhaps from another device or the server\'s account page. '
                  'Sign in again to carry on.',
            );
          } else {
            _forget(id, client);
          }
      }
    });
    _opened[id] = (client: client, events: events);
  }

  /// Keeps [id]'s name and picture for the switcher, from its own server,
  /// and lists the accounts again.
  Future<void> _remember(String id, MiscordClient client) async {
    final userId = client.userId() ?? '';
    try {
      final profile = await client.profile();
      final picture = switch (profile.avatarUrl) {
        final mxc? => await client.thumbnail(mxc: mxc, size: 96, animated: false),
        null => null,
      };
      await Accounts.saveInfo(id, userId: userId, name: profile.displayName, picture: picture);
    } catch (e) {
      debugPrint('account info: $e');
      if (await Accounts.info(id) == null) await Accounts.saveInfo(id, userId: userId);
    }
    await _listAccounts();
  }

  Future<void> _listAccounts() async {
    final accounts = await Accounts.infos();
    if (mounted) setState(() => _accounts = accounts);
  }

  /// Puts the open account away, keeping it syncing, before another opens.
  void _putAway() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    _hub.closed(_store.account);
    _appearanceSync?.dispose();
    _appearanceSync = null;
    _dictionarySync?.dispose();
    _dictionarySync = null;
    // A share waiting for one of its rooms isn't for the next.
    stagedShares.value = const {};
    _client = null;
    _expired = null;
  }

  Future<void> _switchTo(String id) async {
    if (id == _store.account && _client != null) return;
    if (!await _mayLeaveCall()) return;
    // What the switcher shows of the one left, as it is now.
    if (_client case final leaving?) unawaited(_remember(_store.account, leaving));
    setState(_putAway);
    await Accounts.setActive(id);
    await _restore();
  }

  /// Opens account [id] for [share], which its home screen takes from the
  /// hub once its list has the room.
  Future<void> _shareTo(String id, IncomingShare share) async {
    await _switchTo(id);
    if (_store.account == id) IncomingHub.instance.deliver(share);
  }

  /// Whether to go on, when that would leave a call: only one account's
  /// screen is up, and its call goes with it.
  Future<bool> _mayLeaveCall() async {
    if (!callInProgress.value || !mounted) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Leave the call?'),
        content: const Text('Switching accounts leaves the call you\'re in.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Stay')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Leave and switch')),
        ],
      ),
    );
    return leave ?? false;
  }

  /// Signs in to another account, in the first's place if it's free.
  Future<void> _addAccount() async {
    if (!await _mayLeaveCall()) return;
    final id = await SessionStore().savedSession() == null ? Accounts.first : await Accounts.add();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => _adding = SessionStore(id));
  }

  Future<void> _cancelAdding() async {
    final adding = _adding;
    setState(() => _adding = null);
    if (adding != null && adding.account != Accounts.first) await Accounts.remove(adding.account);
  }

  Future<void> _added(MiscordClient client) async {
    final adding = _adding;
    if (adding == null) return;
    final already = _accounts.where((a) => a.userId == client.userId() && a.id != adding.account).firstOrNull;
    if (already != null) {
      // The same account twice would be two sessions of one, each the
      // other's to verify; back to the one there is.
      setState(() => _adding = null);
      try {
        await adding.clear();
        await logout(client: client);
      } catch (e) {
        debugPrint('second sign-in: $e');
      }
      if (adding.account != Accounts.first) await Accounts.remove(adding.account);
      await _switchTo(already.id);
      _notice = null;
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text('You\'re already signed in as ${client.userId()}')));
      }
      return;
    }
    setState(() {
      _putAway();
      _adding = null;
      _store = adding;
      _signedIn(client);
    });
  }

  /// Forgets an account the server signed out while another was open.
  Future<void> _forget(String id, MiscordClient client) async {
    await _opened.remove(id)?.events.cancel();
    await _ownChanges.remove(id)?.cancel();
    _stopBackground(id);
    _expiredAway.remove(id);
    try {
      await stopBackgroundDelivery(client, account: id);
    } catch (e) {
      debugPrint('stop background delivery: $e');
    }
    if (client.userId() case final me?) await PrefsPlaceStore.forget(me);
    await Accounts.remove(id);
    await _listAccounts();
  }

  Future<void> _logout({String? notice}) async {
    final client = _client;
    if (client == null) return;
    final id = _store.account;
    final events = _opened.remove(id)?.events;
    final own = _ownChanges.remove(id);
    // Gone from sight at once: what's left happens behind the spinner, so a
    // second tap finds nothing to sign out.
    setState(() {
      _putAway();
      _notice = notice;
      _restoring = true;
    });
    // Streams from the core can take their time to close; they needn't hold
    // this up.
    for (final closing in [events?.cancel(), own?.cancel()]) {
      if (closing != null) unawaited(closing.catchError((Object e) => debugPrint('sign out: $e')));
    }
    try {
      await stopBackgroundDelivery(client, account: id);
    } catch (e) {
      debugPrint('stop background delivery: $e');
    }
    await _store.clear();
    if (client.userId() case final me?) await PrefsPlaceStore.forget(me);
    try {
      // The server's say isn't waited on for ever: the session's ours to drop.
      await logout(client: client).timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('logout failed: $e');
    }
    await Accounts.remove(id);
    // Another still signed in opens; otherwise, signing in again.
    if ((await Accounts.all()).isNotEmpty) {
      await _restore();
    } else {
      _store = SessionStore();
      await Accounts.setActive(Accounts.first);
      if (mounted) {
        setState(() {
          _accounts = const [];
          _restoring = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_adding case final adding?) {
      return LoginScreen(
        key: ValueKey('add-${adding.account}'),
        store: adding,
        onLoggedIn: _added,
        onCancel: _cancelAdding,
      );
    }
    if (_restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_restoreError case final error?) {
      return _RestoreFailed(error: error, onRetry: _restore, onSignOut: _forgetSession);
    }
    if (_expired case final expired?) {
      return ReauthScreen(
        userId: expired.userId() ?? '',
        onPassword: (password) => _reauthenticate(expired, password),
        onSignOut: () {
          setState(() {
            _expired = null;
            _client = expired;
          });
          _logout();
        },
      );
    }
    final client = _client;
    if (client == null) {
      return LoginScreen(store: _store, notice: _notice, onLoggedIn: (c) => setState(() => _signedIn(c)));
    }
    return HomeScreen(
      // Nothing of one account's screen carries over to another's.
      key: ValueKey('account-${_store.account}'),
      client: client,
      onSessionChanged: () => _store.save(client),
      onLogout: _logout,
      onAccountDeleted: () => _logout(notice: 'Your account is deleted.'),
      notifications: _hub.homeNotifier(_store.account),
      places: PrefsPlaceStore(client.userId() ?? ''),
      accounts: AccountChoices(
        current: _store.account,
        accounts: _accounts,
        onSwitch: _switchTo,
        onAdd: _addAccount,
        waiting: Map.of(_waiting),
        listOf: (id) => _background[id]?.list,
        clientOf: (id) => id == _store.account ? client : _background[id]?.client,
        onOpenRoom: (id, room) => _hub.openIn(id, (room: room, event: null, thread: null)),
        onShare: _shareTo,
        onReorder: (ids) async {
          await Accounts.reorder(ids);
          await _listAccounts();
        },
      ),
    );
  }
}

/// The saved session didn't open: say why, and offer to try again or sign out.
class _RestoreFailed extends StatelessWidget {
  const _RestoreFailed({required this.error, required this.onRetry, required this.onSignOut});

  final Object error;
  final VoidCallback onRetry;
  final VoidCallback onSignOut;

  Future<void> _confirmSignOut(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'This forgets the session on this device. Messages in encrypted rooms can be read again '
          'once you sign back in and verify, or unlock with your recovery key.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (sure ?? false) onSignOut();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.cloud_off_rounded, size: 48, color: c.textFaint),
                  const SizedBox(height: 16),
                  Text(
                    'Couldn\'t open your session',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 20),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'You\'re still signed in. This is often the connection; try again in a moment.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.textMuted),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    errorText(error),
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textFaint, fontSize: 12),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: onRetry, child: const Text('Try again')),
                  const SizedBox(height: 8),
                  TextButton(onPressed: () => _confirmSignOut(context), child: const Text('Sign out')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
