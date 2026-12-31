// Sample data and stand-ins for the Rust core, so whole screens can be
// rendered in tests. Everyone and everything here is made up.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data' hide Uint64List;

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart' show Uint64List;
import 'package:miscord/src/media.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/rust/api/calls.dart';
import 'package:miscord/src/rust/api/away.dart';
import 'package:miscord/src/rust/api/client.dart';
import 'package:miscord/src/rust/api/history.dart';
import 'package:miscord/src/rust/api/identity.dart';
import 'package:miscord/src/rust/api/scheduled.dart';
import 'package:miscord/src/rust/api/search.dart';
import 'package:miscord/src/rust/api/speech.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/verification.dart';
import 'package:miscord/src/rust/api/server_events.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/rust/api/upgrades.dart';
import 'package:miscord/src/rust/api/voice_messages.dart';

const me = '@sam:example.org';

final _none = Unread(notifications: BigInt.zero, highlights: BigInt.zero, hasUnread: false);
Unread _unread({int mentions = 0}) =>
    Unread(notifications: BigInt.from(mentions), highlights: BigInt.from(mentions), hasUnread: true);

Channel _ch(
  String id,
  String name, {
  String? topic,
  bool voice = false,
  Unread? unread,
  bool joined = true,
  NotifyLevel notify = NotifyLevel.all,
  bool private = false,
  bool nsfw = false,
  bool stage = false,
}) => Channel(
  roomId: id,
  name: name,
  topic: topic,
  kind: voice ? ChannelKind.voice : ChannelKind.text,
  joined: joined,
  suggested: false,
  via: const [],
  unread: unread ?? _none,
  notify: notify,
  private: private,
  announcement: false,
  nsfw: nsfw,
  stage: stage,
);

final sampleServers = ServerList(
  servers: [
    Server(
      spaceId: '!haven',
      name: 'Nerd Haven',
      avatarUrl: 'mxc://example.org/server0',
      bannerUrl: 'mxc://example.org/landscape',
      accentColor: '#f47b67',
      welcomeChannel: '!welcome',
      memberCount: 8,
      channels: [
        _ch('!welcome', 'welcome', topic: 'Start here: rules, roles and how the bridges work'),
        _ch('!announcements', 'announcements'),
      ],
      categories: [
        Category(
          spaceId: '!community',
          name: 'Community',
          unread: _unread(),
          canManage: true,
          private: false,
          channels: [
            _ch('!general', 'general', unread: _unread()),
            _ch('!showcase', 'showcase', unread: _unread(mentions: 2)),
            _ch('!memes', 'memes', unread: _unread(), notify: NotifyLevel.mute),
          ],
        ),
        Category(
          spaceId: '!projects',
          name: 'Projects',
          unread: _none,
          canManage: true,
          private: false,
          channels: [
            _ch(
              '!miscord',
              'miscord-dev',
              topic: 'Building a Matrix client that feels like Discord. Screenshots welcome, bug reports even more so.',
              private: true,
            ),
            _ch('!help', 'ask-for-help'),
            _ch('!hangout', 'Hacking Hangout', voice: true),
          ],
        ),
        Category(
          spaceId: '!gaming',
          name: 'Gaming',
          unread: _none,
          canManage: true,
          private: false,
          channels: [_ch('!gamenight', 'game-night'), _ch('!lfg', 'looking-for-group', joined: false)],
        ),
      ],
      unread: _unread(mentions: 2),
      muted: false,
      canManage: true,
      canInvite: true,
      shareable: true,
      joinRequests: 0,
    ),
    Server(
      spaceId: '!rust',
      name: 'Rustaceans',
      avatarUrl: 'mxc://example.org/server1',
      channels: const [],
      categories: const [],
      unread: _unread(mentions: 4),
      muted: false,
      canManage: false,
      canInvite: false,
      shareable: true,
      joinRequests: 0,
    ),
    Server(
      spaceId: '!art',
      name: 'Pixel Studio',
      avatarUrl: 'mxc://example.org/server2',
      channels: const [],
      categories: const [],
      unread: _none,
      muted: false,
      canManage: false,
      canInvite: false,
      shareable: false,
      joinRequests: 0,
    ),
    Server(
      spaceId: '!hike',
      name: 'Trail Club',
      avatarUrl: 'mxc://example.org/server3',
      channels: const [],
      categories: const [],
      unread: _unread(),
      muted: false,
      canManage: false,
      canInvite: false,
      shareable: false,
      joinRequests: 0,
    ),
    Server(
      spaceId: '!book',
      name: 'Book Nook',
      channels: const [],
      categories: const [],
      unread: _none,
      muted: false,
      canManage: false,
      canInvite: false,
      shareable: false,
      joinRequests: 0,
    ),
  ],
  orphans: const [],
  directMessages: [
    _dm(
      '!dm2',
      'Jonas',
      avatar: 1,
      unread: _unread(mentions: 2),
      last: _last('@jonas:example.org', 'Jonas', 'Pushed the fix, can you try it on your phone?', -8),
    ),
    _dm(
      '!group',
      'Kai, Lena, Theo',
      members: 4,
      unread: _unread(),
      last: _last('@lena:example.org', 'Lena', 'Sent an image', -30),
    ),
    _dm('!dm1', 'Mira', avatar: 0, last: _last(me, 'Sam', 'Thanks! Ship it 🚀', -24 * 60 - 45)),
    _dm(
      '!dm3',
      'Uma',
      notify: NotifyLevel.mute,
      last: _last('@uma:example.org', 'Uma', 'See you at game night', -24 * 60 - 200),
    ),
  ],
  closedDirectMessages: [
    _dm('!dm4', 'Theo', last: _last('@theo:example.org', 'Theo', 'Thanks for the review!', -7 * 24 * 60)),
  ],
  pinnedDms: const [],
  friends: [
    for (final (user, room, standing) in [
      ('@mira:example.org', '!dm1', FriendStanding.friends),
      ('@jonas:example.org', '!dm2', FriendStanding.friends),
      ('@theo:example.org', '!dm4', FriendStanding.friends),
      ('@uma:example.org', '!dm3', FriendStanding.received),
    ])
      Friend(userId: user, roomId: room, standing: standing, since: BigInt.from(_base)),
  ],
  invites: const [
    Invite(
      roomId: '!cafe',
      name: 'Open Source Café',
      topic: 'Coffee, code and kindness. Bring your side projects and your questions.',
      avatarUrl: 'mxc://example.org/server2',
      isServer: true,
      isDirect: false,
      inviterId: '@mira:example.org',
      inviterName: 'Mira',
      request: false,
      friendRequest: false,
      filtered: false,
    ),
    Invite(
      roomId: '!noor',
      name: 'Noor',
      isServer: false,
      isDirect: true,
      inviterId: '@noor:example.org',
      inviterName: 'Noor',
      // A stranger: a message request.
      request: true,
      friendRequest: false,
      filtered: false,
    ),
  ],
  appChats: const [],
);

RoomSummary _dm(
  String id,
  String name, {
  int avatar = -1,
  int members = 2,
  Unread? unread,
  NotifyLevel notify = NotifyLevel.all,
  LastMessage? last,
}) => RoomSummary(
  roomId: id,
  name: name,
  avatarUrl: avatar < 0 ? null : 'mxc://example.org/avatar$avatar',
  unread: unread ?? _none,
  notify: notify,
  lastMessage: last,
  memberCount: BigInt.from(members),
  dmPartner: members == 2 ? _dmPartners[id]?.userId : null,
  pinned: false,
);

/// A DM's newest message, [minutes] from 10:00 today.
LastMessage _last(String sender, String name, String body, int minutes) => LastMessage(
  senderId: sender,
  senderName: name,
  body: body,
  timestamp: BigInt.from(_base + minutes * 60000),
  own: sender == me,
);

final samplePublicServers = [
  PublicServer(
    roomId: '!haven',
    name: 'Nerd Haven',
    topic: 'Programming, games and whatever else',
    avatarUrl: 'mxc://example.org/server0',
    alias: '#haven:example.org',
    members: BigInt.from(128),
    knock: false,
    via: 'example.org',
  ),
  PublicServer(
    roomId: '!synth',
    name: 'Synth Lab',
    topic: 'Modular synths, patches and the occasional soldering disaster. Share what you are building.',
    avatarUrl: 'mxc://example.org/server2',
    alias: '#synth:example.org',
    members: BigInt.from(4210),
    knock: false,
    via: 'example.org',
  ),
  PublicServer(
    roomId: '!climb',
    name: 'Bouldering Crew',
    topic: 'Gym sessions, outdoor trips and beta for every problem in town.',
    avatarUrl: 'mxc://example.org/server3',
    members: BigInt.from(37),
    knock: true,
    via: 'example.org',
  ),
  PublicServer(
    roomId: '!retro',
    name: 'Retro Computing',
    topic: 'Old machines, new tricks.',
    members: BigInt.from(1),
    knock: false,
    via: 'example.org',
  ),
];

const sampleProfiles = [
  Profile(userId: '@kai:example.org', displayName: 'Kai', avatarUrl: 'mxc://example.org/avatar2'),
  Profile(userId: '@lena:example.org', displayName: 'Lena', avatarUrl: 'mxc://example.org/avatar3'),
  Profile(userId: '@lars:matrix.org', displayName: 'Lars'),
  Profile(userId: '@theo:example.org', displayName: 'Theo', avatarUrl: 'mxc://example.org/avatar4'),
];

MemberRole _role(String name, int rank, [String? color]) => MemberRole(name: name, color: color, rank: rank);
final _owner = _role('Owner', 1 << 40);
final _admin = _role('Admin', -1);
final _mod = _role('Moderator', -2);
final _dev = _role('Contributor', 3, '#3BA55D');

Member _m(String id, String name, int avatar, MemberRole? role) =>
    Member(userId: id, name: name, avatarUrl: avatar < 0 ? null : 'mxc://example.org/avatar$avatar', role: role);

/// The other person in each one-to-one DM.
final _dmPartners = {
  '!dm1': _m('@mira:example.org', 'Mira', 0, null),
  '!dm2': _m('@jonas:example.org', 'Jonas', 1, null),
  '!dm3': _m('@uma:example.org', 'Uma', -1, null),
  '!dm4': _m('@theo:example.org', 'Theo', 4, null),
};

final sampleMembers = [
  MemberGroup(name: 'Owner', members: [_m('@mira:example.org', 'Mira', 0, _owner)]),
  MemberGroup(name: 'Admin', members: [_m('@jonas:example.org', 'Jonas', 1, _admin)]),
  MemberGroup(name: 'Moderator', members: [_m('@kai:example.org', 'Kai', 2, _mod), _m(me, 'Sam', 5, _mod)]),
  MemberGroup(name: 'Contributor', color: '#3BA55D', members: [_m('@lena:example.org', 'Lena', 3, _dev)]),
  MemberGroup(
    name: 'Members',
    members: [
      _m('@theo:example.org', 'Theo', 4, null),
      _m('@rook:example.org', 'Rook (bridge bot)', -1, null),
      _m('@uma:example.org', 'Uma', -1, null),
    ],
  ),
];

const _basics = [Permission.sendMessages, Permission.addReactions, Permission.connectVoice, Permission.invite];

/// Nerd Haven's roles, most senior first.
const sampleRoles = ServerRoles(
  roles: [
    ServerRole(
      id: '!role-mod',
      name: 'Moderator',
      color: '#7fb8f4',
      permissions: [..._basics, Permission.mentionEveryone, Permission.manageMessages, Permission.kick],
      members: ['@kai:example.org', me],
      everyone: false,
      mentionable: true,
      pickable: false,
    ),
    ServerRole(
      id: '!role-dev',
      name: 'Contributor',
      color: '#3ba55d',
      permissions: _basics,
      members: ['@lena:example.org'],
      everyone: false,
      mentionable: false,
      pickable: false,
    ),
    ServerRole(
      id: '!role-host',
      name: 'Event Host',
      color: '#eb459e',
      permissions: [..._basics, Permission.mentionEveryone],
      members: ['@theo:example.org', '@uma:example.org'],
      everyone: false,
      mentionable: false,
      pickable: false,
    ),
    ServerRole(
      id: 'everyone',
      name: '@everyone',
      permissions: _basics,
      members: [],
      everyone: true,
      mentionable: false,
      pickable: false,
    ),
  ],
  canManage: true,
);

UserPresence _presence(String id, Activity activity, {Duration? ago}) => UserPresence(
  userId: id,
  activity: activity,
  lastActiveTs: ago == null ? null : BigInt.from(clock().subtract(ago).millisecondsSinceEpoch),
  currentlyActive: activity == Activity.online,
);

