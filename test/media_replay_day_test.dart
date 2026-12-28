import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';

/// A replay counts from the day after the last time there is, also one that a
/// source recorded today or, from another time zone, tomorrow (design/media.md
/// §3 "Counting from a date").
void main() {
  const people = [kim, dana];
  final list = uid(0xa1), run = uid(0xa2);
  late MediaOps ops;
  late String entry;

  setUp(() => ops = MediaOps(today: '2026-12-14'));

  /// A source records [person]'s watch, of a show its [episode].
  void seen(String day, {String? episode, List<String> who = const [kim]}) =>
      ops.apply(
        (s) => [
          autoEntryChange(
            s,
            entry,
            source: 'player',
            auto: {
              'watches': {
                for (final p in who) mediaWatchKey(p, day, episode): true,
              },
            },
          )!,
        ],
      );

  void show({int episodes = 4}) => entry = ops.add(
    'Kelp Street',
    type: 'Show',
    auto: {'episodes': episodes},
  );

  void inRun({List<String> owners = const [], String queue = 'Solo'}) {
    ops.apply(
      (_) => [
        listChange(
          list,
          values: {'name': 'Evenings', 'kind': 'Other', 'owners': owners},
          members: [
            {'entry': entry, 'in': true},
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
        household: people,
      ),
    );
  }

  List<String> backlog(String queue) => [
    for (final r in ops.state.view(kim).backlog(queue)) r.entry!.title,
  ];

  for (final (finale, from) in [
    ('2026-12-14', '2026-12-15'),
    ('2026-12-15', '2026-12-16'),
  ]) {
    group('last watched on $finale, asked for again on 2026-12-14:', () {
      for (final queue in mediaQueues) {
        final who = queue == 'Solo' ? [kim] : people;

        test('a show put back in $queue starts over', () {
          show();
          for (var n = 1; n < 4; n++) {
            seen('2026-12-1$n', episode: 's1e$n', who: who);
          }
          seen(finale, episode: 's1e4', who: who);
          ops.apply(
            (s) => queueEntryChanges(s, kim, queue, entry, household: people),
          );
          expect(ops.state.queue(kim, queue)!.rows.single.since, from);
          expect(backlog(queue), ['Kelp Street']);
          expect(ops.state.passOf(ops.state.entries[entry]!, kim), isNull);

          for (var n = 1; n < 4; n++) {
            ops.today = '2026-12-2$n';
            seen(ops.today, episode: 's1e$n', who: who);
            final pass = ops.state.passOf(ops.state.entries[entry]!, kim)!;
            expect(pass.watched, n);
          }
          ops.today = '2026-12-24';
          seen(ops.today, episode: 's1e4', who: who);
          expect(backlog(queue), isEmpty);
          expect(ops.state.passOf(ops.state.entries[entry]!, kim), isNull);
        });

        test('a film put back in $queue stays there until the next watch', () {
          entry = ops.add('Kelp Street', type: 'Movie');
          seen(finale, who: who);
          ops.apply(
            (s) => queueEntryChanges(s, kim, queue, entry, household: people),
          );
          expect(ops.state.queue(kim, queue)!.rows.single.since, from);
          expect(backlog(queue), ['Kelp Street']);
          ops.today = '2026-12-20';
          expect(backlog(queue), ['Kelp Street']);
          seen(ops.today, who: who);
          expect(backlog(queue), isEmpty);
        });
      }

      test('a run waits for the next time', () {
        entry = ops.add('Kelp Street', type: 'Movie');
        inRun();
        seen(finale);
        expect(ops.state.runs.single.members, hasLength(1));
        expect(
          ops.state.runDone(ops.state.runs.single, ops.state.entries[entry]!),
          isTrue,
        );
        ops.apply(
          (s) => [
            runMemberSinceChange(
              s,
              run,
              entry,
              s.runReplayDay(s.run(run)!, s.entries[entry]!),
            ),
          ],
        );
        final s = ops.state, e = s.entries[entry]!;
        expect(s.runs.single.memberSince[entry], from);
        expect(s.runDone(s.runs.single, e), isFalse);
        expect(s.runReplay(s.runs.single, e), isTrue);
      });

      test('a planned rewatch stays planned', () {
        show();
        for (var n = 1; n < 4; n++) {
          seen('2026-12-1$n', episode: 's1e$n');
        }
        seen(finale, episode: 's1e4');
        ops.apply((s) => [planChange(s, entry, person: kim)]);
        final p = ops.state.entries[entry]!.playthroughs.single;
        expect(p.state, 'planned');
        expect(p.plannedOn, from);
      });
    });
  }

  test('the first episode watched again today is where it starts', () {
    show();
    for (var n = 1; n < 5; n++) {
      seen('2026-03-1$n', episode: 's1e$n');
    }
    seen('2026-12-14', episode: 's1e1');
    ops.apply((s) => queueEntryChanges(s, kim, 'Solo', entry));
    expect(ops.state.queue(kim, 'Solo')!.rows.single.since, '2026-12-14');
    expect(ops.state.passOf(ops.state.entries[entry]!, kim)!.watched, 1);
  });

  test('the end of a rewatch nobody started is an end too', () {
    show(episodes: 2);
    seen('2026-03-01', episode: 's1e1');
    seen('2026-03-02', episode: 's1e2');
    seen('2026-12-13', episode: 's1e1');
    seen('2026-12-14', episode: 's1e2');
    ops.apply((s) => queueEntryChanges(s, kim, 'Solo', entry));
    expect(ops.state.queue(kim, 'Solo')!.rows.single.since, '2026-12-15');
  });

  test('an older finish changes nothing', () {
    entry = ops.add('Kelp Street', type: 'Movie');
    seen('2026-12-13');
    ops.apply((s) => queueEntryChanges(s, kim, 'Solo', entry));
    expect(ops.state.queue(kim, 'Solo')!.rows.single.since, '2026-12-14');
  });

  test('across the end of the year', () {
    ops.today = '2026-12-31';
    entry = ops.add('Kelp Street', type: 'Movie');
    seen('2027-01-01');
    ops.apply((s) => queueEntryChanges(s, kim, 'Solo', entry));
    expect(ops.state.queue(kim, 'Solo')!.rows.single.since, '2027-01-02');
    expect(backlog('Solo'), ['Kelp Street']);
  });
}
