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
import 'about_screen.dart';
import 'export_settings_dialog.dart';
import 'text_input_dialog.dart';

enum _MenuAction {
  loadImage,
  exportImage,
  saveToGallery,
  clearAll,
  help,
  about,
}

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
                          title: Text('画像を選択'),
                        ),
                      ),
                      PopupMenuItem(
                        value: _MenuAction.saveToGallery,
                        enabled: hasImage,
                        child: const ListTile(
                          leading: Icon(Icons.download),
                          // Saves a separate copy (never overwrites the original).
                          title: Text('ギャラリーへ保存'),
                        ),
                      ),
                      PopupMenuItem(
                        value: _MenuAction.exportImage,
                        enabled: hasImage,
                        child: const ListTile(
                          leading: Icon(Icons.ios_share),
                          title: Text('共有・書き出し'),
                        ),
                      ),
                      const PopupMenuDivider(),
                      PopupMenuItem(
                        value: _MenuAction.clearAll,
                        enabled: state.annotations.isNotEmpty,
                        child: const ListTile(
                          leading: Icon(Icons.layers_clear),
                          title: Text('編集をクリア'),
                        ),
                      ),
                      const PopupMenuDivider(),
                      const PopupMenuItem(
                        value: _MenuAction.help,
                        child: ListTile(
                          leading: Icon(Icons.help_outline),
                          title: Text('使い方（Help）'),
                        ),
                      ),
                      const PopupMenuItem(
                        value: _MenuAction.about,
                        child: ListTile(
                          leading: Icon(Icons.info_outline),
                          title: Text('このアプリについて'),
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
      case _MenuAction.help:
        _showHelp(context);
      case _MenuAction.about:
        Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const AboutScreen()));
    }
  }

  // --- Help -----------------------------------------------------------------

  /// A scrollable, rounded dialog explaining the app's features.
  void _showHelp(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => const _HelpDialog(),
    );
  }

  // --- Image loading --------------------------------------------------------

  Future<void> _loadImage(BuildContext context, WidgetRef ref) async {
    try {
      final loaded = await ImageIO.pickImageFromGallery();
      if (loaded == null) return; // cancelled
      // A new background starts a fresh document (resets history).
      ref.read(editorControllerProvider.notifier).loadImage(loaded);
    } catch (_) {
      if (context.mounted) _snack(context, '画像の読み込みに失敗しました');
    }
  }

  // --- Export / share -------------------------------------------------------

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final loaded = ref.read(editorControllerProvider).image;
    if (loaded == null) {
      _snack(context, '先に画像を選択してください');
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
      _snack(context, shared ? '共有・書き出しが完了しました' : '共有・書き出しをキャンセルしました');
    } catch (_) {
      if (context.mounted) _snack(context, '共有・書き出しに失敗しました');
    }
  }

  /// Renders with the remembered settings and saves straight to the device
  /// gallery (more discoverable than the share sheet on Android).
  Future<void> _saveToGallery(BuildContext context, WidgetRef ref) async {
    final loaded = ref.read(editorControllerProvider).image;
    if (loaded == null) {
      _snack(context, '先に画像を選択してください');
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
      _snack(context, 'ギャラリーに保存しました');
    } catch (_) {
      if (context.mounted) _snack(context, '画像の保存に失敗しました');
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
      if (context.mounted) _snack(context, '切り抜きに失敗しました');
    }
  }

  // --- Text editing ---------------------------------------------------------

  Future<void> _editSelectedText(BuildContext context, WidgetRef ref) async {
    final selected = ref.read(editorControllerProvider).selected;
    if (selected is! TextualAnnotation) return;
    final text = await showTextInputDialog(
      context,
      initialText: selected.text,
      title: selected is CalloutAnnotation ? '吹き出し' : 'テキスト',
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

/// A rounded, scrollable dialog that walks the user through PictEdit's
/// features. Content is grouped into "basics" and "handy features".
class _HelpDialog extends StatelessWidget {
  const _HelpDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('PictEdit の使い方'),
      // Constrain height so long content scrolls rather than overflowing.
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: const [
              _HelpSection('◆ 基本的な使い方'),
              _HelpEntry(
                '🎨 描画とカスタマイズ',
                'ツールバーから矢印、四角、丸、テキストなどを選択して自由に書き込めます。'
                    '下部のパレットで色や線の太さ（6, 12, 20）の変更も可能です。',
              ),
              _HelpEntry(
                '✂️ 画像のトリミング',
                '上部メニューの一番左にあるアイコンから、画像の必要な部分だけを切り抜くことができます。',
              ),
              _HelpEntry(
                '↩️ 操作の取り消し・やり直し',
                '間違えても大丈夫です。上部メニューの矢印アイコンで、いつでも前の状態に戻したり、やり直したりできます。',
              ),
              _HelpEntry('🗑️ 編集のクリア', '上部メニューのゴミ箱アイコンで、追加した編集をすべて消去できます。'),
              SizedBox(height: 8),
              _HelpSection('◆ 便利な機能'),
              _HelpEntry(
                '📸 元画像との比較（Peek機能）',
                '上部メニューにある「目のアイコン」を【長押し】している間だけ、'
                    '編集前のオリジナル画像を表示して仕上がりを確認できます。',
              ),
              _HelpEntry(
                '🔍 キャンバスの拡大・縮小（ズーム・パン）',
                '画面を2本指でピンチイン・ピンチアウトすると、'
                    'キャンバスを自由に拡大・縮小・移動して細かい編集ができます。',
              ),
              _HelpEntry(
                '✍️ スムーズなテキスト入力',
                'テキストを入力・確定すると、自動的に「移動ツール（矢印アイコン）」に切り替わるため、'
                    'そのままスムーズに文字の位置を調整できます。',
              ),
              _HelpEntry(
                '🛡️ 機密情報の隠蔽（黒塗り）',
                'ツールバーの右端にある「塗りつぶし四角アイコン」を使うと、'
                    '見せたくない顔やパスワードを完全に黒で塗りつぶせます。',
              ),
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.end,
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('閉じる（Close）'),
        ),
      ],
    );
  }
}

/// A bold section heading inside the help dialog.
class _HelpSection extends StatelessWidget {
  const _HelpSection(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }
}

/// A single labelled feature explanation: bold title over a body paragraph.
class _HelpEntry extends StatelessWidget {
  const _HelpEntry(this.title, this.body);

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(body, style: theme.textTheme.bodyMedium?.copyWith(height: 1.4)),
        ],
      ),
    );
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
            // Size: stroke width or font size depending on context. Both chip
            // sets stay laid out (the hidden one keeps its size) so switching
            // tools never reflows the toolbar — a taller toolbar would shrink
            // the canvas, which must stay full width outside crop mode.
            Stack(
              alignment: Alignment.centerLeft,
              children: [
                Visibility(
                  visible: isTextualContext,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: Wrap(
                    spacing: 4,
                    children: [
                      for (final size in _fontPresets)
                        ChoiceChip(
                          label: Text('${size.toInt()}pt'),
                          selected: currentFont == size,
                          onSelected: (_) => applyFont(size),
                        ),
                    ],
                  ),
                ),
                Visibility(
                  visible: !isTextualContext,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: Wrap(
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
