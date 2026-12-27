import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';
import 'package:tandemlog/media/ui/media_lists_chooser.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_editing_more_test.dart' show addNames;
import 'media_list_groups_test.dart' show GuideFake;
import 'media_ui_pages_test.dart' show Library, people, pump;
import 'support/media_platform_pick.dart';
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// Editing in the app (design/media.md §12): what the data model and the
// agent CLI can change, a person can change from the entry, list and
// lists pages. Invented household (Kim, Dana) and titles.

Future<void> _entry(
  WidgetTester tester,
  Library lib,
  String id, {
  VoidCallback? onBack,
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
    onBack: onBack,
  ),
  height: 2400,
);

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

Future<void> _menu(WidgetTester tester, String value) async {
  await _tap(tester, 'media-entry-menu');
  await _tap(tester, 'media-entry-menu-$value');
}

Future<void> _choose(WidgetTester tester, String key, String item) async {
  await _tap(tester, key);
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

MediaEntry _e(Library lib, String id) => lib.state.entries[id]!;

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  group('Playthroughs', () {
    testWidgets('an earlier finish: date, level, verdict, hours', (
      tester,
    ) async {
      final lib = Library();
      final earlier = _e(
        lib,
        lib.fifth,
      ).playthroughs.firstWhere((p) => p.state == 'finished');
      await _entry(tester, lib, lib.fifth);
      await _tap(tester, 'media-entry-earlier-${earlier.id}');
      await tester.enterText(
        find.byKey(const ValueKey('media-pt-finished')),
        '2024-03',
      );
      await _choose(tester, 'media-pt-level', '100%');
      await _choose(tester, 'media-pt-verdict', 'Loved it');
      await tester.enterText(
        find.byKey(const ValueKey('media-pt-hours')),
        '46.5',
      );
      await tester.enterText(
        find.byKey(const ValueKey('media-pt-goal')),
        'Heroic co-op',
      );
      await tester.pumpAndSettle();
      await captureUx(tester, 'edit-playthrough-earlier');
      await _tap(tester, 'media-pt-save');
      final p = _e(
        lib,
        lib.fifth,
      ).playthroughs.firstWhere((p) => p.id == earlier.id);
      expect(
        (p.finished, p.level, p.verdict, p.minutes),
        ('2024-03', '100%', 'Loved it', 2790),
      );
      // The goal says what that run was, after the level.
      expect(
        find.text('100% · Heroic co-op · Loved it · 46½ h'),
        findsOneWidget,
      );
      await captureUx(tester, 'entry-earlier-goal');
      // A wrong date shows its error beside the field and blocks Save.
      await _tap(tester, 'media-entry-earlier-${earlier.id}');
      await tester.enterText(
        find.byKey(const ValueKey('media-pt-finished')),
        '2024-13',
      );
      await tester.pumpAndSettle();
      expect(find.text('YYYY, YYYY-MM or YYYY-MM-DD'), findsOneWidget);
      final save = tester.widget<FilledButton>(
        find.byKey(const ValueKey('media-pt-save')),
      );
      expect(save.onPressed, isNull);
      // Cancel writes nothing.
      final before = lib.ops.all.length;
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(lib.ops.all.length, before);
    });

    // rc.13 notes review: the button is the next episode's, over the end of a
    // season too, and "all of it" never takes its place.
    testWidgets('a show: its next episode, into the next season; all of it '
        'only when its episodes can be read', (tester) async {
      final lib = Library();
      final show = lib.ops.add(
        'Kelp Street',
        type: 'Show',
        auto: {
          'ids': {'tmdb': 'tv:1'},
          'episodes': 6,
          'watches': watchesOf({kim: 2}, day: '2026-11-30'),
        },
      );
      final guide = GuideFake({
        1: {1: 3, 2: 3},
      });
      Future<void> open() => pump(
        tester,
        lib,
        (s, w) => MediaEntryPage(
          key: ValueKey(guide.online),
          state: s,
          entryId: show,
          person: kim,
          people: people,
          episodes: guide,
          onApply: w,
          onOpenList: (_, {runId}) {},
        ),
      );
      const next = 'media-entry-watched-next', all = 'media-entry-watched-all';
      Finder starts(String key) => find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith(key),
      );
      await open();
      await tester.pumpAndSettle();
      expect(find.text('Watched S1E3'), findsOneWidget);
      await tester.tap(starts(next).first);
      await tester.pumpAndSettle();
      expect(find.text('Watched S2E1'), findsOneWidget);
      await tester.tap(starts(next).first);
      await tester.pumpAndSettle();
      expect(find.text('Watched S2E2'), findsOneWidget);
      expect(_e(lib, show).watched[kim], 4);
      // Offline: nothing is written, and it says so.
      guide.online = false;
      await open();
      await tester.pumpAndSettle();
      final before = lib.ops.all.length;
      expect(tester.widget(starts(all).first), isA<OutlinedButton>());
      await tester.tap(starts(all).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text("Couldn't load the episodes"),
        ),
        findsOneWidget,
      );
      expect(lib.ops.all.length, before);
    });

    // A film or show is watched, not played (rc.13 review): no Platform,
    // Goal or Hours unless the viewing holds one, one group of people, and
    // only levels that fit.
    testWidgets('a viewing has no game fields', (tester) async {
      final lib = Library();
      final film = lib.state.visible.firstWhere(
        (e) => e.title == 'Copper Street',
      );
      final p = film.playthroughs.single;
      await _entry(tester, lib, film.id);
      await _tap(tester, 'media-entry-earlier-${p.id}');
      for (final gone in [
        'Platform',
        'Goal',
        'Hours',
        'Level',
        'Plays',
        'Watches',
      ]) {
        expect(find.text(gone), findsNothing, reason: gone);
      }
      expect(find.text('Watched by'), findsOneWidget);
      await captureUx(tester, 'edit-viewing');
      await _tap(tester, 'media-pt-state');
      expect(find.text('Ongoing'), findsNothing);
      await tester.tap(find.text('Finished').last);
      await tester.pumpAndSettle();
      // Nothing changed: nothing written.
      final before = lib.ops.all.length;
      await _tap(tester, 'media-pt-save');
      expect(lib.ops.all.length, before);
      // Taking the player out leaves the one who watched along.
      await _tap(tester, 'media-entry-earlier-${p.id}');
      await _tap(tester, 'media-pt-watched by-$dana');
      await _tap(tester, 'media-pt-save');
      final after = _e(lib, film.id).playthroughs.single;
      expect(after.who, [kim]);
      expect(after.watchers, isEmpty);
    });

    testWidgets('the active one: platform, company, slot, goal', (
      tester,
    ) async {
      final lib = Library();
      lib.ops.apply(
        (s) => [
          slotChange(uid(990), {
            'name': 'Series',
            'person': kim,
            'position': 0,
            'candidates': 'series',
          }),
        ],
      );
      final active = _e(lib, lib.fifth).activeOf(kim)!;
      await _entry(tester, lib, lib.fifth);
      await _tap(tester, 'media-entry-edit-${active.id}');
      // The slot picker names the series the slot would follow.
      expect(find.text('Series: Starfall'), findsOneWidget);
      await captureUx(tester, 'edit-playthrough-active');
      await _tap(tester, 'media-pt-slot-${uid(990)}');
      await pickPlatform(tester, 'media-pt-platform', search: 'Lumen Station');
      await tester.enterText(find.byKey(const ValueKey('media-pt-goal')), '');
      // Dana from watching to playing: Together.
      await _tap(tester, 'media-pt-plays-$dana');
      await _tap(tester, 'media-pt-save');
      await captureUx(tester, 'entry-after-edit');
      final p = _e(lib, lib.fifth).activeOf(kim)!;
      expect(p.id, active.id);
      expect(p.platform, 'Lumen Station');
      expect(p.goal, isNull);
      expect(p.who, [kim, dana]..sort());
      expect(p.watchers, isEmpty);
      expect(p.slots, {uid(990)});
      expect(find.text('Together with Dana'), findsOneWidget);
      expect(find.text('Series: Starfall'), findsOneWidget);
    });

    testWidgets('undo a finish, then delete the playthrough', (tester) async {
      final lib = Library();
      final p = _e(lib, lib.first).playthroughs.single;
      await _entry(tester, lib, lib.first);
      await _tap(tester, 'media-entry-earlier-${p.id}');
      await _choose(tester, 'media-pt-state', 'In progress');
      // An active playthrough has no end: those fields go.
      expect(find.byKey(const ValueKey('media-pt-finished')), findsNothing);
      await _tap(tester, 'media-pt-save');
      var now = _e(lib, lib.first).activeOf(kim)!;
      expect((now.id, now.finished), (p.id, null));
      expect(find.text('Playing now'), findsOneWidget);
      expect(find.text('Earlier playthroughs'), findsNothing);
      await _tap(tester, 'media-entry-edit-${p.id}');
      await _tap(tester, 'media-pt-delete');
      expect(_e(lib, lib.first).playthroughs, isEmpty);
      expect(find.text('Playing now'), findsNothing);
      expect(find.byKey(const ValueKey('media-entry-start')), findsOneWidget);
    });

    testWidgets('no second running playthrough with the same company', (
      tester,
    ) async {
      final lib = Library();
      final old = _e(lib, lib.first).playthroughs.single;
      lib.ops.apply(
        (s) => startChanges(s, lib.first, person: kim, started: '2026-12-01'),
      );
      await _entry(tester, lib, lib.first);
      await _tap(tester, 'media-entry-earlier-${old.id}');
      await _choose(tester, 'media-pt-state', 'In progress');
      expect(
        find.text('Already in progress with this company'),
        findsOneWidget,
      );
      await captureUx(tester, 'edit-playthrough-clash');
      FilledButton save() => tester.widget<FilledButton>(
        find.byKey(const ValueKey('media-pt-save')),
      );
      expect(save().onPressed, isNull);
      // Together with Dana is another company: allowed.
      await _tap(tester, 'media-pt-plays-$dana');
      expect(find.text('Already in progress with this company'), findsNothing);
      await _tap(tester, 'media-pt-save');
      expect(_e(lib, lib.first).activesOf(kim), hasLength(2));
    });

    testWidgets('the next playthrough is edited the same way', (tester) async {
      final lib = Library();
      final planned = _e(lib, lib.third).plannedOf(kim)!;
      await _entry(tester, lib, lib.third);
      await _tap(tester, 'media-entry-edit-${planned.id}');
      await tester.enterText(
        find.byKey(const ValueKey('media-pt-goal')),
        '100%',
      );
      await _tap(tester, 'media-pt-save');
      expect(_e(lib, lib.third).plannedOf(kim)!.goal, '100%');
      // The goal; the Details name of the (empty) 100% time says it is
      // HLTB's, so the two no longer read alike (rc.9).
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('HLTB 100%'), findsOneWidget);
    });
  });

  group('Entry', () {
    testWidgets('edit title, type, release date; emptying goes back', (
      tester,
    ) async {
      final lib = Library();
      await _entry(tester, lib, lib.fifth);
      await _menu(tester, 'edit');
      await captureUx(tester, 'edit-entry');
      await tester.enterText(
        find.byKey(const ValueKey('media-entry-edit-title')),
        'Starfall: Ember Crown (2023)',
      );
      await tester.enterText(
        find.byKey(const ValueKey('media-entry-edit-released')),
        '2023',
      );
      await tester.enterText(
        find.byKey(const ValueKey('media-entry-edit-part-of')),
        'Starfall',
      );
      await tester.pumpAndSettle();
      await _tap(tester, 'media-entry-edit-save');
      var e = _e(lib, lib.fifth);
      expect(e.title, 'Starfall: Ember Crown (2023)');
      expect((e.released, e.manual['released']), ('2023', '2023'));
      expect(e.partOf, 'Starfall');
      expect(
        find.byKey(const ValueKey('media-use-auto-released')),
        findsOneWidget,
      );
      // Emptying the person's date goes back to the catalogue's.
      await _menu(tester, 'edit');
      await tester.enterText(
        find.byKey(const ValueKey('media-entry-edit-released')),
        '',
      );
      await _choose(tester, 'media-entry-edit-type', 'Book');
      await _tap(tester, 'media-entry-edit-save');
      e = _e(lib, lib.fifth);
      expect(e.isManual('released'), isFalse);
      expect(e.released, '2023-06-22');
      expect(e.type, 'Book');
    });

    testWidgets('delete goes back; one Undo restores', (tester) async {
      final lib = Library();
      var back = 0;
      await _entry(tester, lib, lib.second, onBack: () => back++);
      await _menu(tester, 'edit');
      await _tap(tester, 'media-entry-delete');
      expect(_e(lib, lib.second).deleted, isTrue);
      expect(back, 1);
    });

    testWidgets('a person\'s value over a source: hours, main story', (
      tester,
    ) async {
      final lib = Library();
      await _entry(tester, lib, lib.fifth);
      expect(find.text('16 h'), findsOneWidget);
      await _tap(tester, 'media-entry-field-playMinutes');
      await captureUx(tester, 'edit-field-hours');
      await tester.enterText(
        find.byKey(const ValueKey('media-field-value')),
        '20',
      );
      await _tap(tester, 'media-field-save');
      expect(_e(lib, lib.fifth).playMinutesOf(kim), 1200);
      expect(_e(lib, lib.fifth).playMinutesOf(dana), 948);
      expect(find.text('20 h'), findsOneWidget);
      // Use automatic goes back to the source's.
      await _tap(tester, 'media-entry-field-playMinutes');
      await _tap(tester, 'media-field-use-auto');
      expect(_e(lib, lib.fifth).isManual('personMinutes'), isFalse);
      expect(find.text('16 h'), findsOneWidget);
      await _tap(tester, 'media-entry-field-hltbMainMinutes');
      await tester.enterText(
        find.byKey(const ValueKey('media-field-value')),
        '30',
      );
      await _tap(tester, 'media-field-save');
      expect(_e(lib, lib.fifth).hltbMainMinutes, 1800);
      await _tap(tester, 'media-entry-field-developers');
      await addNames(tester, ['Tidewater']);
      await _tap(tester, 'media-field-save');
      expect(_e(lib, lib.fifth).list('developers'), [
        'Brightmoth Works',
        'Tidewater',
      ]);
    });

    testWidgets('owned copies: add, edit, delete', (tester) async {
      final lib = Library();
      await _entry(tester, lib, lib.fifth);
      await _tap(tester, 'media-entry-owned-${uid(902)}');
      await tester.enterText(
        find.byKey(const ValueKey('media-owned-via')),
        'Shop',
      );
      await _tap(tester, 'media-owned-save');
      expect(_e(lib, lib.fifth).owned.single.via, 'Shop');
      expect(find.text('PC · digital · Shop'), findsOneWidget);
      await _menu(tester, 'owned');
      await pickPlatform(
        tester,
        'media-owned-platform',
        search: 'Lumen Station',
      );
      await _choose(tester, 'media-owned-format', 'Physical');
      await captureUx(tester, 'edit-owned-new');
      await _tap(tester, 'media-owned-save');
      expect(find.text('Lumen Station · physical'), findsOneWidget);
      // A new copy is the person adding it (rc.6).
      expect([
        for (final o in _e(lib, lib.fifth).owned) (o.platform, o.person),
      ], containsAll([('Lumen Station', kim), ('PC', null)]));
      await _tap(tester, 'media-entry-owned-${uid(902)}');
      await _tap(tester, 'media-owned-delete');
      expect(
        [for (final o in _e(lib, lib.fifth).owned) o.platform],
        ['Lumen Station'],
      );
      // Owner: hand the copy to someone else; the row says whose it is.
      final copy = _e(lib, lib.fifth).owned.single;
      await _tap(tester, 'media-entry-owned-${copy.id}');
      expect(find.text('Owner'), findsOneWidget);
      expect(find.text('Shared'), findsOneWidget);
      await _tap(tester, 'media-owned-owner-$dana');
      await captureUx(tester, 'edit-owned-owner');
      await _tap(tester, 'media-owned-save');
      expect(_e(lib, lib.fifth).owned.single.person, dana);
      expect(
        find.text("Lumen Station · physical\u00A0· ${people[dana]}'s"),
        findsOneWidget,
      );
      await _tap(tester, 'media-entry-owned-${copy.id}');
      await _tap(tester, 'media-owned-owner-');
      await _tap(tester, 'media-owned-save');
      expect(_e(lib, lib.fifth).owned.single.person, isNull);
      expect(find.text('Lumen Station · physical'), findsOneWidget);
    });
  });

  group('Queues and lists', () {
    testWidgets(
      'add to and remove from a queue; a done game\'s row counts from today',
      (tester) async {
        final lib = Library();
        // Starfall Saga is finished by Kim with nothing planned.
        await _entry(tester, lib, lib.first);
        await _menu(tester, 'add-Solo');
        expect(lib.state.queue(kim, 'Solo')!.positionOf(lib.first), isNotNull);
        expect(_e(lib, lib.first).plannedOf(kim), isNull);
        expect(
          lib.state
              .queue(kim, 'Solo')!
              .rows
              .firstWhere((r) => r.target == lib.first)
              .since,
          lib.state.today,
        );
        expect([
          for (final r in lib.state.view(kim).backlog('Solo')) r.entry?.id,
        ], contains(lib.first));
        // A Together row of a game not done by both needs no date.
        final second = Library();
        final t = queueEntryChanges(
          second.state,
          kim,
          'Together',
          second.second,
          household: people.keys,
        );
        expect([for (final c in t) c.family], ['queue.edit']);
        // Remove from Solo.
        await _menu(tester, 'remove-Solo');
        expect(lib.state.queue(kim, 'Solo')!.positionOf(lib.first), isNull);
      },
    );

    testWidgets('add to a list or a new one; exclude, include, remove', (
      tester,
    ) async {
      final lib = Library();
      await _entry(tester, lib, lib.forever);
      expect(find.text('Lists'), findsNothing);
      await _menu(tester, 'list');
      await tester.enterText(
        find.byKey(const ValueKey('media-pick-search')),
        'star',
      );
      await tester.pumpAndSettle();
      await _tap(tester, 'media-pick-${lib.series}');
      expect(lib.state.listsOf[lib.forever]!.single.id, lib.series);
      await _menu(tester, 'list');
      await _tap(tester, 'media-pick-new');
      await tester.enterText(
        find.byKey(const ValueKey('media-list-name')),
        'Comfort games',
      );
      await tester.pumpAndSettle();
      await _tap(tester, 'media-list-save');
      final comfort = lib.state.lists.firstWhere(
        (l) => l.name == 'Comfort games',
      );
      expect(comfort.kind, 'Other');
      expect(comfort.members.single.entry.id, lib.forever);
      // Long-press a list: stop counting, count again, remove.
      final row = find.byKey(ValueKey('media-entry-list-${comfort.id}'));
      await tester.longPress(row);
      await tester.pumpAndSettle();
      await captureUx(tester, 'entry-list-menu');
      await _tap(tester, 'media-entry-list-exclude');
      expect(lib.state.list(comfort.id)!.excluded.single.entry.id, lib.forever);
      await tester.longPress(row);
      await tester.pumpAndSettle();
      expect(find.text('Count in Comfort games again'), findsOneWidget);
      expect(find.text("Don't count in Comfort games"), findsNothing);
      await _tap(tester, 'media-entry-list-exclude');
      expect(lib.state.list(comfort.id)!.members.single.entry.id, lib.forever);
      await tester.longPress(row);
      await tester.pumpAndSettle();
      await _tap(tester, 'media-entry-list-remove');
      expect(lib.state.list(comfort.id)!.members, isEmpty);
      expect(row, findsNothing);
    });

    testWidgets('list page: rename, put in a queue, delete', (tester) async {
      final lib = Library();
      var back = 0;
      await pump(
        tester,
        lib,
        (s, w) => MediaListPage(
          state: s,
          listId: lib.series,
          person: kim,
          people: people,
          onApply: w,
          onOpenEntry: (_, {section}) {},
          onBack: () => back++,
        ),
      );
      await _tap(tester, 'media-list-menu');
      await captureUx(tester, 'list-menu');
      await _tap(tester, 'media-list-menu-rename');
      await tester.enterText(
        find.byKey(const ValueKey('media-list-name')),
        'Starfall saga',
      );
      await tester.pumpAndSettle();
      await _tap(tester, 'media-list-save');
      expect(lib.state.list(lib.series)!.name, 'Starfall saga');
      expect(find.text('Starfall saga'), findsOneWidget);
      await _tap(tester, 'media-list-menu');
      await _tap(tester, 'media-list-menu-run-Solo');
      final run = lib.state.runsOf(lib.series).single;
      expect(run.queue, 'Solo');
      expect(run.people, [kim]);
      expect(lib.state.queue(kim, 'Solo')!.rows.first.target, run.id);
      // In Solo now: the menu offers only Together.
      await _tap(tester, 'media-list-menu');
      expect(
        find.byKey(const ValueKey('media-list-menu-run-Solo')),
        findsNothing,
      );
      await _tap(tester, 'media-list-menu-delete');
      expect(lib.state.list(lib.series), isNull);
      expect(lib.state.run(run.id), isNull);
      expect(back, 1);
    });

    testWidgets('lists page: New list creates it and opens it', (tester) async {
      final lib = Library();
      final opened = <String>[];
      await pump(
        tester,
        lib,
        (s, w) => MediaListsChooser(
          state: s,
          person: kim,
          onOpenList: opened.add,
          onApply: w,
        ),
      );
      await _tap(tester, 'media-lists-new');
      await tester.enterText(
        find.byKey(const ValueKey('media-list-name')),
        'Lighthouse games',
      );
      await _choose(tester, 'media-list-kind', 'Series');
      await _tap(tester, 'media-list-save');
      final l = lib.state.lists.firstWhere((l) => l.name == 'Lighthouse games');
      expect(l.kind, 'Series');
      expect(opened, [l.id]);
    });
  });
}
