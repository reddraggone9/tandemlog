import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';

// What a source records after a Drop: the last episode finishes the show for
// whoever watched it, and a show gone on with and stopped again is in the
// backlog, also when its row had been taken out (design/media.md §3 "Watched
// out"). Invented household (Kim, Dana) and titles.

const _today = '2026-12-16';
const _both = [kim, dana];

Map<String, Object?> _eps(String who, String day, int from, int to) => {
  for (var n = from; n <= to; n++) mediaWatchKey(who, day, 's1e$n'): true,
};

String _names(List<String> who) => [
  for (final x in _both)
    if (who.contains(x)) x == kim ? 'Kim' : 'Dana',
].join(', ');

class _Shelf {
  _Shelf({Map<String, Object?> seen = const {}})
    : ops = MediaOps(today: _today) {
    id = ops.add(
      'Tin Lantern',
      type: 'Show',
      auto: {
        'episodes': 12,
        'ids': {'tmdb': 'tv:7'},
        if (seen.isNotEmpty) 'watches': seen,
      },
      source: 'jelly',
    );
    all.addAll(seen);
  }
  final MediaOps ops;
  final all = <String, Object?>{};
  late final String id;

  MediaState get s => ops.state;
  MediaEntry get e => s.entries[id]!;

  /// The source records more, or a longer show.
  void source(Map<String, Object?> seen, {int? episodes}) {
    all.addAll(seen);
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          id,
          source: 'jelly',
          auto: {
            'watches': {...all},
            'episodes': ?episodes,
          },
        ),
      ],
    );
  }

  void start(List<String> who, String day) => ops.apply(
    (s) => startChanges(s, id, person: kim, who: who, started: day),
  );
  void drop(String day, {String person = kim}) => ops.apply(
    (s) => dropChanges(s, id, person: person, date: day, household: _both),
  );

  List<(String, String?, String)> plays() => [
    for (final p in e.playthroughs) (p.state, p.finished, _names(p.who)),
  ];
  List<String> lists([String person = kim]) => [
    for (final g in s.view(person).inProgress)
      for (final r in g.rows) 'now ${r.entry.title}',
    for (final q in mediaQueues)
      for (final r in s.view(person).backlog(q)) '$q ${r.entry!.title}',
    for (final r in s.view(person).finished)
      'finished ${r.playthrough.finished}',
  ];
}

