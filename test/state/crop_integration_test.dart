import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/image/image_crop.dart';
import 'package:skitch_lite/src/image/loaded_image.dart';
import 'package:skitch_lite/src/models/annotation.dart';
import 'package:skitch_lite/src/state/editor_controller.dart';
import 'package:skitch_lite/src/state/editor_state.dart';

const _red = Color(0xFFFF0000);

RectangleAnnotation _rect(String id, Rect r) =>
    RectangleAnnotation(id: id, color: _red, strokeWidth: 2, rect: r);

Future<LoadedImage> _makeImage(int w, int h) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    Paint()..color = const Color(0xFF334455),
  );
  final image = await recorder.endRecording().toImage(w, h);
  return LoadedImage(image);
}

void main() {
  testWidgets(
      'crop shifts annotations, drops out-of-bounds ones, and undo/redo '
      'restores both image and coordinates', (tester) async {
    await tester.runAsync(() async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final controller = container.read(editorControllerProvider.notifier);
      EditorState read() => container.read(editorControllerProvider);

      final original = await _makeImage(100, 100);
      controller.loadImage(original);
      controller.add(_rect('inside', const Rect.fromLTWH(50, 50, 10, 10)));
      controller.add(_rect('outside', const Rect.fromLTWH(0, 0, 5, 5)));

      // Crop to the lower-right 40x40 region.
      const cropRect = Rect.fromLTWH(40, 40, 40, 40);
      final cropped = await cropLoadedImage(original, cropRect);
      controller.crop(cropRect, cropped);

      final afterCrop = read();
      // Image is now 40x40.
      expect(afterCrop.image!.size, const Size(40, 40));
      // 'outside' does not overlap the crop and is removed.
      expect(afterCrop.annotations.map((a) => a.id), ['inside']);
      // 'inside' is shifted by -(40,40): (50,50) -> (10,10).
      expect(
        (afterCrop.annotations.single as RectangleAnnotation).rect,
        const Rect.fromLTWH(10, 10, 10, 10),
      );

      // Undo restores the original image AND the original annotations.
      controller.undo();
      final afterUndo = read();
      expect(afterUndo.image!.size, const Size(100, 100));
      expect(afterUndo.annotations.map((a) => a.id), ['inside', 'outside']);
      expect(
        (afterUndo.annotations.first as RectangleAnnotation).rect,
        const Rect.fromLTWH(50, 50, 10, 10),
      );

      // Redo re-applies the crop.
      controller.redo();
      final afterRedo = read();
      expect(afterRedo.image!.size, const Size(40, 40));
      expect(afterRedo.annotations.map((a) => a.id), ['inside']);
    });
  });
}
