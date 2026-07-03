import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/annotation.dart';
import 'coordinate_mapper.dart';
import 'handles.dart';

/// Renders an optional background image plus every annotation, mapping each
/// from image space into display space via [mapper].
///
/// The same paint routine is reused for export: pass a mapper whose
/// [CoordinateMapper.scale] is 1 (image space) into a recording canvas and the
/// output lines up pixel-for-pixel with what the user sees while editing.
class AnnotationPainter extends CustomPainter {
  AnnotationPainter({
    required this.mapper,
    required this.annotations,
    required this.draft,
    this.image,
    this.selectedId,
    this.drawBackground = true,
  }) : super(repaint: draft);

  final CoordinateMapper mapper;

  /// Committed annotations in paint order (bottom to top).
  final List<Annotation> annotations;

  /// The source image, drawn fitted to the canvas. Null until one is loaded.
  final ui.Image? image;

  /// The annotation currently being drawn (live preview). Exposed as a
  /// listenable so drag updates repaint *only* the canvas, without rebuilding
  /// the widget tree. For static renders (e.g. export) pass a
  /// `ValueNotifier<Annotation?>(null)`.
  final ValueListenable<Annotation?> draft;

  /// Id of the selected annotation, highlighted with a dashed outline.
  final String? selectedId;

  /// Whether to paint a neutral backdrop when there is no [image] (used on
  /// screen, disabled for transparent exports).
  final bool drawBackground;

  static const Color _selectionColor = Color(0xFF1E88E5);
  static const Color _tailHandleColor = Color(0xFFFF9500);

  /// Handle radius in display pixels — constant regardless of image zoom.
  static const double _handleRadius = 7;

  @override
  void paint(Canvas canvas, Size size) {
    _paintBackground(canvas, size);

    // Constrain annotation content to the fitted image area so shapes never
    // bleed into the BoxFit.contain letterbox margins.
    canvas.save();
    canvas.clipRect(mapper.fittedImageRect);
    for (final annotation in annotations) {
      _paintAnnotation(canvas, annotation);
    }
    final draft = this.draft.value;
    if (draft != null) _paintAnnotation(canvas, draft);
    canvas.restore();

    // Selection chrome is drawn unclipped so handles on the image edge stay
    // fully visible. It is never part of an export (selectedId is null there).
    if (selectedId != null) {
      for (final annotation in annotations) {
        if (annotation.id == selectedId) {
          _paintSelection(canvas, annotation);
          break;
        }
      }
    }
  }

