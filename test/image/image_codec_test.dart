import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/image/image_codec.dart';

/// Builds real PNG bytes of [w]x[h] so decoding can be tested end-to-end.
Future<Uint8List> _makePng(int w, int h) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    Paint()..color = const Color(0xFF2244AA),
  );
  final image = await recorder.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  testWidgets('decodeLoadedImage reports the original pixel dimensions',
      (tester) async {
    await tester.runAsync(() async {
      final bytes = await _makePng(320, 180);
      final loaded = await decodeLoadedImage(bytes);
      expect(loaded.size, const Size(320, 180));
      expect(loaded.image.width, 320);
      expect(loaded.image.height, 180);
    });
  });

  testWidgets('decodeLoadedImage throws on non-image bytes', (tester) async {
    await tester.runAsync(() async {
      final garbage = Uint8List.fromList([1, 2, 3, 4, 5]);
      expect(
        () => decodeLoadedImage(garbage),
        throwsA(isA<ImageDecodeException>()),
      );
    });
  });
}
