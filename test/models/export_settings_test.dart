import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/models/export_settings.dart';

void main() {
  test('defaults: PNG, quality 85, no size cap', () {
    const s = ExportSettings();
    expect(s.format, ExportFormat.png);
    expect(s.quality, 85);
    expect(s.maxDimension, isNull);
  });

  test('format carries file extension and mime type', () {
    expect(ExportFormat.png.fileExtension, 'png');
    expect(ExportFormat.jpeg.fileExtension, 'jpg');
    expect(ExportFormat.jpeg.mimeType, 'image/jpeg');
  });

  test('copyWith changes individual fields', () {
    const s = ExportSettings();
    final j = s.copyWith(format: ExportFormat.jpeg, quality: 60);
    expect(j.format, ExportFormat.jpeg);
    expect(j.quality, 60);
    expect(j.maxDimension, isNull);
  });

  test('copyWith can set and clear the max dimension', () {
    const s = ExportSettings(maxDimension: 1200);
    expect(s.copyWith(maxDimension: 1920).maxDimension, 1920);
    expect(s.copyWith(clearMaxDimension: true).maxDimension, isNull);
  });

  test('value equality', () {
    expect(const ExportSettings(quality: 70),
        const ExportSettings(quality: 70));
    expect(const ExportSettings(quality: 70),
        isNot(const ExportSettings(quality: 71)));
  });

  test('quality is validated', () {
    expect(() => ExportSettings(quality: 0), throwsA(isA<AssertionError>()));
    expect(() => ExportSettings(quality: 101), throwsA(isA<AssertionError>()));
  });
}
