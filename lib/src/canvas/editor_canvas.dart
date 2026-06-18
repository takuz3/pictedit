import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../image/loaded_image.dart';
import '../models/annotation.dart';
import '../models/annotation_styling.dart';
import '../state/crop_controller.dart';
import '../state/editor_controller.dart';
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

  void _onPanStart(DragStartDetails details, CoordinateMapper mapper) {
    final cropBox = ref.read(cropControllerProvider);
    if (cropBox != null) {
      _cropPanStart(details, mapper, cropBox);
      return;
    }
    final tool = ref.read(toolControllerProvider);
    if (tool.isDrawingTool) {
      final start = mapper.clampToImage(mapper.toImage(details.localPosition));
      _mode = _DragMode.draw;
      _dragStart = start;
      _dragTool = tool;
      _draftId = IdGenerator.next();
      _draft.value = _buildDraft(tool, _draftId!, start, start);
      return;
    }
    _selectPanStart(details, mapper);
  }

  /// Select tool: decide whether the drag resizes (handle), moves (body) or
  /// deselects (empty canvas).
  void _selectPanStart(DragStartDetails details, CoordinateMapper mapper) {
    final editor = ref.read(editorControllerProvider.notifier);
    final state = ref.read(editorControllerProvider);
    final downDisplay = _pointerDownDisplay ?? details.localPosition;
    final imagePoint = mapper.toImage(downDisplay);

    // 1) A resize handle of the current selection takes priority.
    final selected = state.selected;
    if (selected != null) {
      for (final handle in handlesFor(selected)) {
        final handleDisplay = mapper.toDisplay(handle.position);
        if ((handleDisplay - downDisplay).distance <= _handleHitRadius) {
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

  void _cropPanStart(
    DragStartDetails details,
    CoordinateMapper mapper,
    Rect cropBox,
  ) {
    final downDisplay = _pointerDownDisplay ?? details.localPosition;
    _cropOriginal = cropBox;

    // A handle takes priority over moving the whole box.
    for (final entry in cropHandlePositions(cropBox).entries) {
      final handleDisplay = mapper.toDisplay(entry.value);
      if ((handleDisplay - downDisplay).distance <= _handleHitRadius) {
        _cropHandle = entry.key;
        return;
      }
    }
    // Otherwise, dragging inside the box moves it.
    final imagePoint = mapper.toImage(downDisplay);
    if (cropBox.contains(imagePoint)) {
      _cropMoveStart = imagePoint;
    } else {
      _cropOriginal = null; // started outside; ignore the drag
    }
  }

  void _cropPanUpdate(DragUpdateDetails details, CoordinateMapper mapper) {
    final original = _cropOriginal;
    if (original == null) return;
    final crop = ref.read(cropControllerProvider.notifier);
    final imageSize = mapper.imageSize;
    if (_cropHandle != null) {
      final point = mapper.toImage(details.localPosition);
      crop.update(resizeCropBox(original, _cropHandle!, point, imageSize));
    } else if (_cropMoveStart != null) {
      final current = mapper.toImage(details.localPosition);
      crop.update(moveCropBox(original, current - _cropMoveStart!, imageSize));
    }
  }

  void _resetCropDrag() {
    _cropOriginal = null;
    _cropHandle = null;
    _cropMoveStart = null;
  }

  void _onPanUpdate(DragUpdateDetails details, CoordinateMapper mapper) {
    if (_cropOriginal != null) {
      _cropPanUpdate(details, mapper);
      return;
    }
    switch (_mode) {
      case _DragMode.draw:
        final start = _dragStart;
        final tool = _dragTool;
        if (start == null || tool == null) return;
        final current = mapper.clampToImage(
          mapper.toImage(details.localPosition),
        );
        _draft.value = _buildDraft(tool, _draftId!, start, current);
      case _DragMode.move:
        _updateMove(details, mapper);
      case _DragMode.resize:
        _updateResize(details, mapper);
      case _DragMode.none:
        break;
    }
  }

  void _updateMove(DragUpdateDetails details, CoordinateMapper mapper) {
    final original = _editOriginal;
    final start = _moveStartImage;
    if (original == null || start == null) return;
    final current = mapper.toImage(details.localPosition);
    final delta = _clampMoveDelta(original, current - start, mapper.imageSize);
    ref
        .read(editorControllerProvider.notifier)
        .liveReplace(original.translate(delta));
  }

  void _updateResize(DragUpdateDetails details, CoordinateMapper mapper) {
    final original = _editOriginal;
    final handle = _activeHandle;
    if (original == null || handle == null) return;
    final point = mapper.clampToImage(mapper.toImage(details.localPosition));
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

  void _onPanEnd(DragEndDetails details) {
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

  void _onTapUp(TapUpDetails details, CoordinateMapper mapper) {
    // No annotation edits while in crop mode.
    if (ref.read(cropControllerProvider) != null) return;
    final tool = ref.read(toolControllerProvider);
    final point = mapper.clampToImage(mapper.toImage(details.localPosition));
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
        break; // these are created by dragging
    }
  }

  /// Opens the text editor for a freshly built textual [base] annotation and
  /// commits it once the user confirms non-empty text. Cancelled or empty input
  /// discards the annotation.
  Future<void> _createTextual(Annotation base) async {
    final text = await showTextInputDialog(
      context,
      title: base is CalloutAnnotation ? 'Callout' : 'Text',
    );
    if (!mounted || text == null || text.trim().isEmpty) return;
    final controller = ref.read(editorControllerProvider.notifier);
    final annotation = base.withText(text);
    controller.add(annotation);
    controller.select(annotation.id);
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

    return LayoutBuilder(
      builder: (context, constraints) {
        final displaySize = constraints.biggest;
        final mapper = _mapperFor(displaySize, loaded);

        return Listener(
          // Capture the raw down position before the pan slop is consumed.
          onPointerDown: (e) => _pointerDownDisplay = e.localPosition,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _onTapUp(d, mapper),
            onPanStart: (d) => _onPanStart(d, mapper),
            onPanUpdate: (d) => _onPanUpdate(d, mapper),
            onPanEnd: _onPanEnd,
            child: RepaintBoundary(
              child: SizedBox.fromSize(
                size: displaySize,
                child: Stack(
                  children: [
                    // Annotations (dimmed while cropping).
                    Opacity(
                      opacity: cropping ? 0.35 : 1.0,
                      child: CustomPaint(
                        size: displaySize,
                        painter: AnnotationPainter(
                          mapper: mapper,
                          annotations: state.annotations,
                          draft: _draft,
                          image: loaded?.image,
                          // Hide selection chrome under the crop mask.
                          selectedId: cropping ? null : state.selectedId,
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
          ),
        );
      },
    );
  }
}
