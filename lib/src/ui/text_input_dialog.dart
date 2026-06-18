import 'package:flutter/material.dart';

/// Shows a simple modal text editor used for both creating and editing text /
/// callout annotations.
///
/// Returns the entered string, or null if the user cancelled. An empty/blank
/// result is returned as-is so the caller can decide whether to discard it.
Future<String?> showTextInputDialog(
  BuildContext context, {
  String initialText = '',
  String title = 'Text',
}) {
  return showDialog<String>(
    context: context,
    builder: (context) =>
        _TextInputDialog(initialText: initialText, title: title),
  );
}

/// Owns the [TextEditingController] so it is disposed only after the dialog (and
/// its exit transition) is fully torn down.
class _TextInputDialog extends StatefulWidget {
  const _TextInputDialog({required this.initialText, required this.title});

  final String initialText;
  final String title;

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText)
      ..selection = TextSelection.collapsed(offset: widget.initialText.length);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLines: null,
        textInputAction: TextInputAction.newline,
        decoration: const InputDecoration(
          hintText: 'Enter text…',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('OK'),
        ),
      ],
    );
  }
}
