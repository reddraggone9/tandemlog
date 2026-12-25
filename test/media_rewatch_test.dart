import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';

// A rewatch counts its own episodes (rc.8, approved proposal 2026-12-14:
// "rewatch counts episodes since its start"; Start→Solo on a watched show
// read "18 of 18 episodes": "if I just hit start I probably don't want to be
// finished already"). Invented household (Kim, Dana) and titles.

/// A watched-through show (8 episodes, tmdb tv:41) with Episode entries 1–5.
(MediaOps, String, List<String>) _watchedShow() {
  final ops = MediaOps(today: '2026-12-16');
  final show = ops.add(
    'Tin Lantern',
    type: 'Show',
    auto: {
      'episodes': 8,
      'watches': watchesOf({kim: 8}),
      'ids': {'tmdb': 'tv:41'},
    },
    source: 'jelly',
  );
  final eps = [
    for (var n = 1; n <= 5; n++)
      ops.add(
        'Tin Lantern S1E$n',
        type: 'Episode',
        auto: {
          'ids': {'tmdb': 'tv/41/season/1/episode/$n'},
        },
        source: 'jelly',
      ),
  ];
  return (ops, show, eps);
}

void _played(MediaOps ops, String ep, String date) => ops.apply(
  (s) => [
    autoEntryChange(
      s,
      ep,
      source: 'jelly',
      auto: {
        'watches': watchesOf({kim: 1}, day: date, whole: true),
      },
    )!,
  ],
);

List<String> _e(int from, int to) => [for (var n = from; n <= to; n++) 's1e$n'];

