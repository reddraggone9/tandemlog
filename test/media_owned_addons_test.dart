import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_ui_pages_test.dart' show Library, people, pump;
import 'support/media_ops.dart';
import 'support/media_platform_pick.dart';
import 'support/ux_capture.dart';

// Owning an add-on and wanting to play it are two facts (design/media.md §3
// "Add-ons", §11): owned copies on an add-on's own entry, shown on the
// game's page and in none of the lists of things to play. Invented titles.

const _lumen = {
  'platform': 'Lumen Station',
  'format': 'digital',
  'via': null,
  'person': kim,
};

Map<String, Object?> _copy(String id) => {'id': id, ..._lumen};

String _series(MediaOps ops, List<String> members) {
  ops.apply(
    (_) => [
      listChange(
        uid(700),
        values: {'name': 'Tides', 'kind': 'Series', 'owners': <String>[]},
        members: [
          for (final m in members) {'entry': m, 'in': true},
        ],
      ),
    ],
  );
  return uid(700);
}

void main() {
  late MediaOps ops;
  late String tide;
  setUp(() {
    ops = MediaOps(today: '2026-12-26');
    tide = ops.add(
      'Tidecaller',
      auto: {
        'ids': {'igdb': '5200'},
        'released': '2017-03-03',
        'addons': [
          {
            'id': '5201',
            'name': 'Tidecaller: The Glass Trials',
            'released': '2017-06-30',
            'ratings': 300,
          },
        ],
      },
      source: 'igdb',
    );
  });
  void own(String title, int n) => ops.apply(
    (s) =>
        ownedAddonChanges(s, tide, title, _copy(uid(n)), newId: uid(900 + n)),
  );

  test('a copy of an offered add-on: its entry, no decision', () {
    own('The Glass Trials', 1);
    final s = ops.state, id = mediaCatalogEntryId('igdb', '5201');
    final a = s.entries[id]!;
    expect(a.addonOf, tide);
    expect(a.title, 'Tidecaller: The Glass Trials');
    expect(a.ownsFor(kim), isTrue);
    expect(s.entries[tide]!.addonDecisions, isEmpty);
    expect(s.undecidedAddons(s.entries[tide]!), hasLength(1));
    // Including it later uses the same entry.
    ops.apply((s) => addonDecisionChanges(s, tide, {'5201': 'included'}));
    expect(ops.state.addonsOf[tide], hasLength(1));
    expect(ops.state.entries[id]!.owned, hasLength(1));
  });

  test('an add-on the catalogue lacks: a new entry, then the same one', () {
    own('Heron Map Pack', 1);
    own('tidecaller: heron map pack', 2);
    final a = ops.state.addonsOf[tide]!.single;
    expect(a.id, uid(901));
    expect(a.title, 'Heron Map Pack');
    expect(a.owned, hasLength(2));
  });

  test('owned add-ons are nothing to play', () {
    final list = _series(ops, [tide]);
    own('Heron Map Pack', 1);
    own('The Glass Trials', 2);
    final s = ops.state, v = s.view(kim);
    expect([for (final m in s.list(list)!.members) m.entry.id], [tide]);
    expect(v.backlog('Solo'), isEmpty);
    expect(v.ownedNotPlanned, isEmpty);
  });

  test('an entry older than its game\'s add-ons: placed, not doubled', () {
    final old = ops.add('Glass Trials');
    final list = _series(ops, [tide, old]);
    ops.apply(
      (s) => [
        ?editEntryChange(
          s,
          old,
          manual: {
            'ids': {'igdb': '5201'},
          },
        ),
      ],
    );
    // Include finds it by the catalogue's id.
    ops.apply((s) => addonDecisionChanges(s, tide, {'5201': 'included'}));
    final s = ops.state;
    expect(s.entries[old]!.addonOf, tide);
    expect(s.entries.containsKey(mediaCatalogEntryId('igdb', '5201')), isFalse);
    expect([
      for (final m in s.list(list)!.members) m.entry.id,
    ], unorderedEquals([tide, old]));
  });

  void offer(String game, String id, String name) => ops.apply(
    (s) => [
      ?autoEntryChange(
        s,
        game,
        source: 'igdb',
        auto: {
          'addons': [
            {'id': id, 'name': name, 'released': '2017-06-30', 'ratings': 300},
          ],
        },
      ),
    ],
  );

  test('typed by hand, offered by the catalogue later: one entry', () {
    own('Heron Map Pack', 1);
    offer(tide, '5209', 'Tidecaller: The Heron Map-Pack');
    var s = ops.state;
    final item = s.entries[tide]!.addons.single;
    expect(s.addonEntry(s.entries[tide]!, item)?.id, uid(901));
    // A second copy and Include both go to it, and link it.
    own('5209', 2);
    ops.apply((s) => addonDecisionChanges(s, tide, {'5209': 'included'}));
    s = ops.state;
    final a = s.addonsOf[tide]!.single;
    expect(a.id, uid(901));
    expect(a.ids['igdb'], '5209');
    expect(a.owned, hasLength(2));
    final list = _series(ops, [tide]);
    expect(
      [for (final m in ops.state.list(list)!.members) m.entry.id],
      [tide, uid(901)],
    );
  });

  test('offered by two games: it stays under the first, both show it', () {
    final again = ops.add('Tidecaller Remastered');
    offer(again, '5201', 'Tidecaller: The Glass Trials');
    ops.apply((s) => addonDecisionChanges(s, tide, {'5201': 'included'}));
    ops.apply(
      (s) => ownedAddonChanges(s, again, '5201', _copy(uid(1)), newId: uid(2)),
    );
    ops.apply((s) => addonDecisionChanges(s, again, {'5201': 'included'}));
    final s = ops.state;
    final a = s.addonsOf[tide]!.single;
    expect(s.addonsOf[again], isNull);
    expect(a.owned, hasLength(1));
    for (final g in [tide, again]) {
      final game = s.entries[g]!;
      expect(s.addonEntry(game, game.addons.single)?.id, a.id);
    }
  });

  test('an add-on that offers one itself: owned, but nothing typed', () {
    own('Heron Map Pack', 1);
    offer(uid(901), '5300', 'Heron Egg');
    ops.apply(
      (s) =>
          ownedAddonChanges(s, uid(901), '5300', _copy(uid(2)), newId: uid(3)),
    );
    expect(ops.state.addonsOf[uid(901)]!.single.owned, hasLength(1));
    expect(
      () => ownedAddonChanges(
        ops.state,
        uid(901),
        'Heron Nest',
        _copy(uid(4)),
        newId: uid(5),
      ),
      throwsA(isA<MediaInputFailure>()),
    );
  });

  test('a finished add-on is decided', () {
    own('The Glass Trials', 1);
    final id = mediaCatalogEntryId('igdb', '5201');
    ops.apply(
      (s) => [
        playthroughChange(s, id, {
          'id': uid(50),
          'state': 'finished',
          'who': [kim],
          'finished': '2018-02-01',
        }),
      ],
    );
    final s = ops.state;
    expect(s.undecidedAddons(s.entries[tide]!), isEmpty);
    expect(leaveAddonsOffChange(s, tide), isNull);
  });

  test('add-ons go one level deep', () {
    own('Heron Map Pack', 1);
    final a = uid(901);
    final other = ops.add('Lantern Moth');
    final s = ops.state;
    expect(
      () => ownedAddonChanges(s, a, 'More', _copy(uid(2)), newId: uid(3)),
      throwsA(isA<MediaInputFailure>()),
    );
    expect(() => checkAddonOf(s, a, a), throwsA(isA<MediaInputFailure>()));
    expect(() => checkAddonOf(s, other, a), throwsA(isA<MediaInputFailure>()));
    expect(
      () => checkAddonOf(s, tide, other),
      throwsA(isA<MediaInputFailure>()),
    );
    checkAddonOf(s, other, tide);
  });

  registerMediaOwnedAddonsUiTests();
}

