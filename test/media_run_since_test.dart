import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';

import 'support/media_ops.dart';

// rc.12 counting dates (design/media.md §3 "Counting from a date"), on
// invented data. Which plays a run counts is said on the run (request
// 2026-12-21: "I was thinking of that 'don't count plays before <time>'
// being a per-run thing because I thought 'replay this' was part of the
// run"): a run-wide date, a member's own date, or "earlier plays count" for
// a member. A planned playthrough no longer decides any count.

/// A list of [entries] with a run of Kim's in [queue].
({String list, String run}) _run(
  MediaOps ops,
  String name,
  List<String> entries, {
  required int base,
  String queue = 'Solo',
  String? since,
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
    (s) => createRunChanges(
      s,
      id: run,
      list: list,
      person: kim,
      queue: queue,
      household: [kim, dana],
    ),
  );
  if (since != null) {
    ops.apply((s) => [runSinceChange(s, run, since)]);
  }
  return (list: list, run: run);
}

String _game(MediaOps ops, String title, int year) =>
    ops.add(title, auto: {'released': '$year-01-01'});

/// Kim finished [entry] by herself; [date] null: on no known date.
void _finish(MediaOps ops, String entry, {String? date = '2025-02-03'}) {
  ops.apply(
    (s) => [
      playthroughChange(s, entry, {
        'id': newMediaId(),
        'state': 'finished',
        'who': [kim],
        'watchers': <String>[],
        'with': null,
        'goal': null,
        'started': null,
        'finished': date,
        'level': 'Credits',
        'verdict': null,
        'minutes': null,
        'platform': null,
        'slots': <String>[],
      }),
    ],
  );
}

/// A finish by [who] together.
void _finishBy(MediaOps ops, String entry, List<String> who, String date) {
  ops.apply(
    (s) => [
      playthroughChange(s, entry, {
        'id': newMediaId(),
        'state': 'finished',
        'who': [...who]..sort(),
        'watchers': <String>[],
        'with': null,
        'goal': null,
        'started': null,
        'finished': date,
        'level': 'Credits',
        'verdict': null,
        'minutes': null,
        'platform': null,
        'slots': <String>[],
      }),
    ],
  );
}

(int, int, String?) _p(MediaOps ops, String run) {
  final s = ops.state;
  final p = s.runProgress(s.run(run)!);
  return (p.done, p.total, p.next?.title);
}

