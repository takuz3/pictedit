import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skitch_lite/src/models/annotation.dart';
import 'package:skitch_lite/src/state/editor_controller.dart';
import 'package:skitch_lite/src/state/editor_state.dart';

const red = Color(0xFFFF0000);

RectangleAnnotation rect(String id,
        {Rect r = const Rect.fromLTWH(0, 0, 10, 10)}) =>
    RectangleAnnotation(id: id, color: red, strokeWidth: 1, rect: r);

late ProviderContainer container;
late EditorController controller;
EditorState get state => container.read(editorControllerProvider);

void main() {
  setUp(() {
    container = ProviderContainer();
    controller = container.read(editorControllerProvider.notifier);
  });
  tearDown(() => container.dispose());

  group('atomic edits', () {
    test('starts empty with no history', () {
      expect(state.annotations, isEmpty);
      expect(state.canUndo, isFalse);
      expect(state.canRedo, isFalse);
    });

    test('add appends and records history', () {
      controller.add(rect('a'));
      expect(state.annotations.single.id, 'a');
      expect(state.canUndo, isTrue);
    });

    test('remove drops by id and clears its selection', () {
      controller
        ..add(rect('a'))
        ..add(rect('b'))
        ..select('a')
        ..remove('a');
      expect(state.annotations.single.id, 'b');
      expect(state.selectedId, isNull);
    });

    test('replace swaps the matching annotation in place', () {
      controller
        ..add(rect('a'))
        ..add(rect('b'));
      controller.replace(rect('a', r: const Rect.fromLTWH(5, 5, 1, 1)));
      expect(state.annotations.first.bounds, const Rect.fromLTWH(5, 5, 1, 1));
      expect(state.annotations.map((e) => e.id), ['a', 'b']);
    });

    test('replace of unknown id is a no-op without history churn', () {
      controller.add(rect('a'));
      final before = state.past.length;
      controller.replace(rect('zzz'));
      expect(state.past.length, before);
    });
  });

  group('undo / redo', () {
    test('undo restores previous document, redo reapplies', () {
      controller
        ..add(rect('a'))
        ..add(rect('b'));
      expect(state.annotations.length, 2);

      controller.undo();
      expect(state.annotations.map((e) => e.id), ['a']);
      expect(state.canRedo, isTrue);

      controller.redo();
      expect(state.annotations.map((e) => e.id), ['a', 'b']);
    });

    test('a new edit after undo clears the redo stack', () {
      controller
        ..add(rect('a'))
        ..add(rect('b'))
        ..undo();
      expect(state.canRedo, isTrue);
      controller.add(rect('c'));
      expect(state.canRedo, isFalse);
      expect(state.annotations.map((e) => e.id), ['a', 'c']);
    });

    test('undo/redo are safe no-ops at the stack boundaries', () {
      controller.undo();
      controller.redo();
      expect(state.annotations, isEmpty);
    });

    test('full undo returns to the empty initial document', () {
      controller
        ..add(rect('a'))
        ..add(rect('b'))
        ..undo()
        ..undo();
      expect(state.annotations, isEmpty);
      expect(state.canUndo, isFalse);
    });
  });

  group('transactions (continuous drag)', () {
    test('many live updates collapse into a single undo entry', () {
      controller.add(rect('a'));
      final historyBefore = state.past.length;

      controller.beginTransaction();
      // Simulate a drag with several intermediate positions.
      for (var dx = 1; dx <= 5; dx++) {
        controller.live([rect('a', r: Rect.fromLTWH(dx.toDouble(), 0, 10, 10))]);
      }
      controller.endTransaction();

      expect(state.past.length, historyBefore + 1);
      expect(state.annotations.single.bounds, const Rect.fromLTWH(5, 0, 10, 10));

      // A single undo reverts the whole drag.
      controller.undo();
      expect(state.annotations.single.bounds, const Rect.fromLTWH(0, 0, 10, 10));
    });

    test('liveReplace updates only the matching annotation within a txn', () {
      controller
        ..add(rect('a'))
        ..add(rect('b'));
      final historyBefore = state.past.length;

      controller.beginTransaction();
      for (var dx = 1; dx <= 4; dx++) {
        controller.liveReplace(
            rect('a', r: Rect.fromLTWH(dx.toDouble(), 0, 10, 10)));
      }
      controller.endTransaction();

      expect(state.annotations.first.bounds, const Rect.fromLTWH(4, 0, 10, 10));
      expect(state.annotations[1].id, 'b'); // untouched
      expect(state.past.length, historyBefore + 1); // single undo entry

      controller.undo();
      expect(state.annotations.first.bounds, const Rect.fromLTWH(0, 0, 10, 10));
    });

    test('a transaction with no net change records no history', () {
      controller.add(rect('a'));
      final historyBefore = state.past.length;
      controller.beginTransaction();
      controller.live([rect('a')]); // identical content
      controller.endTransaction();
      expect(state.past.length, historyBefore);
    });

    test('endTransaction without begin is a safe no-op', () {
      controller.endTransaction();
      expect(state.annotations, isEmpty);
    });
  });

  group('selection', () {
    test('select sets and clears the selected id without history', () {
      controller.add(rect('a'));
      final historyBefore = state.past.length;
      controller.select('a');
      expect(state.selected?.id, 'a');
      controller.select(null);
      expect(state.selected, isNull);
      expect(state.past.length, historyBefore);
    });
  });

  group('restyle selection', () {
    const blue = Color(0xFF0000FF);

    test('recolorSelected updates the selected shape as an undoable step', () {
      controller
        ..add(rect('a'))
        ..select('a');
      final historyBefore = state.past.length;
      controller.recolorSelected(blue);
      expect(state.selected?.color, blue);
      expect(state.past.length, historyBefore + 1);
    });

    test('setSelectedStrokeWidth changes width of a stroked shape', () {
      controller
        ..add(rect('a'))
        ..select('a')
        ..setSelectedStrokeWidth(12);
      expect((state.selected as RectangleAnnotation).strokeWidth, 12);
    });

    test('restyle with nothing selected is a no-op', () {
      controller.add(rect('a'));
      final historyBefore = state.past.length;
      controller.recolorSelected(blue);
      expect(state.past.length, historyBefore);
    });

    test('font-size restyle on a stroked shape records no change', () {
      controller
        ..add(rect('a'))
        ..select('a');
      final historyBefore = state.past.length;
      controller.setSelectedFontSize(48); // not applicable to a rectangle
      expect(state.past.length, historyBefore);
    });

    test('setSelectedText edits a textual annotation', () {
      final t = TextAnnotation(
        id: 't',
        color: red,
        text: 'old',
        fontSize: 16,
        position: Offset.zero,
      );
      controller
        ..add(t)
        ..select('t')
        ..setSelectedText('new');
      expect((state.selected as TextAnnotation).text, 'new');
    });
  });
}
