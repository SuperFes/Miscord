import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/sailfish.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

void main() {
  late Directory temp;
  late SailfishShare share;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('sailfish-share');
    share = SailfishShare(temporary: () async => temp);
  });
  tearDown(() => temp.deleteSync(recursive: true));

  test('text goes as text, a link on its own as a link', () async {
    expect(await share.shareRequest(ShareParams(text: 'hello', subject: 'Joseph')), {
      'text': 'hello',
      'name': 'Joseph',
      'mimeType': 'text/plain',
      'title': 'Joseph',
    });
    final link = await share.shareRequest(ShareParams(uri: Uri.parse('https://miscord.me/')));
    expect(link?['text'], 'https://miscord.me/');
    expect(link?['mimeType'], 'text/x-url');
    expect(await share.shareRequest(ShareParams(text: '')), isNull);
  });

  test('files go by their paths, renamed or written out when they must be', () async {
    final photo = File('${temp.path}/photo.jpg')..writeAsStringSync('x');
    final same = await share.shareRequest(ShareParams(files: [XFile(photo.path)]));
    expect(same?['files'], [photo.path]);
    expect(same?['mimeType'], 'image/jpeg');

    final renamed = await share.shareRequest(ShareParams(files: [XFile(photo.path)], fileNameOverrides: ['cat.jpg']));
    final renamedPath = (renamed?['files'] as List).single as String;
    expect(renamedPath, endsWith('/cat.jpg'));
    expect(File(renamedPath).readAsStringSync(), 'x');

    final made = await share.shareRequest(
      ShareParams(
        files: [
          XFile.fromData(Uint8List.fromList([1, 2]), name: 'clip.png', mimeType: 'image/png'),
          XFile(photo.path),
        ],
      ),
    );
    final paths = (made?['files'] as List).cast<String>();
    expect(File(paths.first).readAsBytesSync(), [1, 2]);
    expect(made?['mimeType'], 'image/*', reason: 'a png and a jpeg are both pictures');
  });
}
