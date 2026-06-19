import 'dart:ui';

/// The base type for every annotation drawn on the canvas.
///
/// ## Coordinate system
/// Every geometric value stored on an [Annotation] lives in the **Original
/// Image coordinate system** (i.e. raw pixels of the source image), *never* in
/// display/widget coordinates. The UI translates to display space on the fly
/// via `CoordinateMapper`. Storing in image space is what guarantees that
/// exports are pixel-perfect regardless of the on-screen zoom level.
///
/// Annotations are immutable value objects. Mutations return a new instance via
/// [translate] / `copyWith`, which is what makes the undo/redo history cheap and
/// correct (every history entry is just a list of shared immutable references).
sealed class Annotation {
  const Annotation({required this.id, required this.color});

  /// Stable identity, used for selection and history diffing.
  final String id;

  /// The primary color of the annotation (stroke for shapes, fill for text).
  final Color color;

  /// Axis-aligned bounding box in image coordinates.
  ///
  /// For textual annotations this is a geometric anchor box; the *rendered*
  /// extent (which depends on text layout) is resolved by the canvas layer.
  Rect get bounds;

  /// Returns a copy moved by [delta] (image coordinates).
  Annotation translate(Offset delta);

  /// Whether [point] (image coordinates) lies on or inside this annotation,
  /// expanded by [tolerance] image pixels to make thin shapes easier to grab.
  bool hitTest(Offset point, {double tolerance = 0});
}

