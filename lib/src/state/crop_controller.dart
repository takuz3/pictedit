import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Holds the *transient* crop-mode state: the pending crop rectangle in image
/// coordinates, or null when not in crop mode.
///
/// This is deliberately separate from [EditorState]/history — the in-progress
/// crop selection is UI state, not part of the document. Only when the user
/// applies the crop does it become an undoable document change.
class CropController extends Notifier<Rect?> {
  @override
  Rect? build() => null;

  bool get isActive => state != null;

  /// Enters crop mode with [initialBox] (image coordinates).
  void begin(Rect initialBox) => state = initialBox;

  /// Updates the pending crop rectangle during a drag.
  void update(Rect box) => state = box;

  /// Leaves crop mode without applying.
  void cancel() => state = null;
}

final cropControllerProvider =
    NotifierProvider<CropController, Rect?>(CropController.new);
