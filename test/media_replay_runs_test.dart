import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/agent/commands_media.dart' show entryJson;
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_import.dart';

import 'support/media_ops.dart';

// rc.12 replay rules (design/media.md §3 "Runs"), on invented data: a
// planned replay belongs to the run it names, else to the run that reaches
// it from its start, not to every run of the queue (request 2026-12-20: "where applicable, it's in the
// run but completed"); a planned first playthrough is not a replay.

/// A list of [entries] with a Solo run of Kim's.
({String list, String run}) _run(
  MediaOps ops,
  String name,
  List<String> entries, {
  required int base,
}) {
  final list = uid(base), run = uid(base + 1);
  ops.apply(
    (s) => [
      createListChange(id: list, name: name, kind: 'Other'),
      listChange(
        list,
        members: [
          for (final (i, e) in entries.indexed)
            {'entry': e, 'in': true, 'manualPosition': i},
        ],
      ),
    ],
  );
  ops.apply(
    (s) => createRunChanges(s, id: run, list: list, person: kim, queue: 'Solo'),
  );
  return (list: list, run: run);
}

String _game(MediaOps ops, String title, int year) =>
    ops.add(title, auto: {'released': '$year-01-01'});

void _finish(MediaOps ops, String entry) {
  ops.apply((s) => startChanges(s, entry, person: kim, started: '2025-01'));
  ops.apply((s) => finishChanges(s, entry, person: kim, date: '2025-02'));
}

