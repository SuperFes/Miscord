import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'rust/api/pictures.dart' as rust;

/// Every picture format Miscord takes, by extension. What the app can't
/// draw itself (AVIF, JPEG XL, TIFF…) the core turns into PNG to show; it's
/// sent as it is. HEIC is taken and sent, and shows where the system can
/// draw it.
const pictureExtensions = {
  'png', 'apng', 'jpg', 'jpeg', 'jfif', 'pjpeg', 'gif', 'webp', 'bmp', 'dib', 'ico', 'cur', //
  'avif', 'heic', 'heif', 'jxl', 'tif', 'tiff', 'tga', 'qoi', 'pbm', 'pgm', 'ppm', 'pnm', 'pam', //
  'exr', 'hdr', 'dds', 'ff',
};

/// Whether a file called [name] is a picture, by its extension.
bool isPictureName(String name) => name.contains('.') && pictureExtensions.contains(name.split('.').last.toLowerCase());

/// For the file picker: pictures of any format.
XTypeGroup pictureTypes({
  String label = 'Pictures',
  List<String> alsoExtensions = const [],
  List<String> alsoMime = const [],
  List<String> alsoUti = const [],
}) => XTypeGroup(
  label: label,
  extensions: [...pictureExtensions, ...alsoExtensions],
  mimeTypes: ['image/*', ...alsoMime],
  uniformTypeIdentifiers: ['public.image', ...alsoUti],
);

/// Whether Flutter draws the picture in [data] itself: PNG, JPEG, GIF,
/// WebP, BMP and ICO, by their first bytes.
bool drawnAsIs(Uint8List data) {
  bool at(int offset, List<int> magic) {
    if (data.length < offset + magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (data[offset + i] != magic[i]) return false;
    }
    return true;
  }

  return at(0, const [0x89, 0x50, 0x4E, 0x47]) || // PNG
      at(0, const [0xFF, 0xD8, 0xFF]) || // JPEG
      at(0, const [0x47, 0x49, 0x46, 0x38]) || // GIF8
      (at(0, const [0x52, 0x49, 0x46, 0x46]) && at(8, const [0x57, 0x45, 0x42, 0x50])) || // RIFF…WEBP
      at(0, const [0x42, 0x4D]) || // BMP
      at(0, const [0x00, 0x00, 0x01, 0x00]); // ICO
}

/// Whether [data] is in HEIF's box format (HEIC, AVIF and their kin), by
/// its `ftyp` brand.
bool isHeifFamily(Uint8List data) {
  if (data.length < 12 || String.fromCharCodes(data.sublist(4, 8)) != 'ftyp') return false;
  const brands = {'heic', 'heix', 'hevc', 'hevx', 'heim', 'heis', 'mif1', 'msf1', 'avif', 'avis'};
  return brands.contains(String.fromCharCodes(data.sublist(8, 12)));
}

/// Whether other Matrix apps show the picture in [data] wherever they run:
/// what Flutter draws itself, and AVIF, which every browser and Android 12
/// show. JPEG XL, HEIC, TIFF and the rest only some do.
bool widelyShown(Uint8List data) {
  if (drawnAsIs(data)) return true;
  if (data.length < 12 || String.fromCharCodes(data.sublist(4, 8)) != 'ftyp') return false;
  return const {'avif', 'avis'}.contains(String.fromCharCodes(data.sublist(8, 12)));
}

const _pictures = MethodChannel('miscord/pictures');

/// On iOS and Android, a HEIF-family picture the core couldn't decode
/// (HEIC: its codec isn't ours to ship), drawn by the system (ImageIO;
/// Android's ImageDecoder, to 8 bits a channel, as Flutter shows 10-bit
/// HEIC in false colours); [data] as it was elsewhere, or when the system
/// can't either.
Future<Uint8List> systemDrawable(Uint8List data, {int? maxSide}) async {
  if (kIsWeb || !(Platform.isIOS || Platform.isAndroid) || !isHeifFamily(data)) return data;
  try {
    return await _pictures.invokeMethod<Uint8List>('png', {'data': data, 'maxSide': ?maxSide}) ?? data;
  } catch (e) {
    debugPrint('picture: $e');
    return data;
  }
}

/// [data] as the app can draw it: as it is, or converted by the core (or
/// the system, for HEIC on iOS), no bigger than [maxSide].
Future<Uint8List> drawablePicture(Uint8List data, {int? maxSide}) async {
  if (drawnAsIs(data)) return data;
  var shown = data;
  try {
    shown = Uint8List.fromList(await rust.drawablePicture(data: data, maxSide: maxSide));
  } catch (e) {
    debugPrint('picture: $e');
  }
  return drawnAsIs(shown) ? shown : systemDrawable(shown, maxSide: maxSide);
}

/// A picture not yet sent, from its bytes or file, in any format.
@immutable
class AnyPicture extends ImageProvider<AnyPicture> {
  const AnyPicture.memory(Uint8List this.bytes, {this.maxSide}) : path = null;
  const AnyPicture.file(String this.path, {this.maxSide}) : bytes = null;

  final Uint8List? bytes;
  final String? path;
  final int? maxSide;

  @override
  Future<AnyPicture> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(AnyPicture key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final raw = bytes ?? await File(path!).readAsBytes();
    final shown = await drawablePicture(raw, maxSide: maxSide);
    return decode(await ui.ImmutableBuffer.fromUint8List(shown));
  }

  @override
  bool operator ==(Object other) =>
      other is AnyPicture && identical(other.bytes, bytes) && other.path == path && other.maxSide == maxSide;

  @override
  int get hashCode => Object.hash(bytes == null ? null : identityHashCode(bytes), path, maxSide);
}

/// For [Image.errorBuilder]: a picture that can't be drawn, [size] square.
ImageErrorWidgetBuilder brokenPicture(double size) =>
    (context, error, stack) => SizedBox.square(
      dimension: size,
      child: Icon(Icons.broken_image_outlined, size: size * 0.6, color: Theme.of(context).disabledColor),
    );