/// Who's around: most of the server, with Theo and the bot offline.
List<UserPresence> samplePresence() => [
  _presence('@mira:example.org', Activity.online),
  _presence('@jonas:example.org', Activity.idle, ago: const Duration(minutes: 12)),
  _presence('@kai:example.org', Activity.busy),
  _presence(me, Activity.online),
  _presence('@lena:example.org', Activity.online),
  _presence('@theo:example.org', Activity.offline, ago: const Duration(hours: 3)),
  _presence('@rook:example.org', Activity.offline),
  _presence('@uma:example.org', Activity.online),
];

/// Nerd Haven's events: tomorrow evening in its voice channel, and later
/// in the week at someone's place.
List<ServerEvent> sampleEvents([DateTime? on]) {
  final today = on ?? DateTime.fromMillisecondsSinceEpoch(_base);
  int at(int days, int hour) => DateTime(today.year, today.month, today.day + days, hour).millisecondsSinceEpoch;
  return [
    ServerEvent(
      id: 'game-night',
      serverId: '!haven',
      title: 'Game night: co-op chaos',
      description: 'Bring a headset. We\'ll start with Deep Rock and see where the night goes.',
      startMs: BigInt.from(at(1, 20)),
      firstStartMs: BigInt.from(at(1, 20)),
      endMs: BigInt.from(at(1, 23)),
      timeZone: 'Europe/London',
      place: const EventPlace.channel('!hangout'),
      cancelled: false,
      creator: '@mira:example.org',
    ),
    ServerEvent(
      id: 'reading-group',
      serverId: '!haven',
      title: 'Rust reading group, chapter 9',
      startMs: BigInt.from(at(5, 18)),
      firstStartMs: BigInt.from(at(5, 18)),
      timeZone: 'Europe/London',
      place: const EventPlace.somewhere('The Lamb, upstairs'),
      cancelled: false,
      creator: '@sam:example.org',
    ),
  ];
}

// 10:00 today, so the goldens' timestamps don't change with the clock.
final _base = () {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, 10).millisecondsSinceEpoch;
}();
var _seq = 0;

TimelineEntry _msg(
  String sender,
  String name,
  int minutes,
  EntryContent content, {
  int avatar = -1,
  List<Reaction> reactions = const [],
  ReplyPreview? reply,
  bool highlighted = false,
  SendState sendState = const SendState.sent(),
  List<String> readBy = const [],
  ThreadSummary? thread,
  String? id,
  Shield? shield,
}) => TimelineEntry.event(
  EventEntry(
    id: sendState is SendState_Sent ? ItemId.event(id ?? '\$e${_seq++}') : ItemId.transaction('t${_seq++}'),
    sender: sender,
    senderName: name,
    senderAvatar: avatar < 0 ? null : 'mxc://example.org/avatar$avatar',
    timestampMs: BigInt.from(_base + minutes * 60000),
    isOwn: sender == me,
    viewOnce: false,
    editable: sender == me,
    canReply: true,
    highlighted: highlighted,
    content: content,
    reactions: reactions,
    replyTo: reply,
    thread: thread,
    sendState: sendState,
    readBy: readBy,
    playing: const [],
    shield: shield,
  ),
);

/// A DM's history as encryption leaves it: some messages that can't be
/// read, and why, and some whose sender can't be vouched for.
List<TimelineEntry> encryptedDmTimeline() => [
  _msg(
    '@mira:example.org',
    'Mira',
    0,
    const EntryContent.unableToDecrypt(reason: Undecryptable.beforeJoined),
    avatar: 0,
  ),
  _msg(
    '@mira:example.org',
    'Mira',
    1,
    const EntryContent.unableToDecrypt(reason: Undecryptable.verifyThisSession),
    avatar: 0,
  ),
  _msg(
    '@mira:example.org',
    'Mira',
    12,
    _text('Restored from backup: its details say why it can\'t be vouched for'),
    avatar: 0,
    shield: const Shield(red: false, reason: ShieldReason.authenticityNotGuaranteed),
  ),
  _msg(
    '@mira:example.org',
    'Mira',
    14,
    _text('And this came from a device Mira never verified'),
    avatar: 0,
    shield: const Shield(red: true, reason: ShieldReason.unsignedDevice),
  ),
  _msg('@mira:example.org', 'Mira', 15, const EntryContent.unableToDecrypt(reason: Undecryptable.waiting), avatar: 0),
  _msg(me, 'Sam', 20, _text('All fine on my side'), avatar: 5),
];

EntryContent _text(String body, {String? html, bool emojiOnly = false, bool edited = false}) =>
    EntryContent.text(body: body, html: html, emote: false, notice: false, edited: edited, emojiOnly: emojiOnly);

final _threadLatest = ThreadEvent(
  eventId: r'$t4',
  sender: '@mira:example.org',
  senderName: 'Mira',
  senderAvatar: 'mxc://example.org/avatar0',
  timestampMs: BigInt.from(_base + 38 * 60000),
  body: 'Ship it. We can tweak the colours later.',
);

/// The thread under Lena's icon draft.
List<TimelineEntry> sampleThread() => [
  const TimelineEntry.timelineStart(),
  _msg('@lena:example.org', 'Lena', 30, _text('New server icon draft, thoughts?'), avatar: 3),
  _msg('@kai:example.org', 'Kai', 33, _text('Love it. Does it still read at 16px?'), avatar: 2),
  _msg('@lena:example.org', 'Lena', 34, _text('Barely, I\'ll make a simpler small version.'), avatar: 3),
  _msg(me, 'Sam', 36, _text('The orange is great on the dark rail'), avatar: 5),
  _msg('@mira:example.org', 'Mira', 38, _text('Ship it. We can tweak the colours later.'), avatar: 0),
];

final sampleThreads = [
  ThreadItem(
    root: ThreadEvent(
      eventId: r'$lena-icon',
      sender: '@lena:example.org',
      senderName: 'Lena',
      senderAvatar: 'mxc://example.org/avatar3',
      timestampMs: BigInt.from(_base + 30 * 60000),
      body: 'New server icon draft, thoughts?',
    ),
    latest: _threadLatest,
    replies: 4,
  ),
  ThreadItem(
    root: ThreadEvent(
      eventId: r'$release',
      sender: '@jonas:example.org',
      senderName: 'Jonas',
      senderAvatar: 'mxc://example.org/avatar1',
      timestampMs: BigInt.from(_base - 1300 * 60000),
      body: 'Release checklist for 0.2: what is still missing?',
    ),
    latest: ThreadEvent(
      eventId: r'$release-9',
      sender: '@kai:example.org',
      senderName: 'Kai',
      senderAvatar: 'mxc://example.org/avatar2',
      timestampMs: BigInt.from(_base - 200 * 60000),
      body: 'AppImage signing is done, only the changelog left',
    ),
    replies: 9,
  ),
];

/// Nerd Haven's emoji, and a sticker pack.
/// Cards for the links to posts in tests.
final samplePostCards = <String, PostCard>{
  'https://bsky.app/profile/kiki.example/post/3abc': PostCard(
    url: 'https://bsky.app/profile/kiki.example/post/3abc',
    network: PostNetwork.bluesky,
    site: 'Bluesky',
    authorName: 'Kiki',
    authorHandle: '@kiki.example',
    text: 'My face when someone says they\'re "not really a cat person."',
    sensitive: false,
    // From the sample clock, so it reads the same in every time zone.
    createdMs: BigInt.from(_base - 1300 * 60000),
    media: const [],
    quote: const QuotedPost(authorName: 'Hoagie', authorHandle: '@hoagie.example', text: 'Dogs are people too'),
    replies: 49,
    reposts: 112,
    likes: 1857,
  ),
  'https://mastodon.example/@sage/1234': PostCard(
    url: 'https://mastodon.example/@sage/1234',
    network: PostNetwork.fediverse,
    site: 'mastodon.example',
    authorName: 'Sage',
    authorHandle: '@sage@mastodon.example',
    text: 'The spoilers are behind here',
    warning: 'Film spoilers',
    sensitive: true,
    media: const [],
    replies: 2,
    reposts: 0,
    likes: 5,
  ),
};

/// Cards for the links to code in the sample messages.
const sampleCodeCards = <String, CodeCard>{
  'https://github.com/matrix-org/matrix-spec-proposals/pull/2312': CodeCard(
    url: 'https://github.com/matrix-org/matrix-spec-proposals/pull/2312',
    forge: 'GitHub',
    repo: 'matrix-org/matrix-spec-proposals',
    kind: CodeCardKind.pullRequest,
    number: 2312,
    title: 'MSC2312: Matrix URI scheme proposal',
    state: CodeCardState.merged,
    labels: [CodeLabel(name: 'proposal', color: '#0e8a16')],
    lines: [],
    archived: false,
    prerelease: false,
  ),
  'https://github.com/example/miscord/pull/42': CodeCard(
    url: 'https://github.com/example/miscord/pull/42',
    forge: 'GitHub',
    repo: 'example/miscord',
    kind: CodeCardKind.pullRequest,
    number: 42,
    title: 'Member list: group by role, then by presence',
    state: CodeCardState.open,
    author: 'mira',
    labels: [
      CodeLabel(name: 'ui', color: '#a371f7'),
      CodeLabel(name: 'needs review', color: '#fbca04'),
    ],
    comments: 3,
    lines: [],
    archived: false,
    prerelease: false,
  ),
};

const samplePacks = [
  ImagePack(
    id: '!haven|m.room.image_pack|',
    name: 'Nerd Haven',
    avatarUrl: 'mxc://example.org/server0',
    roomId: '!haven',
    stateKey: '',
    images: [
      PackImage(shortcode: 'haven', url: 'mxc://example.org/server0', emoticon: true, sticker: false),
      PackImage(shortcode: 'blobmira', url: 'mxc://example.org/avatar0', emoticon: true, sticker: false),
      PackImage(shortcode: 'jonas_wave', url: 'mxc://example.org/avatar1', emoticon: true, sticker: false),
      PackImage(shortcode: 'kai_think', url: 'mxc://example.org/avatar2', emoticon: true, sticker: false),
      PackImage(shortcode: 'lena_yay', url: 'mxc://example.org/avatar3', emoticon: true, sticker: false),
      PackImage(shortcode: 'theo_fire', url: 'mxc://example.org/avatar4', emoticon: true, sticker: false),
      PackImage(shortcode: 'sam_ok', url: 'mxc://example.org/avatar5', emoticon: true, sticker: false),
    ],
  ),
  ImagePack(
    id: '!haven|m.room.image_pack|stickers',
    name: 'Haven stickers',
    avatarUrl: 'mxc://example.org/server1',
    roomId: '!haven',
    stateKey: 'stickers',
    images: [
      PackImage(
        shortcode: 'logo',
        body: 'Haven logo',
        url: 'mxc://example.org/server1',
        emoticon: false,
        sticker: true,
      ),
      PackImage(shortcode: 'ring', body: 'The ring', url: 'mxc://example.org/server2', emoticon: false, sticker: true),
      PackImage(shortcode: 'gem', body: 'A gem', url: 'mxc://example.org/server3', emoticon: false, sticker: true),
      PackImage(
        shortcode: 'sunset',
        body: 'Sunset',
        url: 'mxc://example.org/landscape',
        emoticon: false,
        sticker: true,
      ),
    ],
  ),
];

/// Nerd Haven's tag, which Mira and Jonas wear.
const havenTag = ServerTag(text: 'NERD', badge: 'code', colors: ['#5865f2', '#eb459e']);

