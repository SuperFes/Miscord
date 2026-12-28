/// What a screen reader says of a message: who, when, and what it answers,
/// before what it says, as one item, so moving through a channel goes
/// message by message rather than piece by piece. The message's text,
/// links and pictures follow in it as they're shown; its reactions and
/// thread are buttons of their own.
library;

import '../rust/api/timeline_types.dart';

/// [name] sent [e] at [when] (as the screen shows it). [content] adds what
/// it holds in words, for where that isn't on the screen to be read.
/// [warning] is what its shield says, when it has one.
String messageSpeech(
  EventEntry e, {
  required String name,
  required String when,
  bool content = false,
  String? warning,
}) {
  final parts = <String>[name, when];
  if (warning != null) parts.add(warning);
  if (e.forwarded != null) parts.add('forwarded');
  if (e.replyTo case final reply?) {
    final to = reply.senderName ?? reply.sender;
    final said = reply.body?.trim();
    parts.add(['replying to ${to ?? 'a message'}', if (said != null && said.isNotEmpty) _short(said)].join(': '));
  }
  if (content) parts.add(contentSpeech(e.content));
  switch (e.sendState) {
    case SendState_Sending():
      parts.add('sending');
    case SendState_Failed():
      parts.add('not sent');
    case SendState_Sent():
      break;
  }
  return parts.where((p) => p.isNotEmpty).join(', ');
}

/// What a message holds, in words.
String contentSpeech(EntryContent content) => switch (content) {
  EntryContent_Text(:final body, :final edited) => edited ? '$body (edited)' : body,
  EntryContent_Media(:final kind, :final filename, :final caption, :final alt, :final voice) => [
    voice
        ? 'voice message'
        : switch (kind) {
            MediaKind.image => 'picture',
            MediaKind.video => 'video',
            MediaKind.audio => 'audio',
            MediaKind.file => 'file $filename',
          },
    if (alt != null && alt.trim().isNotEmpty) alt.trim(),
    if (caption != null && caption.trim().isNotEmpty) caption.trim(),
  ].join(': '),
  EntryContent_Gallery(:final items, :final caption) => [
    '${items.length} ${items.every((i) => i.kind == MediaKind.image) ? 'pictures' : 'files'}',
    if (caption != null && caption.trim().isNotEmpty) caption.trim(),
  ].join(': '),
  EntryContent_Sticker(:final body) => 'sticker: $body',
  EntryContent_Gif(:final field0) => '${field0.sticker ? 'sticker' : 'GIF'}: ${field0.title}',
  EntryContent_Poll(:final field0) => 'poll: ${field0.question}${field0.ended ? ', ended' : ''}',
  EntryContent_Location(:final field0) => [
    field0.live ? 'live location' : (field0.own ? 'their location' : 'a place'),
    if (field0.description case final d? when d.trim().isNotEmpty) d.trim(),
  ].join(': '),
  EntryContent_EventAnnouncement(:final body) => 'event: $body',
  EntryContent_GameServer(:final field0) =>
    'game server ${field0.name}, ${field0.up ? '${field0.players} of ${field0.max} playing' : 'not answering'}',
  EntryContent_Checklist(:final field0) => 'checklist: ${field0.title}, ${field0.items.map((i) => i.text).join(', ')}',
  EntryContent_Lfg(:final field0) => 'looking for group: ${field0.game}, ${field0.slots} players',
  EntryContent_VerificationRequest() => 'asked to verify',
  EntryContent_Redacted() => 'message deleted',
  EntryContent_UnableToDecrypt() => 'encrypted message that can\'t be read yet',
  EntryContent_Notice(:final text) => text,
  EntryContent_Joined() => 'joined',
  EntryContent_Unsupported(:final description) => description,
};

/// A reply's quote, cut to its first 80 characters or so.
String _short(String text) {
  final line = text.split('\n').first;
  return line.length <= 80 ? line : '${line.substring(0, 80)}…';
}
