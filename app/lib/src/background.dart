import 'dart:convert';
import 'dart:io';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unifiedpush_platform_interface/unifiedpush_platform_interface.dart';
import 'package:workmanager/workmanager.dart';

import 'event_reminders.dart';
import 'notifications.dart';
import 'dirs.dart';
import 'rust/api/client.dart' as rust;
import 'rust/frb_generated.dart';
import 'proxy.dart' show startProxy;
import 'session_store.dart';
import 'l10n.dart';
import 'sailfish.dart' show isSailfish, sailfishBackground;

/// How notifications reach an Android phone while Miscord is closed.
/// Whichever is chosen, mute, levels and the account's rules still apply.
enum Delivery {
  /// Nothing while closed; the unread counts catch up on opening.
  whileOpen,

  /// A catch-up check every so often, batched by Android with other apps'
  /// work. Doze stretches the gaps overnight.
  every15Minutes(every: Duration(minutes: 15)),
  hourly(every: Duration(hours: 1)),
  fewTimesADay(every: Duration(hours: 6)),

  /// The homeserver pings a UnifiedPush distributor (ntfy and others), which
  /// wakes Miscord to fetch the message itself.
  unifiedPush;

  const Delivery({this.every});

  String get label => switch (this) {
    Delivery.whileOpen => words.onlyWhileMiscordIsOpen,
    Delivery.every15Minutes => words.checkEvery15Minutes,
    Delivery.hourly => words.checkEveryHour,
    Delivery.fewTimesADay => words.checkAFewTimesADay,
    Delivery.unifiedPush => words.instantlyWithUnifiedpush,
  };
  String get detail => switch (this) {
    Delivery.every15Minutes ||
    Delivery.hourly ||
    Delivery.fewTimesADay when isSailfish => words.sailfishKeepsCheckingDetail,
    Delivery.whileOpen => words.noBackgroundActivityAtAll,
    Delivery.every15Minutes => words.lightOnBatteryAndroidMayWait,
    Delivery.hourly => words.lighterStill,
    Delivery.fewTimesADay => words.aboutEvery6Hours,
    Delivery.unifiedPush => words.throughADistributorAppSuchAs,
  };
  final Duration? every;

  static const preferenceKey = 'notification_delivery';

  /// Periodic checks when nothing has been chosen: no extra app needed.
  static const fallback = Delivery.every15Minutes;

  static Future<Delivery> load() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(preferenceKey);
    return Delivery.values.where((d) => d.name == name).firstOrNull ?? fallback;
  }
}

/// Background delivery through Android's own (WorkManager, UnifiedPush).
bool get backgroundDeliverySupported => !kIsWeb && Platform.isAndroid;

/// Whether there's a choice of what happens while Miscord is closed: on
/// Android, and on Sailfish OS, where it keeps running out of sight and
/// the runner wakes the phone to check (no UnifiedPush there).
bool get deliveryChoiceOffered => backgroundDeliverySupported || isSailfish;

/// The choices [deliveryChoiceOffered] offers here.
List<Delivery> get deliveryChoices => [
  for (final d in Delivery.values)
    if (!isSailfish || d != Delivery.unifiedPush) d,
];

const _checkTask = 'miscord-check';

/// We only use UnifiedPush on Android, so we talk to its Android plugin
/// directly; the umbrella package would pull Linux plugins into desktop
/// builds (window_manager, webcrypto). A registration per account signed
/// in, each with its own endpoint and pusher: the first's is the default
/// one, as before there could be more.
UnifiedPushPlatform get _push => UnifiedPushPlatform.instance;

/// [account]'s UnifiedPush registration.
String _instanceOf(String account) => account == Accounts.first ? 'default' : account;

/// The account a UnifiedPush registration is for.
String _accountOf(String instance) => instance == 'default' ? Accounts.first : instance;

/// Installed UnifiedPush distributors, as Android package names.
Future<List<String>> pushDistributors() async => backgroundDeliverySupported ? _push.getDistributors(const []) : [];

/// The distributor UnifiedPush uses, if one is chosen.
Future<String?> pushDistributor() async => backgroundDeliverySupported ? _push.getDistributor() : null;

/// Where the homeserver pushes [account]'s notifications.
String _endpointKey(String account) =>
    account == Accounts.first ? 'unifiedpush_endpoint' : 'unifiedpush_endpoint.$account';

/// Used when a push server doesn't run its own Matrix gateway.
const defaultMatrixGateway = 'https://matrix.gateway.unifiedpush.org/_matrix/push/v1/notify';

