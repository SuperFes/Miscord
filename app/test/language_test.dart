import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/l10n.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/language_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the system\'s by default; one picked is kept, and one no longer translated goes back', () async {
    SharedPreferences.setMockInitialValues({});
    expect((await Language.load()).value, isNull);

    await (await Language.load()).set(const Locale('en'));
    expect((await Language.load()).value, const Locale('en'));

    SharedPreferences.setMockInitialValues({'language': 'xx'});
    expect((await Language.load()).value, isNull);
  });

  test('languages go by their own names', () {
    expect(languageName(const Locale('de')), 'Deutsch');
    expect(languageName(const Locale('pt', 'BR')), 'Português (Brasil)');
    expect(languageName(const Locale('pt', 'PT')), 'Português');
    expect(languageName(const Locale('qq')), 'qq');
  });

  testWidgets('picked in Settings, and the system\'s again', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final language = Language();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        localizationsDelegates: appLocalizations,
        supportedLocales: appLocales,
        home: Scaffold(body: LanguagePicker(language: language)),
      ),
    );
    expect(find.text('The system\'s'), findsOneWidget);
    await tester.tap(find.text('English').last);
    await tester.pump();
    expect(language.value, const Locale('en'));
    await tester.tap(find.byKey(const ValueKey('language-system')));
    await tester.pump();
    expect(language.value, isNull);
  });
}
