import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_list_groups_test.dart' show GuideFake, Shelf, shelf;
import 'media_ui_pages_test.dart' show Library, people, pump;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// rc.13 review captures on invented titles: a list's groups, shows that
// alternate, and an unfolded show, narrow and wide (TANDEMLOG_UX_VARIANT
// adds light and 200% text).

Future<void> _page(
  WidgetTester tester,
  Shelf f,
  double width, {
  GuideFake? guide,
}) => pump(
  tester,
  Library(),
  (_, _) => MediaListPage(
    state: f.ops.state,
    listId: f.list,
    person: kim,
    people: people,
    episodes: guide,
    onApply: (_, _) async {},
    onOpenEntry: (_, {section}) {},
  ),
  width: width,
  height: 1000,
);

const _names = [
  'The Quiet Pier',
  'Low Tide',
  'A Borrowed Ladder',
  'Salt in the Attic',
  'Fog Signals',
  'The Night Ferry',
  'Loose Change',
  'Paper Boats',
  'Harbor Rules',
  'What the Gulls Know',
  'Slack Water',
];

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  for (final width in [390.0, 900.0]) {
    testWidgets('series as groups ($width)', (tester) async {
      final f = shelf();
      for (var i = 0; i < 10; i++) {
        f.add('Marrow Vale: Part ${i + 1}');
      }
      f.finish('Lone Kiln');
      f.finish('Tide Runner');
      await _page(tester, f, width);
      expect(find.text('1 of 3'), findsOneWidget);
      await captureUx(tester, 'rc13-groups-${width.round()}');
    });

    testWidgets('long notes and a Together run ($width)', (tester) async {
      final f = shelf();
      f.finish('Lone Kiln');
      f.ops.setNotes(
        f.list,
        'Games to play **before** the old store closes, in this order.\n\n'
        '- Buy the digital ones first; the discs can wait.\n'
        '- Series start at their beginning, so a few older games are here '
        'too, and [the list](https://example.org/list) has the prices.\n'
        '- Skip anything that needs the retired online service.',
        list: true,
      );
      f.ops.apply(
        (s) => createRunChanges(
          s,
          id: uid(0x7f0),
          list: f.list,
          person: kim,
          queue: 'Together',
          household: [kim, dana],
        ),
      );
      await _page(tester, f, width);
      expect(find.text('Together · 0 of 12'), findsOneWidget);
      await captureUx(tester, 'rc13-notes-${width.round()}');
      final more = find.byKey(const ValueKey('media-note-more'));
      if (more.evaluate().isEmpty) return;
      await tester.tap(more);
      await tester.pumpAndSettle();
      await captureUx(tester, 'rc13-notes-open-${width.round()}');
    });

    testWidgets('shows that alternate ($width)', (tester) async {
      final f = Shelf();
      for (var season = 1; season <= 2; season++) {
        for (var n = 1; n <= 8; n++) {
          for (final show in ['Harbor', 'The Beacon Keepers', 'Saltwind']) {
            f.add(
              '$show S${season}E$n “Chapter $n”',
              type: 'Episode',
              partOf: show,
              auto: {'released': '${2013 + season}-1${n ~/ 7}-0$n'},
            );
          }
        }
      }
      for (final t in f.ids.keys.take(7).toList()) {
        f.finish(t);
      }
      await _page(tester, f, width);
      expect(find.text('7 finished'), findsOneWidget);
      await captureUx(tester, 'rc13-stretch-${width.round()}');
    });

    testWidgets('an unfolded show ($width)', (tester) async {
      final f = Shelf();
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
      f.add('Glass Weather', type: 'Movie', auto: {'released': '2021'});
      f.ops.apply(
        (s) => watchChanges(
          s,
          show,
          person: kim,
          episodes: [
            for (var n = 1; n <= 6; n++) 's1e$n',
            for (var n = 1; n <= 3; n++) 's2e$n',
          ],
        ),
      );
      await _page(
        tester,
        f,
        width,
        guide: GuideFake({
          1: {1: 6, 2: 8},
        }, names: _names),
      );
      await tester.tap(find.byKey(ValueKey('media-show-fold-$show')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Season 2'));
      await tester.pumpAndSettle();
      await captureUx(tester, 'rc13-show-${width.round()}');
      await tester.longPress(find.textContaining('E6 ').last);
      await tester.pumpAndSettle();
      await captureUx(tester, 'rc13-episode-menu-${width.round()}');
      await tester.tap(find.text('Watched up to here…'));
      await tester.pumpAndSettle();
      await captureUx(tester, 'rc13-episode-dialog-${width.round()}');
    });

    testWidgets("a show's own page ($width)", (tester) async {
      final f = Shelf();
      final show = f.add(
        'Kelp Street',
        type: 'Show',
        auto: {
          'ids': {'tmdb': 'tv:1'},
          'episodes': 14,
          'released': '2020-02-01',
          'watches': watchesOf({kim: 6, dana: 6}, day: '2026-11-30'),
        },
      );
      await pump(
        tester,
        Library(),
        (_, _) => MediaEntryPage(
          state: f.ops.state,
          entryId: show,
          person: kim,
          people: people,
          episodes: GuideFake({
            1: {1: 6, 2: 8},
          }, names: _names),
          onApply: (_, _) async {},
          onOpenList: (_, {runId}) {},
        ),
        width: width,
        height: 1000,
      );
      await tester.pumpAndSettle();
      expect(find.text('Watched S2E1'), findsOneWidget);
      await captureUx(tester, 'rc13-show-page-${width.round()}');
    });
  }
}