/// Profile cards: Mira has everything set, everyone else just a name.
UserCard sampleCard(String userId) => switch (userId) {
  '@mira:example.org' => UserCard(
    links: const [],
    // A minute and a bit into a four-minute track.
    playing: [
      PlayingNow(
        game: false,
        live: false,
        name: 'Oxygène, Pt. 4',
        artist: 'Jean-Michel Jarre',
        album: 'Oxygène',
        app: 'Elisa',
        since: BigInt.from(clock().subtract(const Duration(seconds: 72)).millisecondsSinceEpoch),
        ends: BigInt.from(clock().add(const Duration(seconds: 168)).millisecondsSinceEpoch),
      ),
    ],
    userId: userId,
    displayName: 'Mira',
    avatarUrl: 'mxc://example.org/avatar0',
    pronouns: 'she/her',
    bio: 'Runs Nerd Haven. Rust by day, synths by night. Ask me about modular!',
    bannerUrl: 'mxc://example.org/landscape',
    accentColor: '#eb459e',
    themeColors: const ['#eb459e', '#5b2bd1'],
    avatarDecoration: 'aurora',
    nameplate: 'stars',
    serverTag: const WornTag(serverId: '!haven', tag: havenTag),
    status: const UserStatus(emoji: '🎹', text: 'patching a new synth voice'),
    timeZone: 'Europe/Berlin',
    // Whatever this machine's zone, her clock reads the samples' 11:00.
    utcOffsetMinutes: DateTime.now().timeZoneOffset.inMinutes,
  ),
  '@jonas:example.org' => const UserCard(
    links: [],
    playing: [],
    userId: '@jonas:example.org',
    displayName: 'Jonas',
    avatarUrl: 'mxc://example.org/avatar1',
    bio: 'Mobile builds and release wrangling. Usually somewhere with bad Wi-Fi.',
    accentColor: '#3ba55d',
    themeColors: [],
    avatarDecoration: 'crown',
    nameplate: 'tide',
    serverTag: WornTag(serverId: '!haven', tag: havenTag),
    status: UserStatus(emoji: '📱', text: 'testing on three phones'),
  ),
  me => const UserCard(
    links: [],
    playing: [],
    userId: me,
    displayName: 'Sam',
    avatarUrl: 'mxc://example.org/avatar5',
    pronouns: 'they/them',
    bio: 'Reviewing PRs, one channel at a time.',
    accentColor: '#00b0f4',
    themeColors: [],
    status: UserStatus(emoji: '🔍', text: 'reviewing'),
  ),
  '@theo:example.org' => const UserCard(
    links: [],
    playing: [],
    userId: '@theo:example.org',
    displayName: 'Theo',
    avatarUrl: 'mxc://example.org/avatar4',
    themeColors: [],
    nameColor: NameColor(onDark: '#ffd866', onLight: '#8a6100'),
  ),
  '@kai:example.org' => const UserCard(
    links: [],
    playing: [],
    userId: '@kai:example.org',
    displayName: 'Kai',
    avatarUrl: 'mxc://example.org/avatar2',
    themeColors: [],
  ),
  '@lena:example.org' => const UserCard(
    links: [],
    playing: [],
    userId: '@lena:example.org',
    displayName: 'Lena',
    avatarUrl: 'mxc://example.org/avatar3',
    themeColors: [],
  ),
  _ => UserCard(links: const [], playing: const [], userId: userId, themeColors: const []),
};

class FakeThreadList implements ThreadList {
  @override
  Stream<List<ThreadItem>> watch() => Stream.value(sampleThreads);

  @override
  Future<bool> paginate() async => true;

  @override
  void dispose() {}

  @override
  bool get isDisposed => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Reaction _r(String key, int count, {bool mine = false}) =>
    Reaction(key: key, count: count, byMe: mine, senders: List.generate(count, (i) => '@user$i:example.org'));

List<TimelineEntry> sampleTimeline() => [
  TimelineEntry.dateDivider(timestampMs: BigInt.from(_base - 86400000)),
  _msg(
    '@mira:example.org',
    'Mira',
    -1400,
    _text('Welcome to **#miscord-dev**! Post what you are working on.'),
    avatar: 0,
    id: r'$welcome',
    reactions: [_r('👋', 4)],
  ),
  TimelineEntry.dateDivider(timestampMs: BigInt.from(_base)),
  _msg(
    '@jonas:example.org',
    'Jonas',
    0,
    _text('The space hierarchy fix landed, so channels you haven\'t joined finally show their real names.'),
    avatar: 1,
    id: r'$hierarchy',
  ),
  _msg(
    '@jonas:example.org',
    'Jonas',
    1,
    _text('No more "Unknown channel" rows 🎉'),
    avatar: 1,
    reactions: [_r('🎉', 5, mine: true), _r('🔥', 2)],
  ),
  _msg('@kai:example.org', 'Kai', 9, _text('Does it also hide rooms we can\'t join?'), avatar: 2),
  _msg(
    '@jonas:example.org',
    'Jonas',
    11,
    _text('Yep, if the server won\'t describe a room, it isn\'t shown.'),
    avatar: 1,
    reply: const ReplyPreview(
      eventId: r'$q',
      sender: '@kai:example.org',
      senderName: 'Kai',
      body: 'Does it also hide rooms we can\'t join?',
    ),
  ),
  const TimelineEntry.readMarker(),
  _msg(
    '@lena:example.org',
    'Lena',
    30,
    _text('New server icon draft, thoughts?'),
    avatar: 3,
    thread: ThreadSummary(replies: 4, latest: _threadLatest),
  ),
  _msg(
    '@lena:example.org',
    'Lena',
    30,
    const EntryContent.media(
      kind: MediaKind.image,
      filename: 'sunset-draft.png',
      sourceJson: '"mxc://example.org/landscape"',
      width: 800,
      height: 450,
      mimetype: 'image/png',
      animated: false,
      voice: false,
    ),
    avatar: 3,
    reactions: [_r('😍', 3), _r('👀', 1)],
  ),
  _msg('@theo:example.org', 'Theo', 42, _text('🔥🔥🔥', emojiOnly: true), avatar: 4),
  _msg(
    '@theo:example.org',
    'Theo',
    42,
    EntryContent.media(
      kind: MediaKind.video,
      filename: 'icon-timelapse.mp4',
      size: BigInt.from(9400000),
      sourceJson: '"mxc://example.org/timelapse"',
      thumbnailJson: '"mxc://example.org/landscape"',
      width: 1280,
      height: 720,
      mimetype: 'video/mp4',
      durationMs: BigInt.from(84000),
      animated: false,
      voice: false,
    ),
    avatar: 4,
  ),
  _msg(
    '@kai:example.org',
    'Kai',
    43,
    EntryContent.media(
      kind: MediaKind.file,
      filename: 'member-list-notes.pdf',
      caption: 'Notes from Tuesday\'s call, the **role order** part is on page 2',
      size: BigInt.from(2431000),
      sourceJson: '"mxc://example.org/notes"',
      mimetype: 'application/pdf',
      animated: false,
      voice: false,
    ),
    avatar: 2,
    readBy: ['@uma:example.org'],
  ),
  _msg(
    me,
    'Sam',
    44,
    _text('Love it. Quick way to try the build:\n\n```sh\ncd app && flutter run -d linux\n```', edited: true),
    avatar: 5,
    highlighted: false,
  ),
  _msg(
    '@mira:example.org',
    'Mira',
    47,
    _text(
      'Sam can you review the member list PR tonight? Context is in #announcements',
      html:
          '<a href="https://matrix.to/#/@sam:example.org">Sam</a> can you review the member list PR tonight? '
          'Context is in <a href="https://matrix.to/#/!announcements?via=example.org">#announcements</a>',
    ),
    avatar: 0,
    highlighted: true,
    id: reviewRequestId,
  ),
  _msg(
    '@mira:example.org',
    'Mira',
    47,
    EntryContent.media(
      kind: MediaKind.audio,
      filename: 'pr-notes.ogg',
      size: BigInt.from(612000),
      sourceJson: '"mxc://example.org/pr-notes"',
      mimetype: 'audio/ogg',
      durationMs: BigInt.from(127000),
      animated: false,
      voice: false,
    ),
    avatar: 0,
    readBy: ['@lena:example.org', '@jonas:example.org', '@kai:example.org', '@theo:example.org'],
  ),
  _msg(
    '@kai:example.org',
    'Kai',
    47,
    _text(
      'ship it :blobmira: :haven:',
      html:
          'ship it <img data-mx-emoticon height="32" src="mxc://example.org/avatar0" alt=":blobmira:"> '
          '<img data-mx-emoticon height="32" src="mxc://example.org/server0" alt=":haven:">',
    ),
    avatar: 2,
    id: r'$shipit',
    reactions: [_r('mxc://example.org/server0', 3, mine: true), _r('🚀', 2)],
  ),
  _msg(
    me,
    'Sam',
    48,
    EntryContent.media(
      kind: MediaKind.video,
      filename: 'review-walkthrough.mp4',
      size: BigInt.from(48200000),
      sourceJson: '"mxc://send-queue.localhost/upload"',
      mimetype: 'video/mp4',
      animated: false,
      voice: false,
    ),
    avatar: 5,
    sendState: SendState.sending(sent: BigInt.from(18400000), total: BigInt.from(48200000)),
  ),
];

/// Messages with links of every kind, and the previews their pages give.
List<TimelineEntry> linkTimeline() => [
  _msg(
    '@jonas:example.org',
    'Jonas',
    50,
    _text('Release notes for the SDK bump are up: https://matrix.org/blog/2026/11/rust-sdk-0-20/'),
    avatar: 1,
  ),
  _msg(
    '@lena:example.org',
    'Lena',
    52,
    _text(
      'The URI scheme is MSC2312 (https://github.com/matrix-org/matrix-spec-proposals/pull/2312), so '
      'matrix:r/miscord:example.org and #miscord:example.org both open here. Ping @theo:example.org about it.',
    ),
    avatar: 3,
  ),
  _msg(
    '@kai:example.org',
    'Kai',
    53,
    _text(
      'Mail kai@example.org or call tel:+15550100. ISO: magnet:?xt=urn:btih:c9e15763f722f23e98a29decdfae341b98d53056&dn=miscord.iso\n'
      'Meetup at geo:52.52,13.405, 10:30 sharp. Background: https://en.wikipedia.org/wiki/Rust_(programming_language). '
      'No preview for <https://example.org/quiet>.',
    ),
    avatar: 2,
  ),
];

final samplePreviews = {
  'https://matrix.org/blog/2026/11/rust-sdk-0-20/': LinkPreview(
    url: 'https://matrix.org/blog/2026/11/rust-sdk-0-20/',
    siteName: 'Matrix.org',
    title: 'Matrix Rust SDK 0.20: sliding sync by default and faster timelines',
    description:
        'The latest release of the Rust SDK makes sliding sync the default, halves timeline memory use and '
        'brings a new send queue API for media uploads.',
    image: 'mxc://example.org/landscape',
    imageWidth: 1200,
    imageHeight: 630,
  ),
  'https://github.com/matrix-org/matrix-spec-proposals/pull/2312': LinkPreview(
    url: 'https://github.com/matrix-org/matrix-spec-proposals/pull/2312',
    siteName: 'GitHub',
    title: 'MSC2312: Matrix URI scheme proposal by KitsuneRal',
    description: 'A proposal to introduce a matrix: URI scheme for linking to users, rooms and events.',
    image: 'mxc://example.org/server1',
    imageWidth: 400,
    imageHeight: 400,
  ),
  'https://en.wikipedia.org/wiki/Rust_(programming_language)': LinkPreview(
    url: 'https://en.wikipedia.org/wiki/Rust_(programming_language)',
    title: 'Rust (programming language) - Wikipedia',
    description: 'Rust is a general-purpose programming language emphasizing performance, type safety and concurrency.',
  ),
};

class FakeTimeline implements RoomTimeline {
  FakeTimeline(this.entries);

  final List<TimelineEntry> entries;

  /// Bytes a message would be over the server's limit, by its text.
  int Function(String text) over = (_) => 0;

  @override
  BigInt messageOver({required String text}) => BigInt.from(over(text));

  @override
  Stream<List<TimelineDiff>> watch() => Stream.value([TimelineDiff.reset(values: entries)]);

  @override
  Future<bool> paginateBack({required int count}) async => true;

  @override
  Future<void> markRead() async {}

  @override
  Future<List<EditVersion>> editHistory({required String eventId}) async => const [];

  /// What was sent from the composer.
  final drafts = <Draft>[];

  @override
  Future<void> send({required Draft draft, String? replyTo}) async => drafts.add(draft);

  /// Bots' commands sent from their boxes: the bot, the command, what was
  /// written by argument, and what it replied to.
  final botCommands = <(String, String, Map<String, String>, String?)>[];

  @override
  Future<void> sendBotCommand({
    required String bot,
    required String name,
    required List<PromptFieldValue> written,
    required bool silent,
    String? replyTo,
  }) async => botCommands.add((bot, name, {for (final f in written) f.id: f.value}, replyTo));

  /// Voice messages sent, with what they replied to.
  final voices = <(VoiceClip, String?)>[];

  @override
  Future<void> sendVoice({required VoiceClip clip, String? replyTo}) async => voices.add((clip, replyTo));

  @override
  Stream<List<String>> watchTyping() => Stream.value(typing);

  @override
  Future<void> setTyping({required bool typing}) async {}

  /// Messages reported, as (event ID, reason).
  static final reported = <(String, String?)>[];

  @override
  Future<void> report({required ItemId item, String? reason}) async {
    if (item case ItemId_Event(:final field0)) reported.add((field0, reason));
  }

  /// Messages deleted, as (event ID, reason).
  static final redacted = <(String, String?)>[];

