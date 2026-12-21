import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_ui_pages_test.dart' show Library, people, pump;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// rc.12 review captures on invented titles: a list whose first rows are
// finished folds them into `N finished`, folded and opened, narrow and wide
// (TANDEMLOG_UX_VARIANT adds light and 200% text).

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  for (final width in [390.0, 900.0]) {
    testWidgets('finished rows fold, then open in place ($width)', (
      tester,
    ) async {
      final lib = Library();
      final titles = [
        'Moonlit Harbor',
        'Moonlit Harbor II',
        'Moonlit Harbor: Tides',
        'Moonlit Harbor: Lanternfall',
        'Moonlit Harbor 3',
        'Moonlit Harbor: Saltwind',
        'Moonlit Harbor 4',
        'Moonlit Harbor: Driftwood Tales',
        'Moonlit Harbor 5',
      ];
      final ids = [
        for (final (i, t) in titles.indexed)
          lib.ops.add(t, auto: {'released': '${2001 + i}-05-01'}),
      ];
      for (final e in ids.take(6)) {
        lib.ops.apply(
          (s) => startChanges(s, e, person: kim, started: '2024-01'),
        );
        lib.ops.apply((s) => finishChanges(s, e, person: kim, date: '2024-02'));
      }
      final list = uid(0x990);
      lib.ops.apply(
        (s) => [
          createListChange(id: list, name: 'Moonlit Harbor', kind: 'Series'),
          listChange(
            list,
            members: [
              for (final (i, e) in ids.indexed)
                {'entry': e, 'in': true, 'manualPosition': i},
            ],
          ),
        ],
      );
      await pump(
        tester,
        lib,
        (s, w) => MediaListPage(
          state: s,
          listId: list,
          person: kim,
          people: people,
          onApply: w,
          onOpenEntry: (_, {section}) {},
        ),
        width: width,
        height: 900,
      );
      expect(find.text('6 finished'), findsOneWidget);
      await captureUx(tester, 'rc12-list-folded-${width.round()}');
      await tester.tap(find.byKey(const ValueKey('media-list-finished')));
      await tester.pumpAndSettle();
      await captureUx(tester, 'rc12-list-open-${width.round()}');
    });
  }
}
