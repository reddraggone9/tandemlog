import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/media/ui/media_ui_common.dart' show MediaWrite;
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/media_ui_fixture.dart';
import 'support/ux_capture.dart';

// Review captures of rc.5 (design/media.md §13): the platform chooser, the
// Owned section with a source's copy, the Owned, unplanned view and its
// long-press, the Filter menu, Add finding an owned game, and the Platform
// line with a long reason. Widget-test captures on the invented Kim/Dana
// household, not a native build: PNGs only when TANDEMLOG_UX_CAPTURES names
// a directory. Each at 384 dp with 90% and 200% text.

const _reason =
    'The Linux port has every expansion, but no cross-play with Windows '
    'players and no shared rewards (it never reaches the online service). '
    'The Windows version got the update; the Linux one did not.';

class _World {
  /// A household with nothing in Media yet (the empty Owned, unplanned).
  _World.empty();

  _World() {
    ops.apply(
      (s) => [
        ?sourceChange(s, 'steam', {
          'name': 'Steam',
          'description':
              "Owned games from the Steam client's cache on the desktop PC "
              '(includes free games claimed; a purchase shows after Steam '
              'runs there).',
          'schedule': 'Every 15 minutes.',
          'lastRun': '2026-12-10T12:50:00Z',
        }),
        ?sourceChange(s, 'gog', {
          'name': 'GOG',
          'description': 'Owned games from the GOG library.',
        }),
      ],
    );
    Map<String, Object?> steam({String? person = kim}) => {
      'owned': [
        {
          'platform': 'PC (Microsoft Windows)',
          'platformIgdb': '6',
          'format': 'digital',
          'via': 'Steam',
          'person': ?person,
        },
      ],
      'ids': {'steam': '4100'},
    };
    String game(
      String title,
      String released, {
      String? cover,
      Map<String, Object?> facts = const {},
      Map<String, Object?> owned = const {},
    }) {
      final id = ops.add(
        title,
        source: 'igdb',
        auto: {
          'released': released,
          'platforms': [
            'PC (Microsoft Windows)',
            'PlayStation 4',
            'Nintendo Switch',
          ],
          'developers': ['Brightmoth Works'],
          if (cover != null) 'cover': {'provider': 'igdb', 'id': cover},
          ...facts,
        },
      );
      if (owned.isNotEmpty) {
        ops.apply(
          (s) => [?autoEntryChange(s, id, source: 'steam', auto: owned)],
        );
      }
      return id;
    }

    harbor = game(
      'Harbor Lights',
      '2019-05-14',
      cover: 'c1',
      facts: {'hltbMainMinutes': 1500, 'metacritic': 81},
      owned: steam(),
    );
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          harbor,
          source: 'gog',
          auto: {
            'owned': [
              {
                'platform': 'Linux',
                'platformIgdb': '3',
                'format': 'digital',
                'via': 'GOG',
              },
            ],
          },
        ),
        ownedChange(s, harbor, {
          'id': uid(801),
          'platform': 'PC (Microsoft Windows)',
          'platformIgdb': '6',
          'format': 'digital',
          'via': null,
        }),
        ownedChange(s, harbor, {
          'id': uid(802),
          'platform': 'PlayStation 4',
          'platformIgdb': '48',
          'format': 'physical',
          'via': null,
        }),
      ],
    );
    ops.apply(
      (s) => startChanges(
        s,
        harbor,
        person: kim,
        who: [kim, dana],
        started: '2026-11-02',
        platform: 'PC (Microsoft Windows)',
        platformIgdb: '6',
      ),
    );
    final run = ops.state.entries[harbor]!.activeOf(kim)!;
    ops.apply(
      (s) => [
        playthroughChange(s, harbor, {'id': run.id, 'platformReason': _reason}),
      ],
    );
    amber = game(
      'The Amber Shore',
      '2021-03-02',
      cover: 'c2',
      facts: {
        'hltbMainMinutes': 720,
        'metacritic': 77,
        'lastPlayed': '2024-03-09',
        'playMinutes': 190,
      },
      owned: steam(),
    );
    kite = game(
      'Kite Harbor',
      '2020-08-20',
      cover: 'c3',
      facts: {'hltbMainMinutes': 300},
      owned: steam(),
    );
    game('Moss Garden', '2017-10-10', cover: 'c4', owned: steam());
    game(
      'Quiet Orchard',
      '2027-04-01',
      owned: steam(person: null),
      facts: {'hltbMainMinutes': 600},
    );
    game('Lantern Road', '2015-01-20', cover: 'c5', owned: steam());
    // Platforms used elsewhere: finished on a few consoles, one typed.
    for (final (title, platform, igdb) in [
      ('Copper Tide', 'Super Nintendo Entertainment System', '19'),
      ('Glass Valley', 'Nintendo DS', '20'),
      ('Signal Hill', 'PlayStation 3', '9'),
      ('Paper Comet', 'PlayStation 3', '9'),
    ]) {
      final id = game(title, '2005-01-01');
      ops.apply(
        (s) => finishChanges(
          s,
          id,
          person: kim,
          date: '2012',
          platform: platform,
          platformIgdb: igdb,
        ),
      );
    }
    final planned = game('Rust Meridian', '2008-09-09');
    ops.apply(
      (s) => [planChange(s, planned, person: kim, platform: 'Console')],
    );
  }

  final ops = MediaOps();
  late final String harbor, amber, kite;
}

class _Host extends StatefulWidget {
  const _Host(this.world, this.page);
  final _World world;
  final Widget Function(MediaState, MediaWrite) page;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  Future<void> write(
    String label,
    List<MediaChange> Function(MediaState) plan,
  ) async => setState(() => widget.world.ops.apply(plan));

