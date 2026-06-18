import '../image/loaded_image.dart';
import '../models/annotation.dart';

/// One undoable point in the document's history: the annotations *and* the
/// background image together. Crop changes both at once, so both must travel on
/// the same history stack to undo/redo perfectly.
class DocumentSnapshot {
  const DocumentSnapshot({required this.annotations, required this.image});

  final List<Annotation> annotations;
  final LoadedImage? image;
}

/// Immutable snapshot of the editor's document.
///
/// History is modelled with two stacks of *past* and *future* [DocumentSnapshot]s.
/// Because annotations are immutable and the [LoadedImage] is shared by
/// reference, each history entry is cheap (a list of pointers + one image ref),
/// never a deep copy. Old images are intentionally kept alive while they remain
/// reachable from the history (so undo can restore them) and are *not* disposed.
class EditorState {
  EditorState({
    List<Annotation> annotations = const [],
    this.image,
    List<DocumentSnapshot> past = const [],
    List<DocumentSnapshot> future = const [],
    this.selectedId,
  })  : annotations = List.unmodifiable(annotations),
        past = List.unmodifiable(past),
        future = List.unmodifiable(future);

  /// The annotations currently on the canvas, in paint order (bottom to top).
  final List<Annotation> annotations;

  /// The current background image, or null on a blank document.
  final LoadedImage? image;

  /// Undo stack: previous document states, oldest first, newest last.
  final List<DocumentSnapshot> past;

  /// Redo stack: states that were undone, available to reapply.
  final List<DocumentSnapshot> future;

  /// Id of the currently selected annotation, if any. Selection is *not* part
  /// of the undo history.
  final String? selectedId;

  bool get canUndo => past.isNotEmpty;
  bool get canRedo => future.isNotEmpty;

  /// A snapshot of the current document, used when pushing history.
  DocumentSnapshot get snapshot =>
      DocumentSnapshot(annotations: annotations, image: image);

  /// The selected annotation, or null if nothing is selected / not found.
  Annotation? get selected {
    if (selectedId == null) return null;
    for (final a in annotations) {
      if (a.id == selectedId) return a;
    }
    return null;
  }

  EditorState copyWith({
    List<Annotation>? annotations,
    Object? image = _noChange,
    List<DocumentSnapshot>? past,
    List<DocumentSnapshot>? future,
    Object? selectedId = _noChange,
  }) {
    return EditorState(
      annotations: annotations ?? this.annotations,
      image: image == _noChange ? this.image : image as LoadedImage?,
      past: past ?? this.past,
      future: future ?? this.future,
      selectedId:
          selectedId == _noChange ? this.selectedId : selectedId as String?,
    );
  }

  /// Sentinel allowing [copyWith] to distinguish "leave unchanged" from
  /// "set to null" for nullable fields.
  static const Object _noChange = Object();
}
