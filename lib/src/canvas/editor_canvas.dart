import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../image/loaded_image.dart';
import '../models/annotation.dart';
import '../models/annotation_styling.dart';
import '../state/crop_controller.dart';
import '../state/editor_controller.dart';
import '../state/peek_controller.dart';
import '../state/tool_controller.dart';
import '../ui/text_input_dialog.dart';
import '../util/id.dart';
import 'annotation_painter.dart';
import 'coordinate_mapper.dart';
import 'crop_box.dart';
import 'crop_painter.dart';
import 'handles.dart';
import 'hit_test.dart';

/// What a pan gesture is currently doing.
enum _DragMode { none, draw, move, resize }

/// The interactive drawing surface.
///
/// Responsibilities:
/// * Build a [CoordinateMapper] from the live widget size so every gesture is
///   converted from display space into image space before touching the model.
/// * Translate pan gestures into live drafts (preview) and commit them to the
///   [EditorController] on release.
/// * Hit-test taps for the select tool.
///
/// Drawing is isolated behind a [RepaintBoundary]; the live draft repaints the
/// canvas via a [ValueNotifier] without rebuilding the widget tree.
class EditorCanvas extends ConsumerStatefulWidget {
  const EditorCanvas({super.key});

  @override
  ConsumerState<EditorCanvas> createState() => _EditorCanvasState();
}

class _EditorCanvasState extends ConsumerState<EditorCanvas> {
  final ValueNotifier<Annotation?> _draft = ValueNotifier(null);

  /// What the in-progress pan is doing.
  _DragMode _mode = _DragMode.none;

  // --- Draw state -----------------------------------------------------------
  /// Captured at drag start so updates stay consistent even if the active tool
  /// changes mid-gesture.
  Offset? _dragStart;
  ToolState? _dragTool;
  String? _draftId;

  // --- Move / resize state --------------------------------------------------
  /// The annotation as it was when the move/resize gesture began.
  Annotation? _editOriginal;

  /// The handle being dragged during a resize.
  HandleKind? _activeHandle;

  /// Pointer position (image space) at the start of a move.
  Offset? _moveStartImage;

  /// Raw pointer-down position (display space), captured before the pan slop is
  /// consumed. Hit testing must use this so grabbing a handle/body is judged by
  /// where the user actually pressed, not the post-slop pan-start point.
  Offset? _pointerDownDisplay;

  /// Handle hit radius in display pixels.
  static const double _handleHitRadius = 16;

  /// Horizontal canvas inset while cropping, so the crop handles stay clear of
  /// the OS edge-swipe (back) gesture zone on devices like the Galaxy Z Fold.
  static const double _cropModeInset = 40;

  // --- Zoom / pan state -----------------------------------------------------
  static const double _minScale = 1.0;
  static const double _maxScale = 5.0;

  /// Movement (scene px) below which a single-finger gesture is treated as a tap.
  static const double _tapSlop = 6;

  final TransformationController _viewTransform = TransformationController();

  /// True while a two-finger zoom/pan gesture is in progress.
  bool _zooming = false;

  /// Cumulative scale reported at the last zoom update (to derive per-frame delta).
  double _lastGestureScale = 1.0;

  /// Whether the current single-finger gesture has moved past [_tapSlop] and is
  /// therefore an edit (drag) rather than a tap.
  bool _editStarted = false;

  /// The viewport size, used to clamp panning.
  Size _viewportSize = Size.zero;

  // --- Crop state -----------------------------------------------------------
  /// Crop box as it was when the crop gesture began.
  Rect? _cropOriginal;

  /// The crop handle being dragged (null while moving the whole box).
  CropHandle? _cropHandle;

  /// Pointer position (image space) at the start of a crop-box move.
  Offset? _cropMoveStart;

  @override
  void dispose() {
    _draft.dispose();
    _viewTransform.dispose();
    super.dispose();
  }

  CoordinateMapper _mapperFor(
    Size displaySize,
    LoadedImage? loaded,
  ) => CoordinateMapper(
    // With no image the document space equals the on-screen space (scale 1).
    imageSize: loaded?.size ?? displaySize,
    displaySize: displaySize,
  );

  // --- Gesture handling -----------------------------------------------------
  //
  // Single-finger gestures (draw / select / move / resize / crop) are routed
  // here in *scene* coordinates — the canvas's own space, already corrected for
  // any zoom/pan by InteractiveViewer's TransformationController. Two-finger
  // gestures are handled separately as zoom/pan (see [_applyZoom]).

