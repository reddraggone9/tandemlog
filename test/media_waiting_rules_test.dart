import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';

/// Where a title waits, and what a run, a plan or a slot takes along
/// (design/media.md §3 "Queues", "Runs", "Slots").
void main() {
  const people = [kim, dana];
  final list = uid(0xb1), run = uid(0xb2);
  late MediaOps ops;

  setUp(() => ops = MediaOps(today: '2026-12-10'));

  void finish(
    String entry,
    String? day, {
    List<String> who = people,
    String state = 'finished',
  }) => ops.apply(
    (s) => [
      playthroughChange(s, entry, {
        'id': newMediaId(),
        'state': state,
        'who': who,
        'watchers': <String>[],
        'finished': day,
      }),
    ],
  );

  List<String> backlog(String person, String queue) => [
    for (final r in ops.state.view(person).backlog(queue)) r.entry!.title,
  ];

  group('played together again and dropped:', () {
    for (final type in ['Game', 'Book']) {
      for (final hadRow in [true, false]) {
        test('a $type both had finished, ${hadRow ? 'with' : 'no'} row', () {
          final e = ops.add('Kelp Street', type: type);
          if (hadRow) {
            ops.apply(
              (s) =>
                  queueEntryChanges(s, kim, 'Together', e, household: people),
            );
          }
          finish(e, '2026-03-01');
          expect(backlog(kim, 'Together'), isEmpty);
          ops.apply(
            (s) => startChanges(
              s,
              e,
              person: kim,
              who: people,
              started: '2026-12-01',
            ),
          );
          ops.apply(
            (s) => dropChanges(
              s,
              e,
              person: kim,
              date: ops.today,
              household: people,
            ),
          );
          for (final p in people) {
            expect(backlog(p, 'Together'), ['Kelp Street']);
            expect(backlog(p, 'Solo'), isEmpty);
          }
        });
      }
    }

    test('a replay of one alone leaves the shared row done', () {
      final e = ops.add('Kelp Street');
      ops.apply(
        (s) => queueEntryChanges(s, kim, 'Together', e, household: people),
      );
      finish(e, '2026-03-01');
      ops.apply((s) => startChanges(s, e, person: kim, started: '2026-12-01'));
      ops.apply(
        (s) =>
            dropChanges(s, e, person: kim, date: ops.today, household: people),
      );
      expect(backlog(kim, 'Together'), isEmpty);
    });
  });

  test('moved to Together, a title both had finished waits there', () {
    final e = ops.add('Kelp Street');
    finish(e, '2026-03-01');
    ops.apply((s) => startChanges(s, e, person: kim, started: '2026-12-01'));
    ops.apply(
      (s) => dropChanges(s, e, person: kim, date: ops.today, household: people),
    );
    expect(backlog(kim, 'Solo'), ['Kelp Street']);
    ops.apply(
      (s) =>
          moveToQueueChanges(s, kim, 'Solo', 'Together', e, household: people),
    );
    expect(backlog(kim, 'Solo'), isEmpty);
    expect(backlog(dana, 'Together'), ['Kelp Street']);
  });

  group('a finish with no full date, written after a drop,', () {
    for (final day in ['2026', '2026-03', null]) {
      test('$day: it is finished', () {
        final e = ops.add('Kelp Street');
        ops.apply((s) => queueEntryChanges(s, kim, 'Solo', e));
        finish(e, '2026-03-15', who: [kim], state: 'dropped');
        expect(backlog(kim, 'Solo'), ['Kelp Street']);
        finish(e, day, who: [kim]);
        expect(backlog(kim, 'Solo'), isEmpty);
      });
    }

    test('of another year says nothing of the drop', () {
      final e = ops.add('Kelp Street');
      ops.apply((s) => queueEntryChanges(s, kim, 'Solo', e));
      finish(e, '2026-03-15', who: [kim], state: 'dropped');
      finish(e, '2019', who: [kim]);
      expect(backlog(kim, 'Solo'), ['Kelp Street']);
    });

    test('written before the drop it was the earlier one', () {
      final e = ops.add('Kelp Street');
      ops.apply((s) => queueEntryChanges(s, kim, 'Solo', e));
      finish(e, null, who: [kim]);
      finish(e, '2026-03-15', who: [kim], state: 'dropped');
      expect(backlog(kim, 'Solo'), ['Kelp Street']);
    });
  });

  group('an included add-on', () {
    late String one, two, glass;
    setUp(() {
      one = ops.add('Saga 1', auto: {'released': '2001-01-01'});
      two = ops.add('Saga 2', auto: {'released': '2002-01-01'});
      glass = ops.add('The Glass Trials', auto: {'released': '2002-06-01'});
      ops.apply(
        (s) => [
          editEntryChange(s, glass, values: {'addonOf': two})!,
          editEntryChange(s, two, addons: {glass: 'included'})!,
          listChange(
            list,
            values: {'name': 'Saga', 'kind': 'Series', 'owners': <String>[]},
            members: [
              for (final e in [one, two]) {'entry': e, 'in': true},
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
          queue: 'Solo',
        ),
      );
    });

    List<String> inRun() => [
      for (final m in ops.state.run(run)!.members) m.entry.title,
    ];
    void member(String entry, bool? value) => ops.apply(
      (_) => [
        runChange(
          run,
          members: [
            {'entry': entry, 'in': value},
          ],
        ),
      ],
    );

    test('leaves a run with its game and comes back with it', () {
      expect(inRun(), ['Saga 1', 'Saga 2', 'The Glass Trials']);
      member(two, false);
      expect(inRun(), ['Saga 1']);
      member(two, true);
      expect(inRun(), ['Saga 1', 'Saga 2', 'The Glass Trials']);
      member(glass, false);
      expect(inRun(), ['Saga 1', 'Saga 2']);
    });

    test('that was asked for by itself stays', () {
      member(two, false);
      member(glass, true);
      expect(inRun(), ['Saga 1', 'The Glass Trials']);
    });

    test('a list no longer counts as a member of its own is there once', () {
      ops.apply(
        (_) => [
          listChange(
            list,
            members: [
              {'entry': glass, 'in': true, 'excluded': true},
            ],
          ),
        ],
      );
      final l = ops.state.list(list)!;
      expect([for (final m in l.members) m.entry.title], ['Saga 1', 'Saga 2']);
      expect([for (final m in l.excluded) m.entry.title], ['The Glass Trials']);
    });
  });

  test('a planned game started in one slot keeps the others', () {
    final e = ops.add('Ember Crown');
    final modern = uid(0xc1), hand = uid(0xc2);
    ops.apply(
      (s) => [
        planChange(s, e, person: kim, slots: [modern]),
      ],
    );
    ops.apply(
      (s) => startChanges(s, e, person: kim, started: ops.today, slots: [hand]),
    );
    final p = ops.state.entries[e]!.playthroughs.single;
    expect(p.state, 'inProgress');
    expect(p.slots, {modern, hand});
  });

  group('a film with a plan, watched by', () {
    late String film;
    void plan(List<String> who) {
      film = ops.add('Kelp Street', type: 'Movie');
      ops.apply((s) => [planChange(s, film, person: kim, who: who)]);
    }

    void watched(List<String>? who) => ops.apply(
      (s) => watchedChanges(s, film, person: kim, who: who, date: ops.today),
    );
    List<(String, String)> plays() => [
      for (final p in ops.state.entries[film]!.playthroughs)
        (p.state, [for (final x in p.who) x == kim ? 'Kim' : 'Dana'].join('+')),
    ];

    test('one of the two who planned it: the plan stays', () {
      plan(people);
      watched([kim]);
      expect(plays(), [('finished', 'Kim'), ('planned', 'Kim+Dana')]);
    });

    test('more than who planned it: all of them have seen it', () {
      plan([kim]);
      watched(people);
      expect(plays(), [('finished', 'Kim+Dana')]);
    });

    test('nobody named: who planned it', () {
      plan(people);
      watched(null);
      expect(plays(), [('finished', 'Kim+Dana')]);
    });
  });

  group('who a film waits for with Kim', () {
    late String film;
    List<String>? who() => ops.state.waitsWith(ops.state.entries[film]!, kim);
    setUp(() => film = ops.add('Kelp Street', type: 'Movie'));
    void together() => ops.apply(
      (s) => queueEntryChanges(s, kim, 'Together', film, household: people),
    );

    test('in no backlog: nobody', () => expect(who(), isNull));

    test('in the Together backlog, also once seen before: both', () {
      together();
      expect(who(), people);
      finish(film, '2026-03-01');
      expect(who(), isNull, reason: 'done');
      together();
      expect(who(), people, reason: 'asked for again');
    });

    test('in a Together run: both, until they have seen it', () {
      ops.apply(
        (_) => [
          listChange(
            list,
            values: {'name': 'Films', 'kind': 'Other', 'owners': people},
            members: [
              {'entry': film, 'in': true},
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
          queue: 'Together',
          household: people,
        ),
      );
      expect(who(), people);
      finish(film, '2026-12-09');
      expect(who(), isNull);
    });

    test('planned or in Solo by one of them: nobody', () {
      together();
      ops.apply((s) => queueEntryChanges(s, dana, 'Solo', film));
      expect(who(), isNull);
    });
  });

  group('a playthrough whose beginning is undone after', () {
    late String game;
    late MediaRecord begun;
    setUp(() => game = ops.add('Kelp Street'));

    /// The state folded whole, and as each write arrives in [order].
    void ends(void Function(MediaState) check, List<MediaRecord> order) {
      check(ops.state);
      final p = MediaProjection();
      final first = [
        for (final r in ops.all)
          if (!order.contains(r)) r,
      ];
      p.update(first, today: ops.today);
      for (var n = 1; n < order.length; n++) {
        p.update([...first, ...order.take(n)], today: ops.today);
      }
      check(p.update([...first, ...order], today: ops.today));
    }

    MediaRecord undo(MediaRecord r) =>
        ops.op(writerA, 9000, 'media.undo', mediaSpace, {'retracts': r.id});

    for (final to in ['finished', 'dropped', 'inProgress']) {
      test('the other device went on with it ($to) stays theirs', () {
        begun = ops
            .apply(
              (s) => to == 'inProgress'
                  ? [planChange(s, game, person: kim, who: people)]
                  : startChanges(
                      s,
                      game,
                      person: kim,
                      who: people,
                      started: '2026-12-01',
                    ),
            )
            .single;
        final on = ops
            .apply(
              (s) => switch (to) {
                'finished' => finishChanges(
                  s,
                  game,
                  person: dana,
                  date: ops.today,
                ),
                'dropped' => [
                  dropChanges(s, game, person: dana, date: ops.today).first,
                ],
                _ => startChanges(
                  s,
                  game,
                  person: dana,
                  who: people,
                  started: ops.today,
                ),
              },
              writer: writerB,
            )
            .single;
        final back = undo(begun);
        for (final order in [
          [begun, on, back],
          [begun, back, on],
          [on, back, begun],
          [back, on, begun],
        ]) {
          ends((s) {
            final p = s.entries[game]!.playthroughs.single;
            expect(p.state, to);
            expect(p.who, people);
            expect(p.started, to == 'inProgress' ? ops.today : null);
          }, order);
        }
        // That taken back too, nothing is left of it.
        ops.op(writerB, 9001, 'media.undo', mediaSpace, {'retracts': on.id});
        expect(ops.state.entries[game]!.playthroughs, isEmpty);
      });
    }

    test('nobody went on with goes', () {
      begun = ops
          .apply(
            (s) => startChanges(s, game, person: kim, started: '2026-12-01'),
          )
          .single;
      final back = undo(begun);
      ends((s) => expect(s.entries[game]!.playthroughs, isEmpty), [
        begun,
        back,
      ]);
    });

    test('was only given other people keeps the first ones', () {
      ops.apply(
        (s) => startChanges(s, game, person: kim, started: '2026-12-01'),
      );
      final id = ops.state.entries[game]!.playthroughs.single.id;
      final shared = ops
          .apply(
            (s) => [
              playthroughChange(s, game, {'id': id, 'who': people}),
            ],
          )
          .single;
      ops.apply((s) => finishChanges(s, game, person: kim, date: ops.today));
      undo(shared);
      expect(ops.state.entries[game]!.playthroughs.single.who, [kim]);
    });
  });

  test('a list whose creation was undone goes on a new day too', () {
    final p = MediaProjection();
    final made = ops.op(
      writerB,
      3000,
      'list.edit',
      list,
      createListChange(id: list, name: 'Oops').value,
    );
    expect(p.update([...ops.all], today: '2026-12-10').lists, hasLength(1));
    ops.op(writerB, 3001, 'media.undo', mediaSpace, {'retracts': made.id});
    expect(p.update([...ops.all], today: '2026-12-11').lists, isEmpty);
  });
}
