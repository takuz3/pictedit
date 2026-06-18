import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/models/annotation.dart';
import 'package:skitch_lite/src/models/annotation_styling.dart';

void main() {
  const red = Color(0xFFFF0000);
  const blue = Color(0xFF0000FF);

  final rect = RectangleAnnotation(
    id: 'r',
    color: red,
    strokeWidth: 2,
    rect: const Rect.fromLTWH(0, 0, 10, 10),
  );
  final text = TextAnnotation(
    id: 't',
    color: red,
    text: 'hi',
    fontSize: 16,
    position: Offset.zero,
  );

  group('withColor', () {
    test('applies to every annotation kind', () {
      expect(rect.withColor(blue).color, blue);
      expect(text.withColor(blue).color, blue);
    });
  });

  group('withStrokeWidth', () {
    test('applies to stroked shapes', () {
      final updated = rect.withStrokeWidth(9) as RectangleAnnotation;
      expect(updated.strokeWidth, 9);
    });

    test('is a no-op for textual annotations', () {
      expect(identical(text.withStrokeWidth(9), text), isTrue);
    });
  });

  group('withFontSize', () {
    test('applies to textual annotations', () {
      final updated = text.withFontSize(40) as TextAnnotation;
      expect(updated.fontSize, 40);
    });

    test('is a no-op for stroked shapes', () {
      expect(identical(rect.withFontSize(40), rect), isTrue);
    });
  });

  group('withText', () {
    test('applies to textual annotations', () {
      expect((text.withText('bye') as TextAnnotation).text, 'bye');
    });

    test('is a no-op for stroked shapes', () {
      expect(identical(rect.withText('bye'), rect), isTrue);
    });
  });
}
