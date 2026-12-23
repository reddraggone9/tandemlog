import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_rows.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/media_ui_fixture.dart';
import 'support/ux_capture.dart';

// The Slot filter, a goal's own line and the only platform (design/media.md §8
// "Slot filter" and "The goal", §13 "The only platform"; requests 2026-12-23)
// on invented data. TANDEMLOG_UX_CAPTURES writes review captures (widget
// renders when run by flutter_tester).

const _ps3 = 'PlayStation 3', _pc = 'PC (Microsoft Windows)';
const _runGoal =
    'every medal in each game, in release order, the arcade one last';

/// Kim's desk slot is filled by Lantern Road; Tide Keepers, Copper Vale and
/// (not out yet) Starfall Tactics wait for it. Her series slot follows Orbit
/// Saga, and Attic has nothing.
class _Shelf {
  _Shelf() {
    final ids = f.ids;
    ops.apply(
      (s) => [
        slotChange(f.slot, {'name': 'Desk'}),
        slotChange(uid(0x701), {'name': 'Orbit Saga', 'list': f.series}),
        slotChange(attic, {
          'name': 'Attic',
          'person': kim,
          'position': 2,
          'candidates': 'tags',
        }),
        runChange(f.soloRun, values: {'goal': _runGoal}),
      ],
    );
    vale = ops.add(
      'Copper Vale',
      source: 'igdb',
      auto: {
        'released': '2007-09-12',
        'platforms': [_ps3],
        'gameType': 'main',
        'ids': {'igdb': '77'},
        'hltbMainMinutes': 420,
        'metacritic': 79,
        'cover': {'provider': 'igdb', 'id': 'c3'},
      },
    );
    ops.apply(
      (s) => [
        queueAddChange(s, kim, 'Solo', vale, kind: 'entry', household: _house),
      ],
    );
    ops.apply(
      (s) => moveQueueRowChanges(
        s,
        kim,
        'Solo',
        ids['Starfall Tactics']!,
        const MediaQueueTop(),
      ),
    );
    for (final (id, goal) in [
      (ids['Starfall Tactics']!, null),
      (ids['Tide Keepers']!, null),
      (vale, 'credits, then the ferry route nobody finishes'),
    ]) {
      ops.apply(
        (s) => [
          planChange(s, id, person: kim, goal: goal, slots: [f.slot]),
        ],
      );
    }
    ops.apply((s) => [MediaOps.notes(s, vale, 'The disc is in the blue box.')]);
  }
  static const _house = [kim, dana];
  final f = MediaUiFixture().build();
  final attic = uid(0x702);
  late final String vale;
  MediaOps get ops => f.ops;
}

class _App extends StatefulWidget {
  const _App(this.shelf, {this.person = kim, this.entry});
  final _Shelf shelf;
  final String person;
  final String? entry;
  @override
  State<_App> createState() => _AppState();
}

class _AppState extends State<_App> {
  final lists = <String>[];
  void refresh() => setState(() {});
  Future<void> _write(
    String label,
    List<MediaChange> Function(MediaState) plan,
  ) async => setState(() => widget.shelf.ops.apply(plan));

  @override
  Widget build(BuildContext context) => widget.entry == null
      ? Scaffold(
          body: MediaPage(
            state: widget.shelf.f.state,
            today: () => widget.shelf.ops.today,
            person: widget.person,
            people: const {kim: 'Kim', dana: 'Dana'},
            userName: widget.person == kim ? 'Kim' : 'Dana',
            catalog: FakeMediaCatalog(covers: true),
            onApply: _write,
            onOpenList: (list, {run}) => lists.add('$list@$run'),
          ),
        )
      : MediaEntryPage(
          state: widget.shelf.f.state,
          entryId: widget.entry!,
          person: kim,
          people: const {kim: 'Kim', dana: 'Dana'},
          onApply: _write,
          onOpenList: (_, {runId}) {},
        );
}

