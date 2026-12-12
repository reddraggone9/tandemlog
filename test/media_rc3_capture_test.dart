import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';
import 'package:tandemlog/media/ui/media_lists_chooser.dart';
import 'package:tandemlog/presentation/section_menu.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_ui_pages_test.dart' show Library, people;
import 'support/media_ops.dart';
import 'support/media_ui_fixture.dart';
import 'support/ux_capture.dart';

// Review captures of every Media screen, dialog and editor new or changed
// for 2026.12.1-rc.3 (design/media.md §8, §11, §12) at the size of the
// phone it is used on: 384 dp wide, 832 dp tall, text at 90% and at 200%,
// light and dark. Widget-test captures on the invented Kim/Dana household,
// not a native build: PNGs are written only when TANDEMLOG_UX_CAPTURES
// names a directory. Each capture also checks the screen built without a
// layout overflow.

const _width = 384.0, _height = 832.0;

typedef _Look = ({String name, Brightness brightness, double scale});

const _looks = <_Look>[
  (name: 'light-090', brightness: Brightness.light, scale: 0.9),
  (name: 'dark-090', brightness: Brightness.dark, scale: 0.9),
  (name: 'light-200', brightness: Brightness.light, scale: 2.0),
  (name: 'dark-200', brightness: Brightness.dark, scale: 2.0),
];

Future<void> _host(
  WidgetTester tester,
  _Look look,
  Widget Function(VoidCallback rebuild) page, {
  double height = _height,
}) async {
  tester.view.physicalSize = Size(_width, height);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = look.scale;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  // A fresh tree each time: no scroll offset carried over.
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: tandemlogTheme(look.brightness),
        home: StatefulBuilder(
          builder: (context, setState) => page(() => setState(() {})),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _shot(WidgetTester tester, _Look look, String name) async {
  expect(tester.takeException(), isNull, reason: '$name ${look.name}');
  await captureUx(tester, '$name--${look.name}');
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)).first);
  await tester.pumpAndSettle();
}

// ------------------------------------------------------------ Media page

Future<MediaUiFixture> _media(
  WidgetTester tester,
  _Look look, {
  MediaUiFixture? fixture,
}) async {
  final f = fixture ?? MediaUiFixture().build();
  await _host(
    tester,
    look,
    (rebuild) => Scaffold(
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
          onUndo: () {},
          onOpenLists: () {},
          onApply: (label, plan) async {
            f.ops.apply(plan);
            rebuild();
          },
        ),
      ),
    ),
  );
  return f;
}

Future<void> _filter(WidgetTester tester, [String? choose]) async {
  await _tap(tester, 'media-filter');
  if (choose != null) await _tap(tester, choose);
}

/// The fixture with a second run of Glass Harbor (solo beside together).
MediaUiFixture _twoRuns() {
  final f = MediaUiFixture().build();
  final glass = f.ids['Glass Harbor']!;
  f.ops.apply(
    (s) => startChanges(s, glass, person: kim, started: '2026-12-09'),
  );
  return f;
}

// ------------------------------------------------------- entry and lists

/// The library with a Markdown note on Ember Crown, Kim's Solo run of
/// the Starfall list (Saga II left out of it) and a slot of Kim's (the
/// playthrough editor shows Slot when the person has one).
Library _library() {
  final lib = Library();
  lib.ops.apply(
    (s) => [
      slotChange(uid(970), {
        'name': 'Handheld',
        'person': kim,
        'position': 0,
        'candidates': 'tags',
      }),
      noteChange(s, lib.fifth, {
        'id': uid(960),
        'date': '2026-12-01',
        'text':
            '## Forge route\n'
            'Do these before the harbor gate:\n\n'
            '1. [Smithing guide](https://guides.example.test/ember/forge)\n'
            '2. Talk to the ferryman **after** dark\n'
            '   - bring two lanterns\n'
            '- [ ] the bell tower chest\n\n'
            '<https://wiki.example.test/ember-crown/Forge_Quest>',
      }),
    ],
  );
  lib.ops.apply(
    (s) => [
      ...createRunChanges(
        s,
        id: uid(950),
        list: lib.series,
        person: kim,
        queue: 'Solo',
        goal: 'Credits each',
        household: people.keys,
      ),
    ],
  );
  lib.ops.apply(
    (s) => [
      runChange(
        uid(950),
        members: [
          {'entry': lib.second, 'in': false},
        ],
      ),
      listChange(
        lib.series,
        values: {
          'notes':
              'Mainline in release order; remakes count for the original.\n'
              '[Series timeline](https://wiki.example.test/starfall/Timeline)',
        },
      ),
    ],
  );
  return lib;
}