  @override
  Future<void> redact({required ItemId item, String? reason}) async {
    if (item case ItemId_Event(:final field0)) redacted.add((field0, reason));
  }

  /// Super reactions sent, as (event ID, key).
  static final superSent = <(String, String)>[];

  /// What [superReactions] finds in the event cache.
  static var kept = <SuperReaction>[];

  @override
  Future<List<SuperReaction>> superReactions() async => kept;

  @override
  Future<void> sendSuperReaction({required ItemId item, required String key}) async {
    if (item case ItemId_Event(:final field0)) superSent.add((field0, key));
  }

  @override
  Future<bool> previewsAllowed() async => true;

  @override
  Future<bool> bundledPreviewsAllowed() async => true;

  /// Who the sample room shows as typing.
  List<String> typing = const ['@lena:example.org', '@kai:example.org'];

  @override
  void dispose() {}

  @override
  bool get isDisposed => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Mention _mention(
  String room,
  String roomName,
  String sender,
  String name,
  int minutes,
  String body, {
  int avatar = -1,
  bool read = false,
  bool direct = false,
  String? thread,
  String? id,
}) => Mention(
  message: MessageNotification(
    roomId: room,
    eventId: id ?? '\$m$room$minutes',
    senderId: sender,
    senderName: name,
    senderAvatar: avatar < 0 ? null : 'mxc://example.org/avatar$avatar',
    roomName: roomName,
    isDirect: direct,
    body: body,
    highlight: true,
    invite: false,
    timestamp: BigInt.from(_base + minutes * 60000),
    threadRoot: thread,
  ),
  read: read,
);

MessageNotification _found(
  String room,
  String roomName,
  String sender,
  String name,
  int minutes,
  String body, {
  int avatar = -1,
  String? id,
  String? thread,
}) => _mention(room, roomName, sender, name, minutes, body, avatar: avatar, id: id, thread: thread).message;

/// Messages the fake search finds, newest first.
final sampleSearch = [
  _found('!general', 'general', '@kai:example.org', 'Kai', 40, 'Is the space list any faster now?', avatar: 2),
  _found(
    '!miscord',
    'miscord-dev',
    '@lena:example.org',
    'Lena',
    20,
    'Spaces load in a blink on my phone',
    avatar: 3,
    thread: r'$t1',
  ),
  _found(
    '!miscord',
    'miscord-dev',
    '@jonas:example.org',
    'Jonas',
    0,
    'The space hierarchy fix landed, so channels you haven\'t joined finally show their real names.',
    avatar: 1,
    id: r'$hierarchy',
  ),
  _found('!welcome', 'welcome', '@mira:example.org', 'Mira', -1400, 'Rules: be kind, and keep spaces tidy', avatar: 0),
];

class FakeSearch implements MessageSearch {
  FakeSearch(this.results);

  final List<MessageNotification> results;
  bool _done = false;

  @override
  Future<SearchPage> nextPage() async {
    final page = SearchPage(results: _done ? const [] : results, more: false);
    _done = true;
    return page;
  }

  @override
  void dispose() {}

  @override
  bool get isDisposed => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Mira's "can you review" message in the sample timeline, which mentions Sam.
const reviewRequestId = r'$review-request';

/// What Catch up shows: a DM, a server's channel with a few new messages,
/// and a room marked unread by hand, in the order the core puts them.
final sampleUnreads = [
  UnreadRoom(
    roomId: '!dm2',
    messages: [
      _mention(
        '!dm2',
        'Jonas',
        '@jonas:example.org',
        'Jonas',
        -8,
        'Did you see the patch notes?',
        avatar: 1,
        direct: true,
      ).message,
    ],
    more: false,
    marked: false,
    unseen: 0,
    reason: UnreadReason.direct,
  ),
  UnreadRoom(
    roomId: '!general',
    messages: [
      _mention(
        '!general',
        'general',
        '@jonas:example.org',
        'Jonas',
        -40,
        'Anyone up for a round tonight?',
        avatar: 1,
      ).message,
      _mention('!general', 'general', '@jonas:example.org', 'Jonas', -39, 'Thinking 9pm, voice in Lounge').message,
      _mention(
        '!general',
        'general',
        '@mira:example.org',
        'Mira',
        -31,
        'I\'m in! Bringing the new map pack',
        avatar: 0,
      ).message,
      _mention(
        '!general',
        'general',
        '@discord_208311960514035712:example.org',
        'Stu',
        -22,
        'Count me in from Discord, still moving over 😅',
      ).message,
    ],
    more: true,
    marked: false,
    unseen: 0,
    reason: UnreadReason.channel,
  ),
  const UnreadRoom(
    roomId: '!showcase',
    messages: [],
    more: false,
    marked: true,
    unseen: 0,
    reason: UnreadReason.marked,
  ),
];

final sampleMentions = [
  _mention(
    '!miscord',
    'miscord-dev',
    '@mira:example.org',
    'Mira',
    47,
    'Sam can you review the member list PR tonight? Context is in #announcements',
    avatar: 0,
    read: true,
    id: reviewRequestId,
  ),
  _mention(
    '!showcase',
    'showcase',
    '@jonas:example.org',
    'Jonas',
    -5,
    'Sam, the new server rail looks amazing. Can you share how you did the pill animation?',
    avatar: 1,
  ),
  _mention(
    '!showcase',
    'showcase',
    '@mira:example.org',
    'Mira',
    -12,
    'Sam: screenshot of the dark theme please 🙏',
    avatar: 0,
  ),
  _mention(
    '!dm2',
    'Jonas',
    '@jonas:example.org',
    'Jonas',
    -8,
    'Sam, pushed the fix, can you try it on your phone?',
    avatar: 1,
    direct: true,
  ),
  _mention(
    '!general',
    'general',
    '@lena:example.org',
    'Lena',
    -95,
    'Sam would know, they wrote the sync code',
    read: true,
    thread: r'$root',
  ),
  _mention(
    '!miscord',
    'miscord-dev',
    '@kai:example.org',
    'Kai',
    -24 * 60 - 30,
    '@Sam review when you get a chance?',
    read: true,
  ),
];

class FakeClient implements MiscordClient {
  FakeClient({this.sync});

  var notifyDefaultsNow = const NotifyDefaults(
    direct: NotifyLevel.all,
    group: NotifyLevel.mentions,
    keywords: ['miscord', 'release'],
  );

  @override
  Future<NotifyDefaults> notifyDefaults() async => notifyDefaultsNow;

  @override
  Future<void> setDefaultNotifyLevel({required bool direct, required NotifyLevel level}) async {
    final d = notifyDefaultsNow;
    notifyDefaultsNow = NotifyDefaults(
      direct: direct ? level : d.direct,
      group: direct ? d.group : level,
      keywords: d.keywords,
    );
  }

  @override
  Future<void> setNotifyKeywords({required List<String> keywords}) async {
    final d = notifyDefaultsNow;
    notifyDefaultsNow = NotifyDefaults(direct: d.direct, group: d.group, keywords: keywords);
  }

  /// Our own choices of link previews, by room.
  final ownLinkPreviewsNow = <String, bool?>{};

  @override
  Future<OwnLinkPreviews> ownLinkPreviews({required String roomId}) async =>
      OwnLinkPreviews(choice: ownLinkPreviewsNow[roomId], defaultOn: true);

  @override
  Future<void> setOwnLinkPreviews({required String roomId, bool? enabled}) async =>
      ownLinkPreviewsNow[roomId] = enabled;

  /// Invites accepted, by room.
  final accepted = <String>[];

  @override
  Future<void> acceptInvite({required String roomId}) async => accepted.add(roomId);

  /// People asking to join, and how they were answered.
  var joinRequestsNow = <JoinRequest>[];
  final answered = <String>[];

  @override
  Future<List<JoinRequest>> joinRequests({required String serverId}) async => [...joinRequestsNow];

  @override
  Future<void> answerJoinRequest({required String serverId, required String userId, required bool accept}) async =>
      answered.add('${accept ? 'let in' : 'turned away'} $userId');

  /// The bots on offer, and the adding and removing asked for.
  var botsNow = <ServerBot>[];
  final botChanges = <String>[];

  @override
  Future<List<ServerBot>> serverBots({required String serverId}) async => [...botsNow];

  ServerBot _withChannels(ServerBot b, List<String> channels) => ServerBot(
    userId: b.userId,
    name: b.name,
    description: b.description,
    usage: b.usage,
    level: b.level,
    avatarUrl: b.avatarUrl,
    channels: channels,
  );

  @override
  Future<void> addBot({required String serverId, required String userId, required List<String> channels}) async {
    botChanges.add('add $userId to ${channels.join(',')}');
    botsNow = [
      for (final b in botsNow) b.userId == userId ? _withChannels(b, {...b.channels, ...channels}.toList()) : b,
    ];
  }

  @override
  Future<void> removeBot({required String serverId, required String userId, required List<String> channels}) async {
    botChanges.add('remove $userId from ${channels.join(',')}');
    botsNow = [
      for (final b in botsNow)
        b.userId == userId ? _withChannels(b, b.channels.where((c) => !channels.contains(c)).toList()) : b,
    ];
  }

  /// Who's banned, and the kicks, bans and unbans asked for.
  var bansNow = <Ban>[];
  final moderated = <String>[];

  @override
  Future<List<Ban>> bans({required String serverId}) async => [...bansNow];

  @override
  Future<void> kickMember({required String serverId, required String userId, String? reason}) async =>
      moderated.add('kick $userId${reason == null || reason.isEmpty ? '' : ': $reason'}');

  @override
  Future<void> banMember({required String serverId, required String userId, String? reason}) async =>
      moderated.add('ban $userId${reason == null || reason.isEmpty ? '' : ': $reason'}');

  @override
  Future<void> unbanMember({required String serverId, required String userId}) async {
    moderated.add('unban $userId');
    bansNow = [...bansNow.where((b) => b.userId != userId)];
  }

  /// Sync status updates; just "running" when left out.
  final Stream<SyncStatus>? sync;

  int retries = 0;

  /// Super reactions to hand the app, as if they came from the server.
  final superReactions = StreamController<SuperReaction>.broadcast();

  @override
  Stream<SuperReaction> watchSuperReactions() => superReactions.stream;

  PrivacySettings privacySettings = const PrivacySettings(
    readReceipts: true,
    typing: true,
    linkPreviews: PreviewLinks.unencrypted,
    sendHistory: SendHistory.automatically,
  );

  /// Closing, reopening, renaming and leaving DMs, as "close !room".
  final dmCalls = <String>[];

  @override
  Future<void> closeDm({required String roomId}) async => dmCalls.add('close $roomId');

  @override
  Future<void> reopenDm({required String roomId}) async => dmCalls.add('reopen $roomId');

  @override
  Future<void> renameRoom({required String roomId, required String name}) async => dmCalls.add('rename $roomId $name');

  @override
  Future<void> leaveRoom({required String roomId}) async => dmCalls.add('leave $roomId');

  @override
  Future<List<MutualServer>> mutualServers({required String userId}) async => const [
    MutualServer(spaceId: '!haven', name: 'Nerd Haven', avatarUrl: 'mxc://example.org/server0'),
    MutualServer(spaceId: '!rust', name: 'Rustaceans', avatarUrl: 'mxc://example.org/server1'),
  ];

  /// The account's sessions, this one first; timestamps are ms ago.
  /// Presence the server reports; empty, as on a server with it turned off.
  late List<UserPresence> presence = samplePresence();
  PresenceStatus presenceStatusValue = PresenceStatus.online;
  final trackedPresence = <List<String>>[];
  final awayCalls = <bool>[];

  @override
  Stream<List<UserPresence>> watchPresence() => Stream.value(presence);

  @override
  Future<void> trackPresence({required List<String> userIds}) async => trackedPresence.add(userIds);

  @override
  Future<int> applyLinkedRoles() async => 0;

  @override
  Future<PresenceStatus> presenceStatus() async => presenceStatusValue;

  @override
  Future<void> setPresenceStatus({required PresenceStatus status}) async => presenceStatusValue = status;

  /// Notifications paused until then (ms), as kept in the account.
  BigInt? pausedUntil;

  @override
  Future<BigInt?> notificationsPausedUntil() async => pausedUntil;

  @override
  Future<void> pauseNotifications({BigInt? until}) async => pausedUntil = until;

  @override
  Future<void> setAway({required bool away}) async => awayCalls.add(away);