void main() {
  test('a replay planned in one run leaves it done in another run', () {
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final two = _game(ops, 'Ring Two', 2004);
    final three = _game(ops, 'Ring Three', 2007);
    final best = _game(ops, 'Best Game', 1998);
    final other = _game(ops, 'Another Pick', 2010);
    for (final e in [one, two, three]) {
      _finish(ops, e);
    }
    // The series is replayed in order (100% in release order): replays of
    // all three. A best-of list holds Ring Two among games not played yet.
    final series = _run(ops, 'Ring', [one, two, three], base: 0x100);
    final picks = _run(ops, 'Top picks', [best, two, other], base: 0x200);
    for (final e in [one, two, three]) {
      ops.apply(
        (s) => [
          planChange(s, e, person: kim, who: [kim]),
        ],
      );
    }
    final s = ops.state;
    final ring = s.runProgress(s.run(series.run)!);
    expect((ring.done, ring.next?.title), (0, 'Ring One'));
    final top = s.runProgress(s.run(picks.run)!);
    expect(
      (top.done, top.total, top.next?.title),
      (1, 3, 'Best Game'),
      reason: "Ring Two is done in Top picks: its replay is the Ring run's",
    );
    expect(s.runReplay(s.run(picks.run)!, s.entries[two]!), isFalse);
    expect(s.runReplay(s.run(series.run)!, s.entries[two]!), isTrue);
  });

  test('a planned first playthrough on the way keeps the replay the '
      "series run's", () {
    // Half-Life (rc.12 data): Lost Coast, planned and never played, sits
    // before Portal 2 in the series run; Portal 2's replay is still that
    // run's, so a best-of list counts Portal 2 done.
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final side = _game(ops, 'Ring Side Story', 2002);
    final two = _game(ops, 'Ring Two', 2004);
    final best = _game(ops, 'Best Game', 1998);
    _finish(ops, one);
    _finish(ops, two);
    final series = _run(ops, 'Ring', [one, side, two], base: 0x400);
    final picks = _run(ops, 'Top picks', [best, two], base: 0x500);
    for (final e in [side, two]) {
      ops.apply(
        (s) => [
          planChange(s, e, person: kim, who: [kim]),
        ],
      );
    }
    final s = ops.state;
    expect(s.runReplay(s.run(series.run)!, s.entries[two]!), isTrue);
    expect(s.runReplay(s.run(picks.run)!, s.entries[two]!), isFalse);
    expect(s.runProgress(s.run(picks.run)!).done, 1);
  });

  test('a replay planned for a run counts in that run only', () {
    // PS3 list (request 2026-12-20: "replay from the beginning" there): the
    // replay names the run it is for, so the series run, which reaches it
    // from its start, counts it done.
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final two = _game(ops, 'Ring Two', 2004);
    final fresh = _game(ops, 'Console Pick', 2006);
    _finish(ops, one);
    _finish(ops, two);
    final series = _run(ops, 'Ring', [one, two], base: 0x600);
    final console = _run(ops, 'Console', [fresh, two], base: 0x700);
    ops.apply(
      (s) => [
        planChange(s, two, person: kim, who: [kim], run: console.run),
      ],
    );
    var s = ops.state;
    expect(s.entries[two]!.plannedOf(kim)!.run, console.run);
    expect(s.runReplay(s.run(console.run)!, s.entries[two]!), isTrue);
    expect(s.runReplay(s.run(series.run)!, s.entries[two]!), isFalse);
    expect(s.runProgress(s.run(series.run)!).done, 2);
    expect(s.runProgress(s.run(console.run)!).done, 0);
    // Cleared: the series run reaches it from its start again.
    ops.apply((s) => [planChange(s, two, person: kim, run: '')]);
    s = ops.state;
    expect(s.entries[two]!.plannedOf(kim)!.run, isNull);
    expect(s.runReplay(s.run(series.run)!, s.entries[two]!), isTrue);
    expect(s.runReplay(s.run(console.run)!, s.entries[two]!), isFalse);
  });

  test('a replay no other run reaches from its start still counts', () {
    // The rc.7 rule stands where no run owns the replay: a run that has an
    // unplayed game before it still restarts it.
    final ops = MediaOps();
    final fresh = _game(ops, 'Unplayed', 2001);
    final again = _game(ops, 'Played Before', 2003);
    _finish(ops, again);
    final r = _run(ops, 'Mixed', [fresh, again], base: 0x300);
    ops.apply(
      (s) => [
        planChange(s, again, person: kim, who: [kim]),
      ],
    );
    final s = ops.state;
    final p = s.runProgress(s.run(r.run)!);
    expect((p.done, p.total, p.next?.title), (0, 2, 'Unplayed'));
    expect(s.runReplay(s.run(r.run)!, s.entries[again]!), isTrue);
  });

  test('a planned first playthrough is not a planned replay', () {
    final ops = MediaOps();
    final never = _game(ops, 'Never Played', 2007);
    final played = _game(ops, 'Played Once', 2001);
    _finish(ops, played);
    for (final e in [never, played]) {
      ops.apply(
        (s) => [
          planChange(s, e, person: kim, who: [kim]),
        ],
      );
    }
    final s = ops.state;
    final n = entryJson(s, s.entries[never]!, person: kim);
    expect((n['planned'], n['replayPlanned']), (true, false));
    final p = entryJson(s, s.entries[played]!, person: kim);
    expect((p['planned'], p['replayPlanned']), (true, true));
  });
  test('a game on the way that is being played keeps the replay the '
      "series run's", () {
    // Review 12-21: Lost Coast, planned on the way, is started; Portal 2's
    // replay stays the Half-Life run's, and the best-of list still counts
    // Portal 2 done (design/media.md §3: a member being played in the run's
    // company is passed as a planned one).
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final side = _game(ops, 'Ring Side Story', 2002);
    final two = _game(ops, 'Ring Two', 2004);
    final best = _game(ops, 'Best Game', 1998);
    _finish(ops, one);
    _finish(ops, two);
    final series = _run(ops, 'Ring', [one, side, two], base: 0x800);
    final picks = _run(ops, 'Top picks', [best, two], base: 0x900);
    for (final e in [side, two]) {
      ops.apply(
        (s) => [
          planChange(s, e, person: kim, who: [kim]),
        ],
      );
    }
    ops.apply((s) => startChanges(s, side, person: kim, started: '2026-12'));
    final s = ops.state;
    expect(s.runReplay(s.run(series.run)!, s.entries[two]!), isTrue);
    expect(s.runReplay(s.run(picks.run)!, s.entries[two]!), isFalse);
    expect(s.runProgress(s.run(picks.run)!).done, 1);
  });

  test("a replay can't name a run that doesn't hold it", () {
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final two = _game(ops, 'Ring Two', 2004);
    final fresh = _game(ops, 'Console Pick', 2006);
    _finish(ops, one);
    _finish(ops, two);
    _run(ops, 'Ring', [one, two], base: 0xa00);
    final console = _run(ops, 'Console', [fresh], base: 0xb00);
    expect(
      () =>
          planChange(ops.state, two, person: kim, who: [kim], run: console.run),
      throwsA(isA<MediaInputFailure>()),
    );
    expect(
      () => planChange(ops.state, two, person: kim, who: [kim], run: uid(5)),
      throwsA(isA<MediaInputFailure>()),
    );
  });

  test('a pin whose run no longer holds the replay is ignored', () {
    // "Leave out of Solo run" on the pinned run: the replay goes back to the
    // run that reaches it, instead of counting in no run.
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final two = _game(ops, 'Ring Two', 2004);
    final fresh = _game(ops, 'Console Pick', 2006);
    _finish(ops, one);
    _finish(ops, two);
    final series = _run(ops, 'Ring', [one, two], base: 0xc00);
    final console = _run(ops, 'Console', [fresh, two], base: 0xd00);
    ops.apply(
      (s) => [
        planChange(s, two, person: kim, who: [kim], run: console.run),
      ],
    );
    ops.apply(
      (s) => [
        runChange(
          console.run,
          members: [
            {'entry': two, 'in': false},
          ],
        ),
      ],
    );
    final s = ops.state;
    expect(s.run(console.run)!.members.map((m) => m.entry.id), [fresh]);
    expect(s.runReplay(s.run(series.run)!, s.entries[two]!), isTrue);
    expect(s.runProgress(s.run(series.run)!).next?.title, 'Ring Two');
  });

  test("an import plan can't pin a replay to a run that won't hold it", () {
    final ops = MediaOps();
    final fresh = _game(ops, 'Console Pick', 2006);
    final console = _run(ops, 'Console', [fresh], base: 0xe00);
    MediaImportAction action(String run, {bool listed = false}) =>
        MediaImportPlan.decode(
          utf8.encode(
            jsonEncode({
              'format': 'tandemlog.media-import-plan',
              'version': 2,
              'inputs': [
                {'kind': 'library', 'path': 'library.json', 'sha256': 'e' * 64},
              ],
              'actions': [
                {
                  'label': 'Pins',
                  'entries': [
                    {
                      'key': 'g:9',
                      'title': 'Played Before',
                      'playthroughs': [
                        {
                          'key': 'p1',
                          'state': 'finished',
                          'who': ['Kim'],
                          'finished': '2025-02',
                        },
                        {
                          'key': 'p2',
                          'state': 'planned',
                          'who': ['Kim'],
                          'run': run,
                        },
                      ],
                    },
                  ],
                  'lists': [
                    {
                      'key': 'l:9',
                      'name': 'New list',
                      'owners': ['Kim'],
                      'members': [
                        if (listed) {'entry': 'g:9'},
                      ],
                    },
                  ],
                  'runs': [
                    {
                      'key': 'r:9',
                      'list': 'l:9',
                      'person': 'Kim',
                      'queue': 'Solo',
                    },
                  ],
                },
              ],
            }),
          ),
        ).actions.single;
    for (final bad in ['r:nowhere', 'id:${console.run}', 'r:9']) {
      expect(
        () => action(bad).changes(ops.state, people: testPerson),
        throwsA(isA<MediaInputFailure>()),
        reason: bad,
      );
    }
    // The dataset build writes entries before lists and runs: a pin may
    // name a run a later action of the plan adds.
    final split = MediaImportPlan.decode(
      utf8.encode(
        jsonEncode({
          'format': 'tandemlog.media-import-plan',
          'version': 2,
          'inputs': [
            {'kind': 'library', 'path': 'library.json', 'sha256': 'e' * 64},
          ],
          'actions': [
            {
              'label': 'Entries',
              'entries': [
                {
                  'key': 'g:8',
                  'title': 'Split Pick',
                  'playthroughs': [
                    {
                      'key': 'p1',
                      'state': 'planned',
                      'who': ['Kim'],
                      'run': 'r:8',
                    },
                  ],
                },
              ],
            },
            {
              'label': 'Lists',
              'lists': [
                {
                  'key': 'l:8',
                  'name': 'Split list',
                  'owners': ['Kim'],
                  'members': [
                    {'entry': 'g:8'},
                  ],
                },
              ],
            },
            {
              'label': 'Runs',
              'runs': [
                {'key': 'r:8', 'list': 'l:8', 'person': 'Kim', 'queue': 'Solo'},
              ],
            },
          ],
        }),
      ),
    );
    for (final a in split.actions) {
      ops.apply((s) => a.changes(s, people: testPerson).$1);
    }
    expect(
      ops.state.entries[entryIdForKey('g:8')]!.plannedOf(kim)!.run,
      runIdForKey('r:8'),
    );
    ops.apply(
      (s) => action('r:9', listed: true).changes(s, people: testPerson).$1,
    );
    final s = ops.state;
    final e = s.entries[entryIdForKey('g:9')]!;
    expect(e.plannedOf(kim)!.run, runIdForKey('r:9'));
    expect(s.runReplay(s.run(runIdForKey('r:9'))!, e), isTrue);
  });
}
