import 'package:flutter/foundation.dart';

/// Output container format for an export.
enum ExportFormat {
  png('png', 'image/png'),
  jpeg('jpg', 'image/jpeg');

  const ExportFormat(this.fileExtension, this.mimeType);

  final String fileExtension;
  final String mimeType;
}

/// Immutable export configuration: format, JPEG quality and an optional
/// longest-side cap for SNS/blog-friendly downscaling.
@immutable
class ExportSettings {
  const ExportSettings({
    this.format = ExportFormat.png,
    this.quality = 85,
    this.maxDimension,
  }) : assert(quality >= 1 && quality <= 100);

  final ExportFormat format;

  /// JPEG quality, 1–100 (ignored for PNG). 85 is a good web default.
  final int quality;

  /// Longest-side cap in pixels. When set, the export is downscaled (never
  /// upscaled) to fit while preserving aspect ratio. Null means full resolution.
  final int? maxDimension;

  /// A few sensible preset caps offered in the UI (plus "no limit").
  static const List<int> presetMaxDimensions = [1200, 1920, 2560];

  ExportSettings copyWith({
    ExportFormat? format,
    int? quality,
    int? maxDimension,
    bool clearMaxDimension = false,
  }) {
    return ExportSettings(
      format: format ?? this.format,
      quality: quality ?? this.quality,
      maxDimension:
          clearMaxDimension ? null : (maxDimension ?? this.maxDimension),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExportSettings &&
          other.format == format &&
          other.quality == quality &&
          other.maxDimension == maxDimension;

  @override
  int get hashCode => Object.hash(format, quality, maxDimension);
}