  void _paintBackground(Canvas canvas, Size size) {
    final image = this.image;
    if (image != null) {
      paintImage(
        canvas: canvas,
        rect: mapper.fittedImageRect,
        image: image,
        fit: BoxFit.fill, // fittedImageRect already encodes BoxFit.contain
        filterQuality: FilterQuality.high,
      );
    } else if (drawBackground) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFFF2F2F7),
      );
    }
  }

  void _paintAnnotation(Canvas canvas, Annotation annotation) {
    switch (annotation) {
      case ArrowAnnotation():
        _paintArrow(canvas, annotation);
      case RectangleAnnotation():
        _paintRectangle(canvas, annotation);
      case CircleAnnotation():
        _paintCircle(canvas, annotation);
      case TextAnnotation():
        _paintText(canvas, annotation);
      case CalloutAnnotation():
        _paintCallout(canvas, annotation);
    }
  }

  Paint _strokePaint(StrokedAnnotation a) => Paint()
    ..style = PaintingStyle.stroke
    ..color = a.color
    ..strokeWidth = a.strokeWidth * mapper.scale
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  void _paintRectangle(Canvas canvas, RectangleAnnotation a) {
    canvas.drawRect(
      mapper.toDisplayRect(a.rect),
      a.filled ? _fillPaint(a.color) : _strokePaint(a),
    );
  }

  void _paintCircle(Canvas canvas, CircleAnnotation a) {
    canvas.drawOval(
      mapper.toDisplayRect(a.rect),
      a.filled ? _fillPaint(a.color) : _strokePaint(a),
    );
  }

  /// Opaque fill used by the redact / black-out tool to fully obscure content.
  Paint _fillPaint(Color color) => Paint()
    ..style = PaintingStyle.fill
    ..color = color
    ..isAntiAlias = true;

  void _paintArrow(Canvas canvas, ArrowAnnotation a) {
    final start = mapper.toDisplay(a.start);
    final end = mapper.toDisplay(a.end);
    final paint = _strokePaint(a);
    canvas.drawLine(start, end, paint);

    final dx = end.dx - start.dx;
    final dy = end.dy - start.dy;
    final length = math.sqrt(dx * dx + dy * dy);
    if (length < 0.5) return; // too short to orient a head

    final angle = math.atan2(dy, dx);
    // Head size scales with stroke thickness, clamped for readability.
    final headLength = (a.strokeWidth * mapper.scale * 4)
        .clamp(12.0, 48.0)
        .toDouble();
    const headAngle = math.pi / 7;

    final p1 = Offset(
      end.dx - headLength * math.cos(angle - headAngle),
      end.dy - headLength * math.sin(angle - headAngle),
    );
    final p2 = Offset(
      end.dx - headLength * math.cos(angle + headAngle),
      end.dy - headLength * math.sin(angle + headAngle),
    );

    final headPath = Path()
      ..moveTo(p1.dx, p1.dy)
      ..lineTo(end.dx, end.dy)
      ..lineTo(p2.dx, p2.dy)
      ..close();
    canvas.drawPath(
      headPath,
      Paint()
        ..style = PaintingStyle.fill
        ..color = a.color
        ..isAntiAlias = true,
    );
  }

  void _paintText(Canvas canvas, TextAnnotation a) {
    final painter = _layoutText(a.text, a.color, a.fontSize * mapper.scale);
    painter.paint(canvas, mapper.toDisplay(a.position));
  }

  void _paintCallout(Canvas canvas, CalloutAnnotation a) {
    final scale = mapper.scale;
    // Outline width in image-space pixels (scaled on draw), proportional to
    // the text size.
    final strokeWidth = (a.fontSize * 0.18).clamp(4.0, 8.0);
    // Text in the user-selected hue, darkened until readable on the white
    // bubble (bright colors like yellow or cyan would otherwise wash out).
    final hsl = HSLColor.fromColor(a.color);
    final textColor = hsl
        .withLightness(math.min(hsl.lightness, 0.45))
        .toColor();
    final painter = _layoutText(a.text, textColor, a.fontSize * scale);
    final pad = a.padding * scale;
    // Derive the bubble from the model's boxRect so drawing, hit testing and
    // resize handles all agree on the same geometry.
    final box = mapper.toDisplayRect(a.boxRect);
    final anchor = mapper.toDisplay(a.anchor);

    // Tail proportions are derived from the image-space box and scaled, so the
    // export (scale == 1) renders the same shape as the on-screen canvas.
    final imageBox = a.boxRect;
    final tailBaseWidth = (imageBox.width * 0.30).clamp(24.0, 64.0) * scale;
    final tailLength = (imageBox.height * 0.35).clamp(20.0, 60.0) * scale;
    // Keep the tail visibly wide near its tip too: with a distant anchor a
    // plain triangle degenerates into a hairline sliver, so the tail is a
    // trapezoid whose short end is centered on the anchor point.
    final tailTipWidth = math.max(8.0 * scale, tailBaseWidth * 0.3);

    // The tail points at the anchor. If the anchor sits inside the bubble (the
    // box grows with the text and can swallow it, e.g. tap-placed callouts),
    // fall back to a classic downward tail of proportional length.
    final tailTip = box.inflate(2 * scale).contains(anchor)
        ? box.bottomCenter + Offset(tailLength * 0.25, tailLength)
        : anchor;
    final tailBase = _nearestEdgePoint(box, tailTip);
    final direction = tailTip - tailBase;
    final unit = direction.distance == 0
        ? Offset.zero
        : direction / direction.distance;
    final perp = Offset(-unit.dy, unit.dx);
    final halfBase = perp * (tailBaseWidth / 2);
    final halfTip = perp * (tailTipWidth / 2);
    // Sink the base into the bubble by at least the outline width so the
    // union merges seamlessly and the outline reads as one continuous stroke.
    final sunkBase = tailBase - unit * (strokeWidth * scale);

    final bubble = Path()
      ..addRRect(RRect.fromRectAndRadius(box, Radius.circular(8 * scale)));
    final tail = Path()
      ..moveTo(sunkBase.dx + halfBase.dx, sunkBase.dy + halfBase.dy)
      ..lineTo(tailTip.dx + halfTip.dx, tailTip.dy + halfTip.dy)
      ..lineTo(tailTip.dx - halfTip.dx, tailTip.dy - halfTip.dy)
      ..lineTo(sunkBase.dx - halfBase.dx, sunkBase.dy - halfBase.dy)
      ..close();
    final shape = Path.combine(PathOperation.union, bubble, tail);

    // Soft drop shadow for legibility over photos.
    canvas.drawPath(
      shape.shift(Offset(0, 1.5 * scale)),
      Paint()
        ..color = const Color(0x40000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.5 * scale)
        ..isAntiAlias = true,
    );

    // White bubble with an outline in the user-selected color.
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.fill
        ..color = Colors.white.withValues(alpha: 0.95)
        ..isAntiAlias = true,
    );
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = a.color
        ..strokeWidth = strokeWidth * scale
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );

    painter.paint(canvas, Offset(box.left + pad, box.top + pad));
  }

  void _paintSelection(Canvas canvas, Annotation annotation) {
    // A faint bounding box.
    canvas.drawRect(
      mapper.toDisplayRect(annotation.bounds),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = _selectionColor.withValues(alpha: 0.6)
        ..strokeWidth = 1.5,
    );

    // Handles drawn at a fixed pixel radius (independent of image resolution).
    for (final handle in handlesFor(annotation)) {
      final center = mapper.toDisplay(handle.position);
      final isTail = handle.kind == HandleKind.tail;
      canvas.drawCircle(center, _handleRadius, Paint()..color = Colors.white);
      canvas.drawCircle(
        center,
        _handleRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = isTail ? _tailHandleColor : _selectionColor
          ..strokeWidth = 2,
      );
    }
  }

  TextPainter _layoutText(String text, Color color, double fontSize) {
    return TextPainter(
      text: TextSpan(
        text: text.isEmpty ? ' ' : text,
        style: TextStyle(color: color, fontSize: fontSize),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  /// The point on the midpoints of [rect]'s edges that is closest to [target].
  Offset _nearestEdgePoint(Rect rect, Offset target) {
    final candidates = [
      rect.topCenter,
      rect.bottomCenter,
      rect.centerLeft,
      rect.centerRight,
    ];
    return candidates.reduce(
      (a, b) => (a - target).distance <= (b - target).distance ? a : b,
    );
  }

  @override
  bool shouldRepaint(AnnotationPainter old) {
    // Live draft changes are handled by the `repaint` listenable, not here.
    return old.annotations != annotations ||
        old.image != image ||
        old.selectedId != selectedId ||
        old.mapper.scale != mapper.scale ||
        old.mapper.displayOffset != mapper.displayOffset;
  }
}
