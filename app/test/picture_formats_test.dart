import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/picture_formats.dart';

void main() {
  test('pictures of any format are taken, by name', () {
    for (final name in ['a.png', 'b.JPG', 'photo.heic', 'c.avif', 'd.jxl', 'scan.tiff', 'e.qoi', 'f.webp']) {
      expect(isPictureName(name), isTrue, reason: name);
    }
    for (final name in ['notes.txt', 'clip.mp4', 'pack.zip', 'png']) {
      expect(isPictureName(name), isFalse, reason: name);
    }
    expect(pictureTypes().mimeTypes, contains('image/*'));
  });

  test('what Flutter draws itself is told apart by its first bytes', () {
    Uint8List bytes(List<int> b) => Uint8List.fromList([...b, ...List.filled(16, 0)]);
    expect(drawnAsIs(bytes([0x89, 0x50, 0x4E, 0x47])), isTrue);
    expect(drawnAsIs(bytes([0xFF, 0xD8, 0xFF, 0xE0])), isTrue);
    expect(drawnAsIs(bytes('GIF89a'.codeUnits)), isTrue);
    expect(drawnAsIs(bytes([...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits])), isTrue);
    // An AVIF: an ISO box, "ftypavif".
    expect(drawnAsIs(bytes([0, 0, 0, 0x1C, ...'ftypavif'.codeUnits])), isFalse);
    expect(drawnAsIs(bytes('II*'.codeUnits)), isFalse); // TIFF
  });

  test('a picture Flutter draws is shown as it is, without the core', () async {
    final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    expect(identical(await drawablePicture(png), png), isTrue);
  });

  test('HEIC and AVIF are told by their ftyp brand, MP4 videos aren\'t', () {
    Uint8List box(String brand) => Uint8List.fromList([0, 0, 0, 0x18, ...'ftyp'.codeUnits, ...brand.codeUnits, 0, 0]);
    expect(isHeifFamily(box('heic')), isTrue);
    expect(isHeifFamily(box('mif1')), isTrue);
    expect(isHeifFamily(box('avif')), isTrue);
    expect(isHeifFamily(box('isom')), isFalse);
    expect(isHeifFamily(Uint8List.fromList([1, 2, 3])), isFalse);
  });
}