  /// Begins a single-finger edit using [_pointerDownDisplay] (the raw down
  /// position captured before any slop, in scene space).
  void _editBegin(CoordinateMapper mapper) {
    final down = _pointerDownDisplay;
    if (down == null) return;

    final cropBox = ref.read(cropControllerProvider);
    if (cropBox != null) {
      _cropBegin(down, mapper, cropBox);
      return;
    }
    final tool = ref.read(toolControllerProvider);
    if (tool.isDrawingTool) {
      final start = mapper.clampToImage(mapper.toImage(down));
      _mode = _DragMode.draw;
      _dragStart = start;
      _dragTool = tool;
      _draftId = IdGenerator.next();
      _draft.value = _buildDraft(tool, _draftId!, start, start);
      return;
    }
    _selectBegin(down, mapper);
  }

  /// Select tool: decide whether the drag resizes (handle), moves (body) or
  /// deselects (empty canvas). [down] is in scene space.
  void _selectBegin(Offset down, CoordinateMapper mapper) {
    final editor = ref.read(editorControllerProvider.notifier);
    final state = ref.read(editorControllerProvider);
    final imagePoint = mapper.toImage(down);

    // 1) A resize handle of the current selection takes priority.
    final selected = state.selected;
    if (selected != null) {
      for (final handle in handlesFor(selected)) {
        final handleDisplay = mapper.toDisplay(handle.position);
        if ((handleDisplay - down).distance <= _handleHitRadius) {
          _mode = _DragMode.resize;
          _editOriginal = selected;
          _activeHandle = handle.kind;
          editor.beginTransaction();
          return;
        }
      }
    }

    // 2) Hitting a shape body starts a move (selecting it first if needed).
    final hit = hitTestTopmost(
      state.annotations,
      imagePoint,
      tolerance: 10 / mapper.scale,
    );
    if (hit != null) {
      if (state.selectedId != hit.id) editor.select(hit.id);
      _mode = _DragMode.move;
      _editOriginal = hit;
      _moveStartImage = imagePoint;
      editor.beginTransaction();
      return;
    }

    // 3) Empty canvas: clear the selection.
    editor.select(null);
    _mode = _DragMode.none;
  }

  // --- Crop gestures --------------------------------------------------------

  void _cropBegin(Offset down, CoordinateMapper mapper, Rect cropBox) {
    _cropOriginal = cropBox;

    // A handle takes priority over moving the whole box.
    for (final entry in cropHandlePositions(cropBox).entries) {
      final handleDisplay = mapper.toDisplay(entry.value);
      if ((handleDisplay - down).distance <= _handleHitRadius) {
        _cropHandle = entry.key;
        return;
      }
    }
    // Otherwise, dragging inside the box moves it.
    final imagePoint = mapper.toImage(down);
    if (cropBox.contains(imagePoint)) {
      _cropMoveStart = imagePoint;
    } else {
      _cropOriginal = null; // started outside; ignore the drag
    }
  }

  void _cropUpdate(Offset scene, CoordinateMapper mapper) {
    final original = _cropOriginal;
    if (original == null) return;
    final crop = ref.read(cropControllerProvider.notifier);
    final imageSize = mapper.imageSize;
    if (_cropHandle != null) {
      final point = mapper.toImage(scene);
      crop.update(resizeCropBox(original, _cropHandle!, point, imageSize));
    } else if (_cropMoveStart != null) {
      final current = mapper.toImage(scene);
      crop.update(moveCropBox(original, current - _cropMoveStart!, imageSize));
    }
  }

  void _resetCropDrag() {
    _cropOriginal = null;
    _cropHandle = null;
    _cropMoveStart = null;
  }

  /// Updates a single-finger edit with the current pointer in [scene] space.
  void _editUpdate(Offset scene, CoordinateMapper mapper) {
    if (_cropOriginal != null) {
      _cropUpdate(scene, mapper);
      return;
    }
    switch (_mode) {
      case _DragMode.draw:
        final start = _dragStart;
        final tool = _dragTool;
        if (start == null || tool == null) return;
        final current = mapper.clampToImage(mapper.toImage(scene));
        _draft.value = _buildDraft(tool, _draftId!, start, current);
      case _DragMode.move:
        _updateMove(scene, mapper);
      case _DragMode.resize:
        _updateResize(scene, mapper);
      case _DragMode.none:
        break;
    }
  }

