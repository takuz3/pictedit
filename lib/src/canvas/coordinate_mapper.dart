import 'dart:ui';

/// Translates points and rectangles between the two coordinate systems that the
/// editor juggles:
///
/// * **Image space** — raw pixels of the source image. All [Annotation]s are
///   stored here so they are resolution-independent.
/// * **Display space** — logical pixels of the on-screen canvas widget.
///
/// The image is laid out inside the display area with `BoxFit.contain`
/// semantics: scaled uniformly to fit, then centered, producing letterbox bars
/// on the axis with spare room. Keeping this transform in one tested place is
/// what prevents the classic "annotations drift on export" bug — export simply
/// renders with [scale] == 1 (image space) while editing renders through this
/// mapper.
class CoordinateMapper {
  CoordinateMapper({required this.imageSize, required this.displaySize})
      : assert(imageSize.width > 0 && imageSize.height > 0),
        assert(displaySize.width > 0 && displaySize.height > 0),
        scale = _fitScale(imageSize, displaySize) {
    final fitted = imageSize * scale;
    displayOffset = Offset(
      (displaySize.width - fitted.width) / 2,
      (displaySize.height - fitted.height) / 2,
    );
  }

  /// Original image dimensions in pixels.
  final Size imageSize;

  /// On-screen canvas dimensions in logical pixels.
  final Size displaySize;

  /// Display logical pixels per image pixel (uniform on both axes).
  final double scale;

  /// Top-left position of the fitted image inside the display area
  /// (the letterbox offset).
  late final Offset displayOffset;

  static double _fitScale(Size image, Size display) {
    final scaleX = display.width / image.width;
    final scaleY = display.height / image.height;
    return scaleX < scaleY ? scaleX : scaleY;
  }

  /// The rect occupied by the fitted image within the display, in display space.
  Rect get fittedImageRect => displayOffset & (imageSize * scale);

  /// Converts a point from display space to image space.
  Offset toImage(Offset displayPoint) =>
      (displayPoint - displayOffset) / scale;

  /// Converts a point from image space to display space.
  Offset toDisplay(Offset imagePoint) => imagePoint * scale + displayOffset;

  /// Converts a rect from display space to image space.
  Rect toImageRect(Rect displayRect) => Rect.fromPoints(
        toImage(displayRect.topLeft),
        toImage(displayRect.bottomRight),
      );

  /// Converts a rect from image space to display space.
  Rect toDisplayRect(Rect imageRect) => Rect.fromPoints(
        toDisplay(imageRect.topLeft),
        toDisplay(imageRect.bottomRight),
      );

  /// Whether [displayPoint] falls within the fitted image (not the letterbox).
  bool containsDisplayPoint(Offset displayPoint) =>
      fittedImageRect.contains(displayPoint);

  /// Clamps an image-space point to the image bounds (useful while cropping).
  Offset clampToImage(Offset imagePoint) => Offset(
        imagePoint.dx.clamp(0.0, imageSize.width),
        imagePoint.dy.clamp(0.0, imageSize.height),
      );
}
