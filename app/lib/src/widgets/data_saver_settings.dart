import 'package:material_ui/material_ui.dart';

import '../data_saver.dart';
import '../l10n.dart';
import '../theme.dart';

/// Settings → Data saver: off, on mobile data, or always, and whether it's
/// saving now.
class DataSaverSettings extends StatelessWidget {
  DataSaverSettings({super.key, DataSaver? saver}) : saver = saver ?? DataSaver.instance;

  final DataSaver saver;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: saver,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.l.dataSaverExplained, style: TextStyle(color: c.textMuted, height: 1.3)),
          const SizedBox(height: 12),
          RadioGroup<DataSaverWhen>(
            groupValue: saver.when,
            onChanged: (when) {
              if (when != null) saver.set(when);
            },
            child: Column(
              children: [
                for (final when in DataSaverWhen.values)
                  RadioListTile<DataSaverWhen>(
                    key: ValueKey('data-saver-${when.name}'),
                    contentPadding: EdgeInsets.zero,
                    value: when,
                    title: Text(
                      when.label,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                    ),
                  ),
              ],
            ),
          ),
          if (saver.when == DataSaverWhen.metered)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                switch (saver.metered) {
                  true => context.l.dataSaverIsOnNow,
                  false => context.l.dataSaverNotMetered,
                  null => context.l.dataSaverCantTell,
                },
                key: const ValueKey('data-saver-now'),
                style: TextStyle(color: c.textMuted, fontSize: 13, height: 1.3),
              ),
            ),
        ],
      ),
    );
  }
}
