// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class LEn extends L {
  LEn([String locale = 'en']) : super(locale);

  @override
  String get languageSystem => 'The system\'s';

  @override
  String get language => 'Language';

  @override
  String get languageSubtitle => 'The system\'s, or one you pick';

  @override
  String get languageHelp =>
      'Miscord\'s words are translated by the people who use it. Missing words show in English.';

  @override
  String get languageTranslate => 'Help translate Miscord';
}