Future<_AppState> _pump(
  WidgetTester tester,
  _Shelf shelf, {
  String person = kim,
  String? entry,
  double width = 390,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        key: UniqueKey(),
        theme: tandemlogTheme(uxBrightness),
        debugShowCheckedModeBanner: false,
        builder: uxBuilder,
        home: _App(shelf, person: person, entry: entry),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pumpAndSettle();
  return tester.state<_AppState>(find.byType(_App));
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder at) async {
  await tester.ensureVisible(at);
  await tester.pumpAndSettle();
  await tester.tap(at);
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String key) async {
  await _tap(tester, _key('media-filter'));
  await _tap(tester, _key(key));
}

String _bar(WidgetTester tester) =>
    tester.widget<TextField>(_key('media-search')).decoration!.labelText!;

/// The titles of the rows shown, top first.
List<String> _rows(WidgetTester tester) {
  final rows = find.byType(MediaRow);
  final at = [
    for (var i = 0; i < rows.evaluate().length; i++)
      (tester.getTopLeft(rows.at(i)).dy, tester.widget<MediaRow>(rows.at(i))),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (_, r) in at) r.title];
}

void main() {
  registerMediaSlotFilterTests();
}

void registerMediaSlotFilterTests() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  test('slotRows: the same rows whether a game fills the slot or not; an open '
      'slot passes over what is not out', () {
    final shelf = _Shelf(), f = shelf.f;
    List<String> titles(MediaSlot s) => [
      for (final r in f.state.view(kim).slotRows(s)) r.next.title,
    ];
    MediaSlot slot(String id) => f.state.slots.singleWhere((s) => s.id == id);
    const waiting = ['Starfall Tactics', 'Copper Vale', 'Tide Keepers'];
    expect(titles(slot(f.slot)), waiting);
    expect(titles(slot(uid(0x701))), ['Orbit Saga 3']);
    expect(titles(slot(shelf.attic)), isEmpty);
    shelf.ops.apply(
      (s) => finishChanges(
        s,
        f.ids['Lantern Road']!,
        person: kim,
        date: '2026-12-10',
      ),
    );
    expect(titles(slot(f.slot)), waiting);
    final open = f.state
        .view(kim)
        .openSlots
        .singleWhere((o) => o.slot.id == f.slot);
    expect(open.candidate!.title, 'Copper Vale');
  });

  for (final width in [390.0, 900.0]) {
    final w = width.round();
    testWidgets('Filter → Slot: what is next in each, then only that slot '
        'in backlog order ($w)', (tester) async {
      final shelf = _Shelf(), f = shelf.f;
      await _pump(tester, shelf, width: width);
      // Only the Solo backlog has it.
      await _tap(tester, _key('media-filter'));
      expect(_key('media-filter-slot'), findsNothing);
      await tester.tap(_key('media-view-backlog-solo'));
      await tester.pumpAndSettle();
      expect(_bar(tester), 'Solo backlog');
      await captureUx(tester, 'slot-backlog-all-$w');
      final all = _rows(tester);
      await _tap(tester, _key('media-filter'));
      await tester.ensureVisible(_key('media-filter-slot'));
      await tester.pumpAndSettle();
      expect(find.text('Slot…'), findsOneWidget);
      await captureUx(tester, 'slot-menu-$w');
      await tester.tap(_key('media-filter-slot'));
      await tester.pumpAndSettle();
      expect(find.text('Next: Copper Vale'), findsOneWidget);
      expect(find.text('Next: Orbit Saga 3'), findsOneWidget);
      expect(find.text('Nothing planned'), findsOneWidget);
      await captureUx(tester, 'slot-dialog-$w');
      await tester.tap(_key('media-slot-filter-${f.slot}'));
      await tester.pumpAndSettle();
      expect(_bar(tester), 'Desk · Solo backlog');
      expect(_rows(tester), ['Copper Vale', 'Tide Keepers']);
      expect(find.byIcon(Icons.drag_indicator), findsNothing);
      await captureUx(tester, 'slot-filtered-$w');
      // Unreleased ones come back with Show unreleased.
      await _choose(tester, 'media-show-unreleased');
      expect(_rows(tester), [
        'Starfall Tactics',
        'Copper Vale',
        'Tide Keepers',
      ]);
      await _choose(tester, 'media-show-unreleased');
      // The menu says which; the × takes it off, a search first.
      await _tap(tester, _key('media-filter'));
      expect(find.text('Slot: Desk'), findsOneWidget);
      await tester.tapAt(const Offset(5, 895));
      await tester.pumpAndSettle();
      await tester.enterText(_key('media-search'), 'tide');
      await tester.pumpAndSettle();
      expect(_rows(tester), ['Tide Keepers']);
      await _tap(tester, _key('media-search-close'));
      expect(_rows(tester), ['Copper Vale', 'Tide Keepers']);
      await _tap(tester, _key('media-search-close'));
      expect(_bar(tester), 'Solo backlog');
      expect(_rows(tester), all);
      expect(_key('media-search-close'), findsNothing);
    });
  }

  testWidgets('a series slot, a slot with nothing; leaving the backlog takes '
      'the slot off', (tester) async {
    final shelf = _Shelf(), f = shelf.f;
    await _pump(tester, shelf);
    await _choose(tester, 'media-view-backlog-solo');
    await _choose(tester, 'media-filter-slot');
    await _tap(tester, _key('media-slot-filter-${uid(0x701)}'));
    expect(_rows(tester), ['Orbit Saga']);
    expect(find.text('2 of 5 · next: Orbit Saga 3'), findsOneWidget);
    await _choose(tester, 'media-filter-slot');
    await _tap(tester, _key('media-slot-filter-${shelf.attic}'));
    expect(_rows(tester), isEmpty);
    expect(find.text('Nothing planned for Attic'), findsOneWidget);
    await captureUx(tester, 'slot-empty');
    // Only something that isn't out yet.
    shelf.ops.apply(
      (s) => [
        planChange(
          s,
          f.ids['Starfall Tactics']!,
          person: kim,
          slots: [shelf.attic],
        ),
      ],
    );
    await _pump(tester, shelf);
    await _choose(tester, 'media-view-backlog-solo');
    await _choose(tester, 'media-filter-slot');
    expect(find.text('Nothing released'), findsOneWidget);
    // The arrow keys move, and only Enter picks.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(_key('media-slot-filter-dialog'), findsOneWidget);
    await _tap(tester, _key('media-slot-filter-${shelf.attic}'));
    expect(find.text('Nothing released for Attic'), findsOneWidget);
    // The chosen one again keeps it; Any takes it off.
    await _choose(tester, 'media-filter-slot');
    await _tap(tester, _key('media-slot-filter-${shelf.attic}'));
    expect(_bar(tester), 'Attic · Solo backlog');
    await _choose(tester, 'media-filter-slot');
    await _tap(tester, _key('media-slot-filter-any'));
    expect(_bar(tester), 'Solo backlog');
    await _choose(tester, 'media-filter-slot');
    await _tap(tester, _key('media-slot-filter-${f.slot}'));
    await _choose(tester, 'media-view-backlog-together');
    expect(_bar(tester), 'Together backlog');
    await _tap(tester, _key('media-filter'));
    expect(_key('media-filter-slot'), findsNothing);
    await tester.tap(_key('media-view-backlog-solo'));
    await tester.pumpAndSettle();
    expect(_bar(tester), 'Solo backlog');
    // Not for shows, and not for someone without slots.
    await _choose(tester, 'media-kind-shows');
    await _tap(tester, _key('media-filter'));
    expect(_key('media-filter-slot'), findsNothing);
    await _pump(tester, shelf, person: dana);
    await _choose(tester, 'media-view-backlog-solo');
    await _tap(tester, _key('media-filter'));
    expect(_key('media-filter-slot'), findsNothing);
  });

  testWidgets('from the game that fills the slot: its menu names the next one '
      'and leads there', (tester) async {
    final shelf = _Shelf(), f = shelf.f;
    final app = await _pump(tester, shelf);
    final row = _key('media-row-${f.ids['Lantern Road']}');
    await tester.longPress(row);
    await tester.pumpAndSettle();
    expect(find.text('Next in Desk'), findsOneWidget);
    expect(find.text('Copper Vale'), findsOneWidget);
    await captureUx(tester, 'slot-row-menu');
    await tester.tap(_key('media-menu-slot-${f.slot}'));
    await tester.pumpAndSettle();
    expect(_bar(tester), 'Desk · Solo backlog');
    expect(_rows(tester), ['Copper Vale', 'Tide Keepers']);
    // A series slot leads to its run's list.
    shelf.ops.apply(
      (s) => startChanges(
        s,
        f.ids['Orbit Saga 3']!,
        person: kim,
        started: '2026-12-10',
        slots: [uid(0x701)],
      ),
    );
    app.refresh();
    await tester.pumpAndSettle();
    await _choose(tester, 'media-view-inProgress');
    await tester.longPress(_key('media-row-${f.ids['Orbit Saga 3']}'));
    await tester.pumpAndSettle();
    expect(find.text('Next in Orbit Saga'), findsOneWidget);
    expect(find.text('Orbit: Echoes'), findsOneWidget);
    await tester.tap(_key('media-menu-slot-${uid(0x701)}'));
    await tester.pumpAndSettle();
    expect(app.lists, ['${f.series}@${f.soloRun}']);
    // A game in no slot has no such item.
    await tester.longPress(_key('media-row-${f.ids['Harvest Hollow']}'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Next in'), findsNothing);
  });

  testWidgets('a goal has a line of its own under the facts, notes under it', (
    tester,
  ) async {
    final shelf = _Shelf();
    shelf.ops.apply(
      (s) => [
        playthroughChange(s, shelf.f.ids['Lantern Road']!, {
          'id': s.entries[shelf.f.ids['Lantern Road']!]!.activeOf(kim)!.id,
          'goal': 'every lamp lit without using the boat even once',
        }),
      ],
    );
    await _pump(tester, shelf);
    await captureUx(tester, 'goal-in-progress');
    expect(
      find.text('played Dec 8 · Desk · HLTB 15½ h · MC 89'),
      findsOneWidget,
    );
    await _choose(tester, 'media-view-backlog-solo');
    final facts = find.text('2 of 5 · next: Orbit Saga 3');
    final goal = find.text('Goal: $_runGoal');
    expect(
      tester.getTopLeft(goal).dy,
      greaterThan(tester.getTopLeft(facts).dy),
    );
    expect(find.text('2007 · on PS3 · HLTB 7 h · MC 79'), findsOneWidget);
    final own = find.text(
      'Goal: credits, then the ferry route nobody finishes',
    );
    expect(
      tester.getTopLeft(find.text('The disc is in the blue box.')).dy,
      greaterThan(tester.getTopLeft(own).dy),
    );
  });

  testWidgets('the only platform: on the entry page, dimmed in the editor, and '
      'recorded by Start', (tester) async {
    final shelf = _Shelf();
    MediaEntry e() => shelf.f.state.entries[shelf.vale]!;
    await _pump(tester, shelf, entry: shelf.vale);
    expect(
      find.descendant(
        of: _key('media-entry-platform-next'),
        matching: find.text(_ps3),
      ),
      findsOneWidget,
    );
    await captureUx(tester, 'platform-entry');
    await _tap(tester, _key('media-entry-platform-next'));
    final field = _key('media-pt-platform');
    expect(
      find.descendant(of: field, matching: find.text(_ps3)),
      findsOneWidget,
    );
    expect(find.text('The only one it came out on'), findsOneWidget);
    await captureUx(tester, 'platform-editor');
    // Saving something else doesn't record it.
    await tester.enterText(_key('media-pt-goal'), 'credits');
    await _tap(tester, _key('media-pt-save'));
    expect(e().plannedOf(kim)!.goal, 'credits');
    expect(e().plannedOf(kim)!.platform, isNull);
    await _tap(tester, _key('media-entry-start-next'));
    final p = e().activeOf(kim)!;
    expect((p.platform, p.platformIgdb), (_ps3, '9'));
    expect(find.textContaining(' · PS3'), findsWidgets);
    // Choices stay choices.
    final both = shelf.ops.add(
      'Ash Line',
      source: 'igdb',
      auto: {
        'platforms': [_ps3, _pc],
        'gameType': 'main',
      },
    );
    shelf.ops.apply((s) => [planChange(s, both, person: kim)]);
    await _pump(tester, shelf, entry: both);
    expect(_key('media-entry-platform-next'), findsNothing);
    // A copy suggests one: a tap on its button picks it.
    shelf.ops.apply(
      (s) => [
        ownedChange(s, both, {
          'id': uid(0x990),
          'platform': _pc,
          'format': 'digital',
          'person': kim,
        }),
      ],
    );
    await _pump(tester, shelf, entry: both);
    expect(_key('media-entry-platform-next'), findsNothing);
    MediaPlaythrough plan() => shelf.f.state.entries[both]!.plannedOf(kim)!;
    await _tap(tester, _key('media-entry-edit-${plan().id}'));
    expect(find.text('Where you own it'), findsOneWidget);
    await captureUx(tester, 'platform-suggested');
    await _tap(tester, _key('media-platform-use'));
    expect(find.text('Where you own it'), findsNothing);
    await _tap(tester, _key('media-pt-save'));
    expect((plan().platform, plan().platformIgdb), (_pc, '6'));
  });
}
