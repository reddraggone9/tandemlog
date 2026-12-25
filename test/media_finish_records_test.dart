import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_edit_dialogs.dart';

import 'support/media_ops.dart';

// Whatever two people tap on a show they watch alone, together or again in a
// list, a finish they had stays, once and on its day, and none is made up
// (design/media.md §3 "Watched out"). Random taps of an invented household;
// TANDEMLOG_RANDOM_HOUSEHOLDS runs more of them.

const _today = '2026-12-16';
const _names = {kim: 'kim', dana: 'dana'};

/// A finish [person] has: of a finished viewing, or the one a viewing had
/// before new episodes brought it back.
List<String> _finishes(MediaEntry e, String person) => [
  for (final p in e.playthroughs)
    if (p.involves(person) && (p.state == 'finished' || p.cameBack))
      p.finished ?? 'unknown',
]..sort();

List<String> _dropped(MediaEntry e, String person) => [
  for (final p in e.playthroughs)
    if (p.involves(person) && p.state == 'dropped') p.finished ?? 'unknown',
]..sort();

List<String> _watches(MediaEntry e, String person) => [
  for (final w in e.watches)
    if (w.person == person) '${w.day} ${w.episode}',
]..sort();

/// [from] without each of [take], once.
List<String> _minus(List<String> from, List<String> take) {
  final out = [...from];
  take.forEach(out.remove);
  return out;
}

class _House {
  _House(this.r) : ops = MediaOps(today: _today) {
    final watches = {..._before(kim), ..._before(dana)};
    show = ops.add(
      'Kelp Street',
      type: 'Show',
      auto: {
        'episodes': 6,
        'ids': {'tmdb': 'tv:41'},
        if (watches.isNotEmpty) 'watches': watches,
      },
    );
    trail.add(
      'seen before: kim ${_watches(e, kim)}, dana ${_watches(e, dana)}',
    );
    if (r.nextInt(3) > 0) _list(together: r.nextBool());
    if (r.nextInt(4) == 0) _list(together: r.nextBool());
    if (s.runs.isEmpty && r.nextBool()) {
      final since = r.nextInt(3) == 0 ? '2026-12-05' : null;
      final queue = r.nextInt(3) == 0 ? 'Solo' : 'Together';
      trail.add('a $queue row since $since');
      ops.apply(
        (s) => [
          queueAddChange(
            s,
            kim,
            queue,
            show,
            kind: 'entry',
            since: since,
            household: [kim, dana],
          ),
        ],
      );
    }
  }
  final Random r;
  final MediaOps ops;
  final trail = <String>[];
  late final String show;
  var episodes = 6;

  /// Days go by with new episodes: on one day nothing tells a finish before
  /// them from one after.
  var day = 5;
  String get now => '2026-12-${'$day'.padLeft(2, '0')}';
  String get yesterday => '2026-12-${'${day - 1}'.padLeft(2, '0')}';

  MediaState get s => ops.state;
  MediaEntry get e => s.entries[show]!;
  static String id(int n) => 's${n ~/ 3 + 1}e${n % 3 + 1}';

  Map<String, Object?> _before(String p) {
    final n = [0, 0, 2, 5, 6][r.nextInt(5)];
    return {
      for (var i = 0; i < n; i++)
        mediaWatchKey(
          p,
          ['2020-03-01', null, '2026-06-01'][r.nextInt(3)],
          id(i),
        ): true,
    };
  }

  void _list({required bool together}) {
    final list = newMediaId(), run = newMediaId();
    final since = ['2026-12-05', '2026-12-07', null][r.nextInt(3)];
    trail.add('list ${together ? 'Together' : 'Solo'} since $since');
    ops.apply(
      (s) => [
        listChange(list, values: {'name': 'Again', 'kind': 'Other'}),
        listChange(
          list,
          members: [
            {'entry': show, 'in': true},
          ],
        ),
      ],
    );
    ops.apply(
      (s) => [
        runChange(
          run,
          values: {
            'list': list,
            if (together) 'people': [kim, dana] else 'person': kim,
            'queue': together ? 'Together' : 'Solo',
            'scope': 'all',
            'since': ?since,
          },
        ),
        queueAddChange(
          s,
          kim,
          together ? 'Together' : 'Solo',
          run,
          kind: 'run',
          household: [kim, dana],
        ),
      ],
    );
  }

