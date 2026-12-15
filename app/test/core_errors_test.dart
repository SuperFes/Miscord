import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/core_errors.dart';
import 'package:miscord/src/errors.dart';

void main() {
  test('every fixed message the core can show has the app\'s words', () {
    final said = RegExp(r'Invalid\(\s*"((?:[^"\\]|\\.)*)"\s*\.(?:into|to_owned|to_string)\(\)\s*\)');
    final missing = <String>{};
    for (final file in Directory('../core/crates').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.rs')) continue;
      for (final m in said.allMatches(file.readAsStringSync())) {
        final text = m.group(1)!.replaceAll(r'\"', '"');
        if (!coreErrors.containsKey(text)) missing.add('$text (${file.path})');
      }
    }
    expect(missing, isEmpty, reason: 'add them to lib/src/core_errors.dart and lib/l10n/app_en.arb');
  });

  test('the core\'s message is said in the app\'s words, after our own prefix too', () {
    expect(errorText(Exception('Only messages can be forwarded.')), 'Only messages can be forwarded.');
    expect(
      friendlyText('Couldn\'t forward it: Only messages can be forwarded.'),
      'Couldn\'t forward it: Only messages can be forwarded.',
    );
    expect(errorText(Exception('that event is gone')), 'That event is gone.');
  });
}
