import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/away.dart';
import 'package:miscord/src/rust/api/away.dart';
import 'package:miscord/src/rust/api/types.dart' show UserStatus;
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshots/fake_client.dart';

void main() {
  test("a meeting puts it in our status until it ends, and our own status is left alone", () async {
    SharedPreferences.setMockInitialValues({
      MeetingStatus.urlKey: 'https://cal.example.org/basic.ics',
      MeetingStatus.onKey: true,
    });
    CalendarBusy? busy = CalendarBusy(untilMs: BigInt.from(1000), title: 'Stand-up');
    UserStatus? status;
    final asked = <String>[];
    final meetings = MeetingStatus(
      FakeClient(),
      busy: (url) async {
        asked.add(url);
        return busy;
      },
      status: () async => status,
      setStatus: (s) async => status = s,
    );
    await meetings.check();
    expect(asked, ['https://cal.example.org/basic.ics']);
    expect(status?.text, 'In a meeting');
    expect(status?.expiresTs, BigInt.from(1000));

    // Another straight after: it runs on.
    busy = CalendarBusy(untilMs: BigInt.from(2000), title: 'Review');
    await meetings.check();
    expect(status?.expiresTs, BigInt.from(2000));

    // Over early: it goes.
    busy = null;
    await meetings.check();
    expect(status, isNull);

    // Our own status stays, meeting or not.
    status = UserStatus(emoji: '🎮', text: 'raiding');
    busy = CalendarBusy(untilMs: BigInt.from(3000), title: 'Planning');
    await meetings.check();
    expect(status?.text, 'raiding');

    // Turned off: ours goes, and the calendar isn't read.
    status = null;
    await meetings.check();
    expect(status?.text, 'In a meeting');
    await (await SharedPreferences.getInstance()).setBool(MeetingStatus.onKey, false);
    asked.clear();
    await meetings.check();
    expect(asked, isEmpty);
    expect(status, isNull, reason: 'ours goes with it');
  });
}