  late List<DeviceInfo> deviceList = [
    _device(
      'MISCORDLAP',
      'Miscord on Linux',
      ago: Duration.zero,
      current: true,
      verified: true,
      app: ('Miscord', '0.11.0', 'Linux'),
    ),
    _device(
      'PHONE42',
      'Element Android',
      ago: const Duration(hours: 3),
      verified: true,
      ip: '203.0.113.7',
      app: ('Element X', '25.11.0', null),
      pushed: true,
    ),
    _device(
      'WEBTAB',
      'app.element.io: Firefox on Linux',
      ago: const Duration(days: 4),
      verified: false,
      app: ('Element', '1.12.4', null),
    ),
    _device('OLDBOT', null, ago: const Duration(days: 200)),
  ];

  /// The account page sign-outs go to, as on a homeserver with an
  /// authentication service; null for a password account.
  String? accountPageUrl;

  final List<String> deviceCalls = [];

  static DeviceInfo _device(
    String id,
    String? name, {
    required Duration ago,
    bool current = false,
    bool? verified,
    String? ip,
    (String, String, String?)? app,
    bool pushed = false,
  }) => DeviceInfo(
    deviceId: id,
    displayName: name,
    lastSeenTs: BigInt.from(clock().subtract(ago).millisecondsSinceEpoch),
    lastSeenIp: ip,
    current: current,
    verified: verified,
    appName: app?.$1,
    appVersion: app?.$2,
    os: app?.$3,
    pushed: pushed,
  );

  /// [d] with its notifications [on] or off.
  static DeviceInfo _notifying(DeviceInfo d, bool on) => DeviceInfo(
    deviceId: d.deviceId,
    displayName: d.displayName,
    lastSeenTs: d.lastSeenTs,
    lastSeenIp: d.lastSeenIp,
    current: d.current,
    verified: d.verified,
    appName: d.appName,
    appVersion: d.appVersion,
    os: d.os,
    notifications: on,
    pushed: d.pushed,
  );

  @override
  Future<void> setDeviceNotifications({required String deviceId, required bool enabled}) async {
    deviceCalls.add('notifications $deviceId ${enabled ? 'on' : 'off'}');
    deviceList = [for (final d in deviceList) d.deviceId == deviceId ? _notifying(d, enabled) : d];
  }

  @override
  Future<List<DeviceInfo>> devices() async => List.of(deviceList);

  @override
  Future<void> renameDevice({required String deviceId, required String name}) async {
    deviceCalls.add('rename $deviceId $name');
    deviceList = [
      for (final d in deviceList)
        d.deviceId == deviceId
            ? DeviceInfo(
                deviceId: d.deviceId,
                displayName: name.trim(),
                lastSeenTs: d.lastSeenTs,
                lastSeenIp: d.lastSeenIp,
                current: d.current,
                verified: d.verified,
                appName: d.appName,
                appVersion: d.appVersion,
                os: d.os,
                notifications: d.notifications,
                pushed: d.pushed,
              )
            : d,
    ];
  }

  @override
  Future<SignOut> signOutDevices({required List<String> deviceIds, String? password}) async {
    deviceCalls.add('sign out ${deviceIds.join(',')}${password == null ? '' : ' with $password'}');
    if (accountPageUrl case final url?) return SignOut.accountPage(url);
    if (password == null) return const SignOut.needsPassword();
    if (password != 'hunter2') return const SignOut.wrongPassword();
    deviceList = [
      for (final d in deviceList)
        if (!deviceIds.contains(d.deviceId)) d,
    ];
    return const SignOut.done();
  }

  @override
  Future<String?> accountPage({required AccountPage page}) async =>
      accountPageUrl == null ? null : '$accountPageUrl#${page.name}';

  @override
  PrivacySettings privacy() => privacySettings;

  @override
  void setPrivacy({required PrivacySettings settings}) => privacySettings = settings;

  @override
  String? userId() => me;

  @override
  Stream<ServerList> watchServers() => Stream.value(sampleServers);

  /// Miscord's settings in the account's data, by type, as JSON.
  final accountSettings = <String, String>{};

  @override
  Stream<String> watchAccountSettings({required String kind}) => switch (accountSettings[kind]) {
    final json? => Stream.value(json),
    null => const Stream.empty(),
  };

  @override
  Future<void> setAccountSettings({required String kind, required String json}) async => accountSettings[kind] = json;

  /// Our private tags on people, as the screenshots show them.
  var userTags = const UserTagsView(
    people: [
      PersonTags(
        userId: '@jonas:example.org',
        tags: [UserTag(label: 'Knows Rust', color: '#57f287')],
      ),
    ],
    locked: false,
  );

  @override
  Stream<UserTagsView> watchUserTags() => Stream.value(userTags);

  @override
  Future<void> setUserTags({required String userId, required List<UserTag> tags}) async {}

  @override
  Future<bool> anonymousPolls() async => false;

  @override
  Future<List<ScheduledMessage>> scheduledMessages({String? roomId}) async => const [];

  /// What [describeMessages] finds, by event ID.
  final described = <String, MessageNotification>{};

  @override
  Future<List<MessageNotification?>> describeMessages({required List<MessageRef> ids}) async => [
    for (final r in ids) described[r.eventId],
  ];

  /// Who's in each room's call.
  List<RoomCall> calls = const [
    RoomCall(roomId: '!hangout', userIds: ['@kai:example.org', '@lena:example.org']),
  ];

  @override
  Stream<List<RoomCall>> watchCalls() => Stream.value(calls);

  /// Our own soundboard sounds.
  OwnSounds ownSounds = const OwnSounds(
    sounds: [OwnSound(id: 'bonk', name: 'Bonk', emoji: '🔨', url: 'mxc://example.org/bonk', durationMs: 800)],
    entrance: 'bonk',
  );

  @override
  Stream<OwnSounds> watchOwnSounds() => Stream.value(ownSounds);

  /// Nothing to play: screenshots are silent.
  @override
  Future<Uint8List> ownSoundWav({required String url}) async => Uint8List(0);

  /// What each voice channel's for right now.
  List<VoiceStatus> voiceStatuses = const [VoiceStatus(roomId: '!hangout', status: 'ranked grind')];

  @override
  Stream<List<VoiceStatus>> watchVoiceStatuses() => Stream.value(voiceStatuses);

  @override
  Future<void> setVoiceStatus({required String roomId, String? status}) async {}

  /// Who's speaking in calls we're not in.
  List<RoomCall> callSpeakers = const [
    RoomCall(roomId: '!hangout', userIds: ['@kai:example.org']),
  ];

  @override
  Stream<List<RoomCall>> watchCallSpeakers() => Stream.value(callSpeakers);

  @override
  Future<void> listenToCalls({required List<String> roomIds}) async {}

  @override
  Future<String> enableRecovery({String? passphrase}) async =>
      'EsTj 3yST y93F SLpB jJsz eAXc 2XzA ygD3 w69H fGaN TKBj jXEd';

  /// Sessions that signed in since we last looked.
  List<NewSession> newSessions = const [];

  @override
  Stream<List<NewSession>> watchNewSessions() => Stream.value(newSessions);

  /// New accounts asking back into our DMs.
  List<Handoff> handoffs = const [];

  /// What all our devices say we're playing.
  List<PlayingNow> playing = const [];

  @override
  Stream<List<PlayingNow>> watchPlaying() => Stream.value(playing);
  final answeredHandoffs = <(String, String, bool)>[];

  @override
  Stream<List<Handoff>> watchHandoffs() => Stream.value(handoffs);

  @override
  Future<void> answerHandoff({required String roomId, required String new_, required bool accept}) async =>
      answeredHandoffs.add((roomId, new_, accept));

  /// How often conversations alert, as chosen here.
  CadenceSettings cadence = const CadenceSettings(
    default_: NotifyCadence.automatic,
    direct: NotifyCadence.everyMessage,
    servers: [],
    rooms: [],
  );
  final cadenceCalls = <String>[];

  @override
  Future<CadenceSettings> cadenceSettings() async => cadence;

  @override
  Future<void> setCadence({required String target, required bool server, NotifyCadence? cadence}) async =>
      cadenceCalls.add('$target ${server ? 'server' : 'room'} ${cadence?.name}');

  /// People blocked here.
  final blockedUsers = StreamController<List<String>>.broadcast();
  final vipList = VipSettings(people: const [], rooms: const []);
  final vipCalls = <String>[];
  var vipFails = false;

  @override
  Future<VipSettings> vipSettings() async => vipList;

  @override
  Future<void> setVip({required String id, required bool on_}) async {
    if (vipFails) throw Exception('no');
    vipCalls.add('${on_ ? 'on' : 'off'} $id');
  }

  final blockCalls = <String>[];

  @override
  Stream<List<String>> watchBlocked() => blockedUsers.stream;

  @override
  Future<void> blockUser({required String userId}) async => blockCalls.add('block $userId');

  final identityWarnings = StreamController<List<IdentityWarning>>.broadcast();
  final acknowledged = <String>[];
  var verifiedOnly = true;

  @override
  Stream<List<IdentityWarning>> watchIdentityWarnings({required String roomId}) => identityWarnings.stream;

  @override
  Future<void> acknowledgeIdentity({required String userId}) async => acknowledged.add(userId);

  @override
  bool verifiedSessionsOnly() => verifiedOnly;

  @override
  void setVerifiedSessionsOnly({required bool only}) => verifiedOnly = only;

  var inviteRulesNow = const InviteRules(mode: InviteMode.anyone, users: [], servers: []);

  @override
  Future<InviteRules> inviteRules() async => inviteRulesNow;

  @override
  Future<void> setInviteRules({
    required InviteMode mode,
    required List<String> users,
    required List<String> servers,
  }) async => inviteRulesNow = InviteRules(mode: mode, users: users, servers: servers);

  @override
  Future<void> unblockUser({required String userId}) async => blockCalls.add('unblock $userId');

  /// Every room's version and upgrades, and upgrades and joins asked for,
  /// as "upgrade !room 12" and "join !room".
  RoomUpgrade roomUpgradeInfo = const RoomUpgrade(version: '10', canUpgrade: false, successorJoined: false);
  final upgradeCalls = <String>[];

  @override
  Future<RoomUpgrade> roomUpgrade({required String roomId}) async => roomUpgradeInfo;

  @override
  Future<String> upgradeRoom({required String roomId, required String version}) async {
    upgradeCalls.add('upgrade $roomId $version');
    return '!new';
  }

  @override
  Future<String> joinNewVersion({required String roomId}) async {
    upgradeCalls.add('join $roomId');
    return roomUpgradeInfo.successor ?? '!new';
  }

  /// Newcomers asking for a room's history, and our answers.
  List<HistoryAsk> historyAsks = const [];
  final answeredHistoryAsks = <(String, bool)>[];

  @override
  Stream<List<HistoryAsk>> watchHistoryAsks() => Stream.value(historyAsks);

  @override
  Future<void> answerHistoryAsk({required String requestId, required bool send}) async =>
      answeredHistoryAsks.add((requestId, send));

  /// Accounts each user is shown linked to.
  final linked = <String, List<String>>{};

  @override
  Future<List<String>> linkedAccounts({required String userId}) async => linked[userId] ?? const [];

  @override
  void dismissNewSession({required String deviceId}) {}

  /// Nobody's verified yet, so cards offer it, unless they're here.
  Set<String> verifiedUsers = {};

  @override
  Future<bool?> userVerified({required String userId}) async => verifiedUsers.contains(userId);

  /// Whom we asked to verify; the asking never ends, here.
  final verifyAsked = <String>[];

  @override
  Future<SessionVerification> verifyUser({required String userId}) {
    verifyAsked.add(userId);
    return Completer<SessionVerification>().future;
  }

  /// Requests asked after, by flow; none still going.
  final resumeAsked = <String>[];

  @override
  Future<SessionVerification?> resumeVerification({required String userId, required String flowId}) async {
    resumeAsked.add(flowId);
    return null;
  }

  /// Calls ringing us.
  List<IncomingCall> rings = const [];

  @override
  Stream<List<IncomingCall>> watchRings() => Stream.value(rings);

  @override
  Future<void> declineCall({required String roomId}) async {}

  /// Rings restored from a notification, and rings declined from one.
  final restoredRings = <IncomingCall>[];
  final declinedRings = <(String, String)>[];

  @override
  void restoreRing({required IncomingCall call}) => restoredRings.add(call);

  @override
  Future<void> declineRing({required String roomId, required String eventId}) async =>
      declinedRings.add((roomId, eventId));

  @override
  Future<void> leaveCall() async {}

  @override
  void setCallMuted({required bool muted}) {}

  @override
  void setCallDeafened({required bool deafened}) {}

  @override
  void setPersonVolume({required PersonVolume person}) {}

  @override
  Future<bool> canVouch() async => true;

  bool keysChangedNow = false;

  @override
  Future<bool> keysChanged() async => keysChangedNow;