  void _updateMove(Offset scene, CoordinateMapper mapper) {
    final original = _editOriginal;
    final start = _moveStartImage;
    if (original == null || start == null) return;
    final current = mapper.toImage(scene);
    final delta = _clampMoveDelta(original, current - start, mapper.imageSize);
    ref
        .read(editorControllerProvider.notifier)
        .liveReplace(original.translate(delta));
  }

  void _updateResize(Offset scene, CoordinateMapper mapper) {
    final original = _editOriginal;
    final handle = _activeHandle;
    if (original == null || handle == null) return;
    final point = mapper.clampToImage(mapper.toImage(scene));
    ref
        .read(editorControllerProvider.notifier)
        .liveReplace(applyHandleDrag(original, handle, point));
  }

  /// Restricts [delta] so [original]'s bounding box stays inside the image.
  Offset _clampMoveDelta(Annotation original, Offset delta, Size imageSize) {
    final b = original.bounds;
    var dx = delta.dx;
    var dy = delta.dy;
    if (b.left + dx < 0) dx = -b.left;
    if (b.right + dx > imageSize.width) dx = imageSize.width - b.right;
    if (b.top + dy < 0) dy = -b.top;
    if (b.bottom + dy > imageSize.height) dy = imageSize.height - b.bottom;
    return Offset(dx, dy);
  }

  void _editEnd() {
    if (_cropOriginal != null) {
      _resetCropDrag(); // crop box is committed only via Apply
      return;
    }
    final mode = _mode;
    final draft = _draft.value;
    final editor = ref.read(editorControllerProvider.notifier);
    _resetDrag();

    switch (mode) {
      case _DragMode.draw:
        if (draft == null) return;
        // Discard accidental taps that produced a degenerate shape.
        if (draft.bounds.longestSide < 3) return;
        if (draft is CalloutAnnotation) {
          // The drag positioned the bubble and aimed its tail; collect text.
          _createTextual(draft);
          return;
        }
        editor.add(draft);
        editor.select(draft.id);
      case _DragMode.move:
      case _DragMode.resize:
        editor.endTransaction(); // collapse the drag into one undo entry
      case _DragMode.none:
        break;
    }
  }

  /// Abandons an in-progress single-finger edit (e.g. when a second finger lands
  /// and the gesture becomes a zoom).
  void _cancelEdit() {
    if (_cropOriginal != null) {
      _resetCropDrag();
      return;
    }
    if (_mode == _DragMode.move || _mode == _DragMode.resize) {
      ref.read(editorControllerProvider.notifier).endTransaction();
    }
    _resetDrag();
  }

  void _resetDrag() {
    _mode = _DragMode.none;
    _draft.value = null;
    _dragStart = null;
    _dragTool = null;
    _draftId = null;
    _editOriginal = null;
    _activeHandle = null;
    _moveStartImage = null;
  }

  // --- InteractiveViewer interaction routing --------------------------------
  //
  // InteractiveViewer's own pan/scale are disabled; we drive the transform
  // ourselves so single-finger gestures can draw while two-finger gestures
  // zoom/pan. The recognizer still reports via these callbacks.

  void _onInteractionStart(ScaleStartDetails d, CoordinateMapper mapper) {
    _editStarted = false;
    if (d.pointerCount >= 2) {
      _zooming = true;
      _lastGestureScale = 1.0;
    } else {
      _zooming = false;
    }
  }

  void _onInteractionUpdate(ScaleUpdateDetails d, CoordinateMapper mapper) {
    if (d.pointerCount >= 2) {
      // Zoom is suspended while cropping to keep crop handles unambiguous.
      if (ref.read(cropControllerProvider) != null) return;
      if (!_zooming) {
        // A second finger landed mid-edit: abandon the edit and start zooming.
        _zooming = true;
        _lastGestureScale = 1.0;
        if (_editStarted) _cancelEdit();
        _editStarted = false;
      }
      _applyZoom(d);
      return;
    }
    if (_zooming) return; // wait until all fingers lift

    final scene = _viewTransform.toScene(d.localFocalPoint);
    final down = _pointerDownDisplay;
    if (!_editStarted) {
      // Ignore tiny movement so a tap is not mistaken for a drag.
      if (down != null && (scene - down).distance < _tapSlop) return;
      _editBegin(mapper);
      _editStarted = true;
    }
    _editUpdate(scene, mapper);
  }

