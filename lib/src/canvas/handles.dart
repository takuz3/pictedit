import 'dart:ui';

import '../models/annotation.dart';

/// The kinds of manipulation handles an annotation can expose.
enum HandleKind {
  // Bounding-box corners (rectangle, circle, callout bubble).
  topLeft,
  topRight,
  bottomLeft,
  bottomRight,
  // Arrow endpoints.
  start,
  end,
  // Callout tail tip.
  tail,
}

/// A draggable handle positioned in **image space**. The canvas converts
/// [position] to display space and draws it at a fixed pixel radius.
class Handle {
  const Handle(this.kind, this.position);

  final HandleKind kind;
  final Offset position;
}

/// Returns the manipulation handles for [annotation] (image space), or an empty
/// list for annotations that only support moving (text).
List<Handle> handlesFor(Annotation annotation) {
  switch (annotation) {
    case ArrowAnnotation a:
      return [Handle(HandleKind.start, a.start), Handle(HandleKind.end, a.end)];
    case RectangleAnnotation a:
      return _rectHandles(a.rect);
    case CircleAnnotation a:
      return _rectHandles(a.rect);
    case CalloutAnnotation a:
      return [..._rectHandles(a.boxRect), Handle(HandleKind.tail, a.anchor)];
    case TextAnnotation _:
      return const [];
  }
}

/// Applies a drag of the [kind] handle to [newPoint] (image space) and returns
/// the transformed annotation. Callers should clamp [newPoint] to the image
/// bounds first.
Annotation applyHandleDrag(
  Annotation annotation,
  HandleKind kind,
  Offset newPoint,
) {
  switch (annotation) {
    case ArrowAnnotation a:
      return switch (kind) {
        HandleKind.start => a.copyWith(start: newPoint),
        HandleKind.end => a.copyWith(end: newPoint),
        _ => a,
      };
    case RectangleAnnotation a:
      return a.copyWith(rect: _resizeRect(a.rect, kind, newPoint));
    case CircleAnnotation a:
      return a.copyWith(rect: _resizeRect(a.rect, kind, newPoint));
    case CalloutAnnotation a:
      if (kind == HandleKind.tail) return a.copyWith(anchor: newPoint);
      return _resizeCallout(a, kind, newPoint);
    case TextAnnotation a:
      return a;
  }
}

List<Handle> _rectHandles(Rect r) => [
      Handle(HandleKind.topLeft, r.topLeft),
      Handle(HandleKind.topRight, r.topRight),
      Handle(HandleKind.bottomLeft, r.bottomLeft),
      Handle(HandleKind.bottomRight, r.bottomRight),
    ];

/// Resizes [rect] by dragging [kind]'s corner to [p], keeping the opposite
/// corner pinned. [Rect.fromPoints] normalises inverted drags automatically.
Rect _resizeRect(Rect rect, HandleKind kind, Offset p) =>
    Rect.fromPoints(_oppositeCorner(rect, kind), p);

Offset _oppositeCorner(Rect r, HandleKind draggedCorner) => switch (draggedCorner) {
      HandleKind.topLeft => r.bottomRight,
      HandleKind.topRight => r.bottomLeft,
      HandleKind.bottomLeft => r.topRight,
      HandleKind.bottomRight => r.topLeft,
      _ => r.center,
    };

/// A callout bubble is sized from its font; resizing a corner therefore scales
/// the font size while keeping the opposite corner pinned.
Annotation _resizeCallout(CalloutAnnotation a, HandleKind kind, Offset p) {
  final fixed = _oppositeCorner(a.boxRect, kind);
  final newHeight = (p.dy - fixed.dy).abs();
  final fontSize = ((newHeight - a.padding * 2) / 1.4).clamp(8.0, 400.0);
  final len = a.text.isEmpty ? 1 : a.text.length;
  final size = Size(
    fontSize * len + a.padding * 2,
    fontSize * 1.4 + a.padding * 2,
  );
  return a.copyWith(
    fontSize: fontSize,
    position: _topLeftForFixedCorner(fixed, kind, size),
  );
}

/// Computes the bubble top-left so that the [fixed] (opposite) corner of the
/// dragged [kind] corner stays in place for a box of [size].
Offset _topLeftForFixedCorner(Offset fixed, HandleKind kind, Size size) =>
    switch (kind) {
      HandleKind.topLeft => fixed - Offset(size.width, size.height),
      HandleKind.topRight => Offset(fixed.dx, fixed.dy - size.height),
      HandleKind.bottomLeft => Offset(fixed.dx - size.width, fixed.dy),
      HandleKind.bottomRight => fixed,
      _ => fixed,
    };
