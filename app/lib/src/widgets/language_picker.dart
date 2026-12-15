/// Settings → Language: the system's, or one Miscord has words in.
library;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n.dart';
import '../theme.dart';

/// Where the app's words are translated, by anyone who'd like to.
final translateUrl = Uri.parse('https://hosted.weblate.org/projects/miscord/');

class LanguagePicker extends StatelessWidget {
  const LanguagePicker({super.key, required this.language});

  final Language language;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: language,
      builder: (context, _) {
        final system = Localizations.localeOf(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RadioGroup<String>(
              groupValue: language.value?.toLanguageTag() ?? '',
              onChanged: (tag) {
                final picked = appLocales.where((l) => l.toLanguageTag() == tag).firstOrNull;
                language.set(picked);
              },
              child: Column(
                children: [
                  RadioListTile<String>(
                    key: const ValueKey('language-system'),
                    contentPadding: EdgeInsets.zero,
                    value: '',
                    title: Text(context.l.languageSystem, style: TextStyle(color: c.text)),
                    subtitle: Text(languageName(system), style: TextStyle(color: c.textMuted)),
                  ),
                  for (final locale in appLocales)
                    RadioListTile<String>(
                      key: ValueKey('language-${locale.toLanguageTag()}'),
                      contentPadding: EdgeInsets.zero,
                      value: locale.toLanguageTag(),
                      title: Text(languageName(locale), style: TextStyle(color: c.text)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(context.l.languageHelp, style: TextStyle(color: c.textMuted, height: 1.3)),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => launchUrl(translateUrl, mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.translate_rounded, size: 18),
              label: Text(context.l.languageTranslate),
            ),
          ],
        );
      },
    );
  }
}
