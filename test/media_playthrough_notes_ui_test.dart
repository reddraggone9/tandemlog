import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// Notes on a playthrough beside the game's (design/media.md §11 "Playthrough
// notes"), on invented data: from the In progress row to the run's section,
// the editor and earlier playthroughs. TANDEMLOG_UX_CAPTURES writes review
// captures (widget renders when run by flutter_tester).

const _wart =
    'Lantern moss: bring some back from the old mill. The miller trades a '
    'boat for six bundles, and the ferry only leaves at dawn.';
const _checklist =
    '**Achievements left**\n\n- [ ] Ring every bell\n- [ ] Cross the salt '
    'flats without a lamp\n- [x] Tame a heron';

class _Library {
  _Library() {
    game = ops.add(
      'Pebble Realm',
      auto: {
        'released': '2011-11-18',
        'platforms': ['PC'],
        'developers': ['Brightmoth Works'],
        'genres': ['Sandbox'],
      },
      source: 'igdb',
    );
    ops.apply((s) => finishChanges(s, game, person: kim, date: '2019-04-02'));
    earlier = ops.state.entries[game]!.playthroughs.single.id;
    ops.apply(
      (s) => startChanges(
        s,
        game,
        person: kim,
        who: [kim],
        started: '2026-06-01',
        platform: 'PC',
      ),
    );
    ops.apply(
      (s) => startChanges(
        s,
        game,
        person: kim,
        who: [kim, dana],
        started: '2026-10-04',
        platform: 'PC',
      ),
    );
    ops.setNotes(game, _checklist);
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          game,
          source: 'import',
          auto: {'lastPlayed': '2026-11-26', 'playMinutes': 5400},
        ),
      ],
    );
    final other = ops.add('Copper Isles', auto: {'released': '2024-02-01'});
    ops.apply(
      (s) => startChanges(s, other, person: kim, started: '2026-11-01'),
    );
    film = ops.add(
      'Paper Moons',
      type: 'Movie',
      auto: {'released': '1991-07-03'},
      source: 'tmdb',
    );
    ops.apply((s) => finishChanges(s, film, person: kim, date: '2026-03-01'));
  }
  final ops = MediaOps(today: '2026-12-10');
  late final String game, earlier, film;
  MediaState get state => ops.state;
  MediaEntry get entry => state.entries[game]!;
  MediaPlaythrough get together =>
      entry.playthroughs.firstWhere((p) => p.who.length == 2);
  MediaPlaythrough get solo =>
      entry.playthroughs.firstWhere((p) => p.active && p.who.length == 1);
}

class _App extends StatefulWidget {
  const _App(this.lib, this.entry);
  final _Library lib;

  /// The entry page of this entry, or In progress.
  final String? entry;
  @override
  State<_App> createState() => _AppState();
}

class _AppState extends State<_App> {
  final labels = <String>[];
  late String? _entry = widget.entry;
  String? _run;

  Future<void> _write(
    String label,
    List<MediaChange> Function(MediaState) plan,
  ) async {
    labels.add(label);
    setState(() => widget.lib.ops.apply(plan));
  }

  @override
  Widget build(BuildContext context) => _entry == null
      ? Scaffold(
          body: MediaPage(
            state: widget.lib.state,
            today: () => widget.lib.ops.today,
            person: kim,
            people: const {kim: 'Kim', dana: 'Dana'},
            userName: 'Kim',
            onApply: _write,
            onOpenEntry: (e, {playthrough}) => setState(() {
              _entry = e;
              _run = playthrough;
            }),
          ),
        )
      : MediaEntryPage(
          state: widget.lib.state,
          entryId: _entry!,
          playthroughId: _run,
          person: kim,
          people: const {kim: 'Kim', dana: 'Dana'},
          onApply: _write,
          onOpenList: (_, {runId}) {},
          onBack: () => setState(() => _entry = null),
          textEngine: mediaTestEngine,
        );
}

