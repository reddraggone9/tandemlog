import 'dart:async';
import 'dart:ui' show CheckedState, SemanticsRole;

import 'package:flutter/rendering.dart'
    show CustomSemanticsAction, SemanticsAction, SemanticsData;

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_catalog_access.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/ui/media_edit_dialogs.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_rows.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/presentation/list_reorder.dart';
import 'package:tandemlog/presentation/list_row_surface.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/media_ui_fixture.dart';
import 'support/ux_capture.dart';

// The r2 Media views (design/media.md §8) on invented data.

class _Host extends StatefulWidget {
  const _Host(this.fixture, {this.person = kim, this.catalog, this.opened});
  final MediaUiFixture fixture;
  final String person;
  final MediaCatalogAccess? catalog;
  final List<String>? opened;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final labels = <String>[];

  /// While set, a write waits for it (a slow save).
  Completer<void>? hold;
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    key: const ValueKey('ux-root'),
    child: MaterialApp(
      theme: tandemlogTheme(uxBrightness),
      debugShowCheckedModeBanner: false,
      builder: uxBuilder,
      home: Scaffold(
        body: MediaPage(
          state: widget.fixture.state,
          today: () => widget.fixture.ops.today,
          person: widget.person,
          people: const {kim: 'Kim', dana: 'Dana'},
          userName: widget.person == kim ? 'Kim' : 'Dana',
          catalog: widget.catalog,
          // Records `entry` or `entry@playthrough` (a row of one run).
          onOpenEntry: widget.opened == null
              ? null
              : (id, {playthrough}) => widget.opened!.add(
                  playthrough == null ? id : '$id@$playthrough',
                ),
          onApply: (label, plan) async {
            labels.add(label);
            await hold?.future;
            widget.fixture.ops.apply(plan);
            setState(() {});
          },
        ),
      ),
    ),
  );
}

Future<MediaPageState> _pump(
  WidgetTester tester,
  MediaUiFixture f, {
  String person = kim,
  MediaCatalogAccess? catalog,
  List<String>? opened,
}) async {
  tester.view.physicalSize = const Size(412, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _Host(f, person: person, catalog: catalog, opened: opened),
  );
  await tester.pumpAndSettle();
  return tester.state<MediaPageState>(find.byType(MediaPage));
}

List<String> _texts(WidgetTester tester) => [
  for (final t in tester.widgetList<Text>(find.byType(Text)))
    t.data ?? t.textSpan?.toPlainText() ?? '',
];

