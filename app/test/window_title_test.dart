import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/window_title.dart';

void main() {
  test('the title says what is chosen, leaving out what there is nothing to say for', () {
    expect(
      windowTitle(TitlePart.standard, unread: 3, channel: '#general', server: 'Game Night', call: 'Werk'),
      '(3) #general · Game Night · 🔊 Werk – Miscord',
    );
    expect(
      windowTitle(TitlePart.standard, channel: '#general', server: 'Game Night'),
      '#general · Game Night – Miscord',
    );
    expect(windowTitle(TitlePart.standard, unread: 2), '(2) Miscord', reason: 'as it always was');
    expect(windowTitle(TitlePart.standard), 'Miscord');
    expect(windowTitle(TitlePart.standard, channel: 'Kai'), 'Kai – Miscord', reason: 'a DM: no server');
    expect(
      windowTitle({TitlePart.channel}, unread: 3, channel: '#general', server: 'Game Night', call: 'Werk'),
      '#general – Miscord',
    );
    expect(windowTitle({}, unread: 3, channel: '#general'), 'Miscord');
    expect(
      windowTitle({TitlePart.account, TitlePart.channel}, channel: '#general', account: '@me:x'),
      '#general · @me:x – Miscord',
    );
  });

  test("in the call's own channel, the call says it once", () {
    expect(
      windowTitle(TitlePart.standard, channel: 'Werk', server: 'Game Night', call: 'Werk'),
      'Game Night · 🔊 Werk – Miscord',
    );
    expect(windowTitle({TitlePart.channel}, channel: 'Werk', call: 'Werk'), 'Werk – Miscord');
  });

  test('the choice is saved as keys, and read back skipping any unknown', () {
    expect(TitlePart.decode(null), TitlePart.standard);
    expect(TitlePart.decode(''), isEmpty);
    expect(TitlePart.decode(TitlePart.encode({TitlePart.call, TitlePart.unread})), {TitlePart.unread, TitlePart.call});
    expect(TitlePart.decode('server,weather'), {TitlePart.server});
  });
}
