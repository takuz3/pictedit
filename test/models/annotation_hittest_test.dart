import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/models/annotation.dart';

void main() {
  const red = Color(0xFFFF0000);

  group('RectangleAnnotation.hitTest', () {
    final r = RectangleAnnotation(
      id: 'r',
      color: red,
      strokeWidth: 2,
      rect: const Rect.fromLTWH(0, 0, 10, 10),
    );
    test('inside hits, outside misses', () {
      expect(r.hitTest(const Offset(5, 5)), isTrue);
      expect(r.hitTest(const Offset(20, 20)), isFalse);
    });
    test('tolerance expands the area', () {
      expect(r.hitTest(const Offset(13, 5)), isFalse);
      expect(r.hitTest(const Offset(13, 5), tolerance: 5), isTrue);
    });
  });

  group('CircleAnnotation.hitTest (true ellipse)', () {
    final c = CircleAnnotation(
      id: 'c',
      color: red,
      strokeWidth: 2,
      rect: const Rect.fromLTWH(0, 0, 100, 100),
    );
    test('center and edge midpoints hit', () {
      expect(c.hitTest(const Offset(50, 50)), isTrue);
      expect(c.hitTest(const Offset(50, 2)), isTrue);
    });
    test('bounding-box corner is outside the ellipse', () {
      expect(c.hitTest(const Offset(5, 5)), isFalse);
    });
  });

  group('ArrowAnnotation.hitTest (segment distance)', () {
    final a = ArrowAnnotation(
      id: 'a',
      color: red,
      strokeWidth: 4,
      start: const Offset(0, 0),
      end: const Offset(100, 0),
    );
    test('near the line hits within stroke half-width', () {
      expect(a.hitTest(const Offset(50, 1)), isTrue);
      expect(a.hitTest(const Offset(50, 10)), isFalse);
    });
    test('tolerance widens the grab band', () {
      expect(a.hitTest(const Offset(50, 10), tolerance: 10), isTrue);
    });
    test('beyond the endpoints misses', () {
      expect(a.hitTest(const Offset(130, 0)), isFalse);
    });
  });

  group('TextAnnotation.hitTest', () {
    final t = TextAnnotation(
      id: 't',
      color: red,
      text: 'hi', // length 2
      fontSize: 10,
      position: Offset.zero,
    );
    test('within the text box hits', () {
      // bounds = (0,0) & (20, 14)
      expect(t.hitTest(const Offset(5, 5)), isTrue);
      expect(t.hitTest(const Offset(30, 5)), isFalse);
    });
  });

  group('CalloutAnnotation.hitTest (bubble box only)', () {
    final co = CalloutAnnotation(
      id: 'co',
      color: red,
      text: 'note',
      fontSize: 10,
      position: const Offset(100, 100),
      anchor: const Offset(20, 20),
      padding: 12,
    );
    test('inside the bubble hits', () {
      expect(co.hitTest(const Offset(110, 110)), isTrue);
    });
    test('the far-away anchor point is not a body hit', () {
      expect(co.hitTest(const Offset(20, 20)), isFalse);
    });
  });
}