  @override
  Widget build(BuildContext context) =>
      widget.page(widget.world.ops.state, write);
}

Future<void> _pump(
  WidgetTester tester,
  _World w,
  double scale,
  Widget Function(MediaState, MediaWrite) page,
) async {
  tester.view.physicalSize = const Size(384, 832);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        // A fresh app per scale (no route left open from the last one).
        key: ValueKey(scale),
        debugShowCheckedModeBanner: false,
        theme: tandemlogTheme(Brightness.dark),
        home: Scaffold(body: _Host(w, page)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Widget Function(MediaState, MediaWrite) _entryPage(String id) =>
    (s, write) => MediaEntryPage(
      state: s,
      entryId: id,
      person: kim,
      people: const {kim: 'Kim', dana: 'Dana'},
      onApply: write,
      onOpenList: (_, {runId}) {},
    );

Widget Function(MediaState, MediaWrite) _mediaPage(
  _World w, {
  String person = kim,
}) =>
    (s, write) => MediaPage(
      state: s,
      today: () => w.ops.today,
      person: person,
      people: const {kim: 'Kim', dana: 'Dana'},
      userName: 'Kim',
      catalog: FakeMediaCatalog(covers: true),
      onApply: write,
    );

/// Decodes the fake covers on the real clock, then captures.
Future<void> _shot(WidgetTester tester, String name) async {
  var pending = 0;
  await tester.runAsync(() async {
    imageCache.clear();
    for (final e in find.byType(Image).evaluate().toList()) {
      pending++;
      precacheImage((e.widget as Image).image, e).whenComplete(() => pending--);
    }
  });
  for (var i = 0; pending > 0 && i < 100; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
  await captureUx(tester, name);
}

const _scales = [(0.9, '090'), (2.0, '200')];

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  testWidgets('platform chooser: game, used, all, typed', (tester) async {
    for (final (scale, tag) in _scales) {
      final w = _World();
      await _pump(tester, w, scale, _entryPage(w.harbor));
      final run = w.ops.state.entries[w.harbor]!.activeOf(kim)!;
      await _tap(tester, find.byKey(ValueKey('media-entry-edit-${run.id}')));
      await _shot(tester, 'rc5-01-editor-platform-$tag');
      // The reason field below the platform (scrolled to at 200%).
      await tester.ensureVisible(find.text('Why this platform'));
      await tester.pumpAndSettle();
      await _shot(tester, 'rc5-01b-editor-reason-$tag');
      await _tap(tester, find.byKey(const ValueKey('media-pt-platform')));
      expect(find.text("Harbor Lights's platforms"), findsOneWidget);
      expect(find.text('Used in your media'), findsOneWidget);
      await _shot(tester, 'rc5-02-picker-top-$tag');
      await tester.scrollUntilVisible(
        find.text('All platforms'),
        300,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('media-platform-list')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      await _shot(tester, 'rc5-03-picker-all-$tag');
      await tester.enterText(
        find.byKey(const ValueKey('media-platform-search')),
        'Meta Quest',
      );
      await tester.pumpAndSettle();
      expect(find.text('Use “Meta Quest”'), findsOneWidget);
      await _shot(tester, 'rc5-04-picker-typed-$tag');
      // The listed name without its accent is that platform, not new text.
      await tester.enterText(
        find.byKey(const ValueKey('media-platform-search')),
        'pokemon mini',
      );
      await tester.pumpAndSettle();
      expect(find.text('Pokémon mini'), findsOneWidget);
      expect(find.text('Use “pokemon mini”'), findsNothing);
    }
  });

  testWidgets('entry page: Platform with a long reason; Owned', (tester) async {
    for (final (scale, tag) in _scales) {
      final w = _World();
      await _pump(tester, w, scale, _entryPage(w.harbor));
      expect(find.text(_reason), findsOneWidget);
      await _shot(tester, 'rc5-05-platform-reason-$tag');
      await tester.scrollUntilVisible(
        find.text('Owned'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(find.text('GOG · automatic'), findsOneWidget);
      await _shot(tester, 'rc5-06-owned-$tag');
    }
  });

  testWidgets('Owned, unplanned: menu, view, long-press, Add', (tester) async {
    for (final (scale, tag) in _scales) {
      final w = _World();
      await _pump(tester, w, scale, _mediaPage(w));
      await _tap(tester, find.byKey(const ValueKey('media-filter')));
      expect(
        find.byKey(const ValueKey('media-view-ownedNotPlanned')),
        findsOneWidget,
      );
      await _shot(tester, 'rc5-07-filter-menu-$tag');
      await _tap(
        tester,
        find.byKey(const ValueKey('media-view-ownedNotPlanned')),
      );
      await _shot(tester, 'rc5-08-owned-unplanned-$tag');
      // The menu with Owned, unplanned current: Not owned isn't offered.
      await _tap(tester, find.byKey(const ValueKey('media-filter')));
      await _shot(tester, 'rc5-07b-filter-menu-owned-current-$tag');
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Kite Harbor'));
      await tester.pumpAndSettle();
      await _shot(tester, 'rc5-09-owned-long-press-$tag');
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('media-add')));
      await tester.enterText(
        find.byKey(const ValueKey('media-search')),
        'kite',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('media-own-add-${w.kite}')), findsOneWidget);
      await _shot(tester, 'rc5-10-add-owned-$tag');
    }
  });

  testWidgets('Owned, unplanned: not offered while empty (rc.6)', (
    tester,
  ) async {
    for (final (scale, _) in _scales) {
      final w = _World.empty();
      await _pump(tester, w, scale, _mediaPage(w));
      await _tap(tester, find.byKey(const ValueKey('media-filter')));
      expect(
        find.byKey(const ValueKey('media-view-ownedNotPlanned')),
        findsNothing,
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
    }
  });
}
