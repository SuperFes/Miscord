import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/any_app_key.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('keys picked in Miscord are Windows\' virtual-key codes', () {
    expect(AnyAppKey.virtualKey(LogicalKeyboardKey.keyV), 0x56);
    expect(AnyAppKey.virtualKey(LogicalKeyboardKey.digit3), 0x33);
    expect(AnyAppKey.virtualKey(LogicalKeyboardKey.f13), 0x7c);
    expect(AnyAppKey.virtualKey(LogicalKeyboardKey.numpad0), 0x60);
    expect(AnyAppKey.virtualKey(LogicalKeyboardKey.backquote), 0xc0);
    expect(AnyAppKey.virtualKey(LogicalKeyboardKey.controlLeft), 0xa2);
    expect(AnyAppKey.virtualKey(LogicalKeyboardKey.altRight), 0xa5);
    expect(AnyAppKey.virtualKey(LogicalKeyboardKey.capsLock), 0x14);
    expect(AnyAppKey.virtualKey(LogicalKeyboardKey.mediaPlay), isNull);
  });

  test('the runner\'s told the key, once, and stopped; its word on the key reaches us', () async {
    const channel = MethodChannel('miscord/talk-test');
    final calls = <String>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add('${call.method} ${call.arguments}');
      return null;
    });
    final key = AnyAppKey(channel: channel);
    final talked = <bool>[];
    await key.listen(LogicalKeyboardKey.keyV.keyId, talked.add);
    await key.listen(LogicalKeyboardKey.keyV.keyId, talked.add);
    expect(calls, ['listen 86']);

    Future<void> tell(bool down) => messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(MethodCall('talk', down)),
      (_) {},
    );
    await tell(true);
    await tell(false);
    expect(talked, [true, false]);

    await key.listen(null, talked.add);
    expect(calls.last, 'stop null');
    await key.listen(LogicalKeyboardKey.mediaPlay.keyId, talked.add);
    expect(calls, hasLength(2), reason: 'a key Windows has no code for is as none');
  });
}