  @override
  Future<bool> canGoLive() async => false;
  @override
  Future<bool> canBringOverDiscord() async => false;

  @override
  Future<void> setCallVoiceSettings({required VoiceSettings settings}) async {}

  /// Rooms whose call we joined, and those of them joined for video.
  final joinedCalls = <String>[];
  final videoCalls = <String>[];

  @override
  Stream<CallState> joinCall({
    required String roomId,
    required VoiceSettings settings,
    required bool muted,
    required bool deafened,
    required List<PersonVolume> people,
    required bool video,
    required bool alongside,
  }) {
    joinedCalls.add(roomId);
    if (video) videoCalls.add(roomId);
    return Stream.value(
      CallState(
        roomId: roomId,
        phase: CallPhase.connected,
        encrypted: true,
        audio: true,
        muted: muted,
        deafened: deafened,
        speaking: false,
        speakingOnly: false,
        participants: const [
          CallParticipant(
            userId: '@kai:example.org',
            participant: '@kai:example.org:KAI',
            speaking: true,
            muted: false,
          ),
          CallParticipant(
            userId: '@lena:example.org',
            participant: '@lena:example.org:LENA',
            speaking: false,
            muted: true,
          ),
        ],
        videos: const [],
        camera: false,
        screen: false,
        hands: const [RaisedHand(userId: '@kai:example.org', participant: '@kai:example.org:KAI')],
        reactions: const [
          CallReaction(
            id: 1,
            userId: '@lena:example.org',
            participant: '@lena:example.org:LENA',
            emoji: '👏',
            name: 'clapping',
          ),
        ],
        handRaised: false,
      ),
    );
  }

  @override
  Stream<MessageNotification> watchNotifications() => const Stream.empty();

  @override
  Stream<SpokenMessage> watchSpoken() => const Stream.empty();

  @override
  Stream<CatchingUp> watchCatchingUp() => const Stream.empty();

  @override
  Stream<Security> watchSecurity() => Stream.value(const Security(verified: true, recovery: Recovery.enabled));

  @override
  Stream<SyncStatus> startSync() => sync ?? Stream.value(const SyncStatus.running());

  @override
  void retrySyncNow() => retries++;

  @override
  Future<Profile> profile() async =>
      const Profile(userId: me, displayName: 'Sam', avatarUrl: 'mxc://example.org/avatar5');

  @override
  Future<List<MemberGroup>> members({required String roomId, String? serverId}) async => switch (_dmPartners[roomId]) {
    final partner? => [
      MemberGroup(name: 'Members', members: [partner, _m(me, 'Sam', 5, null)]),
    ],
    null => sampleMembers,
  };

  /// Rooms with their own messages, instead of the sample.
  Map<String, List<TimelineEntry>> timelines = const {};

  @override
  Future<RoomTimeline> openTimeline({required String roomId, required TimelineKind kind, String? thread}) async =>
      FakeTimeline(thread != null ? sampleThread() : timelines[roomId] ?? sampleTimeline());

  /// Messages timelines were opened around.
  final openedAround = <String>[];

  @override
  Future<RoomTimeline> openTimelineAround({
    required String roomId,
    required TimelineKind kind,
    required String eventId,
  }) async {
    openedAround.add(eventId);
    return FakeTimeline([
      _msg('@kai:example.org', 'Kai', -24 * 60 - 31, _text('Long ago, in this very channel'), id: r'$older'),
      _msg('@kai:example.org', 'Kai', -24 * 60 - 30, _text('@Sam review when you get a chance?'), id: eventId),
    ]);
  }

  @override
  Future<ThreadList> openThreads({required String roomId}) async => FakeThreadList();

  @override
  Future<UserCard> userCard({required String userId}) async => sampleCard(userId);

  OutOfOffice? away;

  @override
  Future<OutOfOffice?> outOfOffice() async => away;

  @override
  Future<void> setOutOfOffice({OutOfOffice? away}) async => this.away = away;

  /// Other chat apps the server bridges in, and what signing in to them asks.
  List<String> bridgesOffered = const [];
  final bridges = <String, ChatBridge>{};
  final bridgeSteps = <BridgeLoginStep>[];
  final bridgeLog = <String>[];

  /// A code shown waits until this completes.
  Completer<void> scanned = Completer();

  BridgeLoginStep _nextBridgeStep() => bridgeSteps.isEmpty
      ? const BridgeLoginStep(
          process: 'p',
          stepId: 'done',
          instructions: '',
          ask: BridgeAsk.done(loginId: 'l'),
        )
      : bridgeSteps.removeAt(0);

  @override
  Future<List<String>> chatBridges() async => bridgesOffered;

  @override
  Future<ChatBridge> chatBridge({required String bridge}) async => bridges[bridge]!;

  @override
  Future<BridgeLoginStep> startBridgeLogin({required String bridge, required String flow, String? again}) async {
    bridgeLog.add(again == null ? 'start $bridge $flow' : 'start $bridge $flow again $again');
    return _nextBridgeStep();
  }

  /// Each chat app's own settings, by app.
  final chatApps = <String, ChatAppSettings>{};

  @override
  Future<ChatAppSettings> chatAppSettings({required String app}) async =>
      chatApps[app] ??
      ChatAppSettings(
        spaces: const [],
        inDms: app == 'gmessages' ? ChatAppDms.none : ChatAppDms.all,
        picked: const [],
        rail: true,
        readReceipts: true,
        typing: true,
      );

  @override
  Future<void> setChatAppSettings({required String app, required ChatAppSettings settings}) async {
    chatApps[app] = settings;
    bridgeLog.add(
      'settings $app ${settings.inDms.name} rail ${settings.rail} receipts ${settings.readReceipts} '
      'typing ${settings.typing}',
    );
  }

  @override
  Future<void> showAppChatInDms({required String roomId, required bool shown}) async =>
      bridgeLog.add('dms $roomId $shown');

  /// Chats each app left behind, by app.
  final bridgeChats = <String, int>{};

  @override
  Future<int> bridgeChatCount({required String bridge}) async => bridgeChats[bridge] ?? 0;

  @override
  Future<int> leaveBridgeChats({required String bridge}) async {
    bridgeLog.add('leave $bridge');
    return bridgeChats.remove(bridge) ?? 0;
  }

  @override
  Future<BridgeLoginStep> answerBridgeLogin({
    required String bridge,
    required String process,
    required String stepId,
    required Map<String, String> values,
  }) async {
    bridgeLog.add('answer $stepId ${values.entries.map((e) => '${e.key}=${e.value}').join(',')}');
    return _nextBridgeStep();
  }

  @override
  Future<BridgeLoginStep> answerBridgeCookies({
    required String bridge,
    required String process,
    required String stepId,
    required Map<String, String> values,
  }) async {
    bridgeLog.add('cookies $stepId ${values.entries.map((e) => '${e.key}=${e.value}').join(',')}');
    return _nextBridgeStep();
  }

  @override
  Future<BridgeLoginStep> waitBridgeLogin({
    required String bridge,
    required String process,
    required String stepId,
  }) async {
    await scanned.future;
    bridgeLog.add('scanned $stepId');
    return _nextBridgeStep();
  }

  @override
  Future<void> cancelBridgeLogin({required String bridge, required String process}) async =>
      bridgeLog.add('cancel $process');

  @override
  Future<void> logOutOfBridge({required String bridge, required String login}) async => bridgeLog.add('log out $login');

  /// Drafts and reading positions, as our other devices would have them.
  final syncedDrafts = <String, SyncedDraft>{};
  final syncedReadings = <String, SyncedReading>{};

  @override
  Future<SyncedDraft?> syncedDraft({required String key}) async => syncedDrafts[key];

  @override
  Future<void> syncDraft({required String key, required SyncedDraft draft}) async => syncedDrafts[key] = draft;

  @override
  Future<SyncedReading?> syncedReading({required String key}) async => syncedReadings[key];

  @override
  Future<void> syncReading({required String key, required SyncedReading reading}) async =>
      syncedReadings[key] = reading;

  @override
  Future<List<KeptCard>> keptUserCards() async => const [];

  @override
  Stream<String> watchProfileChanges() => const Stream.empty();

  @override
  Future<bool> canEditProfileExtras() async => true;

  @override
  Future<List<ImagePack>> imagePacks({required String roomId}) async => samplePacks;

  @override
  Future<RoomPacks> roomPacks({required String roomId}) async =>
      RoomPacks(packs: samplePacks, canEdit: true, newPackId: '$roomId|im.ponies.room_emotes|');

  @override
  Future<List<FoundPack>> browsePacks() async => [
    const FoundPack(
      pack: ImagePack(
        id: 'user',
        name: 'Personal',
        stateKey: '',
        images: [
          PackImage(shortcode: 'me', url: 'mxc://example.org/avatar4', emoticon: true, sticker: false),
          PackImage(shortcode: 'thumbs', url: 'mxc://example.org/animated', emoticon: true, sticker: false),
        ],
      ),
      roomName: '',
      inServer: false,
      canEdit: true,
      everywhere: true,
      joined: true,
    ),
    for (final p in samplePacks)
      FoundPack(
        pack: p,
        roomName: 'Nerd Haven',
        inServer: true,
        canEdit: false,
        everywhere: everywhere.contains(p.id),
        joined: true,
      ),
    FoundPack(
      pack: ImagePack(
        id: '!dm2|im.ponies.room_emotes|',
        name: 'Blob friends',
        avatarUrl: 'mxc://example.org/avatar2',
        roomId: '!dm2',
        stateKey: '',
        images: [for (final p in samplePacks) ...p.images.where((i) => i.emoticon).skip(1)],
      ),
      roomName: 'Game night',
      inServer: false,
      canEdit: false,
      everywhere: false,
      joined: true,
    ),
  ];

  @override
  Future<List<PackServer>> packServers() async => const [
    PackServer(roomId: '!haven', name: 'Nerd Haven', avatarUrl: 'mxc://example.org/server0'),
  ];

  @override
  Future<int> copyPackImages({required String packId, required List<PackImage> images}) async {
    packCalls.add('copy $packId ${images.map((i) => i.shortcode).join(' ')}');
    return images.length;
  }

  @override
  Future<String> copyPackInto({required String roomId, required ImagePack pack}) async {
    packCalls.add('copy pack $roomId ${pack.name}');
    return '$roomId|im.ponies.room_emotes|copy';
  }

  /// Channels' backgrounds, by room.
  final backgrounds = <String, ChannelBackgrounds>{};

  @override
  Future<ChannelBackgrounds> channelBackgrounds({required String roomId}) async =>
      backgrounds[roomId] ?? const ChannelBackgrounds();

  /// Backgrounds set: room, for everyone, picture and toning.
  final backgroundsSet = <(String, bool, String?, String)>[];

  @override
  Future<void> setChannelBackground({
    required String roomId,
    required bool everyone,
    String? url,
    required String toneJson,
  }) async => backgroundsSet.add((roomId, everyone, url, toneJson));

  /// Pictures added through the emoji manager: pack, shortcode, emoji, sticker.
  final added = <(String, String, bool, bool)>[];

  @override
  Future<void> addPackImage({
    required String packId,
    required String shortcode,
    required List<int> data,
    required String filename,
    required bool emoticon,
    required bool sticker,
  }) async {
    added.add((packId, shortcode, emoticon, sticker));
    addedFiles.add(filename);
  }

  /// The file names of [added]'s pictures.
  final addedFiles = <String>[];

  /// Pack changes other than adding one picture, as "rename pack old new".
  final packCalls = <String>[];

  /// Packs used in all our rooms.
  Set<String> everywhere = {};

  @override
  Future<List<String>> packsEnabledEverywhere() async => everywhere.toList();

  @override
  Future<void> setPackEverywhere({required String packId, required bool enabled}) async {
    packCalls.add('everywhere $packId $enabled');
    enabled ? everywhere.add(packId) : everywhere.remove(packId);
  }

  @override
  Future<List<PackImageFailure>> addPackImagesAsPack({
    required String roomId,
    required String name,
    required List<NewPackImage> images,
    required bool emoticon,
    required bool sticker,
  }) async {
    packCalls.add('new pack $roomId $name ${images.map((i) => i.shortcode).join(',')}');
    return const [];
  }

  @override
  Future<List<PackImageFailure>> addPackImages({
    required String packId,
    required List<NewPackImage> images,
    required bool emoticon,
    required bool sticker,
  }) async {
    packCalls.add('add $packId ${images.map((i) => i.shortcode).join(',')}');
    return const [];
  }

  @override
  Future<void> renamePackImage({required String packId, required String old, required String new_}) async =>
      packCalls.add('rename $packId $old $new_');

