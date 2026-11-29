import '../rust/api/search.dart';
import '../rust/api/types.dart';

/// Filters typed into the search box, Discord-style: `from:`, `in:`,
/// `has:`, and `before:`, `after:` or `during:` a day.
const filterKeys = ['from', 'in', 'has', 'before', 'after', 'during'];

/// What `has:` takes, and what each means.
const hasValues = {
  'link': SearchHas.link,
  'image': SearchHas.image,
  'video': SearchHas.video,
  'sound': SearchHas.audio,
  'file': SearchHas.file,
};

/// One `key:value` filter, as typed.
typedef QueryFilter = ({String key, String value});

/// A search box's text split into words and filters.
class ParsedQuery {
  const ParsedQuery(this.text, this.filters);

  /// The words to look for.
  final String text;
  final List<QueryFilter> filters;

  Iterable<String> values(String key) => filters.where((f) => f.key == key).map((f) => f.value);
}

final _token = RegExp(r'(\w+):(?:"([^"]*)"|(\S*))|"([^"]*)"|(\S+)');

/// Splits [input] into words and filters. A filter's value may be quoted
/// when it has spaces: `from:"Lena Park"`.
ParsedQuery parseQuery(String input) {
  final words = <String>[];
  final filters = <QueryFilter>[];
  for (final m in _token.allMatches(input)) {
    final key = m.group(1)?.toLowerCase();
    if (key != null && filterKeys.contains(key)) {
      final value = (m.group(2) ?? m.group(3) ?? '').trim();
      if (value.isNotEmpty) filters.add((key: key, value: value));
    } else {
      words.add(m.group(4) ?? m.group(5) ?? m.group(0)!);
    }
  }
  return ParsedQuery(words.join(' '), filters);
}

/// A day as `before:`/`after:`/`during:` take it: `2026-11-28`, `today`
/// or `yesterday`, in local time.
DateTime? parseDay(String value, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  switch (value.toLowerCase()) {
    case 'today':
      return today;
    case 'yesterday':
      return DateTime(today.year, today.month, today.day - 1);
  }
  final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(value);
  if (m == null) return null;
  final (y, mo, d) = (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  final day = DateTime(y, mo, d);
  // 2026-02-31 rolls over into March; that's not a day.
  return day.month == mo && day.day == d ? day : null;
}

String _squash(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');

/// Who `from:` [value] means: a user ID, a name, or the start of a user ID
/// without the server.
Member? findMember(String value, Iterable<Member> members) {
  final want = _squash(value.startsWith('@') ? value.substring(1) : value);
  Member? byLocalpart;
  for (final m in members) {
    if (_squash(m.userId) == _squash(value) || _squash(m.name) == want) return m;
    final localpart = m.userId.substring(1).split(':').first.toLowerCase();
    if (localpart == want) byLocalpart ??= m;
  }
  return byLocalpart;
}

/// The search a box's text makes, or why it can't be made.
typedef SearchRequest = ({String text, SearchFilters filters, List<String>? rooms, String? problem});

/// Turns [query] into what to search: [members] answer `from:`, [channels]
/// (name to room ID) answer `in:`, which replaces the chosen scope's rooms.
SearchRequest buildSearch(
  ParsedQuery query, {
  required Iterable<Member> members,
  required Map<String, String> channels,
  required DateTime now,
}) {
  SearchRequest fail(String problem) =>
      (text: query.text, filters: const SearchFilters(senders: [], has: []), rooms: null, problem: problem);

  final senders = <String>[];
  for (final name in query.values('from')) {
    final member = findMember(name, members);
    // A whole user ID needs no member list to look it up in.
    final id = member?.userId ?? (RegExp(r'^@[^:\s]+:\S+$').hasMatch(name) ? name : null);
    if (id == null) return fail('No one here is called "$name".');
    senders.add(id);
  }
  final has = <SearchHas>[];
  for (final value in query.values('has')) {
    final h = hasValues[value.toLowerCase()];
    if (h == null) return fail('has: takes ${hasValues.keys.join(', ')}.');
    has.add(h);
  }
  List<String>? rooms;
  for (final name in query.values('in')) {
    final id = channels[(name.startsWith('#') ? name.substring(1) : name).toLowerCase()];
    if (id == null) return fail('There\'s no channel called "$name" here.');
    (rooms ??= []).add(id);
  }
  DateTime? after;
  DateTime? before;
  for (final f in query.filters.where((f) => const {'before', 'after', 'during'}.contains(f.key))) {
    final day = parseDay(f.value, now);
    if (day == null) return fail('${f.key}: takes a day like 2026-11-28, today or yesterday.');
    final next = DateTime(day.year, day.month, day.day + 1);
    switch (f.key) {
      case 'before':
        before = before == null || day.isBefore(before) ? day : before;
      case 'after':
        after = after == null || next.isAfter(after) ? next : after;
      case 'during':
        after = after == null || day.isAfter(after) ? day : after;
        before = before == null || next.isBefore(before) ? next : before;
    }
  }
  BigInt? ms(DateTime? t) => t == null ? null : BigInt.from(t.millisecondsSinceEpoch);
  return (
    text: query.text,
    filters: SearchFilters(senders: senders, has: has, after: ms(after), before: ms(before)),
    rooms: rooms,
    problem: null,
  );
}

/// The filter being typed at the end of the box, if any: its key and what's
/// typed of its value so far.
QueryFilter? typingFilter(String input) {
  final m = RegExp(r'(?:^|\s)(\w+):"?([^"\s]*)$').firstMatch(input);
  final key = m?.group(1)?.toLowerCase();
  if (m == null || key == null || !filterKeys.contains(key)) return null;
  return (key: key, value: m.group(2)!);
}

/// [input] with the filter being typed at its end set to [value], ready for
/// the next word.
String completeFilter(String input, String key, String value) {
  final at = input.toLowerCase().lastIndexOf('$key:');
  final quoted = value.contains(' ') ? '"$value"' : value;
  return '${input.substring(0, at)}$key:$quoted ';
}
