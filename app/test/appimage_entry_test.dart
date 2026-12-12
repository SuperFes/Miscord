import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/app_icon.dart';
import 'package:miscord/src/appimage_entry.dart';

const _template = '''[Desktop Entry]
Type=Application
Name=Miscord
Exec=miscord %U
Icon=app.miscord.miscord
MimeType=x-scheme-handler/matrix;
''';

void main() {
  test("the launcher's right-click actions start the AppImage too, with their own icons", () {
    const template = '''$_template
Actions=mute;

[Desktop Action mute]
Name=Mute or Unmute
Icon=microphone-sensitivity-muted
Exec=miscord ctl mute toggle
''';
    final entry = AppImageEntry.entryFor(template, image: '/apps/Miscord.AppImage');
    expect(entry, contains('Exec="/apps/Miscord.AppImage" ctl mute toggle\n'));
    expect('${AppImageEntry.marker}='.allMatches(entry).length, 1);
    final picked = LinuxAppIcon.withIcon(entry, '/icons/poster.png', AppIcon.values.last, theirs: true);
    expect(picked, contains('Icon=/icons/poster.png'));
    final standard = LinuxAppIcon.withoutIcon(picked);
    expect(standard, contains('Icon=app.miscord.miscord'));
    expect(standard, contains('Icon=microphone-sensitivity-muted'));
    expect(picked, contains('Icon=microphone-sensitivity-muted'));
  });

  test('the AppImage\'s own entry, starting the AppImage wherever it is', () {
    final entry = AppImageEntry.entryFor(_template, image: '/home/sam/Apps/Miscord "new".AppImage');
    expect(entry, contains('Exec="/home/sam/Apps/Miscord \\"new\\".AppImage" %U\n'));
    expect(entry, contains('${AppImageEntry.marker}=true'));
    expect(entry, contains('Icon=app.miscord.miscord'));
    expect(entry, contains('MimeType=x-scheme-handler/matrix;'));
    expect(AppImageEntry.isOurs(entry), isTrue);
    expect(AppImageEntry.isOurs('[Desktop Entry]\nExec=/opt/x\n'), isFalse, reason: 'someone else\'s');
  });

  test('an icon chosen in Settings stays, and going back to the standard one keeps the entry', () {
    const picked =
        '''[Desktop Entry]
${LinuxAppIcon.marker}=poster
Type=Application
Name=Miscord
Exec="/old/place/miscord" %U
Icon=/home/sam/.local/share/miscord/icons/poster.png
''';
    final entry = AppImageEntry.entryFor(_template, image: '/apps/Miscord.AppImage', old: picked);
    expect(entry, contains('Icon=/home/sam/.local/share/miscord/icons/poster.png'));
    expect(entry, contains('${LinuxAppIcon.marker}=poster'));
    expect(entry, contains('Exec="/apps/Miscord.AppImage" %U'));
    expect('${LinuxAppIcon.marker}='.allMatches(entry).length, 1, reason: 'marked once');
    final standard = LinuxAppIcon.withoutIcon(entry);
    expect(standard, isNotNull);
    expect(standard, contains('Icon=app.miscord.miscord'));
    expect(standard, contains(AppImageEntry.marker), reason: 'still the AppImage\'s entry');
  });

  test('written from the AppImage, but never over an entry that isn\'t ours', () async {
    final home = await Directory.systemTemp.createTemp('entry');
    addTearDown(() => home.delete(recursive: true));
    final appDir = Directory('${home.path}/appdir');
    await Directory('${appDir.path}/usr/share/icons/hicolor/512x512/apps').create(recursive: true);
    await File('${appDir.path}/${AppImageEntry.desktopId}').writeAsString(_template);
    await File('${appDir.path}/usr/share/icons/hicolor/512x512/apps/app.miscord.miscord.png').writeAsBytes([1, 2, 3]);
    final env = {'HOME': home.path, 'APPIMAGE': '${home.path}/Miscord.AppImage', 'APPDIR': appDir.path};

    final entries = AppImageEntry(environment: env);
    await entries.refresh();
    expect(await entries.file.readAsString(), contains('Exec="${home.path}/Miscord.AppImage" %U'));
    expect(await File('${home.path}/.local/share/icons/hicolor/512x512/apps/app.miscord.miscord.png').exists(), isTrue);

    // Moved: the entry follows.
    await AppImageEntry(environment: {...env, 'APPIMAGE': '/elsewhere/Miscord.AppImage'}).refresh();
    expect(await entries.file.readAsString(), contains('Exec="/elsewhere/Miscord.AppImage" %U'));

    const theirs = '[Desktop Entry]\nName=My Miscord\nExec=/opt/miscord\n';
    await entries.file.writeAsString(theirs);
    await entries.refresh();
    expect(await entries.file.readAsString(), theirs);

    // Not an AppImage: nothing.
    await entries.file.delete();
    await AppImageEntry(environment: {'HOME': home.path}).refresh();
    expect(await entries.file.exists(), isFalse);
  });
}
