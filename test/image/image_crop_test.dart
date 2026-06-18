import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/image/image_crop.dart';
import 'package:skitch_lite/src/image/loaded_image.dart';

Future<LoadedImage> _makeImage(int w, int h) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    Paint()..color = const Color(0xFF223344),
  );
  final image = await recorder.endRecording().toImage(w, h);
  return LoadedImage(image);
}

void main() {
  testWidgets('cropLoadedImage yields the cropped dimensions', (tester) async {
    await tester.runAsync(() async {
      final src = await _makeImage(100, 80);
      final out = await cropLoadedImage(src, const Rect.fromLTWH(10, 20, 50, 40));
      expect(out.size, const Size(50, 40));
    });
  });

  testWidgets('cropLoadedImage clamps a rect that exceeds the source',
      (tester) async {
    await tester.runAsync(() async {
      final src = await _makeImage(100, 80);
      // Crop starting near the edge with an oversized rect.
      final out = await cropLoadedImage(src, const Rect.fromLTWH(90, 70, 50, 50));
      expect(out.size, const Size(10, 10));
    });
  });
}
