import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';
import 'package:tandemlog/presentation/section_menu.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_list_groups_test.dart' show Shelf;
import 'media_ui_pages_test.dart' show Library, people, pump;
import 'support/media_ops.dart';
import 'support/media_ui_fixture.dart';
import 'support/ux_capture.dart';

// Review captures of the section toolbar (Add, Undo and Filter apart, with
// and without something to undo) and of a list whose rows drop its name:
// the letter tiles follow the text beside them. Invented household and
// titles; TANDEMLOG_UX_VARIANT adds light and 200% text.

Future<void> _section(WidgetTester tester, double width, bool undo) async {
  tester.view.physicalSize = Size(width, 420);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final f = MediaUiFixture().build();
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: tandemlogTheme(uxBrightness),
        builder: uxBuilder,
        home: Scaffold(
          body: SafeArea(
            child: MediaPage(
              state: f.state,
              today: () => f.ops.today,
              person: kim,
              people: const {kim: 'Kim', dana: 'Dana'},
              userName: 'Kim',
              identityMenu: (child) => child ?? const SizedBox.shrink(),
              sectionMenu: (compact) => SectionMenu(
                section: AppSection.media,
                compact: compact,
                onSelected: (_) {},
              ),
              catalog: FakeMediaCatalog(),
              onUndo: undo ? () {} : null,
              onOpenLists: () {},
              onApply: (_, _) async {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  for (final width in [390.0, 708.0, 1280.0]) {
    for (final undo in [true, false]) {
      testWidgets('toolbar ($width, undo $undo)', (tester) async {
        await _section(tester, width, undo);
        expect(tester.takeException(), isNull);
        await captureUx(
          tester,
          'toolbar-${width.round()}-${undo ? 'undo' : 'no-undo'}',
        );
      });
    }
  }

  testWidgets("a row's letter is the shown title's", (tester) async {
    final f = Shelf();
    for (final t in [
      'Shelf: Amber Coast',
      'Shelf: Brightwater',
      'Shelf 3',
      'Kelp Street',
    ]) {
      f.add(t);
    }
    await pump(
      tester,
      Library(),
      (_, _) => MediaListPage(
        state: f.ops.state,
        listId: f.list,
        person: kim,
        people: people,
        onApply: (_, _) async {},
        onOpenEntry: (_, {section}) {},
      ),
      width: 390,
      height: 700,
    );
    expect(find.text('Amber Coast'), findsOneWidget);
    for (final (letter, count) in [('A', 1), ('B', 1), ('S', 1), ('K', 1)]) {
      expect(find.text(letter), findsNWidgets(count), reason: letter);
    }
    await captureUx(tester, 'list-letters');
  });
}