Future<_AppState> _pump(
  WidgetTester tester,
  _Library lib, {
  String? entry,
  double width = 390,
  double height = 844,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        theme: tandemlogTheme(uxBrightness),
        debugShowCheckedModeBanner: false,
        builder: uxBuilder,
        home: _App(lib, entry),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.state(find.byType(_App));
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// Scrolls the page (its rows are built as they come into view) to [f].
Future<void> _show(WidgetTester tester, Finder f, {bool up = false}) async {
  await tester.dragUntilVisible(
    f,
    _key('media-entry-body'),
    Offset(0, up ? 150 : -150),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() => registerMediaPlaythroughNotesUiTests();

void registerMediaPlaythroughNotesUiTests() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  testWidgets('a note on the run with Dana: added on the phone, seen on its '
      'row and in its section, not on the solo run', (tester) async {
    final lib = _Library();
    final app = await _pump(tester, lib);
    // Both runs show the game's checklist until one has notes of its own.
    expect(find.text('Game notes: Achievements left'), findsNWidgets(2));
    await _tap(tester, _key('media-row-${lib.game}'));
    await captureUx(tester, 'notes-1-empty');
    expect(find.text('Add playthrough notes'), findsNWidgets(2));
    expect(find.text('Notes'), findsNothing);
    await _show(tester, find.text('Game notes'));
    await _show(tester, _key('media-entry-run-note'), up: true);
    await _tap(tester, _key('media-entry-run-note'));
    // The editor says which run and which field.
    final dialog = find.byType(AlertDialog);
    expect(
      find.descendant(of: dialog, matching: find.text('Together with Dana')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Playthrough notes')),
      findsOneWidget,
    );
    await tester.enterText(_key('media-note-text'), _wart);
    await tester.pumpAndSettle();
    await captureUx(tester, 'notes-2-editor');
    await _tap(tester, _key('media-note-save'));
    expect(app.labels.last, 'Playthrough notes on Pebble Realm');
    expect((lib.together.notes, lib.solo.notes), (_wart, ''));
    expect(lib.entry.notesText, _checklist);
    await captureUx(tester, 'notes-3-run');
    // One left to add: the solo run's.
    expect(find.text('Add playthrough notes'), findsOneWidget);
    expect(find.text(_wart), findsOneWidget);

    app._entry = null;
    await _pump(tester, lib);
    await captureUx(tester, 'notes-4-rows');
    expect(find.textContaining('Lantern moss'), findsOneWidget);
    expect(find.text('Game notes: Achievements left'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'lantern moss');
    await tester.pumpAndSettle();
    expect(find.text('Pebble Realm'), findsWidgets);
    expect(find.text('Copper Isles'), findsNothing);
  });

  testWidgets('long notes fold, so Finish stays in reach', (tester) async {
    final lib = _Library();
    lib.ops.apply(
      (s) => MediaOps.runNotes(
        s,
        lib.game,
        lib.together.id,
        [
          _wart,
          for (var i = 1; i <= 9; i++)
            '- Build $i: a longer line about the '
                'harbor and what it still needs',
        ].join('\n'),
      ),
    );
    await _pump(tester, lib, entry: lib.game);
    await captureUx(tester, 'notes-5-long');
    final finish = _key('media-entry-finish');
    expect(find.text('More'), findsOneWidget);
    final folded = tester.getTopLeft(finish).dy;
    if (!uxVariant.contains('200')) expect(folded, lessThan(700));
    await _tap(tester, find.text('More'));
    expect(find.text('Less'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await _tap(tester, find.text('Less'));
    await _show(tester, find.text('More'), up: true);
  });

  testWidgets('the playthrough editor has the notes too: earlier and planned '
      'runs, one action with the other fields', (tester) async {
    final lib = _Library();
    final app = await _pump(tester, lib, entry: lib.game, height: 1900);
    await _tap(tester, _key('media-entry-earlier-${lib.earlier}'));
    final field = _key('media-pt-notes');
    await tester.ensureVisible(field);
    await tester.enterText(field, 'Stopped at the **salt flats**.');
    await tester.pumpAndSettle();
    await captureUx(tester, 'notes-6-playthrough-editor');
    await tester.ensureVisible(_key('media-pt-goal'));
    await tester.enterText(_key('media-pt-goal'), 'See the coast');
    final before = lib.ops.all.length;
    await _tap(tester, _key('media-pt-save'));
    expect(app.labels.last, 'Edit playthrough of Pebble Realm');
    expect(
      [for (final r in lib.ops.all.skip(before)) r.family],
      ['playthrough.edit', 'playthrough.notes'],
    );
    final run = lib.entry.playthroughs.firstWhere((p) => p.id == lib.earlier);
    expect(
      (run.goal, run.notes),
      ('See the coast', 'Stopped at the **salt flats**.'),
    );
    // Under its own line, formatted.
    expect(find.text('Stopped at the salt flats.'), findsOneWidget);
    await captureUx(tester, 'notes-7-page');

    // Only the notes changed: no other field is written.
    await _tap(tester, _key('media-entry-earlier-${lib.earlier}'));
    await tester.ensureVisible(field);
    await tester.enterText(field, 'Stopped at the ferry.');
    await tester.pumpAndSettle();
    await _tap(tester, _key('media-pt-save'));
    expect(lib.ops.all.last.family, 'playthrough.notes');
    expect(lib.ops.all.length, before + 3);
  });

  testWidgets('a plan shows its notes; a film says viewing and film', (
    tester,
  ) async {
    final lib = _Library();
    await _pump(tester, lib, entry: lib.film);
    expect(find.text('Film notes'), findsOneWidget);
    expect(find.text('Add film notes'), findsOneWidget);
    // Nothing is being watched: no row for a viewing.
    expect(find.text('Add viewing notes'), findsNothing);
    lib.ops.apply((s) => [planChange(s, lib.film, person: kim)]);
    final plan = lib.state.entries[lib.film]!.plannedOf(kim)!;
    lib.ops.apply(
      (s) => MediaOps.runNotes(s, lib.film, plan.id, 'With the subtitles.'),
    );
    await _pump(tester, lib);
    await _pump(tester, lib, entry: lib.film);
    expect(find.text('Viewing notes'), findsOneWidget);
    expect(find.text('With the subtitles.'), findsOneWidget);
    await captureUx(tester, 'notes-8-film-plan');
  });

  testWidgets('one run going, and the game notes editor', (tester) async {
    final lib = _Library();
    lib.ops.apply(
      (s) => finishChanges(
        s,
        lib.game,
        person: kim,
        date: '2026-11-30',
        playthroughId: lib.solo.id,
      ),
    );
    lib.ops.apply(
      (s) => MediaOps.runNotes(s, lib.game, lib.together.id, _wart),
    );
    await _pump(tester, lib, entry: lib.game);
    await captureUx(tester, 'notes-10-one-run');
    expect(find.text('Playing now'), findsOneWidget);
    await _show(tester, _key('media-entry-notes'));
    await tester.tap(find.text('Achievements left'));
    await tester.pumpAndSettle();
    await captureUx(tester, 'notes-11-game-editor');
    final dialog = find.byType(AlertDialog);
    expect(
      find.descendant(of: dialog, matching: find.text('Game notes')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Together with Dana')),
      findsNothing,
    );
  });

  testWidgets('wide window', (tester) async {
    final lib = _Library();
    lib.ops.apply(
      (s) => MediaOps.runNotes(s, lib.game, lib.together.id, _wart),
    );
    await _pump(tester, lib, entry: lib.game, width: 1100, height: 1000);
    await captureUx(tester, 'notes-9-wide');
    expect(find.text(_wart), findsOneWidget);
  });
}
