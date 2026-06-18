import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/canvas/crop_box.dart';

void main() {
  const imageSize = Size(100, 100);

  group('cropHandlePositions', () {
    test('exposes all eight handles', () {
      final handles = cropHandlePositions(const Rect.fromLTWH(0, 0, 100, 100));
      expect(handles.keys.toSet(), CropHandle.values.toSet());
      expect(handles[CropHandle.bottomRight], const Offset(100, 100));
      expect(handles[CropHandle.top], const Offset(50, 0));
    });
  });

  group('resizeCropBox', () {
    const box = Rect.fromLTRB(0, 0, 100, 100);

    test('bottomRight pins the top-left corner', () {
      expect(
        resizeCropBox(box, CropHandle.bottomRight, const Offset(60, 70), imageSize),
        const Rect.fromLTRB(0, 0, 60, 70),
      );
    });

    test('topLeft pins the bottom-right corner', () {
      expect(
        resizeCropBox(box, CropHandle.topLeft, const Offset(30, 40), imageSize),
        const Rect.fromLTRB(30, 40, 100, 100),
      );
    });

    test('edge handle moves only one side', () {
      expect(
        resizeCropBox(box, CropHandle.right, const Offset(50, 999), imageSize),
        const Rect.fromLTRB(0, 0, 50, 100),
      );
    });

    test('clamps the point to the image bounds', () {
      expect(
        resizeCropBox(
            box, CropHandle.bottomRight, const Offset(500, 500), imageSize),
        const Rect.fromLTRB(0, 0, 100, 100),
      );
    });

    test('enforces a minimum size', () {
      final out = resizeCropBox(
        const Rect.fromLTRB(0, 0, 100, 100),
        CropHandle.left,
        const Offset(95, 0),
        imageSize,
        minSize: 24,
      );
      expect(out.left, 100 - 24); // left cannot cross right - minSize
    });
  });

  group('moveCropBox', () {
    test('clamps against the top-left edge', () {
      final out = moveCropBox(
        const Rect.fromLTWH(10, 10, 30, 30),
        const Offset(-50, -50),
        imageSize,
      );
      expect(out, const Rect.fromLTWH(0, 0, 30, 30));
    });

    test('clamps against the bottom-right edge', () {
      final out = moveCropBox(
        const Rect.fromLTWH(10, 10, 30, 30),
        const Offset(1000, 0),
        imageSize,
      );
      expect(out, const Rect.fromLTWH(70, 10, 30, 30));
    });
  });
}
