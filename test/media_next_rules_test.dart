import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_import.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';

// rc.11 Next rules (design/media.md §3 "Runs", "Slots"), on invented data:
// a Series slot suggests games only, a planned replay counts in the run's
// company, a member saved for last, and a slot that follows one series.

const _household = [kim, dana];

/// A Series list of [titles] (released in order) with a Solo run of Kim's.
({String list, String run, List<String> entries}) _series(
  MediaOps ops,
  String name,
  List<String> titles, {
  int base = 0x100,
  String type = 'Game',
  List<String> types = const [],
}) {
  final entries = [
    for (final (i, t) in titles.indexed)
      ops.add(
        t,
        type: i < types.length ? types[i] : type,
        auto: {'released': '${2001 + i}-01-01'},
      ),
  ];
  final list = uid(base), run = uid(base + 1);
  ops.apply(
    (s) => [
      createListChange(id: list, name: name, kind: 'Series'),
      listChange(
        list,
        members: [
          for (final e in entries) {'entry': e, 'in': true},
        ],
      ),
    ],
  );
  ops.apply(
    (s) => createRunChanges(s, id: run, list: list, person: kim, queue: 'Solo'),
  );
  return (list: list, run: run, entries: entries);
}

void _finish(MediaOps ops, String entry, {List<String>? who}) {
  ops.apply(
    (s) => startChanges(s, entry, person: kim, who: who, started: '2025-01'),
  );
  ops.apply((s) => finishChanges(s, entry, person: kim, date: '2025-02'));
}

String? _open(MediaState s, String slot) => s
    .view(kim)
    .openSlots
    .where((o) => o.slot.id == slot)
    .firstOrNull
    ?.candidate
    ?.title;