Future<void> _entry(
  WidgetTester tester,
  _Look look,
  Library lib,
  String id, {
  String? playthroughId,
  double height = _height,
}) => _host(
  tester,
  look,
  (rebuild) => MediaEntryPage(
    state: lib.state,
    entryId: id,
    person: kim,
    people: people,
    playthroughId: playthroughId,
    onApply: (label, plan) async {
      lib.ops.apply(plan);
      rebuild();
    },
    onOpenList: (_, {runId}) {},
    onOpenLink: (_) {},
    searchCatalog: (q, e) async => const [],
  ),
  height: height,
);

Future<void> _list(
  WidgetTester tester,
  _Look look,
  Library lib, {
  String? runId,
}) => _host(
  tester,
  look,
  (rebuild) => MediaListPage(
    state: lib.state,
    listId: lib.series,
    runId: runId,
    person: kim,
    people: people,
    onApply: (label, plan) async {
      lib.ops.apply(plan);
      rebuild();
    },
    onOpenEntry: (_, {section}) {},
    onOpenLink: (_) {},
  ),
);

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  for (final look in _looks) {
    group(look.name, () {
      testWidgets('media page: In progress, two runs, slots', (tester) async {
        await _media(tester, look, fixture: _twoRuns());
        await _shot(tester, look, '01-in-progress-two-runs');
      });

      testWidgets('media page: Filter menu with Slots…', (tester) async {
        await _media(tester, look);
        await _filter(tester);
        await _shot(tester, look, '02-filter-menu');
        // The menu scrolls at 200%: its end, with All lists… and Slots….
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('media-slots')),
          100,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await _shot(tester, look, '03-filter-menu-end');
      });

      testWidgets('media page: Solo backlog, run row menu, run editor', (
        tester,
      ) async {
        final f = await _media(tester, look);
        await _filter(tester, 'media-view-backlog-solo');
        await _shot(tester, look, '04-solo-backlog');
        await tester.scrollUntilVisible(
          find.byKey(ValueKey('media-run-${f.soloRun}')),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.longPress(find.byKey(ValueKey('media-run-${f.soloRun}')));
        await tester.pumpAndSettle();
        await _shot(tester, look, '05-backlog-run-menu');
        await _tap(tester, 'media-menu-run');
        await _shot(tester, look, '06-run-editor');
      });

      testWidgets('media page: Slots dialog and slot editor', (tester) async {
        final f = await _media(tester, look);
        await _filter(tester);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('media-slots')),
          100,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await _tap(tester, 'media-slots');
        await _shot(tester, look, '07-slots-dialog');
        await _tap(tester, 'media-slots-${f.slot}');
        await _shot(tester, look, '08-slot-editor');
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await _filter(tester);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('media-slots')),
          100,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await _tap(tester, 'media-slots');
        await _tap(tester, 'media-slots-new');
        await _shot(tester, look, '09-slot-editor-new');
      });

      testWidgets('entry: one run with a watcher; Start another run chooser', (
        tester,
      ) async {
        final lib = _library();
        await _entry(tester, look, lib, lib.fifth);
        await _shot(tester, look, '10-entry-one-run');
        await _scrollTo(
          tester,
          find.byKey(const ValueKey('media-entry-start-another')),
        );
        await _tap(tester, 'media-entry-start-another');
        await _shot(tester, look, '11-start-chooser');
      });

      testWidgets('entry: two runs, opened at the second', (tester) async {
        final lib = _library();
        lib.ops.apply(
          (s) => startChanges(
            s,
            lib.fifth,
            person: kim,
            who: [kim],
            started: '2026-12-01',
          ),
        );
        final runs = lib.state.entries[lib.fifth]!.activesOf(kim);
        await _entry(tester, look, lib, lib.fifth);
        await _shot(tester, look, '12-entry-two-runs');
        await _entry(tester, look, lib, lib.fifth, playthroughId: runs.last.id);
        await _shot(tester, look, '13-entry-opened-at-second-run');
      });

      testWidgets('entry: playthrough editor', (tester) async {
        final lib = _library();
        final p = lib.state.entries[lib.fifth]!.activeOf(kim)!;
        await _entry(tester, look, lib, lib.fifth);
        await _tap(tester, 'media-entry-edit-${p.id}');
        await _shot(tester, look, '14-playthrough-editor');
        await tester.scrollUntilVisible(
          find.byKey(ValueKey('media-pt-slot-${uid(970)}')),
          100,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await _shot(tester, look, '14b-playthrough-editor-end');
      });

      testWidgets('entry: Markdown notes and the note editor', (tester) async {
        final lib = _library();
        await _entry(tester, look, lib, lib.fifth);
        await _scrollTo(tester, find.text('Forge route'));
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -120));
        await tester.pumpAndSettle();
        await _shot(tester, look, '15-notes-markdown');
        // Tap the note's plain text (not a link): the editor opens.
        final plain = find.text(
          'Do these before the harbor gate:',
          findRichText: true,
        );
        await tester.ensureVisible(plain);
        await tester.pumpAndSettle();
        await tester.tap(plain);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        await _shot(tester, look, '16-note-editor');
      });

      testWidgets('entry: add-ons, Not decided sheet', (tester) async {
        final lib = _library();
        await _entry(tester, look, lib, lib.fifth);
        await _scrollTo(tester, find.text('Ashes of the Spire'));
        await _shot(tester, look, '17-addons');
        await tester.longPress(find.text('Ashes of the Spire'));
        await tester.pumpAndSettle();
        await _shot(tester, look, '18-addon-not-decided-sheet');
      });

      testWidgets('entry: Lists row menu with the run', (tester) async {
        final lib = _library();
        await _entry(tester, look, lib, lib.second);
        final row = find.byKey(ValueKey('media-entry-list-${lib.series}'));
        await _scrollTo(tester, row);
        await tester.longPress(row);
        await tester.pumpAndSettle();
        await _shot(tester, look, '19-entry-lists-row-menu');
      });

      testWidgets('entry: a done game, Plan a replay and its chooser', (
        tester,
      ) async {
        final lib = _library();
        await _entry(tester, look, lib, lib.first);
        await _shot(tester, look, '20-entry-done-plan-replay');
        await _tap(tester, 'media-entry-plan-replay');
        await _shot(tester, look, '21-plan-replay-chooser');
      });

      testWidgets('entry: unmatched entry, empty values, value editor', (
        tester,
      ) async {
        final lib = _library();
        final bare = lib.ops.add('Lantern Moth', source: 'igdb');
        await _entry(tester, look, lib, bare);
        await _scrollTo(
          tester,
          find.byKey(const ValueKey('media-entry-field-platforms')),
        );
        await _shot(tester, look, '22-entry-empty-values');
        await _tap(tester, 'media-entry-field-metacritic');
        await _shot(tester, look, '23-value-editor-empty');
      });

      testWidgets('entry: ⋮ menu, Edit with Counts for', (tester) async {
        final lib = _library();
        await _entry(tester, look, lib, lib.remake);
        await _tap(tester, 'media-entry-menu');
        await _shot(tester, look, '24-entry-menu');
        await _tap(tester, 'media-entry-menu-edit');
        await _shot(tester, look, '25-entry-edit-counts-for');
      });

      testWidgets('entry: owned copy editor; Add to list, New list', (
        tester,
      ) async {
        final lib = _library();
        await _entry(tester, look, lib, lib.fifth);
        await _tap(tester, 'media-entry-menu');
        await _tap(tester, 'media-entry-menu-owned');
        await _shot(tester, look, '26-owned-editor');
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await _tap(tester, 'media-entry-menu');
        await _tap(tester, 'media-entry-menu-list');
        await _shot(tester, look, '27-add-to-list');
        await _tap(tester, 'media-pick-new');
        await _shot(tester, look, '28-new-list');
      });

      testWidgets('list page: notes, run, Excluded; menu; editors', (
        tester,
      ) async {
        final lib = _library();
        await _list(tester, look, lib, runId: uid(950));
        await _shot(tester, look, '29-list-page-run-notes');
        await _scrollTo(tester, find.text('Left out of Solo run'));
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
        await tester.pumpAndSettle();
        await _shot(tester, look, '30-list-page-excluded');
        await tester.longPress(find.text('Starfall Saga II'));
        await tester.pumpAndSettle();
        await _shot(tester, look, '31-excluded-row-menu');
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        await _list(tester, look, lib, runId: uid(950));
        await _tap(tester, 'media-list-menu');
        await _shot(tester, look, '32-list-menu');
        await _tap(tester, 'media-list-menu-rename');
        await _shot(tester, look, '33-edit-list');
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await _tap(tester, 'media-list-menu');
        await _tap(tester, 'media-list-menu-edit-run');
        await _shot(tester, look, '34-list-run-editor');
      });

      testWidgets('lists chooser', (tester) async {
        final lib = _library();
        await _host(
          tester,
          look,
          (rebuild) => MediaListsChooser(
            state: lib.state,
            person: kim,
            people: people,
            onOpenList: (_) {},
            onApply: (label, plan) async {
              lib.ops.apply(plan);
              rebuild();
            },
          ),
        );
        await _shot(tester, look, '35-lists-chooser');
      });
    });
  }

  test('the looks are the phone in use: 384 dp, 90% and 200% text', () {
    expect(_width, 384);
    expect({for (final l in _looks) l.scale}, {0.9, 2.0});
    expect(MediaState, isNotNull);
  });
}
