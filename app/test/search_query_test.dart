import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/rust/api/search.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/timeline/search_query.dart';

const _members = [
  Member(userId: '@lena:example.org', name: 'Lena Park'),
  Member(userId: '@kai:example.org', name: 'Kai'),
  Member(userId: '@k:other.org', name: 'Kaito'),
];
final _now = DateTime(2026, 11, 28, 19, 30);

SearchRequest _build(String query) => buildSearch(
  parseQuery(query),
  members: _members,
  channels: {'general': '!general', 'miscord-dev': '!miscord'},
  now: _now,
);

void main() {
  test('words and filters come apart, with quoted values', () {
    final q = parseQuery('release from:"Lena Park" notes has:link "exact words" weird:thing');
    expect(q.text, 'release notes exact words weird:thing');
    expect(q.filters, [(key: 'from', value: 'Lena Park'), (key: 'has', value: 'link')]);
  });

  test('from: takes names, user IDs and their start', () {
    expect(findMember('lena park', _members)?.userId, '@lena:example.org');
    expect(findMember('LenaPark', _members)?.userId, '@lena:example.org');
    expect(findMember('@kai:example.org', _members)?.userId, '@kai:example.org');
    expect(findMember('kai', _members)?.userId, '@kai:example.org');
    expect(findMember('@lena', _members)?.userId, '@lena:example.org');
    expect(findMember('nobody', _members), isNull);
  });

  test('days are dates, today or yesterday', () {
    expect(parseDay('2026-02-03', _now), DateTime(2026, 2, 3));
    expect(parseDay('today', _now), DateTime(2026, 11, 28));
    expect(parseDay('Yesterday', _now), DateTime(2026, 11, 27));
    expect(parseDay('2026-02-31', _now), isNull);
    expect(parseDay('soon', _now), isNull);
  });

  test('filters become the search', () {
    final r = _build('ship it from:kai in:#general has:image');
    expect(r.problem, isNull);
    expect(r.text, 'ship it');
    expect(r.filters.senders, ['@kai:example.org']);
    expect(r.filters.has, [SearchHas.image]);
    expect(r.rooms, ['!general']);

    final day = _build('during:2026-11-27');
    expect(day.filters.after, BigInt.from(DateTime(2026, 11, 27).millisecondsSinceEpoch));
    expect(day.filters.before, BigInt.from(DateTime(2026, 11, 28).millisecondsSinceEpoch));
    // "After" a day starts the day after, like Discord.
    expect(_build('after:yesterday').filters.after, BigInt.from(DateTime(2026, 11, 28).millisecondsSinceEpoch));
    expect(_build('before:today').filters.before, BigInt.from(DateTime(2026, 11, 28).millisecondsSinceEpoch));
  });

  test('a filter that means nothing says why', () {
    expect(_build('from:nobody').problem, contains('nobody'));
    expect(_build('in:void').problem, contains('void'));
    expect(_build('has:pizza').problem, contains('link'));
    expect(_build('before:someday').problem, contains('2026-11-28'));
  });

  test('the filter being typed is completed in place', () {
    expect(typingFilter('ship from:le'), (key: 'from', value: 'le'));
    expect(typingFilter('ship from:"Lena P'), isNull, reason: 'a space ends what suggestions match');
    expect(typingFilter('ship it'), isNull);
    expect(typingFilter('nope:x'), isNull);
    expect(completeFilter('ship from:le', 'from', 'Lena Park'), 'ship from:"Lena Park" ');
    expect(completeFilter('has:', 'has', 'link'), 'has:link ');
  });

  test('from: takes any whole user ID, member or not', () {
    expect(_build('from:@stranger:far.away').filters.senders, ['@stranger:far.away']);
    expect(_build('from:stranger').problem, isNotNull);
  });
}
