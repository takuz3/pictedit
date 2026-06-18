import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/canvas/hit_test.dart';
import 'package:skitch_lite/src/models/annotation.dart';

void main() {
  const red = Color(0xFFFF0000);

  RectangleAnnotation rect(String id, Rect r) =>
      RectangleAnnotation(id: id, color: red, strokeWidth: 2, rect: r);

  test('returns null on empty canvas', () {
    expect(hitTestTopmost(const [], const Offset(5, 5)), isNull);
  });

  test('hits a shape whose bounds contain the point', () {
    final a = rect('a', const Rect.fromLTWH(0, 0, 100, 100));
    expect(hitTestTopmost([a], const Offset(50, 50))?.id, 'a');
  });

  test('misses a point outside all bounds', () {
    final a = rect('a', const Rect.fromLTWH(0, 0, 10, 10));
    expect(hitTestTopmost([a], const Offset(50, 50)), isNull);
  });

  test('returns the topmost (last painted) overlapping shape', () {
    final under = rect('under', const Rect.fromLTWH(0, 0, 100, 100));
    final over = rect('over', const Rect.fromLTWH(0, 0, 100, 100));
    expect(hitTestTopmost([under, over], const Offset(50, 50))?.id, 'over');
  });

  test('tolerance grows the hit area', () {
    final a = rect('a', const Rect.fromLTWH(0, 0, 10, 10));
    expect(hitTestTopmost([a], const Offset(14, 5)), isNull);
    expect(hitTestTopmost([a], const Offset(14, 5), tolerance: 5)?.id, 'a');
  });
}
