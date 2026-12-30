import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

import 'l10n.dart';
import 'theme.dart';

/// The pages of Settings, as search opens them.
enum SettingsPlace {
  profile,
  emoji,
  scanCode,
  activity,
  away,
  chatApps,
  security,
  appearance,
  language,
  notifications,
  privacy,
  streamer,
  dataSaver,
  proxy,
  voice,
  readAloud,
  startup,
  desktop,
  messages,
  troubleshooting,
  about,
}

/// A setting search finds: what it's called on its page, which [place]
/// that is, and the section it's under there.
class SettingsEntry {
  const SettingsEntry(this.place, this.title, {this.section});

  final SettingsPlace place;
  final String Function(L l) title;

  /// The heading it's under, when that helps tell it from another.
  final String Function(L l)? section;
}

String _devices(L _) => 'Devices';
String _attenuation(L _) => 'Attenuation';
String _video(L _) => 'Video';
String _sounds(L _) => 'Sounds';
String _defaults(L _) => 'Defaults';
String _linkPreviews(L l) => l.linkPreviews;
String _trayHeading(L l) => l.systemTray;
String _calls(L _) => 'Calls';

/// Every setting search finds, page by page in the order they show. The
/// titles are the same strings the pages show, so a translated Miscord
/// searches in its own language, and a found one is pointed out by them.
/// `settings_search_test.dart` checks each page's titles are here.
final List<SettingsEntry> settingsEntries = [
  // Activity.
  SettingsEntry(SettingsPlace.activity, (l) => l.shareWhatYourePlaying),
  SettingsEntry(SettingsPlace.activity, (l) => l.hearGamesWhileDiscordIsOpen),
  SettingsEntry(SettingsPlace.activity, (l) => l.serversYouChoose),
  SettingsEntry(SettingsPlace.activity, (l) => l.addAGame),
  SettingsEntry(SettingsPlace.activity, (l) => l.underYourName),
  SettingsEntry(SettingsPlace.activity, (l) => l.listenbrainz),
  SettingsEntry(SettingsPlace.activity, (l) => l.lastFm),
  SettingsEntry(SettingsPlace.activity, (l) => l.showWhatYourScrobblerSays),
  // Out of office.
  SettingsEntry(SettingsPlace.away, (l) => l.imOutOfOffice),
  SettingsEntry(SettingsPlace.away, (l) => l.sayItInMyStatus),
  SettingsEntry(SettingsPlace.away, (l) => l.calendarLink),
  SettingsEntry(SettingsPlace.away, (l) => l.sayImInAMeeting),
  // Account security.
  SettingsEntry(SettingsPlace.security, (l) => l.sessions),
  SettingsEntry(SettingsPlace.security, (l) => l.secureBackup),
  SettingsEntry(SettingsPlace.security, (l) => l.yourData),
  SettingsEntry(SettingsPlace.security, (l) => l.account),
  SettingsEntry(SettingsPlace.security, (l) => l.deleteAccount),
  // Appearance.
  SettingsEntry(SettingsPlace.appearance, (_) => 'Theme'),
  SettingsEntry(SettingsPlace.appearance, (l) => l.syncWithDesktop),
  SettingsEntry(SettingsPlace.appearance, (l) => l.addThemeFile),
  SettingsEntry(SettingsPlace.appearance, (l) => l.accentColour2),
  SettingsEntry(SettingsPlace.appearance, (l) => l.appIcon),
  SettingsEntry(SettingsPlace.appearance, (_) => 'Shapes'),
  SettingsEntry(SettingsPlace.appearance, (l) => l.messageHeader),
  SettingsEntry(SettingsPlace.appearance, (l) => l.chatTextSize),
  SettingsEntry(SettingsPlace.appearance, (l) => l.spaceBetweenMessageGroups),
  SettingsEntry(SettingsPlace.appearance, (l) => l.emoji),
  SettingsEntry(SettingsPlace.appearance, (l) => l.otherPeoplesFlair),
  SettingsEntry(SettingsPlace.appearance, (_) => 'Accessibility'),
  SettingsEntry(SettingsPlace.appearance, (l) => l.saturation),
  SettingsEntry(SettingsPlace.appearance, (l) => l.reduceMotion),
  SettingsEntry(SettingsPlace.appearance, (l) => l.messageEffects),
  SettingsEntry(SettingsPlace.appearance, (l) => l.channelBackgrounds),
  SettingsEntry(SettingsPlace.appearance, (l) => l.windowTitle),
  // Notifications.
  SettingsEntry(SettingsPlace.notifications, (l) => l.whenMiscordIsClosed),
  SettingsEntry(SettingsPlace.notifications, (l) => l.distributor),
  SettingsEntry(SettingsPlace.notifications, (l) => l.allowFullScreenCalls),
  SettingsEntry(SettingsPlace.notifications, (l) => l.directMessages, section: _defaults),
  SettingsEntry(SettingsPlace.notifications, (l) => l.groupDmsAndChannels, section: _defaults),
  SettingsEntry(SettingsPlace.notifications, (l) => l.howOften),
  SettingsEntry(SettingsPlace.notifications, (_) => 'Keywords'),
  SettingsEntry(SettingsPlace.notifications, (_) => 'VIPs'),
  SettingsEntry(SettingsPlace.notifications, (l) => l.quietWhileImAtTheComputer),
  SettingsEntry(SettingsPlace.notifications, (l) => l.keepMessagesOffTheLockScreen),
  SettingsEntry(SettingsPlace.notifications, (l) => l.quietHours),
  // Privacy.
  SettingsEntry(SettingsPlace.privacy, (l) => l.appLock),
  SettingsEntry(SettingsPlace.privacy, (l) => l.unlockWithFingerprintOrFace),
  SettingsEntry(SettingsPlace.privacy, (l) => l.screenSecurity),
  SettingsEntry(SettingsPlace.privacy, (l) => l.incognitoKeyboard),
  SettingsEntry(SettingsPlace.privacy, (l) => l.blurPicturesFromStrangers),
  SettingsEntry(SettingsPlace.privacy, (l) => l.sendReadReceipts),
  SettingsEntry(SettingsPlace.privacy, (l) => l.showReadReceipts),
  SettingsEntry(SettingsPlace.privacy, (l) => l.showWhenYoureTyping),
  SettingsEntry(SettingsPlace.privacy, (l) => l.searchGifsOn),
  SettingsEntry(SettingsPlace.privacy, (l) => l.linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.cardsForLinksToCode, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.checkLinkedAccounts, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.playLinkedVideosAndSongs, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.playVideosInPostsByThemselves, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.blueskyPosts, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.fediversePostsMastodonLemmyMisskeyPixelfed, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.streamableVideos, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.youtubeVimeoTiktokTwitchMedalSpotify, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.embedSitesEach, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.xTwitterPosts, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.instagramPosts, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.tumblrPosts, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.pinterestDeviantartAndPixiv, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.gameStores, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.appStores, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.redditAppId, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.imgurClientId, section: _linkPreviews),
  SettingsEntry(SettingsPlace.privacy, (l) => l.whoCanInviteYou),
  SettingsEntry(SettingsPlace.privacy, (_) => 'Encryption'),
  SettingsEntry(SettingsPlace.privacy, (l) => l.onlySessionsTheirOwnersVerified),
  SettingsEntry(SettingsPlace.privacy, (l) => l.blockedPeople),
  SettingsEntry(SettingsPlace.privacy, (l) => l.historyForNewcomers),
  // Streamer mode.
  SettingsEntry(SettingsPlace.streamer, (l) => l.streamerMode),
  SettingsEntry(SettingsPlace.streamer, (l) => l.whenYouShareYourScreen),
  SettingsEntry(SettingsPlace.streamer, (l) => l.whenAStreamingAppIsRunning),
  SettingsEntry(SettingsPlace.streamer, (l) => l.askFirst),
  SettingsEntry(SettingsPlace.streamer, (l) => l.hidePersonalInformation),
  SettingsEntry(SettingsPlace.streamer, (l) => l.hideLinks),
  SettingsEntry(SettingsPlace.streamer, (l) => l.hideMessagePreviews),
  SettingsEntry(SettingsPlace.streamer, (l) => l.noNotifications),
  // Data saver.
  SettingsEntry(SettingsPlace.dataSaver, (l) => l.dataSaver),
  SettingsEntry(SettingsPlace.dataSaver, (l) => l.onMobileData),
  // Proxy.
  SettingsEntry(SettingsPlace.proxy, (l) => l.anotherProxy),
  SettingsEntry(SettingsPlace.proxy, (l) => l.letCallsConnectDirectly),
  // Voice & Video.
  SettingsEntry(SettingsPlace.voice, (l) => l.inputDevice, section: _devices),
  SettingsEntry(SettingsPlace.voice, (l) => l.outputDevice, section: _devices),
  SettingsEntry(SettingsPlace.voice, (l) => l.inputVolume, section: _devices),
  SettingsEntry(SettingsPlace.voice, (l) => l.outputVolume, section: _devices),
  SettingsEntry(SettingsPlace.voice, (l) => l.micTest),
  SettingsEntry(SettingsPlace.voice, (l) => l.inputMode),
  SettingsEntry(SettingsPlace.voice, (l) => l.pushToTalk),
  SettingsEntry(SettingsPlace.voice, (l) => l.inputSensitivity),
  SettingsEntry(SettingsPlace.voice, (l) => l.musicMode),
  SettingsEntry(SettingsPlace.voice, (l) => l.noiseSuppression),
  SettingsEntry(SettingsPlace.voice, (l) => l.reduceRumbleAndPops),
  SettingsEntry(SettingsPlace.voice, (l) => l.echoCancellation),
  SettingsEntry(SettingsPlace.voice, (l) => l.automaticGainControl),
  SettingsEntry(SettingsPlace.voice, (l) => l.whenOthersSpeak, section: _attenuation),
  SettingsEntry(SettingsPlace.voice, (l) => l.whenISpeak, section: _attenuation),
  SettingsEntry(SettingsPlace.voice, (l) => l.camera, section: _video),
  SettingsEntry(SettingsPlace.voice, (l) => l.cameraBackground, section: _video),
  SettingsEntry(SettingsPlace.voice, (l) => l.joinWhenIOpenAVoiceChannel),
  SettingsEntry(SettingsPlace.voice, (l) => l.callSounds, section: _sounds),
  SettingsEntry(SettingsPlace.voice, (l) => l.hearSoundboards, section: _sounds),
  SettingsEntry(SettingsPlace.voice, (l) => l.keepClips, section: _sounds),
  SettingsEntry(SettingsPlace.voice, (l) => l.entranceSound, section: _sounds),
  // Read aloud.
  SettingsEntry(SettingsPlace.readAloud, (l) => l.readAloud),
  SettingsEntry(SettingsPlace.readAloud, (l) => l.readTtsMessages),
  SettingsEntry(SettingsPlace.readAloud, (l) => l.sayWhoSentIt),
  SettingsEntry(SettingsPlace.readAloud, (l) => l.speakingRate),
  // Startup & tray.
  SettingsEntry(SettingsPlace.startup, (l) => l.openMiscordWhenYouLogIn),
  SettingsEntry(SettingsPlace.startup, (l) => l.startInTheTray),
  SettingsEntry(SettingsPlace.startup, (l) => l.closeToTheTray, section: _trayHeading),
  // Desktop.
  SettingsEntry(SettingsPlace.desktop, (l) => l.letProgramsHereControlMiscord),
  SettingsEntry(SettingsPlace.desktop, (l) => l.findRoomsFromPlasmasSearch),
  SettingsEntry(SettingsPlace.desktop, (l) => l.stayAwakeDuringCalls, section: _calls),
  SettingsEntry(SettingsPlace.desktop, (l) => l.showInTheMediaControls, section: _calls),
  SettingsEntry(SettingsPlace.desktop, (l) => l.yourPhonesCalls),
  SettingsEntry(SettingsPlace.desktop, (l) => l.putPlasmasOnWithOurs),
  SettingsEntry(SettingsPlace.desktop, (l) => l.idleWhenTheScreenLocks),
  // Messages.
  SettingsEntry(SettingsPlace.messages, (l) => l.sendSmallerPictures),
  SettingsEntry(SettingsPlace.messages, (_) => 'Downloads'),
  SettingsEntry(SettingsPlace.messages, (l) => l.checkSpelling),
  SettingsEntry(SettingsPlace.messages, (l) => l.checkGrammar),
  // About.
  SettingsEntry(SettingsPlace.about, (l) => l.changelog),
  SettingsEntry(SettingsPlace.about, (l) => l.sourceCode),
  SettingsEntry(SettingsPlace.about, (l) => l.reportAProblem),
  SettingsEntry(SettingsPlace.about, (l) => l.openSourceLicences),
];

