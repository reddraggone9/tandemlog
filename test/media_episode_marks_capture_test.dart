import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_list_groups_test.dart' show GuideFake, Shelf;
import 'media_ui_pages_test.dart' show Library, people, pump;
import 'support/media_ops.dart';
import 'support/media_ui_fixture.dart';
import 'support/ux_capture.dart';

// Review captures of marking episodes (design/media.md §11 "Marking") on
// invented titles: a list of one's own and a shared one, at phone width
// (TANDEMLOG_UX_VARIANT adds light and 200% text).

const _names = [
  'The Quiet Pier',
  'Low Tide',
  'A Borrowed Ladder',
  'Salt in the Attic',
  'Fog Signals',
  'The Night Ferry, or How We Learned to Row',
  'Loose Change',
  'Paper Boats',
];

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  for (final shared in [false, true]) {
    final name = shared ? 'shared' : 'own';
    testWidgets('episodes to mark ($name)', (tester) async {
      final f = Shelf(owners: shared ? [kim, dana] : const []);
      f.add('A Lantern Too Far', type: 'Movie', auto: {'released': '2019'});
      final show = f.add(
        'Kelp Street',
        type: 'Show',
        auto: {
          'ids': {'tmdb': 'tv:1'},
          'episodes': 14,
          'released': '2020-02-01',
        },
      );
      for (final (p, n) in [(kim, 3), if (shared) (dana, 4)]) {
        f.ops.apply(
          (s) => watchChanges(
            s,
            show,
            person: p,
            episodes: [
              for (var i = 1; i <= 6; i++) 's1e$i',
              for (var i = 1; i <= n; i++) 's2e$i',
            ],
          ),
        );
      }
      await pump(
        tester,
        Library(),
        (_, _) => MediaListPage(
          state: f.ops.state,
          listId: f.list,
          person: kim,
          people: people,
          episodes: GuideFake(
            {
              1: {1: 6, 2: 8},
            },
            names: _names,
            released: {(2, 8): '2999-01-05'},
          ),
          onApply: (_, _) async {},
          onOpenEntry: (_, {section}) {},
        ),
        width: 390,
        height: uxVariant.contains('200') ? 1100 : 700,
      );
      await tester.tap(find.byKey(ValueKey('media-show-fold-$show')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Season 2'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await captureUx(tester, 'episode-marks-$name');
      await tester.longPress(find.textContaining('E5 ').last);
      await tester.pumpAndSettle();
      expect(find.text('Watched up to here…'), findsOneWidget);
      await captureUx(tester, 'episode-marks-$name-menu');
    });
  }

  // An order across shows: episodes that are entries of the list, a film
  // between them, one not out yet; a Solo run that counts from a day, so a
  // seen one waits with ↻.
  for (final shared in [false, true]) {
    final name = shared ? 'shared' : 'own';
    testWidgets('a list with single episodes ($name)', (tester) async {
      final f = Shelf(owners: shared ? [kim, dana] : const []);
      String add(String show, int id, int n, String title, String day) => f.add(
        '$show S1E$n “$title”',
        type: 'Episode',
        auto: {
          'ids': {'tmdb': 'tv/$id/season/1/episode/$n'},
          'released': day,
        },
      );
      final first = add('Kelp Street', 1, 1, 'The Quiet Pier', '2019-10-01');
      add('Bell Harbor', 2, 1, 'Fog Signals', '2019-10-02');
      add('Kelp Street', 1, 2, 'Low Tide', '2019-10-08');
      f.add(
        'A Lantern Too Far',
        type: 'Movie',
        auto: {'released': '2019-10-11'},
      );
      final last = add('Bell Harbor', 2, 2, 'Salt in the Attic', '2019-10-15');
      add(
        'Kelp Street',
        1,
        3,
        'The Night Ferry, or How We Learned to Row',
        '2019-10-22',
      );
      add('Kelp Street', 1, 4, 'Paper Boats', '2999-01-05');
      for (final p in [kim, if (shared) dana]) {
        f.ops.apply(
          (s) => watchChanges(
            s,
            first,
            person: p,
            episodes: [null],
            day: '2026-01-02',
          ),
        );
      }
      if (!shared) {
        f.ops.apply(
          (s) => createRunChanges(
            s,
            id: uid(0x7f0),
            list: f.list,
            person: kim,
            queue: 'Solo',
            household: [kim, dana],
          ),
        );
        f.ops.apply(
          (s) => [
            runChange(
              uid(0x7f0),
              values: {'since': '2026-12-01'},
              members: [
                {'entry': last, 'last': true},
              ],
            ),
          ],
        );
        f.ops.apply(
          (s) => watchChanges(
            s,
            f.ids['Kelp Street S1E2 “Low Tide”']!,
            person: kim,
            episodes: [null],
            day: '2026-12-09',
          ),
        );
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
        height: uxVariant.contains('200') ? 1100 : 760,
      );
      expect(tester.takeException(), isNull);
      await captureUx(tester, 'single-episodes-$name');
      await tester.tap(find.textContaining('Night Ferry'));
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      await captureUx(tester, 'single-episodes-$name-menu');
    });
  }

  testWidgets('In progress counts; the backlog and its menu', (tester) async {
    final f = MediaUiFixture().build();
    for (final (title, n, of) in [
      ('Kelp Street', 5, 12),
      ('Bell Harbor and the Long Way Round', 31, 144),
    ]) {
      final show = f.ops.add(title, type: 'Show', auto: {'episodes': of});
      f.ops.apply(
        (s) => watchChanges(
          s,
          show,
          person: kim,
          episodes: [for (var i = 1; i <= n; i++) 's1e$i'],
          day: '2026-12-0${n % 9 + 1}',
        ),
      );
    }
    for (final (title, day) in [
      ('Moonward Harbor', '2999-03-01'),
      ('Paper Kites', null),
    ]) {
      final e = f.ops.add(title, auto: {'released': ?day});
      f.ops.apply((s) => [queueAddChange(s, kim, 'Solo', e, kind: 'entry')]);
    }
    tester.view.physicalSize = const Size(390, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('ux-root'),
        child: MaterialApp(
          theme: tandemlogTheme(uxBrightness),
          debugShowCheckedModeBanner: false,
          builder: uxBuilder,
          home: Scaffold(
            body: MediaPage(
              state: f.state,
              today: () => f.ops.today,
              person: kim,
              people: people,
              userName: 'Kim',
              catalog: FakeMediaCatalog(covers: true),
              onApply: (_, _) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> choose(String key) async {
      await tester.tap(find.byKey(const ValueKey('media-filter')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    await choose('media-kind-shows');
    expect(find.textContaining(RegExp(r'^5.of.12 · watched')), findsOneWidget);
    await captureUx(tester, 'in-progress-counts');
    await choose('media-kind-games');
    await choose('media-view-backlog-solo');
    await captureUx(tester, 'backlog-out');
    await tester.tap(find.byKey(const ValueKey('media-filter')));
    await tester.pumpAndSettle();
    await captureUx(tester, 'backlog-filter');
    await tester.ensureVisible(
      find.byKey(const ValueKey('media-show-unreleased')),
    );
    await tester.tap(find.byKey(const ValueKey('media-show-unreleased')));
    await tester.pumpAndSettle();
    expect(find.text('Moonward Harbor'), findsOneWidget);
    await captureUx(tester, 'backlog-with-unreleased');
  });
}
