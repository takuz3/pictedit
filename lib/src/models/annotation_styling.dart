import 'dart:ui';

import 'annotation.dart';

/// Type-safe restyling helpers over the sealed [Annotation] hierarchy.
///
/// Each method returns a new instance with the requested property changed, or
/// the original instance untouched when the property does not apply to that
/// annotation kind (e.g. stroke width on text). This lets the UI apply a style
/// to any selected annotation without caring about its concrete type.
extension AnnotationStyling on Annotation {
  /// All annotations carry a color.
  Annotation withColor(Color color) => switch (this) {
        final ArrowAnnotation a => a.copyWith(color: color),
        final RectangleAnnotation a => a.copyWith(color: color),
        final CircleAnnotation a => a.copyWith(color: color),
        final TextAnnotation a => a.copyWith(color: color),
        final CalloutAnnotation a => a.copyWith(color: color),
      };

  /// Stroke width applies only to stroked shapes; ignored otherwise.
  Annotation withStrokeWidth(double width) => switch (this) {
        final ArrowAnnotation a => a.copyWith(strokeWidth: width),
        final RectangleAnnotation a => a.copyWith(strokeWidth: width),
        final CircleAnnotation a => a.copyWith(strokeWidth: width),
        _ => this,
      };

  /// Font size applies only to textual annotations; ignored otherwise.
  Annotation withFontSize(double fontSize) => switch (this) {
        final TextAnnotation a => a.copyWith(fontSize: fontSize),
        final CalloutAnnotation a => a.copyWith(fontSize: fontSize),
        _ => this,
      };

  /// Text content applies only to textual annotations; ignored otherwise.
  Annotation withText(String text) => switch (this) {
        final TextAnnotation a => a.copyWith(text: text),
        final CalloutAnnotation a => a.copyWith(text: text),
        _ => this,
      };
}
