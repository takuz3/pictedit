import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'loaded_image.dart';

/// Crops [source] to [cropRect] (in source-image pixel coordinates) and returns
/// a new [LoadedImage] whose origin (0,0) is the crop's top-left.
///
/// The rect is rounded to whole pixels and clamped to the source bounds so the
/// result is always a valid, non-empty image.
Future<LoadedImage> cropLoadedImage(
  LoadedImage source,
  Rect cropRect,
) async {
  final clamped = _clampToImage(cropRect, source.size);
  final width = clamped.width.round();
  final height = clamped.height.round();

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawImageRect(
    source.image,
    clamped, // source rect
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), // dest rect
    Paint()..filterQuality = FilterQuality.high,
  );
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(width, height);
    return LoadedImage(image);
  } finally {
    picture.dispose();
  }
}

Rect _clampToImage(Rect rect, Size imageSize) {
  final left = rect.left.clamp(0.0, imageSize.width);
  final top = rect.top.clamp(0.0, imageSize.height);
  final right = rect.right.clamp(0.0, imageSize.width);
  final bottom = rect.bottom.clamp(0.0, imageSize.height);
  // Guarantee at least a 1px region.
  return Rect.fromLTRB(
    left,
    top,
    right > left ? right : left + 1,
    bottom > top ? bottom : top + 1,
  );
}
