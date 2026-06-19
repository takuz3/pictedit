import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../canvas/editor_canvas.dart';
import '../export/annotation_exporter.dart';
import '../image/image_crop.dart';
import '../image/image_io.dart';
import '../models/annotation.dart';
import '../state/crop_controller.dart';
import '../state/editor_controller.dart';
import '../state/export_settings_controller.dart';
import '../state/peek_controller.dart';
import '../state/tool_controller.dart';
import 'export_settings_dialog.dart';
import 'text_input_dialog.dart';

enum _MenuAction { loadImage, exportImage, saveToGallery, clearAll }

/// Top-level editing screen: a toolbar over the interactive canvas.
class EditorScreen extends ConsumerWidget {
  const EditorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorControllerProvider);
    final controller = ref.read(editorControllerProvider.notifier);
    final hasImage = state.image != null;
    final cropping = ref.watch(cropControllerProvider) != null;
    final canEditText = state.selected is TextualAnnotation;

    return Scaffold(
      appBar: AppBar(
        // No app-name title: action icons span the full bar width.
        automaticallyImplyLeading: false,
        titleSpacing: 8,
        title: cropping
            ? Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Cancel crop',
                    icon: const Icon(Icons.close),
                    onPressed: () => _cancelCrop(ref),
                  ),
                  const Text('Crop'),
                  IconButton(
                    tooltip: 'Apply crop',
                    icon: const Icon(Icons.check),
                    onPressed: () => _applyCrop(context, ref),
                  ),
                ],
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Crop',
                    icon: const Icon(Icons.crop),
                    onPressed: hasImage ? () => _enterCrop(ref) : null,
                  ),
                  _PeekButton(enabled: hasImage),
                  IconButton(
                    tooltip: 'Edit text',
                    icon: const Icon(Icons.edit_note),
                    onPressed: canEditText
                        ? () => _editSelectedText(context, ref)
                        : null,
                  ),
                  IconButton(
                    tooltip: 'Undo',
                    icon: const Icon(Icons.undo),
                    onPressed: state.canUndo ? controller.undo : null,
                  ),
                  IconButton(
                    tooltip: 'Redo',
                    icon: const Icon(Icons.redo),
                    onPressed: state.canRedo ? controller.redo : null,
                  ),
                  IconButton(
                    tooltip: 'Delete selected',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: state.selectedId == null
                        ? null
                        : () => controller.remove(state.selectedId!),
                  ),
                  PopupMenuButton<_MenuAction>(
                    onSelected: (action) => _onMenu(context, ref, action),
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: _MenuAction.loadImage,
                        child: ListTile(
                          leading: Icon(Icons.image_outlined),
                          title: Text('Load image…'),
                        ),
                      ),
                      PopupMenuItem(
                        value: _MenuAction.saveToGallery,
                        enabled: hasImage,
                        child: const ListTile(
                          leading: Icon(Icons.download),
                          title: Text('Save to Gallery'),
                        ),
                      ),
                      PopupMenuItem(
                        value: _MenuAction.exportImage,
                        enabled: hasImage,
                        child: const ListTile(
                          leading: Icon(Icons.ios_share),
                          title: Text('Export / Share…'),
                        ),
                      ),
                      const PopupMenuDivider(),
                      PopupMenuItem(
                        value: _MenuAction.clearAll,
                        enabled: state.annotations.isNotEmpty,
                        child: const ListTile(
                          leading: Icon(Icons.layers_clear),
                          title: Text('Clear annotations'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
      ),
      // SafeArea keeps the toolbar and canvas clear of the status bar / notch
      // and the home indicator; the extra bottom margin keeps crop/drag handles
      // away from the Android gesture bar.
      body: const SafeArea(
        minimum: EdgeInsets.only(bottom: 24),
        child: Column(
          children: [
            _Toolbar(),
            Divider(height: 1),
            Expanded(child: EditorCanvas()),
          ],
        ),
      ),
    );
  }

  // --- Menu dispatch --------------------------------------------------------

  void _onMenu(BuildContext context, WidgetRef ref, _MenuAction action) {
    switch (action) {
      case _MenuAction.loadImage:
        _loadImage(context, ref);
      case _MenuAction.exportImage:
        _export(context, ref);
      case _MenuAction.saveToGallery:
        _saveToGallery(context, ref);
      case _MenuAction.clearAll:
        ref.read(editorControllerProvider.notifier).clear();
    }
  }

  // --- Image loading --------------------------------------------------------

  Future<void> _loadImage(BuildContext context, WidgetRef ref) async {
    try {
      final loaded = await ImageIO.pickImageFromGallery();
      if (loaded == null) return; // cancelled
      // A new background starts a fresh document (resets history).
      ref.read(editorControllerProvider.notifier).loadImage(loaded);
    } catch (_) {
      if (context.mounted) _snack(context, 'Could not load image');
    }
  }

  // --- Export / share -------------------------------------------------------

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final loaded = ref.read(editorControllerProvider).image;
    if (loaded == null) {
      _snack(context, 'Load an image first');
      return;
    }
    final chosen = await showExportSettingsDialog(
      context,
      initial: ref.read(exportSettingsProvider),
    );
    if (chosen == null || !context.mounted) return;
    ref.read(exportSettingsProvider.notifier).set(chosen); // remember choice
    try {
      final bytes = await AnnotationExporter.export(
        imageSize: loaded.size,
        annotations: ref.read(editorControllerProvider).annotations,
        image: loaded.image,
        settings: chosen,
      );
      // The native share sheet lets the user save to Photos/Files, copy, or send.
      final shared = await ImageIO.shareImageBytes(
        bytes,
        fileExtension: chosen.format.fileExtension,
        mimeType: chosen.format.mimeType,
      );
      if (!context.mounted) return;
      _snack(context, shared ? 'Exported successfully' : 'Export dismissed');
    } catch (_) {
      if (context.mounted) _snack(context, 'Export failed');
    }
  }

  /// Renders with the remembered settings and saves straight to the device
  /// gallery (more discoverable than the share sheet on Android).
  Future<void> _saveToGallery(BuildContext context, WidgetRef ref) async {
    final loaded = ref.read(editorControllerProvider).image;
    if (loaded == null) {
      _snack(context, 'Load an image first');
      return;
    }
    try {
      final bytes = await AnnotationExporter.export(
        imageSize: loaded.size,
        annotations: ref.read(editorControllerProvider).annotations,
        image: loaded.image,
        settings: ref.read(exportSettingsProvider),
      );
      await ImageIO.saveToGallery(
        bytes,
        name: 'pictedit_${DateTime.now().millisecondsSinceEpoch}',
      );
      if (!context.mounted) return;
      _snack(context, 'Saved to Gallery');
    } catch (_) {
      if (context.mounted) _snack(context, 'Save to Gallery failed');
    }
  }

  // --- Crop -----------------------------------------------------------------

  void _enterCrop(WidgetRef ref) {
    final image = ref.read(editorControllerProvider).image;
    if (image == null) return;
    // Start from the whole image; the user shrinks the box from there.
    ref.read(cropControllerProvider.notifier).begin(Offset.zero & image.size);
  }

  void _cancelCrop(WidgetRef ref) =>
      ref.read(cropControllerProvider.notifier).cancel();

  Future<void> _applyCrop(BuildContext context, WidgetRef ref) async {
    final cropRect = ref.read(cropControllerProvider);
    final image = ref.read(editorControllerProvider).image;
    if (cropRect == null || image == null) return;
    try {
      final cropped = await cropLoadedImage(image, cropRect);
      if (!context.mounted) return;
      // Single undoable action: swaps the image and shifts annotation coords.
      ref.read(editorControllerProvider.notifier).crop(cropRect, cropped);
      ref.read(cropControllerProvider.notifier).cancel();
    } catch (_) {
      if (context.mounted) _snack(context, 'Crop failed');
    }
  }

  // --- Text editing ---------------------------------------------------------

  Future<void> _editSelectedText(BuildContext context, WidgetRef ref) async {
    final selected = ref.read(editorControllerProvider).selected;
    if (selected is! TextualAnnotation) return;
    final text = await showTextInputDialog(
      context,
      initialText: selected.text,
      title: selected is CalloutAnnotation ? 'Callout' : 'Text',
    );
    if (text == null || text.trim().isEmpty) return;
    ref.read(editorControllerProvider.notifier).setSelectedText(text);
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Eye button that hides annotations while held, revealing the base image so
/// the user can verify nothing (e.g. a redaction) was missed.
class _PeekButton extends ConsumerWidget {
  const _PeekButton({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(peekControllerProvider.notifier);
    return Listener(
      onPointerDown: enabled ? (_) => notifier.set(true) : null,
      onPointerUp: (_) => notifier.set(false),
      onPointerCancel: (_) => notifier.set(false),
      child: IconButton(
        tooltip: 'Hold to preview the original',
        icon: const Icon(Icons.visibility),
        // Press-and-hold drives the peek (via the Listener); a plain tap no-ops.
        onPressed: enabled ? () {} : null,
      ),
    );
  }
}

class _Toolbar extends ConsumerWidget {
  const _Toolbar();

  static const _tools = {
    ToolType.select: Icons.near_me,
    ToolType.rectangle: Icons.crop_square,
    ToolType.circle: Icons.circle_outlined,
    ToolType.arrow: Icons.north_east,
    ToolType.text: Icons.title,
    ToolType.callout: Icons.chat_bubble_outline,
    ToolType.redact: Icons.square, // solid square = black-out / redact
  };

  static const _palette = [
    Color(0xFFFF3B30), // red
    Color(0xFF007AFF), // blue
    Color(0xFF34C759), // green
    Color(0xFFFFCC00), // yellow
    Color(0xFF000000), // black
    Color(0xFFFFFFFF), // white
  ];

  // Scaled up for high-DPI phone screens.
  static const _strokePresets = [6.0, 12.0, 20.0];
  static const _fontPresets = [48.0, 72.0, 96.0, 144.0];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tool = ref.watch(toolControllerProvider);
    final toolController = ref.read(toolControllerProvider.notifier);
    final state = ref.watch(editorControllerProvider);
    final editor = ref.read(editorControllerProvider.notifier);
    final selected = state.selected;

    // Size controls follow the selection if there is one, otherwise the tool.
    final isTextualContext =
        selected is TextualAnnotation ||
        (selected == null &&
            (tool.tool == ToolType.text || tool.tool == ToolType.callout));
    final currentStroke = selected is StrokedAnnotation
        ? selected.strokeWidth
        : tool.strokeWidth;
    final currentFont = selected is TextualAnnotation
        ? selected.fontSize
        : tool.fontSize;

    void applyColor(Color color) {
      toolController.setColor(color);
      editor.recolorSelected(color);
    }

    void applyStroke(double width) {
      toolController.setStrokeWidth(width);
      editor.setSelectedStrokeWidth(width);
    }

    void applyFont(double size) {
      toolController.setFontSize(size);
      editor.setSelectedFontSize(size);
    }

    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // Tools
            Wrap(
              spacing: 4,
              children: [
                for (final entry in _tools.entries)
                  IconButton(
                    tooltip: entry.key.name,
                    isSelected: tool.tool == entry.key,
                    onPressed: () => toolController.selectTool(entry.key),
                    icon: Icon(entry.value),
                    style: IconButton.styleFrom(
                      backgroundColor: tool.tool == entry.key
                          ? Theme.of(context).colorScheme.primaryContainer
                          : null,
                    ),
                  ),
              ],
            ),
            const _VDivider(),
            // Colors
            Wrap(
              spacing: 4,
              children: [
                for (final color in _palette)
                  _ColorSwatch(
                    color: color,
                    selected: tool.color == color,
                    onTap: () => applyColor(color),
                  ),
              ],
            ),
            const _VDivider(),
            // Size: stroke width or font size depending on context.
            if (isTextualContext)
              Wrap(
                spacing: 4,
                children: [
                  for (final size in _fontPresets)
                    ChoiceChip(
                      label: Text('${size.toInt()}pt'),
                      selected: currentFont == size,
                      onSelected: (_) => applyFont(size),
                    ),
                ],
              )
            else
              Wrap(
                spacing: 4,
                children: [
                  for (final width in _strokePresets)
                    ChoiceChip(
                      label: Text('${width.toInt()}'),
                      selected: currentStroke == width,
                      onSelected: (_) => applyStroke(width),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // The visible swatch is 28dp, but the tappable area is at least 44x44dp for
    // comfortable touch on phones.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected
                    ? Theme.of(context).colorScheme.primary
                    : Colors.black26,
                width: selected ? 3 : 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VDivider extends StatelessWidget {
  const _VDivider();

  @override
  Widget build(BuildContext context) =>
      const SizedBox(height: 28, child: VerticalDivider(width: 1));
}
