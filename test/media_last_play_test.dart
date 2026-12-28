import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';

/// Which playthrough was the last one when a day is missing, and whose one is
/// whose beginning was undone (design/media.md §3 "Queues", "Undo").
void main() {
  const people = [kim, dana];
  late MediaOps ops;
  late String game;

  setUp(() {
    ops = MediaOps(today: '2026-12-10');
    game = ops.add(
      'Kelp Street',
      auto: {
        'ids': {'igdb': '100'},
      },
    );
  });

  void play(
    String state, {
    String? started,
    String? finished,
    List<String> who = people,
    String? entry,
  }) => ops.apply(
    (s) => [
      playthroughChange(s, entry ?? game, {
        'id': newMediaId(),
        'state': state,
        'who': who,
        'watchers': <String>[],
        'started': started,
        'finished': finished,
      }),
    ],
  );

  void row(String queue) => ops.apply(
    (s) => queueEntryChanges(s, kim, queue, game, household: people),
  );

  List<String> backlog(String queue) => [
    for (final r in ops.state.view(kim).backlog(queue)) r.entry!.title,
  ];

  for (final queue in mediaQueues) {
    final who = queue == 'Solo' ? [kim] : people;

    for (final day in [null, '2026']) {
      test('$queue: dropped after a finish ($day) was added meanwhile', () {
        row(queue);
        ops.apply(
          (s) => startChanges(
            s,
            game,
            person: kim,
            who: who,
            started: '2026-12-01',
          ),
        );
        play('finished', finished: day, who: who);
        ops.apply(
          (s) => dropChanges(
            s,
            game,
            person: kim,
            date: ops.today,
            household: people,
          ),
        );
        expect(backlog(queue), ['Kelp Street']);
      });
    }

    for (final (started, finished) in [
      ('2019-05-01', null),
      (null, null),
      (null, '2026'),
    ]) {
      test('$queue: an old drop ($started, $finished) written after a finish '
          'brings nothing back', () {
        row(queue);
        play('finished', finished: '2026-03-10', who: who);
        play('dropped', started: started, finished: finished, who: who);
        expect(backlog(queue), isEmpty);
      });
    }
  }

  test('a finish of a play begun before the one dropped is not the last', () {
    row('Solo');
    play('dropped', finished: '2026-03-10', who: [kim]);
    play('finished', started: '2019-05-01', who: [kim]);
    expect(backlog('Solo'), ['Kelp Street']);
  });

  test('a remake both finished since a drop together counts', () {
    row('Together');
    play('dropped', started: '2024-01-01', finished: '2024-02-01');
    expect(backlog('Together'), ['Kelp Street']);
    final remake = ops.add('Kelp Street Again');
    ops.apply(
      (s) => [
        editEntryChange(
          s,
          remake,
          manual: {
            'remakeOf': {'provider': 'igdb', 'id': '100'},
            'countsFor': true,
          },
        )!,
      ],
    );
    play('finished', finished: '2026-06-01', entry: remake);
    expect(backlog('Together'), isEmpty);
    // And one they drop after that waits again.
    play('dropped', started: '2026-07-01', finished: '2026-08-01');
    expect(backlog('Together'), ['Kelp Street']);
  });

  test('an undone beginning that arrives last says its part', () {
    final first = [...ops.all];
    final id = newMediaId();
    MediaRecord write(String writer, int clock, Map<String, Object?> fields) =>
        ops.op(writer, clock, 'playthrough.edit', game, {
          'playthrough': {'id': id, ...fields},
        });
    final begun = write(writerA, 5000, {
      'state': 'inProgress',
      'who': [kim],
      'watchers': [dana],
      'with': null,
      'started': '2026-12-01',
    });
    final undo = ops.op(writerA, 5001, 'media.undo', mediaSpace, {
      'retracts': begun.id,
    });
    final end = write(writerB, 5002, {
      'state': 'finished',
      'finished': ops.today,
    });
    final whose = write(writerB, 5003, {
      'who': [dana],
    });
    final p = MediaProjection();
    var got = first;
    p.update(got, today: ops.today);
    for (final op in [end, whose, undo, begun]) {
      p.update(got = [...got, op], today: ops.today);
    }
    for (final s in [p.state, ops.state]) {
      final last = s.entries[game]!.playthroughs.single;
      expect(last.who, [dana]);
      expect(last.watchers, [dana]);
      expect(last.started, isNull);
    }
  });

  test('planned alone, begun together, both undone: whose it was last', () {
    final plan = ops
        .apply(
          (s) => [
            planChange(s, game, person: kim, who: [kim]),
          ],
        )
        .single;
    final id = ops.state.entries[game]!.playthroughs.single.id;
    final both = ops
        .apply(
          (s) => [
            playthroughChange(s, game, {
              'id': id,
              'state': 'inProgress',
              'who': people,
              'started': '2026-12-09',
            }),
          ],
        )
        .single;
    ops.apply(
      (s) => finishChanges(s, game, person: dana, date: ops.today),
      writer: writerB,
    );
    for (final (n, r) in [both, plan].indexed) {
      ops.op(writerA, 9000 + n, 'media.undo', mediaSpace, {'retracts': r.id});
    }
    expect(ops.state.entries[game]!.playthroughs.single.who, people);
  });
}