  void _onInteractionEnd(ScaleEndDetails d) {
    if (_zooming) {
      if (d.pointerCount == 0) _zooming = false;
      return;
    }
    if (_editStarted) {
      _editEnd();
    } else {
      _handleTap(); // no movement -> it was a tap
    }
    _editStarted = false;
  }

  /// Applies an incremental two-finger zoom (about the focal point) plus pan,
  /// clamped to [_minScale].._maxScale and kept within the viewport.
  void _applyZoom(ScaleUpdateDetails d) {
    final deltaScale = _lastGestureScale == 0
        ? 1.0
        : d.scale / _lastGestureScale;
    _lastGestureScale = d.scale;

    final m = _viewTransform.value;
    final currentScale = m.getMaxScaleOnAxis();
    final newScale = (currentScale * deltaScale).clamp(_minScale, _maxScale);
    final applied = currentScale == 0 ? 1.0 : newScale / currentScale;

    final focal = d.localFocalPoint; // viewport space
    // Scale about the focal point, then pan by the focal movement (viewport).
    var tx =
        focal.dx - applied * (focal.dx - m.storage[12]) + d.focalPointDelta.dx;
    var ty =
        focal.dy - applied * (focal.dy - m.storage[13]) + d.focalPointDelta.dy;

    // Keep the scaled content covering the viewport (no empty margins).
    final minTx = _viewportSize.width * (1 - newScale);
    final minTy = _viewportSize.height * (1 - newScale);
    tx = tx.clamp(minTx, 0.0);
    ty = ty.clamp(minTy, 0.0);

    _viewTransform.value = Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(newScale, newScale, 1, 1);
  }

  void _handleTap() {
    // No annotation edits while in crop mode.
    if (ref.read(cropControllerProvider) != null) return;
    final down = _pointerDownDisplay;
    if (down == null) return;
    final mapper = _mapperFor(
      _viewportSize,
      ref.read(editorControllerProvider).image,
    );
    final tool = ref.read(toolControllerProvider);
    final point = mapper.clampToImage(mapper.toImage(down));
    switch (tool.tool) {
      case ToolType.select:
        final hit = hitTestTopmost(
          ref.read(editorControllerProvider).annotations,
          point,
          tolerance: 10 / mapper.scale, // ~10 display px regardless of zoom
        );
        ref.read(editorControllerProvider.notifier).select(hit?.id);
      case ToolType.text:
        _createTextual(
          TextAnnotation(
            id: IdGenerator.next(),
            color: tool.color,
            text: '',
            fontSize: tool.fontSize,
            position: point,
          ),
        );
      case ToolType.callout:
        // Tap-place: default tail pointing down-right of the bubble. The user
        // can drag the callout tool instead to aim the tail precisely.
        final anchor = mapper.clampToImage(point + const Offset(40, 60));
        _createTextual(
          CalloutAnnotation(
            id: IdGenerator.next(),
            color: tool.color,
            text: '',
            fontSize: tool.fontSize,
            position: point,
            anchor: anchor,
          ),
        );
      case ToolType.rectangle:
      case ToolType.circle:
      case ToolType.arrow:
      case ToolType.redact:
        break; // these are created by dragging
    }
  }

  /// Opens the text editor for a freshly built textual [base] annotation and
  /// commits it once the user confirms non-empty text. Cancelled or empty input
  /// discards the annotation.
  Future<void> _createTextual(Annotation base) async {
    final text = await showTextInputDialog(
      context,
      title: base is CalloutAnnotation ? '吹き出し' : 'テキスト',
    );
    if (!mounted || text == null || text.trim().isEmpty) return;
    final controller = ref.read(editorControllerProvider.notifier);
    final annotation = base.withText(text);
    controller.add(annotation);
    controller.select(annotation.id);
    // After placing text, switch to the select tool so the next tap moves the
    // annotation instead of opening the editor again.
    ref.read(toolControllerProvider.notifier).selectTool(ToolType.select);
  }

