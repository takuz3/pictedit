import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// A decoded background image together with its original pixel dimensions.
///
/// [size] is the authoritative "Original Image coordinate system" extent that
/// every annotation and the export pipeline are measured against.
@immutable
class LoadedImage {
  LoadedImage(this.image)
      : size = Size(image.width.toDouble(), image.height.toDouble());

  final ui.Image image;

  /// Original image dimensions in pixels.
  final Size size;
}
