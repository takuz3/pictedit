import 'dart:math' as math;
import 'dart:ui';

/// The eight resize handles of the crop box (four corners, four edge midpoints).
enum CropHandle {
  topLeft,
  top,
  topRight,
  right,
  bottomRight,
  bottom,
  bottomLeft,
  left,
}

/// Handle positions (image coordinates) for crop box [box].
Map<CropHandle, Offset> cropHandlePositions(Rect box) => {
      CropHandle.topLeft: box.topLeft,
      CropHandle.top: box.topCenter,
      CropHandle.topRight: box.topRight,
      CropHandle.right: box.centerRight,
      CropHandle.bottomRight: box.bottomRight,
      CropHandle.bottom: box.bottomCenter,
      CropHandle.bottomLeft: box.bottomLeft,
      CropHandle.left: box.centerLeft,
    };

/// Resizes [box] by dragging [handle] to [point] (image coordinates), keeping
/// the opposite edge(s) fixed. The result is clamped to `[0,0,imageSize]` and
/// never smaller than [minSize] on either axis.
Rect resizeCropBox(
  Rect box,
  CropHandle handle,
  Offset point,
  Size imageSize, {
  double minSize = 24,
}) {
  final px = point.dx.clamp(0.0, imageSize.width);
  final py = point.dy.clamp(0.0, imageSize.height);

  var left = box.left;
  var top = box.top;
  var right = box.right;
  var bottom = box.bottom;

  if (_movesLeft(handle)) left = math.min(px, right - minSize);
  if (_movesRight(handle)) right = math.max(px, left + minSize);
  if (_movesTop(handle)) top = math.min(py, bottom - minSize);
  if (_movesBottom(handle)) bottom = math.max(py, top + minSize);

  return Rect.fromLTRB(left, top, right, bottom);
}

/// Translates [box] by [delta], clamped so it stays fully inside [imageSize].
Rect moveCropBox(Rect box, Offset delta, Size imageSize) {
  var dx = delta.dx;
  var dy = delta.dy;
  if (box.left + dx < 0) dx = -box.left;
  if (box.right + dx > imageSize.width) dx = imageSize.width - box.right;
  if (box.top + dy < 0) dy = -box.top;
  if (box.bottom + dy > imageSize.height) dy = imageSize.height - box.bottom;
  return box.shift(Offset(dx, dy));
}

bool _movesLeft(CropHandle h) =>
    h == CropHandle.topLeft || h == CropHandle.left || h == CropHandle.bottomLeft;
bool _movesRight(CropHandle h) =>
    h == CropHandle.topRight ||
    h == CropHandle.right ||
    h == CropHandle.bottomRight;
bool _movesTop(CropHandle h) =>
    h == CropHandle.topLeft || h == CropHandle.top || h == CropHandle.topRight;
bool _movesBottom(CropHandle h) =>
    h == CropHandle.bottomLeft ||
    h == CropHandle.bottom ||
    h == CropHandle.bottomRight;
