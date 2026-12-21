import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/agent/commands_media.dart' show entryJson;
import 'package:tandemlog/media/media_changes.dart';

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
}