void main() {
  test('a Series slot suggests a game: a run of films is passed over, a '
      'mixed run offers its first game', () {
    final ops = MediaOps();
    // Created last, so on top of the Solo queue: a films run, then games.
    final games = _series(ops, 'Starfall', ['Starfall', 'Starfall II']);
    final mixed = _series(
      ops,
      'Comet saga',
      ['Comet (film)', 'Comet Racer'],
      base: 0x200,
      types: ['Movie', 'Game'],
    );
    final films = _series(
      ops,
      'Hedgehog films',
      ['Hedgehog', 'Hedgehog 2'],
      base: 0x300,
      type: 'Movie',
    );
    final slot = uid(0x900);
    ops.apply(
      (s) => [
        slotChange(slot, {
          'name': 'Series',
          'person': kim,
          'position': 0,
          'candidates': 'series',
        }),
      ],
    );
    var s = ops.state;
    expect(
      [for (final r in s.view(kim).backlog('Solo')) r.run!.list.name],
      ['Hedgehog films', 'Comet saga', 'Starfall'],
    );
    // The films run's Next is a film; the slot skips it and the mixed run
    // offers its game, not the film that is the run's own Next.
    expect(s.runProgress(s.run(films.run)!).next?.title, 'Hedgehog');
    expect(s.runProgress(s.run(mixed.run)!).next?.title, 'Comet (film)');
    expect(_open(s, slot), 'Comet Racer');
    expect(
      s.view(kim).openSlots.single.run?.id,
      mixed.run,
      reason: 'the slot names the series it follows',
    );
    _finish(ops, mixed.entries[1]);
    s = ops.state;
    expect(_open(s, slot), 'Starfall');
    expect(s.view(kim).slotLabel(s.slots.single), 'Series: Starfall');
    expect(games.entries, hasLength(2));
  });

  test('a planned replay counts in the run\'s company', () {
    final ops = MediaOps();
    final r = _series(ops, 'Rift', ['Rift One', 'Rift Two']);
    for (final e in r.entries) {
      _finish(ops, e);
    }
    var s = ops.state;
    var p = s.runProgress(s.run(r.run)!);
    expect((p.done, p.total, p.next), (2, 2, null));

    // A co-op replay with Dana: not Kim's solo run's Next or count, and the
    // finished Solo row stays hidden.
    ops.apply(
      (s) => [planChange(s, r.entries[0], person: kim, who: _household)],
    );
    ops.apply(
      (s) => [
        queueAddChange(s, kim, 'Solo', r.entries[0], kind: 'entry'),
        queueAddChange(
          s,
          kim,
          'Together',
          r.entries[0],
          kind: 'entry',
          household: _household,
        ),
      ],
    );
    s = ops.state;
    p = s.runProgress(s.run(r.run)!);
    expect((p.done, p.next), (2, null));
    expect(s.entries[r.entries[0]]!.plannedFor(kim, 'Solo'), isNull);
    expect(s.entries[r.entries[0]]!.plannedFor(kim, 'Together'), isNotNull);
    expect(
      [for (final x in s.view(kim).backlog('Solo')) x.run?.list.name ?? '-'],
      ['Rift'],
      reason: 'the finished entry row stays hidden in Solo',
    );
    expect(
      [for (final x in s.view(kim).backlog('Together')) x.entry?.title],
      ['Rift One'],
      reason: 'not done together: the Together row shows',
    );

    // A solo replay restarts the run there (rc.7; request 2026-12-20: a
    // series replayed from its first game).
    ops.apply(
      (s) => [
        planChange(s, r.entries[0], person: kim, who: [kim]),
      ],
    );
    s = ops.state;
    p = s.runProgress(s.run(r.run)!);
    expect((p.done, p.next?.title), (1, 'Rift One'));
  });

  test(
    'a member saved for last stays counted; Next comes to it at the end',
    () {
      final ops = MediaOps();
      final r = _series(ops, 'Odyssey', [
        'Odyssey: Andromeda',
        'Odyssey Legendary 1',
        'Odyssey Legendary 2',
      ]);
      ops.apply(
        (s) => [
          runChange(
            r.run,
            members: [
              {'entry': r.entries[0], 'last': true},
            ],
          ),
        ],
      );
      var s = ops.state;
      var run = s.run(r.run)!;
      expect(run.last, {r.entries[0]});
      expect(run.members, hasLength(3));
      var p = s.runProgress(run);
      expect((p.done, p.total, p.next?.title), (0, 3, 'Odyssey Legendary 1'));
      expect(run.toJson()['last'], [r.entries[0]]);

      _finish(ops, r.entries[1]);
      _finish(ops, r.entries[2]);
      s = ops.state;
      p = s.runProgress(s.run(r.run)!);
      expect((p.done, p.next?.title), (2, 'Odyssey: Andromeda'));

      // Back in order (null) keeps its include state; `in` and `last` are
      // independent.
      ops.apply(
        (s) => [
          runChange(
            r.run,
            members: [
              {'entry': r.entries[1], 'in': false},
            ],
          ),
        ],
      );
      ops.apply(
        (s) => [
          runChange(
            r.run,
            members: [
              {'entry': r.entries[0], 'last': null},
            ],
          ),
        ],
      );
      s = ops.state;
      run = s.run(r.run)!;
      expect(run.last, isEmpty);
      expect(run.toJson().containsKey('last'), isFalse);
      expect(
        [for (final m in run.members) m.entry.title],
        ['Odyssey: Andromeda', 'Odyssey Legendary 2'],
      );
    },
  );

  test('a series slot that follows one series; the top-Series slot passes '
      'it over', () {
    final ops = MediaOps();
    final fantasy = _series(ops, 'Final Saga', ['Final Saga', 'Final II']);
    final zelda = _series(ops, 'Hero of Time', [
      'Hero',
      'Hero II',
    ], base: 0x200);
    final top = uid(0x900), own = uid(0x901);
    ops.apply(
      (s) => [
        slotChange(top, {
          'name': 'Series',
          'person': kim,
          'position': 0,
          'candidates': 'series',
        }),
        slotChange(own, {
          'name': 'Final Saga',
          'person': kim,
          'position': 1,
          'candidates': 'series',
          'list': fantasy.list,
        }),
      ],
    );
    var s = ops.state;
    // Hero of Time was created last, so it is the top Series run either
    // way; move Final Saga above it to show the top slot skipping it.
    ops.apply(
      (s) => moveQueueRowChanges(
        s,
        kim,
        'Solo',
        fantasy.run,
        const MediaQueueTop(),
      ),
    );
    s = ops.state;
    expect(_open(s, top), 'Hero');
    expect(_open(s, own), 'Final Saga');
    final ownSlot = s.slots.firstWhere((x) => x.id == own);
    expect(ownSlot.list, fantasy.list);
    expect(s.view(kim).slotLabel(ownSlot), 'Final Saga');
    expect(
      s.view(kim).slotLabel(ownSlot, entry: s.entries[zelda.entries[0]]),
      'Final Saga',
      reason: 'a slot that follows a series always names it',
    );

    // Done with it: the slot offers nothing rather than another series.
    for (final e in fantasy.entries) {
      _finish(ops, e);
    }
    s = ops.state;
    expect(_open(s, own), isNull);
    expect(_open(s, top), 'Hero');

    // A tags slot ignores `list`; null puts the slot back on the top run.
    ops.apply(
      (s) => [
        slotChange(own, {'list': null}),
      ],
    );
    s = ops.state;
    expect(s.slots.firstWhere((x) => x.id == own).list, isNull);
  });

  test('format: member `last` is true or null and a member changes '
      'something; slot `list` is an ID', () {
    final ops = MediaOps();
    final e = ops.add('Kite Run');
    void bad(String family, String subject, Map<String, dynamic> value) =>
        expect(
          () => ops.op(writerA, 5000, family, subject, value),
          throwsA(isA<FormatException>()),
          reason: '$value',
        );
    bad('run.edit', uid(0x10), {
      'values': <String, dynamic>{},
      'members': [
        {'entry': e, 'last': false},
      ],
    });
    bad('run.edit', uid(0x10), {
      'values': <String, dynamic>{},
      'members': [
        {'entry': e},
      ],
    });
    bad('slot.edit', uid(0x11), {
      'values': {'list': 'Final Saga'},
    });
    // Records written before rc.11 keep their meaning.
    final old = ops.op(writerA, 5001, 'run.edit', uid(0x12), {
      'values': <String, dynamic>{},
      'members': [
        {'entry': e, 'in': null},
      ],
    });
    expect(old.family, 'run.edit');
  });

  test('an import plan writes a run\'s `last` and a slot\'s `list`', () {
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
              'label': 'Hero',
              'entries': [
                {'key': 'g:1', 'title': 'Hero'},
                {'key': 'g:2', 'title': 'Hero II'},
              ],
              'lists': [
                {
                  'key': 'l:1',
                  'name': 'Hero of Time',
                  'kind': 'Series',
                  'members': [
                    {'entry': 'g:1'},
                    {'entry': 'g:2'},
                  ],
                },
              ],
              'runs': [
                {
                  'key': 'r:1',
                  'list': 'l:1',
                  'person': 'Kim',
                  'queue': 'Solo',
                  'include': ['g:1', 'g:2'],
                  'last': ['g:1'],
                },
              ],
              'slots': [
                {
                  'key': 's:1',
                  'name': 'Hero',
                  'person': 'Kim',
                  'candidates': 'series',
                  'list': 'l:1',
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
    final run = s.run(runIdForKey('r:1'))!;
    expect(run.last, {entryIdForKey('g:1')});
    expect(run.chosen[entryIdForKey('g:1')], isTrue);
    expect(s.slots.single.list, listIdForKey('l:1'));
  });

  test('saving for last is one Undo', () {
    final ops = MediaOps();
    final r = _series(ops, 'Rift', ['Rift One', 'Rift Two']);
    final saved = ops.apply(
      (s) => [
        runChange(
          r.run,
          members: [
            {'entry': r.entries[0], 'last': true},
          ],
        ),
      ],
    );
    expect(
      ops.state.runProgress(ops.state.run(r.run)!).next?.title,
      'Rift Two',
    );
    ops.apply((s) => undoChanges(mediaSpace, saved));
    final s = ops.state;
    expect(s.run(r.run)!.last, isEmpty);
    expect(s.runProgress(s.run(r.run)!).next?.title, 'Rift One');
    expect(MediaRecord, isNotNull);
  });
}