/// Starts using [delivery], for every account signed in: schedules or
/// cancels the periodic check, and registers each with or leaves the
/// UnifiedPush distributor.
Future<void> applyDelivery(Delivery delivery, {String? distributor}) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(Delivery.preferenceKey, delivery.name);
  if (isSailfish) {
    await sailfishBackground(delivery.every);
    return;
  }
  if (!backgroundDeliverySupported) return;

  if (delivery.every case final every?) {
    await Workmanager().registerPeriodicTask(
      _checkTask,
      _checkTask,
      frequency: every,
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    );
  } else {
    await Workmanager().cancelByUniqueName(_checkTask);
  }

  final accounts = await Accounts.all();
  if (delivery == Delivery.unifiedPush) {
    if (distributor != null) await _push.saveDistributor(distributor);
    // Each endpoint arrives in [_onNewEndpoint], which sets its pusher.
    for (final account in accounts) {
      await _push.register(_instanceOf(account), const [], null, null);
    }
  } else {
    for (final account in accounts) {
      final client = await SessionStore(account).restore().catchError((Object _) => null);
      if (client != null) await _leaveUnifiedPush(account, client);
    }
  }
}

/// Stops [account]'s background delivery, before signing it out; the
/// periodic check stops too when it's the last signed in.
Future<void> stopBackgroundDelivery(rust.MiscordClient client, {String account = Accounts.first}) async {
  if (!backgroundDeliverySupported) return;
  if ((await Accounts.all()).every((a) => a == account)) await Workmanager().cancelByUniqueName(_checkTask);
  await _leaveUnifiedPush(account, client);
}

Future<void> _leaveUnifiedPush(String account, rust.MiscordClient client) async {
  final prefs = await SharedPreferences.getInstance();
  final endpoint = prefs.getString(_endpointKey(account));
  if (endpoint == null) return;
  try {
    await client.removePusher(pushkey: endpoint);
  } catch (e) {
    debugPrint('remove pusher: $e');
  }
  await _push.unregister(_instanceOf(account));
  await prefs.remove(_endpointKey(account));
}

/// Sets up delivery on every start, including when a push wakes the app
/// in the background. Call early in `main`.
Future<void> initBackgroundDelivery() async {
  if (!backgroundDeliverySupported) return;
  await Workmanager().initialize(checkInBackground);
  await _push.initializeCallback(
    onNewEndpoint: (endpoint, instance) => _onNewEndpoint(endpoint.url, _accountOf(instance)),
    onMessage: (_, instance) => notifyFromBackground(only: _accountOf(instance)),
    onUnregistered: (instance) =>
        SharedPreferences.getInstance().then((p) => p.remove(_endpointKey(_accountOf(instance)))),
  );
}

/// Re-applies the saved choice when the app opens: schedules the default
/// periodic check on first run, and repeats the UnifiedPush registration
/// the plugin asks for on every start.
Future<void> resumeDelivery() async {
  if (isSailfish) {
    final delivery = await Delivery.load();
    await applyDelivery(delivery == Delivery.unifiedPush ? Delivery.fallback : delivery);
    return;
  }
  if (!backgroundDeliverySupported) return;
  final delivery = await Delivery.load();
  if (delivery == Delivery.unifiedPush && await _push.getDistributor() == null) {
    // The distributor was uninstalled; fall back to checking.
    await applyDelivery(Delivery.fallback);
    return;
  }
  await applyDelivery(delivery);
}

/// A new or changed endpoint: tell [account]'s homeserver where to push.
Future<void> _onNewEndpoint(String endpoint, String account) async {
  final prefs = await SharedPreferences.getInstance();
  final key = _endpointKey(account);
  final old = prefs.getString(key);
  final store = SessionStore(account);
  final client = await store.restore();
  if (client == null) return;
  try {
    if (old != null && old != endpoint) await client.removePusher(pushkey: old);
    await client.setPusher(
      pushkey: endpoint,
      gatewayUrl: await matrixGatewayFor(endpoint),
      deviceName: words.miscordOnAndroid,
    );
    await prefs.setString(key, endpoint);
  } catch (e) {
    debugPrint('set pusher: $e');
  } finally {
    await store.save(client);
  }
}

/// The Matrix push gateway for a UnifiedPush endpoint. Push servers that
/// run one (ntfy does) answer `GET /_matrix/push/v1/notify` on their own
/// host with `{"unifiedpush": {"gateway": "matrix"}}`.
Future<String> matrixGatewayFor(String endpoint, {HttpClient? http}) async {
  final uri = Uri.tryParse(endpoint);
  if (uri == null || !uri.hasAuthority) return defaultMatrixGateway;
  final candidate = Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: '/_matrix/push/v1/notify',
  ).toString();
  final client = http ?? HttpClient();
  client.connectionTimeout = const Duration(seconds: 5);
  try {
    final request = await client.getUrl(Uri.parse(candidate));
    final response = await request.close().timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) return defaultMatrixGateway;
    final body = jsonDecode(await response.transform(utf8.decoder).join());
    if (body is Map && body['unifiedpush'] is Map && body['unifiedpush']['gateway'] == 'matrix') return candidate;
  } catch (e) {
    debugPrint('gateway discovery for $endpoint: $e');
  } finally {
    if (http == null) client.close();
  }
  return defaultMatrixGateway;
}

