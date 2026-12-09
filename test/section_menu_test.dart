import 'dart:ui' show SemanticsAction, Tristate;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/presentation/section_menu.dart';

void main() {
  testWidgets('wide and narrow triggers expose full selected section choices', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      var current = AppSection.tasks;
      for (final compact in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => SectionMenu(
                  section: current,
                  compact: compact,
                  onSelected: (next) => setState(() => current = next),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final trigger = find.byKey(const ValueKey('section-menu'));
        expect(tester.getSize(trigger).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(trigger).height, greaterThanOrEqualTo(48));
        expect(find.byIcon(Icons.arrow_drop_down), findsOneWidget);
        final name = sectionName(current);
        expect(find.text(name), compact ? findsNothing : findsOneWidget);
        expect(
          find.byTooltip('Switch section (current: $name)'),
          findsOneWidget,
        );
        final triggerData = tester.getSemantics(trigger).getSemanticsData();
        expect(triggerData.tooltip, 'Switch section (current: $name)');
        expect(triggerData.hasAction(SemanticsAction.tap), isTrue);
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        for (final section in AppSection.values) {
          expect(
            find.descendant(
              of: find.byKey(ValueKey('module-${section.name}')),
              matching: find.text(sectionName(section)),
            ),
            findsOneWidget,
          );
        }
        final selected = find.byKey(ValueKey('module-${current.name}'));
        expect(
          tester.widget<CheckedPopupMenuItem<AppSection>>(selected).checked,
          isTrue,
        );
        final selectedSemantics = find.descendant(
          of: selected,
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.selected == true,
          ),
        );
        expect(
          tester
              .getSemantics(selectedSemantics)
              .getSemanticsData()
              .flagsCollection
              .isSelected,
          Tristate.isTrue,
        );
        // Wide: Tasks → Media; narrow: Media → Food.
        final target = compact ? AppSection.food : AppSection.media;
        await tester.tap(find.byKey(ValueKey('module-${target.name}')));
        await tester.pumpAndSettle();
        expect(current, target);
        expect(tester.takeException(), isNull);
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('keyboard opens and selects; disabled trigger cannot switch', (
    tester,
  ) async {
    AppSection? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SectionMenu(
            section: AppSection.tasks,
            compact: true,
            onSelected: (next) => selected = next,
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Food'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(selected, AppSection.food);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.text('Food'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Food'), findsNothing);
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<PopupMenuButton<AppSection>>()
          ?.key,
      const ValueKey('section-menu'),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SectionMenu(
            section: AppSection.tasks,
            compact: true,
            onSelected: null,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('section-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Food'), findsNothing);
  });
}
