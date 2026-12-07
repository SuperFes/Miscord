import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Which accounts signed in here take what's shared from other apps: all
/// of them unless turned off in Settings, a device setting.
abstract final class ShareAccounts {
  static const _key = 'share_off';

  /// The accounts (by [Accounts] ID) turned off.
  static final off = ValueNotifier<Set<String>>(const {});

  static bool takes(String account) => !off.value.contains(account);

  static Future<void> load() async {
    try {
      off.value = {...?(await SharedPreferences.getInstance()).getStringList(_key)};
    } catch (e) {
      debugPrint('share accounts: $e');
    }
  }

  static Future<void> set(String account, bool takes) async {
    off.value = takes ? ({...off.value}..remove(account)) : {...off.value, account};
    await (await SharedPreferences.getInstance()).setStringList(_key, off.value.toList());
  }
}
