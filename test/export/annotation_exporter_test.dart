import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/export/annotation_exporter.dart';
import 'package:skitch_lite/src/image/image_codec.dart';
import 'package:skitch_lite/src/models/annotation.dart';
import 'package:skitch_lite/src/models/export_settings.dart';

/// High-frequency content so JPEG quality has a measurable effect on size.
Future<ui.Image> _checkerboard(int w, int h) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const cell = 4;
  for (var y = 0; y < h; y += cell) {
    for (var x = 0; x < w; x += cell) {
      final on = ((x ~/ cell) + (y ~/ cell)).isEven;
      canvas.drawRect(
        Rect.fromLTWH(x.toDouble(), y.toDouble(), cell.toDouble(), cell.toDouble()),
        Paint()..color = on ? const Color(0xFF000000) : const Color(0xFFFFFFFF),
      );
    }
  }
  return recorder.endRecording().toImage(w, h);
}

void main() {
  const red = Color(0xFFFF0000);

  RectangleAnnotation rect(Rect r) =>
      RectangleAnnotation(id: 'r', color: red, strokeWidth: 4, rect: r);

  /// Returns true if any pixel in the rawRgba [bytes] has a non-zero alpha.
  bool hasOpaquePixels(ByteData bytes) {
    for (var i = 3; i < bytes.lengthInBytes; i += 4) {
      if (bytes.getUint8(i) != 0) return true;
    }
    return false;
  }

  testWidgets('renders at the original resolution', (tester) async {
    await tester.runAsync(() async {
      final image = await AnnotationExporter.renderImage(
        imageSize: const Size(200, 100),
        annotations: [rect(const Rect.fromLTWH(10, 10, 50, 30))],
      );
      expect(image.width, 200);
      expect(image.height, 100);
      image.dispose();
    });
  });

  testWidgets('pixelRatio upscales the output for high-res export',
      (tester) async {
    await tester.runAsync(() async {
      final image = await AnnotationExporter.renderImage(
        imageSize: const Size(200, 100),
        annotations: const [],
        pixelRatio: 2,
      );
      expect(image.width, 400);
      expect(image.height, 200);
      image.dispose();
    });
  });

  testWidgets('renderPngBytes produces a valid PNG', (tester) async {
    await tester.runAsync(() async {
      final bytes = await AnnotationExporter.renderPngBytes(
        imageSize: const Size(64, 64),
        annotations: [rect(const Rect.fromLTWH(8, 8, 40, 40))],
      );
      expect(bytes.length, greaterThan(8));
      // PNG signature: 89 50 4E 47 0D 0A 1A 0A
      expect(bytes.sublist(0, 8),
          [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    });
  });

  group('resolveScale', () {
    test('no cap leaves the image at full size', () {
      expect(AnnotationExporter.resolveScale(const Size(1000, 500), null), 1.0);
    });
    test('an image already within the cap is not scaled', () {
      expect(AnnotationExporter.resolveScale(const Size(100, 80), 200), 1.0);
    });
    test('a larger image is downscaled by the longest-side ratio', () {
      expect(AnnotationExporter.resolveScale(const Size(1000, 500), 200), 0.2);
    });
    test('never upscales a small image', () {
      expect(AnnotationExporter.resolveScale(const Size(50, 50), 999), 1.0);
    });
  });

  group('export() formats', () {
    testWidgets('PNG export has a PNG signature', (tester) async {
      await tester.runAsync(() async {
        final bytes = await AnnotationExporter.export(
          imageSize: const Size(32, 32),
          annotations: [rect(const Rect.fromLTWH(4, 4, 20, 20))],
          settings: const ExportSettings(),
        );
        expect(bytes.sublist(0, 4),
            [0x89, 0x50, 0x4E, 0x47]);
      });
    });

    testWidgets('JPEG export has a JPEG signature', (tester) async {
      await tester.runAsync(() async {
        final image = await _checkerboard(64, 64);
        final bytes = await AnnotationExporter.export(
          imageSize: const Size(64, 64),
          annotations: const [],
          image: image,
          settings: const ExportSettings(format: ExportFormat.jpeg),
        );
        expect(bytes.sublist(0, 3), [0xFF, 0xD8, 0xFF]);
        image.dispose();
      });
    });

    testWidgets('lower JPEG quality produces fewer bytes', (tester) async {
      await tester.runAsync(() async {
        final image = await _checkerboard(128, 128);
        final high = await AnnotationExporter.export(
          imageSize: const Size(128, 128),
          annotations: const [],
          image: image,
          settings: const ExportSettings(format: ExportFormat.jpeg, quality: 95),
        );
        final low = await AnnotationExporter.export(
          imageSize: const Size(128, 128),
          annotations: const [],
          image: image,
          settings: const ExportSettings(format: ExportFormat.jpeg, quality: 15),
        );
        expect(low.length, lessThan(high.length));
        image.dispose();
      });
    });
  });

  group('export() max-size downscale', () {
    testWidgets('caps the longest side and preserves aspect ratio',
        (tester) async {
      await tester.runAsync(() async {
        final bytes = await AnnotationExporter.export(
          imageSize: const Size(1000, 500),
          annotations: const [],
          settings: const ExportSettings(maxDimension: 200),
        );
        final decoded = await decodeLoadedImage(bytes);
        expect(decoded.size.longestSide, lessThanOrEqualTo(200));
        expect(decoded.size, const Size(200, 100)); // 2:1 ratio kept
      });
    });

    testWidgets('does not upscale below the cap', (tester) async {
      await tester.runAsync(() async {
        final bytes = await AnnotationExporter.export(
          imageSize: const Size(100, 60),
          annotations: const [],
          settings: const ExportSettings(maxDimension: 1200),
        );
        final decoded = await decodeLoadedImage(bytes);
        expect(decoded.size, const Size(100, 60));
      });
    });
  });

  group('clipping to image bounds', () {
    testWidgets('an in-bounds annotation produces visible pixels',
        (tester) async {
      await tester.runAsync(() async {
        final image = await AnnotationExporter.renderImage(
          imageSize: const Size(100, 100),
          annotations: [rect(const Rect.fromLTWH(20, 20, 40, 40))],
        );
        final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba);
        expect(hasOpaquePixels(data!), isTrue);
        image.dispose();
      });
    });

    testWidgets('an entirely out-of-bounds annotation is clipped away',
        (tester) async {
      await tester.runAsync(() async {
        // Rectangle placed far outside the 100x100 image; clipping must drop it
        // and there is no background image, so the export stays transparent.
        final image = await AnnotationExporter.renderImage(
          imageSize: const Size(100, 100),
          annotations: [rect(const Rect.fromLTWH(500, 500, 40, 40))],
        );
        final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba);
        expect(hasOpaquePixels(data!), isFalse);
        image.dispose();
      });
    });
  });
}