  @override
  Future<void> setPackName({required String packId, String? name}) async => packCalls.add('name $packId $name');

  @override
  Future<void> setPackIcon({required String packId, List<int>? data, required String filename}) async =>
      packCalls.add('icon $packId ${data == null ? 'none' : filename}');

  @override
  Future<List<Profile>> searchUsers({required String term}) async => [
    for (final p in sampleProfiles)
      if ('${p.displayName} ${p.userId}'.toLowerCase().contains(term.toLowerCase())) p,
  ];

  @override
  Future<String> startDm({required List<String> userIds}) async => '!new';

  /// Servers made, joined and arranged, as "create Name invite".
  final serverCalls = <String>[];

  /// What [createServer] and [joinServer] answer with.
  String madeServer = '!haven';

  /// The server's invite link, when anyone may join with one.
  String? inviteLink;

  @override
  Future<String> createServer({
    required String name,
    List<int>? icon,
    required String iconName,
    required ServerAccess access,
    required ServerTemplate template,
  }) async {
    final from = template == ServerTemplate.starter ? '' : ' from ${template.name}';
    serverCalls.add('create $name ${access.name}${icon == null ? '' : ' $iconName'}$from');
    return madeServer;
  }

  @override
  Future<String> joinServer({required String space, required List<String> via}) async {
    serverCalls.add('join $space');
    return madeServer;
  }

  @override
  Future<String> createChannel({
    required String serverId,
    String? category,
    required String name,
    required ChannelKind kind,
    required bool private,
    BigInt? expires,
  }) async {
    serverCalls.add(
      'channel $serverId ${category ?? '-'} $name ${kind.name}${private ? ' private' : ''}${expires != null ? ' temporary' : ''}',
    );
    return '!showcase';
  }

  @override
  Future<String> createCategory({required String serverId, required String name, required bool private}) async {
    serverCalls.add('category $serverId $name${private ? ' private' : ''}');
    return '!newcategory';
  }

  @override
  Future<void> deleteChannel({required String parent, required String channelId}) async =>
      serverCalls.add('delete channel $parent $channelId');

  @override
  Future<void> deleteCategory({required String serverId, required String categoryId}) async =>
      serverCalls.add('delete category $serverId $categoryId');

  @override
  Future<void> arrange({required String serverId, required String itemId, String? category, String? before}) async =>
      serverCalls.add('arrange $serverId $itemId ${category ?? '-'} ${before ?? '-'}');

  @override
  Future<void> setPrivate({
    required String serverId,
    required String roomId,
    required bool private,
    required List<String> roles,
  }) async => serverCalls.add('private $roomId $private${roles.isEmpty ? '' : ' ${roles.join(',')}'}');

  ServerRoles serverRolesValue = sampleRoles;

  @override
  Future<ServerRoles> serverRoles({required String serverId}) async => serverRolesValue;

  /// Nerd Haven's events.
  List<ServerEvent> serverEventsValue = sampleEvents();
  bool canManageEvents = true;

  @override
  Future<ServerEvents> serverEvents({required String serverId, required bool all}) async => ServerEvents(
    events: [
      for (final e in serverEventsValue)
        if (e.serverId == serverId && (all || !e.cancelled)) e,
    ],
    canManage: canManageEvents,
  );

  /// Who answered each event.
  final rsvpsValue = <String, List<EventRsvp>>{
    'game-night': const [
      EventRsvp(userId: '@kai:example.org', going: Going.going),
      EventRsvp(userId: '@lena:example.org', going: Going.going),
      EventRsvp(userId: '@mira:example.org', going: Going.interested),
    ],
    'reading-group': const [EventRsvp(userId: '@jonas:example.org', going: Going.interested)],
  };

  @override
  Future<List<EventRsvp>> serverEventRsvps({required String serverId, required String id, BigInt? atMs}) async =>
      rsvpsValue[id] ?? const [];

  /// RSVPs sent, by event.
  final eventAnswers = <(String, Going?)>[];

  /// Those to one time of a repeating event, with when it starts.
  final eventAnswersOnce = <(String, Going?, BigInt)>[];

  @override
  Future<void> rsvpServerEvent({required String serverId, required String id, Going? going, BigInt? atMs}) async {
    eventAnswers.add((id, going));
    if (atMs != null) eventAnswersOnce.add((id, going, atMs));
    final me = userId() ?? '';
    rsvpsValue[id] = [
      ...?rsvpsValue[id]?.where((r) => r.userId != me),
      if (going != null) EventRsvp(userId: me, going: going),
    ];
  }

  /// Events made or changed, and where announced.
  final savedEvents = <(String?, EventDraft, String?)>[];

  @override
  Future<String> saveServerEvent({
    required String serverId,
    String? id,
    required EventDraft draft,
    String? announceIn,
  }) async {
    savedEvents.add((id, draft, announceIn));
    return id ?? 'new-event';
  }

  final cancelledEvents = <String>[];

  @override
  Future<void> cancelServerEvent({required String serverId, required String id}) async => cancelledEvents.add(id);

  /// Whether the homeserver makes calendar feeds, and the feeds asked for.
  bool calendarFeeds = true;
  final calendarFeedsAsked = <(String, bool)>[];
  final calendarFeedsStopped = <String>[];

  @override
  Future<bool> canSubscribeCalendar() async => calendarFeeds;

  @override
  Future<CalendarFeed> calendarFeed({required String serverId, required bool reset}) async {
    calendarFeedsAsked.add((serverId, reset));
    final secret = reset ? 'n3wS3cr3tN3wS3cr3t' : 's3cr3tS3cr3tS3cr3t';
    return CalendarFeed(
      url: 'https://matrix.example.org/calendar/f/$secret.ics',
      webcal: 'webcal://matrix.example.org/calendar/f/$secret.ics',
      google:
          'https://calendar.google.com/calendar/r?cid=webcal%3A%2F%2Fmatrix.example.org%2Fcalendar%2Ff%2F$secret.ics',
    );
  }

  @override
  Future<void> revokeCalendarFeed({required String serverId}) async => calendarFeedsStopped.add(serverId);

  /// Times left out of repeating events: event and start.
  final skippedEventTimes = <(String, BigInt)>[];

  @override
  Future<void> skipServerEventTime({required String serverId, required String id, required BigInt startMs}) async =>
      skippedEventTimes.add((id, startMs));

  /// Times of repeating events moved: which, from, to.
  final movedEventTimes = <(String, BigInt, BigInt)>[];

  @override
  Future<void> moveServerEventTime({
    required String serverId,
    required String id,
    required BigInt startMs,
    required BigInt toMs,
  }) async => movedEventTimes.add((id, startMs, toMs));

  /// When an event starts, as far as the fixtures go: every so many days,
  /// weeks (on its weekdays), months (on its day) or years. The real
  /// reckoning is the core's, tested there.
  @override
  Uint64List serverEventStarts({required ServerEvent event, required BigInt fromMs, required BigInt untilMs}) {
    final from = fromMs.toInt(), until = untilMs.toInt();
    final first = DateTime.fromMillisecondsSinceEpoch(event.firstStartMs.toInt());
    final r = event.repeat;
    final out = <BigInt>[];
    void add(DateTime at) {
      final ms = at.millisecondsSinceEpoch;
      if (ms >= from && ms < until && !r!.skipped.contains(BigInt.from(ms))) out.add(BigInt.from(ms));
    }

    if (r == null) {
      final ms = event.startMs.toInt();
      return Uint64List.fromList([if (ms >= from && ms < until) BigInt.from(ms)]);
    }
    for (var k = 0; k < 2000 && out.length < 1000; k++) {
      final n = k * r.interval;
      final DateTime at = switch (r.every) {
        RepeatEvery.day => DateTime(first.year, first.month, first.day + n, first.hour, first.minute),
        RepeatEvery.week => DateTime(first.year, first.month, first.day + 7 * n, first.hour, first.minute),
        RepeatEvery.month => DateTime(first.year, first.month + n, first.day, first.hour, first.minute),
        RepeatEvery.year => DateTime(first.year + n, first.month, first.day, first.hour, first.minute),
      };
      if (at.millisecondsSinceEpoch >= until) break;
      if (r.every == RepeatEvery.week && r.days.isNotEmpty) {
        final monday = DateTime(at.year, at.month, at.day - (first.weekday - 1), first.hour, first.minute);
        for (final d in r.days) {
          final day = DateTime(monday.year, monday.month, monday.day + d.weekday - 1, first.hour, first.minute);
          if (!day.isBefore(first)) add(day);
        }
      } else if (at.day == first.day || r.every == RepeatEvery.day || r.every == RepeatEvery.week) {
        add(at);
      }
    }
    return Uint64List.fromList(out);
  }

  /// When everyone joined a server: 3 March 2025, midday UTC.
  BigInt? memberSinceValue = BigInt.from(DateTime.utc(2025, 3, 3, 12).millisecondsSinceEpoch);

  @override
  Future<BigInt?> memberSince({required String serverId, required String userId}) async => memberSinceValue;

  @override
  Future<void> timeoutMember({
    required String serverId,
    required String userId,
    required int minutes,
    String? reason,
  }) async => serverCalls.add('timeout $serverId $userId ${minutes}m');

  /// What we may post, as rooms report it.
  Posting postingNow = const Posting(canPost: true, slowMode: 0, exempt: false, canConnect: true);

  @override
  Future<Posting> posting({required String roomId}) async => postingNow;

  @override
  void serverOpened({required String spaceId}) {}

  /// Listings set, as (parent, channel, joins new members, symbol, for adults).
  final listings = <(String, String, bool, String?, bool)>[];

  @override
  Future<void> setChannelListing({
    required String parentId,
    required String channelId,
    required bool suggested,
    String? symbol,
    required bool nsfw,
  }) async => listings.add((parentId, channelId, suggested, symbol, nsfw));

  /// Voice channels made stages, or plain again, as (parent, channel, stage).
  final stages = <(String, String, bool)>[];

  @override
  Future<void> setChannelStage({required String parentId, required String channelId, required bool stage}) async =>
      stages.add((parentId, channelId, stage));

  /// Who's in a server with us, for blurring strangers' pictures.
  var serverPeople = <String>{};

  @override
  Future<bool> sharesServer({required String userId}) async => serverPeople.contains(userId);

  @override
  Future<void> setSlowMode({required String roomId, required int seconds}) async =>
      serverCalls.add('slow mode $roomId ${seconds}s');

  @override
  Future<void> setCallQuality({required String roomId, required int voiceKbps, required int streamKbps}) async =>
      serverCalls.add('quality $roomId ${voiceKbps}kbps ${streamKbps}kbps');

  /// A channel's overrides as loaded, and what was saved.
  ChannelOverrides overridesNow = const ChannelOverrides(overrides: [], canEdit: true);
  final savedOverrides = <List<ChannelOverride>>[];

  /// What saving overrides warns of.
  List<OverrideWarning> overrideWarnings = const [];

  @override
  Future<ChannelOverrides> channelOverrides({required String channelId}) async => overridesNow;

  @override
  Future<List<OverrideWarning>> setChannelOverrides({
    required String serverId,
    required String channelId,
    required List<ChannelOverride> overrides,
  }) async {
    savedOverrides.add(overrides);
    return overrideWarnings;
  }

  @override
  Future<void> setRoleMentionable({
    required String serverId,
    required String roleId,
    required bool mentionable,
  }) async => serverCalls.add('mentionable $roleId $mentionable');

  @override
  Future<void> setRolePickable({required String serverId, required String roleId, required bool pickable}) async {
    serverCalls.add('pickable $roleId $pickable');
  }

  /// Roles members may pick, and those picked.
  final pickable = <String, String>{'!role-gamers': 'Gamers', '!role-artists': 'Artists'};
  final picked = <String>{};

  @override
  Future<List<PickableRole>> pickableRoles({required String serverId}) async => [
    for (final MapEntry(key: id, value: name) in pickable.entries)
      PickableRole(id: id, name: name, color: '#5865f2', picked: picked.contains(id)),
  ];

  @override
  Future<void> pickRole({required String serverId, required String roleId, required bool pick}) async {
    serverCalls.add('${pick ? 'pick' : 'drop'} $roleId');
    pick ? picked.add(roleId) : picked.remove(roleId);
  }

  @override
  Future<String> saveRole({
    required String serverId,
    String? roleId,
    required String name,
    String? color,
    required List<Permission> permissions,
  }) async {
    serverCalls.add('role ${roleId ?? 'new'} $name ${color ?? '-'} ${permissions.map((p) => p.name).join(',')}');
    return roleId ?? '!role-new';
  }

  @override
  Future<void> deleteRole({required String serverId, required String roleId}) async =>
      serverCalls.add('delete role $roleId');