Future<void> _choose(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(const ValueKey('media-filter')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });
  test('a recent day keeps its day across New Year', () {
    // Yesterday, three weeks ago and last spring, seen on New Year's Day.
    expect(mediaShortDate('2026-12-31', '2027-01-01'), 'Dec 31');
    expect(mediaShortDate('2026-12-11', '2027-01-01'), 'Dec 11');
    expect(mediaShortDate('2026-03-05', '2027-01-01'), 'Mar 5');
    expect(mediaShortDate('2027-01-01', '2027-01-01'), 'Jan 1');
    // The evening before reads the same.
    expect(mediaShortDate('2026-12-31', '2026-12-31'), 'Dec 31');
    expect(mediaShortDate('2026-12-11', '2026-12-31'), 'Dec 11');
    // In February too, for the weeks before New Year.
    expect(mediaShortDate('2026-12-20', '2027-02-10'), 'Dec 20');
    expect(mediaShortDate('2027-01-20', '2027-02-10'), 'Jan 20');
    // Last year's day in a month that has come round again could be taken for
    // this year's, so the year stands there.
    expect(mediaShortDate('2026-01-20', '2027-01-01'), 'Jan 2026');
    expect(mediaShortDate('2026-02-28', '2027-02-10'), 'Feb 2026');
    expect(mediaShortDate('2026-03-01', '2027-02-10'), 'Mar 1');
    // Twelve months and more.
    expect(mediaShortDate('2026-01-01', '2027-01-01'), 'Jan 2026');
    expect(mediaShortDate('2025-12-31', '2027-01-01'), 'Dec 2025');
    // No day to show: the month of another year keeps its year.
    expect(mediaShortDate('2026-12', '2027-01-01'), 'Dec 2026');
    expect(mediaShortDate('2026', '2027-01-01'), '2026');
    // A release ahead, next year: the year, as before.
    expect(mediaShortDate('2027-01-15', '2026-12-31'), 'Jan 2027');
  });
  test('row text: dates, hours, lines with only existing values', () {
    expect(mediaShortDate('2026-06-13', '2026-12-10'), 'Jun 13');
    expect(mediaShortDate('2025-03-02', '2026-12-10'), 'Mar 2025');
    expect(mediaShortDate('2026-03', '2026-12-10'), 'Mar');
    expect(mediaShortDate('2019', '2026-12-10'), '2019');
    expect(mediaHours(570), '9½ h');
    expect(mediaHours(1500), '25 h');
    expect(mediaHours(20), '½ h');
    final f = MediaUiFixture().build();
    final s = f.state;
    final old = f.state
        .view(kim)
        .finished
        .firstWhere((r) => r.entry.title == 'Old Lighthouse');
    expect(
      mediaFinishedLine(old.playthrough, today: '2026-12-10', underYear: true),
      startsWith('Nov 8 · '),
    );
    expect(
      mediaFinishedLine(old.playthrough, today: '2026-12-10'),
      startsWith('Nov 2025 · '),
    );
    final realm = s.entries[f.ids['Realm Eternal']!]!;
    expect(
      mediaProgressLine(
        realm,
        realm.activeOf(kim)!,
        person: kim,
        today: s.today,
      ),
      'played Dec 7 · 576 h · Planner: 23 objectives open',
      reason: 'the played date leads: In progress is ordered by it',
    );
    final lantern = s.entries[f.ids['Lantern Road']!]!;
    expect(
      mediaProgressLine(
        lantern,
        lantern.activeOf(kim)!,
        person: kim,
        today: s.today,
        slotNames: ['Handheld'],
      ),
      'played Dec 8 · Handheld · HLTB 15½ h · MC 89',
    );
    // Long slot names (a Series slot names its list) come after the date,
    // so a phone-width row cuts them, not when it was played.
    expect(
      mediaProgressLine(
        lantern,
        lantern.activeOf(kim)!,
        person: kim,
        today: s.today,
        slotNames: ['Two-screen handheld', 'Series: The Long Saga Collection'],
      ),
      startsWith('played Dec 8 · Two-screen handheld · Series: '),
    );
    final run = s.run(f.soloRun)!;
    expect(
      mediaRunLine(s.runProgress(run)),
      '2 of 5 · next: Orbit Saga 3',
      reason: 'a goal has the line below (request 2026-12-23)',
    );
    expect(mediaGoalLine(run.goal), 'Goal: achievements');
    final together = s.run(f.togetherRun)!;
    expect(
      mediaRunLine(s.runProgress(together)),
      '0 of 5 · next: Orbit Saga',
      reason: 'solo finishes do not count for a Together run',
    );
  });

  testWidgets('In progress: company groups, objectives, open slot', (
    tester,
  ) async {
    final catalog = FakeMediaCatalog();
    await _pump(tester, MediaUiFixture().build(), catalog: catalog);
    expect(catalog.calls, ['shown']);
    final texts = _texts(tester);
    int at(String t) => texts.indexOf(t);
    expect(at('Solo'), greaterThanOrEqualTo(0));
    expect(at('Solo') < at('I play, Dana watches'), isTrue);
    expect(at('I play, Dana watches') < at('Together'), isTrue);
    // Most recent activity first within a group.
    expect(at('Lantern Road') < at('Harvest Hollow'), isTrue);
    expect(at('Glass Harbor') < at('Block Frontier'), isTrue);
    // An ongoing game with open objectives is here; one without is not.
    expect(at('Realm Eternal'), greaterThan(at('Solo')));
    expect(find.text('Pocket Garden'), findsNothing);
    expect(find.text('Upgrade the backpack, then the barn'), findsOneWidget);
    // The empty slot is the last row of Solo and suggests the run's Next.
    expect(
      at('Empty Series: Orbit Saga slot'),
      greaterThan(at('Harvest Hollow')),
    );
    expect(
      at('Empty Series: Orbit Saga slot'),
      lessThan(at('I play, Dana watches')),
    );
    expect(find.text('Empty Series: Orbit Saga slot'), findsOneWidget);
    expect(find.text('Next: Orbit Saga 3'), findsOneWidget);
    // The row isn't faded: its text stays readable and Start looks usable.
    final open = find.byKey(ValueKey('media-slot-${uid(0x701)}'));
    expect(
      tester
          .widgetList<Opacity>(
            find.descendant(of: open, matching: find.byType(Opacity)),
          )
          .every((o) => o.opacity == 1),
      isTrue,
    );
    // The bar holds no queue switch: Solo/Together is in the Filter menu.
    expect(find.byKey(const ValueKey('media-queue-switch')), findsNothing);
  });

  testWidgets('a game with a solo and a together run shows in both groups', (
    tester,
  ) async {
    final f = MediaUiFixture().build();
    final glass = f.ids['Glass Harbor']!;
    f.ops.apply(
      (s) => startChanges(s, glass, person: kim, started: '2026-12-09'),
    );
    final opened = <String>[];
    await _pump(tester, f, opened: opened);
    final texts = _texts(tester);
    final rows = [
      for (final (i, t) in texts.indexed)
        if (t == 'Glass Harbor') i,
    ];
    expect(rows, hasLength(2));
    // One under Solo, one under Together.
    expect(texts.indexOf('Solo') < rows.first, isTrue);
    expect(rows.first < texts.indexOf('I play, Dana watches'), isTrue);
    expect(texts.indexOf('Together') < rows.last, isTrue);
    // The rows tell the runs apart by their start.
    expect(texts[rows.first + 1], startsWith('since Dec 9 · '));
    expect(texts[rows.last + 1], startsWith('since Nov 1 · '));
    // Each row opens the entry page.
    final together = f.state.entries[glass]!.activesOf(kim).last;
    await tester.tap(find.byKey(ValueKey('media-row-$glass-${together.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('media-row-$glass')));
    await tester.pumpAndSettle();
    // Each opens at its own run (the page scrolls there).
    final solo = f.state.entries[glass]!.activesOf(kim).first;
    expect(opened, ['$glass@${together.id}', '$glass@${solo.id}']);

    // Dana sees only the together run.
    await _pump(tester, f, person: dana);
    expect(find.text('Glass Harbor'), findsOneWidget);
  });

  testWidgets('a Series slot names the series it follows', (tester) async {
    final f = MediaUiFixture().build();
    final seriesSlot = uid(0x701);
    // A second series the person follows, and a game in no series.
    final comet = f.ops.add('Comet Tales');
    final loose = f.ops.add('Loose Thread');
    f.ops.apply(
      (s) => [
        createListChange(id: uid(0x820), name: 'Comet', kind: 'Series'),
        listChange(
          uid(0x820),
          members: [
            {'entry': comet, 'in': true},
          ],
        ),
      ],
    );
    await _pump(tester, f);
    // The open line names the series of its suggestion.
    expect(find.text('Empty Series: Orbit Saga slot'), findsOneWidget);
    // Start from the open line: the row's tag names the series.
    await tester.tap(find.byKey(ValueKey('media-slot-start-$seriesSlot')));
    await tester.pumpAndSettle();
    expect(find.text('Empty Series: Orbit Saga slot'), findsNothing);
    // A second game in the same slot, from another series (two Series
    // games in progress at once).
    f.ops.apply(
      (s) => startChanges(
        s,
        comet,
        person: kim,
        started: '2026-12-01',
        slots: [seriesSlot],
      ),
    );
    await _pump(tester, f);
    final orbit3 = f.ids['Orbit Saga 3']!;
    String line2(String id) => [
      for (final t in tester.widgetList<Text>(
        find.descendant(
          of: find.byKey(ValueKey('media-row-$id')),
          matching: find.byType(Text),
        ),
      ))
        t.data ?? '',
    ].join('\n');
    expect(line2(orbit3), contains('Series: Orbit Saga'));
    expect(line2(comet), contains('Series: Comet'));
    // A game in no Series list keeps the plain slot name; so does a
    // tags slot.
    final v = f.state.view(kim);
    final slot = f.state.slots.firstWhere((s) => s.id == seriesSlot);
    final handheld = f.state.slots.firstWhere((s) => s.id == f.slot);
    expect(v.slotLabel(slot, entry: f.state.entries[loose]), 'Series');
    expect(v.slotLabel(handheld, entry: f.state.entries[orbit3]), 'Handheld');
    // In two Series lists, the one with a run in the Solo queue wins.
    f.ops.apply(
      (s) => [
        listChange(
          uid(0x820),
          members: [
            {'entry': orbit3, 'in': true},
          ],
        ),
      ],
    );
    expect(
      f.state.view(kim).slotLabel(slot, entry: f.state.entries[orbit3]),
      'Series: Orbit Saga',
    );
  });

  testWidgets('the second person sees their side', (tester) async {
    await _pump(tester, MediaUiFixture().build(), person: dana);
    final texts = _texts(tester);
    // Household order: Kim's games (Kim plays, I watch), Together, then
    // Dana's.
    expect(
      texts.indexOf('Kim plays, I watch'),
      lessThan(texts.indexOf('Together')),
    );
    expect(texts.indexOf('Together'), lessThan(texts.indexOf('Solo')));
    // With no household known the viewer counts as first.
    final v = MediaUiFixture().build().state.view(dana);
    expect(
      [for (final g in v.inProgressIn(const [])) g.company.name],
      ['solo', 'together', 'watching'],
    );
    expect(find.text('Moonlit Bakery'), findsOneWidget);
    expect(find.text('Lantern Road'), findsNothing);
    expect(find.textContaining('Handheld'), findsNothing);
  });

  testWidgets('Ongoing, Finished and the filter menu counts', (tester) async {
    await _pump(tester, MediaUiFixture().build());
    await tester.tap(find.byKey(const ValueKey('media-filter')));
    await tester.pumpAndSettle();
    final menu = _texts(tester);
    expect(
      menu,
      containsAllInOrder(['Solo backlog', '6', 'Together backlog', '3']),
    );
    expect(menu, containsAllInOrder(['Ongoing', '2']));
    await tester.tap(find.byKey(const ValueKey('media-view-ongoing')));
    await tester.pumpAndSettle();
    expect(find.text('Pocket Garden'), findsOneWidget);
    expect(find.text('Wander Pals'), findsOneWidget);
    expect(find.text('Realm Eternal'), findsNothing);

    await _choose(tester, 'media-view-finished');
    final texts = _texts(tester);
    expect(texts.indexOf('2026') < texts.indexOf('Silver Pocket'), isTrue);
    expect(
      texts.indexOf('Silver Pocket') < texts.indexOf('Night Market'),
      isTrue,
    );
    expect(texts.indexOf('2025'), greaterThan(texts.indexOf('Night Market')));
    expect(find.text('Oct 13 · 100% · Loved it'), findsOneWidget);
    expect(find.text('Dropped (1)'), findsOneWidget);
    expect(find.text('Long Winter'), findsNothing, reason: 'collapsed');
  });

  testWidgets('Slots: create, rename, change, delete from the Filter menu', (
    tester,
  ) async {
    final f = MediaUiFixture().build();
    await _pump(tester, f);
    List<MediaSlot> slots() => [
      for (final s in f.state.slots)
        if (s.person == kim) s,
    ];
    expect([for (final s in slots()) s.name], ['Handheld', 'Series']);
    await _choose(tester, 'media-slots');
    expect(find.byKey(const ValueKey('media-slots-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('media-slots-new')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('media-slot-name')),
      'Couch',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('media-slot-save')));
    await tester.pumpAndSettle();
    final couch = slots().singleWhere((s) => s.name == 'Couch');
    expect((couch.candidates, couch.position), ('tags', 2));
    // Rename and follow a series instead.
    await _choose(tester, 'media-slots');
    await tester.tap(find.byKey(ValueKey('media-slots-${couch.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('media-slot-name')),
      'Living room',
    );
    await tester.pump();
    // One-of radios (a dropdown cut the choice at 200%).
    await tester.tap(
      find.byKey(const ValueKey('media-slot-candidates-item-series')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('media-pick-${f.series}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-slot-save')));
    await tester.pumpAndSettle();
    final renamed = slots().singleWhere((s) => s.id == couch.id);
    expect(
      (renamed.name, renamed.candidates, renamed.list),
      ('Living room', 'series', f.series),
    );
    // An open slot's row long-presses to the same editor: Delete.
    await tester.longPress(find.byKey(ValueKey('media-slot-${couch.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-slot-delete')));
    await tester.pumpAndSettle();
    expect(slots().any((s) => s.id == couch.id), isFalse);
    expect(find.byKey(ValueKey('media-slot-${couch.id}')), findsNothing);
  });

  testWidgets('a slot named after its series takes the new one\'s name', (
    tester,
  ) async {
    for (final (name, after) in [
      ('Orbit Saga', 'Tide Runner'),
      ('Evenings', 'Evenings'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaSlotDialog(
            key: ValueKey(name),
            name: name,
            candidates: 'series',
            list: 'a',
            series: const [('a', 'Orbit Saga'), ('b', 'Tide Runner')],
          ),
        ),
      );
      await tester.tap(
        find.byKey(const ValueKey('media-slot-candidates-item-series-line')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-pick-b')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('media-slot-name')))
            .controller!
            .text,
        after,
      );
    }
  });

  testWidgets('Slots: a slot that follows one series (rc.11)', (tester) async {
    final f = MediaUiFixture().build();
    await _pump(tester, f);
    await _choose(tester, 'media-slots');
    await tester.tap(find.byKey(const ValueKey('media-slots-new')));
    await tester.pumpAndSettle();
    // Two kinds only, and the series one asks which at once; naming a slot
    // Series doesn't make it one.
    expect(find.byType(RadioListTile<String>), findsNWidgets(2));
    await tester.enterText(
      find.byKey(const ValueKey('media-slot-name')),
      'Series',
    );
    await tester.pump();
    expect(
      tester
          .widget<RadioGroup<String>>(find.byType(RadioGroup<String>))
          .groupValue,
      'tags',
    );
    await tester.enterText(find.byKey(const ValueKey('media-slot-name')), '');
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('media-slot-candidates-item-series')),
        matching: find.byType(Radio<String>),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('media-pick-dialog')), findsOneWidget);
    // Backing out of the picker leaves the choice open and Save off, even
    // with a name.
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('media-slot-name')),
      'Evenings',
    );
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('media-slot-save')))
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byKey(const ValueKey('media-slot-name')), '');
    await tester.pump();
    expect(find.text('Choose a series…'), findsOneWidget);
    final save = find.byKey(const ValueKey('media-slot-save'));
    expect(
      tester.widget<FilledButton>(save).onPressed,
      isNull,
      reason: 'Save waits for a series',
    );
    await captureUx(tester, 'rc11-slot-choose');
    final line = find.byKey(
      const ValueKey('media-slot-candidates-item-series-line'),
    );
    await tester.tap(line);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('media-pick-dialog')), findsOneWidget);
    // Accents don't matter either way round.
    await tester.enterText(
      find.byKey(const ValueKey('media-pick-search')),
      'örbît s',
    );
    await tester.pumpAndSettle();
    expect(find.text('No match'), findsNothing);
    await captureUx(tester, 'rc14-pick-series');
    await tester.tap(find.text('Orbit Saga').last);
    await tester.pumpAndSettle();
    // An empty name takes the series's name.
    expect(find.widgetWithText(TextField, 'Orbit Saga'), findsOneWidget);
    await captureUx(tester, 'rc11-slot-one-series');
    await tester.tap(save);
    await tester.pumpAndSettle();
    // Named after the series it follows, the row says it once.
    expect(find.textContaining('Orbit Saga: Orbit Saga'), findsNothing);
    final slot = f.state.slots.singleWhere((s) => s.name == 'Orbit Saga');
    final row = find.byKey(ValueKey('media-slot-${slot.id}'));
    // The page's list, not the search field's own Scrollable.
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: row, matching: find.text('Empty Orbit Saga slot')),
      findsOneWidget,
    );
    await captureUx(tester, 'rc11-slot-one-series-row');
    expect(slot.candidates, 'series');
    expect(
      slot.list,
      f.state.lists.singleWhere((l) => l.name == 'Orbit Saga').id,
    );
    // Editing shows the series it follows.
    await _choose(tester, 'media-slots');
    await tester.tap(find.byKey(ValueKey('media-slots-${slot.id}')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(
          const ValueKey('media-slot-candidates-item-series-line'),
        ),
        matching: find.text('Orbit Saga'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('nothing in progress solo: Solo shows with the empty slots, '
      'above Together; the other person sees only theirs', (tester) async {
    final f = MediaUiFixture().build();
    // Dana has a slot of her own and nothing else solo.
    final shelf = uid(0x702);
    f.ops.apply(
      (s) => [
        slotChange(shelf, {
          'name': 'Shelf',
          'person': dana,
          'position': 0,
          'candidates': 'tags',
        }),
        for (final t in ['Lantern Road', 'Harvest Hollow', 'Realm Eternal'])
          ...dropChanges(s, f.ids[t]!, person: kim, date: '2026-12-09'),
        ...dropChanges(
          s,
          f.ids['Moonlit Bakery']!,
          person: dana,
          date: '2026-12-09',
        ),
      ],
    );
    await _pump(tester, f);
    var texts = _texts(tester);
    int at(String t) => texts.indexOf(t);
    expect(at('Solo'), greaterThanOrEqualTo(0));
    expect(at('Solo') < at('Empty Handheld slot'), isTrue);
    expect(
      at('Empty Handheld slot') < at('Empty Series: Orbit Saga slot'),
      isTrue,
    );
    expect(
      at('Empty Series: Orbit Saga slot') < at('I play, Dana watches'),
      isTrue,
    );
    expect(at('Empty Shelf slot'), -1);
    // A slot with nothing to suggest has no second line or Start, and a tap
    // opens the slot.
    final handheld = find.byKey(ValueKey('media-slot-${f.slot}'));
    expect(
      find.descendant(of: handheld, matching: find.byType(Text)),
      findsOneWidget,
    );
    await tester.tap(handheld);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('media-slot-dialog')), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    // A search: no slots, no empty Solo heading.
    await tester.enterText(find.byType(TextField).first, 'glass');
    await tester.pumpAndSettle();
    texts = _texts(tester);
    expect(at('Solo'), -1);
    expect(find.textContaining(RegExp(r'^Empty .+ slot$')), findsNothing);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();

    await _pump(tester, f, person: dana);
    texts = _texts(tester);
    // Her Solo group keeps its place, after Together.
    expect(at('Together') < at('Solo'), isTrue);
    expect(at('Solo') + 1, at('Empty Shelf slot'));
    expect(find.textContaining(RegExp(r'^Empty .+ slot$')), findsOneWidget);
  });

  testWidgets('only a film in progress solo: the Games view says Solo above '
      'the empty slots', (tester) async {
    final f = MediaUiFixture().build();
    final film = f.ops.add('Tin Comet', type: 'Movie');
    f.ops.apply(
      (s) => [
        for (final t in ['Lantern Road', 'Harvest Hollow', 'Realm Eternal'])
          ...dropChanges(s, f.ids[t]!, person: kim, date: '2026-12-09'),
        ...startChanges(s, film, person: kim, started: '2026-12-09'),
      ],
    );
    await _pump(tester, f);
    final texts = _texts(tester);
    expect(texts, isNot(contains('Just me')));
    expect(texts.indexOf('Solo') + 1, texts.indexOf('Empty Handheld slot'));
  });

  testWidgets('an old series slot without a series still suggests, and its '
      'editor asks for one', (tester) async {
    final f = MediaUiFixture().build();
    await _pump(tester, f);
    final old = uid(0x701);
    MediaSlot slot() => f.state.slots.singleWhere((s) => s.id == old);
    expect((slot().candidates, slot().list), ('series', null));
    final row = find.byKey(ValueKey('media-slot-$old'));
    expect(
      find.descendant(of: row, matching: find.text('Next: Orbit Saga 3')),
      findsOneWidget,
    );
    await tester.longPress(row);
    await tester.pumpAndSettle();
    final line = find.byKey(
      const ValueKey('media-slot-candidates-item-series-line'),
    );
    final save = find.byKey(const ValueKey('media-slot-save'));
    expect(
      find.descendant(of: line, matching: find.text('Choose a series…')),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await captureUx(tester, 'open-slots-old-series');
    await tester.tap(line);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('media-pick-${f.series}')));
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    // The generic name gives way to the series's.
    expect((slot().name, slot().list), ('Orbit Saga', f.series));
    expect(find.text('Empty Orbit Saga slot'), findsOneWidget);

    // The list it follows is deleted: the slot stays, and asks again.
    f.ops.apply(
      (s) => [
        listChange(f.series, values: {'deleted': true}),
      ],
    );
    await _pump(tester, f);
    expect(find.text('Empty Orbit Saga slot'), findsOneWidget);
    await tester.longPress(row);
    await tester.pumpAndSettle();
    expect(find.text('Choose a series…'), findsOneWidget);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
  });

  testWidgets('Slots: drag a slot up, one action reorders them', (
    tester,
  ) async {
    final f = MediaUiFixture().build();
    await _pump(tester, f);
    await _choose(tester, 'media-slots');
    final series = f.state.slots.singleWhere((s) => s.name == 'Series');
    final handle = find.descendant(
      of: find.byKey(ValueKey('media-slots-${series.id}')),
      matching: find.byIcon(Icons.drag_indicator),
    );
    final g = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, -12));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(
      [
        for (final s in f.state.slots)
          if (s.person == kim) s.name,
      ],
      ['Series', 'Handheld'],
    );
  });

  testWidgets('Backlog: a run row long-presses to Edit run (goal)', (
    tester,
  ) async {
    final f = MediaUiFixture().build();
    await _pump(tester, f);
    await _choose(tester, 'media-view-backlog-solo');
    await tester.scrollUntilVisible(
      find.byKey(ValueKey('media-run-${f.soloRun}')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.longPress(find.byKey(ValueKey('media-run-${f.soloRun}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-menu-run')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('media-run-goal')),
      'every ending',
    );
    await tester.tap(find.byKey(const ValueKey('media-run-save')));
    await tester.pumpAndSettle();
    expect(f.state.run(f.soloRun)!.goal, 'every ending');
    expect(find.text('Goal: every ending'), findsOneWidget);
  });

  testWidgets('row menus open as a popover at the row, by long press, right '
      'click or keyboard (rc.8 item 16)', (tester) async {
    final f = MediaUiFixture().build();
    await _pump(tester, f);
    tester.view.physicalSize = const Size(412, 2000);
    await tester.pumpAndSettle();
    await _choose(tester, 'media-view-backlog-solo');
    final row = find.byKey(ValueKey('media-run-${f.soloRun}'));
    final at = tester.getCenter(row);
    await tester.longPress(row);
    await tester.pumpAndSettle();
    await captureUx(tester, 'rc8-row-menu');
    expect(find.byType(BottomSheet), findsNothing);
    final item = find.byKey(const ValueKey('media-menu-top'));
    expect(item, findsOneWidget);
    expect(
      (tester.getTopLeft(item).dy - at.dy).abs(),
      lessThan(200),
      reason: 'opens where the row was pressed, not at the window bottom',
    );
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.tapAt(at, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(item, findsOneWidget, reason: 'right click');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(item, findsNothing);
  });

  // Item 14 (request 2026-12-14): the backlog selects like Tasks and Food,
  // and dragging a selected row carries the selection, one Undo.
  group('Backlog selection and multi-row drag (rc.8 item 14)', () {
    List<String> solo(MediaUiFixture f) => [
      for (final r in f.state.view(kim).backlog('Solo'))
        r.entry?.title ?? r.run!.list.name,
    ];
    Finder rowOf(MediaUiFixture f, String title) =>
        find.byKey(ValueKey('media-row-${f.ids[title]}'));
    // Rows on screen (the view hides some kinds).
    List<String> shown(MediaUiFixture f) => [
      for (final t in solo(f))
        if (f.ids.containsKey(t) && rowOf(f, t).evaluate().isNotEmpty) t,
    ];
    Future<void> ctrlTap(WidgetTester tester, Finder row) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.tap(row);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    Future<_HostState> backlog(WidgetTester tester, MediaUiFixture f) async {
      final opened = <String>[];
      await _pump(tester, f, opened: opened);
      tester.view.physicalSize = const Size(412, 2000);
      await tester.pumpAndSettle();
      await _choose(tester, 'media-view-backlog-solo');
      return tester.state<_HostState>(find.byType(_Host));
    }

    // Flutter on Windows can believe the Windows key held after its release
    // (pointerSelectionGesture).
    testWidgets(
      'A Windows key whose release was lost: a click opens the row',
      variant: const TargetPlatformVariant({
        TargetPlatform.windows,
        TargetPlatform.linux,
      }),
      (tester) async {
        final f = MediaUiFixture().build();
        final opened = <String>[];
        await _pump(tester, f, opened: opened);
        tester.view.physicalSize = const Size(412, 2000);
        await tester.pumpAndSettle();
        await _choose(tester, 'media-view-backlog-solo');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
        addTearDown(() => tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft));
        await tester.tap(rowOf(f, shown(f).first));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('media-selection-bar')), findsNothing);
        expect(opened, hasLength(1));
      },
    );

    testWidgets('Ctrl-click selects instead of opening; Shift-click a range; '
        'Esc and Clear end it', (tester) async {
      final f = MediaUiFixture().build();
      final opened = <String>[];
      await _pump(tester, f, opened: opened);
      tester.view.physicalSize = const Size(412, 2000);
      await tester.pumpAndSettle();
      await _choose(tester, 'media-view-backlog-solo');
      final t = shown(f);
      expect(find.byKey(const ValueKey('media-selection-bar')), findsNothing);
      final before = {
        for (final x in t.take(3)) x: tester.getRect(rowOf(f, x)),
      };

      await ctrlTap(tester, rowOf(f, t[0]));
      expect(opened, isEmpty, reason: 'Ctrl-click selects, does not open');
      // Selecting moves nothing (rc.8 review): the bar takes the search
      // field's place, and unselected rows keep their handle's space.
      for (final x in t.take(3)) {
        expect(tester.getRect(rowOf(f, x)), before[x], reason: x);
      }
      expect(
        find.descendant(
          of: rowOf(f, t[1]),
          matching: find.byKey(const ValueKey('media-handle-space')),
        ),
        findsOneWidget,
      );
      expect(find.text('1 selected'), findsOneWidget);
      expect(
        find.descendant(
          of: rowOf(f, t[1]),
          matching: find.byIcon(Icons.drag_indicator),
        ),
        findsNothing,
        reason: 'while selecting only selected rows drag, as in Tasks',
      );

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.tap(rowOf(f, t[2]));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.text('3 selected'), findsOneWidget);

      // A plain tap while selecting toggles, as in Tasks.
      await tester.tap(rowOf(f, t[1]));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);
      await captureUx(tester, 'rc8-backlog-selected');
      expect(opened, isEmpty);

      await tester.tap(find.byKey(const ValueKey('media-clear-selection')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('media-selection-bar')), findsNothing);

      await tester.tap(rowOf(f, t[0]));
      await tester.pumpAndSettle();
      expect(opened, [f.ids[t[0]]], reason: 'a plain tap opens again');
    });

    testWidgets('the row menu has Select (touch)', (tester) async {
      final f = MediaUiFixture().build();
      await backlog(tester, f);
      final t = shown(f);
      await tester.longPress(rowOf(f, t[1]));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-menu-select')));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      await tester.longPress(rowOf(f, t[1]));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('media-menu-select')),
        findsNothing,
        reason: 'already selecting',
      );
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    });

    testWidgets('dragging a selected row carries the selection: one action, '
        'one Undo, lands together, no snap back', (tester) async {
      final f = MediaUiFixture().build();
      final host = await backlog(tester, f);
      final before = solo(f);
      final t = shown(f);
      // Select rows 0 and 2, drag row 2 below row 4.
      await ctrlTap(tester, rowOf(f, t[0]));
      await ctrlTap(tester, rowOf(f, t[2]));
      expect(find.text('2 selected'), findsOneWidget);
      host.hold = Completer<void>();
      final handle = find.descendant(
        of: rowOf(f, t[2]),
        matching: find.byIcon(Icons.drag_indicator),
      );
      final target = tester.getBottomLeft(rowOf(f, t[4])).dy;
      final start = tester.getCenter(handle);
      final g = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.byKey(const ValueKey('reorder-count')),
        findsNothing,
        reason: 'not lifted yet',
      );
      final steps = 12, dy = (target - start.dy - 4) / steps;
      for (var i = 0; i < steps; i++) {
        await g.moveBy(Offset(0, dy));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(
        find.byKey(const ValueKey('reorder-count')),
        findsOneWidget,
        reason: 'the lifted row says 2 are moving',
      );
      // Let the gap animation settle (250 ms) with the pointer still down:
      // the capture shows where the rows will land (rc.8 review).
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 16));
      await captureUx(tester, 'rc8-backlog-drag-two');
      await tester.pump(reorderDuration);
      await g.up();
      double y(String title) => tester.getTopLeft(rowOf(f, title)).dy;
      // While the save is still running the rows already sit in the new
      // order, every frame (no snap back).
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        // The carried row is folded away or already in its new place;
        // the dragged row never goes back above the row it was dropped
        // below.
        // (A folded row has no height, so the finder counts it offstage.)
        final carried = find.byKey(
          ValueKey('media-row-${f.ids[t[0]]}'),
          skipOffstage: false,
        );
        final fold = find.ancestor(
          of: carried,
          matching: find.byType(ReorderFold, skipOffstage: false),
        );
        expect(
          tester.getSize(fold.first).height < 1 ||
              tester.getTopLeft(carried).dy > y(t[4]),
          isTrue,
          reason: 'frame $i: carried row seen at its old place',
        );
        expect(y(t[2]), greaterThan(y(t[4])), reason: 'frame $i');
      }
      host.hold!.complete();
      await tester.pumpAndSettle();
      expect(host.labels, ['Move 2 rows'], reason: 'one action: one Undo');
      final after = solo(f);
      final i = after.indexOf(t[0]);
      expect(after[i + 1], t[2], reason: 'they land together, in order');
      expect(after.indexOf(t[4]), lessThan(i));
      expect(
        [
          for (final x in after)
            if (x != t[0] && x != t[2]) x,
        ],
        [
          for (final x in before)
            if (x != t[0] && x != t[2]) x,
        ],
        reason: 'the other rows keep their order',
      );
      expect(
        tester.getTopLeft(rowOf(f, t[2])).dy,
        greaterThan(tester.getTopLeft(rowOf(f, t[0])).dy),
      );
    });
  });

  testWidgets('Backlog: Remove from the queue (an entry, a run)', (
    tester,
  ) async {
    final f = MediaUiFixture().build();
    await _pump(tester, f);
    await _choose(tester, 'media-view-backlog-solo');
    await tester.longPress(find.text('Paper Moon Rising'));
    await tester.pumpAndSettle();
    expect(find.text('Remove from Solo'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('media-menu-remove')));
    await tester.pumpAndSettle();
    expect(find.text('Paper Moon Rising'), findsNothing);
    expect(
      f.state.queue(kim, 'Solo')!.positionOf(f.ids['Paper Moon Rising']!),
      isNull,
    );
    // The entry stays; only its row goes.
    expect(f.state.entries[f.ids['Paper Moon Rising']!]!.deleted, isFalse);
    // A run's row: the run ends with it (one action).
    await tester.scrollUntilVisible(
      find.text('2 of 5 · next: Orbit Saga 3'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.longPress(find.text('2 of 5 · next: Orbit Saga 3'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-menu-remove')));
    await tester.pumpAndSettle();
    expect(f.state.run(f.soloRun), isNull);
    expect(f.state.run(f.togetherRun), isNotNull);
    expect(find.text('2 of 5 · next: Orbit Saga 3'), findsNothing);
  });

  // The Add button is one node: its name, tap and the labelled long press
  // (the other queue) together, at phone and wide widths
  // (q:a11y:media-semantics-label-action-split).
  testWidgets('Add is one labelled node with both actions', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, MediaUiFixture().build());
    for (final (width, label) in [(412.0, 'Add to Solo'), (1000.0, 'Add')]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpAndSettle();
      final d = tester
          .getSemantics(find.byKey(const ValueKey('media-add')))
          .getSemanticsData();
      expect(d.label, label, reason: '$width');
      expect(d.hasAction(SemanticsAction.tap), isTrue);
      expect(d.hasAction(SemanticsAction.longPress), isTrue);
      expect(_longPressHint(d), 'Add to Together');
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }
    handle.dispose();
  });

  testWidgets('every view in the menu has its count (rc.8 item 12)', (
    tester,
  ) async {
    await _pump(tester, MediaUiFixture().build());
    await tester.tap(find.byKey(const ValueKey('media-filter')));
    await tester.pumpAndSettle();
    await captureUx(tester, 'rc8-view-menu');
    String? count(String key) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data)
        .where((d) => d != null && RegExp(r'^[0-9]+$').hasMatch(d))
        .firstOrNull;
    expect(count('media-view-inProgress'), isNotNull);
    expect(count('media-view-finished'), isNotNull);
    expect(count('media-view-backlog-solo'), isNotNull);
  });

  testWidgets('filter menu: radio marks for one-of groups, boxes for filters', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, MediaUiFixture().build());
    await _choose(tester, 'media-view-backlog-solo');
    await _choose(tester, 'media-filter-notOwned');
    await tester.tap(find.byKey(const ValueKey('media-filter')));
    await tester.pumpAndSettle();
    IconData mark(String key) => tester
        .widget<Icon>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(Icon),
          ),
        )
        .icon!;
    // One-of groups (view, kind): a filled radio for the choice, empty for
    // the rest; filters stack: a ticked box per filter that is on.
    expect(mark('media-view-inProgress'), Icons.radio_button_unchecked);
    expect(mark('media-view-backlog-solo'), Icons.radio_button_checked);
    expect(mark('media-view-backlog-together'), Icons.radio_button_unchecked);
    expect(mark('media-kind-games'), Icons.radio_button_checked);
    expect(mark('media-kind-shows'), Icons.radio_button_unchecked);
    expect(mark('media-filter-notOwned'), Icons.check_box);
    expect(mark('media-filter-saved'), Icons.check_box_outline_blank);

    SemanticsData data(String key) =>
        tester.getSemantics(find.byKey(ValueKey(key))).getSemanticsData();
    final view = data('media-view-backlog-solo');
    expect(view.role, SemanticsRole.menuItemRadio);
    expect(view.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
    expect(view.flagsCollection.isChecked, CheckedState.isTrue);
    final queue = data('media-view-backlog-together');
    expect(queue.role, SemanticsRole.menuItemRadio);
    expect(queue.flagsCollection.isChecked, CheckedState.isFalse);
    final filter = data('media-filter-notOwned');
    expect(filter.role, SemanticsRole.menuItemCheckbox);
    expect(filter.flagsCollection.isInMutuallyExclusiveGroup, isFalse);
    expect(filter.flagsCollection.isChecked, CheckedState.isTrue);
    expect(
      data('media-filter-saved').flagsCollection.isChecked,
      CheckedState.isFalse,
    );

    // Choosing a queue opens Backlog on it; the field names the view.
    await tester.tap(find.byKey(const ValueKey('media-view-backlog-together')));
    await tester.pumpAndSettle();
    final page = tester.state<MediaPageState>(find.byType(MediaPage));
    expect((page.view, page.queue), (MediaView.backlog, 'Together'));
    expect(find.text('Together backlog'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('filter menu follows the kind and leaves out empty filters '
      '(rc.6)', (tester) async {
    await _pump(tester, MediaUiFixture().build());
    Future<Set<String>> offered() async {
      await tester.tap(find.byKey(const ValueKey('media-filter')));
      await tester.pumpAndSettle();
      final keys = {
        for (final e
            in find
                .byWidgetPredicate(
                  (w) =>
                      w.key is ValueKey<String> &&
                      ((w.key! as ValueKey<String>).value.startsWith(
                            'media-filter-',
                          ) ||
                          (w.key! as ValueKey<String>).value.startsWith(
                            'media-view-',
                          )),
                )
                .evaluate())
          (e.widget.key! as ValueKey<String>).value,
      };
      return keys;
    }

    Future<void> close() async {
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
    }

    final page = tester.state<MediaPageState>(find.byType(MediaPage));
    // Solo backlog, games: Saved for watching has a row, so it shows.
    await _choose(tester, 'media-view-backlog-solo');
    var keys = await offered();
    expect(keys, contains('media-filter-saved'));
    await close();
    // Every filter shown has something to keep, or is checked.
    for (final k in keys.where((k) => k.startsWith('media-filter-'))) {
      final row = find.byKey(ValueKey(k));
      await tester.tap(find.byKey(const ValueKey('media-filter')));
      await tester.pumpAndSettle();
      final count = find
          .descendant(of: row, matching: find.byType(Text))
          .evaluate()
          .map((e) => (e.widget as Text).data)
          .last;
      expect(count, isNot('0'), reason: k);
      await close();
    }
    // Shows & movies: Not owned and Saved for watching are games'.
    await _choose(tester, 'media-kind-shows');
    expect(page.games, isFalse);
    keys = await offered();
    expect(keys, isNot(contains('media-filter-saved')));
    expect(keys, isNot(contains('media-filter-notOwned')));
    // The backlogs and In progress, Finished stay; a counted view with no
    // rows of this kind is left out unless it is the current one.
    expect(
      keys,
      containsAll([
        'media-view-inProgress',
        'media-view-backlog-solo',
        'media-view-backlog-together',
        'media-view-finished',
      ]),
    );
    final v = page.widget.state.view(kim);
    final showsOwned = v.ownedNotPlanned
        .where(
          (e) => const {'Show', 'Season', 'Movie', 'Episode'}.contains(e.type),
        )
        .length;
    expect(keys.contains('media-view-ownedNotPlanned'), showsOwned > 0);
    await close();
  });

  testWidgets('Backlog: queues, runs, saved filter, move, other queue', (
    tester,
  ) async {
    final f = MediaUiFixture().build();
    final page = await _pump(tester, f);
    await _choose(tester, 'media-view-backlog-solo');
    expect(page.queue, 'Solo');
    final texts = _texts(tester);
    expect(
      texts,
      containsAllInOrder([
        'Long Winter',
        'Tide Keepers',
        'Paper Moon Rising',
        'Orbit Saga',
        '2 of 5 · next: Orbit Saga 3',
        'Goal: achievements',
      ]),
    );
    expect(find.text('Harbor Lights'), findsNothing, reason: 'Games only');

    await _choose(tester, 'media-filter-saved');
    expect(find.text('Tide Keepers'), findsOneWidget);
    expect(find.text('Dust Atlas'), findsNothing);
    await _choose(tester, 'media-filter-saved');

    // Long-press → Move to bottom.
    await tester.longPress(find.text('Tide Keepers'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-menu-bottom')));
    await tester.pumpAndSettle();
    final solo = f.state.view(kim).backlog('Solo');
    expect(solo.last.entry?.title, 'Tide Keepers');

    // Move after… picks the row to follow.
    await tester.scrollUntilVisible(
      find.text('Dust Atlas'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.longPress(find.text('Dust Atlas'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-menu-after')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('media-after-${f.ids['Paper Moon Rising']}')),
    );
    await tester.pumpAndSettle();
    final titles = [
      for (final r in f.state.view(kim).backlog('Solo'))
        r.entry?.title ?? r.run!.list.name,
    ];
    expect(titles.take(5), [
      'Harbor Lights',
      'Long Winter',
      'Paper Moon Rising',
      'Dust Atlas',
      'Starfall Tactics',
    ]);

    // Together queue through the Filter menu.
    await _choose(tester, 'media-view-backlog-together');
    expect(page.queue, 'Together');
    expect(find.text('Twin Lanterns'), findsOneWidget);
    expect(find.text('0 of 5 · next: Orbit Saga'), findsOneWidget);

    // Move a row to the other queue.
    await tester.longPress(find.text('Cardboard Kart'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-menu-other')));
    await tester.pumpAndSettle();
    expect(
      f.state.view(kim).backlog('Solo').first.entry?.title,
      'Cardboard Kart',
    );
  });

  // Long-press menus have a keyboard path, the Task rows' keys: Context Menu
  // and Shift+F10 on the focused row (q:a11y:media-row-menus-keyboard-
  // unreachable).
  testWidgets('row menus open with Context Menu and Shift+F10', (tester) async {
    final f = MediaUiFixture().build();
    await _pump(tester, f);
    Future<void> focusRow(String title) async {
      final body = find.descendant(
        of: find.ancestor(
          of: find.text(title),
          matching: find.byType(ListRowBodyInkWell),
        ),
        matching: find.byType(ConstrainedBox),
      );
      Focus.of(tester.element(body.first)).requestFocus();
      await tester.pumpAndSettle();
    }

    Future<void> shiftF10() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
    }

    Future<void> close() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
    }

    // In progress: Played today / Open.
    await focusRow('Realm Eternal');
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('media-menu-played')), findsOneWidget);
    await close();
    await focusRow('Realm Eternal');
    await shiftF10();
    expect(find.byKey(const ValueKey('media-menu-played')), findsOneWidget);
    await close();
    // F10 alone is not the menu key.
    await focusRow('Realm Eternal');
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);

    // Backlog: the move menu, from the keyboard too.
    await _choose(tester, 'media-view-backlog-solo');
    await focusRow('Tide Keepers');
    await shiftF10();
    await tester.tap(find.byKey(const ValueKey('media-menu-bottom')));
    await tester.pumpAndSettle();
    expect(f.state.view(kim).backlog('Solo').last.entry?.title, 'Tide Keepers');
  });

  testWidgets('Add: own matches, catalogue results, as typed, top of queue', (
    tester,
  ) async {
    final f = MediaUiFixture().build();
    final picked = <String>[];
    final catalog = FakeMediaCatalog(
      results: [
        MediaAddCandidate(
          title: 'Orbit Saga Remastered',
          year: 2026,
          typeLabel: 'Remaster',
          platforms: const ['PC', 'Switch'],
          catalogId: '9001',
          build: (state, today) {
            picked.add('9001');
            final id = mediaCatalogEntryId('igdb', '9001');
            return (
              id: id,
              changes: [addEntryChange(id: id, title: 'Orbit Saga Remastered')],
            );
          },
        ),
      ],
    );
    final page = await _pump(tester, f, catalog: catalog);
    await tester.tap(find.byKey(const ValueKey('media-add')));
    await tester.pumpAndSettle();
    expect(page.adding, isTrue);
    await tester.enterText(find.byKey(const ValueKey('media-search')), 'orbit');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.textContaining('In your media'), findsOneWidget);
    expect(find.text('Add to Solo from IGDB'), findsOneWidget);
    expect(find.text('2026 · Remaster · PC · Switch'), findsOneWidget);
    expect(find.text('Add “orbit” as typed'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('media-result-0')),
        matching: find.widgetWithText(OutlinedButton, 'Add'),
      ),
    );
    await tester.pumpAndSettle();
    expect(picked, ['9001']);
    expect(page.adding, isFalse);
    expect(page.view, MediaView.backlog);
    expect(
      f.state.view(kim).backlog('Solo').first.entry?.title,
      'Orbit Saga Remastered',
    );

    // Long-press Add → the other queue; Add as typed.
    await tester.longPress(find.byKey(const ValueKey('media-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-add-other')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('media-search')),
      'Kite Runners',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-add-typed')));
    await tester.pumpAndSettle();
    expect(page.queue, 'Together');
    expect(
      f.state.view(kim).backlog('Together').first.entry?.title,
      'Kite Runners',
    );
  });

  // media.md §8 (rc.6): "A checked filter that isn't offered stays checked
  // for where it is, neither shown nor applied."
  for (final (name, filter) in [
    ('Saved for watching', 'media-filter-saved'),
    ('Not owned', 'media-filter-notOwned'),
  ]) {
    testWidgets('a games-only filter ($name) is not applied to Shows', (
      tester,
    ) async {
      final f = MediaUiFixture()..build();
      final page = await _pump(tester, f);
      await _choose(tester, 'media-view-backlog-solo');
      await _choose(tester, 'media-kind-shows');
      final before = find.text('Harbor Lights').evaluate().length;
      final handles = find.byIcon(Icons.drag_indicator).evaluate().length;
      expect(before, 1);
      expect(handles, greaterThan(0));
      await _choose(tester, 'media-kind-games');
      await _choose(tester, filter);
      await _choose(tester, 'media-kind-shows');
      expect(page.filters, isNotEmpty, reason: 'kept for Games');
      expect(find.text('Harbor Lights'), findsOneWidget);
      expect(
        find.byIcon(Icons.drag_indicator).evaluate().length,
        handles,
        reason: 'no filter applies, so rows can be dragged',
      );
    });
  }

  // media.md §3/§12: a done game's queue row stays hidden, so every Add of
  // one plans the replay (as the entry page and `media queue add` do).
  group('Add on a finished game shows its row (it counts from today)', () {
    testWidgets('from "In your media"', (tester) async {
      final f = MediaUiFixture()..build();
      final id = f.ops.add('Quiet Harbor Finale');
      f.ops.apply((s) => finishChanges(s, id, person: kim, date: '2026-05-02'));
      await _pump(tester, f);
      await tester.tap(find.byKey(const ValueKey('media-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('media-search')),
        'Quiet Harbor',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('media-own-add-$id')));
      await tester.pumpAndSettle();
      expect(f.state.entries[id]!.plannedOf(kim), isNull);
      expect(
        f.state.view(kim).backlog('Solo').map((r) => r.entry?.id),
        contains(id),
      );
    });

    testWidgets('from a catalogue result naming an entry already there', (
      tester,
    ) async {
      final f = MediaUiFixture()..build();
      final id = mediaCatalogEntryId('igdb', '9002');
      f.ops.apply(
        (s) => [addEntryChange(id: id, title: 'Quiet Harbor Finale')],
      );
      f.ops.apply((s) => finishChanges(s, id, person: kim, date: '2026-05-02'));
      final catalog = FakeMediaCatalog(
        results: [
          MediaAddCandidate(
            title: 'Quiet Harbor Finale',
            catalogId: '9002',
            build: (state, today) => (id: id, changes: const []),
          ),
        ],
      );
      await _pump(tester, f, catalog: catalog);
      await tester.tap(find.byKey(const ValueKey('media-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('media-search')),
        'Harbor Finale',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      final result = find.descendant(
        of: find.byKey(const ValueKey('media-result-0')),
        matching: find.widgetWithText(OutlinedButton, 'Add'),
      );
      if (result.evaluate().isEmpty) {
        // Already in your media: the own row's Add is the path.
        await tester.tap(find.byKey(ValueKey('media-own-add-$id')));
      } else {
        await tester.tap(result);
      }
      await tester.pumpAndSettle();
      expect(f.state.entries[id]!.plannedOf(kim), isNull);
      expect(
        f.state.view(kim).backlog('Solo').map((r) => r.entry?.id),
        contains(id),
      );
    });
  });

  testWidgets('taps open the entry through the host hook', (tester) async {
    final f = MediaUiFixture().build();
    final opened = <String>[];
    await _pump(tester, f, opened: opened);
    await tester.tap(find.text('Glass Harbor'));
    await tester.pumpAndSettle();
    // An In progress row opens at its run.
    expect(opened, [
      '${f.ids['Glass Harbor']}@'
          '${f.state.entries[f.ids['Glass Harbor']]!.activeOf(kim)!.id}',
    ]);
    // Long-press: Played today.
    await tester.longPress(find.text('Harvest Hollow'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-menu-played')));
    await tester.pumpAndSettle();
    final played = f.state.entries[f.ids['Harvest Hollow']]!;
    expect(played.lastPlayedOf(kim)?.date, f.ops.today);
    expect(played.lastPlayedOf(dana)?.date, isNot(f.ops.today));
  });

  testWidgets('Together shows the one shared queue to whoever views it', (
    tester,
  ) async {
    final f = MediaUiFixture().build();
    List<String> together(String p) => [
      for (final r in f.state.view(p).backlog('Together'))
        r.entry?.title ?? r.run!.list.name,
    ];
    expect(together(dana), together(kim));
    expect(together(dana), isNotEmpty);
    final page = await _pump(tester, f, person: dana);
    await _choose(tester, 'media-view-backlog-together');
    expect(page.queue, 'Together');
    // Kim's rows, in the shared order, on Dana's device.
    final texts = _texts(tester);
    final shown = [
      for (final t in together(kim))
        if (texts.contains(t)) t,
    ];
    expect(shown, isNotEmpty);
    expect([
      for (final t in shown) texts.indexOf(t),
    ], orderedEquals([for (final t in shown) texts.indexOf(t)]..sort()));
    expect(find.text('Twin Lanterns'), findsOneWidget);

    // Dana moves Twin Lanterns to the bottom; Kim's order follows.
    await tester.longPress(find.text('Twin Lanterns'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-menu-bottom')));
    await tester.pumpAndSettle();
    expect(together(kim).last, 'Twin Lanterns');
    expect(together(dana), together(kim));
  });

  testWidgets('In progress says how many episodes of a show are watched', (
    tester,
  ) async {
    final f = MediaUiFixture().build();
    final show = f.ops.add('Kelp Street', type: 'Show', auto: {'episodes': 12});
    f.ops.apply(
      (s) => watchChanges(
        s,
        show,
        person: kim,
        episodes: [for (var n = 1; n <= 5; n++) 's1e$n'],
        day: '2026-12-09',
      ),
    );
    await _pump(tester, f);
    await _choose(tester, 'media-kind-shows');
    expect(
      _texts(tester).where((t) => t.startsWith('5 of 12 · watched Dec 9')),
      hasLength(1),
    );
  });

  testWidgets('a backlog leaves out what is not out yet until asked; one with '
      'no date stays', (tester) async {
    final f = MediaUiFixture().build();
    final soon = f.ops.add('Moonward Harbor', auto: {'released': '2999-03-01'});
    final undated = f.ops.add('Paper Kites');
    final later = f.ops.add('Kiln Saga 2', auto: {'released': '2999'});
    final list = uid(0x900), run = uid(0x901);
    f.ops.apply(
      (s) => [
        createListChange(id: list, name: 'Kiln Saga', kind: 'Series'),
        listChange(
          list,
          members: [
            {'entry': later, 'in': true},
          ],
        ),
      ],
    );
    f.ops.apply(
      (s) => createRunChanges(
        s,
        id: run,
        list: list,
        person: kim,
        queue: 'Solo',
        household: [kim, dana],
      ),
    );
    for (final e in [undated, soon]) {
      f.ops.apply((s) => [queueAddChange(s, kim, 'Solo', e, kind: 'entry')]);
    }
    final page = await _pump(tester, f);
    await _choose(tester, 'media-view-backlog-solo');
    expect(find.text('Paper Kites'), findsOneWidget);
    expect(find.text('Moonward Harbor'), findsNothing);
    expect(find.byKey(ValueKey('media-run-$run')), findsNothing);
    expect(find.byIcon(Icons.drag_indicator), findsWidgets);
    // A search is for a title one knows: it finds it.
    await tester.enterText(
      find.byKey(const ValueKey('media-search')),
      'moonward',
    );
    await tester.pumpAndSettle();
    expect(find.text('Moonward Harbor'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('media-search-close')));
    await tester.pumpAndSettle();
    expect(find.text('Moonward Harbor'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('media-filter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('media-filter-unreleased')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('media-show-unreleased')));
    await tester.pumpAndSettle();
    expect(page.showUnreleased, isTrue);
    expect(find.text('Moonward Harbor'), findsOneWidget);
    expect(find.byKey(ValueKey('media-run-$run')), findsOneWidget);
    expect(find.text('Paper Kites'), findsOneWidget);
    expect(
      find.byIcon(Icons.drag_indicator),
      findsWidgets,
      reason: 'nothing is filtered out, so the order can change',
    );
    await _choose(tester, 'media-show-unreleased');
    expect(find.text('Moonward Harbor'), findsNothing);
  });

  testWidgets('a backlog with only titles not out yet says where they are', (
    tester,
  ) async {
    final f = MediaUiFixture();
    final soon = f.ops.add('Moonward Harbor', auto: {'released': '2999-03-01'});
    f.ops.apply((s) => [queueAddChange(s, kim, 'Solo', soon, kind: 'entry')]);
    await _pump(tester, f);
    await _choose(tester, 'media-view-backlog-solo');
    expect(find.text('Nothing released in Solo'), findsOneWidget);
    await _choose(tester, 'media-show-unreleased');
    expect(find.text('Moonward Harbor'), findsOneWidget);
  });
}

/// The hint a screen reader gives for the node's long press.
String? _longPressHint(SemanticsData d) => [
  for (final id in d.customSemanticsActionIds ?? const <int>[])
    if (CustomSemanticsAction.getAction(id) case final a?
        when a.action == SemanticsAction.longPress)
      a.hint,
].firstOrNull;
