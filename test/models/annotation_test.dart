import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/models/annotation.dart';

void main() {
  const red = Color(0xFFFF0000);
  const blue = Color(0xFF0000FF);

  group('ArrowAnnotation', () {
    final arrow = ArrowAnnotation(
      id: 'a1',
      color: red,
      strokeWidth: 4,
      start: const Offset(10, 20),
      end: const Offset(110, 220),
    );

    test('bounds spans start and end regardless of direction', () {
      expect(arrow.bounds, const Rect.fromLTRB(10, 20, 110, 220));
    });

    test('translate moves both endpoints and preserves identity/style', () {
      final moved = arrow.translate(const Offset(5, -5));
      expect(moved.start, const Offset(15, 15));
      expect(moved.end, const Offset(115, 215));
      expect(moved.id, arrow.id);
      expect(moved.strokeWidth, arrow.strokeWidth);
    });

    test('copyWith changes only the given fields', () {
      final recolored = arrow.copyWith(color: blue, strokeWidth: 8);
      expect(recolored.color, blue);
      expect(recolored.strokeWidth, 8);
      expect(recolored.start, arrow.start);
    });

    test('value equality and hashCode', () {
      final same = ArrowAnnotation(
        id: 'a1',
        color: red,
        strokeWidth: 4,
        start: const Offset(10, 20),
        end: const Offset(110, 220),
      );
      expect(same, arrow);
      expect(same.hashCode, arrow.hashCode);
      expect(arrow.copyWith(end: const Offset(0, 0)), isNot(arrow));
    });
  });

  group('RectangleAnnotation', () {
    final rect = RectangleAnnotation(
      id: 'r1',
      color: red,
      strokeWidth: 2,
      rect: const Rect.fromLTWH(0, 0, 100, 50),
    );

    test('bounds equals rect; translate shifts it', () {
      expect(rect.bounds, const Rect.fromLTWH(0, 0, 100, 50));
      expect(rect.translate(const Offset(10, 10)).rect,
          const Rect.fromLTWH(10, 10, 100, 50));
    });

    test('equality is structural', () {
      expect(
        rect,
        RectangleAnnotation(
          id: 'r1',
          color: red,
          strokeWidth: 2,
          rect: const Rect.fromLTWH(0, 0, 100, 50),
        ),
      );
    });

    test('filled defaults to false and participates in equality/copyWith', () {
      expect(rect.filled, isFalse);
      final redacted = rect.copyWith(filled: true);
      expect(redacted.filled, isTrue);
      expect(redacted, isNot(rect));
      expect(redacted.translate(const Offset(1, 1)).filled, isTrue);
    });
  });

  group('CircleAnnotation', () {
    test('translate shifts bounding rect', () {
      final circle = CircleAnnotation(
        id: 'c1',
        color: blue,
        strokeWidth: 3,
        rect: const Rect.fromLTWH(5, 5, 40, 40),
      );
      expect(circle.translate(const Offset(-5, -5)).rect,
          const Rect.fromLTWH(0, 0, 40, 40));
    });
  });

  group('TextAnnotation', () {
    final text = TextAnnotation(
      id: 't1',
      color: red,
      text: 'hi',
      fontSize: 20,
      position: const Offset(30, 40),
    );

    test('translate moves position', () {
      expect(text.translate(const Offset(10, 0)).position, const Offset(40, 40));
    });

    test('copyWith can change text and fontSize', () {
      final edited = text.copyWith(text: 'hello', fontSize: 24);
      expect(edited.text, 'hello');
      expect(edited.fontSize, 24);
      expect(edited.position, text.position);
    });
  });

  group('CalloutAnnotation', () {
    final callout = CalloutAnnotation(
      id: 'co1',
      color: blue,
      text: 'note',
      fontSize: 16,
      position: const Offset(100, 100),
      anchor: const Offset(50, 50),
    );

    test('translate moves both box and anchor together', () {
      final moved = callout.translate(const Offset(10, 20));
      expect(moved.position, const Offset(110, 120));
      expect(moved.anchor, const Offset(60, 70));
    });

    test('bounds include the anchor point', () {
      expect(callout.bounds.contains(const Offset(50, 50)), isTrue);
    });

    test('default padding applied', () {
      expect(callout.padding, 12.0);
    });
  });

  test('Annotation hierarchy is sealed and exhaustively matchable', () {
    final List<Annotation> all = [
      ArrowAnnotation(
          id: '1',
          color: red,
          strokeWidth: 1,
          start: Offset.zero,
          end: const Offset(1, 1)),
      RectangleAnnotation(
          id: '2', color: red, strokeWidth: 1, rect: Rect.zero),
      CircleAnnotation(id: '3', color: red, strokeWidth: 1, rect: Rect.zero),
      TextAnnotation(
          id: '4', color: red, text: 'x', fontSize: 1, position: Offset.zero),
      CalloutAnnotation(
          id: '5',
          color: red,
          text: 'x',
          fontSize: 1,
          position: Offset.zero,
          anchor: Offset.zero),
    ];

    for (final a in all) {
      // Exhaustive switch compiles only because the hierarchy is sealed.
      final label = switch (a) {
        ArrowAnnotation() => 'arrow',
        RectangleAnnotation() => 'rect',
        CircleAnnotation() => 'circle',
        TextAnnotation() => 'text',
        CalloutAnnotation() => 'callout',
      };
      expect(label, isNotEmpty);
    }
  });
}
