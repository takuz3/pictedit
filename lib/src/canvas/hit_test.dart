import 'dart:ui';

import '../models/annotation.dart';

/// Returns the topmost annotation whose bounds (grown by [tolerance] image
/// pixels) contain [imagePoint], or null if the point hits empty canvas.
///
/// Iterates in reverse paint order so the visually frontmost shape wins, which
/// matches what the user expects when shapes overlap.
Annotation? hitTestTopmost(
  List<Annotation> annotations,
  Offset imagePoint, {
  double tolerance = 0,
}) {
  for (final annotation in annotations.reversed) {
    if (annotation.hitTest(imagePoint, tolerance: tolerance)) {
      return annotation;
    }
  }
  return null;
}
