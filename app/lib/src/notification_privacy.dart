import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n.dart';

/// What a message's notification says.
enum NotificationContent {
  /// Who wrote, where, and what they said.
  all,

  /// Who wrote and where, not what: "New message".
  sender,

  /// Only that something came: "New message", from Miscord.
  nothing;

  const NotificationContent();

  String get label => switch (this) {
    NotificationContent.all => words.whoWhereAndWhatTheySaid,
    NotificationContent.sender => words.whoAndWhereNotWhat,
    NotificationContent.nothing => words.onlyThatTheresSomethingNew,
  };

  /// How a notification looks with it.
  String get example => switch (this) {
    NotificationContent.all => words.kaiGeneralNerdHavenSeeYou,
    NotificationContent.sender => words.kaiGeneralNerdHavenNewMessage,
    NotificationContent.nothing => words.miscordNewMessage,
  };
}

/// How much notifications give away, for people looking over your
/// shoulder or at a phone on the table. Kept on this device.
@immutable
class NotificationPrivacy {
  const NotificationPrivacy({this.content = NotificationContent.all, this.hideOnLockScreen = false});

  final NotificationContent content;

  /// Message notifications stay off the lock screen (Android), showing
  /// once it's unlocked.
  final bool hideOnLockScreen;

  static const _contentKey = 'notify.privacy.content';
  static const _lockScreenKey = 'notify.privacy.hideOnLockScreen';

  /// What stands in for a message's text.
  static String get hiddenBody => words.newMessage;

  /// What stands in for a sender's name, and the title with nothing shown.
  static const hiddenTitle = 'Miscord';

  NotificationPrivacy copyWith({NotificationContent? content, bool? hideOnLockScreen}) => NotificationPrivacy(
    content: content ?? this.content,
    hideOnLockScreen: hideOnLockScreen ?? this.hideOnLockScreen,
  );

  static Future<NotificationPrivacy> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // A background check runs in its own isolate; see what the app saved.
      await prefs.reload();
      final content = NotificationContent.values.asNameMap()[prefs.getString(_contentKey)];
      return NotificationPrivacy(
        content: content ?? NotificationContent.all,
        hideOnLockScreen: prefs.getBool(_lockScreenKey) ?? false,
      );
    } catch (e) {
      debugPrint('notification privacy: $e');
      return const NotificationPrivacy();
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_contentKey, content.name);
    await prefs.setBool(_lockScreenKey, hideOnLockScreen);
  }

  @override
  bool operator ==(Object other) =>
      other is NotificationPrivacy && other.content == content && other.hideOnLockScreen == hideOnLockScreen;

  @override
  int get hashCode => Object.hash(content, hideOnLockScreen);
}