  void grow() {
    if (day > 24) return;
    final before = {for (final p in _names.keys) p: _finishes(e, p)};
    episodes += 3;
    day += 5;
    trail.add('$episodes episodes');
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          show,
          source: 'example',
          auto: {'episodes': episodes},
        ),
      ],
    );
    for (final p in _names.keys) {
      check(_same(_finishes(e, p), before[p]!), 'new episodes keep a finish');
    }
  }

  bool _same(List<String> a, List<String> b) => a.join('|') == b.join('|');

  void check(bool ok, String what) {
    if (ok) return;
    fail(
      '$what\n${trail.join('\n')}\n'
      '${[for (final p in e.playthroughs) p.toJson()].join('\n')}\n'
      'kim ${_watches(e, kim)}\ndana ${_watches(e, dana)}',
    );
  }

  void mark() {
    final me = r.nextBool() ? kim : dana;
    final day = [now, now, yesterday, null][r.nextInt(4)];
    // As the pages do: with whom they watch it now, or as the dialog says.
    final going = e.activesOf(me).where((p) => !p.recorded).firstOrNull;
    final who =
        going?.who ??
        s.passOf(e, me)?.people ??
        (r.nextInt(3) == 0 ? [kim, dana] : [me]);
    final from = r.nextInt(episodes);
    final next = [
      for (var i = 0; i < episodes; i++)
        if (!s.shownEpisodes(e, me).contains(id(i))) i,
    ].firstOrNull;
    final n = next != null && r.nextInt(3) > 0 ? next : from;
    final all = r.nextInt(6) == 0;
    final which = [
      if (all)
        for (var i = 0; i <= n; i++) id(i)
      else
        id(n),
    ];
    final was = e;
    final state = s;
    trail.add(
      '${_names[me]} marks $which on $day for ${who.map((p) => _names[p])}',
    );
    ops.apply(
      (s) => watchChanges(
        s,
        show,
        person: me,
        who: who,
        episodes: which,
        day: day,
        only: all ? (p, x) => !state.shownEpisodes(was, p).contains(x) : null,
      ),
    );
    for (final p in _names.keys) {
      final had = _finishes(was, p), has = _finishes(e, p);
      if (!who.contains(p)) {
        // One viewing of both goes on until both have seen the new episodes.
        if (!was.playthroughsOf(p).any((x) => x.cameBack && x.who.length > 1)) {
          check(_same(had, has), 'a mark for others leaves a finish');
        }
        check(_same(_watches(was, p), _watches(e, p)), 'and the watches');
        continue;
      }
      final wasWhole = was.watchedAllBy(p), whole = e.watchedAllBy(p);
      // One somebody started counts from its start: marked for a day before
      // it, it can turn into a rewatch.
      if (e.playthroughsOf(p).every((p) => p.started == null)) {
        check(had.length <= has.length, 'a mark takes no finish');
      }
      if (_minus(has, had).isNotEmpty &&
          was.rewatchOf0(state, p) == null &&
          was.activesOf(p).every((x) => x.started == null)) {
        check(whole, 'only all of it is a finish');
        check(
          // Marked for an earlier day too, the last episode was first seen
          // then.
          !wasWhole ||
              day == yesterday ||
              was.playthroughsOf(p).any((x) => x.cameBack),
          'and only the first time',
        );
      }
      // (A viewing somebody started counts from its start.)
      if (whole && !wasWhole && was.activesOf(p).every((p) => p.recorded)) {
        check(has.isNotEmpty, 'the first time all of it is a finish');
        // One said by hand covers what is watched after it; a drop doesn't.
        // A viewing of both ends with the one who is behind.
        if (day != null &&
            !was.doneLast(p) &&
            !e.activesOf(p).any((x) => x.who.length > 1)) {
          check(
            _minus(has, had).isNotEmpty || had.contains(day),
            'one more, on its day',
          );
        }
      }
    }
    // Taken back at once, everything is as it was.
    if (all || r.nextInt(3) > 0) return;
    final x = which.single;
    if (was.watches.any(
          (w) => w.person == me && w.episode == x && w.day == day,
        ) ||
        day == null) {
      return;
    }
    final save = ops.all.length;
    final since = _since(me, x);
    if (since != day) return;
    // In a rewatch it goes back to before that began.
    if (e.activesOf(me).any((p) => p.started != null)) return;
    final others = {
      for (final p in _names.keys)
        if (p != me) p: _finishes(e, p),
    };
    ops.apply(
      (s) => unwatchChanges(s, show, people: [me], episodes: [x], since: since),
    );
    trail.add('${_names[me]} takes $x back from $since');
    check(ops.all.length > save, 'something is taken back');
    check(_same(_watches(was, me), _watches(e, me)), 'only that watch goes');
    // One somebody started for both is one viewing: it ends, and goes on, for
    // both.
    if (e.playthroughs.any((p) => p.started != null && p.who.length > 1)) {
      return;
    }
    check(
      _same(_finishes(was, me), _finishes(e, me)),
      'back as it was: ${_finishes(was, me)} and now ${_finishes(e, me)}',
    );
    for (final MapEntry(key: p, value: had) in others.entries) {
      check(_same(had, _finishes(e, p)), "the other one's finish stays");
    }
  }

  /// As the episode's menu does.
  String? _since(String me, String x) {
    return !s.ownEpisodes(e, me).contains(x)
        ? e.watches
              .where((w) => w.person == me && w.episode == x)
              .firstOrNull
              ?.day
        : s.viewingOf(e, me)?.sinceOf(me, x) ?? s.countedFrom(e, me, x);
  }

  void takeBack() {
    final me = r.nextBool() ? kim : dana;
    final mine = e.episodesWatched(me).toList()..sort();
    if (mine.isEmpty) return;
    final x = mine[r.nextInt(mine.length)];
    final was = e, since = _since(me, x);
    trail.add('${_names[me]} did not watch $x, from $since');
    ops.apply(
      (s) => unwatchChanges(s, show, people: [me], episodes: [x], since: since),
    );
    for (final p in _names.keys) {
      final had = _finishes(was, p), has = _finishes(e, p);
      if (p != me) {
        // A rewatch of both goes on for both.
        if (!was.playthroughs.any((x) => x.started != null)) {
          check(_same(had, has), "the other one's finish stays");
        }
      } else {
        check(
          has.length <= had.length ||
              // Without the episode it seemed to start again with, one
              // somebody started goes on from what they had seen.
              e.playthroughsOf(p).any((x) => x.watchedOut && x.started != null),
          'taking back makes no finish',
        );
        check(
          e
              .playthroughsOf(p)
              .every(
                (x) =>
                    !x.cameBack ||
                    had.contains(x.finished ?? 'unknown') ||
                    was.written.any((w) => w.finished == x.finished) ||
                    was.playthroughsOf(p).any((x) => x.cameBack),
              ),
          'nor one of a viewing that goes on: $had, $has',
        );
        if (e.watchedAllBy(p) == was.watchedAllBy(p) &&
            !was.playthroughs.any((p) => p.cameBack || p.started != null)) {
          check(has.length == had.length, 'still whole, still finished');
        }
      }
    }
  }

  void end() {
    final me = r.nextBool() ? kim : dana;
    final active = e.activesOf(me).firstOrNull;
    if (active == null && s.watchingOf(e, me) == null) return;
    final was = e, finish = r.nextInt(3) == 0;
    final stopped = s.stoppedWatching(e, me);
    // With two going the page says which.
    final named = active != null && (r.nextBool() || e.activesOf(me).length > 1)
        ? active.id
        : null;
    trail.add('${_names[me]} ${finish ? 'finishes' : 'drops'} it');
    ops.apply(
      (s) => finish
          ? finishChanges(s, show, person: me, date: now, playthroughId: named)
          : dropChanges(
              s,
              show,
              person: me,
              date: now,
              playthroughId: named,
              household: [kim, dana],
            ),
    );
    for (final p in _names.keys) {
      final had = _finishes(was, p), has = _finishes(e, p);
      // The other one, who has seen the new episodes already, was waiting for
      // this person in one viewing: it ends for them now.
      if (p != me &&
          was.watchedAllBy(p) &&
          was.activesOf(p).any((x) => x.involves(me))) {
        check(has.length >= had.length, "the other one's finish");
        continue;
      }
      check(_minus(had, has).isEmpty, 'what was finished stays: $had, $has');
      final added = _minus(has, had);
      check(
        added.isEmpty || finish && added.length == 1 && added.single == now,
        'no finish but the one asked for: $had, $has',
      );
      check(_same(_watches(was, p), _watches(e, p)), 'the watches stay');
      if (p == me) {
        check(
          finish
              ? has.contains(now)
              : _dropped(e, p).length == _dropped(was, p).length + 1,
          'and it ended',
        );
        if (was.activesOf(p).length > 1) continue;
        check(s.goingOf(e, p).isEmpty, 'it is not in progress any more');
        check(e.activesOf(p).isEmpty, 'nor waiting to be');
        final rows = [
          for (final q in mediaQueues)
            for (final b in s.view(p).backlog(q))
              if (b.run == null || !s.runDone(b.run!, e)) q,
        ];
        check(
          rows.length == rows.toSet().length || s.runs.length > 1,
          'one row in a backlog: $rows',
        );
        // (Hidden while the other one plays it, and once both have seen all.)
        // (Nor does a day tell a drop from a finish on it.)
        final hidden =
            was.watchedAllBy(p) ||
            _finishes(was, p).contains(now) ||
            e.activesOf(p == kim ? dana : kim).isNotEmpty;
        check(
          finish || stopped || hidden || rows.isNotEmpty,
          'it waits in a backlog',
        );
      }
    }
  }

  /// Watched all of it, then one of it wasn't.
  void all() {
    final me = r.nextBool() ? kim : dana;
    final was = e;
    if (was.watchedAllBy(me) || s.passOf(was, me) != null) return;
    // One somebody started, of unknown days, passes for a rewatch.
    if (was.playthroughs.any((p) => p.active && p.started != null)) return;
    // A plan of someone who has finished it is a rewatch: said by hand.
    if (was.plannedOf(me) != null) return;
    final going = was.activeOf(me);
    final who = going?.who ?? (r.nextInt(3) == 0 ? [kim, dana] : [me]);
    final lacking = [
      for (var i = 0; i < episodes; i++)
        if (!was.hasWatched(me, id(i))) id(i),
    ];
    trail.add('${_names[me]} saw all of it for ${who.map((p) => _names[p])}');
    ops.apply(
      (s) => watchedAllChanges(
        s,
        show,
        person: me,
        who: who,
        date: now,
        episodes: [
          for (var i = 0; i < episodes; i++)
            if (who.any((p) => !was.hasWatched(p, id(i)))) id(i),
        ],
      ),
    );
    for (final p in _names.keys) {
      final had = _finishes(was, p), has = _finishes(e, p);
      check(_minus(had, has).isEmpty, 'an earlier finish stays: $had, $has');
      check(
        who.contains(p)
            ? has.contains(now) && has.length <= had.length + 1
            : _same(had, has),
        'one finish, for whom it was said: $had, $has',
      );
    }
    if (r.nextBool()) return;
    final since = _since(me, lacking.last);
    trail.add('${_names[me]} takes ${lacking.last} back');
    ops.apply(
      (s) => unwatchChanges(
        s,
        show,
        people: [me],
        episodes: [lacking.last],
        since: since,
      ),
    );
    if (_finishes(was, me).contains(now)) return;
    check(
      _same(_finishes(was, me), _finishes(e, me)),
      'back as it was: ${_finishes(was, me)}, ${_finishes(e, me)}',
    );
  }

  void plan() {
    final me = r.nextBool() ? kim : dana;
    if (!e.finishedBy(me) || !e.doneLast(me)) return;
    if (e.activesOf(me).isNotEmpty) return;
    // Another day than what was watched before.
    day += 5;
    final was = e, who = r.nextInt(3) == 0 ? [kim, dana] : [me];
    trail.add('${_names[me]} plans it for ${who.map((p) => _names[p])}');
    ops.apply(
      (s) => [
        planChange(s, show, person: me, who: who),
        ...replayRowChanges(s, show, person: me, who: who, today: now),
      ],
    );
    for (final p in _names.keys) {
      check(_same(_finishes(was, p), _finishes(e, p)), 'a plan ends nothing');
    }
  }

  void restart() {
    final me = r.nextBool() ? kim : dana;
    final was = e;
    // The day it was watched or finished, a start says nothing.
    if (was.lastWatch(me) == now || _finishes(was, me).contains(now)) return;
    trail.add('${_names[me]} starts it');
    ops.apply((s) => startChanges(s, show, person: me, started: now));
    for (final p in _names.keys) {
      check(
        _minus(_finishes(was, p), _finishes(e, p)).isEmpty,
        'Start keeps a finish',
      );
    }
  }
}

