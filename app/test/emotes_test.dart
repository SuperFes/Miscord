import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/timeline/emotes.dart';

void main() {
  test('custom emoji are read from HTML bodies', () {
    final emotes = htmlEmotes(
      'hi <img data-mx-emoticon height="32" src="mxc://x/cat" alt=":blob&amp;cat:" /> '
      '<img src="mxc://x/photo" alt="a photo"> <img data-mx-emoticon src="https://x/no" alt=":web:">'
      "<img data-mx-emoticon src='mxc://x/t' title=':titled:'>",
    );
    expect(emotes, [(alt: ':blob&cat:', url: 'mxc://x/cat'), (alt: ':titled:', url: 'mxc://x/t')]);
    expect(htmlEmotes(null), isEmpty);
  });

  test('messages of only custom emoji and emoji are big', () {
    const cat = (alt: ':cat:', url: 'mxc://x/cat');
    expect(onlyEmotes(':cat: :cat: 🎉', [cat]), isTrue);
    expect(onlyEmotes('ship it :cat:', [cat]), isFalse);
    expect(onlyEmotes('🎉', []), isFalse, reason: 'plain emoji are the SDK\'s call');
  });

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
