import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../l10n.dart';
import '../sound_schemes.dart';
import '../theme.dart';

/// Settings → Notifications → Sounds: the scheme Miscord's own sounds come
/// in, each to hear, and any one swapped for a file of the user's own.
class SoundSchemeSettings extends StatelessWidget {
  const SoundSchemeSettings({super.key, this.pick, this.preview = previewSound});

  /// Overrides for tests: picking a sound file, and playing a sound.
  final Future<({Uint8List data, String name})?> Function()? pick;
  final void Function(MiscordSound sound, {SoundScheme? scheme}) preview;

  Future<({Uint8List data, String name})?> _pickFile(BuildContext context) async {
    if (pick case final pick?) return pick();
    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(
          label: context.l.sounds,
          extensions: const ['mp3', 'ogg', 'oga', 'flac', 'wav', 'm4a', 'aac'],
          mimeTypes: const ['audio/*'],
        ),
      ],
    );
    if (file == null) return null;
    return (data: await file.readAsBytes(), name: file.name);
  }

  Future<void> _useOwn(BuildContext context, MiscordSound sound) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final file = await _pickFile(context);
    if (file == null) return;
    try {
      await useOwnSound(sound, file.data, file.name);
    } catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(words.couldntUseThatSound(errorText(e)))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: Listenable.merge([soundScheme, ownSounds]),
      builder: (context, _) {
        final scheme = soundScheme.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.l.sounds,
              style: TextStyle(color: c.text, fontWeight: FontWeight.w600, fontSize: 16),
            ),
            const SizedBox(height: 4),
            Text(
              !Platform.isLinux ? context.l.soundSchemeIntroOthers : context.l.soundSchemeIntroLinux,
              style: TextStyle(color: c.textMuted, height: 1.4),
            ),
            const SizedBox(height: 8),
            RadioGroup<SoundScheme>(
              groupValue: scheme,
              onChanged: (s) {
                if (s != null) chooseSoundScheme(s);
              },
              child: Column(
                children: [
                  for (final s in SoundScheme.values)
                    RadioListTile<SoundScheme>(
                      value: s,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        s.label,
                        style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                      ),
                      subtitle: Text(s.detail, style: TextStyle(color: c.textMuted, height: 1.3)),
                      secondary: s == SoundScheme.silent
                          ? null
                          : IconButton(
                              tooltip: context.l.hearScheme(s.label),
                              icon: Icon(Icons.play_arrow_rounded, color: c.textMuted),
                              onPressed: () => preview(MiscordSound.joined, scheme: s),
                            ),
                    ),
                ],
              ),
            ),
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                title: Text(
                  context.l.eachSound,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                ),
                subtitle: Text(context.l.eachSoundDetail, style: TextStyle(color: c.textMuted)),
                children: [
                  for (final sound in MiscordSound.values)
                    if (!sound.isNotification || Platform.isLinux) _SoundRow(sound: sound, settings: this),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SoundRow extends StatelessWidget {
  const _SoundRow({required this.sound, required this.settings});

  final MiscordSound sound;
  final SoundSchemeSettings settings;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final own = ownSounds.value.contains(sound);
    final desktop = desktopsOwn(sound);
    final silent = !own && soundScheme.value == SoundScheme.silent && sound != MiscordSound.ringing;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(sound.label, style: TextStyle(color: c.text)),
      subtitle: Text(
        own
            ? context.l.yourOwnSound
            : desktop
            ? context.l.yourDesktopsSound
            : silent
            ? context.l.soundSchemeSilent
            : soundScheme.value == SoundScheme.silent
            ? SoundScheme.classic.label
            : soundScheme.value.label,
        style: TextStyle(color: c.textMuted),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!desktop && !silent)
            IconButton(
              tooltip: context.l.hearScheme(sound.label),
              icon: Icon(Icons.play_arrow_rounded, color: c.textMuted),
              onPressed: () => settings.preview(sound),
            ),
          if (own)
            IconButton(
              tooltip: context.l.backToTheSchemesSound,
              icon: Icon(Icons.undo_rounded, color: c.textMuted),
              onPressed: () => dropOwnSound(sound),
            ),
          TextButton(
            onPressed: () => settings._useOwn(context, sound),
            child: Text(own ? context.l.changeOwnSound : context.l.useYourOwnSound),
          ),
        ],
      ),
    );
  }
}
