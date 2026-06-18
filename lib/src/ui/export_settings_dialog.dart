import 'package:flutter/material.dart';

import '../models/export_settings.dart';

/// Shows a compact export configuration dialog (format, JPEG quality, max size)
/// pre-filled with [initial]. Returns the chosen settings, or null if cancelled.
Future<ExportSettings?> showExportSettingsDialog(
  BuildContext context, {
  required ExportSettings initial,
}) {
  return showDialog<ExportSettings>(
    context: context,
    builder: (context) => _ExportSettingsDialog(initial: initial),
  );
}

class _ExportSettingsDialog extends StatefulWidget {
  const _ExportSettingsDialog({required this.initial});

  final ExportSettings initial;

  @override
  State<_ExportSettingsDialog> createState() => _ExportSettingsDialogState();
}

class _ExportSettingsDialogState extends State<_ExportSettingsDialog> {
  late ExportSettings _settings = widget.initial;

  @override
  Widget build(BuildContext context) {
    final isJpeg = _settings.format == ExportFormat.jpeg;
    return AlertDialog(
      title: const Text('Export'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Format'),
          const SizedBox(height: 8),
          SegmentedButton<ExportFormat>(
            segments: const [
              ButtonSegment(
                value: ExportFormat.png,
                label: Text('PNG'),
                icon: Icon(Icons.image_outlined),
              ),
              ButtonSegment(
                value: ExportFormat.jpeg,
                label: Text('JPEG'),
                icon: Icon(Icons.compress),
              ),
            ],
            selected: {_settings.format},
            onSelectionChanged: (s) =>
                setState(() => _settings = _settings.copyWith(format: s.first)),
          ),
          if (isJpeg) ...[
            const SizedBox(height: 16),
            Text('Quality: ${_settings.quality}'),
            Slider(
              min: 1,
              max: 100,
              divisions: 99,
              value: _settings.quality.toDouble(),
              label: '${_settings.quality}',
              onChanged: (v) => setState(
                  () => _settings = _settings.copyWith(quality: v.round())),
            ),
          ],
          const SizedBox(height: 16),
          const Text('Max size (longest side)'),
          const SizedBox(height: 8),
          DropdownButton<int?>(
            isExpanded: true,
            value: _settings.maxDimension,
            items: [
              const DropdownMenuItem(value: null, child: Text('Original size')),
              for (final preset in ExportSettings.presetMaxDimensions)
                DropdownMenuItem(value: preset, child: Text('$preset px')),
            ],
            onChanged: (value) => setState(() => _settings = _settings.copyWith(
                  maxDimension: value,
                  clearMaxDimension: value == null,
                )),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_settings),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
