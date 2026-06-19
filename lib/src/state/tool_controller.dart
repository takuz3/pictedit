import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The interaction tools available on the canvas.
enum ToolType {
  /// Select / move existing annotations (no creation).
  select,
  rectangle,
  arrow,
  circle,
  text,
  callout,

  /// Black-out / redact: draws a solid filled rectangle to obscure content.
  redact,
}

/// The active tool plus the style new annotations are created with.
class ToolState {
  const ToolState({
    this.tool = ToolType.rectangle,
    this.color = const Color(0xFFFF3B30), // iOS-style red
    this.strokeWidth = 6, // larger default for high-DPI phone screens
    this.fontSize = 72, // large enough to read on high-DPI phone photos
  });

  final ToolType tool;
  final Color color;

  /// Stroke thickness in *image* pixels (consistent with [Annotation]).
  final double strokeWidth;

  /// Font size in *image* pixels for text/callout tools.
  final double fontSize;

  /// Whether the active tool creates new annotations (vs. selecting them).
  bool get isDrawingTool => tool != ToolType.select;

  ToolState copyWith({
    ToolType? tool,
    Color? color,
    double? strokeWidth,
    double? fontSize,
  }) {
    return ToolState(
      tool: tool ?? this.tool,
      color: color ?? this.color,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      fontSize: fontSize ?? this.fontSize,
    );
  }
}

/// Holds the active tool and style selections.
class ToolController extends Notifier<ToolState> {
  @override
  ToolState build() => const ToolState();

  void selectTool(ToolType tool) => state = state.copyWith(tool: tool);

  void setColor(Color color) => state = state.copyWith(color: color);

  void setStrokeWidth(double width) =>
      state = state.copyWith(strokeWidth: width);

  void setFontSize(double size) => state = state.copyWith(fontSize: size);
}

final toolControllerProvider =
    NotifierProvider<ToolController, ToolState>(ToolController.new);
