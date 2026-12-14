import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/presentation/row_menu_keys.dart';

// The row-menu keys Task and Media rows share (product-behavior "Direct and
// bulk editing"): Context Menu and Shift+F10 on the focused row, nothing
// else, and no focus stop of their own.
void main() {
  testWidgets('Context Menu and Shift+F10 open the row menu; F10 alone not', (
    tester,
  ) async {
    var opened = 0;
    final row = FocusNode();
    addTearDown(row.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Column(
            children: [
              RowMenuKeys(
                onMenu: () => opened++,
                child: InkWell(
                  focusNode: row,
                  onTap: () {},
                  child: const Text('Row'),
                ),
              ),
              const RowMenuKeys(onMenu: null, child: TextField()),
            ],
          ),
        ),
      ),
    );
    row.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    expect(opened, 1);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(opened, 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    expect(opened, 2);
    // No focus stop of its own: Tab goes from the row to the field.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(TextField),
        matching: find.byWidgetPredicate(
          (w) => w is EditableText && w.focusNode.hasPrimaryFocus,
        ),
      ),
      findsOneWidget,
    );
  });
}