/// WorkManager's entry point, in its own isolate.
@pragma('vm:entry-point')
void checkInBackground() {
  Workmanager().executeTask((task, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    await notifyFromBackground();
    return true;
  });
}

/// Catches up once, for every account signed in or [only] the one a push
/// was for, and shows what should notify. If the app is open in this
/// process its sync already did, and this shows nothing.
Future<void> notifyFromBackground({String? only}) async {
  try {
    await loadWords();
    await _ensureRust();
    final accounts = await Accounts.all();
    if (accounts.isEmpty) return;
    // Which account each is for, with more than one signed in.
    final labels = <String, String?>{
      for (final account in accounts) account: accounts.length < 2 ? null : (await Accounts.info(account))?.userId,
    };
    await Future.wait([
      for (final account in accounts)
        if (only == null || only == account) _check(account, labels[account]),
    ]);
  } catch (e) {
    debugPrint('background check: $e');
  }
}

Future<void> _check(String account, String? label) async {
  try {
    final store = SessionStore(account);
    final client = await store.restore();
    if (client == null) return;
    final rust.BackgroundFound found;
    final callers = <String, String>{};
    try {
      found = await client.backgroundCheck();
      // Who's calling, by name.
      for (final call in found.rings) {
        try {
          callers[call.caller] = (await client.userCard(userId: call.caller)).displayName ?? call.caller;
        } catch (_) {
          callers[call.caller] = call.caller;
        }
      }
    } finally {
      // Short-lived tokens may have been refreshed even if the check failed;
      // the old ones stop working.
      await store.save(client);
    }
    // Inside the open app (a push while it's up), the app's own answers taps.
    final notifier = await SystemNotifier.create(onOpen: (_) {}, askPermission: false, takeTaps: false);
    // Read on another device since: those notifications go. The homeserver
    // pushes when our unread count changes, so this comes soon after.
    if (notifier != null) await clearReadElsewhere(client, notifier, account);
    if (notifier != null) {
      try {
        await rescheduleRemindersInBackground(client, notifier, account: account, label: label);
      } catch (e) {
        debugPrint('event reminders in the background: $e');
      }
    }
    if (found.notifications.isEmpty && found.rings.isEmpty) return;
    for (final call in found.rings) {
      await notifier?.ring(call, callers[call.caller] ?? call.caller, account: account, label: label);
    }
    for (final n in found.notifications) {
      await notifier?.showFor(n, (channel: null, server: null), account: account, label: label);
    }
    await notifier?.flush();
    if (found.rings.isEmpty || notifier == null) return;
    // Taken down as soon as the caller hangs up, or we answer or decline
    // on another device, rather than ringing out. If Android freezes us
    // first, the notification still times out with the ring.
    try {
      await client
          .followRings()
          .forEach((room) => notifier.stopRingingFor(room, account))
          .timeout(_followRingsAtMost, onTimeout: () {});
    } finally {
      await store.save(client);
    }
  } catch (e) {
    debugPrint('background check: $e');
  }
}

/// Takes down [account]'s notifications for rooms read since, on this
/// device or another.
Future<void> clearReadElsewhere(rust.MiscordClient client, SystemNotifier notifier, String account) async {
  try {
    final showing = (await notifier.showingFor(account)).toSet().toList();
    if (showing.isEmpty) return;
    final read = client.readNow(roomIds: showing).toSet();
    // Our sync may be behind: an app Android froze in the background,
    // woken by the push for the read, hasn't caught up. The homeserver knows.
    final left = showing.where((room) => !read.contains(room)).toList();
    if (left.isNotEmpty) {
      try {
        read.addAll(await client.readOnServer(roomIds: left));
      } catch (e) {
        debugPrint('clear read notifications, asking the homeserver: $e');
      }
    }
    for (final room in read) {
      await notifier.clearFor(room, account);
    }
  } catch (e) {
    debugPrint('clear read notifications: $e');
  }
}

/// Longer than any ring: a safety net should following never end.
const _followRingsAtMost = Duration(minutes: 3);

Future<void> _ensureRust() async {
  if (!RustLib.instance.initialized) {
    await RustLib.init();
    await useDirs();
  }
  // This isolate's own requests too.
  await startProxy();
}
