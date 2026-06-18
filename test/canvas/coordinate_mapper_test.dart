import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/canvas/coordinate_mapper.dart';

void main() {
  group('CoordinateMapper - letterboxing on the wide axis', () {
    // 200x100 image inside a 400x400 display: scale 2, vertical letterbox.
    final mapper = CoordinateMapper(
      imageSize: const Size(200, 100),
      displaySize: const Size(400, 400),
    );

    test('scale is the limiting (min) fit ratio', () {
      expect(mapper.scale, 2.0);
    });

    test('image is centered vertically', () {
      // fitted height = 100*2 = 200, so (400-200)/2 = 100 top offset.
      expect(mapper.displayOffset, const Offset(0, 100));
    });

    test('toDisplay then toImage round-trips', () {
      const imagePoint = Offset(150, 25);
      final display = mapper.toDisplay(imagePoint);
      expect(display, const Offset(300, 150));
      expect(mapper.toImage(display), imagePoint);
    });

    test('image origin maps to the letterbox top-left', () {
      expect(mapper.toDisplay(Offset.zero), const Offset(0, 100));
    });

    test('rect conversion is consistent', () {
      const imageRect = Rect.fromLTWH(10, 10, 50, 20);
      final displayRect = mapper.toDisplayRect(imageRect);
      expect(displayRect, const Rect.fromLTWH(20, 120, 100, 40));
      expect(mapper.toImageRect(displayRect), imageRect);
    });

    test('containsDisplayPoint rejects the letterbox area', () {
      expect(mapper.containsDisplayPoint(const Offset(200, 5)), isFalse);
      expect(mapper.containsDisplayPoint(const Offset(200, 200)), isTrue);
    });

    test('fittedImageRect describes the on-screen image area', () {
      expect(mapper.fittedImageRect, const Rect.fromLTWH(0, 100, 400, 200));
    });
  });

  group('CoordinateMapper - letterboxing on the tall axis', () {
    // 100x200 image inside a 400x400 display: scale 2, horizontal letterbox.
    final mapper = CoordinateMapper(
      imageSize: const Size(100, 200),
      displaySize: const Size(400, 400),
    );

    test('horizontal centering', () {
      expect(mapper.scale, 2.0);
      expect(mapper.displayOffset, const Offset(100, 0));
    });
  });

  group('CoordinateMapper - clamping', () {
    final mapper = CoordinateMapper(
      imageSize: const Size(100, 100),
      displaySize: const Size(100, 100),
    );

    test('clampToImage keeps points within the image bounds', () {
      expect(mapper.clampToImage(const Offset(-10, 50)), const Offset(0, 50));
      expect(
          mapper.clampToImage(const Offset(150, 150)), const Offset(100, 100));
      expect(mapper.clampToImage(const Offset(30, 40)), const Offset(30, 40));
    });
  });

  test('rejects degenerate sizes', () {
    expect(
      () => CoordinateMapper(
          imageSize: Size.zero, displaySize: const Size(10, 10)),
      throwsA(isA<AssertionError>()),
    );
  });
}