/// A page as Settings lists it: its name, what's on it, and how it opens.
class SettingsPlaceInfo {
  const SettingsPlaceInfo({required this.icon, required this.title, required this.subtitle, required this.open});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback open;
}

/// One thing search found: a page, or a setting on one.
class SettingsHit {
  const SettingsHit({required this.place, required this.title, this.section});

  final SettingsPlace place;

  /// The setting's title; null for the page itself.
  final String? title;
  final String? section;
}

String _fold(String s) => s.toLowerCase().replaceAll(RegExp(r"[’'`]"), '');

Iterable<String> _words(String s) =>
    _fold(s).split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)).where((w) => w.isNotEmpty);

/// How well [text] matches every word of [query], each the start of one of
/// its words: lower is better, null for not at all.
int? _score(String text, List<String> query) {
  final words = _words(text).toList();
  if (words.isEmpty) return null;
  for (final q in query) {
    if (!words.any((w) => w.startsWith(q))) return null;
  }
  // Starting with what's typed comes first.
  return words.first.startsWith(query.first) ? 0 : 1;
}

/// What [query] finds among [places] (those this device shows): pages by
/// their names and what they hold, then settings by their titles and the
/// page they're on, best first.
List<SettingsHit> searchSettings(L l, String query, Map<SettingsPlace, SettingsPlaceInfo> places) {
  final words = _words(query).toList();
  if (words.isEmpty) return const [];
  final pages = <(int, SettingsHit)>[];
  for (final MapEntry(key: place, value: info) in places.entries) {
    final score = _score(info.title, words) ?? (_score(info.subtitle, words) == null ? null : 2);
    if (score != null) pages.add((score, SettingsHit(place: place, title: null)));
  }
  final settings = <(int, SettingsHit)>[];
  for (final entry in settingsEntries) {
    final info = places[entry.place];
    if (info == null) continue;
    final title = entry.title(l);
    final section = entry.section?.call(l);
    final score = _score(title, words) ?? (_score('$title ${section ?? ''} ${info.title}', words) == null ? null : 2);
    if (score != null) settings.add((score, SettingsHit(place: entry.place, title: title, section: section)));
  }
  // Best match first; for one as good, pages, then the order they show.
  final all = [...pages, ...settings];
  final order = [for (var i = 0; i < all.length; i++) i]
    ..sort((a, b) {
      final by = all[a].$1.compareTo(all[b].$1);
      return by != 0 ? by : a.compareTo(b);
    });
  return [for (final i in order) all[i].$2];
}

