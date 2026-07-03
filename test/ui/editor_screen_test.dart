import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/canvas/editor_canvas.dart';
import 'package:skitch_lite/src/ui/editor_screen.dart';

void main() {
  testWidgets(
    'canvas size is identical across tool modes (full width outside crop)',
    (tester) async {
      // Narrow enough (Galaxy Z Fold cover screen class) that the wider
      // font-size chips would wrap the toolbar onto an extra row — shrinking
      // the canvas — if their footprint were not reserved up front.
      await tester.binding.setSurfaceSize(const Size(392, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: EditorScreen())),
      );
      await tester.pumpAndSettle();

      final withShapeTool = tester.getSize(find.byType(EditorCanvas));

      await tester.tap(find.byIcon(Icons.title)); // text tool
      await tester.pumpAndSettle();
      final withTextTool = tester.getSize(find.byType(EditorCanvas));

      await tester.tap(find.byIcon(Icons.chat_bubble_outline)); // callout tool
      await tester.pumpAndSettle();
      final withCalloutTool = tester.getSize(find.byType(EditorCanvas));

      expect(withTextTool, withShapeTool);
      expect(withCalloutTool, withShapeTool);
    },
  );
}
