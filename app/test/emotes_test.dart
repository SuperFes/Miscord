import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/timeline/emotes.dart';

void main() {
  test('a message can use every custom emoji, not stickers', () {
    const packs = [
      ImagePack(
        id: 'p',
        name: 'p',
        stateKey: '',
        images: [
          PackImage(shortcode: 'cat', url: 'mxc://x/cat', emoticon: true, sticker: false),
          PackImage(shortcode: 'sticker', url: 'mxc://x/s', emoticon: false, sticker: true),
        ],
      ),
    ];
    expect(emoticonUrls(packs), {'cat': 'mxc://x/cat'});
  });
}
