import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_list_groups_test.dart' show GuideFake, Shelf;
import 'media_ui_pages_test.dart' show Library, people, pump;
import 'support/media_ops.dart';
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
}
