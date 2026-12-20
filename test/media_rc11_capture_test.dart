import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_ui_pages_test.dart' show Library, people, pump;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// rc.11 review captures and checks for two rc.10 review leftovers, on
// invented titles: the entry header says how many values it leaves out, and
// a trademark sign no longer keeps a list row's full title.

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  testWidgets('the entry header ends a cut value list with +N', (tester) async {
    final lib = Library();
    final id = lib.ops.add(
      'Lantern Road',
      auto: {
        'released': '2009-03-01',
        'platforms': ['Linux', 'PC (Microsoft Windows)', 'Mac', 'Xbox 360'],
        'developers': ['Brightmoth Works', 'Lampwick Co.', 'Harbor Studio'],
        'genres': ['Adventure', 'Puzzle'],
      },
    );
    await pump(
      tester,
      lib,
      (s, w) => MediaEntryPage(
        state: s,
        entryId: id,
        person: kim,
        people: people,
        onApply: w,
        onOpenList: (_, {runId}) {},
        textEngine: mediaTestEngine,
      ),
      height: 900,
    );
    expect(find.textContaining('+1'), findsWidgets);
    expect(find.text('Brightmoth Works · Lampwick Co. +1'), findsOneWidget);
    expect(find.text('Adventure · Puzzle'), findsWidgets);
    await captureUx(tester, 'rc11-entry-header-plus-n');
  });

  testWidgets('a trademark sign does not keep a list row whole', (
    tester,
  ) async {
    final lib = Library();
    final a = lib.ops.add(
      'Nightwing™: Harbor Origins - Deluxe Edition',
      auto: {'released': '2013-10-25'},
    );
    final b = lib.ops.add(
      'Nightwing: Harbor Knight',
      auto: {'released': '2015-06-23'},
    );
    final list = uid(0x7a0);
    lib.ops.apply(
      (s) => [
        createListChange(id: list, name: 'Nightwing', kind: 'Series'),
        listChange(
          list,
          members: [
            for (final e in [a, b]) {'entry': e, 'in': true},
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
        textEngine: mediaTestEngine,
      ),
      height: 700,
    );
    expect(find.text('Harbor Origins - Deluxe Edition'), findsOneWidget);
    expect(find.text('Harbor Knight'), findsOneWidget);
    await captureUx(tester, 'rc11-list-trademark-title');
    // The source title, ™ and all, on the entry page.
    await pump(
      tester,
      lib,
      (s, w) => MediaEntryPage(
        state: s,
        entryId: a,
        person: kim,
        people: people,
        onApply: w,
        onOpenList: (_, {runId}) {},
        textEngine: mediaTestEngine,
      ),
      height: 700,
    );
    expect(find.textContaining('Nightwing™'), findsWidgets);
    await captureUx(tester, 'rc11-list-trademark-source');
  });
}
