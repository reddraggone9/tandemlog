import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show CustomSemanticsAction, SemanticsAction, SemanticsData;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';
import 'package:tandemlog/media/ui/media_note_markdown.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_ui_pages_test.dart' show Library, people, pump;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// The rest of "Editing in the app" (design/media.md §12): plan a replay,
// Counts for, an add-on back to not decided, values no source has, a list's
// notes and sharers, a run's goal and games, and the entry opening at the
// run a row stands for. Invented household (Kim, Dana) and titles.

Future<void> _entry(
  WidgetTester tester,
  Library lib,
  String id, {
  String? playthroughId,
  double height = 2400,
}) => pump(
  tester,
  lib,
  (s, w) => MediaEntryPage(
    state: s,
    entryId: id,
    person: kim,
    people: people,
    onApply: w,
    onOpenList: (_, {runId}) {},
    playthroughId: playthroughId,
    textEngine: mediaTestEngine,
  ),
  height: height,
);

Future<void> _list(WidgetTester tester, Library lib, {String? runId}) => pump(
  tester,
  lib,
  (s, w) => MediaListPage(
    state: s,
    listId: lib.series,
    runId: runId,
    person: kim,
    people: people,
    onApply: w,
    onOpenEntry: (_, {section}) {},
    textEngine: mediaTestEngine,
  ),
);

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

MediaEntry _e(Library lib, String id) => lib.state.entries[id]!;

/// Adds each name as its own value in an open several-value field editor.
Future<void> addNames(WidgetTester tester, List<String> names) async {
  for (final n in names) {
    await tester.enterText(find.byKey(const ValueKey('media-field-value')), n);
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }
}

