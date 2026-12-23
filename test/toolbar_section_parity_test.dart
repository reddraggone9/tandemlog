import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/food/food_page.dart' show FoodInventoryToolbar;
import 'package:tandemlog/presentation/section_menu.dart';
import 'package:tandemlog/presentation/task_toolbar.dart';
import 'package:tandemlog/presentation/toolbar_action.dart';

// Request 2026-12-19: "The Tasks, Food, and Media toolbar should all behave
// the same at the same widths, so please resolve that." At 708 px Tasks
// showed an initial where Food and Media showed the person's name, so Add,
// Undo and Filter sat ~150 px apart between sections. Every width, text
// size and name now gives the same controls in the same places in all
// three sections.

const _sections = [AppSection.tasks, AppSection.food, AppSection.media];

Widget _toolbar(AppSection section, String name) {
  Widget menu(bool compact) =>
      SectionMenu(section: section, compact: compact, onSelected: (_) {});
  Widget identityMenu(Widget? child) => PopupMenuButton<String>(
    key: const ValueKey('identity-menu'),
    tooltip: 'Active user: $name',
    itemBuilder: (_) => const [PopupMenuItem(value: 's', child: Text('S'))],
    child: child,
  );
  Widget undo(bool compact) => toolbarAction(
    key: const ValueKey('undo'),
    compact: compact,
    label: 'Undo',
    iconSize: 24,
    tooltip: 'Undo',
    onPressed: null,
    icon: const Icon(Icons.undo),
  );
  Widget add(bool compact) => toolbarAction(
    key: const ValueKey('add'),
    compact: compact,
    tooltip: 'Add',
    icon: const Icon(Icons.add),
    label: 'Add',
    onPressed: () {},
  );
  Widget filter(bool compact) => toolbarAction(
    key: const ValueKey('filter'),
    compact: compact,
    tooltip: 'Filter',
    icon: toolbarFilterIcon(active: false),
    label: 'Filter',
    onPressed: () {},
  );
  return switch (section) {
    // As main.dart builds it: a count, its two labels.
    AppSection.tasks => TaskToolbar(
      sectionMenu: menu,
      userName: name,
      count: '12 open',
      countLabels: const ['12 open', '340 completed'],
      filter: filter,
      identityMenu: identityMenu,
      undo: const SizedBox.shrink(),
      undoAction: undo,
      inputModeAction: add,
    ),
    // The real Food toolbar.
    AppSection.food => FoodInventoryToolbar(
      sectionMenu: menu,
      userName: name,
      identityMenu: identityMenu,
      filter: filter,
      onAdd: () {},
    ),
    // As media_page.dart builds it.
    AppSection.media => TaskToolbar(
      userName: name,
      identityMenu: identityMenu,
      sectionName: 'Media',
      sectionIcon: Icons.video_library_outlined,
      sectionMenu: menu,
      filter: filter,
      inputModeAction: add,
      undo: const SizedBox.shrink(),
      undoAction: undo,
    ),
  };
}

void main() {
  testWidgets('Tasks, Food and Media: same controls in the same places at '
      'every width', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    final widths = [
      for (var w = 320.0; w <= 1600; w += 6) w,
      // The reported desktop window and the phone/desktop capture widths.
      412.0, 708.0, 1280.0,
    ];
    var checked = 0;
    final namedAt = <String>{};
    for (final name in ['Dana', 'Sam Rivera', 'Synthetic household']) {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final width in widths) {
          tester.view.physicalSize = Size(width, 300);
          final seen = <AppSection, Map<String, Rect?>>{};
          final named = <AppSection, bool>{};
          for (final section in _sections) {
            await tester.pumpWidget(
              MaterialApp(
                theme: ThemeData(brightness: Brightness.dark),
                home: Scaffold(
                  body: MediaQuery(
                    data: MediaQueryData(
                      size: Size(width, 300),
                      textScaler: TextScaler.linear(scale),
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: _toolbar(section, name),
                    ),
                  ),
                ),
              ),
            );
            expect(
              tester.takeException(),
              isNull,
              reason: '$section, $name at ${width}px, text ${scale}x',
            );
            // By icon: the real Food toolbar keys its own buttons.
            Rect? button(IconData icon) {
              final f = find.ancestor(
                of: find.byIcon(icon),
                matching: find.byWidgetPredicate(
                  (w) => w is IconButton || w is ButtonStyleButton,
                ),
              );
              return f.evaluate().isEmpty ? null : tester.getRect(f.first);
            }

            final identity = find.byKey(const ValueKey('identity-menu'));
            seen[section] = {
              'add': button(Icons.add),
              'undo': button(Icons.undo),
              'filter': button(Icons.filter_list),
              'identity-menu': identity.evaluate().isEmpty
                  ? null
                  : tester.getRect(identity),
            };
            named[section] = find.text(name).evaluate().isNotEmpty;
          }
          final where = '$name at ${width}px, text ${scale}x';
          for (final other in [AppSection.food, AppSection.media]) {
            expect(named[other], named[AppSection.tasks], reason: where);
            for (final k in seen[AppSection.tasks]!.keys) {
              final a = seen[AppSection.tasks]![k], b = seen[other]![k];
              expect(a, isNotNull, reason: '$k missing in Tasks, $where');
              expect(b, isNotNull, reason: '$k missing in $other, $where');
              expect(
                (a!.left - b!.left).abs() < 0.5 &&
                    (a.top - b.top).abs() < 0.5 &&
                    (a.width - b.width).abs() < 0.5 &&
                    (a.height - b.height).abs() < 0.5,
                isTrue,
                reason: '$k: Tasks $a, $other $b, $where',
              );
            }
          }
          // One even gap: Add and Undo touched where Undo and Filter didn't,
          // so the two read as one button (review 2026-12-19).
          for (final section in _sections) {
            final s = seen[section]!;
            final toUndo = s['undo']!.left - s['add']!.right;
            final toFilter = s['filter']!.left - s['undo']!.right;
            expect(toUndo, moreOrLessEquals(toFilter), reason: where);
            if (find.text('Filter').evaluate().isNotEmpty) {
              expect(toUndo, moreOrLessEquals(8), reason: where);
            }
          }
          if (named[AppSection.tasks]! && scale == 1) {
            namedAt.add('$name@$width');
          }
          checked++;
        }
      }
    }
    // The name does show where there's room (not an initial everywhere).
    // flutter_test draws every glyph 1 em wide, so "room" is wider here than
    // on a device (native captures show a short name at 708 px).
    debugPrint(
      'NAMED_FROM=${{
        for (final n in ['Dana', 'Sam Rivera', 'Synthetic household']) n: (namedAt.where((k) => k.startsWith('$n@')).map((k) => double.parse(k.split('@')[1])).toList()..sort()).firstOrNull,
      }}',
    );
    expect(namedAt, contains('Dana@1280.0'));
    expect(namedAt, contains('Synthetic household@1280.0'));
    expect(checked, greaterThan(1500));
  });
}