void main() {
  test('a run from the start waits; a best-of run still counts the game', () {
    // Halo 2: to replay in the series run, done in Game Informer's list.
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final two = _game(ops, 'Ring Two', 2004);
    final best = _game(ops, 'Best Game', 1998);
    _finish(ops, one);
    _finish(ops, two, date: null);
    final series = _run(ops, 'Ring', [one, two], base: 0x100);
    final picks = _run(ops, 'Top picks', [best, two], base: 0x200);
    expect(_p(ops, series.run), (2, 2, null));
    ops.apply((s) => [runSinceChange(s, series.run, '2026-12-20')]);
    expect(_p(ops, series.run), (0, 2, 'Ring One'));
    expect(_p(ops, picks.run), (1, 2, 'Best Game'));
    final s = ops.state;
    expect(s.run(series.run)!.since, '2026-12-20');
    expect(s.runReplay(s.run(series.run)!, s.entries[two]!), isTrue);
    expect(s.runReplay(s.run(picks.run)!, s.entries[two]!), isFalse);
  });

  test('one new playthrough ticks every run that waits for it', () {
    // God of War 1: to replay in the series run and in the console list
    // (request 2026-12-21: "I would like them on the PS3 list as well").
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final two = _game(ops, 'Ring Two', 2004);
    final fresh = _game(ops, 'Console Pick', 2006);
    _finish(ops, one, date: null);
    _finish(ops, two);
    final series = _run(ops, 'Ring', [one, two], base: 0x100);
    final console = _run(ops, 'Console', [one, fresh], base: 0x200);
    for (final r in [series.run, console.run]) {
      ops.apply((s) => [runMemberSinceChange(s, r, one, '2026-12-20')]);
    }
    expect(_p(ops, series.run), (1, 2, 'Ring One'));
    expect(_p(ops, console.run), (0, 2, 'Ring One'));
    _finish(ops, one, date: '2027-02-01');
    expect(_p(ops, series.run), (2, 2, null));
    expect(_p(ops, console.run), (1, 2, 'Console Pick'));
  });

  test('a run from the start and a member date in another list both tick '
      'on one playthrough', () {
    // Uncharted 1: the series run counts from a date, the console list
    // replays that one member (request 2026-12-21: "I'd rather the PS3 list
    // playthrough count for the Uncharted run as well").
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final two = _game(ops, 'Ring Two', 2004);
    final fresh = _game(ops, 'Console Pick', 2006);
    _finish(ops, one);
    _finish(ops, two);
    final series = _run(
      ops,
      'Ring',
      [one, two],
      base: 0x100,
      since: '2026-12-20',
    );
    final console = _run(ops, 'Console', [one, fresh], base: 0x200);
    ops.apply((s) => [runMemberSinceChange(s, console.run, one, '2026-12-20')]);
    expect(_p(ops, series.run), (0, 2, 'Ring One'));
    expect(_p(ops, console.run), (0, 2, 'Ring One'));
    _finish(ops, one, date: '2027-03-01');
    expect(_p(ops, series.run), (1, 2, 'Ring Two'));
    expect(_p(ops, console.run), (1, 2, 'Console Pick'));
  });

  test('a co-op finish does not tick a Solo run that counts from a date', () {
    // Decided 2026-12-21: a dated run counts only plays in its company.
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final two = _game(ops, 'Ring Two', 2004);
    _finish(ops, one);
    final solo = _run(
      ops,
      'Ring',
      [one, two],
      base: 0x100,
      since: '2026-12-20',
    );
    final list = ops.state.run(solo.run)!.list.id;
    final together = uid(0x300);
    ops.apply(
      (s) => createRunChanges(
        s,
        id: together,
        list: list,
        person: kim,
        queue: 'Together',
        household: [kim, dana],
      ),
    );
    ops.apply((s) => [runSinceChange(s, together, '2026-12-20')]);
    _finishBy(ops, one, [kim, dana], '2027-01-10');
    expect(_p(ops, solo.run), (0, 2, 'Ring One'));
    expect(_p(ops, together), (1, 2, 'Ring Two'));
    // Without a date a Solo run credits anything she has ever finished.
    ops.apply((s) => [runSinceChange(s, solo.run, null)]);
    expect(_p(ops, solo.run), (1, 2, 'Ring Two'));
  });

  test('starting or dropping a replay does not count it finished', () {
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final two = _game(ops, 'Ring Two', 2004);
    _finish(ops, one);
    _finish(ops, two);
    final series = _run(
      ops,
      'Ring',
      [one, two],
      base: 0x100,
      since: '2026-12-20',
    );
    ops.apply((s) => startChanges(s, one, person: kim, started: '2027-01-02'));
    expect(_p(ops, series.run).$1, 0, reason: 'started is not finished');
    ops.apply((s) => dropChanges(s, one, person: kim, date: '2027-01-05'));
    expect(_p(ops, series.run), (0, 2, 'Ring One'));
  });

  test("an edit to one run leaves another run's count alone", () {
    // Half-Life: Decay put back before Portal 2 changed Game Informer's
    // count under the reach rule.
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final side = _game(ops, 'Ring Side Story', 2002);
    final two = _game(ops, 'Ring Two', 2004);
    final best = _game(ops, 'Best Game', 1998);
    _finish(ops, one);
    _finish(ops, two);
    final series = _run(ops, 'Ring', [one, side, two], base: 0x100);
    final picks = _run(ops, 'Top picks', [best, two], base: 0x200);
    ops.apply((s) => [runMemberSinceChange(s, series.run, two, '2026-12-20')]);
    ops.apply(
      (s) => [
        runChange(
          series.run,
          members: [
            {'entry': side, 'in': false},
          ],
        ),
      ],
    );
    expect(_p(ops, picks.run), (1, 2, 'Best Game'));
    ops.apply(
      (s) => [
        runChange(
          series.run,
          members: [
            {'entry': side, 'in': true},
          ],
        ),
      ],
    );
    expect(_p(ops, picks.run), (1, 2, 'Best Game'));
    expect(_p(ops, series.run), (1, 3, 'Ring Side Story'));
  });

  test('a member can count earlier plays in a run from the start', () {
    // Naughty Dog from the start, The Last of Us counted done (request
    // 2026-12-21: "I'd rather not replay those").
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final two = _game(ops, 'Ring Two', 2004);
    final three = _game(ops, 'Ring Three', 2007);
    for (final e in [one, two, three]) {
      _finish(ops, e);
    }
    final series = _run(
      ops,
      'Ring',
      [one, two, three],
      base: 0x100,
      since: '2026-12-20',
    );
    ops.apply((s) => [runMemberSinceChange(s, series.run, two, 'ever')]);
    expect(_p(ops, series.run), (1, 3, 'Ring One'));
    final s = ops.state;
    expect(s.run(series.run)!.sinceOf(two), isNull);
    expect(s.run(series.run)!.sinceOf(one), '2026-12-20');
    // Back to following the run.
    ops.apply((s) => [runMemberSinceChange(s, series.run, two, null)]);
    expect(_p(ops, series.run), (0, 3, 'Ring One'));
  });

  test('the date is a day: that day counts, a finish with no full date '
      'never does, and it can be in the past', () {
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final two = _game(ops, 'Ring Two', 2004);
    final three = _game(ops, 'Ring Three', 2007);
    _finish(ops, one, date: '2026-12-20');
    _finish(ops, two, date: '2026-12');
    _finish(ops, three, date: null);
    final series = _run(
      ops,
      'Ring',
      [one, two, three],
      base: 0x100,
      since: '2026-12-20',
    );
    expect(_p(ops, series.run), (1, 3, 'Ring Two'));
    // "This pass started in November 2024."
    ops.apply((s) => [runSinceChange(s, series.run, '2024-11-01')]);
    expect(_p(ops, series.run), (1, 3, 'Ring Two'));
    _finish(ops, two, date: '2025-01-15');
    expect(_p(ops, series.run), (2, 3, 'Ring Three'));
  });

  test('a synced watch counts by its own day; one of an unknown day only in '
      'a run that counts everything', () {
    final ops = MediaOps();
    final old = ops.add(
      'Old Film',
      type: 'Movie',
      auto: {
        'released': '2001-01-01',
        'watches': watchesOf({kim: 1}, day: '2024-05-01', whole: true),
      },
    );
    final again = ops.add(
      'Seen Again',
      type: 'Movie',
      auto: {
        'released': '2002-01-01',
        'watches': {
          ...watchesOf({kim: 1}, day: '2024-05-02', whole: true),
          ...watchesOf({kim: 1}, day: '2026-12-25', whole: true),
        },
      },
    );
    final undated = ops.add(
      'No Date',
      type: 'Movie',
      auto: {
        'released': '2003-01-01',
        'watches': watchesOf({kim: 1}, whole: true),
        'lastPlayed': '2026-12-25',
      },
    );
    final films = _run(ops, 'Films', [old, again, undated], base: 0x100);
    expect(_p(ops, films.run), (3, 3, null));
    ops.apply((s) => [runSinceChange(s, films.run, '2026-12-20')]);
    expect(_p(ops, films.run), (1, 3, 'Old Film'));
  });

  test('a Together run counts a member each person finished, together or '
      'separately', () {
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final two = _game(ops, 'Ring Two', 2004);
    final three = _game(ops, 'Ring Three', 2007);
    final t = _run(
      ops,
      'Ring',
      [one, two, three],
      base: 0x100,
      queue: 'Together',
    );
    _finish(ops, one, date: '2025-01-01');
    expect(_p(ops, t.run), (0, 3, 'Ring One'), reason: 'only Kim');
    _finishBy(ops, one, [dana], '2025-06-01');
    expect(_p(ops, t.run), (1, 3, 'Ring Two'), reason: 'each, separately');
    _finishBy(ops, two, [dana, kim], '2025-07-01');
    expect(_p(ops, t.run), (2, 3, 'Ring Three'));
    // From a date: the same, counting only finishes on or after it.
    ops.apply((s) => [runSinceChange(s, t.run, '2026-12-20')]);
    expect(_p(ops, t.run), (0, 3, 'Ring One'));
    _finish(ops, one, date: '2027-01-01');
    expect(_p(ops, t.run), (0, 3, 'Ring One'), reason: 'Dana not yet');
    _finishBy(ops, one, [dana], '2027-01-03');
    expect(_p(ops, t.run), (1, 3, 'Ring Two'));
    _finishBy(ops, two, [dana, kim], '2027-02-01');
    expect(_p(ops, t.run), (2, 3, 'Ring Three'));
  });

  test('a planned playthrough decides no count', () {
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final two = _game(ops, 'Ring Two', 2004);
    _finish(ops, one);
    final series = _run(ops, 'Ring', [one, two], base: 0x100);
    ops.apply(
      (s) => [
        planChange(s, one, person: kim, who: [kim]),
      ],
    );
    expect(_p(ops, series.run), (1, 2, 'Ring Two'));
    expect(
      ops.state.runReplay(ops.state.run(series.run)!, ops.state.entries[one]!),
      isFalse,
    );
  });

  test('adding a finished game to a queue dates its row; no plan is '
      'written, and the row hides once it is finished again', () {
    final ops = MediaOps(today: '2026-12-21');
    final one = _game(ops, 'Ring One', 2001);
    _finish(ops, one);
    ops.apply(
      (s) => queueEntryChanges(s, kim, 'Solo', one, today: '2026-12-21'),
    );
    var s = ops.state;
    expect(s.entries[one]!.plannedOf(kim), isNull);
    expect(s.queue(kim, 'Solo')!.rows.single.since, '2026-12-21');
    expect(
      [for (final r in s.view(kim).backlog('Solo')) r.entry!.title],
      ['Ring One'],
    );
    // A co-op finish is not the Solo row's company.
    _finishBy(ops, one, [dana, kim], '2026-12-25');
    expect(ops.state.view(kim).backlog('Solo'), hasLength(1));
    _finish(ops, one, date: '2026-12-28');
    expect(ops.state.view(kim).backlog('Solo'), isEmpty);
  });

  // UX review 2026-12-21: a finish counts from its own day on, so a replay
  // chosen the day the game was finished counts from the next day.
  test('a replay chosen on the day of the finish waits for a new one', () {
    final ops = MediaOps(today: '2026-12-31');
    final one = _game(ops, 'Ring One', 2001);
    _finish(ops, one, date: '2026-12-31');
    ops.apply((s) => queueEntryChanges(s, kim, 'Solo', one));
    expect(ops.state.queue(kim, 'Solo')!.rows.single.since, '2027-01-01');
    expect(ops.state.view(kim).backlog('Solo'), hasLength(1));
    _finish(ops, one, date: '2027-01-01');
    expect(ops.state.view(kim).backlog('Solo'), isEmpty);
    ops.apply(
      (s) => replayRowChanges(s, one, person: kim, today: '2027-01-01'),
    );
    expect(ops.state.queue(kim, 'Solo')!.rows.single.since, '2027-01-02');
  });

  test('starting a run over later waits for a game replayed before that; '
      'one that keeps its earlier play still does', () {
    final ops = MediaOps(today: '2026-12-21');
    final one = _game(ops, 'Ring One', 2001);
    final two = _game(ops, 'Ring Two', 2002);
    _finish(ops, one);
    _finish(ops, two);
    final r = _run(ops, 'Ring', [one, two], base: 0x7a0).run;
    ops.apply((s) => [runMemberSinceChange(s, r, one, '2026-12-10')]);
    ops.apply((s) => [runMemberSinceChange(s, r, two, mediaSinceEver)]);
    _finish(ops, one, date: '2026-12-15');
    expect(ops.state.runProgress(ops.state.run(r)!).done, 2);
    ops.apply((s) => [runSinceChange(s, r, '2026-12-20')]);
    final s = ops.state;
    expect(s.runProgress(s.run(r)!).done, 1);
    expect(s.runProgress(s.run(r)!).next?.title, 'Ring One');
    // A later day of its own still holds.
    ops.apply((s) => [runMemberSinceChange(s, r, one, '2026-12-25')]);
    expect(ops.state.run(r)!.sinceOf(one), '2026-12-25');
  });

  test('a Together replay waits for both, also when only one finished it '
      'that day', () {
    final ops = MediaOps(today: '2026-12-21');
    final one = _game(ops, 'Ring One', 2001);
    _finishBy(ops, one, [dana], '2026-12-14');
    _finish(ops, one, date: '2026-12-21');
    final r = _run(ops, 'Ring', [one], base: 0x7b0, queue: 'Together').run;
    final s = ops.state;
    expect(s.runReplayDay(s.run(r)!, s.entries[one]!), '2026-12-22');
    ops.apply(
      (s) => queueEntryChanges(s, kim, 'Together', one, household: [kim, dana]),
    );
    final row = ops.state
        .queue(kim, 'Together')!
        .rows
        .firstWhere((r) => r.kind == 'entry');
    expect(row.since, '2026-12-22');
  });

  test('a row of a game not finished yet has no date', () {
    final ops = MediaOps(today: '2026-12-21');
    final one = _game(ops, 'Ring One', 2001);
    ops.apply(
      (s) => queueEntryChanges(s, kim, 'Solo', one, today: '2026-12-21'),
    );
    expect(ops.state.queue(kim, 'Solo')!.rows.single.since, isNull);
    _finish(ops, one, date: null);
    expect(ops.state.view(kim).backlog('Solo'), isEmpty);
  });

  test('a Together row hides once each person finished it, together or '
      'separately; added when done, it counts from that day', () {
    final ops = MediaOps(today: '2026-12-21');
    final one = _game(ops, 'Ring One', 2001);
    ops.apply(
      (s) => queueEntryChanges(
        s,
        kim,
        'Together',
        one,
        today: '2026-12-21',
        household: [kim, dana],
      ),
    );
    expect(ops.state.view(kim).backlog('Together'), hasLength(1));
    _finish(ops, one);
    expect(ops.state.view(kim).backlog('Together'), hasLength(1));
    _finishBy(ops, one, [dana], '2025-03-01');
    expect(ops.state.view(kim).backlog('Together'), isEmpty);
    // Added again now that both are done: it waits for a new playthrough.
    ops.apply(
      (s) => queueEntryChanges(
        s,
        kim,
        'Together',
        one,
        today: '2026-12-21',
        household: [kim, dana],
      ),
    );
    expect(ops.state.view(dana).backlog('Together'), hasLength(1));
    _finishBy(ops, one, [dana, kim], '2026-12-30');
    expect(ops.state.view(dana).backlog('Together'), isEmpty);
  });

  test('a playthrough can no longer name a run', () {
    expect(
      () => validateMediaValue('playthrough.edit', uid(1), mediaNamespace, {
        'playthrough': {'id': uid(2), 'run': uid(3)},
      }),
      throwsFormatException,
    );
  });

  test('run and row dates are whole days; a member takes a day or "ever"', () {
    final ops = MediaOps();
    final one = _game(ops, 'Ring One', 2001);
    final series = _run(ops, 'Ring', [one], base: 0x100);
    expect(
      () => runSinceChange(ops.state, series.run, '2026-12'),
      throwsA(isA<MediaInputFailure>()),
    );
    expect(
      () => runMemberSinceChange(ops.state, series.run, one, '2026'),
      throwsA(isA<MediaInputFailure>()),
    );
    expect(
      () => runMemberSinceChange(ops.state, series.run, uid(0x999), 'ever'),
      throwsA(isA<MediaInputFailure>()),
      reason: 'not a member of the run',
    );
  });
}