/// Once the page that's opening shows, scrolls to the setting called
/// [title] on it and points it out for a moment. Nothing if it isn't there
/// (one this device doesn't have, say).
Future<void> revealSetting(String title, {int frames = 90}) async {
  final want = _fold(title.trim());
  for (var i = 0; i < frames; i++) {
    await SchedulerBinding.instance.endOfFrame;
    final found = _find(want);
    if (found == null) continue;
    final target = _tileAround(found);
    if (!target.mounted) return;
    final still = MediaQuery.maybeDisableAnimationsOf(target) ?? false;
    await Scrollable.ensureVisible(
      target,
      alignment: 0.3,
      duration: still ? Duration.zero : const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
    if (target.mounted) _pointAt(target, still: still);
    return;
  }
}

/// The text [want] says on the page in front, once it's done coming in.
Element? _find(String want) {
  Element? found;
  void visit(Element e) {
    if (found != null) return;
    final w = e.widget;
    if (w is RichText && _fold(w.text.toPlainText().trim()) == want) {
      final route = ModalRoute.of(e);
      if (route == null || (route.isCurrent && (route.animation?.isCompleted ?? true))) {
        found = e;
        return;
      }
    }
    e.visitChildElements(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildElements(visit);
  return found;
}

/// The row [text] is the title of, or the text itself.
Element _tileAround(Element text) {
  Element? tile;
  var depth = 0;
  text.visitAncestorElements((e) {
    final w = e.widget;
    if (w is ListTile || w is SwitchListTile || w is CheckboxListTile || w is RadioListTile) {
      tile = e;
      return false;
    }
    return ++depth < 12;
  });
  return tile ?? text;
}

void _pointAt(Element target, {required bool still}) {
  final box = target.findRenderObject();
  final overlay = Overlay.maybeOf(target);
  if (box is! RenderBox || !box.hasSize || overlay == null) return;
  final overlayBox = overlay.context.findRenderObject();
  if (overlayBox is! RenderBox) return;
  final rect = box.localToGlobal(Offset.zero, ancestor: overlayBox) & box.size;
  final c = target.colors;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned.fromRect(
      rect: rect.inflate(4),
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          key: const ValueKey('setting-found'),
          tween: Tween(begin: 1, end: 0),
          duration: Duration(milliseconds: still ? 2000 : 1600),
          curve: still ? const Threshold(0.99) : const Interval(0.5, 1, curve: Curves.easeOut),
          onEnd: () => entry.remove(),
          builder: (_, t, _) => Opacity(
            opacity: t,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c.accent.withValues(alpha: 0.14),
                border: Border.all(color: c.accent, width: 2),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
}