/// Shortest distance from [p] to the segment [a]–[b] (all image coordinates).
double _distanceToSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final lengthSquared = ab.dx * ab.dx + ab.dy * ab.dy;
  if (lengthSquared == 0) return (p - a).distance;
  var t = ((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / lengthSquared;
  t = t.clamp(0.0, 1.0);
  final projection = Offset(a.dx + ab.dx * t, a.dy + ab.dy * t);
  return (p - projection).distance;
}

/// Shapes that are drawn as strokes: arrows, rectangles and circles/ellipses.
sealed class StrokedAnnotation extends Annotation {
  const StrokedAnnotation({
    required super.id,
    required super.color,
    required this.strokeWidth,
  });

  /// Stroke thickness in image pixels.
  final double strokeWidth;
}

/// Annotations that render text: plain text overlays and Skitch-style callouts.
sealed class TextualAnnotation extends Annotation {
  const TextualAnnotation({
    required super.id,
    required super.color,
    required this.text,
    required this.fontSize,
  });

  /// The displayed text.
  final String text;

  /// Font size in image pixels.
  final double fontSize;
}

/// A directional arrow from [start] to [end].
final class ArrowAnnotation extends StrokedAnnotation {
  const ArrowAnnotation({
    required super.id,
    required super.color,
    required super.strokeWidth,
    required this.start,
    required this.end,
  });

  final Offset start;
  final Offset end;

  @override
  Rect get bounds => Rect.fromPoints(start, end);

  @override
  ArrowAnnotation translate(Offset delta) =>
      copyWith(start: start + delta, end: end + delta);

  @override
  bool hitTest(Offset point, {double tolerance = 0}) =>
      _distanceToSegment(point, start, end) <= tolerance + strokeWidth / 2;

  ArrowAnnotation copyWith({
    Color? color,
    double? strokeWidth,
    Offset? start,
    Offset? end,
  }) {
    return ArrowAnnotation(
      id: id,
      color: color ?? this.color,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      start: start ?? this.start,
      end: end ?? this.end,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ArrowAnnotation &&
          other.id == id &&
          other.color == color &&
          other.strokeWidth == strokeWidth &&
          other.start == start &&
          other.end == end;

  @override
  int get hashCode => Object.hash(id, color, strokeWidth, start, end);
}

/// A rectangle defined by its bounding [rect]. When [filled] is true it is drawn
/// as a solid block (used by the redact / black-out tool to fully obscure
/// content); otherwise it is a stroked outline.
final class RectangleAnnotation extends StrokedAnnotation {
  const RectangleAnnotation({
    required super.id,
    required super.color,
    required super.strokeWidth,
    required this.rect,
    this.filled = false,
  });

  final Rect rect;
  final bool filled;

  @override
  Rect get bounds => rect;

  @override
  RectangleAnnotation translate(Offset delta) =>
      copyWith(rect: rect.shift(delta));

  @override
  bool hitTest(Offset point, {double tolerance = 0}) =>
      rect.inflate(tolerance).contains(point);

  RectangleAnnotation copyWith({
    Color? color,
    double? strokeWidth,
    Rect? rect,
    bool? filled,
  }) {
    return RectangleAnnotation(
      id: id,
      color: color ?? this.color,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      rect: rect ?? this.rect,
      filled: filled ?? this.filled,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RectangleAnnotation &&
          other.id == id &&
          other.color == color &&
          other.strokeWidth == strokeWidth &&
          other.rect == rect &&
          other.filled == filled;

  @override
  int get hashCode => Object.hash(id, color, strokeWidth, rect, filled);
}

/// An ellipse inscribed in its bounding [rect] (a circle when [rect] is square).
/// When [filled] is true it is drawn as a solid block (redact / black-out).
final class CircleAnnotation extends StrokedAnnotation {
  const CircleAnnotation({
    required super.id,
    required super.color,
    required super.strokeWidth,
    required this.rect,
    this.filled = false,
  });

  final Rect rect;
  final bool filled;

  @override
  Rect get bounds => rect;

  @override
  CircleAnnotation translate(Offset delta) => copyWith(rect: rect.shift(delta));

  @override
  bool hitTest(Offset point, {double tolerance = 0}) {
    final rx = rect.width / 2 + tolerance;
    final ry = rect.height / 2 + tolerance;
    if (rx <= 0 || ry <= 0) return false;
    final nx = (point.dx - rect.center.dx) / rx;
    final ny = (point.dy - rect.center.dy) / ry;
    return nx * nx + ny * ny <= 1.0;
  }

  CircleAnnotation copyWith({
    Color? color,
    double? strokeWidth,
    Rect? rect,
    bool? filled,
  }) {
    return CircleAnnotation(
      id: id,
      color: color ?? this.color,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      rect: rect ?? this.rect,
      filled: filled ?? this.filled,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CircleAnnotation &&
          other.id == id &&
          other.color == color &&
          other.strokeWidth == strokeWidth &&
          other.rect == rect &&
          other.filled == filled;

  @override
  int get hashCode => Object.hash(id, color, strokeWidth, rect, filled);
}

/// A free-floating text overlay anchored at its top-left [position].
final class TextAnnotation extends TextualAnnotation {
  const TextAnnotation({
    required super.id,
    required super.color,
    required super.text,
    required super.fontSize,
    required this.position,
  });

  /// Top-left of the text block in image coordinates.
  final Offset position;

  @override
  Rect get bounds => position & Size(fontSize * text.length, fontSize * 1.4);

  @override
  TextAnnotation translate(Offset delta) =>
      copyWith(position: position + delta);

  @override
  bool hitTest(Offset point, {double tolerance = 0}) =>
      bounds.inflate(tolerance).contains(point);

  TextAnnotation copyWith({
    Color? color,
    String? text,
    double? fontSize,
    Offset? position,
  }) {
    return TextAnnotation(
      id: id,
      color: color ?? this.color,
      text: text ?? this.text,
      fontSize: fontSize ?? this.fontSize,
      position: position ?? this.position,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TextAnnotation &&
          other.id == id &&
          other.color == color &&
          other.text == text &&
          other.fontSize == fontSize &&
          other.position == position;

  @override
  int get hashCode => Object.hash(id, color, text, fontSize, position);
}

/// A Skitch-style speech bubble: a rounded box of text with a tail that points
/// at [anchor]. The box top-left is [position]; its size is derived from the
/// text layout plus [padding] by the canvas layer.
final class CalloutAnnotation extends TextualAnnotation {
  const CalloutAnnotation({
    required super.id,
    required super.color,
    required super.text,
    required super.fontSize,
    required this.position,
    required this.anchor,
    this.padding = 12.0,
  });

  /// Top-left of the bubble box in image coordinates.
  final Offset position;

  /// The point the tail of the bubble points to, in image coordinates.
  final Offset anchor;

  /// Inner padding (image pixels) between the text and the bubble edge.
  final double padding;

  /// The bubble box (excluding the tail). Single source of truth shared by
  /// drawing, resize handles and hit testing so they never disagree. Size grows
  /// with the text length, giving the dynamic padding behaviour.
  Rect get boxRect => position &
      Size(
        fontSize * text.length + padding * 2,
        fontSize * 1.4 + padding * 2,
      );

  @override
  Rect get bounds =>
      boxRect.expandToInclude(Rect.fromPoints(anchor, anchor));

  @override
  bool hitTest(Offset point, {double tolerance = 0}) =>
      boxRect.inflate(tolerance).contains(point);

  @override
  CalloutAnnotation translate(Offset delta) =>
      copyWith(position: position + delta, anchor: anchor + delta);

  CalloutAnnotation copyWith({
    Color? color,
    String? text,
    double? fontSize,
    Offset? position,
    Offset? anchor,
    double? padding,
  }) {
    return CalloutAnnotation(
      id: id,
      color: color ?? this.color,
      text: text ?? this.text,
      fontSize: fontSize ?? this.fontSize,
      position: position ?? this.position,
      anchor: anchor ?? this.anchor,
      padding: padding ?? this.padding,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CalloutAnnotation &&
          other.id == id &&
          other.color == color &&
          other.text == text &&
          other.fontSize == fontSize &&
          other.position == position &&
          other.anchor == anchor &&
          other.padding == padding;

  @override
  int get hashCode =>
      Object.hash(id, color, text, fontSize, position, anchor, padding);
}
