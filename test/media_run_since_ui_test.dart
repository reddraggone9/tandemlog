import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';
import 'package:tandemlog/media/ui/media_ui_common.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_ui_pages_test.dart' show Library, people, pump;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// rc.12 "Start over from" and a member's own choice (design/media.md §12
// "Which plays a run counts"), on invented titles; also the review captures
// (TANDEMLOG_UX_VARIANT adds light and 200% text).

const _title = 'Moonlit Harbor';

/// Kim finished the first two games and watched the film; one is left.
({Library lib, List<String> ids, String list, String run}) _library() {
  final lib = Library();
  final ids = [
    for (final (i, t) in [_title, '$_title II', '$_title 3'].indexed)
      lib.ops.add(t, auto: {'released': '${2001 + i}-05-01'}),
    lib.ops.add(
      '$_title: The Film',
      type: 'Movie',
      auto: {
        'released': '2005-05-01',
        'watched': {kim: 1},
        'lastPlayed': '2024-03-01',
      },
    ),
  ];
  for (final e in ids.take(2)) {
    lib.ops.apply((s) => startChanges(s, e, person: kim, started: '2024-01'));
    lib.ops.apply((s) => finishChanges(s, e, person: kim, date: '2024-02-10'));
  }
  final list = uid(0x990), run = uid(0x991);
  lib.ops.apply(
    (s) => [
      createListChange(id: list, name: _title, kind: 'Series'),
      listChange(
        list,
        members: [
          for (final (i, e) in ids.indexed)
            {'entry': e, 'in': true, 'manualPosition': i},
        ],
      ),
    ],
  );
  lib.ops.apply(
    (s) => createRunChanges(s, id: run, list: list, person: kim, queue: 'Solo'),
  );
  return (lib: lib, ids: ids, list: list, run: run);
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _page(
  WidgetTester tester,
  Library lib,
  String list, {
  double width = 390,
}) => pump(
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

/// The member's menu by right click (a long press drags a row in order).
Future<void> _menu(WidgetTester tester, String entry) async {
  await tester.tap(
    _key('media-member-row-$entry'),
    buttons: kSecondaryButton,
    kind: PointerDeviceKind.mouse,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  for (final width in [390.0, 900.0]) {
    testWidgets('start a run over, then keep one earlier play ($width)', (
      tester,
    ) async {
      final f = _library();
      int done() {
        final s = f.lib.ops.state;
        return s.runProgress(s.run(f.run)!).done;
      }

      Future<void> member(String entry) async {
        await _menu(tester, entry);
      }

      await _page(tester, f.lib, f.list, width: width);
      expect(done(), 3);

      await tester.tap(_key('media-list-menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit Solo run'));
      await tester.pumpAndSettle();
      final since = find.descendant(
        of: _key('media-run-since'),
        matching: find.byType(EditableText),
      );
      await tester.enterText(since, '2026-13-40');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ButtonStyleButton>(
              find.descendant(
                of: _key('media-run-save'),
                matching: find.bySubtype<ButtonStyleButton>(),
                matchRoot: true,
              ),
            )
            .onPressed,
        isNull,
        reason: 'not a day',
      );
      await tester.enterText(since, '2025-12-20');
      await tester.pumpAndSettle();
      await captureUx(tester, 'rc12-edit-run-since-${width.round()}');
      await tester.tap(_key('media-run-save'));
      await tester.pumpAndSettle();
      expect(f.lib.ops.state.run(f.run)!.since, '2025-12-20');
      expect(done(), 0);
      await captureUx(tester, 'rc12-list-started-over-${width.round()}');

      // One game keeps its earlier play; then it follows the run again.
      await member(f.ids[1]);
      await captureUx(tester, 'rc12-member-count-earlier-${width.round()}');
      await tester.tap(find.text('Count earlier play in Solo run'));
      await tester.pumpAndSettle();
      expect(done(), 1);
      await member(f.ids[1]);
      await tester.tap(find.text('Replay with the Solo run'));
      await tester.pumpAndSettle();
      expect(done(), 0);

      // A film says watch.
      await member(f.ids[3]);
      await tester.tap(find.text('Count earlier watch in Solo run'));
      await tester.pumpAndSettle();
      expect(done(), 1);
    });

    testWidgets('replay one game in a run that counts everything ($width)', (
      tester,
    ) async {
      final f = _library();
      await _page(tester, f.lib, f.list, width: width);
      await _menu(tester, f.ids[0]);
      await captureUx(tester, 'rc12-member-replay-${width.round()}');
      await tester.tap(find.text('Replay in Solo run'));
      await tester.pumpAndSettle();
      var s = f.lib.ops.state;
      expect(s.run(f.run)!.sinceOf(f.ids[0]), s.today);
      expect(s.runProgress(s.run(f.run)!).next?.title, _title);
      await _menu(tester, f.ids[0]);
      await captureUx(tester, 'rc12-member-dont-replay-${width.round()}');
      await tester.tap(find.text("Don't replay in Solo run"));
      await tester.pumpAndSettle();
      s = f.lib.ops.state;
      expect(s.runProgress(s.run(f.run)!).done, 3);
    });
  }

  testWidgets('a replay finished again can be replayed again, and one '
      'finished today still waits', (tester) async {
    final f = _library();
    Future<void> menu() async {
      await _page(tester, f.lib, f.list);
      await _menu(tester, f.ids[0]);
    }

    bool done() {
      final s = f.lib.ops.state;
      return s.runDone(s.run(f.run)!, s.entries[f.ids[0]]!);
    }

    final today = f.lib.ops.state.today;
    await menu();
    await tester.tap(find.text('Replay in Solo run'));
    await tester.pumpAndSettle();
    expect(done(), isFalse);
    f.lib.ops.apply(
      (s) => startChanges(s, f.ids[0], person: kim, started: today),
    );
    f.lib.ops.apply(
      (s) => finishChanges(s, f.ids[0], person: kim, date: today),
    );
    expect(done(), isTrue);
    await menu();
    expect(find.text("Don't replay in Solo run"), findsNothing);
    await tester.tap(find.text('Replay in Solo run'));
    await tester.pumpAndSettle();
    expect(done(), isFalse);
    await menu();
    await tester.tap(find.text("Don't replay in Solo run"));
    await tester.pumpAndSettle();
    expect(done(), isTrue);
  });

  testWidgets('a waiting game in a run started over later can keep its '
      'earlier play', (tester) async {
    final f = _library();
    f.lib.ops.apply(
      (s) => [runMemberSinceChange(s, f.run, f.ids[0], '2024-05-01')],
    );
    f.lib.ops.apply((s) => [runSinceChange(s, f.run, '2025-12-20')]);
    await _page(tester, f.lib, f.list);
    await _menu(tester, f.ids[0]);
    expect(find.text("Don't replay in Solo run"), findsNothing);
    await tester.tap(find.text('Count earlier play in Solo run'));
    await tester.pumpAndSettle();
    final s = f.lib.ops.state;
    expect(s.runDone(s.run(f.run)!, s.entries[f.ids[0]]!), isTrue);
  });

  // The phone's route: a long press on the list under Lists.
  testWidgets('the entry page offers one choice per run by long press', (
    tester,
  ) async {
    final f = _library();
    f.lib.ops.apply(
      (s) => createRunChanges(
        s,
        id: uid(0x992),
        list: f.list,
        person: kim,
        queue: 'Together',
        household: [kim, dana],
      ),
    );
    Future<void> menu(String entry) async {
      await pump(
        tester,
        f.lib,
        (s, w) => MediaEntryPage(
          state: s,
          entryId: entry,
          person: kim,
          people: people,
          onApply: w,
          onOpenList: (_, {runId}) {},
          textEngine: mediaTestEngine,
        ),
        width: 390,
        height: 844,
      );
      final row = _key('media-entry-list-${f.list}');
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.longPress(row);
      await tester.pumpAndSettle();
    }

    await menu(f.ids[0]);
    expect(find.text('Replay in Solo run'), findsOneWidget);
    // Dana hasn't finished it: the Together run waits already.
    expect(find.text('Replay in Together run'), findsNothing);
    await captureUx(tester, 'rc12-entry-replay-390');
    await tester.ensureVisible(find.text('Replay in Solo run'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replay in Solo run'));
    await tester.pumpAndSettle();
    var s = f.lib.ops.state;
    expect(s.runDone(s.run(f.run)!, s.entries[f.ids[0]]!), isFalse);
    await menu(f.ids[0]);
    await captureUx(tester, 'rc12-entry-dont-replay-390');
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    f.lib.ops.apply((s) => [runSinceChange(s, f.run, '2025-12-20')]);
    await menu(f.ids[1]);
    await captureUx(tester, 'rc12-entry-count-earlier-390');
    await tester.ensureVisible(find.text('Count earlier play in Solo run'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Count earlier play in Solo run'));
    await tester.pumpAndSettle();
    s = f.lib.ops.state;
    expect(s.runDone(s.run(f.run)!, s.entries[f.ids[1]]!), isTrue);
  });

  testWidgets("a shared list's marks follow a Solo run's company", (
    tester,
  ) async {
    final lib = Library();
    final game = lib.ops.add(_title, auto: {'released': '2001-05-01'});
    lib.ops.apply(
      (s) => startChanges(
        s,
        game,
        person: kim,
        who: [kim, dana],
        started: '2025-12-21',
      ),
    );
    lib.ops.apply(
      (s) => finishChanges(s, game, person: kim, date: '2025-12-22'),
    );
    final list = uid(0x9b0), run = uid(0x9b1);
    lib.ops.apply(
      (s) => [
        createListChange(
          id: list,
          name: _title,
          kind: 'Series',
          owners: [kim, dana],
        ),
        listChange(
          list,
          members: [
            {'entry': game, 'in': true},
          ],
        ),
      ],
    );
    lib.ops.apply(
      (s) =>
          createRunChanges(s, id: run, list: list, person: kim, queue: 'Solo'),
    );
    lib.ops.apply((s) => [runSinceChange(s, run, '2025-12-20')]);
    await _page(tester, lib, list);
    final s = lib.ops.state;
    expect(s.runDone(s.run(run)!, s.entries[game]!), isFalse);
    expect(
      find.descendant(
        of: _key('media-member-row-$game'),
        matching: find.byWidgetPredicate((w) => w is MediaPersonMark && w.done),
      ),
      findsNothing,
    );
  });

  testWidgets('a started-over run marks its first game Next beside ↻', (
    tester,
  ) async {
    final f = _library();
    f.lib.ops.apply((s) => [runSinceChange(s, f.run, '2025-12-20')]);
    await _page(tester, f.lib, f.list);
    final row = _key('media-member-row-${f.ids[0]}');
    expect(
      find.descendant(of: row, matching: find.text('Next')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.byIcon(Icons.replay)),
      findsOneWidget,
    );
  });

  for (final shared in [true, false]) {
    testWidgets('a Together run from a date marks what it counts '
        '(${shared ? 'shared list' : 'own list'})', (tester) async {
      final lib = Library();
      final films = [
        for (final t in ['Tin Star', 'Tin Star II'])
          lib.ops.add(t, type: 'Movie', auto: {'released': '2001-01-01'}),
      ];
      final list = uid(0x9a0), run = uid(0x9a1);
      lib.ops.apply(
        (s) => [
          for (final e in films)
            autoEntryChange(
              s,
              e,
              source: 'example',
              auto: {
                'watched': {kim: 1, dana: 1},
                'watches': {
                  mediaWatchKey(kim, '2024-05-01'): true,
                  mediaWatchKey(dana, '2024-05-01'): true,
                  if (e == films[0]) ...{
                    mediaWatchKey(kim, '2025-12-21'): true,
                    mediaWatchKey(dana, '2025-12-22'): true,
                  },
                },
              },
            )!,
          createListChange(
            id: list,
            name: 'Tin Star',
            kind: 'Series',
            owners: shared ? [kim, dana] : [],
          ),
          listChange(
            list,
            members: [
              for (final e in films) {'entry': e, 'in': true},
            ],
          ),
        ],
      );
      lib.ops.apply(
        (s) => createRunChanges(
          s,
          id: run,
          list: list,
          person: kim,
          queue: 'Together',
          household: [kim, dana],
        ),
      );
      lib.ops.apply((s) => [runSinceChange(s, run, '2025-12-20')]);
      await _page(tester, lib, list);
      Finder done(String e) => find.descendant(
        of: _key('media-member-row-$e'),
        matching: shared
            ? find.byWidgetPredicate((w) => w is MediaPersonMark && w.done)
            : find.byIcon(Icons.check_circle),
      );
      expect(done(films[0]), shared ? findsNWidgets(2) : findsOneWidget);
      expect(done(films[1]), findsNothing);
      expect(
        find.descendant(
          of: _key('media-member-row-${films[1]}'),
          matching: find.text('Next'),
        ),
        findsOneWidget,
      );
    });
  }
}
