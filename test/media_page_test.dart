import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/application/media_undo_history.dart';
import 'package:tandemlog/media/media_rows.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';
import 'support/media_ui_fixture.dart';

Future<MediaPageHarnessState> pumpMedia(
  WidgetTester tester, {
  MediaUiLibrary? library,
  Size size = const Size(1280, 860),
  double textScale = 1,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MediaPageHarness(
      key: UniqueKey(),
      library: library ?? MediaUiLibrary(),
      theme: theme,
    ),
  );
  await tester.pumpAndSettle();
  return tester.state<MediaPageHarnessState>(find.byType(MediaPageHarness));
}

Future<void> chooseView(WidgetTester tester, String view) async {
  await tester.tap(find.byKey(const ValueKey('media-filter')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('media-view-$view')));
  await tester.pumpAndSettle();
}

MediaEntry entryNamed(MediaState s, String title) =>
    s.visible.firstWhere((e) => e.title == title);

void main() {
  group('rows', () {
    final library = MediaUiLibrary();
    final state = library.state;

    test(
      'Slots: filled slots list entries; empty ones show the suggestion',
      () {
        final sections = mediaSlotSections(state);
        expect(sections.map((s) => s.heading), [
          'One-handed retro',
          'Modern',
          'Dual-screen handheld',
          'Series',
          'Hester watches',
          'Other in progress',
        ]);
        final retro = sections[0].rows.single as MediaOpenSlotRow;
        expect(retro.slot.candidate?.title, 'Harvest Moon: More Friends');
        expect(retro.slot.candidateList, isNull);
        final series = sections[3].rows.single as MediaOpenSlotRow;
        expect(series.slot.candidate?.title, 'Twilight Princess');
        expect(series.slot.candidateList?.name, 'The Legend of Zelda');
        expect(
          [for (final r in sections[1].rows) (r as MediaEntryRow).entry.title],
          ['Final Fantasy XVI'],
        );
        // Stardew is in progress in no slot; Parked is left out.
        expect(
          [
            for (final r in sections.last.rows)
              (r as MediaEntryRow).entry.title,
          ],
          ['Stardew Valley'],
        );
      },
    );

    test('List: release order, Next marked, part-of runs collapse, '
        'excluded last, notes first', () {
      final zelda = state.lists.firstWhere(
        (l) => l.name == 'The Legend of Zelda',
      );
      final sections = mediaMemberSections(zelda);
      final rows = sections.first.rows;
      expect(rows.first, isA<MediaListNotesRow>());
      final members = rows.whereType<MediaEntryRow>().toList();
      expect(
        [for (final r in members) r.entry.title],
        [
          'Ocarina of Time',
          'The Minish Cap',
          'Twilight Princess',
          'Breath of the Wild',
          'Tears of the Kingdom',
        ],
      );
      expect(
        [for (final r in members) r.mark],
        ['Finished', 'In progress', 'Next', 'Backlog', 'Backlog'],
      );
      expect(sections.last.heading, 'Excluded');
      expect(
        (sections.last.rows.single as MediaEntryRow).entry.title,
        'Zelda (CD-i)',
      );

      final pokemon = state.lists.firstWhere((l) => l.name == 'Pokémon');
      // The group holding Next starts open: its own section, the group row
      // pinned above its members. Toggling closes it into one row.
      final open = mediaMemberSections(pokemon);
      final group = open.single.pinned!;
      expect(group.partOf, 'Pokémon Red');
      expect(group.expanded, isTrue);
      expect(group.done, 2);
      expect(group.members.length, 4);
      expect(group.next?.title, 'Venusaur');
      expect([
        for (final r in open.single.rows)
          ((r as MediaEntryRow).nested, r.showPartOf),
      ], everyElement((true, false)));
      final closed = mediaMemberSections(pokemon, toggled: {group.key});
      expect(closed.single.pinned, isNull);
      expect((closed.single.rows.single as MediaPartGroupRow).expanded, false);
    });

    test('All: status order; Backlog oldest added first; Finished newest '
        'finish first', () {
      final sections = mediaAllSections(state);
      expect(sections.map((s) => s.key), [
        'In progress',
        'Parked',
        'Backlog',
        'Finished',
        'Dropped',
      ]);
      expect(sections.first.heading, 'In progress · 3');
      final backlog = [
        for (final r in sections[2].rows) (r as MediaEntryRow).entry.title,
      ];
      expect(backlog.first, 'Harvest Moon: More Friends');
      expect(
        backlog.indexOf('Zelda (CD-i)'),
        lessThan(backlog.indexOf('Hades')),
      );
      final finished = [
        for (final r in sections[3].rows) (r as MediaEntryRow).entry.title,
      ];
      expect(finished.first, 'Ocarina of Time');
      final filtered = mediaAllSections(
        state,
        filters: const MediaFilters(who: {'Hester'}),
      );
      expect(
        [
          for (final s in filtered)
            for (final r in s.rows) (r as MediaEntryRow).entry.title,
        ],
        ['Final Fantasy XVI', 'Stardew Valley'],
      );
    });

    test(
      'Search groups matches and offers Add only without an exact title',
      () {
        final found = mediaSearchSections(state, 'zelda');
        expect(found.last.rows.single, isA<MediaAddRow>());
        expect(
          found
              .expand((s) => s.rows)
              .whereType<MediaEntryRow>()
              .map((r) => r.entry.title),
          ['Zelda (CD-i)'],
        );
        final exact = mediaSearchSections(state, 'hades');
        expect(exact.expand((s) => s.rows).whereType<MediaAddRow>(), isEmpty);
      },
    );

    test('Row line 2 shows only values that exist', () {
      expect(
        mediaDetailLine(entryNamed(state, 'Twilight Princess')),
        '2006 · Wii · HLTB 45 h / 70 h · OC 95',
      );
      expect(
        mediaDetailLine(entryNamed(state, 'Final Fantasy XVI')),
        '2023 · OC 87',
      );
      expect(
        mediaDetailLine(entryNamed(state, 'Bulbasaur'), showPartOf: false),
        '1996',
      );
      expect(mediaHours(45), '45 min');
      final anthem = entryNamed(state, 'Anthem').playthroughs.single;
      expect(
        mediaPlaythroughLine(anthem),
        "2019-03-01 → 2019-03-09 · Dropped · 10 h · Wish I'd spent the time "
        'elsewhere · PC',
      );
    });
  });

  test('Undo history keeps the latest 50 local actions of one workspace', () {
    final ops = MediaOps();
    final history = MediaUndoHistory()..setWorkspace('a');
    for (var i = 0; i < 52; i++) {
      final r = ops.op(writerA, i + 1, 'slot.edit', uid(i + 1), {
        'values': {'name': 'S$i'},
      });
      history.record('Edit S$i', [r]);
    }
    expect(history.length, MediaUndoHistory.capacity);
    expect(history.latest!.label, 'Edit S51');
    history.complete(history.latest!);
    expect(history.latest!.label, 'Edit S50');
    history.setWorkspace('b');
    expect(history.latest, isNull);
  });

  group('page', () {
    testWidgets('Slots is the default; Start on a suggestion fills that slot '
        'as one Undo', (tester) async {
      final host = await pumpMedia(tester);
      expect(find.text('Series'), findsWidgets);
      expect(find.text('Open · next: Twilight Princess'), findsOneWidget);
      expect(find.text('The Legend of Zelda'), findsOneWidget);
      expect(find.text('Other in progress'), findsOneWidget);
      expect(find.text('Hogwarts Legacy'), findsNothing);
      final series = host.widget.library.slots['Series']!;
      await tester.tap(find.byKey(ValueKey('media-slot-start-$series')));
      await tester.pumpAndSettle();
      final tp = entryNamed(host.state, 'Twilight Princess');
      expect(tp.status, 'In progress');
      expect(tp.slots, contains(series));
      expect(host.undo.single.label, 'Start Twilight Princess');
      expect(host.undo.single.records.length, 2);
      expect(find.text('Open · next: Twilight Princess'), findsNothing);
      expect(find.byTooltip('Undo Start Twilight Princess'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('undo-media-action')));
      await tester.pumpAndSettle();
      expect(entryNamed(host.state, 'Twilight Princess').status, 'Backlog');
      expect(find.text('Open · next: Twilight Princess'), findsOneWidget);
    });

    testWidgets('Lists → List: Next marked, group expands, back returns', (
      tester,
    ) async {
      await pumpMedia(tester);
      await chooseView(tester, 'lists');
      expect(find.text('1 of 5 · Next: Twilight Princess'), findsOneWidget);
      // An empty list has no second line.
      expect(find.text('Empty series'), findsOneWidget);
      expect(find.textContaining('0 of 0'), findsNothing);
      await tester.tap(find.text('The Legend of Zelda'));
      await tester.pumpAndSettle();
      expect(find.text('Next'), findsOneWidget);
      expect(find.text('Excluded'), findsOneWidget);
      expect(find.text('Notes'), findsOneWidget);
      expect(find.byKey(const ValueKey('media-list-back')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('media-list-back')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pokémon'));
      await tester.pumpAndSettle();
      // Next's group starts open with Next marked; a tap closes it.
      expect(find.text('Bulbasaur'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      await tester.tap(find.text('Pokémon Red'));
      await tester.pumpAndSettle();
      expect(find.text('Bulbasaur'), findsNothing);
      expect(find.text('2 of 4 · Next: Venusaur'), findsOneWidget);
    });

    testWidgets('Dragging a list changes its priority as one action', (
      tester,
    ) async {
      final host = await pumpMedia(tester);
      await chooseView(tester, 'lists');
      final before = [for (final l in host.state.lists) l.name];
      expect(before.first, 'Up Next');
      final handle = find.descendant(
        of: find.byKey(
          ValueKey(
            'media-list-${host.widget.library.lists['Supergiant Games']}',
          ),
        ),
        matching: find.byIcon(Icons.drag_handle),
      );
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.moveBy(const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(host.state.lists.first.name, 'Supergiant Games');
      expect(host.undo.single.label, 'Move Supergiant Games');
    });

    testWidgets('All and its filters; Search adds an entry and opens it', (
      tester,
    ) async {
      final host = await pumpMedia(tester);
      await chooseView(tester, 'all');
      expect(find.text('In progress · 3'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('media-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-more-filters')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Hester'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('In progress · 2'), findsOneWidget);
      expect(find.text('Hades'), findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('media-search')),
        'Okami',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-search-add')));
      await tester.pumpAndSettle();
      expect(find.text('Add media'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('media-add-confirm')));
      await tester.pumpAndSettle();
      final okami = entryNamed(host.state, 'Okami');
      expect(okami.status, 'Backlog');
      expect(okami.added, mediaToday);
      expect(okami.who, ['Lee']);
      expect(find.byKey(const ValueKey('media-editor-title')), findsOneWidget);
      expect(host.undo.last.label, 'Add Okami');
    });

    testWidgets('Editor: status actions apply; Finish records the target '
        'level; overrides offer Use automatic', (tester) async {
      final host = await pumpMedia(tester);
      await chooseView(tester, 'all');
      await tester.tap(find.text('Bastion'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('media-status-text')), findsOneWidget);
      // Backlog: Start, Finish, Drop only.
      expect(find.byKey(const ValueKey('media-status-start')), findsOneWidget);
      expect(find.byKey(const ValueKey('media-status-park')), findsNothing);
      expect(find.byKey(const ValueKey('media-status-backlog')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('media-status-start')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('media-status-text')))
            .data,
        'In progress since $mediaToday',
      );
      await tester.tap(find.byKey(const ValueKey('media-status-finish')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-verdict-Loved it')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('media-finish-confirm')));
      await tester.pumpAndSettle();
      final bastion = entryNamed(host.state, 'Bastion');
      expect(bastion.status, 'Finished');
      final last = bastion.playthroughs.last;
      expect(
        (last.level, last.verdict, last.finished),
        ('100%', 'Loved it', mediaToday),
      );
      // Target: auto 100% → manual Credits shows Use automatic.
      expect(find.byKey(const ValueKey('media-use-auto-target')), findsNothing);
      await tester.ensureVisible(find.text('Credits').first);
      await tester.tap(find.text('Credits').first);
      await tester.pumpAndSettle();
      expect(entryNamed(host.state, 'Bastion').target, 'Credits');
      await tester.tap(find.byKey(const ValueKey('media-use-auto-target')));
      await tester.pumpAndSettle();
      expect(entryNamed(host.state, 'Bastion').isManual('target'), isFalse);
      // A slot chip toggled back to its automatic state removes the override.
      final modern = host.widget.library.slots['Modern']!;
      final chip = find.byKey(ValueKey('media-slot-chip-$modern'));
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(entryNamed(host.state, 'Bastion').manualSlots[modern], isTrue);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(
        entryNamed(host.state, 'Bastion').manualSlots.containsKey(modern),
        isFalse,
      );
      expect(host.writes, 6);
    });

    testWidgets('Park asks for a reason; Back to backlog closes the run', (
      tester,
    ) async {
      final host = await pumpMedia(tester);
      await tester.tap(find.text('Final Fantasy XVI').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-status-park')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('media-text-input')),
        'Waiting for Hester',
      );
      await tester.tap(find.byKey(const ValueKey('media-text-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('Parked: Waiting for Hester'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('media-status-backlog')));
      await tester.pumpAndSettle();
      final ff = entryNamed(host.state, 'Final Fantasy XVI');
      expect(ff.status, 'Backlog');
      expect(ff.playthroughs.single.ended, 'unfinished');
    });

    testWidgets('Finish takes a year or month ("beat it in 2015")', (
      tester,
    ) async {
      final host = await pumpMedia(tester);
      await chooseView(tester, 'all');
      await tester.tap(find.text('Bastion'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-status-finish')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('media-finish-date')),
        '2015-13',
      );
      await tester.tap(find.byKey(const ValueKey('media-finish-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('Use YYYY, YYYY-MM or YYYY-MM-DD.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('media-finish-date')),
        '2015',
      );
      await tester.tap(find.byKey(const ValueKey('media-finish-confirm')));
      await tester.pumpAndSettle();
      final bastion = entryNamed(host.state, 'Bastion');
      expect(bastion.status, 'Finished');
      expect(bastion.playthroughs.map((p) => p.finished), contains('2015'));
    });

    testWidgets('Opening a 2,000-member list shows its Next', (tester) async {
      final library = MediaUiLibrary(longParts: 2000);
      await pumpMedia(tester, library: library);
      await chooseView(tester, 'lists');
      await tester.tap(find.text('Living Dex'));
      await tester.pumpAndSettle();
      // Members 1-1,500 are finished: Dex #1501's group opens, marked Next.
      final next = find
          .ancestor(of: find.text('Next'), matching: find.byType(Row))
          .first;
      expect(find.text('Dex #1501'), findsOneWidget);
      final box = tester.getRect(next);
      expect(box.top, greaterThan(0));
      expect(box.bottom, lessThan(860));
    });

    for (final (label, size, scale) in [
      ('390 px', const Size(390, 844), 1.0),
      ('390 px at 200% text', const Size(390, 844), 2.0),
      ('wide at 200% text', const Size(1280, 860), 2.0),
    ]) {
      testWidgets('every view and the editor lay out at $label', (
        tester,
      ) async {
        for (final theme in [ThemeData.light(), ThemeData.dark()]) {
          await pumpMedia(tester, size: size, textScale: scale, theme: theme);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Final Fantasy XVI').first);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.drag(
            find.byType(SingleChildScrollView).last,
            const Offset(0, -2000),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tap(find.byKey(const ValueKey('media-editor-close')));
          await tester.pumpAndSettle();
          for (final view in ['lists', 'all']) {
            await chooseView(tester, view);
            expect(tester.takeException(), isNull);
          }
          await chooseView(tester, 'lists');
          await tester.tap(find.text('The Legend of Zelda'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    }
  });
}
