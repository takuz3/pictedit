import 'package:flutter/material.dart';

import 'coordinate_mapper.dart';
import 'crop_box.dart';

/// Paints the crop overlay: a dark mask over the image with a bright cut-out for
/// the crop box, a rule-of-thirds grid, and fixed-size resize handles.
class CropPainter extends CustomPainter {
  CropPainter({required this.mapper, required this.cropBox});

  final CoordinateMapper mapper;

  /// The pending crop rectangle in image coordinates.
  final Rect cropBox;

  static const Color _maskColor = Color(0x99000000);
  static const Color _frameColor = Color(0xFFFFFFFF);
  static const double _handleRadius = 7;

  @override
  void paint(Canvas canvas, Size size) {
    final imageRect = mapper.fittedImageRect;
    final box = mapper.toDisplayRect(cropBox);

    // Dark mask = image area minus the crop box (even-odd fill).
    final mask = Path()
      ..addRect(imageRect)
      ..addRect(box)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(mask, Paint()..color = _maskColor);

    // Rule-of-thirds grid inside the crop box.
    final grid = Paint()
      ..color = _frameColor.withValues(alpha: 0.4)
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final dx = box.left + box.width * i / 3;
      final dy = box.top + box.height * i / 3;
      canvas.drawLine(Offset(dx, box.top), Offset(dx, box.bottom), grid);
      canvas.drawLine(Offset(box.left, dy), Offset(box.right, dy), grid);
    }

    // Bright frame.
    canvas.drawRect(
      box,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = _frameColor
        ..strokeWidth = 2,
    );

    // Handles at a fixed pixel radius.
    final fill = Paint()..color = _frameColor;
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFF1E88E5)
      ..strokeWidth = 2;
    for (final position in cropHandlePositions(cropBox).values) {
      final center = mapper.toDisplay(position);
      canvas.drawCircle(center, _handleRadius, fill);
      canvas.drawCircle(center, _handleRadius, border);
    }
  }

  @override
  bool shouldRepaint(CropPainter old) =>
      old.cropBox != cropBox ||
      old.mapper.scale != mapper.scale ||
      old.mapper.displayOffset != mapper.displayOffset;
}
