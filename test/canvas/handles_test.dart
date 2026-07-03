import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/canvas/handles.dart';
import 'package:skitch_lite/src/models/annotation.dart';

void main() {
  const red = Color(0xFFFF0000);

  group('handlesFor', () {
    test('rectangle exposes four corner handles', () {
      final r = RectangleAnnotation(
        id: 'r',
        color: red,
        strokeWidth: 2,
        rect: const Rect.fromLTWH(0, 0, 10, 20),
      );
      final handles = handlesFor(r);
      expect(handles.map((h) => h.kind).toSet(), {
        HandleKind.topLeft,
        HandleKind.topRight,
        HandleKind.bottomLeft,
        HandleKind.bottomRight,
      });
      final tl = handles.firstWhere((h) => h.kind == HandleKind.topLeft);
      expect(tl.position, const Offset(0, 0));
      final br = handles.firstWhere((h) => h.kind == HandleKind.bottomRight);
      expect(br.position, const Offset(10, 20));
    });

    test('arrow exposes start and end handles', () {
      final a = ArrowAnnotation(
        id: 'a',
        color: red,
        strokeWidth: 2,
        start: const Offset(1, 2),
        end: const Offset(3, 4),
      );
      final handles = handlesFor(a);
      expect(handles.map((h) => h.kind).toSet(), {
        HandleKind.start,
        HandleKind.end,
      });
    });

    test('callout exposes four corners plus a tail handle', () {
      final co = CalloutAnnotation(
        id: 'co',
        color: red,
        text: 'x',
        fontSize: 10,
        position: const Offset(50, 50),
        anchor: const Offset(10, 10),
      );
      final handles = handlesFor(co);
      expect(handles, hasLength(5));
      final tail = handles.firstWhere((h) => h.kind == HandleKind.tail);
      expect(tail.position, const Offset(10, 10));
    });

    test('text exposes four corner handles on its bounds', () {
      final t = TextAnnotation(
        id: 't',
        color: red,
        text: 'hi', // length 2
        fontSize: 10,
        position: Offset.zero,
      );
      // bounds = (0,0, 20, 14): fontSize*len wide, fontSize*1.4 tall.
      final handles = handlesFor(t);
      expect(handles.map((h) => h.kind).toSet(), {
        HandleKind.topLeft,
        HandleKind.topRight,
        HandleKind.bottomLeft,
        HandleKind.bottomRight,
      });
      final br = handles.firstWhere((h) => h.kind == HandleKind.bottomRight);
      expect(br.position, const Offset(20, 14));
    });
  });

  group('applyHandleDrag', () {
    test('rectangle bottomRight pins the top-left corner', () {
      final r = RectangleAnnotation(
        id: 'r',
        color: red,
        strokeWidth: 2,
        rect: const Rect.fromLTWH(0, 0, 10, 10),
      );
      final out =
          applyHandleDrag(r, HandleKind.bottomRight, const Offset(20, 30))
              as RectangleAnnotation;
      expect(out.rect, const Rect.fromLTRB(0, 0, 20, 30));
    });

    test('rectangle topLeft pins the bottom-right corner', () {
      final r = RectangleAnnotation(
        id: 'r',
        color: red,
        strokeWidth: 2,
        rect: const Rect.fromLTWH(0, 0, 10, 10),
      );
      final out =
          applyHandleDrag(r, HandleKind.topLeft, const Offset(-5, -5))
              as RectangleAnnotation;
      expect(out.rect, const Rect.fromLTRB(-5, -5, 10, 10));
    });

    test('arrow end handle moves only the end point', () {
      final a = ArrowAnnotation(
        id: 'a',
        color: red,
        strokeWidth: 2,
        start: const Offset(0, 0),
        end: const Offset(10, 0),
      );
      final out =
          applyHandleDrag(a, HandleKind.end, const Offset(40, 50))
              as ArrowAnnotation;
      expect(out.start, const Offset(0, 0));
      expect(out.end, const Offset(40, 50));
    });

    test('callout tail handle moves only the anchor', () {
      final co = CalloutAnnotation(
        id: 'co',
        color: red,
        text: 'x',
        fontSize: 10,
        position: const Offset(50, 50),
        anchor: const Offset(10, 10),
      );
      final out =
          applyHandleDrag(co, HandleKind.tail, const Offset(5, 5))
              as CalloutAnnotation;
      expect(out.anchor, const Offset(5, 5));
      expect(out.position, co.position); // box unchanged
    });

    test('callout corner resize scales font and pins the opposite corner', () {
      final co = CalloutAnnotation(
        id: 'co',
        color: red,
        text: 'ab', // length 2
        fontSize: 10,
        position: Offset.zero,
        anchor: const Offset(-20, -20),
        padding: 0,
      );
      // boxRect = (0,0, 20, 14). Drag bottomRight down so height -> 28.
      final out =
          applyHandleDrag(co, HandleKind.bottomRight, const Offset(40, 28))
              as CalloutAnnotation;
      expect(out.fontSize, closeTo(20, 0.001)); // 28 / 1.4
      expect(out.position, Offset.zero); // top-left pinned
    });

    test('text corner resize scales font and pins the opposite corner '
        '(same rule as callout)', () {
      final t = TextAnnotation(
        id: 't',
        color: red,
        text: 'ab', // length 2
        fontSize: 10,
        position: Offset.zero,
      );
      // bounds = (0,0, 20, 14). Drag bottomRight down so height -> 28.
      final out =
          applyHandleDrag(t, HandleKind.bottomRight, const Offset(40, 28))
              as TextAnnotation;
      expect(out.fontSize, closeTo(20, 0.001)); // 28 / 1.4
      expect(out.position, Offset.zero); // top-left pinned
    });
  });
}
