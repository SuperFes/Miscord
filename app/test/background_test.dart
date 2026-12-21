import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/background.dart';
import 'package:miscord/src/notifications.dart';
import 'package:miscord/src/rust/api/client.dart';
import 'package:miscord/src/screens/settings_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Flutter's tests answer every HTTP request with 400; these talk to a
/// local server, so they put real networking back.
class _RealHttp extends HttpOverrides {}

Future<String> _gateway(String endpoint) =>
    HttpOverrides.runWithHttpOverrides(() => matrixGatewayFor(endpoint), _RealHttp());

class _Client implements MiscordClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Which rooms are read: as the last sync left them, and as the homeserver says.
class _ReadClient implements MiscordClient {
  _ReadClient({this.synced = const {}, this.server = const {}, this.serverFails = false});
  final Set<String> synced;
  final Set<String> server;
  final bool serverFails;
  List<String>? asked;

  @override
  List<String> readNow({required List<String> roomIds}) => roomIds.where(synced.contains).toList();

  @override
  Future<List<String>> readOnServer({required List<String> roomIds}) async {
    asked = roomIds;
    if (serverFails) throw Exception('offline');
    return roomIds.where(server.contains).toList();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Showing implements SystemNotifier {
  final rooms = ['!a', '!b', '!c'];
  final cleared = <String>[];

  @override
  Future<List<String>> showingFor(String account) async => rooms;

  @override
  Future<void> clearFor(String roomId, String account) async => cleared.add(roomId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(
  WidgetTester tester, {
  List<String> distributors = const [],
  Future<bool> Function()? fullScreenCalls,
  VoidCallback? allowFullScreenCalls,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: SingleChildScrollView(
          child: NotificationSettings(
            client: _Client(),
            supported: true,
            distributors: () async => distributors,
            fullScreenCalls: fullScreenCalls ?? () async => true,
            allowFullScreenCalls: allowFullScreenCalls,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Matrix gateway for a UnifiedPush endpoint', () {
    late HttpServer server;
    var answer = <String, Object?>{};

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) {
        if (request.uri.path == '/_matrix/push/v1/notify') {
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode(answer));
        } else {
          request.response.statusCode = 404;
        }
        request.response.close();
      });
    });
    tearDown(() => server.close(force: true));

    test('a push server with its own gateway is used', () async {
      answer = {
        'unifiedpush': {'gateway': 'matrix'},
      };
      final endpoint = 'http://127.0.0.1:${server.port}/upABC?up=1';
      expect(await _gateway(endpoint), 'http://127.0.0.1:${server.port}/_matrix/push/v1/notify');
    });

    test('otherwise the public gateway', () async {
      answer = {'something': 'else'};
      expect(await _gateway('http://127.0.0.1:${server.port}/upABC'), defaultMatrixGateway);
      expect(await _gateway('not a url'), defaultMatrixGateway);
    });
  });

  group('notifications read elsewhere', () {
    test('go, whether our sync has caught up or only the homeserver knows', () async {
      final client = _ReadClient(synced: {'!a'}, server: {'!b'});
      final notifier = _Showing();
      await clearReadElsewhere(client, notifier, 'default');
      expect(notifier.cleared, unorderedEquals(['!a', '!b']));
      expect(client.asked, ['!b', '!c'], reason: 'only what our sync still has unread');
    });

    test('the homeserver out of reach, what our sync knows still goes', () async {
      final client = _ReadClient(synced: {'!c'}, serverFails: true);
      final notifier = _Showing();
      await clearReadElsewhere(client, notifier, 'default');
      expect(notifier.cleared, ['!c']);
    });

    test('all read as synced, the homeserver isn\'t asked', () async {
      final client = _ReadClient(synced: {'!a', '!b', '!c'});
      final notifier = _Showing();
      await clearReadElsewhere(client, notifier, 'default');
      expect(notifier.cleared, unorderedEquals(['!a', '!b', '!c']));
      expect(client.asked, isNull);
    });
  });

  group('notification settings', () {
    testWidgets('periodic checks by default; a choice is saved', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await _pump(tester, distributors: ['io.heckel.ntfy']);
      expect(tester.widget<RadioGroup<Delivery>>(find.byType(RadioGroup<Delivery>)).groupValue, Delivery.fallback);

      await tester.ensureVisible(find.text(Delivery.hourly.label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Delivery.hourly.label));
      await tester.pumpAndSettle();
      expect(await Delivery.load(), Delivery.hourly);
    });

    testWidgets('UnifiedPush needs a distributor', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await _pump(tester);
      expect(find.textContaining('Install a UnifiedPush distributor'), findsOneWidget);
      await tester.tap(find.text(Delivery.unifiedPush.label));
      await tester.pumpAndSettle();
      expect(await Delivery.load(), Delivery.fallback);
    });

    testWidgets('a distributor picker when there are several', (tester) async {
      SharedPreferences.setMockInitialValues({Delivery.preferenceKey: Delivery.unifiedPush.name});
      await _pump(tester, distributors: ['io.heckel.ntfy', 'org.unifiedpush.distributor.nextpush']);
      expect(find.text('Distributor'), findsOneWidget);
      expect(find.text('ntfy'), findsOneWidget);
    });

    testWidgets('with UnifiedPush, says when calls can\'t ring full screen, and opens where to allow it', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({Delivery.preferenceKey: Delivery.unifiedPush.name});
      var allowed = false;
      await _pump(
        tester,
        distributors: ['io.heckel.ntfy'],
        fullScreenCalls: () async => allowed,
        allowFullScreenCalls: () => allowed = true,
      );
      const note = 'Calls ring as a pop-up notification';
      expect(find.textContaining(note), findsOneWidget);
      await tester.ensureVisible(find.text('Allow full-screen calls'));
      await tester.tap(find.text('Allow full-screen calls'));
      // Back from Android's settings.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.textContaining(note), findsNothing, reason: 'allowed');
    });

    testWidgets('without UnifiedPush, nothing rings while closed, so nothing to say', (tester) async {
      SharedPreferences.setMockInitialValues({Delivery.preferenceKey: Delivery.hourly.name});
      await _pump(tester, distributors: ['io.heckel.ntfy'], fullScreenCalls: () async => false);
      expect(find.textContaining('Calls ring as a pop-up notification'), findsNothing);
    });
  });
}
