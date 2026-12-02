import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/appearance_sync.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/followed_threads.dart';

import 'screenshots/fake_client.dart';

void main() {
  test('the list reads leniently', () {
    expect(
      parseFollows(
        jsonEncode({
          'rooms': {
            '!a': [r'$1', r'$2', 3],
            '!b': 'nonsense',
          },
        }),
      ),
      {
        '!a': {r'$1', r'$2'},
      },
    );
    expect(parseFollows('not json'), isEmpty);
    expect(parseFollows('{}'), isEmpty);
  });

  test('followed threads with a reply lately show, and following shows at once', () async {
    final newest = sampleThreads.first.latest!.timestampMs.toInt();
    clock = () => DateTime.fromMillisecondsSinceEpoch(newest);
    addTearDown(() => clock = DateTime.now);
    final client = FakeClient()
      ..accountSettings[FollowedThreads.kind] = jsonEncode({
        'rooms': {
          '!miscord': [r'$lena-icon'],
        },
      });
    final followed = FollowedThreads(client, ClientAccountSettings(client, FollowedThreads.kind));
    addTearDown(followed.dispose);
    await pumpEventQueue();
    expect(followed.of('!miscord'), isEmpty, reason: 'the threads load when first asked for');
    await pumpEventQueue();
    expect([for (final t in followed.of('!miscord')) t.title], ['New server icon draft, thoughts?']);
    expect(followed.of('!other'), isEmpty);

    await followed.setFollowing('!miscord', r'$release', true);
    expect(client.followed, {r'!miscord/$release'});
    expect(followed.of('!miscord'), hasLength(2));

    // A week on, neither has had a reply lately.
    clock = () => DateTime.fromMillisecondsSinceEpoch(newest).add(const Duration(days: 8));
    expect(followed.of('!miscord'), isEmpty);
  });
}
