import 'dart:typed_data';
import 'dart:ui' as ui;

import 'loaded_image.dart';

/// Decodes raw encoded image [bytes] (PNG/JPEG/…) into a [LoadedImage].
///
/// Pure with respect to plugins — it only touches `dart:ui`, so it is unit
/// testable without a platform channel. Throws [ImageDecodeException] if the
/// bytes are not a decodable image.
Future<LoadedImage> decodeLoadedImage(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return LoadedImage(frame.image);
  } catch (e) {
    throw ImageDecodeException('Failed to decode image: $e');
  }
}

class ImageDecodeException implements Exception {
  ImageDecodeException(this.message);
  final String message;

  @override
  String toString() => 'ImageDecodeException: $message';
}