extension on MediaEntry {
  MediaPlaythrough? rewatchOf0(MediaState s, String person) =>
      s.rewatchOf(this, person);
}

void main() {
  group('a finish', () {
    void grow(MediaOps ops, String show, int episodes) => ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          show,
          source: 'example',
          auto: {'episodes': episodes},
        ),
      ],
    );
    (MediaOps, String) shelf(int episodes, [Map<String, Object?>? watches]) {
      final ops = MediaOps(today: _today);
      return (
        ops,
        ops.add(
          'Reed Street',
          type: 'Show',
          auto: {'episodes': episodes, 'watches': ?watches},
        ),
      );
    }

    void mark(
      MediaOps ops,
      String show,
      String episode,
      String? day, [
      List<String> who = const [kim],
    ]) => ops.apply(
      (s) => watchChanges(
        s,
        show,
        person: who.first,
        who: who,
        episodes: [episode],
        day: day,
      ),
    );
    void not(MediaOps ops, String show, String episode, String person) =>
        ops.apply(
          (s) => unwatchChanges(s, show, people: [person], episodes: [episode]),
        );
    List<(String, String?)> plays(MediaOps ops, String show) => [
      for (final p in ops.state.entries[show]!.playthroughs)
        (p.state, p.finished),
    ];

    test('of a viewing somebody started stays when what came after is '
        'dropped, whoever recorded it', () {
      for (final source in [true, false]) {
        final (ops, show) = shelf(2);
        ops.apply(
          (s) => startChanges(s, show, person: kim, started: '2026-05-01'),
        );
        if (source) {
          ops.apply(
            (s) => [
              ?autoEntryChange(
                s,
                show,
                source: 'server',
                auto: {
                  'watches': watchesOf({kim: 2}, day: '2026-06-01'),
                },
              ),
            ],
          );
        } else {
          mark(ops, show, 's1e1', '2026-05-01');
          mark(ops, show, 's1e2', '2026-06-01');
        }
        grow(ops, show, 4);
        expect(plays(ops, show), [('inProgress', '2026-06-01')]);
        mark(ops, show, 's1e3', '2026-12-10');
        ops.apply((s) => dropChanges(s, show, person: kim, date: _today));
        final [june, now] = ops.state.entries[show]!.playthroughs;
        expect(
          (june.state, june.started, june.finished),
          ('finished', '2026-05-01', '2026-06-01'),
        );
        expect(
          (now.state, now.started, now.finished),
          ('dropped', null, _today),
        );
      }
    });

    test('stays with a new start, and when that is dropped', () {
      final (ops, show) = shelf(1);
      mark(ops, show, 's1e1', '2026-06-01');
      grow(ops, show, 3);
      ops.apply(
        (s) => startChanges(s, show, person: kim, started: '2026-12-01'),
      );
      expect(plays(ops, show), [('inProgress', '2026-06-01')]);
      ops.apply((s) => dropChanges(s, show, person: kim, date: _today));
      final [june, now] = ops.state.entries[show]!.playthroughs;
      expect((june.started, june.finished), (null, '2026-06-01'));
      expect((now.started, now.finished), ('2026-12-01', _today));
    });

    test('is one when two devices recorded it', () {
      final (ops, show) = shelf(1);
      for (var i = 0; i < 2; i++) {
        ops.apply(
          (s) => [
            playthroughChange(s, show, {
              'id': newMediaId(),
              'state': 'inProgress',
              'who': [kim],
              'watchers': <String>[],
              'finished': '2026-06-01',
              'level': 'Watched',
            }),
          ],
        );
      }
      ops.apply((s) => dropChanges(s, show, person: kim, date: _today));
      expect(plays(ops, show), [
        ('finished', '2026-06-01'),
        ('dropped', _today),
      ]);
    });

    test('stays when a new episode is taken back; goes with the watch that '
        'made it', () {
      final (ops, show) = shelf(1);
      mark(ops, show, 's1e1', '2026-06-01', [kim, dana]);
      grow(ops, show, 2);
      mark(ops, show, 's1e2', _today, [kim, dana]);
      expect(plays(ops, show), [('finished', _today)]);
      // Kim's last one was a wrong tap: June is still hers, today is Dana's.
      not(ops, show, 's1e2', kim);
      expect(
        [
          for (final p in ops.state.entries[show]!.playthroughs)
            (p.who.single, p.state, p.finished),
        ],
        unorderedEquals([
          (kim, 'inProgress', '2026-06-01'),
          (dana, 'finished', _today),
        ]),
      );
      not(ops, show, 's1e1', kim);
      expect(ops.state.entries[show]!.playthroughsOf(kim), isEmpty);
      expect(ops.state.view(dana).finished, hasLength(1));
    });

    test('goes with an episode it needs, whichever was marked last', () {
      final (ops, show) = shelf(2);
      mark(ops, show, 's1e1', _today);
      mark(ops, show, 's1e2', '2026-12-15');
      expect(plays(ops, show), [('finished', _today)]);
      final (other, same) = shelf(2);
      mark(other, same, 's1e1', _today);
      mark(other, same, 's1e2', '2026-12-15');
      not(ops, show, 's1e1', kim);
      not(other, same, 's1e2', kim);
      expect([...plays(ops, show), ...plays(other, same)], isEmpty);
    });

    test('of a season goes with a watch taken back on its show', () {
      final ops = MediaOps(today: _today);
      final show = ops.add(
        'Reed Street',
        type: 'Show',
        auto: {
          'episodes': 2,
          'ids': {'tmdb': 'tv:7'},
        },
      );
      final season = ops.add(
        'Reed Street: Season 1',
        type: 'Season',
        auto: {
          'episodes': 1,
          'ids': {'tmdb': 'tv/7/season/1'},
        },
      );
      mark(ops, season, 's1e1', _today);
      expect(plays(ops, season), [('finished', _today)]);
      not(ops, show, 's1e1', kim);
      expect(plays(ops, season), isEmpty);
    });

    test('said by hand stays when an episode is taken back', () {
      final (ops, show) = shelf(1);
      ops.apply((s) => finishChanges(s, show, person: kim, date: _today));
      mark(ops, show, 's1e1', _today);
      not(ops, show, 's1e1', kim);
      expect(plays(ops, show), [('finished', _today)]);
    });

    test(
      'keeps its day when an episode of an unknown day is watched again',
      () {
        final (ops, show) = shelf(2, {mediaWatchKey(kim, null, 's1e1'): true});
        mark(ops, show, 's1e2', '2026-06-01');
        mark(ops, show, 's1e1', _today);
        expect(plays(ops, show), [('finished', '2026-06-01')]);
      },
    );

    test('stays beside Watched all of it, and when that is taken back', () {
      final (ops, show) = shelf(1);
      mark(ops, show, 's1e1', '2026-06-01');
      grow(ops, show, 2);
      ops.apply(
        (s) => watchedAllChanges(
          s,
          show,
          person: kim,
          who: [kim],
          date: _today,
          episodes: ['s1e2'],
        ),
      );
      expect(plays(ops, show), [
        ('finished', '2026-06-01'),
        ('finished', _today),
      ]);
      not(ops, show, 's1e2', kim);
      expect(plays(ops, show), [('finished', '2026-06-01')]);
    });

    test('of one alone, when a plan is for both and the other is behind', () {
      final (ops, show) = shelf(1);
      ops.apply(
        (s) => [
          planChange(s, show, person: kim, who: [kim, dana]),
        ],
      );
      mark(ops, show, 's1e1', _today);
      expect(ops.state.view(kim).finished, hasLength(1));
      expect(ops.state.view(dana).finished, isEmpty);
    });

    test('after a drop is recorded when the rest is watched, for each; the '
        'show is done then', () {
      for (final both in [false, true]) {
        final who = [kim, if (both) dana];
        final (ops, show) = shelf(1);
        mark(ops, show, 's1e1', '2026-06-01', who);
        grow(ops, show, 3);
        mark(ops, show, 's1e2', '2026-12-10', who);
        ops.apply(
          (s) => dropChanges(
            s,
            show,
            person: kim,
            date: '2026-12-11',
            household: [kim, dana],
          ),
        );
        for (final p in who) {
          final queue = both ? 'Together' : 'Solo';
          expect(ops.state.view(p).backlog(queue), hasLength(1));
        }
        for (final p in who) {
          mark(ops, show, 's1e3', _today, [p]);
          expect(
            [
              for (final r in ops.state.view(p).finished)
                r.playthrough.finished,
            ],
            [_today, '2026-06-01'],
          );
        }
        for (final p in who) {
          for (final q in mediaQueues) {
            expect(ops.state.view(p).backlog(q), isEmpty);
          }
        }
      }
    });

    test('that came back leaves a list from before it: the drop needs a '
        'place', () {
      final (ops, show) = shelf(2, watchesOf({kim: 2}, day: '2020-01-01'));
      final list = newMediaId(), run = newMediaId();
      ops.apply(
        (s) => [
          listChange(list, values: {'name': 'Again', 'kind': 'Other'}),
          listChange(
            list,
            members: [
              {'entry': show, 'in': true},
            ],
          ),
        ],
      );
      ops.apply(
        (s) => [
          runChange(
            run,
            values: {
              'list': list,
              'person': kim,
              'queue': 'Solo',
              'scope': 'all',
              'since': '2026-12-01',
            },
          ),
          queueAddChange(s, kim, 'Solo', run, kind: 'run'),
        ],
      );
      ops.apply(
        (s) => watchedAllChanges(
          s,
          show,
          person: kim,
          who: [kim],
          date: '2026-12-05',
          episodes: [],
        ),
      );
      grow(ops, show, 4);
      mark(ops, show, 's1e1', '2026-12-10');
      ops.apply((s) => dropChanges(s, show, person: kim, date: _today));
      final rows = ops.state.view(kim).backlog('Solo');
      expect(rows.where((r) => r.entry?.id == show), hasLength(1));
    });

    test('of Watched all of it goes when one of it is taken back, also beside '
        'one from before', () {
      final (ops, show) = shelf(3, watchesOf({kim: 1}, day: '2026-06-01'));
      ops.apply((s) => finishChanges(s, show, person: kim, date: '2026-06-01'));
      ops.apply(
        (s) => watchedAllChanges(
          s,
          show,
          person: kim,
          who: [kim, dana],
          date: _today,
          episodes: ['s1e1', 's1e2', 's1e3'],
        ),
      );
      expect(ops.state.view(kim).finished, hasLength(2));
      not(ops, show, 's1e3', kim);
      expect(
        ops.state.view(kim).finished.single.playthrough.finished,
        '2026-06-01',
      );
      expect(ops.state.view(dana).finished.single.playthrough.finished, _today);
    });

    test('stays beside Watched all of it, also of an episode tapped wrongly '
        'before', () {
      final (ops, show) = shelf(1);
      mark(ops, show, 's1e1', '2026-06-01');
      grow(ops, show, 2);
      mark(ops, show, 's1e2', '2026-12-10');
      not(ops, show, 's1e2', kim);
      ops.apply(
        (s) => watchedAllChanges(
          s,
          show,
          person: kim,
          who: [kim],
          date: _today,
          episodes: ['s1e2'],
        ),
      );
      expect(plays(ops, show), [
        ('finished', '2026-06-01'),
        ('finished', _today),
      ]);
    });

    test('of Watched all of it with someone is one more for them too', () {
      final (ops, show) = shelf(1);
      mark(ops, show, 's1e1', '2026-06-01');
      grow(ops, show, 3);
      mark(ops, show, 's1e2', '2026-12-09');
      ops.apply(
        (s) => watchedAllChanges(
          s,
          show,
          person: dana,
          who: [dana, kim],
          date: _today,
          episodes: ['s1e1', 's1e2', 's1e3'],
        ),
      );
      expect(
        [for (final r in ops.state.view(kim).finished) r.playthrough.finished],
        [_today, '2026-06-01'],
      );
      expect(ops.state.view(dana).finished, hasLength(1));
    });

    test('goes with its watch also when a rewatch was planned meanwhile', () {
      final (ops, show) = shelf(1);
      mark(ops, show, 's1e1', _today);
      ops.apply((s) => [planChange(s, show, person: kim)]);
      not(ops, show, 's1e1', kim);
      expect(plays(ops, show), [('planned', null)]);
    });

    test('taken back leaves a plan its company and goal', () {
      final (ops, show) = shelf(1);
      ops.apply((s) => [planChange(s, show, person: kim, withText: 'Robin')]);
      mark(ops, show, 's1e1', _today);
      not(ops, show, 's1e1', kim);
      final p = ops.state.entries[show]!.playthroughs.single;
      expect((p.state, p.withText, p.finished), ('inProgress', 'Robin', null));
    });

    test('stays when another device had started the show', () {
      final (ops, show) = shelf(1);
      final base = ops.state;
      final a = watchChanges(
        base,
        show,
        person: kim,
        episodes: ['s1e1'],
        day: '2026-06-01',
      );
      final b = startChanges(base, show, person: kim, started: '2026-06-02');
      ops.apply((_) => a);
      // As it was written there, without knowing of the other.
      for (final (i, c) in b.indexed) {
        ops.op(writerB, 5000 + i, c.family, c.subject, c.value);
      }
      grow(ops, show, 2);
      ops.apply((s) => dropChanges(s, show, person: kim, date: _today));
      expect(plays(ops, show), [
        ('finished', '2026-06-01'),
        ('dropped', _today),
      ]);
    });

    test('of a started viewing is stored with its last episode: the show can '
        'grow on another device, and Undo takes both', () {
      final (ops, show) = shelf(1);
      ops.apply(
        (s) => startChanges(s, show, person: kim, started: '2026-05-01'),
      );
      final base = ops.state;
      final more = [
        autoEntryChange(base, show, source: 'example', auto: {'episodes': 2})!,
      ];
      mark(ops, show, 's1e1', '2026-06-01');
      final marked = ops.state;
      expect(
        settleWatchedOut(marked, more),
        hasLength(1),
        reason: 'nothing left to store when it grows',
      );
      ops.apply((_) => settleWatchedOut(base, more), writer: writerB);
      expect(plays(ops, show), [('inProgress', '2026-06-01')]);
    });

    test('of a rewatch goes with the episode taken back, whatever was seen '
        'before', () {
      for (final planned in [true, false]) {
        for (final finish in [true, false]) {
          for (final before in ['2026-06-01', null]) {
            final (ops, show) = shelf(2, {
              for (final x in ['s1e1', 's1e2'])
                mediaWatchKey(kim, before, x): true,
            });
            ops.apply(
              (s) => finishChanges(s, show, person: kim, date: '2026-06-01'),
            );
            ops.apply(
              (s) => planned
                  ? [planChange(s, show, person: kim)]
                  : startChanges(s, show, person: kim, started: '2026-12-10'),
            );
            mark(ops, show, 's1e1', '2026-12-10');
            mark(ops, show, 's1e2', '2026-12-12');
            expect(ops.state.view(kim).finished, hasLength(2));
            ops.apply(
              (s) => unwatchChanges(
                s,
                show,
                people: [kim],
                episodes: ['s1e2'],
                since: '2026-12-10',
              ),
            );
            expect(plays(ops, show), [
              ('finished', '2026-06-01'),
              ('inProgress', null),
            ]);
            ops.apply(
              (s) => finish
                  ? finishChanges(s, show, person: kim, date: _today)
                  : dropChanges(s, show, person: kim, date: _today),
            );
            expect(plays(ops, show), [
              ('finished', '2026-06-01'),
              (finish ? 'finished' : 'dropped', _today),
            ]);
          }
        }
      }
    });

    test('of a rewatch of both waits for the one who has not got there', () {
      final (ops, show) = shelf(2, {
        for (final x in ['s1e1', 's1e2'])
          mediaWatchKey(dana, '2020-01-01', x): true,
        mediaWatchKey(kim, '2020-01-01', 's1e1'): true,
      });
      ops.apply(
        (s) => startChanges(
          s,
          show,
          person: kim,
          who: [kim, dana],
          started: '2026-12-10',
        ),
      );
      // Again from the start: the last one is still to come for Dana.
      mark(ops, show, 's1e1', '2026-12-11', [kim, dana]);
      mark(ops, show, 's1e2', '2026-12-12', [kim]);
      expect(plays(ops, show), [('inProgress', null)]);
      mark(ops, show, 's1e2', _today, [dana]);
      expect(plays(ops, show), [('finished', _today)]);
    });

    test('of one alone leaves a dropped show in Together, until both have '
        'seen it', () {
      for (final hand in [true, false]) {
        final (ops, show) = shelf(1);
        ops.apply(
          (s) => [
            queueAddChange(
              s,
              kim,
              'Together',
              show,
              kind: 'entry',
              household: [kim, dana],
            ),
          ],
        );
        mark(ops, show, 's1e1', '2026-06-01');
        if (hand) {
          ops.apply(
            (s) => finishChanges(s, show, person: dana, date: '2026-06-02'),
          );
        }
        grow(ops, show, 3);
        if (!hand) {
          for (final x in ['s1e1', 's1e2', 's1e3']) {
            mark(ops, show, x, '2026-12-01', [dana]);
          }
        }
        List<int> rows() => [
          for (final p in [kim, dana])
            ops.state.view(p).backlog('Together').length,
        ];
        mark(ops, show, 's1e2', '2026-12-10');
        ops.apply((s) => dropChanges(s, show, person: kim, date: '2026-12-11'));
        expect(rows(), [1, 1]);
        mark(ops, show, 's1e3', _today);
        expect(rows(), [0, 0]);
      }
    });

    test('of a dropped show a source then has seen whole leaves no row', () {
      final (ops, show) = shelf(2);
      mark(ops, show, 's1e1', '2026-12-01', [kim, dana]);
      ops.apply(
        (s) => [
          queueAddChange(
            s,
            kim,
            'Together',
            show,
            kind: 'entry',
            household: [kim, dana],
          ),
        ],
      );
      ops.apply(
        (s) => [
          playthroughChange(s, show, {
            'id': newMediaId(),
            'state': 'dropped',
            'who': [kim, dana],
            'watchers': <String>[],
            'finished': '2026-12-10',
          }),
        ],
      );
      expect(ops.state.view(kim).backlog('Together'), hasLength(1));
      ops.apply(
        (s) => [
          ?autoEntryChange(
            s,
            show,
            source: 'server',
            auto: {
              'watches': {
                for (final p in [kim, dana])
                  mediaWatchKey(p, '2026-12-09', 's1e2'): true,
              },
            },
          ),
        ],
      );
      for (final p in [kim, dana]) {
        expect(ops.state.view(p).backlog('Together'), isEmpty);
      }
    });

    test('of a rewatch a row waited for leaves the row when what came after '
        'is dropped', () {
      for (final who in [
        [kim],
        [kim, dana],
      ]) {
        final queue = who.length > 1 ? 'Together' : 'Solo';
        final (ops, show) = shelf(1);
        mark(ops, show, 's1e1', '2026-06-01', who);
        ops.apply(
          (s) => [
            planChange(s, show, person: kim, who: who),
            queueAddChange(
              s,
              kim,
              queue,
              show,
              kind: 'entry',
              since: '2026-12-01',
              household: [kim, dana],
            ),
          ],
        );
        mark(ops, show, 's1e1', '2026-12-05', who);
        for (final p in who) {
          expect(ops.state.view(p).backlog(queue), isEmpty);
        }
        grow(ops, show, 2);
        ops.apply((s) => dropChanges(s, show, person: kim, date: _today));
        for (final p in who) {
          expect(ops.state.view(p).backlog(queue), hasLength(1));
          expect(
            [
              for (final r in ops.state.view(p).finished)
                r.playthrough.finished,
            ],
            ['2026-12-05', '2026-06-01'],
          );
        }
        mark(ops, show, 's1e2', '2026-12-17', who);
        for (final p in who) {
          expect(ops.state.view(p).backlog(queue), isEmpty);
          expect(ops.state.view(p).finished, hasLength(3));
        }
      }
    });

    test('of a viewing begun partway, for the one who is ahead', () {
      final (ops, show) = shelf(2, {
        for (final p in [kim, dana])
          mediaWatchKey(p, '2026-05-01', 's1e1'): true,
      });
      ops.apply(
        (s) => startChanges(
          s,
          show,
          person: kim,
          who: [kim, dana],
          started: '2026-05-20',
        ),
      );
      mark(ops, show, 's1e2', '2026-06-01', [kim, dana]);
      grow(ops, show, 3);
      mark(ops, show, 's1e3', '2026-12-10', [dana]);
      final id = ops.state.entries[show]!.playthroughs.single.id;
      final before = ops.state;
      for (final edit in [false, true]) {
        final after = MediaOps(today: _today)..all.addAll(ops.all);
        for (final (i, c) in settleWatchedOut(
          before,
          edit
              ? editPlaythroughChanges(before, show, {
                  'id': id,
                  'state': 'dropped',
                })
              : dropChanges(
                  before,
                  show,
                  person: kim,
                  date: _today,
                  household: [kim, dana],
                ),
        ).indexed) {
          after.op(writerB, 9000 + i, c.family, c.subject, c.value);
        }
        final v = after.state.view(dana);
        expect(
          [for (final r in v.finished) r.playthrough.finished],
          ['2026-12-10', '2026-06-01'],
        );
        expect([...v.inProgress, ...v.dropped], isEmpty);
        expect(after.state.view(kim).dropped, hasLength(1));
        if (!edit) {
          expect(after.state.view(kim).backlog('Together'), hasLength(1));
        }
      }
    });

    test('is for someone who dropped it and planned it anew, when the other '
        'marks the rest for both', () {
      final (ops, show) = shelf(1);
      mark(ops, show, 's1e1', '2026-06-01', [kim, dana]);
      grow(ops, show, 2);
      ops.apply((s) => dropChanges(s, show, person: kim, date: '2026-12-08'));
      ops.apply((s) => [planChange(s, show, person: dana)]);
      mark(ops, show, 's1e2', '2026-12-10', [kim, dana]);
      for (final p in [kim, dana]) {
        expect(
          [for (final r in ops.state.view(p).finished) r.playthrough.finished],
          ['2026-12-10', '2026-06-01'],
        );
      }
    });

    test('of both from long ago keeps the shared row away when one drops a '
        'rewatch alone', () {
      final (ops, show) = shelf(3);
      ops.apply(
        (s) => [
          queueAddChange(
            s,
            kim,
            'Together',
            show,
            kind: 'entry',
            household: [kim, dana],
          ),
        ],
      );
      for (final p in [kim, dana]) {
        ops.apply((s) => finishChanges(s, show, person: p, date: '2020-01-01'));
      }
      ops.apply((s) => [planChange(s, show, person: kim)]);
      mark(ops, show, 's1e1', '2026-12-10');
      ops.apply((s) => dropChanges(s, show, person: kim, date: _today));
      expect(ops.state.view(dana).backlog('Together'), isEmpty);
    });

    test('is of the day it was said when the rest has none, not of the one '
        'before', () {
      final (ops, show) = shelf(1);
      mark(ops, show, 's1e1', '2026-06-01');
      grow(ops, show, 2);
      ops.apply((s) => dropChanges(s, show, person: kim, date: '2026-12-11'));
      mark(ops, show, 's1e2', null);
      expect(
        [for (final r in ops.state.view(kim).finished) r.playthrough.finished],
        [_today, '2026-06-01'],
      );
      expect(ops.state.view(kim).backlog('Solo'), isEmpty);
      not(ops, show, 's1e2', kim);
      expect(
        ops.state.view(kim).finished.single.playthrough.finished,
        '2026-06-01',
      );
    });

    test('is for the one who has seen it all when the other drops it', () {
      for (final started in [true, false]) {
        final (ops, show) = shelf(started ? 3 : 1);
        if (started) {
          ops.apply(
            (s) => startChanges(
              s,
              show,
              person: kim,
              who: [kim, dana],
              started: '2026-06-01',
            ),
          );
        }
        mark(ops, show, 's1e1', '2026-06-01', [kim, dana]);
        if (!started) grow(ops, show, 3);
        mark(ops, show, 's1e2', '2026-12-09', [kim, dana]);
        mark(ops, show, 's1e3', '2026-12-10', [dana]);
        ops.apply(
          (s) => dropChanges(
            s,
            show,
            person: kim,
            date: _today,
            household: [kim, dana],
          ),
        );
        List<String?> ended(List<MediaFinishedRow> rows) => [
          for (final r in rows) r.playthrough.finished,
        ];
        final (k, d) = (ops.state.view(kim), ops.state.view(dana));
        expect(ended(k.dropped), [_today]);
        expect(ended(k.finished), [if (!started) '2026-06-01']);
        expect(d.dropped, isEmpty);
        expect(ended(d.finished), ['2026-12-10', if (!started) '2026-06-01']);
        expect(k.backlog('Together'), hasLength(1));
      }
    });

    test('is for whoever has seen it all when the editor says Dropped', () {
      for (final ahead in [kim, dana]) {
        final (ops, show) = shelf(1);
        mark(ops, show, 's1e1', '2026-06-01', [kim, dana]);
        grow(ops, show, 2);
        mark(ops, show, 's1e2', '2026-12-10', [ahead]);
        final id = ops.state.entries[show]!.playthroughs.single.id;
        ops.apply(
          (s) =>
              editPlaythroughChanges(s, show, {'id': id, 'state': 'dropped'}),
        );
        for (final p in [kim, dana]) {
          final v = ops.state.view(p);
          expect(v.finished, hasLength(p == ahead ? 2 : 1));
          expect(v.dropped, hasLength(p == ahead ? 0 : 1));
        }
      }
    });

    test('of both, started again since: the show waits in Together when one '
        'drops it and the other has seen it all', () {
      final (ops, show) = shelf(1);
      ops.apply(
        (s) =>
            queueEntryChanges(s, kim, 'Together', show, household: [kim, dana]),
      );
      mark(ops, show, 's1e1', '2026-06-01', [kim, dana]);
      grow(ops, show, 3);
      ops.apply(
        (s) => startChanges(
          s,
          show,
          person: kim,
          who: [kim, dana],
          started: '2026-12-08',
        ),
      );
      mark(ops, show, 's1e2', '2026-12-09', [kim, dana]);
      mark(ops, show, 's1e3', '2026-12-10', [dana]);
      ops.apply((s) => dropChanges(s, show, person: kim, date: _today));
      expect(ops.state.view(kim).backlog('Together'), hasLength(1));
      mark(ops, show, 's1e3', _today);
      expect(ops.state.view(kim).backlog('Together'), isEmpty);
    });

    test('is for nobody when the editor says Dropped of an Ongoing viewing a '
        'source has seen whole', () {
      final (ops, show) = shelf(1);
      mark(ops, show, 's1e1', '2026-06-01', [kim, dana]);
      grow(ops, show, 2);
      final id = ops.state.entries[show]!.playthroughs.single.id;
      ops.apply(
        (s) => editPlaythroughChanges(s, show, {'id': id, 'state': 'ongoing'}),
      );
      ops.apply(
        (s) => [
          autoEntryChange(
            s,
            show,
            source: 'example',
            auto: {
              'watches': {
                for (final p in [kim, dana])
                  mediaWatchKey(p, '2026-12-10', 's1e2'): true,
              },
            },
          )!,
        ],
      );
      ops.apply(
        (s) => editPlaythroughChanges(s, show, {'id': id, 'state': 'dropped'}),
      );
      expect(plays(ops, show), [
        ('finished', '2026-06-01'),
        ('dropped', _today),
      ]);
      expect(ops.state.entries[show]!.playthroughs.last.who, [kim, dana]);
    });

    test('is none in a dropped viewing said to be going again', () {
      final (ops, show) = shelf(3);
      mark(ops, show, 's1e1', '2026-12-01');
      ops.apply((s) => dropChanges(s, show, person: kim, date: '2026-12-02'));
      final id = ops.state.entries[show]!.playthroughs.single.id;
      ops.apply(
        (s) =>
            editPlaythroughChanges(s, show, {'id': id, 'state': 'inProgress'}),
      );
      ops.apply((s) => dropChanges(s, show, person: kim, date: _today));
      expect(plays(ops, show), [('dropped', _today)]);
    });

    test('an edit keeps: a rating, or Dropped in the editor', () {
      final (ops, show) = shelf(1);
      mark(ops, show, 's1e1', '2026-06-01');
      final id = ops.state.entries[show]!.playthroughs.single.id;
      grow(ops, show, 2);
      ops.apply(
        (s) => editPlaythroughChanges(s, show, {'id': id, 'state': 'dropped'}),
      );
      expect(plays(ops, show), [
        ('finished', '2026-06-01'),
        ('dropped', _today),
      ]);
      // Said to be going after all, then dropped: that is no finish.
      final (back, other) = shelf(2);
      back.apply((s) => finishChanges(s, other, person: kim, date: _today));
      final it = back.state.entries[other]!.playthroughs.single.id;
      back.apply(
        (s) => editPlaythroughChanges(s, other, {
          'id': it,
          'state': 'inProgress',
          'finished': null,
        }),
      );
      back.apply((s) => dropChanges(s, other, person: kim, date: _today));
      expect(plays(back, other), [('dropped', _today)]);
    });

    testWidgets('an edit in the dialog keeps: a viewing that goes on', (
      tester,
    ) async {
      final (ops, show) = shelf(1);
      mark(ops, show, 's1e1', '2026-06-01');
      grow(ops, show, 2);
      Map<String, Object?>? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => saved = await showDialog(
                context: context,
                builder: (_) => MediaPlaythroughDialog(
                  title: 'Reed Street',
                  watch: true,
                  playthrough: ops.state.entries[show]!.playthroughs.single,
                  people: const {kim: 'Kim', dana: 'Dana'},
                  slots: const [],
                  today: _today,
                ),
              ),
              child: const Text('Edit'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('media-pt-with')),
        'Robin',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(saved!['with'], 'Robin');
      expect(saved, isNot(contains('finished')));
    });

    test('is no matter of games: a game going on after its credits is one '
        'playthrough', () {
      final ops = MediaOps(today: _today);
      final game = ops.add('Harbor Lights');
      ops.apply((s) => startChanges(s, game, person: kim));
      ops.apply(
        (s) => [
          playthroughChange(s, game, {
            'id': s.entries[game]!.playthroughs.single.id,
            'level': 'Credits',
          }),
        ],
      );
      ops.apply((s) => dropChanges(s, game, person: kim, date: _today));
      expect(plays(ops, game), [('dropped', _today)]);
    });
  });

  test('random taps: no finish is lost, none is made up', () {
    final houses = int.parse(
      Platform.environment['TANDEMLOG_RANDOM_HOUSEHOLDS'] ?? '150',
    );
    var failed = 0;
    final kinds = <String, int>{};
    for (var seed = 0; seed < houses; seed++) {
      final h = _House(Random(seed));
      h.trail.insert(0, 'household $seed');
      try {
        for (var step = 0; step < 18; step++) {
          switch (h.r.nextInt(16)) {
            case 0:
              if (h.episodes < 12) h.grow();
            case 1 || 2:
              h.takeBack();
            case 3 || 4:
              h.end();
            case 5:
              switch (h.r.nextInt(4)) {
                case 0:
                  h.restart();
                case 1:
                  if (h.day < 25) h.plan();
                default:
                  h.all();
              }
            default:
              h.mark();
          }
        }
      } on TestFailure catch (f) {
        failed++;
        final k = f.message!.split('\n').first.split(':').first;
        if (kinds.update(k, (n) => n + 1, ifAbsent: () => 1) == 1) {
          // ignore: avoid_print
          print(f.message);
        }
      }
    }
    expect(failed, 0, reason: '$kinds');
  }, timeout: const Timeout(Duration(minutes: 10)));
}
