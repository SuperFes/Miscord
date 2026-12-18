import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:material_ui/material_ui.dart';

import 'clock.dart';
import 'l10n.dart';

/// The pieces of the line above a message (beside it, in compact mode),
/// each of which can be shown or not and put in any order.
enum HeaderPiece {
  name('name'),
  serverTag('server_tag'),
  pronouns('pronouns'),
  role('role'),
  memberLabel('label'),
  tags('tags'),
  time('time'),
  localTime('local_time'),
  status('status'),
  playing('playing');

  const HeaderPiece(this.key);

  /// What it's saved as.
  final String key;
  String get label => switch (this) {
    HeaderPiece.name => words.name,
    HeaderPiece.serverTag => words.serverTag,
    HeaderPiece.pronouns => words.pronouns,
    HeaderPiece.role => words.role,
    HeaderPiece.memberLabel => words.theirLabelInTheServer,
    HeaderPiece.tags => words.yourTagsOnThem,
    HeaderPiece.time => words.time,
    HeaderPiece.localTime => words.theirTimeThen,
    HeaderPiece.status => words.theirStatusThen,
    HeaderPiece.playing => words.whatTheyWerePlayingThen,
  };

  static final byKey = {for (final p in values) p.key: p};
}

/// How a message's time is written.
enum StampStyle {
  /// "9:40 PM", "Yesterday at 9:40 PM", "12/10/26, 9:40 PM".
  day('day'),

  /// "12/11/26, 9:40 PM", always.
  date('date'),

  /// "9:40 PM", always.
  time('time'),

  /// "5 minutes ago", then the day and date once it's older.
  relative('relative');

  const StampStyle(this.key);

  final String key;
  String get label => switch (this) {
    StampStyle.day => words.withTheDayWhenItIsnt,
    StampStyle.date => words.alwaysWithTheDate,
    StampStyle.time => words.justTheTime,
    StampStyle.relative => words.howLongAgo,
  };

  static final byKey = {for (final s in values) s.key: s};
}

/// 12 or 24 hours, everywhere a time is shown.
enum ClockStyle {
  system('system'),
  h12('12'),
  h24('24');

  const ClockStyle(this.key);

  final String key;
  String get label => switch (this) {
    ClockStyle.system => words.yourSystems,
    ClockStyle.h12 => words.h12Hour,
    ClockStyle.h24 => words.h24Hour,
  };

  static final byKey = {for (final s in values) s.key: s};
}

/// The flair people choose for themselves, which can be left unshown.
enum Flair {
  nameColors('name_colors'),
  decorations('decorations'),
  nameplates('nameplates'),
  serverTags('server_tags'),
  effects('effects');

  const Flair(this.key);

  final String key;
  String get label => switch (this) {
    Flair.nameColors => words.nameColours,
    Flair.decorations => words.avatarDecorations,
    Flair.nameplates => words.nameplates,
    Flair.serverTags => words.serverTags,
    Flair.effects => words.profileEffects,
  };
  String get detail => switch (this) {
    Flair.nameColors => words.theColourTheyPickedForTheir,
    Flair.decorations => words.theFramesAndSparklesAroundTheir,
    Flair.nameplates => words.theBackdropBehindTheirNameIn,
    Flair.serverTags => words.theTagOfAServerThey,
    Flair.effects => words.whatPlaysOverTheirProfileCard,
  };

  static final byKey = {for (final f in values) f.key: f};
}

/// One layout of the header: its pieces in order, which of them show, and
/// how the time is written.
@immutable
class HeaderLayout {
  const HeaderLayout(this.pieces, this.hidden, this.stamp);

  /// Every piece, in the order they're laid out.
  final List<HeaderPiece> pieces;
  final Set<HeaderPiece> hidden;
  final StampStyle stamp;

  /// As Discord's: the name and what goes with it, then the time.
  static const cozy = HeaderLayout(
    [
      HeaderPiece.name,
      HeaderPiece.serverTag,
      HeaderPiece.pronouns,
      HeaderPiece.role,
      HeaderPiece.memberLabel,
      HeaderPiece.tags,
      HeaderPiece.time,
      HeaderPiece.localTime,
      HeaderPiece.status,
      HeaderPiece.playing,
    ],
    {HeaderPiece.pronouns, HeaderPiece.localTime},
    StampStyle.day,
  );

  /// The time first, in a column of its own, then the name: little else
  /// fits beside the text.
  static const compact = HeaderLayout(
    [
      HeaderPiece.time,
      HeaderPiece.localTime,
      HeaderPiece.name,
      HeaderPiece.serverTag,
      HeaderPiece.tags,
      HeaderPiece.pronouns,
      HeaderPiece.role,
      HeaderPiece.memberLabel,
      HeaderPiece.status,
      HeaderPiece.playing,
    ],
    {
      HeaderPiece.localTime,
      HeaderPiece.pronouns,
      HeaderPiece.role,
      HeaderPiece.memberLabel,
      HeaderPiece.status,
      HeaderPiece.playing,
    },
    StampStyle.time,
  );

  /// The pieces shown, in order.
  Iterable<HeaderPiece> get shown => pieces.where((p) => !hidden.contains(p));

  bool shows(HeaderPiece piece) => !hidden.contains(piece);