/// Kim's Solo run of the Starfall list.
String _soloRun(Library lib) {
  final id = uid(950);
  lib.ops.apply(
    (s) => createRunChanges(
      s,
      id: id,
      list: lib.series,
      person: kim,
      queue: 'Solo',
      household: people.keys,
    ),
  );
  return id;
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  testWidgets('a done game: Plan a replay asks the company, one action', (
    tester,
  ) async {
    final lib = Library();
    // Starfall Saga: finished by Kim, nothing planned.
    await _entry(tester, lib, lib.first);
    expect(find.text('Plan a replay'), findsOneWidget);
    await _tap(tester, 'media-entry-plan-replay');
    expect(find.text('Plan a replay of Starfall Saga'), findsOneWidget);
    await _tap(tester, 'media-start-together-$dana');
    final planned = _e(lib, lib.first).plannedOf(kim)!;
    expect(planned.who, [kim, dana]..sort());
    expect(find.text('Next playthrough'), findsOneWidget);
    expect(find.text('Plan a replay'), findsNothing);
    // A game not done plans a first go instead (rc.4: where its platform
    // and why are kept before starting).
    await _entry(tester, lib, lib.second);
    expect(find.text('Plan a replay'), findsNothing);
    expect(find.text('Plan'), findsOneWidget);
  });

  testWidgets('Counts for: a remake counts for the game it remakes', (
    tester,
  ) async {
    final lib = Library();
    await _entry(tester, lib, lib.remake);
    await _tap(tester, 'media-entry-menu');
    await _tap(tester, 'media-entry-menu-edit');
    expect(
      // The original's year tells it from the remake of the same name.
      find.textContaining(
        RegExp(r'^Finishing it counts for Starfall: Echo Bell \(\d{4}\)$'),
      ),
      findsOneWidget,
    );
    await _tap(tester, 'media-entry-edit-counts-for');
    await _tap(tester, 'media-entry-edit-save');
    expect(_e(lib, lib.remake).countsFor, isTrue);
    // Off again removes the choice (not a stored "false").
    await _tap(tester, 'media-entry-menu');
    await _tap(tester, 'media-entry-menu-edit');
    await _tap(tester, 'media-entry-edit-counts-for');
    await _tap(tester, 'media-entry-edit-save');
    expect(_e(lib, lib.remake).countsFor, isFalse);
    expect(_e(lib, lib.remake).manual.containsKey('countsFor'), isFalse);
    // A game that remakes nothing doesn't offer it.
    await _entry(tester, lib, lib.second);
    await _tap(tester, 'media-entry-menu');
    await _tap(tester, 'media-entry-menu-edit');
    expect(
      find.byKey(const ValueKey('media-entry-edit-counts-for')),
      findsNothing,
    );
  });

  testWidgets('an add-on decision goes back to not decided', (tester) async {
    final lib = Library();
    await _entry(tester, lib, lib.fifth);
    expect(find.text('Add-ons · 1 not decided'), findsOneWidget);
    await tester.longPress(find.text('Ashes of the Spire'));
    await tester.pumpAndSettle();
    await _tap(tester, 'media-addon-undecide');
    expect(_e(lib, lib.fifth).addonDecisions.containsKey('5301'), isFalse);
    expect(find.text('Add-ons · 2 not decided'), findsOneWidget);
    // An undecided one has nothing to go back to: no menu.
    await tester.longPress(find.text('The Rising Gale'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('media-addon-undecide')), findsNothing);
  });

  // The entry and list pages' long-press menus open with the Task rows'
  // keys too: Context Menu or Shift+F10 on the focused row.
  testWidgets('entry and list page menus open from the keyboard', (
    tester,
  ) async {
    final lib = Library();
    Future<void> focus(Finder row) async {
      Focus.of(
        tester.element(
          find.descendant(of: row, matching: find.byType(Text)).first,
        ),
      ).requestFocus();
      await tester.pumpAndSettle();
    }

    Future<void> shiftF10() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
    }

    // Entry page, Lists row.
    await _entry(tester, lib, lib.second);
    await focus(find.byKey(ValueKey('media-entry-list-${lib.series}')));
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('media-entry-list-exclude')),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    // A decided add-on: back to not decided.
    await _entry(tester, lib, lib.fifth);
    await focus(find.byKey(const ValueKey('media-addon-5301')));
    await shiftF10();
    await _tap(tester, 'media-addon-undecide');
    expect(_e(lib, lib.fifth).addonDecisions.containsKey('5301'), isFalse);

    // List page: a row the list doesn't count. No subtitle separator after
    // the list's name, so the row keeps its full title (2026-12-19).
    await _list(tester, lib);
    await tester.scrollUntilVisible(
      find.text('Starfall Pinball'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await focus(
      find
          .ancestor(
            of: find.text('Starfall Pinball'),
            matching: find.byType(InkWell),
          )
          .first,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    expect(find.text('Remove from Starfall'), findsOneWidget);
  });

  // A decided add-on is one node: its name, the switch and the labelled long
  // press (Mark not decided) together.
  testWidgets('a decided add-on carries its name and long press', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final lib = Library();
    await _entry(tester, lib, lib.fifth);
    final d = tester
        .getSemantics(find.byKey(const ValueKey('media-addon-5301')))
        .getSemanticsData();
    expect(d.label, contains('Ashes of the Spire'));
    expect(d.hasAction(SemanticsAction.tap), isTrue);
    expect(d.hasAction(SemanticsAction.longPress), isTrue);
    expect(_longPressHint(d), 'Mark not decided');
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    // An undecided one has no long press.
    final rising = tester
        .getSemantics(find.text('The Rising Gale'))
        .getSemanticsData();
    expect(rising.hasAction(SemanticsAction.longPress), isFalse);
    handle.dispose();
  });

  testWidgets('a value no source has can be set too (and cleared)', (
    tester,
  ) async {
    final lib = Library();
    // An entry nothing matched: no automatic values at all.
    final bare = lib.ops.add('Lantern Moth', source: 'igdb');
    await _entry(tester, lib, bare);
    // One "Not set" line names them all (no "—" line per value).
    expect(find.byKey(const ValueKey('media-entry-not-set')), findsOneWidget);
    expect(find.text('—'), findsNothing);
    for (final f in [
      'lastPlayed',
      'playMinutes',
      'hltbMainMinutes',
      'hltb100Minutes',
      'metacritic',
      'released',
      'developers',
      'publishers',
      'genres',
      'platforms',
    ]) {
      expect(
        find.byKey(ValueKey('media-entry-field-$f')),
        findsOneWidget,
        reason: f,
      );
    }
    // Each name says what it is on its own: the How Long to Beat times
    // name their source, as the list rows do (rc.9, request 2026-12-18:
    // "what's up with the 'Main story' and '100%' buttons?").
    String chip(String f) =>
        (tester
                    .widget<TextButton>(
                      find.byKey(ValueKey('media-entry-field-$f')),
                    )
                    .child!
                as Text)
            .data!;
    expect(chip('hltbMainMinutes'), 'HLTB main story');
    expect(chip('hltb100Minutes'), 'HLTB 100%');
    expect(find.text('Main story'), findsNothing);
    expect(find.text('100%'), findsNothing);
    await tester.ensureVisible(
      find.byKey(const ValueKey('media-entry-not-set')),
    );
    await tester.pumpAndSettle();
    await captureUx(tester, 'rc9-hltb-not-set');
    await tester.tap(
      find.byKey(const ValueKey('media-entry-field-metacritic')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('media-field-value')),
      '81',
    );
    await _tap(tester, 'media-field-save');
    expect(_e(lib, bare).metacritic, 81);
    expect(_e(lib, bare).isManual('metacritic'), isTrue);
    await tester.tap(
      find.byKey(const ValueKey('media-entry-field-developers')),
    );
    await tester.pumpAndSettle();
    await addNames(tester, ['Lampwick', 'Moth & Co']);
    await _tap(tester, 'media-field-save');
    expect(_e(lib, bare).list('developers'), ['Lampwick', 'Moth & Co']);
    // Emptying removes it again; the row stays, empty.
    await tester.tap(
      find.byKey(const ValueKey('media-entry-field-metacritic')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('media-field-value')), '');
    await _tap(tester, 'media-field-save');
    expect(_e(lib, bare).metacritic, isNull);
    expect(
      find.byKey(const ValueKey('media-entry-field-metacritic')),
      findsOneWidget,
    );
    // A show offers only what applies to it.
    await _entry(tester, lib, lib.show);
    expect(
      find.byKey(const ValueKey('media-entry-field-hltbMainMinutes')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('media-entry-field-metacritic')),
      findsOneWidget,
    );
  });

  // Developers, Publishers, Genres and Platforms hold several values each;
  // they are edited as separate values, not one comma-separated text that
  // splits "Co., Ltd." in two (rc.9, request 2026-12-18: "Genres and
  // Platforms appear to be a single text field, though they often contain
  // multiple comma-separated values. Is that intentional?").
  testWidgets('several-value fields edit as separate values, suggested from '
      'the library', (tester) async {
    final lib = Library();
    await _entry(tester, lib, lib.second);
    await tester.tap(
      find.byKey(const ValueKey('media-entry-field-developers')),
    );
    await tester.pumpAndSettle();
    // The current value is a value of its own, removable on its own.
    expect(
      find.byKey(const ValueKey('selected-tag-Brightmoth Works')),
      findsOneWidget,
    );
    // A name with a comma stays one value.
    await addNames(tester, ['Lampwick Co., Ltd.']);
    expect(
      find.byKey(const ValueKey('selected-tag-Lampwick Co., Ltd.')),
      findsOneWidget,
    );
    await captureUx(tester, 'rc9-list-field-values');
    // Typed but not yet added: Save takes it too.
    await tester.enterText(
      find.byKey(const ValueKey('media-field-value')),
      'Tidewater',
    );
    await tester.pumpAndSettle();
    await _tap(tester, 'media-field-save');
    expect(_e(lib, lib.second).list('developers'), [
      'Brightmoth Works',
      'Lampwick Co., Ltd.',
      'Tidewater',
    ]);
    // Removing one keeps the others, in their order.
    await tester.tap(
      find.byKey(const ValueKey('media-entry-field-developers')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byTooltip('Remove Lampwick Co., Ltd. from Developer'),
    );
    await tester.pumpAndSettle();
    await _tap(tester, 'media-field-save');
    expect(_e(lib, lib.second).list('developers'), [
      'Brightmoth Works',
      'Tidewater',
    ]);

    // Genres suggest the genres already in the library.
    lib.ops.apply(
      (s) => [
        ?editEntryChange(
          s,
          lib.fourth,
          manual: {
            'genres': ['Puzzle', 'Adventure'],
          },
        ),
      ],
    );
    await _entry(tester, lib, lib.second);
    await tester.tap(find.byKey(const ValueKey('media-entry-field-genres')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('media-field-value')),
      'puz',
    );
    await tester.pumpAndSettle();
    await captureUx(tester, 'rc9-list-field-suggestions');
    await tester.tap(find.text('Puzzle').last);
    await tester.pumpAndSettle();
    await _tap(tester, 'media-field-save');
    expect(_e(lib, lib.second).list('genres'), ['Adventure', 'Puzzle']);

    // Platforms suggest the platform picker's names.
    await tester.tap(find.byKey(const ValueKey('media-entry-field-platforms')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('media-field-value')),
      'PlayStation Vi',
    );
    await tester.pumpAndSettle();
    expect(find.text('PlayStation Vita'), findsOneWidget);
    // Enter keeps what was typed unless a suggestion is picked: the arrow
    // key picks it.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await _tap(tester, 'media-field-save');
    expect(_e(lib, lib.second).list('platforms'), [
      'Lumen Station',
      'PlayStation Vita',
    ]);
  });

  testWidgets('list: notes and who shares it, notes shown above the games', (
    tester,
  ) async {
    final lib = Library();
    await _list(tester, lib);
    await _tap(tester, 'media-list-menu');
    await _tap(tester, 'media-list-menu-rename');
    await tester.enterText(
      find.byKey(const ValueKey('media-list-notes')),
      'Mainline first.\n\n- [Guide](https://guides.example.test/starfall)',
    );
    await _tap(tester, 'media-list-owner-$kim');
    await _tap(tester, 'media-list-owner-$dana');
    await _tap(tester, 'media-list-save');
    final l = lib.state.list(lib.series)!;
    expect(l.notes, startsWith('Mainline first.'));
    expect(l.owners, [kim, dana]..sort());
    expect(l.shared, isTrue);
    // Shown formatted above the games; tapping it edits the list.
    expect(find.byType(MediaNoteTile), findsOneWidget);
    expect(find.text('Guide'), findsOneWidget);
    await tester.tap(find.text('Mainline first.'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('media-list-dialog')), findsOneWidget);
    // No longer shared: both chips off.
    await _tap(tester, 'media-list-owner-$kim');
    await _tap(tester, 'media-list-owner-$dana');
    await _tap(tester, 'media-list-save');
    expect(lib.state.list(lib.series)!.owners, isEmpty);
  });

  testWidgets('run: goal, which games, a game left out and back; Delete', (
    tester,
  ) async {
    final lib = Library();
    final run = _soloRun(lib);
    await _list(tester, lib, runId: run);
    await _tap(tester, 'media-list-menu');
    await _tap(tester, 'media-list-menu-edit-run');
    await tester.enterText(
      find.byKey(const ValueKey('media-run-goal')),
      'Credits each',
    );
    await _tap(tester, 'media-run-save');
    expect(lib.state.run(run)!.goal, 'Credits each');

    // Leave a game out from its entry page (the list's long-press).
    await _entry(tester, lib, lib.second);
    await tester.longPress(
      find.byKey(ValueKey('media-entry-list-${lib.series}')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Leave out of Solo run'), findsOneWidget);
    await _tap(tester, 'media-entry-list-run-Solo');
    MediaRun r() => lib.state.run(run)!;
    expect(r().members.any((m) => m.entry.id == lib.second), isFalse);
    expect(r().chosen[lib.second], isFalse);

    // The run editor says the list's games aren't all in it.
    await _list(tester, lib, runId: run);
    await _tap(tester, 'media-list-menu');
    await _tap(tester, 'media-list-menu-edit-run');
    expect(find.text('Games added later join · 1 left out'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // On the list page it sits under "Left out of Solo run" (apart from
    // games the list doesn't count); long-press offers only what changes
    // something: take it back in, or remove it from the list.
    await tester.scrollUntilVisible(
      find.text('Starfall Saga II'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Left out of Solo run'), findsOneWidget);
    await tester.longPress(find.text('Starfall Saga II'));
    await tester.pumpAndSettle();
    expect(find.text('Include in Solo run'), findsOneWidget);
    expect(find.text('Remove from Starfall'), findsOneWidget);
    expect(find.text("Don't count in Starfall"), findsNothing);
    await _tap(tester, 'media-member-run');
    expect(r().members.any((m) => m.entry.id == lib.second), isTrue);

    // Only chosen games: the run keeps just the ones picked.
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('media-list-menu')),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await _tap(tester, 'media-list-menu');
    await _tap(tester, 'media-list-menu-edit-run');
    await _tap(tester, 'media-run-scope-chosen');
    await _tap(tester, 'media-run-save');
    expect(r().scope, 'chosen');
    expect([for (final m in r().members) m.entry.id], [lib.second]);

    // Delete: the run and its Solo row go, one action.
    await _tap(tester, 'media-list-menu');
    await _tap(tester, 'media-list-menu-edit-run');
    expect(find.text('Delete run'), findsOneWidget);
    await _tap(tester, 'media-run-delete');
    expect(lib.state.run(run), isNull);
    expect(lib.state.queue(kim, 'Solo')?.positionOf(run), isNull);
  });

  testWidgets('save for last from the entry page: Last on the list, Next '
      'moves on; back in order (rc.11)', (tester) async {
    final lib = Library();
    final run = _soloRun(lib);
    MediaRun r() => lib.state.run(run)!;
    final first = lib.state.runProgress(r()).next!;
    await _entry(tester, lib, first.id);
    await tester.longPress(
      find.byKey(ValueKey('media-entry-list-${lib.series}')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Save for last in Solo run'), findsOneWidget);
    expect(
      find.text('Stays in the run; Next comes to it once the rest is done'),
      findsOneWidget,
    );
    await captureUx(tester, 'rc11-save-for-last-menu');
    await _tap(tester, 'media-entry-list-last-Solo');
    expect(r().last, {first.id});
    expect(lib.state.runProgress(r()).next?.id, isNot(first.id));
    expect(r().members.any((m) => m.entry.id == first.id), isTrue);

    await _list(tester, lib, runId: run);
    expect(find.byKey(const ValueKey('media-member-last')), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    await captureUx(tester, 'rc11-save-for-last-list');

    await _entry(tester, lib, first.id);
    await tester.longPress(
      find.byKey(ValueKey('media-entry-list-${lib.series}')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Put back in order in Solo run'), findsOneWidget);
    await captureUx(tester, 'rc11-save-for-last-menu-saved');
    await _tap(tester, 'media-entry-list-last-Solo');
    expect(r().last, isEmpty);
    expect(lib.state.runProgress(r()).next?.id, first.id);
  });

  testWidgets('an entry opens at the run its row stands for', (tester) async {
    final lib = Library();
    // Ember Crown: Kim plays with Dana watching; a solo run starts too.
    lib.ops.apply(
      (s) => startChanges(
        s,
        lib.fifth,
        person: kim,
        who: [kim],
        started: '2026-12-01',
      ),
    );
    final runs = _e(lib, lib.fifth).activesOf(kim);
    expect(runs, hasLength(2));
    final second = runs.last;
    await _entry(tester, lib, lib.fifth, playthroughId: second.id, height: 700);
    final heading = find.byKey(ValueKey('media-entry-run-${second.id}'));
    expect(heading, findsOneWidget);
    // Scrolled so that run's heading is at the top of the page body.
    final top = tester.getRect(heading).top;
    expect(top, lessThan(120));
    // Without one, the page starts at the top (the cover shows).
    await tester.pumpWidget(const SizedBox());
    await _entry(tester, lib, lib.fifth, height: 700);
    expect(tester.getRect(heading).top, greaterThan(120));
  });

  testWidgets('notes: headings no larger than the page sections; wide cap', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const text =
        '# Route\n\nThe long way round the harbor takes the ferry, then the '
        'lighthouse stairs, then the old bridge over the quarry; it is slow '
        'but every chest on the way is worth it.';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(children: const [MediaNoteTile(text: text)]),
        ),
      ),
    );
    final theme = Theme.of(tester.element(find.byType(MediaNoteTile)));
    final heading = tester.widget<RichText>(
      find.descendant(
        of: find.byType(MediaNoteTile),
        matching: find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText() == 'Route',
        ),
      ),
    );
    expect(
      heading.text.style?.fontSize ??
          (heading.text as TextSpan).children?.first.style?.fontSize,
      lessThanOrEqualTo(theme.textTheme.titleSmall!.fontSize!),
    );
    final body = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().startsWith('The long way'),
      ),
    );
    expect(body.left, 16);
    expect(body.width, lessThanOrEqualTo(mediaNoteMaxWidth));
  });

  testWidgets('Last played comes from a playthrough when nothing else has it', (
    tester,
  ) async {
    final lib = Library();
    final bare = lib.ops.add('Lantern Moth', source: 'igdb');
    lib.ops.apply(
      (s) => [...startChanges(s, bare, person: kim, started: '2025-04-01')],
    );
    lib.ops.apply(
      (s) => finishChanges(s, bare, person: kim, date: '2025-05-02'),
    );
    await _entry(tester, lib, bare);
    expect(find.text('playthrough finished'), findsOneWidget);
    // Not offered again under Not set.
    expect(
      find.byKey(const ValueKey('media-entry-field-lastPlayed')),
      findsOneWidget,
    );
  });

  testWidgets('Last played: a finish after the source date wins, says so, '
      'and the editor asks for a date after the finish', (tester) async {
    final lib = Library();
    final relay = lib.ops.add(
      'Relay Station',
      auto: {'lastPlayed': '2026-05-03'},
      source: 'example',
    );
    lib.ops.apply(
      (s) => startChanges(s, relay, person: kim, started: '2026-04-20'),
    );
    lib.ops.apply(
      (s) => finishChanges(s, relay, person: kim, date: '2026-05-10'),
    );
    await _entry(tester, lib, relay);
    final line = find.byKey(const ValueKey('media-entry-field-lastPlayed'));
    Finder inLine(String text) =>
        find.descendant(of: line, matching: find.text(text));
    expect(inLine('May 10'), findsOneWidget);
    expect(inLine('playthrough finished'), findsOneWidget);
    expect(inLine('example · automatic'), findsNothing);

    await tester.tap(line);
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'A playthrough finished May 10. Only a later date changes it.',
      ),
      findsOneWidget,
    );
    final field = find.descendant(
      of: find.byKey(const ValueKey('media-field-value')),
      matching: find.byType(TextField),
    );
    // After the source's date but before the finish: still no change.
    await tester.enterText(field, '2026-05-08');
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        "A playthrough finished May 10. An earlier date wouldn't change "
        'Last played.',
      ),
      findsOneWidget,
    );
    await tester.enterText(field, '2026-05-12');
    await tester.pumpAndSettle();
    await _tap(tester, 'media-field-save');
    expect(_e(lib, relay).lastPlayedOf(kim)?.from, MediaPlayedFrom.person);
    expect(inLine('May 12'), findsOneWidget);
    expect(inLine('playthrough finished'), findsNothing);
  });

  for (final scale in [0.9, 2.0]) {
    testWidgets(
      'dialog buttons: Delete at the left, apart from Cancel ($scale)',
      (tester) async {
        final lib = Library();
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _entry(tester, lib, lib.remake);
        await _tap(tester, 'media-entry-menu');
        await _tap(tester, 'media-entry-menu-edit');
        final delete = tester.getRect(
          find.byKey(const ValueKey('media-entry-delete')),
        );
        final cancel = tester.getRect(find.text('Cancel'));
        // The dialog's surface (the widget's own box includes its inset).
        final dialog = tester.getRect(
          find
              .descendant(
                of: find.byKey(const ValueKey('media-entry-edit-dialog')),
                matching: find.byType(Material),
              )
              .first,
        );
        // Delete hugs the dialog's left edge; Cancel sits at the right half
        // or, at large text, a row below.
        expect(delete.left - dialog.left, lessThan(40));
        if (scale < 1.5) {
          expect(cancel.left, greaterThan(dialog.center.dx - 40));
        } else {
          // Too wide for one row: Delete gets its own row, above.
          expect(delete.bottom, lessThanOrEqualTo(cancel.top));
        }
      },
    );
  }
}

/// The hint a screen reader gives for the node's long press.
String? _longPressHint(SemanticsData d) => [
  for (final id in d.customSemanticsActionIds ?? const <int>[])
    if (CustomSemanticsAction.getAction(id) case final a?
        when a.action == SemanticsAction.longPress)
      a.hint,
].firstOrNull;