  @override
  Future<void> reorderRoles({required String serverId, required List<String> seniorFirst}) async =>
      serverCalls.add('order roles ${seniorFirst.join(',')}');

  @override
  Future<void> setRoleMembers({
    required String serverId,
    required String roleId,
    required List<String> userIds,
    required bool has,
  }) async => serverCalls.add('${has ? 'give' : 'take'} $roleId ${userIds.join(',')}');

  @override
  Future<void> addMembers({required String roomId, required List<String> userIds}) async =>
      serverCalls.add('add $roomId ${userIds.join(',')}');

  @override
  Future<void> leaveServer({required String serverId}) async => serverCalls.add('leave $serverId');

  @override
  Future<void> inviteToServer({required String serverId, required List<String> userIds}) async =>
      serverCalls.add('invite $serverId ${userIds.join(',')}');

  @override
  Future<String?> serverInviteLink({required String serverId}) async => inviteLink;

  /// Our private notes about people, by user ID.
  final notes = <String, String>{};

  /// Emoji used, the last first, as `io.element.recent_emoji` keeps them.
  final recent = <RecentEmoji>[];

  @override
  Future<List<RecentEmoji>> recentEmoji() async => [...recent];

  @override
  Future<List<RecentEmoji>> useEmoji({required String emoji}) async {
    final i = recent.indexWhere((r) => r.emoji == emoji);
    final uses = i < 0 ? BigInt.one : recent.removeAt(i).uses + BigInt.one;
    recent.insert(0, RecentEmoji(emoji: emoji, uses: uses));
    return [...recent];
  }

  @override
  Future<String?> note({required String userId}) async => notes[userId];

  @override
  Future<void> setNote({required String userId, required String text}) async =>
      text.trim().isEmpty ? notes.remove(userId) : notes[userId] = text.trim();

  @override
  Future<void> inviteToChannel({
    required String serverId,
    required String roomId,
    required List<String> userIds,
  }) async => serverCalls.add('invite $serverId $roomId ${userIds.join(',')}');

  @override
  Future<String?> channelInviteLink({required String serverId, required String roomId}) async =>
      inviteLink == null ? null : '$inviteLink&com.miscord.channel=${Uri.encodeQueryComponent(roomId)}';

  /// What settings pages load; Nerd Haven by default, ours to change.
  RoomSettings roomSettingsValue = const RoomSettings(
    name: 'Nerd Haven',
    topic: 'Programming, games and whatever else',
    avatarUrl: 'mxc://example.org/server0',
    open: false,
    knock: false,
    encrypted: false,
    listed: false,
    canRename: true,
    canChangeTopic: true,
    canChangeAvatar: true,
    canChangeAccess: true,
    private: false,
    canInvite: true,
    roles: [],
    tag: havenTag,
    canChangeLook: true,
    linkPreviews: true,
    canChangeLinkPreviews: true,
    canChangeBackground: true,
    canChangeAddress: true,
    slowMode: 0,
    canChangeSlowMode: true,
    voiceKbps: 0,
    streamKbps: 0,
    owner: true,
    creator: false,
  );

  @override
  Future<RoomSettings> roomSettings({required String roomId}) async => roomSettingsValue;

  @override
  Future<void> setWelcomeChannel({required String serverId, String? channelId}) async =>
      serverCalls.add('welcome $serverId ${channelId ?? 'none'}');

  @override
  Future<void> setServerDefaultNotify({required String serverId, NotifyLevel? level}) async =>
      serverCalls.add('default notify $serverId ${level?.name ?? 'none'}');

  @override
  Future<void> deleteServer({required String serverId}) async => serverCalls.add('delete server $serverId');

  /// What the audit log shows.
  List<AuditEntry> auditEntries = const [];

  @override
  Future<List<AuditEntry>> auditLog({required String serverId}) async => auditEntries;

  @override
  Future<int> purgeMemberMessages({
    required String serverId,
    required String userId,
    required int hours,
    String? reason,
  }) async {
    serverCalls.add('purge $serverId $userId ${hours}h');
    return 3;
  }

  @override
  Future<void> handOverServer({required String serverId, required String userId, required bool stepDown}) async =>
      serverCalls.add('hand over $serverId $userId${stepDown ? ' stepping down' : ''}');

  @override
  Future<void> setServerBanner({required String serverId, List<int>? data, required String filename}) async =>
      serverCalls.add('banner $serverId ${data == null ? 'none' : filename}');

  @override
  Future<void> setServerAccent({required String serverId, String? color}) async =>
      serverCalls.add('accent $serverId ${color ?? 'none'}');

  @override
  Future<void> setServerTag({required String serverId, ServerTag? tag}) async =>
      serverCalls.add('tag $serverId ${tag == null ? 'none' : '${tag.text} ${tag.badge} ${tag.colors.join(' ')}'}');

  @override
  Future<ServerTagState> serverTag({required String serverId}) async =>
      ServerTagState(tag: serverId == '!haven' ? havenTag : null, wearing: false);

  @override
  Future<List<WearableTag>> wearableTags() async => [
    const WearableTag(serverId: '!haven', serverName: 'Nerd Haven', tag: havenTag),
    const WearableTag(
      serverId: '!rust',
      serverName: 'Rustaceans',
      tag: ServerTag(text: 'RUST', badge: 'gem', colors: ['#f74c00', '#ffb347']),
    ),
  ];

  /// Servers whose tag was put on, or null for taking it off.
  final worn = <String?>[];

  @override
  Future<void> wearServerTag({String? serverId}) async => worn.add(serverId);

  /// Server profiles saved, by space.
  final serverProfiles = <String, ServerProfile>{};

  @override
  Future<ServerProfile> serverProfile({required String spaceId}) async =>
      serverProfiles[spaceId] ?? const ServerProfile();

  @override
  Future<void> setServerProfile({required String spaceId, required ServerProfile profile}) async =>
      serverProfiles[spaceId] = profile;

  @override
  Future<NameColor?> serverNameColor({required String spaceId}) async => null;

  @override
  Future<String> uploadPicture({required List<int> data, required String filename}) async => 'mxc://fake/$filename';

  @override
  Future<UserCard> userCardIn({required String userId, required String serverId}) async => sampleCard(userId);

  @override
  Future<void> setServerListed({required String serverId, required bool listed}) async =>
      serverCalls.add('listed $serverId $listed');

  @override
  Future<String?> setAddress({required String roomId, String? name}) async {
    serverCalls.add('address $roomId ${name ?? '-'}');
    return name == null ? null : '#$name:example.org';
  }

  /// Discover searches: (homeserver, term, since).
  final discoverCalls = <(String?, String?, String?)>[];
  List<PublicServer> publicServers = samplePublicServers;

  @override
  Future<DiscoverPage> discover({String? homeserver, String? term, String? since}) async {
    discoverCalls.add((homeserver, term, since));
    final t = term?.toLowerCase() ?? '';
    return DiscoverPage(
      servers: [
        for (final s in publicServers)
          if ('${s.name} ${s.topic}'.toLowerCase().contains(t)) s,
      ],
    );
  }

  @override
  Future<void> knock({required String space, required List<String> via}) async =>
      serverCalls.add('knock $space ${via.join(',')}');

  @override
  Future<void> setTopic({required String roomId, required String topic}) async =>
      serverCalls.add('topic $roomId $topic');

  @override
  Future<void> setRoomIcon({required String roomId, List<int>? data, required String filename}) async =>
      serverCalls.add('icon $roomId ${data == null ? 'none' : filename}');

  @override
  Future<void> setServerAccess({required String serverId, required ServerAccess access}) async =>
      serverCalls.add('access $serverId ${access.name}');

  /// Searches made: the words, the rooms they covered, and the filters.
  final searches = <(String, List<String>, SearchFilters)>[];

  @override
  MessageSearch searchMessages({required String query, required List<String> roomIds, required SearchFilters filters}) {
    searches.add((query, roomIds, filters));
    final words = query.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    return FakeSearch([
      for (final m in sampleSearch)
        if ((roomIds.isEmpty || roomIds.contains(m.roomId)) &&
            (filters.senders.isEmpty || filters.senders.contains(m.senderId)) &&
            words.every((w) => m.body.toLowerCase().contains(w)))
          m,
    ]);
  }

  /// Pinned messages in the sample room, in the order they were pinned.
  List<String> pins = [r'$welcome', r'$hierarchy'];
  final _pinChanges = StreamController<List<String>>.broadcast();
  bool mayPin = true;

  /// Whether we may delete others' messages, as moderators do.
  bool mayModerate = false;

  @override
  Stream<List<String>> watchPins({required String roomId}) async* {
    yield pins;
    yield* _pinChanges.stream;
  }

  @override
  Future<bool> canPin({required String roomId}) async => mayPin;

  @override
  Future<bool> canMentionRoom({required String roomId}) async => mayPin;

  @override
  Future<bool> canDeleteOthers({required String roomId}) async => mayModerate;

  @override
  Future<void> setPinned({required String roomId, required String eventId, required bool pinned}) async {
    pins = [...pins.where((p) => p != eventId), if (pinned) eventId];
    _pinChanges.add(pins);
  }

  @override
  Future<RoomTimeline> openPinnedTimeline({required String roomId, required TimelineKind kind}) async => FakeTimeline([
    for (final e in sampleTimeline())
      if (e case TimelineEntry_Event(field0: EventEntry(id: ItemId_Event(:final field0))) when pins.contains(field0)) e,
  ]);

  /// When each room (`room`) or thread (`room/root`) was last read, in
  /// milliseconds.
  final readAts = <String, int>{};

  @override
  Future<BigInt?> readAt({required String roomId, String? thread}) async =>
      switch (readAts[thread == null ? roomId : '$roomId/$thread']) {
        final ms? => BigInt.from(ms),
        null => null,
      };

  /// Threads we follow, as `room/root`.
  final followed = <String>{};

  @override
  Future<bool> threadFollowing({required String roomId, required String root}) async =>
      followed.contains('$roomId/$root');

  @override
  Future<void> setThreadFollowing({required String roomId, required String root, required bool follow}) async =>
      follow ? followed.add('$roomId/$root') : followed.remove('$roomId/$root');

  /// Mentions taken out of the inbox, by event ID.
  final dismissed = <String>[];

  @override
  Future<List<Mention>> mentions() async => [
    for (final m in sampleMentions)
      if (!dismissed.contains(m.message.eventId)) m,
  ];

  @override
  Future<bool> olderMentions() async => false;

  @override
  Future<void> dismissMention({required String eventId}) async => dismissed.add(eventId);

  @override
  Future<ServerLook> serverLook({required String serverId}) async => const ServerLook();

  /// Rooms and servers marked read, in order.
  final markedRead = <String>[];

  @override
  Future<List<UnreadRoom>> unreads() async => [
    for (final r in sampleUnreads)
      if (!markedRead.contains(r.roomId)) r,
  ];

  @override
  Future<void> markRoomsRead({required List<String> roomIds}) async => markedRead.addAll(roomIds);

  @override
  Future<void> markRead({required String roomId}) async => markedRead.add(roomId);

  final markedUnread = <String>[];

  @override
  Future<void> markUnread({required String roomId}) async => markedUnread.add(roomId);

  @override
  Future<void> markServerRead({required String spaceId}) async => markedRead.add(spaceId);

  @override
  void dispose() {}

  @override
  bool get isDisposed => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Serves `mxc://example.org/<name>` from `test/fixtures/<name>.png`.
class FixtureMedia implements MediaLoader {
  // Synchronous on purpose: real file IO never completes under the test's fake clock.
  Future<Uint8List> _file(String mxc) async {
    // A bare address, or one in a media source's JSON.
    final name = RegExp(r'mxc://[^/]+/([\w.-]+)').firstMatch(mxc)?.group(1) ?? mxc.split('/').last;
    return File('test/fixtures/$name.png').readAsBytesSync();
  }

  @override
  Future<Uint8List> thumbnail(String mxc, int size, {bool animated = false}) => _file(mxc);

  @override
  Future<Uint8List> attachment(String sourceJson, int? maxSize) => _file(sourceJson);

  @override
  Future<void> save(String sourceJson, String path, {void Function(int, int?)? onProgress}) async =>
      File(path).writeAsBytesSync(await _file(sourceJson));

  @override
  Future<LinkPreview?> linkPreview(String url) async => samplePreviews[url];

  @override
  Future<CodeCard?> codeCard(String url) async => sampleCodeCards[url];

  @override
  Future<PostCard?> postCard(String url) async => samplePostCards[url];

  @override
  Future<StreamSource?> stream(String sourceJson) async => null;
}
