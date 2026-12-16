import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';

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
      'watched': {kim: 8},
      'ids': {'tmdb': 'tv:41'},
    },
    source: 'jelly',
  );
  final eps = [
    for (var n = 1; n <= 5; n++)
      ops.add(
        'Tin Lantern S01E0$n',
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
        'watched': {kim: 1},
        'lastPlayed': date,
      },
    )!,
  ],
);

void main() {
  test('format: playthrough episodes is optional, bounded, only when set', () {
    final (ops, show, _) = _watchedShow();
    final plan = planChange(ops.state, show, person: kim);
    expect((plan.value['playthrough'] as Map).containsKey('episodes'), isFalse);
    ops.apply((s) => [plan]);
    final id = ops.state.entries[show]!.plannedOf(kim)!.id;
    expect(
      ops.state.entries[show]!.plannedOf(kim)!.toJson().containsKey('episodes'),
      isFalse,
      reason: 'entries without it hash as before',
    );
    for (final bad in [-1, 100001, 1.5, '3']) {
      expect(
        () => validateMediaValue('playthrough.edit', show, mediaSpace, {
          'playthrough': {'id': id, 'episodes': bad},
        }),
        throwsFormatException,
        reason: '$bad',
      );
    }
    validateMediaValue('playthrough.edit', show, mediaSpace, {
      'playthrough': {'id': id, 'episodes': 3},
    });
  });

  test('a planned rewatch starts at 0, not at the lifetime count; Watched '
      'up to counts the run, synced episodes after its start count too', () {
    final (ops, show, eps) = _watchedShow();
    // Watched before the rewatch: never counts for it.
    _played(ops, eps[0], '2026-11-01');
    ops.apply((s) => [planChange(s, show, person: kim)]);
    var s = ops.state;
    var e = s.entries[show]!;
    expect(s.rewatchOf(e, kim)?.state, 'planned');
    expect(s.runWatched(e, kim), 0);
    expect(s.episodeEntriesOf(e), hasLength(5));
    ops.apply(
      (s) => watchedUpToChanges(
        s,
        show,
        person: kim,
        count: 2,
        date: '2026-12-16',
      ),
    );
    s = ops.state;
    e = s.entries[show]!;
    final run = e.activeOf(kim)!;
    expect(
      (run.state, run.started, run.episodes),
      ('inProgress', '2026-12-16', 2),
    );
    expect(e.watched[kim], 8, reason: 'the lifetime count is unchanged');
    expect(s.runWatched(e, kim), 2);
    expect(s.view(kim).inProgress.single.rows.single.entry.id, show);
    // Jellyfin marks episodes 1–3 played today: 3 (higher than the 2 entered).
    for (final ep in eps.take(3)) {
      _played(ops, ep, '2026-12-16');
    }
    s = ops.state;
    expect(s.runWatched(s.entries[show]!, kim), 3);
    // The last episode finishes the rewatch with its own count.
    ops.apply(
      (s) => watchedUpToChanges(
        s,
        show,
        person: kim,
        count: 8,
        date: '2026-12-17',
      ),
    );
    e = ops.state.entries[show]!;
    final done = e.playthroughsOf(kim).where((p) => p.state == 'finished');
    expect(done, hasLength(1));
    expect((done.single.finished, done.single.episodes), ('2026-12-17', 8));
    expect(e.activeOf(kim), isNull);
    expect(ops.state.rewatchOf(e, kim), isNull);
    expect(ops.state.view(kim).inProgress, isEmpty);
  });

  test('a first viewing keeps the lifetime count', () {
    final ops = MediaOps(today: '2026-12-16');
    final show = ops.add(
      'Glass Harbor',
      type: 'Season',
      auto: {
        'episodes': 4,
        'watched': {kim: 1},
      },
      source: 'jelly',
    );
    final e = ops.state.entries[show]!;
    expect(ops.state.rewatchOf(e, kim), isNull);
    expect(ops.state.runWatched(e, kim), 1);
    ops.apply((s) => watchedUpToChanges(s, show, person: kim, count: 2));
    expect(ops.state.entries[show]!.watched[kim], 2);
    expect(ops.state.entries[show]!.playthroughs, isEmpty);
  });

  test('In progress names film and show groups in watch words', () {
    final ops = MediaOps(today: '2026-12-16');
    final show = ops.add('Tin Lantern', type: 'Show', auto: {'episodes': 8});
    final game = ops.add('Lantern Road');
    ops.apply((s) => watchedUpToChanges(s, show, person: kim, count: 2));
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