  HeaderLayout withShown(HeaderPiece piece, bool on) => HeaderLayout(
    pieces,
    // The name always shows: without it, there'd be no telling who wrote it.
    on || piece == HeaderPiece.name ? ({...hidden}..remove(piece)) : {...hidden, piece},
    stamp,
  );

  /// With the piece at [from] moved to [to], where it then is.
  HeaderLayout moved(int from, int to) {
    final list = [...pieces];
    final piece = list.removeAt(from);
    list.insert(to.clamp(0, list.length), piece);
    return HeaderLayout(list, hidden, stamp);
  }

  HeaderLayout withStamp(StampStyle stamp) => HeaderLayout(pieces, hidden, stamp);

  String encode() => jsonEncode({
    'pieces': [for (final p in pieces) hidden.contains(p) ? '-${p.key}' : p.key],
    'time': stamp.key,
  });

  /// What [encode] wrote, starting from [fallback]: pieces it doesn't know
  /// are dropped, and ones added since are put where [fallback] has them.
  static HeaderLayout decode(String? saved, HeaderLayout fallback) {
    if (saved == null) return fallback;
    try {
      final json = jsonDecode(saved);
      if (json is! Map) return fallback;
      final pieces = <HeaderPiece>[];
      final hidden = <HeaderPiece>{};
      for (final entry in json['pieces'] as List? ?? const []) {
        if (entry is! String) continue;
        final off = entry.startsWith('-');
        final piece = HeaderPiece.byKey[off ? entry.substring(1) : entry];
        if (piece == null || pieces.contains(piece)) continue;
        pieces.add(piece);
        if (off && piece != HeaderPiece.name) hidden.add(piece);
      }
      // After the piece it follows in [fallback], wherever that went.
      for (final (i, piece) in fallback.pieces.indexed) {
        if (pieces.contains(piece)) continue;
        final after = i == 0 ? -1 : pieces.indexOf(fallback.pieces[i - 1]);
        pieces.insert(after + 1, piece);
        if (fallback.hidden.contains(piece)) hidden.add(piece);
      }
      return HeaderLayout(pieces, hidden, StampStyle.byKey[json['time']] ?? fallback.stamp);
    } on FormatException {
      return fallback;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is HeaderLayout &&
      listEquals(other.pieces, pieces) &&
      setEquals(other.hidden, hidden) &&
      other.stamp == stamp;

  @override
  int get hashCode => Object.hash(Object.hashAll(pieces), Object.hashAllUnordered(hidden), stamp);
}

/// The flair left unshown, saved as their keys.
String encodeFlair(Set<Flair> hidden) => jsonEncode([for (final f in hidden) f.key]);

Set<Flair> decodeFlair(Object? saved) {
  try {
    final list = saved is String ? jsonDecode(saved) : saved;
    if (list is! List) return const {};
    return {for (final key in list) ?Flair.byKey[key]};
  } on FormatException {
    return const {};
  }
}

/// How times are written: 12 or 24 hours, with seconds or without.
@immutable
class ClockLook {
  const ClockLook({this.style = ClockStyle.system, this.seconds = false});

  final ClockStyle style;
  final bool seconds;

  bool use24(BuildContext context) => switch (style) {
    ClockStyle.system => MediaQuery.maybeAlwaysUse24HourFormatOf(context) ?? false,
    ClockStyle.h12 => false,
    ClockStyle.h24 => true,
  };

  /// [time]'s hour and minute (and second), as asked.
  String format(BuildContext context, DateTime time) {
    final l = MaterialLocalizations.of(context);
    final h24 = use24(context);
    if (!seconds) return l.formatTimeOfDay(TimeOfDay.fromDateTime(time), alwaysUse24HourFormat: h24);
    String two(int n) => n.toString().padLeft(2, '0');
    final rest = '${two(time.minute)}:${two(time.second)}';
    if (h24) return '${two(time.hour)}:$rest';
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    return '$hour:$rest ${time.hour < 12 ? l.anteMeridiemAbbreviation : l.postMeridiemAbbreviation}';
  }
}

/// [time] written as [stamp] asks, against [now].
String formatStampAs(BuildContext context, DateTime time, StampStyle stamp, ClockLook look, {DateTime? now}) {
  now ??= clock();
  final l = MaterialLocalizations.of(context);
  final at = look.format(context, time);
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(time.year, time.month, time.day);
  String dated() => '${l.formatCompactDate(time)}, $at';
  String daily() => switch (day) {
    _ when day == today => at,
    _ when day == today.subtract(const Duration(days: 1)) => context.l.yesterdayAt(at),
    _ => dated(),
  };
  return switch (stamp) {
    StampStyle.time => at,
    StampStyle.date => dated(),
    StampStyle.day => daily(),
    StampStyle.relative => switch (now.difference(time)) {
      final ago when ago < const Duration(minutes: 1) => context.l.justNow,
      final ago when ago < const Duration(hours: 1) =>
        ago.inMinutes == 1 ? context.l.aMinuteAgo : context.l.nMinutesAgo(ago.inMinutes),
      final ago when ago < const Duration(hours: 6) =>
        ago.inHours == 1 ? context.l.anHourAgo : context.l.nHoursAgo(ago.inHours),
      _ => daily(),
    },
  };
}
