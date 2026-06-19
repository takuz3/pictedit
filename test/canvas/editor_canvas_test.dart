import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/canvas/editor_canvas.dart';
import 'package:skitch_lite/src/models/annotation.dart';
import 'package:skitch_lite/src/state/editor_controller.dart';
import 'package:skitch_lite/src/state/tool_controller.dart';

void main() {
  late ProviderContainer container;

  Future<void> pumpCanvas(WidgetTester tester) async {
    container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: EditorCanvas()),
        ),
      ),
    );
  }

  testWidgets('dragging with the rectangle tool creates a RectangleAnnotation',
      (tester) async {
    await pumpCanvas(tester);
    // rectangle is the default tool.
    await tester.drag(find.byType(EditorCanvas), const Offset(120, 80));
    await tester.pump();

    final state = container.read(editorControllerProvider);
    expect(state.annotations, hasLength(1));
    expect(state.annotations.single, isA<RectangleAnnotation>());
    // The created shape is auto-selected.
    expect(state.selectedId, state.annotations.single.id);
  });

  testWidgets('dragging with the arrow tool creates an ArrowAnnotation',
      (tester) async {
    await pumpCanvas(tester);
    container.read(toolControllerProvider.notifier).selectTool(ToolType.arrow);
    await tester.drag(find.byType(EditorCanvas), const Offset(150, 0));
    await tester.pump();

    final state = container.read(editorControllerProvider);
    expect(state.annotations.single, isA<ArrowAnnotation>());
  });

  testWidgets('a tiny drag (accidental tap) creates nothing', (tester) async {
    await pumpCanvas(tester);
    await tester.drag(find.byType(EditorCanvas), const Offset(1, 1));
    await tester.pump();
    expect(container.read(editorControllerProvider).annotations, isEmpty);
  });

  testWidgets('text tool: tapping opens the editor and creates a TextAnnotation',
      (tester) async {
    await pumpCanvas(tester);
    container.read(toolControllerProvider.notifier).selectTool(ToolType.text);

    await tester.tap(find.byType(EditorCanvas));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final state = container.read(editorControllerProvider);
    expect(state.annotations.single, isA<TextAnnotation>());
    expect((state.annotations.single as TextAnnotation).text, 'Hello');
    expect(state.selectedId, state.annotations.single.id);
  });

  testWidgets('redact tool draws a solid black filled rectangle',
      (tester) async {
    await pumpCanvas(tester);
    container.read(toolControllerProvider.notifier).selectTool(ToolType.redact);
    await tester.drag(find.byType(EditorCanvas), const Offset(120, 80));
    await tester.pump();

    final a = container.read(editorControllerProvider).annotations.single
        as RectangleAnnotation;
    expect(a.filled, isTrue);
    expect(a.color, const Color(0xFF000000));
  });

  testWidgets('placing text switches the active tool back to select',
      (tester) async {
    await pumpCanvas(tester);
    container.read(toolControllerProvider.notifier).selectTool(ToolType.text);

    await tester.tap(find.byType(EditorCanvas));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Hi');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(container.read(toolControllerProvider).tool, ToolType.select);
  });

  testWidgets('text tool: cancelling the editor creates nothing',
      (tester) async {
    await pumpCanvas(tester);
    container.read(toolControllerProvider.notifier).selectTool(ToolType.text);

    await tester.tap(find.byType(EditorCanvas));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(container.read(editorControllerProvider).annotations, isEmpty);
  });

  testWidgets('callout tool: tap-place creates a CalloutAnnotation with text',
      (tester) async {
    await pumpCanvas(tester);
    container.read(toolControllerProvider.notifier).selectTool(ToolType.callout);

    await tester.tap(find.byType(EditorCanvas));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Note');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final annotation =
        container.read(editorControllerProvider).annotations.single;
    expect(annotation, isA<CalloutAnnotation>());
    expect((annotation as CalloutAnnotation).text, 'Note');
  });

  testWidgets('select tool: dragging a shape body moves it as one undo step',
      (tester) async {
    await pumpCanvas(tester);
    // Draw a rectangle (rectangle is the default tool).
    final center = tester.getCenter(find.byType(EditorCanvas));
    await tester.drag(find.byType(EditorCanvas), const Offset(120, 80));
    await tester.pump();
    final created = container.read(editorControllerProvider).annotations.single
        as RectangleAnnotation;
    final historyAfterCreate = container.read(editorControllerProvider).past.length;

    // Move the body down-right with the select tool. (Exact pixel deltas are
    // covered by the pure unit tests; here we verify the gesture wiring.)
    container.read(toolControllerProvider.notifier).selectTool(ToolType.select);
    await tester.dragFrom(center + const Offset(60, 40), const Offset(40, 30));
    await tester.pump();

    final moved = container.read(editorControllerProvider).annotations.single
        as RectangleAnnotation;
    expect(moved.rect.left, greaterThan(created.rect.left)); // moved right
    expect(moved.rect.top, greaterThan(created.rect.top)); // moved down
    expect(moved.rect.size, created.rect.size); // size preserved on move
    expect(container.read(editorControllerProvider).past.length,
        historyAfterCreate + 1);

    // Undo restores the original position exactly.
    container.read(editorControllerProvider.notifier).undo();
    final restored = container.read(editorControllerProvider).annotations.single
        as RectangleAnnotation;
    expect(restored.rect, created.rect);
  });

  testWidgets('select tool: dragging a corner handle resizes as one undo step',
      (tester) async {
    await pumpCanvas(tester);
    final origin = tester.getTopLeft(find.byType(EditorCanvas));
    await tester.drag(find.byType(EditorCanvas), const Offset(120, 80));
    await tester.pump();
    final created = container.read(editorControllerProvider).annotations.single
        as RectangleAnnotation;
    final historyAfterCreate =
        container.read(editorControllerProvider).past.length;

    // The shape is auto-selected after drawing. Grab its bottom-right handle
    // and drag it outward.
    container.read(toolControllerProvider.notifier).selectTool(ToolType.select);
    final handleGlobal = origin + created.rect.bottomRight;
    await tester.dragFrom(handleGlobal, const Offset(40, 30));
    await tester.pump();

    final resized = container.read(editorControllerProvider).annotations.single
        as RectangleAnnotation;
    expect(resized.rect.right, greaterThan(created.rect.right)); // grew right
    expect(resized.rect.bottom, greaterThan(created.rect.bottom)); // grew down
    expect(resized.rect.topLeft, created.rect.topLeft); // opposite corner pinned
    expect(container.read(editorControllerProvider).past.length,
        historyAfterCreate + 1);

    // Undo restores the original size.
    container.read(editorControllerProvider.notifier).undo();
    final restored = container.read(editorControllerProvider).annotations.single
        as RectangleAnnotation;
    expect(restored.rect, created.rect);
  });

  testWidgets('select tool taps to select and deselect a shape',
      (tester) async {
    await pumpCanvas(tester);

    // Draw a rectangle from the canvas center outward.
    final center = tester.getCenter(find.byType(EditorCanvas));
    await tester.drag(find.byType(EditorCanvas), const Offset(120, 80));
    await tester.pump();
    final controller = container.read(editorControllerProvider.notifier);
    controller.select(null); // clear auto-selection from drawing

    // Switch to select tool and tap inside the rectangle.
    container.read(toolControllerProvider.notifier).selectTool(ToolType.select);
    await tester.tapAt(center + const Offset(60, 40));
    await tester.pump();
    expect(container.read(editorControllerProvider).selectedId, isNotNull);

    // Tapping empty canvas deselects.
    await tester.tapAt(center - const Offset(40, 40));
    await tester.pump();
    expect(container.read(editorControllerProvider).selectedId, isNull);
  });
}
