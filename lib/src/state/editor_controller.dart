import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../image/loaded_image.dart';
import '../models/annotation.dart';
import '../models/annotation_styling.dart';
import 'editor_state.dart';

/// Owns the editor document and its undo/redo history.
///
/// ## History model
/// Atomic edits ([add], [remove], [replace]) push the *current* annotation list
/// onto the undo stack and clear the redo stack.
///
/// Continuous edits (drag to move/resize) must not create one history entry per
/// pointer move. They are wrapped in a transaction:
///
/// ```dart
/// controller.beginTransaction();      // on pointer down
/// controller.live(updatedAnnotations); // on every pointer move (no history)
/// controller.endTransaction();        // on pointer up -> single history entry
/// ```
class EditorController extends Notifier<EditorState> {
  /// Document captured at [beginTransaction]; null when no transaction is in
  /// progress.
  DocumentSnapshot? _transactionStart;

  @override
  EditorState build() => EditorState();

  // --- Image / document level -----------------------------------------------

  /// Loads a new background image, starting a fresh document. This is treated as
  /// opening a new file, so the undo history is intentionally reset (not undoable).
  void loadImage(LoadedImage image) {
    state = EditorState(image: image);
  }

  /// Applies a crop: replaces the image with [croppedImage] and shifts every
  /// annotation by `-cropRect.topLeft` so the new image's top-left becomes the
  /// origin. Recorded as a single undoable step that restores both the image and
  /// the annotation coordinates.
  ///
  /// Design decision: annotations whose bounds do not intersect [cropRect] are
  /// removed (they would lie entirely off the new, smaller canvas). Annotations
  /// that partially overlap are kept and shifted; the canvas clip hides the part
  /// that now falls outside the image.
  void crop(Rect cropRect, LoadedImage croppedImage) {
    final shifted = <Annotation>[
      for (final a in state.annotations)
        if (a.bounds.overlaps(cropRect)) a.translate(-cropRect.topLeft),
    ];
    state = state.copyWith(
      annotations: shifted,
      image: croppedImage,
      past: [...state.past, state.snapshot],
      future: const [],
      selectedId: null,
    );
  }

  // --- Atomic mutations -----------------------------------------------------

  /// Adds [annotation] on top of the stack as a single undoable step.
  void add(Annotation annotation) {
    _commit([...state.annotations, annotation]);
  }

  /// Removes the annotation with [id], if present.
  void remove(String id) {
    final next = state.annotations.where((a) => a.id != id).toList();
    if (next.length == state.annotations.length) return;
    final clearSelection = state.selectedId == id;
    _commit(next, clearSelection: clearSelection);
  }

  /// Replaces the annotation sharing [annotation]'s id, preserving order.
  void replace(Annotation annotation) {
    var changed = false;
    final next = state.annotations.map((a) {
      if (a.id != annotation.id) return a;
      changed = true;
      return annotation;
    }).toList();
    if (!changed) return;
    _commit(next);
  }

  /// Removes every annotation as one undoable step.
  void clear() {
    if (state.annotations.isEmpty) return;
    _commit(const [], clearSelection: true);
  }

  // --- Selection (not part of history) --------------------------------------

  void select(String? id) {
    if (state.selectedId == id) return;
    state = state.copyWith(selectedId: id);
  }

  // --- Restyle the current selection (each an undoable step) ----------------

  /// Recolors the selected annotation, if any.
  void recolorSelected(Color color) =>
      _restyleSelected((a) => a.withColor(color));

  /// Sets the stroke width of the selected stroked shape, if applicable.
  void setSelectedStrokeWidth(double width) =>
      _restyleSelected((a) => a.withStrokeWidth(width));

  /// Sets the font size of the selected textual annotation, if applicable.
  void setSelectedFontSize(double fontSize) =>
      _restyleSelected((a) => a.withFontSize(fontSize));

  /// Replaces the text of the selected textual annotation, if applicable.
  void setSelectedText(String text) =>
      _restyleSelected((a) => a.withText(text));

  void _restyleSelected(Annotation Function(Annotation) restyle) {
    final selected = state.selected;
    if (selected == null) return;
    final updated = restyle(selected);
    if (updated == selected) return;
    replace(updated);
  }

  // --- Transactions (continuous edits) --------------------------------------

  /// Marks the start of a continuous edit. Captures the current document so a
  /// single undo entry can be produced on [endTransaction].
  void beginTransaction() {
    _transactionStart = state.snapshot;
  }

  /// Applies a live document during a transaction without touching history.
  void live(List<Annotation> annotations) {
    state = state.copyWith(annotations: annotations);
  }

  /// Replaces the annotation sharing [annotation]'s id during a transaction,
  /// without touching history. Used for live move/resize previews.
  void liveReplace(Annotation annotation) {
    final next = state.annotations
        .map((a) => a.id == annotation.id ? annotation : a)
        .toList();
    state = state.copyWith(annotations: next);
  }

  /// Closes the current transaction, pushing exactly one history entry if the
  /// document actually changed. A no-op if called without [beginTransaction].
  void endTransaction() {
    final start = _transactionStart;
    _transactionStart = null;
    if (start == null) return;
    if (_listEquals(start.annotations, state.annotations) &&
        identical(start.image, state.image)) {
      return;
    }
    state = state.copyWith(
      past: [...state.past, start],
      future: const [],
    );
  }

  // --- Undo / redo ----------------------------------------------------------

  void undo() {
    if (!state.canUndo) return;
    final current = state.snapshot;
    final previous = state.past.last;
    state = state.copyWith(
      annotations: previous.annotations,
      image: previous.image,
      past: state.past.sublist(0, state.past.length - 1),
      future: [current, ...state.future],
      selectedId: null,
    );
  }

  void redo() {
    if (!state.canRedo) return;
    final current = state.snapshot;
    final next = state.future.first;
    state = state.copyWith(
      annotations: next.annotations,
      image: next.image,
      past: [...state.past, current],
      future: state.future.sublist(1),
      selectedId: null,
    );
  }

  // --- Internal -------------------------------------------------------------

  void _commit(List<Annotation> next, {bool clearSelection = false}) {
    final committed = state.copyWith(
      annotations: next,
      past: [...state.past, state.snapshot],
      future: const [],
    );
    state = clearSelection ? committed.copyWith(selectedId: null) : committed;
  }

  static bool _listEquals(List<Annotation> a, List<Annotation> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Provider exposing the editor controller and its state.
final editorControllerProvider =
    NotifierProvider<EditorController, EditorState>(EditorController.new);
