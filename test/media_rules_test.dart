import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/domain/current_operation.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_import.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/presentation/startup_screens.dart';

import 'support/media_ops.dart';

/// Rules settled by the r1 format review (design/media.md §2-§5) before the
/// Media format freezes.
const today = '2026-12-09';

MediaState fold(MediaOps ops) => MediaState.fold(ops.all, today: today);

void apply(MediaOps ops, String writer, int clock, List<MediaChange> changes) {
  for (final (i, c) in changes.indexed) {
    ops.op(writer, clock + i, c.family, c.subject, c.value);
  }
}

List<int> plan(List<Map<String, Object?>> actions) => utf8.encode(
  jsonEncode({
    'format': 'tandemlog.media-import-plan',
    'version': 1,
    'sources': [
      {'kind': 'test', 'path': 'x', 'sha256': 'a' * 64},
    ],
    'actions': actions,
  }),
);

/// A record a later app could write: valid identity and hash, value outside
/// what this app knows.
String laterRecord(String family, String subject, Map<String, dynamic> value) {
  final op = CurrentOperation(
    module: mediaModule,
    space: mediaSpace,
    author: writerA,
    writer: writerA,
    sequence: 1,
    clock: '1',
    subject: subject,
    family: family,
    revision: 1,
    value: value,
    predecessor: '0' * 64,
  );
  return op.encode();
}

