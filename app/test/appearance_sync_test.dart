import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/appearance.dart';
import 'package:miscord/src/appearance_sync.dart';
import 'package:miscord/src/message_header.dart';
import 'package:miscord/src/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Account implements AccountSettings {
  final incoming = StreamController<String>();
  final saved = <Map<String, Object?>>[];

  @override
  Stream<String> watch() => incoming.stream;

  @override
  Future<void> save(String json) async => saved.add(jsonDecode(json) as Map<String, Object?>);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('what another device picked shows here, except what suits one screen', () async {
    final appearance = Appearance(const AppearanceSettings(chatTextSize: 18, density: MessageDensity.compact));
    final account = _Account();
    final sync = AppearanceSync(appearance, account, wait: Duration.zero);
    addTearDown(sync.dispose);

    account.incoming.add(
      jsonEncode({
        'theme': 'miscord-light',
        'accent': '#ff8800',
        'shape': 'squircle',
        'chat_font': 'mono',
        'saturation': 0.5,
        'reduce_motion': true,
        // Per device: not taken from the account even if it's there.
        'chat_text_size': 12,
      }),
    );
    await pumpEventQueue();
    final v = appearance.value;
    expect(v.theme, 'miscord-light');
    expect((v.accent, v.customAccent), (AccentSource.custom, const Color(0xffff8800)));
    expect((v.shape, v.chatFont, v.saturation, v.reduceMotion), (ShapeStyle.squircle, ChatFont.mono, 0.5, true));
    expect((v.chatTextSize, v.density), (18, MessageDensity.compact));
    // Kept on this device too, for the next start before any sync.
    expect((await Appearance.load()).value.shape, ShapeStyle.squircle);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(account.saved, isEmpty, reason: 'not sent back where it came from');

    // A theme file this device hasn't got leaves its theme alone.
    account.incoming.add(jsonEncode({'theme': 'file:only-on-the-laptop'}));
    await pumpEventQueue();
    expect(appearance.value.theme, 'miscord-light');
  });

  test('a change here goes to the account once it settles, and only the shared part', () async {
    final appearance = Appearance();
    final account = _Account();
    final sync = AppearanceSync(appearance, account, wait: const Duration(milliseconds: 20));
    addTearDown(sync.dispose);

    await appearance.setSaturation(0.9);
    await appearance.setSaturation(0.7);
    await appearance.setChatTextSize(19);
    expect(account.saved, isEmpty, reason: 'still settling');
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(account.saved, hasLength(1));
    expect(account.saved.single['saturation'], 0.7);
    expect(account.saved.single.containsKey('chat_text_size'), isFalse);

    // The text size alone isn't the account's business.
    await appearance.setChatTextSize(13);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(account.saved, hasLength(1));
  });

  test('phones and computers each keep their own message headers', () async {
    final spare = HeaderLayout.cozy.withShown(HeaderPiece.tags, false);
    final desk = Appearance()..phone = false;
    final account = _Account();
    final sync = AppearanceSync(desk, account, wait: Duration.zero);
    addTearDown(sync.dispose);

    // A phone's layout, as it came from one: the computer keeps its own,
    // and sends the phone's back as it was beside it.
    final phones = {'cozy': spare.encode(), 'compact': HeaderLayout.compact.encode()};
    account.incoming.add(
      jsonEncode({
        'headers': {'phone': phones},
      }),
    );
    await pumpEventQueue();
    expect(desk.value.cozyHeader, HeaderLayout.cozy);
    await desk.setSaturation(0.5);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    final sent = account.saved.last['headers'] as Map<String, Object?>;
    expect(sent['phone'], phones);
    expect((sent['desktop'] as Map)['cozy'], HeaderLayout.cozy.encode());

    // A phone takes the phones' layout.
    final phone = Appearance()..phone = true;
    await phone.applySynced(jsonDecode(jsonEncode({'headers': sent})) as Map<String, Object?>);
    expect(phone.value.cozyHeader, spare);
  });
}