/// The game's page and the dialogs; also run on native Linux
/// (integration_test/media_owned_addons_workflow_test.dart).
void registerMediaOwnedAddonsUiTests() {
  group('Owned add-ons on the game page', () {
    setUpAll(() async {
      await loadSdkRoboto();
      await loadUxIcons();
    });
    final opened = <String>[];
    Future<void> page(WidgetTester tester, Library lib, String id) => pump(
      tester,
      lib,
      (s, w) => MediaEntryPage(
        state: s,
        entryId: id,
        person: kim,
        people: people,
        onApply: w,
        onOpenList: (_, {runId}) {},
        onOpenEntry: opened.add,
      ),
      height: 1400,
    );
    Future<void> tap(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    String line(WidgetTester tester, String key) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(Text),
          ),
        )
        .last
        .data!;

    testWidgets('⋮ adds one the catalogue lacks, in one Undo', (tester) async {
      final lib = Library();
      opened.clear();
      await page(tester, lib, lib.first);
      expect(find.text('Add-ons'), findsNothing);
      await tap(tester, 'media-entry-menu');
      await tap(tester, 'media-entry-menu-owned-addon');
      FilledButton save() => tester.widget<FilledButton>(
        find.byKey(const ValueKey('media-owned-save')),
      );
      expect(save().onPressed, isNull);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('media-owned-addon')),
          matching: find.byType(TextField),
        ),
        'Heron Map Pack',
      );
      await tester.pumpAndSettle();
      await pickPlatform(
        tester,
        'media-owned-platform',
        search: 'Nintendo Switch',
        row: 'Nintendo Switch',
      );
      expect(save().onPressed, isNotNull);
      await captureUx(tester, 'owned-addon-dialog');
      await tap(tester, 'media-owned-save');
      final a = lib.state.addonsOf[lib.first]!.single;
      expect(find.text('Add-ons'), findsOneWidget);
      expect(find.text('Heron Map Pack'), findsOneWidget);
      expect(line(tester, 'media-addon-${a.id}'), 'Owned on Switch · DLC');
      await captureUx(tester, 'owned-addon-page');
      // Nothing to decide about it, and a tap opens its page.
      expect(find.byKey(ValueKey('media-addon-switch-${a.id}')), findsNothing);
      await tap(tester, 'media-addon-${a.id}');
      expect(opened, [a.id]);
      await page(tester, lib, a.id);
      await captureUx(tester, 'owned-addon-own-page');
      await tap(tester, 'media-entry-addon-of');
      expect(opened.last, lib.first);
    });

    testWidgets('an offered one: the menu on a tap, the switch untouched', (
      tester,
    ) async {
      final lib = Library();
      await page(tester, lib, lib.fourth);
      await tap(tester, 'media-addon-5201');
      expect(find.byKey(const ValueKey('media-addon-undecide')), findsNothing);
      await tap(tester, 'media-addon-owned');
      expect(find.byKey(const ValueKey('media-owned-addon')), findsNothing);
      await pickPlatform(
        tester,
        'media-owned-platform',
        search: 'Nintendo Switch',
        row: 'Nintendo Switch',
      );
      await tap(tester, 'media-owned-save');
      expect(
        line(tester, 'media-addon-5201'),
        'Owned on Switch · 2017 · DLC · not\u00A0decided',
      );
      expect(lib.state.entries[lib.fourth]!.addonDecisions, isEmpty);
      await captureUx(tester, 'owned-addon-offered');
      await tap(tester, 'media-addon-switch-5201');
      expect(line(tester, 'media-addon-5201'), 'Owned on Switch · 2017 · DLC');
      expect(lib.state.entries[lib.fourth]!.addonDecisions['5201'], 'included');
    });

    testWidgets('two offered with one name: the copy goes to the one tapped', (
      tester,
    ) async {
      final ops = MediaOps();
      final game = ops.add(
        'Tidecaller',
        auto: {
          'addons': [
            for (final (id, name) in [
              ('901', 'Tidecaller: Season Pass'),
              ('902', 'Tidecaller - Season Pass'),
            ])
              {'id': id, 'name': name, 'released': '2021-01-01', 'ratings': 50},
          ],
        },
      );
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) => MediaEntryPage(
              state: ops.state,
              entryId: game,
              person: kim,
              people: people,
              onApply: (label, plan) async {
                ops.apply(plan);
                setState(() {});
              },
              onOpenList: (_, {runId}) {},
              onOpenEntry: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'media-addon-902');
      await tap(tester, 'media-addon-owned');
      await pickPlatform(
        tester,
        'media-owned-platform',
        search: 'Nintendo Switch',
        row: 'Nintendo Switch',
      );
      await tap(tester, 'media-owned-save');
      final e = ops.state.entries[game]!;
      expect(
        [for (final a in e.addons) ops.state.addonEntry(e, a)?.owns ?? false],
        [false, true],
      );
    });

    testWidgets('⋮ suggests what the catalogue lists', (tester) async {
      final lib = Library();
      await page(tester, lib, lib.fourth);
      await tap(tester, 'media-entry-menu');
      await tap(tester, 'media-entry-menu-owned-addon');
      await captureUx(tester, 'owned-addon-suggestions');
      await tester.tap(find.text('The Lantern Ballad').last);
      await tester.pumpAndSettle();
      await pickPlatform(
        tester,
        'media-owned-platform',
        search: 'Nintendo Switch',
        row: 'Nintendo Switch',
      );
      await tap(tester, 'media-owned-save');
      expect(
        lib.state.addonsOf[lib.fourth]!.single.id,
        mediaCatalogEntryId('igdb', '5202'),
      );
      expect(
        line(tester, 'media-addon-5202'),
        'Owned on Switch · 2017 · DLC · not\u00A0decided',
      );
    });

    testWidgets('one no longer offered keeps the switch of its decision', (
      tester,
    ) async {
      final lib = Library();
      lib.ops.apply(
        (s) => [
          ...addonDecisionChanges(s, lib.fourth, {'5201': 'included'}),
          ?autoEntryChange(
            s,
            lib.fourth,
            source: 'igdb',
            auto: {'addons': null},
          ),
        ],
      );
      await page(tester, lib, lib.fourth);
      expect(find.byKey(const ValueKey('media-addon-5201')), findsNothing);
      expect(find.text('The Glass Trials'), findsOneWidget);
      await tap(tester, 'media-addon-switch-5201');
      expect(lib.state.entries[lib.fourth]!.addonDecisions['5201'], 'skipped');
    });

    testWidgets("someone else's copy says whose", (tester) async {
      final lib = Library();
      lib.ops.apply(
        (s) => ownedAddonChanges(s, lib.first, 'Heron Map Pack', {
          ..._copy(uid(1)),
          'person': dana,
        }, newId: uid(901)),
      );
      await page(tester, lib, lib.first);
      expect(
        line(tester, 'media-addon-${uid(901)}'),
        "Dana's on Lumen Station · DLC",
      );
      lib.ops.apply(
        (s) => [
          playthroughChange(s, uid(901), {
            'id': uid(51),
            'state': 'finished',
            'who': [kim],
            'finished': '2018-02-01',
          }),
        ],
      );
      await page(tester, lib, lib.first);
      expect(
        line(tester, 'media-addon-${uid(901)}'),
        "Dana's on Lumen Station · DLC · Finished 2018",
      );
    });
  });
}