void main() {
  group('a later value reads as "update the app", not corruption', () {
    test('new enum values, wider bounds and new date shapes', () {
      final base = {
        'values': {
          'type': 'Game',
          'title': 'Bastion',
          'partOf': null,
          'status': 'Backlog',
          'parkedReason': null,
          'who': ['Lee'],
          'added': null,
        },
        'manual': <String, Object?>{},
        'auto': <String, Object?>{},
        'slots': <String, Object?>{},
        'autoSlots': <String>[],
        'owned': <Object?>[],
        'notes': <Object?>[],
        'playthroughs': <Object?>[],
      };
      Map<String, dynamic> with_(String key, Object? value) {
        final v = jsonDecode(jsonEncode(base)) as Map<String, dynamic>;
        (v['values'] as Map)[key] = value;
        return v;
      }

      final later = [
        laterRecord('entry.import', uid(1), with_('status', 'Wishlist')),
        laterRecord('entry.import', uid(1), with_('type', 'Podcast')),
        laterRecord('entry.import', uid(1), with_('title', 'x' * 501)),
        laterRecord('entry.import', uid(1), with_('added', '2026-W49')),
        laterRecord('entry.status', uid(1), {
          'status': 'Finished',
          'parkedReason': null,
          'playthrough': {'id': uid(9), 'level': 'Platinum'},
        }),
        laterRecord('owned.edit', uid(1), {
          'owned': {'id': uid(9), 'format': 'subscription'},
        }),
        laterRecord('slot.edit', uid(2), {
          'values': {'candidates': 'genre'},
        }),
        laterRecord('entry.auto', uid(1), {
          'auto': {'opencritic': 101},
        }),
      ];
      for (final raw in later) {
        expect(
          () => MediaRecord.decode(raw),
          throwsA(
            isA<FormatException>().having(
              (e) => needsAppUpdate(e.message),
              'needsAppUpdate',
              isTrue,
            ),
          ),
          reason: raw,
        );
      }
    });

    test('a damaged record is still an integrity failure', () {
      final raw = laterRecord('entry.auto', uid(1), {
        'auto': {'opencritic': 90},
      });
      final damaged = raw.replaceFirst('"opencritic":90', '"opencritic":91');
      expect(
        () => MediaRecord.decode(damaged),
        throwsA(
          isA<FormatException>().having(
            (e) => needsAppUpdate(e.message),
            'needsAppUpdate',
            isFalse,
          ),
        ),
      );
      // The app's own builders still refuse bad values outright.
      expect(
        () => validateMediaValue('entry.auto', uid(1), mediaSpace, {
          'auto': {'opencritic': 101},
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => needsAppUpdate(e.message),
            'needsAppUpdate',
            isFalse,
          ),
        ),
      );
    });
  });

  group('partial playthrough dates', () {
    test('YYYY and YYYY-MM are accepted and sort before their days', () {
      final ops = MediaOps();
      ops.entry(
        writerA,
        1,
        uid(1),
        'Bastion',
        status: 'Finished',
        playthroughs: [
          finishedPlay(uid(901), started: '2015-03-01', finished: '2015-04'),
          finishedPlay(uid(902), finished: '2015'),
          finishedPlay(uid(903), started: '2014-12', finished: '2015-01-02'),
          finishedPlay(uid(904), started: '2015-03'),
        ],
      );
      ops.op(writerA, 2, 'playthrough.edit', uid(1), {
        'playthrough': {
          'id': uid(905),
          'finished': '2016',
          'ended': 'finished',
        },
      });
      final plays = fold(ops).entries[uid(1)]!.playthroughs;
      expect(
        [for (final p in plays) p.id],
        [uid(903), uid(902), uid(904), uid(901), uid(905)],
      );
      expect(plays[1].finished, '2015');
      for (final bad in ['2015-13', '15', '2015-1', '2015-02-30']) {
        expect(
          () => validateMediaValue('playthrough.edit', uid(1), mediaSpace, {
            'playthrough': {'id': uid(9), 'finished': bad},
          }),
          throwsFormatException,
          reason: bad,
        );
      }
      // Status commands take a partial date too ("beat it in 2015").
      final c = statusChange(
        fold(ops),
        uid(1),
        MediaStatusAction.finish,
        date: '2015',
      );
      expect((c.value['playthrough'] as Map)['finished'], '2015');
    });
  });

  group('an entry exists only while its creation does', () {
    test('Undo of the creating import leaves no ghost behind', () {
      final ops = MediaOps();
      final created = ops.entry(writerA, 1, uid(1), 'Bastion');
      ops.op(writerB, 2, 'entry.auto', uid(1), {
        'auto': {
          'released': '2011-07-20',
          'developers': ['Supergiant Games'],
        },
        'autoSlots': [uid(100)],
      });
      ops.op(writerA, 3, 'slot.edit', uid(100), {
        'values': {'name': 'Modern', 'position': 0},
      });
      ops.op(writerA, 4, 'list.edit', uid(50), {
        'values': {'name': 'Supergiant', 'kind': 'Developer'},
        'members': [
          {'entry': uid(1), 'excluded': false, 'manualPosition': 0},
        ],
      });
      ops.op(writerB, 5, 'note.edit', uid(1), {
        'note': {
          'id': uid(800),
          'date': '2026-12-09',
          'text': 'mods',
          'playthrough': null,
        },
      });
      var state = fold(ops);
      expect(state.entries[uid(1)]!.title, 'Bastion');
      expect(state.slots.single.candidate!.id, uid(1));
      ops.op(writerA, 6, 'media.undo', mediaSpace, {'retracts': created.id});
      state = fold(ops);
      expect(state.entries, isEmpty);
      expect(state.search(''), isEmpty);
      expect(state.lists.single.total, 0);
      expect(state.lists.single.next, isNull);
      expect(state.slots.single.candidate, isNull);
      expect(state.listsOf, isEmpty);
      // The same plan key imports again instead of reading as present.
      final again = MediaImportPlan.decode(
        plan([
          {
            'label': 'again',
            'entries': [
              {'key': 'id:${uid(1)}', 'title': 'Bastion'},
            ],
          },
        ]),
      );
      final (changes, report) = again.actions.single.changes(state);
      expect(report.entriesNew, ['id:${uid(1)}']);
      expect(changes.single.family, 'entry.import');
      // Incremental application agrees with a whole fold.
      final projection = MediaProjection();
      for (var i = 1; i <= ops.all.length; i++) {
        projection.update(ops.all.take(i), today: today);
      }
      expect(projection.state.entries, isEmpty);
    });

    test('an app Add exists through its titled edit; Undo removes it', () {
      final ops = MediaOps();
      final add = addEntryChange(id: uid(2), title: 'Hades');
      final created = ops.op(writerA, 1, add.family, add.subject, add.value);
      ops.op(writerB, 2, 'entry.edit', uid(2), {
        'values': {'partOf': 'Saga'},
      });
      expect(fold(ops).entries[uid(2)]!.title, 'Hades');
      ops.op(writerA, 3, 'media.undo', mediaSpace, {'retracts': created.id});
      expect(fold(ops).entries, isEmpty);
      // A later rename by anyone keeps an entry (a deliberate title).
      ops.op(writerB, 4, 'entry.edit', uid(2), {
        'values': {'title': 'Hades II'},
      });
      expect(fold(ops).entries[uid(2)]!.title, 'Hades II');
    });
  });

  test('incremental delivery of the review fixture equals a whole fold', () {
    final records = [
      for (final line in const LineSplitter().convert(
        File('test/fixtures/media/review-r1.operations').readAsStringSync(),
      ))
        MediaRecord.decode(line),
    ];
    String snapshot(MediaState s) => jsonEncode({
      'entries': [
        for (final e
            in (s.entries.values.toList()
              ..sort((a, b) => a.id.compareTo(b.id))))
          e.toJson(),
      ],
      'lists': [for (final l in s.lists) l.toJson()],
      'listsOf': {
        for (final e in s.listsOf.entries)
          e.key: [for (final l in e.value) l.id],
      },
    });
    final whole = snapshot(MediaState.fold(records, today: today));
    for (var seed = 0; seed < 30; seed++) {
      final random = Random(seed);
      final order = [...records]..shuffle(random);
      final projection = MediaProjection();
      for (var i = 1; i <= order.length; i++) {
        projection.update(order.take(i), today: today);
      }
      expect(snapshot(projection.state), whole, reason: 'seed $seed');
    }
  });

  group('replays', () {
    test('a replay is never a list Next and counts as done', () {
      final ops = MediaOps();
      ops.entry(
        writerA,
        1,
        uid(1),
        'Bastion',
        manual: {'target': '100%'},
        auto: {'released': '2011'},
        playthroughs: [finishedPlay(uid(900), finished: '2014-01-02')],
      );
      ops.entry(writerA, 2, uid(2), 'Transistor', auto: {'released': '2014'});
      ops.entry(
        writerA,
        3,
        uid(3),
        'Pyre',
        status: 'Finished',
        auto: {'released': '2017'},
      );
      ops.op(writerA, 4, 'list.edit', uid(50), {
        'values': {'name': 'Supergiant', 'kind': 'Developer', 'position': 0},
        'members': [
          for (final n in [1, 2, 3]) {'entry': uid(n), 'excluded': false},
        ],
      });
      final list = fold(ops).lists.single;
      expect(fold(ops).entries[uid(1)]!.replay, isTrue);
      expect(list.next!.title, 'Transistor');
      expect(list.done, 2);
      expect(list.toJson()['done'], 2);
      expect(list.total, 3);
    });
  });

  group('notes', () {
    test('same-day notes order by their first write, newest first', () {
      final ops = MediaOps();
      ops.entry(writerA, 1, uid(1), 'X');
      // IDs sort opposite to write order.
      for (final (clock, id, text) in [
        (2, uid(0x8ff), 'first'),
        (3, uid(0x801), 'second'),
        (4, uid(0x8fe), 'third'),
      ]) {
        ops.op(writerA, clock, 'note.edit', uid(1), {
          'note': {
            'id': id,
            'date': '2026-12-09',
            'text': text,
            'playthrough': null,
          },
        });
      }
      // Editing the first note later does not move it.
      ops.op(writerA, 5, 'note.edit', uid(1), {
        'note': {'id': uid(0x8ff), 'text': 'first, edited'},
      });
      expect(
        [for (final n in fold(ops).entries[uid(1)]!.notes) n.text],
        ['third', 'second', 'first, edited'],
      );
    });
  });

  group('status commands', () {
    test('closing a status closes every open playthrough', () {
      final ops = MediaOps();
      ops.entry(writerA, 1, uid(1), 'X');
      apply(
        ops,
        writerA,
        10,
        statusChanges(
          fold(ops),
          uid(1),
          MediaStatusAction.start,
          date: '2026-12-01',
          playthroughId: uid(901),
        ),
      );
      final finish = statusChanges(
        fold(ops),
        uid(1),
        MediaStatusAction.finish,
        date: '2026-12-05',
      );
      final finishOp = ops.op(
        writerA,
        20,
        finish.single.family,
        finish.single.subject,
        finish.single.value,
      );
      apply(
        ops,
        writerA,
        30,
        statusChanges(
          fold(ops),
          uid(1),
          MediaStatusAction.start,
          date: '2026-12-06',
          playthroughId: uid(902),
        ),
      );
      ops.op(writerA, 40, 'media.undo', mediaSpace, {'retracts': finishOp.id});
      var e = fold(ops).entries[uid(1)]!;
      expect(e.playthroughs.where((p) => p.ended == 'open'), hasLength(2));
      final close = statusChanges(
        fold(ops),
        uid(1),
        MediaStatusAction.finish,
        date: '2026-12-08',
      );
      expect(close.map((c) => c.family), ['entry.status', 'playthrough.edit']);
      apply(ops, writerA, 50, close);
      e = fold(ops).entries[uid(1)]!;
      expect(e.playthroughs.where((p) => p.ended == 'open'), isEmpty);
      expect(e.playthroughs.where((p) => p.repaired), isEmpty);
      expect(
        {for (final p in e.playthroughs) p.id: p.ended},
        {uid(901): 'unfinished', uid(902): 'finished'},
      );
    });
  });

  group('lists', () {
    test('re-adding a removed member starts included', () {
      final c = listChange(
        uid(50),
        members: [
          {'entry': uid(1), 'in': true, 'manualPosition': 3},
        ],
      );
      expect((c.value['members'] as List).single, {
        'entry': uid(1),
        'in': true,
        'excluded': false,
        'manualPosition': 3,
      });
    });

    test('a list replay forgets entries it no longer names', () {
      final ops = MediaOps();
      ops.entry(writerA, 1, uid(1), 'A');
      ops.entry(writerA, 2, uid(2), 'B');
      ops.op(writerA, 3, 'list.edit', uid(50), {
        'values': {'name': 'L'},
        'members': [
          {'entry': uid(1), 'manualPosition': 0},
        ],
      });
      final added = ops.op(writerA, 4, 'list.edit', uid(50), {
        'values': <String, Object?>{},
        'members': [
          {'entry': uid(2), 'manualPosition': 1},
        ],
      });
      final projection = MediaProjection()..update(ops.all, today: today);
      ops.op(writerA, 5, 'media.undo', mediaSpace, {'retracts': added.id});
      projection.update(ops.all, today: today);
      expect(projection.state.lists.single.total, 1);
      final lists = projection.rebuiltLists;
      ops.op(writerA, 6, 'entry.edit', uid(2), {
        'values': {'title': 'B2'},
      });
      projection.update(ops.all, today: today);
      expect(projection.rebuiltLists, lists, reason: 'B is in no list');
    });
  });

  group('import plans', () {
    test('import status changes never reuse a playthrough', () {
      Map<String, Object?> edit(String status) => {
        'label': status,
        'edits': [
          {'entry': 'k', 'status': status},
        ],
      };
      final ops = MediaOps();
      final first = MediaImportPlan.decode(
        plan([
          {
            'label': 'one',
            'entries': [
              {'key': 'k', 'title': 'Bastion'},
            ],
          },
          edit('In progress'),
          edit('Finished'),
          edit('Backlog'),
        ]),
      );
      var clock = 1;
      for (final a in first.actions) {
        apply(ops, writerA, clock, a.changes(fold(ops), today: today).$1);
        clock += 10;
      }
      var e = fold(ops).entries[entryIdForKey('k')]!;
      expect(e.playthroughs.single.started, today, reason: 'Start is dated');
      expect(e.playthroughs.single.finished, today);
      // A second plan finishes it again: a new playthrough, the first kept.
      final second = MediaImportPlan.decode(
        plan([
          {
            'label': 'two',
            'edits': [
              {'entry': 'k', 'status': 'Finished', 'date': '2015'},
            ],
          },
        ]),
      );
      apply(
        ops,
        writerA,
        clock,
        second.actions.single.changes(fold(ops), today: today).$1,
      );
      e = fold(ops).entries[entryIdForKey('k')]!;
      expect(e.playthroughs, hasLength(2));
      expect(e.playthroughs.map((p) => p.finished), ['2015', today]);
    });

    test('a same-action edit merges source IDs per source', () {
      final p = MediaImportPlan.decode(
        plan([
          {
            'label': 'one',
            'entries': [
              {
                'key': 'k',
                'title': 'Bastion',
                'manual': {
                  'ids': {'igdb': 1, 'hltb': '2'},
                },
              },
            ],
            'edits': [
              {
                'entry': 'k',
                'manual': {
                  'ids': {'opencritic': '3', 'hltb': '4'},
                },
              },
            ],
          },
        ]),
      );
      final (changes, _) = p.actions.single.changes(MediaState.empty());
      expect((changes.single.value['manual'] as Map)['ids'], {
        'igdb': '1',
        'hltb': '4',
        'opencritic': '3',
      });
    });

    test('plan keys with control characters are refused', () {
      for (final key in ['a\nb', 'a\u0000', 'tab\there']) {
        final p = MediaImportPlan.decode(
          plan([
            {
              'label': 'one',
              'entries': [
                {'key': key, 'title': 'X'},
              ],
            },
          ]),
        );
        expect(
          () => p.actions.single.changes(MediaState.empty()),
          throwsA(isA<MediaInputFailure>()),
          reason: jsonEncode(key),
        );
      }
    });
  });
}
