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

/// Returns the manipulation handles for [annotation] (image space).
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
    case TextAnnotation a:
      return _rectHandles(a.bounds);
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
      return _resizeTextual(a, kind, newPoint);
    case TextAnnotation a:
      return _resizeTextual(a, kind, newPoint);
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

Offset _oppositeCorner(Rect r, HandleKind draggedCorner) =>
    switch (draggedCorner) {
      HandleKind.topLeft => r.bottomRight,
      HandleKind.topRight => r.bottomLeft,
      HandleKind.bottomLeft => r.topRight,
      HandleKind.bottomRight => r.topLeft,
      _ => r.center,
    };

/// Textual annotations are sized from their font; resizing a corner therefore
/// scales the font size while keeping the opposite corner pinned. Shared by
/// text (padding 0) and callout (bubble padding) so both resize identically.
Annotation _resizeTextual(TextualAnnotation a, HandleKind kind, Offset p) {
  final (box, padding) = switch (a) {
    CalloutAnnotation c => (c.boxRect, c.padding),
    TextAnnotation t => (t.bounds, 0.0),
  };
  final fixed = _oppositeCorner(box, kind);
  final newHeight = (p.dy - fixed.dy).abs();
  final fontSize = ((newHeight - padding * 2) / 1.4).clamp(8.0, 400.0);
  final len = a.text.isEmpty ? 1 : a.text.length;
  final size = Size(fontSize * len + padding * 2, fontSize * 1.4 + padding * 2);
  final topLeft = _topLeftForFixedCorner(fixed, kind, size);
  return switch (a) {
    CalloutAnnotation c => c.copyWith(fontSize: fontSize, position: topLeft),
    TextAnnotation t => t.copyWith(fontSize: fontSize, position: topLeft),
  };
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
