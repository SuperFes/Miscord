// A reply typed into a Plasma notification reaches Miscord. Plasma sends it
// as NotificationReplied to the connection that showed the notification
// alone, which is the notifications plugin's (patched in
// vendor/flutter_local_notifications_linux).
//
// Against a stand-in notification server on a bus of its own: run with
// tool/private_bus_test.sh, which starts one. Never on the real session
// bus, where it would show a real notification.

import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

/// Plasma, as far as replies go: takes a notification, and answers it with
/// a reply sent only to whoever showed it.
class _Plasma extends DBusObject {
  _Plasma() : super(DBusObjectPath('/org/freedesktop/Notifications'));

  final shownBy = Completer<String>();

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall methodCall) async {
    if (methodCall.interface != 'org.freedesktop.Notifications') return DBusMethodErrorResponse.unknownInterface();
    switch (methodCall.name) {
      case 'GetCapabilities':
        return DBusMethodSuccessResponse([
          DBusArray.string(['body', 'actions', 'inline-reply']),
        ]);
      case 'GetServerInformation':
        return DBusMethodSuccessResponse([
          const DBusString('Stand-in'),
          const DBusString('Miscord'),
          const DBusString('1'),
          const DBusString('1.2'),
        ]);
      case 'Notify':
        if (!shownBy.isCompleted) shownBy.complete(methodCall.sender!);
        return DBusMethodSuccessResponse([const DBusUint32(7)]);
      case 'CloseNotification':
        return DBusMethodSuccessResponse();
    }
    return DBusMethodErrorResponse.unknownMethod();
  }
}

void main() {
  final privateBus = Platform.environment['MISCORD_PRIVATE_BUS'] == '1';

  test('a reply typed into the notification comes back as the inline-reply action, with its text', () async {
    final server = DBusClient.session();
    addTearDown(server.close);
    final plasma = _Plasma();
    await server.requestName('org.freedesktop.Notifications');
    await server.registerObject(plasma);

    final responses = StreamController<NotificationResponse>();
    final plugin = LinuxFlutterLocalNotificationsPlugin();
    await plugin.initialize(
      settings: const LinuxInitializationSettings(defaultActionName: 'Open'),
      onDidReceiveNotificationResponse: responses.add,
    );
    await plugin.show(
      id: 1,
      title: 'Kai',
      body: 'ship it',
      notificationDetails: const LinuxNotificationDetails(
        actions: [LinuxNotificationAction(key: 'inline-reply', label: 'Reply')],
      ),
      payload: 'the room',
    );
    final sender = await plasma.shownBy.future.timeout(const Duration(seconds: 5));
    await server.emitSignal(
      destination: sender,
      path: DBusObjectPath('/org/freedesktop/Notifications'),
      interface: 'org.freedesktop.Notifications',
      name: 'NotificationReplied',
      values: const [DBusUint32(7), DBusString('on my way')],
    );
    // And closed, as Plasma does after sending it.
    await server.emitSignal(
      path: DBusObjectPath('/org/freedesktop/Notifications'),
      interface: 'org.freedesktop.Notifications',
      name: 'NotificationClosed',
      values: const [DBusUint32(7), DBusUint32(3)],
    );
    final reply = await responses.stream.first.timeout(const Duration(seconds: 5));
    expect(reply.actionId, 'inline-reply');
    expect(reply.input, 'on my way');
    expect(reply.payload, 'the room');
  }, skip: privateBus && Platform.isLinux ? false : 'needs a bus of its own: tool/private_bus_test.sh');
}