  /// Builds the in-progress annotation for the dragging tool. Returns null for
  /// tools that are not drag-created.
  Annotation? _buildDraft(ToolState tool, String id, Offset start, Offset end) {
    switch (tool.tool) {
      case ToolType.rectangle:
        return RectangleAnnotation(
          id: id,
          color: tool.color,
          strokeWidth: tool.strokeWidth,
          rect: Rect.fromPoints(start, end),
        );
      case ToolType.circle:
        return CircleAnnotation(
          id: id,
          color: tool.color,
          strokeWidth: tool.strokeWidth,
          rect: Rect.fromPoints(start, end),
        );
      case ToolType.arrow:
        return ArrowAnnotation(
          id: id,
          color: tool.color,
          strokeWidth: tool.strokeWidth,
          start: start,
          end: end,
        );
      case ToolType.redact:
        // A solid black rectangle that fully obscures whatever it covers.
        return RectangleAnnotation(
          id: id,
          color: const Color(0xFF000000),
          strokeWidth: tool.strokeWidth,
          rect: Rect.fromPoints(start, end),
          filled: true,
        );
      case ToolType.callout:
        // Drag from the point being annotated (anchor) to the bubble's
        // top-left (end). Text is filled in after the drag completes.
        return CalloutAnnotation(
          id: id,
          color: tool.color,
          text: '',
          fontSize: tool.fontSize,
          position: end,
          anchor: start,
        );
      case ToolType.select:
      case ToolType.text:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorControllerProvider);
    final loaded = state.image;
    final cropBox = ref.watch(cropControllerProvider);
    final cropping = cropBox != null;
    final peeking = ref.watch(peekControllerProvider);

    // Entering crop mode resets the zoom: zoom gestures are suspended during
    // crop anyway, and an identity view guarantees the unclipped canvas
    // (Clip.none below) never paints outside the inset gutter.
    ref.listen(cropControllerProvider, (previous, next) {
      if (previous == null && next != null) {
        _viewTransform.value = Matrix4.identity();
      }
    });

    // While cropping, inset the canvas horizontally so the crop handles stay
    // reachable inside the OS edge-swipe zone. Shrinking the LayoutBuilder's
    // constraints keeps the CoordinateMapper, painting, and hit testing in
    // sync on every animation frame, since they all derive from displaySize.
    return AnimatedPadding(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      padding: EdgeInsets.symmetric(horizontal: cropping ? _cropModeInset : 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final displaySize = constraints.biggest;
          // The surface can be 0x0 for a frame on cold start or fold/unfold;
          // CoordinateMapper (rightly) rejects empty sizes, so skip the frame.
          if (displaySize.isEmpty) return const SizedBox.shrink();
          _viewportSize = displaySize;
          final mapper = _mapperFor(displaySize, loaded);

          // Peeking hides annotations to reveal the underlying base image.
          final annotations = peeking
              ? const <Annotation>[]
              : state.annotations;

          // Listener captures the raw pointer-down (scene space) for precise hit
          // testing; painting fills the canvas.
          final content = Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => _pointerDownDisplay = e.localPosition,
            child: RepaintBoundary(
              child: SizedBox.fromSize(
                size: displaySize,
                child: Stack(
                  children: [
                    // Annotations (dimmed while cropping, hidden while peeking).
                    Opacity(
                      opacity: cropping ? 0.35 : 1.0,
                      child: CustomPaint(
                        size: displaySize,
                        painter: AnnotationPainter(
                          mapper: mapper,
                          annotations: annotations,
                          draft: _draft,
                          image: loaded?.image,
                          // Hide selection chrome under the crop mask / on peek.
                          selectedId: (cropping || peeking)
                              ? null
                              : state.selectedId,
                        ),
                      ),
                    ),
                    if (cropping)
                      CustomPaint(
                        size: displaySize,
                        painter: CropPainter(mapper: mapper, cropBox: cropBox),
                      ),
                  ],
                ),
              ),
            ),
          );

          // InteractiveViewer renders our transform (driven manually via
          // [_viewTransform]); its own pan/scale are disabled so single-finger
          // gestures can draw. Two-finger gestures zoom/pan (handled in
          // [_onInteractionUpdate] / [_applyZoom]). Because all pointer positions
          // are converted through the same controller (toScene), the existing
          // CoordinateMapper / hit-testing stays correct at any zoom. Zoom is
          // suspended while cropping to keep crop handles unambiguous.
          //
          // While cropping the clip is lifted so crop handles on the canvas
          // edge can draw their outer half into the inset gutter; the view is
          // reset to identity on crop entry, so nothing else overflows.
          return InteractiveViewer(
            transformationController: _viewTransform,
            panEnabled: false,
            scaleEnabled: false,
            clipBehavior: cropping ? Clip.none : Clip.hardEdge,
            onInteractionStart: (d) => _onInteractionStart(d, mapper),
            onInteractionUpdate: (d) => _onInteractionUpdate(d, mapper),
            onInteractionEnd: _onInteractionEnd,
            child: content,
          );
        },
      ),
    );
  }
}