void main() {
  test('format: no count of what was watched exists', () {
    final (ops, show, _) = _watchedShow();
    final id = newMediaId();
    expect(
      () => validateMediaValue('playthrough.edit', show, mediaSpace, {
        'playthrough': {'id': id, 'episodes': 3},
      }),
      throwsFormatException,
    );
    for (final (family, layer) in [
      (
        'entry.edit',
        {
          'manual': {
            'watched': {kim: 3},
          },
        },
      ),
      (
        'entry.auto',
        {
          'source': 'jelly',
          'auto': {
            'watched': {kim: 3},
          },
        },
      ),
    ]) {
      expect(
        () => validateMediaValue(family, show, mediaSpace, layer),
        throwsFormatException,
        reason: family,
      );
    }
    expect(ops.state.entries[show]!.watched, {kim: 8});
  });

  test('a planned rewatch starts at 0, not at all of it; marking an episode '
      'starts it, recorded episodes after its start count, the last one '
      'finishes it', () {
    final (ops, show, eps) = _watchedShow();
    // Watched before the rewatch: never counts for it.
    _played(ops, eps[0], '2026-11-01');
    ops.apply((s) => [planChange(s, show, person: kim)]);
    var s = ops.state;
    var e = s.entries[show]!;
    expect(s.rewatchOf(e, kim)?.state, 'planned');
    expect(s.watchedNow(e, kim)?.watched, 0);
    expect(s.episodeEntriesOf(e), hasLength(5));
    ops.apply(
      (s) => watchChanges(
        s,
        show,
        person: kim,
        episodes: _e(1, 2),
        day: '2026-12-16',
      ),
    );
    s = ops.state;
    e = s.entries[show]!;
    final run = e.activeOf(kim)!;
    expect((run.state, run.started), ('inProgress', '2026-12-16'));
    expect(e.watched[kim], 8, reason: 'all of them stay watched');
    expect(s.watchedNow(e, kim)?.watched, 2);
    expect(s.shownEpisodes(e, kim), {'s1e1', 's1e2'});
    expect(s.view(kim).inProgress.single.rows.single.entry.id, show);
    // The source records episodes 1–3 on their own entries today.
    for (final ep in eps.take(3)) {
      _played(ops, ep, '2026-12-16');
    }
    s = ops.state;
    expect(s.watchedNow(s.entries[show]!, kim)?.watched, 3);
    // Caught up to the end: the rewatch is finished.
    ops.apply(
      (s) => watchChanges(
        s,
        show,
        person: kim,
        episodes: _e(4, 8),
        day: '2026-12-17',
      ),
    );
    e = ops.state.entries[show]!;
    final done = e.playthroughsOf(kim).where((p) => p.state == 'finished');
    expect(done.single.finished, '2026-12-17');
    expect(e.activeOf(kim), isNull);
    expect(ops.state.rewatchOf(e, kim), isNull);
    expect(ops.state.view(kim).inProgress, isEmpty);
  });

  test('a viewing that reached the end is not a rewatch', () {
    final ops = MediaOps(today: '2026-12-16');
    final show = ops.add('Glass Harbor', type: 'Show', auto: {'episodes': 4});
    ops.apply((s) => startChanges(s, show, person: kim, started: '2026-12-01'));
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          show,
          source: 'jelly',
          auto: {
            'watches': watchesOf({kim: 4}, day: '2026-12-05'),
          },
        ),
      ],
    );
    MediaState s = ops.state;
    expect(s.rewatchOf(s.entries[show]!, kim), isNull);
    expect(s.watchedNow(s.entries[show]!, kim)?.watched, 4);
    // Watched through before a viewing started: that one is a rewatch.
    ops.apply((s) => finishChanges(s, show, person: kim, date: '2026-12-05'));
    ops.apply((s) => startChanges(s, show, person: kim, started: '2026-12-10'));
    s = ops.state;
    expect(s.watchedNow(s.entries[show]!, kim)?.watched, 0);
  });

  test('a first viewing counts every episode, of a known day or not; a '
      'special is recorded but not counted', () {
    final ops = MediaOps(today: '2026-12-16');
    final show = ops.add(
      'Glass Harbor',
      type: 'Season',
      auto: {
        'episodes': 4,
        'watches': watchesOf({kim: 1}),
      },
      source: 'jelly',
    );
    expect(ops.state.rewatchOf(ops.state.entries[show]!, kim), isNull);
    ops.apply(
      (s) => watchChanges(
        s,
        show,
        person: kim,
        episodes: ['s1e1', 's1e2', 's0e1'],
      ),
    );
    var e = ops.state.entries[show]!;
    expect(e.watched, {kim: 2});
    expect(e.episodesWatched(kim, specials: true), hasLength(3));
    expect(e.watches, hasLength(3), reason: 's1e1 was recorded already');
    expect(e.playthroughs, isEmpty);
    // Both catch up: each has their own, and the viewing is both of theirs.
    ops.apply(
      (s) => watchChanges(
        s,
        show,
        person: kim,
        who: [kim, dana],
        episodes: _e(1, 4),
      ),
    );
    e = ops.state.entries[show]!;
    expect(e.watched, {kim: 4, dana: 4});
    expect(e.playthroughs.single.who, [kim, dana]..sort());
    expect(e.playthroughs.single.finished, isNull, reason: 'no day invented');
  });

  // Request 2026-12-23: "Does it make sense for [a show] to be in progress
  // with 12 of 12?" A source records episodes and never a finish.
  group('watched out:', () {
    Map<String, Object?> days(Map<int, String> on, {String who = kim}) => {
      for (final MapEntry(key: n, value: day) in on.entries)
        mediaWatchKey(who, day, 's1e$n'): true,
    };
    (MediaOps, String) show(int total) {
      final ops = MediaOps(today: '2026-12-16');
      return (
        ops,
        ops.add(
          'Kelp Street',
          type: 'Show',
          auto: {'episodes': total},
          source: 'jelly',
        ),
      );
    }

    void sync(MediaOps ops, String show, Map<String, Object?> watches) =>
        ops.apply(
          (s) => [
            autoEntryChange(
              s,
              show,
              source: 'jelly',
              auto: {'watches': watches},
            )!,
          ],
        );
    String start(
      MediaOps ops,
      String show,
      String? day, {
      List<String> who = const [kim],
    }) {
      final id = newMediaId();
      ops.apply(
        (s) => [
          playthroughChange(s, show, {
            'id': id,
            'state': 'inProgress',
            'who': who,
            'watchers': <String>[],
            'started': day,
          }),
        ],
      );
      return id;
    }

    test('the last synced episode finishes the viewing on its day; new '
        'episodes or a watch taken back bring it back', () {
      final (ops, id) = show(3);
      start(ops, id, '2026-12-01');
      sync(ops, id, days({1: '2026-12-01', 2: '2026-12-10'}));
      expect(ops.state.entries[id]!.activeOf(kim)?.state, 'inProgress');
      sync(ops, id, days({3: '2026-12-08'}));
      var e = ops.state.entries[id]!;
      expect(e.activeOf(kim), isNull);
      expect(e.playthroughs.single.state, 'finished');
      expect(e.playthroughs.single.finished, '2026-12-10');
      expect(ops.state.view(kim).inProgress, isEmpty);
      // Watching one again doesn't move the day.
      sync(ops, id, days({1: '2026-12-15'}));
      expect(ops.state.entries[id]!.playthroughs.single.finished, '2026-12-10');
      // A new season.
      ops.apply(
        (s) => [
          autoEntryChange(s, id, source: 'jelly', auto: {'episodes': 5})!,
        ],
      );
      expect(ops.state.entries[id]!.activeOf(kim)?.state, 'inProgress');
      ops.apply(
        (s) => [
          autoEntryChange(s, id, source: 'jelly', auto: {'episodes': 3})!,
        ],
      );
      expect(ops.state.entries[id]!.activeOf(kim), isNull);
      ops.apply(
        (s) => unwatchChanges(s, id, people: [kim], episodes: ['s1e3']),
      );
      e = ops.state.entries[id]!;
      expect(e.activeOf(kim)?.started, '2026-12-01');
    });

    test('taking a watch back keeps a viewing with no start day', () {
      final (ops, id) = show(2);
      final run = start(ops, id, null);
      sync(ops, id, days({1: '2026-12-01', 2: '2026-12-02'}));
      expect(ops.state.entries[id]!.playthroughs.single.state, 'finished');
      ops.apply(
        (s) => unwatchChanges(s, id, people: [kim], episodes: ['s1e2']),
      );
      expect(ops.state.entries[id]!.activeOf(kim)?.id, run);
    });

    test('everyone in the viewing has to have seen it all', () {
      final (ops, id) = show(2);
      start(ops, id, '2026-12-01', who: [kim, dana]);
      sync(ops, id, days({1: '2026-12-01', 2: '2026-12-02'}));
      expect(ops.state.entries[id]!.activeOf(kim)?.state, 'inProgress');
      sync(ops, id, days({1: '2026-12-01', 2: '2026-12-03'}, who: dana));
      expect(ops.state.entries[id]!.playthroughs.single.finished, '2026-12-03');
    });

    test('one person having seen it before does not finish it for both', () {
      final (ops, id) = show(5);
      // Dana saw all of it, nobody knows when; Kim is partway.
      sync(ops, id, {
        for (var n = 1; n <= 5; n++)
          mediaWatchKey(dana, mediaUndated, 's1e$n'): true,
        ...days({1: '2024-02-10', 2: '2025-03-01', 3: '2026-12-07'}),
      });
      final run = start(ops, id, '2024-02-10', who: [kim, dana]);
      final e = ops.state.entries[id]!;
      expect(e.activeOf(kim)?.id, run);
      expect(e.activeOf(dana)?.id, run);
      expect(ops.state.watchedNow(e, kim)?.watched, 3);
    });

    test('a rewatch counts from its start; Ongoing stays', () {
      final (ops, id) = show(2);
      sync(ops, id, days({1: '2024-01-01', 2: '2024-01-02'}));
      start(ops, id, '2026-12-01');
      expect(ops.state.entries[id]!.activeOf(kim)?.state, 'inProgress');
      expect(ops.state.watchedNow(ops.state.entries[id]!, kim)?.watched, 0);
      sync(ops, id, days({1: '2026-12-01', 2: '2026-12-05'}));
      expect(ops.state.entries[id]!.playthroughs.single.finished, '2026-12-05');
      final (more, other) = show(1);
      final run = start(more, other, '2026-12-01');
      more.apply(
        (s) => [
          playthroughChange(s, other, {'id': run, 'state': 'ongoing'}),
        ],
      );
      sync(more, other, days({1: '2026-12-02'}));
      expect(more.state.entries[other]!.activeOf(kim)?.state, 'ongoing');
    });

    test('a rewatch keeps the first viewing when a new season comes', () {
      final (ops, id) = show(2);
      final first = start(ops, id, '2026-12-01');
      sync(ops, id, days({1: '2026-12-01', 2: '2026-12-05'}));
      ops.apply((s) => startChanges(s, id, person: kim, started: '2026-12-10'));
      ops.apply(
        (s) => [
          autoEntryChange(s, id, source: 'jelly', auto: {'episodes': 4})!,
        ],
      );
      var e = ops.state.entries[id]!;
      final again = e.activesOf(kim).single;
      expect(again.id, isNot(first));
      ops.apply((s) => finishChanges(s, id, person: kim, date: '2026-12-16'));
      e = ops.state.entries[id]!;
      expect(
        [for (final p in e.playthroughs) (p.id, p.state, p.finished)],
        [
          (first, 'finished', '2026-12-05'),
          (again.id, 'finished', '2026-12-16'),
        ],
      );
    });

    test('so does any other way to write another viewing', () {
      for (final write in <List<MediaChange> Function(MediaState, String)>[
        // The edit dialog turning a plan into In progress.
        (s, id) => [
          playthroughChange(s, id, {
            'id': s.entries[id]!.plannedOf(kim)!.id,
            'state': 'inProgress',
          }),
        ],
        // Finishing the plan, and a finish with company.
        (s, id) => finishChanges(
          s,
          id,
          person: kim,
          date: '2026-12-10',
          playthroughId: s.entries[id]!.plannedOf(kim)!.id,
        ),
        (s, id) => startChanges(
          s,
          id,
          person: dana,
          who: [kim, dana],
          started: '2026-12-10',
        ),
      ]) {
        final (ops, id) = show(1);
        final first = start(ops, id, '2026-12-01');
        ops.apply((s) => [planChange(s, id, person: kim)]);
        sync(ops, id, days({1: '2026-12-05'}));
        ops.apply((s) => write(s, id));
        ops.apply(
          (s) => [
            autoEntryChange(s, id, source: 'jelly', auto: {'episodes': 2})!,
          ],
        );
        final p = ops.state.entries[id]!.playthroughs.firstWhere(
          (p) => p.id == first,
        );
        expect((p.state, p.finished), ('finished', '2026-12-05'));
      }
    });

    test('marking an episode of a planned rewatch keeps it too; the rewatch '
        'goes on with new episodes', () {
      final (ops, id) = show(1);
      final first = start(ops, id, '2026-12-01');
      sync(ops, id, days({1: '2026-12-05'}));
      ops.apply((s) => [planChange(s, id, person: kim)]);
      ops.apply(
        (s) => watchChanges(
          s,
          id,
          person: kim,
          episodes: ['s1e1'],
          day: '2026-12-10',
        ),
      );
      ops.apply(
        (s) => [
          autoEntryChange(s, id, source: 'jelly', auto: {'episodes': 2})!,
        ],
      );
      final e = ops.state.entries[id]!;
      expect(
        [for (final p in e.playthroughs) (p.state, p.finished)],
        [('finished', '2026-12-05'), ('inProgress', '2026-12-10')],
      );
      expect(e.playthroughs.first.id, first);
    });

    test('a date or a drop is stored whole, a finish said by hand too; a '
        'rating is kept and ends nothing', () {
      for (final (fields, state, day) in [
        // Its finish day is kept, for when what is left is dropped.
        ({'verdict': 'Loved it'}, 'inProgress', '2026-12-05'),
        ({'state': 'finished'}, 'finished', '2026-12-05'),
        ({'finished': '2026-12-06'}, 'finished', '2026-12-06'),
        ({'state': 'dropped'}, 'dropped', '2026-12-05'),
      ]) {
        final (ops, id) = show(1);
        final run = start(ops, id, '2026-12-01');
        sync(ops, id, days({1: '2026-12-05'}));
        ops.apply(
          (s) => [
            playthroughChange(s, id, {'id': run, ...fields}),
          ],
        );
        ops.apply(
          (s) => [
            autoEntryChange(s, id, source: 'jelly', auto: {'episodes': 2})!,
          ],
        );
        final p = ops.state.entries[id]!.playthroughs.single;
        expect((p.state, p.finished), (state, day), reason: '$fields');
        expect(p.verdict, fields['verdict']);
      }
    });

    test("another person's viewing is not stored: new episodes bring it "
        'back for her', () {
      // Both watched it through, each in a viewing of their own.
      (MediaOps, String) both() {
        final (ops, id) = show(2);
        for (final p in [kim, dana]) {
          ops.apply(
            (s) => startChanges(s, id, person: p, started: '2026-11-01'),
          );
        }
        ops.apply(
          (s) => [
            ?autoEntryChange(
              s,
              id,
              source: 'server',
              auto: {
                'watches': {
                  ...watchesOf({kim: 2}, day: '2026-11-10'),
                  ...watchesOf({dana: 2}, day: '2026-11-12'),
                },
              },
            ),
          ],
        );
        for (final p in [kim, dana]) {
          expect(ops.state.entries[id]!.activeOf(p), isNull);
        }
        return (ops, id);
      }

      void grows(MediaOps ops, String id) => ops.apply(
        (s) => [
          ?autoEntryChange(s, id, source: 'tmdb', auto: {'episodes': 3}),
        ],
      );
      MediaPlaythrough viewing(MediaOps ops, String id, String person) => ops
          .state
          .entries[id]!
          .playthroughs
          .firstWhere((p) => p.who.contains(person));
      // Kim rates hers, or starts again.
      for (final (edit, hers)
          in <(List<MediaChange> Function(MediaState, String), String)>[
            (
              (s, id) => [
                playthroughChange(s, id, {
                  'id': s.entries[id]!.playthroughs
                      .firstWhere((p) => p.who.contains(kim))
                      .id,
                  'verdict': 'Loved it',
                }),
              ],
              'inProgress',
            ),
            (
              (s, id) =>
                  startChanges(s, id, person: kim, started: '2026-12-01'),
              'finished',
            ),
          ]) {
        final (ops, id) = both();
        ops.apply((s) => edit(s, id));
        grows(ops, id);
        expect(viewing(ops, id, dana).state, 'inProgress');
        expect(viewing(ops, id, kim).state, hers);
      }
      // One they are both in is stored, or it would reopen beside Kim's.
      final (ops, id) = both();
      ops.apply(
        (s) => startChanges(
          s,
          id,
          person: kim,
          who: [kim, dana],
          started: '2026-12-01',
        ),
      );
      grows(ops, id);
      expect(
        ops.state.entries[id]!.playthroughs
            .where((p) => p.started == '2026-11-01')
            .map((p) => p.state),
        everyElement('finished'),
      );
    });

    test('a rewatch of an unknown start day stays; one viewing started on '
        'two devices finishes whole', () {
      final (ops, id) = show(1);
      sync(ops, id, days({1: '2024-01-01'}));
      ops.apply(
        (s) =>
            watchedChanges(s, id, person: kim, who: [kim], date: '2024-01-01'),
      );
      start(ops, id, null);
      expect(ops.state.entries[id]!.activeOf(kim)?.state, 'inProgress');
      final (two, twin) = show(2);
      start(two, twin, '2026-12-01');
      start(two, twin, '2026-12-02');
      sync(two, twin, days({1: '2026-12-01', 2: '2026-12-05'}));
      expect(two.state.entries[twin]!.activeOf(kim), isNull);
      // Started again the day it ended: a rewatch.
      start(two, twin, '2026-12-05');
      expect(two.state.entries[twin]!.activeOf(kim)?.started, '2026-12-05');
    });
  });

  test('not watched takes back every watch of the episode, whoever recorded '
      'it, and holds until it is watched another day', () {
    final (ops, show, eps) = _watchedShow();
    _played(ops, eps[2], '2026-12-10');
    ops.apply(
      (s) => unwatchChanges(s, show, people: [kim], episodes: ['s1e3']),
    );
    MediaState s = ops.state;
    expect(s.entries[show]!.watched, {kim: 7});
    expect(s.doneFor(s.entries[eps[2]]!, kim), isFalse);
    // The source says the same again: still not watched.
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          eps[2],
          source: 'other',
          auto: {
            'watches': watchesOf({kim: 1}, day: '2026-12-10', whole: true),
          },
        ),
      ],
    );
    expect(ops.state.entries[show]!.watched, {kim: 7});
    _played(ops, eps[2], '2026-12-15');
    expect(ops.state.entries[show]!.watched, {kim: 8});
    // Marked again from the episode's own entry: what was said on the show
    // no longer holds.
    ops.apply(
      (s) => unwatchChanges(s, show, people: [kim], episodes: ['s1e3']),
    );
    expect(ops.state.entries[show]!.watched, {kim: 7});
    ops.apply(
      (s) => watchChanges(
        s,
        eps[2],
        person: kim,
        episodes: [null],
        day: '2026-12-15',
      ),
    );
    s = ops.state;
    expect(s.entries[show]!.watched, {kim: 8});
    expect(s.doneFor(s.entries[eps[2]]!, kim), isTrue);
  });

  // Fresh-eyes review of rc.13: a wrong tap on the last episode finishes the
  // show; "Not watched" took back the episode and left "finished today".
  test('not watched takes back the viewing its episode had finished', () {
    final ops = MediaOps();
    final show = ops.add('Kelp Street', type: 'Show', auto: {'episodes': 4});
    void watch(List<String> episodes, {List<String>? who, String? day}) =>
        ops.apply(
          (s) => watchChanges(
            s,
            show,
            person: kim,
            who: who,
            episodes: episodes,
            day: day ?? ops.today,
          ),
        );
    void unwatch(String episode) => ops.apply(
      (s) => unwatchChanges(s, show, people: [kim], episodes: [episode]),
    );
    MediaEntry e() => ops.state.entries[show]!;
    watch(['s1e1', 's1e2', 's1e3'], day: '2026-11-01');
    watch(['s1e4']);
    expect(e().playthroughs.single.state, 'finished');
    unwatch('s1e4');
    expect(e().playthroughs, isEmpty);
    expect(e().watched, {kim: 3});
    expect(ops.state.doneFor(e(), kim), isFalse);

    // One with notes of its own stays, and so do the notes.
    final noted = ops.add('Reed Street', type: 'Show', auto: {'episodes': 1});
    ops.apply(
      (s) => watchChanges(
        s,
        noted,
        person: kim,
        episodes: ['s1e1'],
        day: ops.today,
      ),
    );
    final viewing = ops.state.entries[noted]!.playthroughs.single.id;
    ops.apply((s) => MediaOps.runNotes(s, noted, viewing, 'With subtitles.'));
    ops.apply(
      (s) => unwatchChanges(s, noted, people: [kim], episodes: ['s1e1']),
    );
    expect(
      ops.state.entries[noted]!.playthroughs.single.notes,
      'With subtitles.',
    );

    // A viewing with a start goes on.
    ops.apply((s) => startChanges(s, show, person: kim, started: '2026-11-01'));
    watch(['s1e4']);
    expect(e().playthroughs.single.state, 'finished');
    unwatch('s1e4');
    final p = e().playthroughs.single;
    expect(
      (p.state, p.started, p.finished),
      ('inProgress', '2026-11-01', null),
    );

    // Watched together: it stays the other's.
    final film = ops.add('Low Tide', type: 'Show', auto: {'episodes': 1});
    ops.apply(
      (s) => watchChanges(
        s,
        film,
        person: kim,
        who: [kim, dana],
        episodes: ['s1e1'],
        day: s.today,
      ),
    );
    ops.apply(
      (s) => unwatchChanges(s, film, people: [kim], episodes: ['s1e1']),
    );
    expect(ops.state.entries[film]!.playthroughs.single.who, [dana]);

    // A rating keeps the viewing, which goes on like any other.
    final other = ops.add('Slack Water', type: 'Show', auto: {'episodes': 1});
    ops.apply(
      (s) => watchChanges(
        s,
        other,
        person: kim,
        episodes: ['s1e1'],
        day: '2020-05-01',
      ),
    );
    final id = ops.state.entries[other]!.playthroughs.single.id;
    ops.apply(
      (s) => [
        playthroughChange(s, other, {'id': id, 'verdict': 'Loved it'}),
      ],
    );
    ops.apply(
      (s) => unwatchChanges(s, other, people: [kim], episodes: ['s1e1']),
    );
    final rated = ops.state.entries[other]!.playthroughs.single;
    expect((rated.state, rated.verdict), ('inProgress', 'Loved it'));
  });

  test('the entries of one show share what was watched, whichever it was '
      'recorded on and whenever they were added', () {
    final (ops, show, eps) = _watchedShow();
    MediaState s = ops.state;
    expect(s.doneFor(s.entries[eps[4]]!, kim), isTrue);
    expect(s.doneFor(s.entries[eps[4]]!, dana), isFalse);
    final later = ops.add(
      'Tin Lantern: Season 1',
      type: 'Season',
      auto: {
        'episodes': 8,
        'ids': {'tmdb': 'tv/41/season/1'},
      },
    );
    final second = ops.add(
      'Tin Lantern: Season 2',
      type: 'Season',
      auto: {
        'episodes': 8,
        'ids': {'tmdb': 'tv/41/season/2'},
      },
    );
    s = ops.state;
    expect(s.entries[later]!.watched, {kim: 8});
    expect(s.entries[second]!.watched, isEmpty);
    // A finished viewing of an Episode entry is a watch of that episode.
    ops.apply(
      (s) => watchedChanges(
        s,
        eps[0],
        person: dana,
        who: [dana],
        date: '2026-12-01',
      ),
    );
    s = ops.state;
    expect(s.entries[show]!.watched, {kim: 8, dana: 1});
    expect(s.entries[show]!.lastPlayedOf(dana)?.date, '2026-12-01');
    // An entry linked elsewhere, or deleted, no longer takes part.
    ops.apply(
      (s) => [
        editEntryChange(s, eps[0], values: {'deleted': true})!,
      ],
    );
    expect(ops.state.entries[show]!.watched, {kim: 8});
  });

  test('randomized: linked entries built a delivery at a time equal a whole '
      'fold', () {
    for (var seed = 0; seed < 150; seed++) {
      final rnd = Random(seed);
      final ops = MediaOps(today: '2026-12-16');
      final ids = [for (var i = 0; i < 5; i++) uid(0xe0 + i)];
      const types = ['Show', 'Season', 'Episode', 'Episode', 'Show'];
      String path(int i) => switch (types[i]) {
        'Show' => 'tv:${41 + rnd.nextInt(2)}',
        'Season' => 'tv/${41 + rnd.nextInt(2)}/season/${1 + rnd.nextInt(2)}',
        _ => 'tv/41/season/1/episode/${1 + rnd.nextInt(2)}',
      };
      for (final (i, id) in ids.indexed) {
        ops.apply(
          (s) => [
            addEntryChange(
              id: id,
              title: 'T$i',
              type: types[i],
              added: '2026-01-01',
            ),
          ],
          writer: i.isEven ? writerA : writerB,
        );
      }
      for (var step = 0; step < 25; step++) {
        final i = rnd.nextInt(ids.length);
        final person = rnd.nextBool() ? kim : dana;
        final day = rnd.nextBool() ? null : '2026-12-0${1 + rnd.nextInt(3)}';
        final key = mediaWatchKey(
          person,
          day,
          types[i] == 'Episode'
              ? null
              : 's${1 + rnd.nextInt(2)}e${1 + rnd.nextInt(2)}',
        );
        ops.apply(
          (s) => [
            if (s.entries[ids[i]]?.deleted == false)
              ?switch (rnd.nextInt(5)) {
                0 => autoEntryChange(
                  s,
                  ids[i],
                  source: 'jelly',
                  auto: {
                    'ids': {'tmdb': path(i)},
                  },
                ),
                1 => editEntryChange(
                  s,
                  ids[i],
                  manual: {
                    'watches': {
                      key: [true, false, null][rnd.nextInt(3)],
                    },
                  },
                ),
                2 => editEntryChange(
                  s,
                  ids[i],
                  values: {'deleted': rnd.nextInt(4) == 0},
                ),
                _ => autoEntryChange(
                  s,
                  ids[i],
                  source: 'jelly',
                  auto: {
                    'watches': {key: rnd.nextInt(4) == 0 ? null : true},
                  },
                ),
              },
          ],
          writer: rnd.nextBool() ? writerA : writerB,
        );
      }
      final inc = MediaProjection();
      MediaState? state;
      for (var n = 0; n < ops.all.length;) {
        n = min(ops.all.length, n + 1 + rnd.nextInt(4));
        state = inc.update(ops.all.take(n).toList(), today: ops.today);
      }
      List<Object?> snap(MediaState s) => [
        for (final id in ids)
          (id, '${s.entries[id]?.watches}', '${s.entries[id]?.watched}'),
      ];
      expect(snap(state!), snap(ops.state), reason: 'seed $seed');
    }
  });

  test('In progress names film and show groups in watch words', () {
    final ops = MediaOps(today: '2026-12-16');
    final show = ops.add('Tin Lantern', type: 'Show', auto: {'episodes': 8});
    final game = ops.add('Lantern Road');
    ops.apply(
      (s) => watchChanges(
        s,
        show,
        person: kim,
        episodes: _e(1, 2),
        day: '2026-12-01',
      ),
    );
    String name(String id) => id == kim ? 'Kim' : 'Dana';
    var groups = ops.state.view(kim).inProgress;
    expect(groups.single.title(kim, name), 'Just me');
    ops.apply((s) => startChanges(s, game, person: kim, who: [kim, dana]));
    groups = ops.state.view(kim).inProgress;
    expect(
      [for (final g in groups) g.title(kim, name)],
      ['Just me', 'Together'],
    );
    final film = ops.add('Paper Comet', type: 'Movie');
    ops.apply((s) => startChanges(s, film, person: kim, who: [kim, dana]));
    ops.apply((s) => dropChanges(s, game, person: kim, household: [kim, dana]));
    groups = ops.state.view(kim).inProgress;
    expect(
      [for (final g in groups) g.title(kim, name)],
      ['Just me', 'With Dana'],
    );
    expect(
      ops.state.view(dana).inProgress.single.title(dana, name),
      'With Kim',
    );
  });
}