void main() {
  group('the last episode after a drop', () {
    for (final started in [true, false]) {
      test('is a finish on its day (${started ? 'started' : 'nobody'})', () {
        final x = _Shelf(seen: _eps(kim, '2026-11-01', 1, 10));
        if (started) x.start([kim], '2026-11-01');
        x.drop('2026-11-10');
        x.source(_eps(kim, '2026-11-20', 11, 11));
        expect(x.lists(), ['now Tin Lantern']);
        x.source(_eps(kim, '2026-11-21', 12, 12));
        expect(x.plays(), [
          ('dropped', '2026-11-10', 'Kim'),
          ('finished', '2026-11-21', 'Kim'),
        ]);
        expect(x.lists(), ['finished 2026-11-21']);
        expect(x.s.view(kim).dropped, hasLength(1));
        // Taken back, it is as before that episode.
        x.ops.apply(
          (s) => unwatchChanges(s, x.id, people: [kim], episodes: ['s1e12']),
        );
        expect(x.lists(), ['now Tin Lantern']);
        // And watched again, finished again.
        x.source(_eps(kim, '2026-11-25', 12, 12));
        expect(x.lists(), ['finished 2026-11-25']);
      });
    }

    test('of a shared one is theirs who watched it', () {
      final seen = {
        ..._eps(kim, '2026-11-01', 1, 10),
        ..._eps(dana, '2026-11-01', 1, 10),
      };
      final x = _Shelf(seen: seen)..start(_both, '2026-11-01');
      x.drop('2026-11-10');
      x.source(_eps(kim, '2026-11-20', 11, 12));
      expect(x.plays(), [
        ('dropped', '2026-11-10', 'Kim, Dana'),
        ('finished', '2026-11-20', 'Kim'),
      ]);
      expect(x.lists(), contains('finished 2026-11-20'));
      expect(x.lists(), isNot(contains('Solo Tin Lantern')));
      expect(x.lists(dana), isNot(contains('finished 2026-11-20')));
      // Both that evening, one past midnight: one finish.
      final y = _Shelf(seen: seen)..start(_both, '2026-11-01');
      y.drop('2026-11-10');
      y.source({
        ..._eps(kim, '2026-11-20', 11, 12),
        ..._eps(dana, '2026-11-21', 11, 12),
      });
      expect(y.plays(), [
        ('dropped', '2026-11-10', 'Kim, Dana'),
        ('finished', '2026-11-21', 'Kim, Dana'),
      ]);
      for (final p in _both) {
        expect(y.lists(p), ['finished 2026-11-21']);
      }
    });

    test('is none when it was watched whole at the drop', () {
      final x = _Shelf(seen: _eps(kim, '2026-11-01', 1, 12));
      x.start([kim], '2026-11-05');
      x.source(_eps(kim, '2026-11-06', 1, 3));
      x.drop('2026-11-10');
      expect(x.plays().map((p) => p.$1), ['dropped']);
      // A rewatch gone on with after the drop, from its start.
      x.source(_eps(kim, '2026-11-20', 4, 11));
      expect(x.plays().map((p) => p.$1), ['dropped']);
      x.source(_eps(kim, '2026-11-22', 12, 12));
      expect(x.plays(), [
        ('dropped', '2026-11-10', 'Kim'),
        ('finished', '2026-11-22', 'Kim'),
      ]);
    });

    test('goes on with new episodes, and is a record then', () {
      final x = _Shelf(seen: _eps(kim, '2026-11-01', 1, 10));
      x.start([kim], '2026-11-01');
      x.drop('2026-11-10');
      x.source(_eps(kim, '2026-11-20', 11, 12));
      x.source(const {}, episodes: 14);
      expect(x.lists(), ['now Tin Lantern']);
      expect(x.e.playthroughs.last.cameBack, isTrue);
      expect(x.e.playthroughs.last.finished, '2026-11-20');
      x.source(_eps(kim, '2026-12-01', 13, 14));
      expect(x.plays(), [
        ('dropped', '2026-11-10', 'Kim'),
        ('finished', '2026-12-01', 'Kim'),
      ]);
    });

    test('can be edited, given notes and deleted like a stored one', () {
      _Shelf done() {
        final x = _Shelf(seen: _eps(kim, '2026-11-01', 1, 10));
        x.start([kim], '2026-11-01');
        x.drop('2026-11-10');
        x.source(_eps(kim, '2026-11-20', 11, 12));
        return x;
      }

      void edit(_Shelf x, Map<String, Object?> fields) => x.ops.apply(
        (s) => editPlaythroughChanges(s, x.id, {
          'id': x.e.playthroughs.last.id,
          ...fields,
        }),
      );
      var x = done();
      edit(x, {'verdict': 'Loved it'});
      var p = x.e.playthroughs.last;
      expect(
        (p.state, p.finished, p.verdict),
        ('finished', '2026-11-20', 'Loved it'),
      );
      expect((p.unwritten, x.e.playthroughs.length), (false, 2));
      x = done();
      edit(x, {'finished': '2026-11-19'});
      p = x.e.playthroughs.last;
      expect(
        (p.state, p.finished, _names(p.who)),
        ('finished', '2026-11-19', 'Kim'),
      );
      x = done();
      edit(x, {'deleted': true});
      expect(x.plays().map((p) => p.$1), ['dropped']);
      // A rewatch beside it stores it first.
      x = done()..start([kim], '2026-12-01');
      expect(x.plays().map((p) => p.$1), ['dropped', 'finished', 'inProgress']);
    });
  });

  test('a finish somebody entered after a drop is not worked out again', () {
    final x = _Shelf(seen: _eps(kim, '2026-11-01', 1, 10));
    x.drop('2026-11-10');
    x.ops.apply(
      (s) => [
        playthroughChange(s, x.id, {
          'id': newMediaId(),
          'state': 'finished',
          'who': [kim],
          'started': '2026-10-30',
          'finished': '2026-11-20',
          'level': 'Watched',
        }),
      ],
    );
    x.source(_eps(kim, '2026-11-20', 11, 12));
    expect(x.lists(), ['finished 2026-11-20']);
  });

  test('a correction of the finish leaves one', () {
    for (final fields in <Map<String, Object?>>[
      {'finished': null},
      {'finished': '2026'},
      {'finished': '2026-11-05'},
      {'started': '2026-10-01'},
      {
        'who': [dana],
      },
    ]) {
      final x = _Shelf(seen: _eps(kim, '2026-11-01', 1, 10));
      x.drop('2026-11-10');
      x.source(_eps(kim, '2026-11-20', 11, 12));
      final id = x.e.playthroughs.last.id;
      x.ops.apply(
        (s) => editPlaythroughChanges(s, x.id, {'id': id, ...fields}),
      );
      final plays = x.e.playthroughs;
      expect(plays, hasLength(2), reason: '$fields');
      expect(plays.where((p) => p.id == id), hasLength(1), reason: '$fields');
    }
  });

  test('deleted, or with notes, before the other person catches up', () {
    for (final deleted in [true, false]) {
      final x = _Shelf(
        seen: {
          ..._eps(kim, '2026-11-01', 1, 10),
          ..._eps(dana, '2026-11-01', 1, 10),
        },
      )..start(_both, '2026-11-01');
      x.drop('2026-11-10');
      x.source(_eps(kim, '2026-11-20', 11, 12));
      final id = x.e.playthroughs.last.id;
      x.ops.apply(
        (s) => deleted
            ? [
                playthroughChange(s, x.id, {'id': id, 'deleted': true}),
              ]
            : MediaOps.runNotes(s, x.id, id, 'What an ending'),
      );
      x.source(_eps(dana, '2026-11-20', 11, 12));
      expect(
        x.lists().contains('finished 2026-11-20'),
        !deleted,
        reason: '$deleted',
      );
      expect(x.lists(dana), ['finished 2026-11-20']);
      if (!deleted) {
        expect(
          x.e.playthroughs.map((p) => p.notes),
          contains('What an ending'),
        );
      }
    }
  });

  group('taken out of the backlog', () {
    for (final byDrop in [true, false]) {
      test('${byDrop ? 'by Drop' : 'by hand'}, watched on and stopped again, '
          'it is back', () {
        final x = _Shelf(seen: _eps(kim, '2026-01-01', 1, 3));
        x.ops.clockOn('2026-07-01');
        x.ops.apply((s) => queueEntryChanges(s, kim, 'Solo', x.id));
        void out(String day) {
          x.ops.clockOn(day);
          if (byDrop) {
            x.drop(day);
          } else {
            x.ops.apply((s) => [queueRemoveChange(s, kim, 'Solo', x.id)]);
          }
        }

        out('2026-07-02');
        expect(x.lists(), isEmpty);
        // Recorded late, of the day it went or before: still out.
        x.source(_eps(kim, '2026-07-02', 4, 4));
        expect(x.lists(), isEmpty);
        x.source(_eps(kim, '2026-08-01', 5, 5));
        expect(x.lists(), ['Solo Tin Lantern']);
        // A row nothing stored: taken out again, it stays out.
        out('2026-12-16');
        expect(x.lists(), isEmpty);
      });
    }
  });
}
