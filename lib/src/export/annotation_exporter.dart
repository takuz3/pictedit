import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;

import '../canvas/annotation_painter.dart';
import '../canvas/coordinate_mapper.dart';
import '../models/annotation.dart';
import '../models/export_settings.dart';

/// Flattens the background image plus all annotations into a single raster at
/// the image's *original* resolution (optionally upscaled by [pixelRatio]).
///
/// Crucially this reuses the exact same [AnnotationPainter] the screen uses,
/// driven by a [CoordinateMapper] whose display size equals the output size.
/// Because annotations live in image space, the on-screen preview and the
/// exported file are guaranteed to line up — there is no separate export
/// codepath that could drift.
class AnnotationExporter {
  AnnotationExporter._();

  /// Renders to a [ui.Image]. The caller owns the result and should
  /// [ui.Image.dispose] it when done.
  static Future<ui.Image> renderImage({
    required Size imageSize,
    required List<Annotation> annotations,
    ui.Image? image,
    double pixelRatio = 1.0,
  }) async {
    assert(imageSize.width > 0 && imageSize.height > 0);
    assert(pixelRatio > 0);

    final outputSize = imageSize * pixelRatio;
    // displaySize == outputSize keeps the aspect ratio identical to the image,
    // so the mapper produces scale == pixelRatio with zero letterbox offset.
    final mapper = CoordinateMapper(
      imageSize: imageSize,
      displaySize: outputSize,
    );

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    AnnotationPainter(
      mapper: mapper,
      annotations: annotations,
      image: image,
      draft: _noDraft,
      selectedId: null, // never paint selection chrome into exports
      drawBackground: false, // transparent where there is no image
    ).paint(canvas, outputSize);

    final picture = recorder.endRecording();
    try {
      return await picture.toImage(
        outputSize.width.round(),
        outputSize.height.round(),
      );
    } finally {
      picture.dispose();
    }
  }

  /// Renders and encodes to PNG bytes, ready to save or copy to the clipboard.
  static Future<Uint8List> renderPngBytes({
    required Size imageSize,
    required List<Annotation> annotations,
    ui.Image? image,
    double pixelRatio = 1.0,
  }) async {
    final rendered = await renderImage(
      imageSize: imageSize,
      annotations: annotations,
      image: image,
      pixelRatio: pixelRatio,
    );
    try {
      final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw StateError('Failed to encode exported image to PNG.');
      }
      return data.buffer.asUint8List();
    } finally {
      rendered.dispose();
    }
  }

  /// A permanently-empty draft listenable for the offscreen painter.
  static final ValueNotifier<Annotation?> _noDraft = ValueNotifier(null);

  // --- Settings-driven export ----------------------------------------------

  /// Downscale factor for [imageSize] given a longest-side [maxDimension].
  /// Returns 1.0 (never upscales) when no cap is set or the image already fits.
  static double resolveScale(Size imageSize, int? maxDimension) {
    if (maxDimension == null) return 1.0;
    final longest = imageSize.longestSide;
    if (longest <= maxDimension) return 1.0;
    return maxDimension / longest;
  }

  /// Renders and encodes the document according to [settings]: applies the
  /// optional SNS/blog downscale and encodes as PNG or JPEG. Annotations scale
  /// with the image because the same painter path is reused.
  static Future<Uint8List> export({
    required Size imageSize,
    required List<Annotation> annotations,
    required ExportSettings settings,
    ui.Image? image,
  }) async {
    final scale = resolveScale(imageSize, settings.maxDimension);
    final rendered = await renderImage(
      imageSize: imageSize,
      annotations: annotations,
      image: image,
      pixelRatio: scale,
    );
    try {
      switch (settings.format) {
        case ExportFormat.png:
          final data =
              await rendered.toByteData(format: ui.ImageByteFormat.png);
          if (data == null) {
            throw StateError('Failed to encode exported image to PNG.');
          }
          return data.buffer.asUint8List();
        case ExportFormat.jpeg:
          return _encodeJpeg(rendered, settings.quality);
      }
    } finally {
      rendered.dispose();
    }
  }

  static Future<Uint8List> _encodeJpeg(ui.Image image, int quality) async {
    // dart:ui cannot emit JPEG, so hand the raw pixels to the image package.
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) {
      throw StateError('Failed to read raw pixels for JPEG encoding.');
    }
    final decoded = img.Image.fromBytes(
      width: image.width,
      height: image.height,
      bytes: data.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    return img.encodeJpg(decoded, quality: quality);
  }
}
