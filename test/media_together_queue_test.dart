import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_import.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';

// The one shared Together queue (design/media.md §3 "Queues"), on invented
// data: people Kim and Dana, invented titles.

const _household = [kim, dana];

List<String?> _together(MediaState s, String person) => [
  for (final r in s.view(person).backlog('Together'))
    r.entry?.title ?? r.run?.list.name,
];

void main() {
  test('one Together order that both people see and either reorders', () {
    final ops = MediaOps();
    final a = ops.add('Harbor Lights'), b = ops.add('Kite Run');
    final c = ops.add('Moss Garden');
    void add(String person, String entry, String writer) => ops.apply(
      (s) => [
        queueAddChange(
          s,
          person,
          'Together',
          entry,
          kind: 'entry',
          household: _household,
        ),
      ],
      writer: writer,
    );
    add(kim, a, writerA);
    add(dana, b, writerB); // Dana's row lands on top of the same queue.
    add(kim, c, writerA);
    var s = ops.state;
    expect(s.queues.values.where((q) => q.queue == 'Together'), hasLength(1));
    final q = s.togetherQueueOf(kim)!;
    expect(q.people, [kim, dana]..sort());
    expect(s.togetherQueueOf(dana)!.id, q.id);
    expect(q.id, mediaTogetherQueueId([kim, dana]..sort()));
    final order = ['Moss Garden', 'Kite Run', 'Harbor Lights'];
    expect(_together(s, kim), order);
    expect(_together(s, dana), order);

    // Dana moves Harbor Lights to the top; Kim moves Moss Garden to the end.
    ops.apply(
      (s) => moveQueueRowChanges(s, dana, 'Together', a, const MediaQueueTop()),
      writer: writerB,
    );
    ops.apply(
      (s) =>
          moveQueueRowChanges(s, kim, 'Together', c, const MediaQueueBottom()),
    );
    s = ops.state;
    expect(_together(s, kim), ['Harbor Lights', 'Kite Run', 'Moss Garden']);
    expect(_together(s, dana), _together(s, kim));

    // Kim removes a row: gone for both. Solo stays per person.
    ops.apply((s) => [queueRemoveChange(s, kim, 'Together', b)]);
    ops.apply((s) => [queueAddChange(s, kim, 'Solo', b, kind: 'entry')]);
    s = ops.state;
    expect(_together(s, dana), ['Harbor Lights', 'Moss Garden']);
    expect(s.view(kim).backlog('Solo'), hasLength(1));
    expect(s.view(dana).backlog('Solo'), isEmpty);
  });

  test('the first Together row starts the queue for the household', () {
    final ops = MediaOps();
    final a = ops.add('Harbor Lights');
    final change = ops
        .apply(
          (s) => [
            queueAddChange(
              s,
              dana,
              'Together',
              a,
              kind: 'entry',
              household: [kim],
            ),
          ],
        )
        .single;
    expect(change.value['people'], [kim, dana]..sort());
    expect(change.value.containsKey('person'), isFalse);
    // Later writes use the existing queue whatever household they pass.
    final b = ops.add('Kite Run');
    final next = ops
        .apply((s) => [queueAddChange(s, kim, 'Together', b, kind: 'entry')])
        .single;
    expect(next.subject, change.subject);
  });

  test('a row hides while any of the queue\'s people plays it', () {
    final ops = MediaOps();
    final a = ops.add('Harbor Lights', auto: {'released': '2020-01-01'});
    final b = ops.add('Kite Run', auto: {'released': '2020-01-01'});
    for (final e in [b, a]) {
      ops.apply(
        (s) => [
          queueAddChange(
            s,
            kim,
            'Together',
            e,
            kind: 'entry',
            household: _household,
          ),
        ],
      );
    }
    expect(_together(ops.state, dana), ['Harbor Lights', 'Kite Run']);

    // Kim starts it alone: hidden for both (being played, not removed).
    ops.apply((s) => startChanges(s, a, person: kim, started: '2026-12-01'));
    expect(_together(ops.state, dana), ['Kite Run']);
    expect(_together(ops.state, kim), ['Kite Run']);
    // Kim finishes alone: not done together, so it is back for both.
    ops.apply((s) => finishChanges(s, a, person: kim, date: '2026-12-05'));
    expect(_together(ops.state, dana), ['Harbor Lights', 'Kite Run']);

    // Dana starts it; Drop brings it back in place.
    ops.apply((s) => startChanges(s, a, person: dana, started: '2026-12-06'));
    expect(_together(ops.state, kim), ['Kite Run']);
    ops.apply(
      (s) => dropChanges(s, a, person: dana, household: _household),
      writer: writerB,
    );
    expect(_together(ops.state, kim), ['Harbor Lights', 'Kite Run']);

    // Finished together: hidden for both until it is added again.
    ops.apply(
      (s) => startChanges(
        s,
        a,
        person: kim,
        who: _household,
        started: '2026-12-07',
      ),
    );
    ops.apply((s) => finishChanges(s, a, person: kim, date: '2026-12-09'));
    expect(_together(ops.state, dana), ['Kite Run']);
    // A plan decides nothing (rc.12); planning a replay together from the
    // entry page makes the row wait again, counting from that day.
    ops.apply((s) => [planChange(s, a, person: dana)]);
    expect(_together(ops.state, kim), ['Kite Run']);
    ops.apply(
      (s) => [
        planChange(s, a, person: dana, who: _household),
        ...replayRowChanges(
          s,
          a,
          person: dana,
          who: _household,
          today: '2026-12-10',
        ),
      ],
    );
    expect(_together(ops.state, kim), ['Harbor Lights', 'Kite Run']);
    // A solo plan leaves the Together row alone.
    expect(
      replayRowChanges(ops.state, a, person: kim, today: '2026-12-10'),
      isEmpty,
    );
  });

  test('a Together run is the shared queue\'s, counted done together', () {
    final ops = MediaOps();
    final a = ops.add('Rift One', auto: {'released': '2001-01-01'});
    final b = ops.add('Rift Two', auto: {'released': '2002-01-01'});
    final list = uid(0x310), run = uid(0x311), solo = uid(0x312);
    ops.apply(
      (s) => [
        createListChange(id: list, name: 'Rift series', kind: 'Series'),
        listChange(
          list,
          members: [
            for (final e in [a, b]) {'entry': e, 'in': true},
          ],
        ),
      ],
    );
    ops.apply(
      (s) => createRunChanges(
        s,
        id: run,
        list: list,
        person: dana,
        queue: 'Together',
        household: _household,
      ),
      writer: writerB,
    );
    ops.apply(
      (s) =>
          createRunChanges(s, id: solo, list: list, person: kim, queue: 'Solo'),
    );
    var s = ops.state;
    expect(s.run(run)!.people, [kim, dana]..sort());
    expect(s.run(solo)!.people, [kim]);
    expect(_together(s, kim), ['Rift series']);
    expect(_together(s, dana), ['Rift series']);
    expect(s.queueOfRun(s.run(run)!)!.id, s.togetherQueueOf(kim)!.id);
    expect(s.view(dana).backlog('Solo'), isEmpty);

    // Kim with an outside friend: done together for Kim, not for Dana.
    ops.apply(
      (s) => startChanges(
        s,
        a,
        person: kim,
        withText: 'A friend',
        started: '2025-01',
      ),
    );
    ops.apply((s) => finishChanges(s, a, person: kim, date: '2025-02'));
    s = ops.state;
    var p = s.runProgress(s.run(run)!);
    expect((p.done, p.next?.title), (0, 'Rift One'));
    expect(s.runProgress(s.run(solo)!).done, 1);

    // Finished by both together: done for the shared run.
    ops.apply(
      (s) =>
          startChanges(s, a, person: dana, who: _household, started: '2026-01'),
    );
    ops.apply((s) => finishChanges(s, a, person: dana, date: '2026-02'));
    s = ops.state;
    p = s.runProgress(s.run(run)!);
    expect((p.done, p.total, p.next?.title), (1, 2, 'Rift Two'));
    // Next skips what either of them is playing.
    ops.apply((s) => startChanges(s, b, person: kim, started: '2026-03'));
    s = ops.state;
    expect(s.runProgress(s.run(run)!).next, isNull);

    // Moving the Solo run to Together makes it the shared queue's.
    ops.apply(
      (s) => moveToQueueChanges(
        s,
        kim,
        'Solo',
        'Together',
        solo,
        household: _household,
      ),
    );
    s = ops.state;
    expect(s.run(solo)!.queue, 'Together');
    expect(s.run(solo)!.people, [kim, dana]..sort());
    expect(_together(s, dana), ['Rift series', 'Rift series']);
    expect(s.view(kim).backlog('Solo'), isEmpty);
  });

  test('an import plan writes one shared Together queue with its run', () {
    final plan = MediaImportPlan.decode(
      utf8.encode(
        jsonEncode({
          'format': 'tandemlog.media-import-plan',
          'version': 2,
          'inputs': [
            {'kind': 'library', 'path': 'library.json', 'sha256': 'e' * 64},
          ],
          'actions': [
            {
              'label': 'Shared',
              'entries': [
                {'key': 'g:1', 'title': 'Harbor Lights'},
                {'key': 'g:2', 'title': 'Kite Run'},
              ],
              'lists': [
                {
                  'key': 'l:1',
                  'name': 'Kite series',
                  'kind': 'Series',
                  'owners': ['Kim', 'Dana'],
                  'members': [
                    {'entry': 'g:2'},
                  ],
                },
              ],
              'runs': [
                {
                  'key': 'r:1',
                  'list': 'l:1',
                  'people': ['Kim', 'Dana'],
                  'queue': 'Together',
                },
              ],
              'queues': [
                {
                  'people': ['Kim', 'Dana'],
                  'queue': 'Together',
                  'rows': [
                    {'entry': 'g:1'},
                    {'run': 'r:1'},
                  ],
                },
                {
                  'person': 'Kim',
                  'queue': 'Solo',
                  'rows': [
                    {'entry': 'g:2', 'saved': true},
                  ],
                },
              ],
            },
          ],
        }),
      ),
    );
    final ops = MediaOps();
    ops.apply((s) => plan.actions.single.changes(s, people: testPerson).$1);
    final s = ops.state;
    expect(_together(s, kim), ['Harbor Lights', 'Kite series']);
    expect(_together(s, dana), ['Harbor Lights', 'Kite series']);
    expect(s.togetherQueueOf(kim)!.people, [kim, dana]..sort());
    final run = s.run(runIdForKey('r:1'))!;
    expect(run.queue, 'Together');
    expect(run.people, [kim, dana]..sort());
    expect(s.view(kim).backlog('Solo').single.row.saved, isTrue);
    // A retry writes nothing.
    expect(plan.actions.single.changes(s, people: testPerson).$1, isEmpty);

    // A Together queue names people[], a Solo queue one person.
    for (final bad in [
      {'person': 'Kim', 'queue': 'Together', 'rows': []},
      {
        'people': ['Kim'],
        'queue': 'Solo',
        'rows': [],
      },
      {'people': [], 'queue': 'Together', 'rows': []},
    ]) {
      final p = MediaImportPlan.decode(
        utf8.encode(
          jsonEncode({
            'format': 'tandemlog.media-import-plan',
            'version': 2,
            'inputs': [
              {'kind': 'library', 'path': 'x.json', 'sha256': 'e' * 64},
            ],
            'actions': [
              {
                'label': 'Bad',
                'queues': [bad],
              },
            ],
          }),
        ),
      );
      expect(
        () => p.actions.single.changes(
          MediaState.fold(const [], today: '2026-12-10'),
          people: testPerson,
        ),
        throwsA(isA<MediaInputFailure>()),
      );
    }
  });

  test('queue.edit names people for Together and a person for Solo', () {
    final ops = MediaOps();
    final a = ops.add('Harbor Lights');
    final people = [kim, dana]..sort();
    final row = [
      {'target': a, 'kind': 'entry', 'position': 0},
    ];
    ops.op(writerA, 5000, 'queue.edit', mediaTogetherQueueId(people), {
      'people': people,
      'queue': 'Together',
      'rows': row,
    });
    for (final (subject, value) in [
      (
        mediaQueueId(kim, 'Together'),
        {'person': kim, 'queue': 'Together', 'rows': row},
      ),
      (
        mediaQueueId(kim, 'Solo'),
        {
          'people': [kim],
          'queue': 'Solo',
          'rows': row,
        },
      ),
      (
        mediaTogetherQueueId([kim]),
        {'people': people, 'queue': 'Together', 'rows': row},
      ),
      (
        mediaTogetherQueueId(people.reversed.toList()),
        {'people': people.reversed.toList(), 'queue': 'Together', 'rows': row},
      ),
    ]) {
      expect(
        () => validateMediaValue('queue.edit', subject, mediaSpace, value),
        throwsFormatException,
        reason: '$value',
      );
    }
  });
}
