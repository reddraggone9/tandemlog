import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/domain/current_operation.dart';
import 'package:tandemlog/domain/event.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';

const today = '2026-12-09';

MediaState fold(MediaOps ops) => MediaState.fold(ops.all, today: today);

void main() {
  group('manual and automatic layers', () {
    test(
      'display is manual if present, else automatic; Use automatic restores',
      () {
        final ops = MediaOps();
        final id = uid(1);
        ops.entry(
          writerA,
          1,
          id,
          'Bastion',
          auto: {'target': 'Credits', 'released': '2011-07-20'},
        );
        expect(fold(ops).entries[id]!.target, 'Credits');
        ops.op(writerA, 2, 'entry.edit', id, {
          'manual': {'target': '100%'},
        });
        expect(fold(ops).entries[id]!.target, '100%');
        // Enrichment later changes the automatic value: the manual one stays.
        ops.op(writerB, 3, 'entry.auto', id, {
          'auto': {'target': 'Credits', 'hltbMainMinutes': 420},
        });
        var e = fold(ops).entries[id]!;
        expect(e.target, '100%');
        expect(e.manual['target'], '100%');
        expect(e.auto['target'], 'Credits');
        expect(e.hltbMainMinutes, 420);
        ops.op(writerA, 4, 'entry.edit', id, {
          'useAuto': ['target'],
        });
        e = fold(ops).entries[id]!;
        expect(e.target, 'Credits');
        expect(e.isManual('target'), isFalse);
      },
    );

    test('a manual empty value is a real value', () {
      final ops = MediaOps();
      final id = uid(1);
      ops.entry(
        writerA,
        1,
        id,
        'X',
        auto: {
          'genres': ['RPG'],
        },
      );
      ops.op(writerA, 2, 'entry.edit', id, {
        'manual': {'genres': <String>[], 'released': null},
      });
      final e = fold(ops).entries[id]!;
      expect(e.list('genres'), isEmpty);
      expect(e.isManual('released'), isTrue);
      expect(e.released, isNull);
    });

    test('source IDs merge per source across layers', () {
      final ops = MediaOps();
      final id = uid(1);
      ops.entry(
        writerA,
        1,
        id,
        'X',
        auto: {
          'ids': {'igdb': '1', 'giantbomb': '2'},
        },
      );
      ops.op(writerA, 2, 'entry.edit', id, {
        'manual': {
          'ids': {'igdb': '9'},
        },
      });
      expect(fold(ops).entries[id]!.ids, {'igdb': '9', 'giantbomb': '2'});
      ops.op(writerA, 3, 'entry.edit', id, {
        'useAuto': ['ids.igdb'],
      });
      expect(fold(ops).entries[id]!.ids, {'igdb': '1', 'giantbomb': '2'});
    });

    test(
      'per-slot manual overrides beat the automatic set through refreshes',
      () {
        final ops = MediaOps();
        final id = uid(1), modern = uid(100), watch = uid(101);
        ops.entry(writerA, 1, id, 'FFXVI', autoSlots: [modern]);
        expect(fold(ops).entries[id]!.slots, {modern});
        ops.op(writerA, 2, 'entry.edit', id, {
          'slots': {modern: false, watch: true},
        });
        expect(fold(ops).entries[id]!.slots, {watch});
        ops.op(writerB, 3, 'entry.auto', id, {
          'autoSlots': [modern],
        });
        expect(fold(ops).entries[id]!.slots, {watch}, reason: 'off sticks');
        ops.op(writerA, 4, 'entry.edit', id, {
          'slots': {modern: null},
        });
        expect(fold(ops).entries[id]!.slots, {modern, watch});
      },
    );

    test('change builders never write the manual layer from enrichment', () {
      final ops = MediaOps();
      final id = uid(1);
      ops.entry(
        writerA,
        1,
        id,
        'X',
        manual: {'target': '100%'},
        auto: {'target': 'Credits'},
      );
      final state = fold(ops);
      final change = autoEntryChange(state, id, auto: {'target': 'Credits'});
      expect(change, isNull, reason: 'no real change, nothing written');
      final real = autoEntryChange(state, id, auto: {'target': '100%'})!;
      expect(real.family, 'entry.auto');
      expect(real.value.keys, ['auto']);
    });
  });

  group('lists', () {
    MediaOps zelda({String nextStatus = 'Backlog'}) {
      final ops = MediaOps();
      ops.entry(
        writerA,
        1,
        uid(1),
        'Ocarina of Time',
        status: 'Finished',
        auto: {'released': '1998-11-21'},
      );
      ops.entry(
        writerA,
        2,
        uid(2),
        'Majora',
        status: nextStatus,
        auto: {'released': '2000'},
      );
      ops.entry(
        writerA,
        3,
        uid(3),
        'Minish Cap',
        status: 'In progress',
        auto: {'released': '2004-11'},
      );
      ops.entry(
        writerA,
        4,
        uid(4),
        'Twilight Princess',
        auto: {'released': '2006-11-19'},
      );
      ops.entry(
        writerA,
        5,
        uid(5),
        'Echoes 2',
        auto: {'released': '2031-01-01'},
      );
      ops.entry(writerA, 6, uid(6), 'Mystery', manual: {});
      ops.entry(writerA, 7, uid(7), 'Zelda CD-i', auto: {'released': '1993'});
      ops.op(writerA, 8, 'list.edit', uid(50), {
        'values': {
          'name': 'Zelda',
          'kind': 'Series',
          'position': 0,
          'notes': '',
        },
        'members': [
          for (final n in [4, 2, 1, 5, 3, 6])
            {'entry': uid(n), 'excluded': false, 'manualPosition': n},
          {'entry': uid(7), 'excluded': true, 'manualPosition': 7},
        ],
      });
      return ops;
    }

    test(
      'series lists sort by release date; unknown dates last; excluded at the end',
      () {
        final list = fold(zelda()).lists.single;
        expect(
          [for (final m in list.members) m.entry.title],
          [
            'Ocarina of Time',
            'Majora',
            'Minish Cap',
            'Twilight Princess',
            'Echoes 2',
            'Mystery',
          ],
        );
        expect([for (final m in list.excluded) m.entry.title], ['Zelda CD-i']);
        expect(list.done, 1);
        expect(list.total, 6);
      },
    );

    test('Next is the first Backlog, released, not excluded member', () {
      expect(fold(zelda()).lists.single.next!.title, 'Majora');
      // In progress, Parked, Finished and Dropped members are never Next.
      for (final status in ['In progress', 'Parked', 'Finished', 'Dropped']) {
        expect(
          fold(zelda(nextStatus: status)).lists.single.next!.title,
          'Twilight Princess',
        );
      }
    });

    test(
      'a known future release is never Next; unknown counts as released',
      () {
        final ops = zelda();
        for (final n in [2, 4]) {
          ops.op(writerA, 10 + n, 'entry.status', uid(n), {
            'status': 'Finished',
            'parkedReason': null,
            'playthrough': null,
          });
        }
        expect(fold(ops).lists.single.next!.title, 'Mystery');
      },
    );

    test('a replay is Backlog with a finished playthrough, never Next', () {
      final ops = MediaOps();
      ops.entry(
        writerA,
        1,
        uid(1),
        'Bastion',
        manual: {'target': '100%'},
        playthroughs: [finishedPlay(uid(900), finished: '2014-01-02')],
      );
      ops.op(writerA, 2, 'list.edit', uid(50), {
        'values': {'name': 'Supergiant', 'kind': 'Developer', 'position': 0},
        'members': [
          {'entry': uid(1), 'excluded': false},
        ],
      });
      final state = fold(ops);
      expect(state.entries[uid(1)]!.replay, isTrue);
      // Next is the next unplayed entry (Lee's spec): a replay is played.
      expect(state.lists.single.next, isNull);
      expect(state.lists.single.done, 1);
    });

    test(
      'other lists keep manual order; members stay through every status',
      () {
        final ops = MediaOps();
        for (var i = 1; i <= 3; i++) {
          ops.entry(
            writerA,
            i,
            uid(i),
            'G$i',
            status: i == 1 ? 'Finished' : 'Backlog',
          );
        }
        ops.op(writerA, 9, 'list.edit', uid(50), {
          'values': {'name': 'Up Next', 'kind': 'Other', 'position': 0},
          'members': [
            {'entry': uid(3), 'manualPosition': 0},
            {'entry': uid(1), 'manualPosition': 1},
            {'entry': uid(2), 'manualPosition': 2},
          ],
        });
        final list = fold(ops).lists.single;
        expect(
          [for (final m in list.members) m.entry.title],
          ['G3', 'G1', 'G2'],
        );
        expect(list.next!.title, 'G3');
      },
    );
  });

  group('slots', () {
    test(
      'Series slot takes the top Series list Next; others walk lists then added',
      () {
        final ops = MediaOps();
        final retro = uid(100),
            modern = uid(101),
            series = uid(102),
            handheld = uid(103);
        ops.op(writerA, 1, 'slot.edit', retro, {
          'values': {'name': 'One-handed retro', 'position': 0},
        });
        ops.op(writerA, 2, 'slot.edit', modern, {
          'values': {'name': 'Modern', 'position': 1},
        });
        ops.op(writerA, 3, 'slot.edit', handheld, {
          'values': {'name': 'Dual-screen handheld', 'position': 2},
        });
        ops.op(writerA, 4, 'slot.edit', series, {
          'values': {'name': 'Series', 'position': 3, 'candidates': 'series'},
        });
        ops.entry(
          writerA,
          10,
          uid(1),
          'HM Mineral Town',
          status: 'In progress',
          slots: {retro: true},
        );
        ops.entry(
          writerA,
          11,
          uid(2),
          'Control',
          added: '2020-01-01',
          slots: {modern: true},
        );
        ops.entry(
          writerA,
          12,
          uid(3),
          'Alan Wake 2',
          added: '2019-01-01',
          slots: {modern: true},
        );
        ops.entry(writerA, 13, uid(4), 'Twilight Princess');
        ops.entry(writerA, 14, uid(5), 'Halo', slots: {handheld: false});
        ops.op(writerA, 20, 'list.edit', uid(50), {
          'values': {'name': 'Up Next', 'kind': 'Other', 'position': 0},
          'members': [
            {'entry': uid(2), 'manualPosition': 0},
          ],
        });
        ops.op(writerA, 21, 'list.edit', uid(51), {
          'values': {'name': 'Zelda', 'kind': 'Series', 'position': 1},
          'members': [
            {'entry': uid(4), 'manualPosition': 0},
          ],
        });
        final state = fold(ops);
        final slots = {for (final s in state.slots) s.name: s};
        expect(slots.keys, [
          'One-handed retro',
          'Modern',
          'Dual-screen handheld',
          'Series',
        ]);
        expect(
          slots['One-handed retro']!.filling.single.title,
          'HM Mineral Town',
        );
        expect(slots['One-handed retro']!.candidate, isNull);
        // The first list Next tagged Modern wins over an older tagged entry.
        expect(slots['Modern']!.candidate!.title, 'Control');
        expect(slots['Modern']!.candidateList!.name, 'Up Next');
        expect(slots['Series']!.candidate!.title, 'Twilight Princess');
        expect(slots['Dual-screen handheld']!.candidate, isNull);
        // Without a list Next, the oldest added tagged Backlog entry.
        ops.op(writerA, 22, 'list.edit', uid(50), {
          'values': {},
          'members': [
            {'entry': uid(2), 'in': false},
          ],
        });
        final later = fold(ops);
        expect(later.slots[1].candidate!.title, 'Alan Wake 2');
        expect(later.otherInProgress, isEmpty);
      },
    );
  });

  group('status and repair rule', () {
    test(
      'status builders open, close and resume playthroughs in one effect',
      () {
        final ops = MediaOps();
        ops.entry(writerA, 1, uid(1), 'BG3', manual: {'target': 'Credits'});
        var state = fold(ops);
        var c = statusChange(
          state,
          uid(1),
          MediaStatusAction.start,
          date: '2026-12-01',
          playthroughId: uid(900),
        );
        ops.op(writerA, 2, c.family, c.subject, c.value);
        state = fold(ops);
        expect(state.entries[uid(1)]!.playthroughs.single.ended, 'open');
        c = statusChange(
          state,
          uid(1),
          MediaStatusAction.park,
          reason: 'Waiting for patch',
        );
        expect(c.value['playthrough'], isNull);
        ops.op(writerA, 3, c.family, c.subject, c.value);
        state = fold(ops);
        expect(state.entries[uid(1)]!.parkedReason, 'Waiting for patch');
        expect(state.entries[uid(1)]!.playthroughs.single.ended, 'open');
        c = statusChange(state, uid(1), MediaStatusAction.start);
        expect(
          c.value['playthrough'],
          isNull,
          reason: 'resume keeps the open one',
        );
        ops.op(writerA, 4, c.family, c.subject, c.value);
        c = statusChange(
          fold(ops),
          uid(1),
          MediaStatusAction.finish,
          date: '2026-12-08',
          verdict: 'Loved it',
        );
        ops.op(writerA, 5, c.family, c.subject, c.value);
        final p = fold(ops).entries[uid(1)]!.playthroughs.single;
        expect(p.toJson(), {
          'id': uid(900),
          'started': '2026-12-01',
          'finished': '2026-12-08',
          'level': 'Credits',
          'verdict': 'Loved it',
          'ended': 'finished',
          'minutes': null,
          'platform': null,
        });
        c = statusChange(fold(ops), uid(1), MediaStatusAction.backlog);
        ops.op(writerA, 6, c.family, c.subject, c.value);
        expect(fold(ops).entries[uid(1)]!.replay, isTrue);
      },
    );

    test(
      'concurrent status edits display repaired values and write nothing',
      () {
        final ops = MediaOps();
        ops.entry(writerA, 1, uid(1), 'X');
        final base = fold(ops);
        // A starts (opens p1); B, not having seen it, sends it to Dropped
        // without a playthrough. B's status is later and wins.
        final start = statusChange(
          base,
          uid(1),
          MediaStatusAction.start,
          playthroughId: uid(901),
        );
        ops.op(writerA, 10, start.family, start.subject, start.value);
        ops.op(writerB, 11, 'entry.status', uid(1), {
          'status': 'Dropped',
          'parkedReason': null,
          'playthrough': null,
        });
        var e = fold(ops).entries[uid(1)]!;
        expect(e.status, 'Dropped');
        final open = e.playthroughs.single;
        expect(open.ended, 'unfinished');
        expect(open.repaired, isTrue);
        expect(open.finished, isNull);
        expect(ops.all, hasLength(3), reason: 'the projection wrote nothing');
        // Now B finishes the open one while A, not having seen it, resumes:
        // In progress wins with no open playthrough.
        ops.op(writerB, 20, 'entry.status', uid(1), {
          'status': 'Finished',
          'parkedReason': null,
          'playthrough': {
            'id': uid(901),
            'finished': '2026-12-08',
            'ended': 'finished',
            'level': 'Credits',
          },
        });
        ops.op(writerA, 21, 'entry.status', uid(1), {
          'status': 'In progress',
          'parkedReason': null,
          'playthrough': null,
        });
        e = fold(ops).entries[uid(1)]!;
        expect(e.status, 'In progress');
        expect(e.playthroughs.where((p) => p.synthetic).single.started, isNull);
        // The next status command writes the real values.
        final next = statusChange(
          fold(ops),
          uid(1),
          MediaStatusAction.start,
          playthroughId: uid(903),
        );
        expect((next.value['playthrough'] as Map)['id'], uid(903));
      },
    );
  });

  group('undo and order', () {
    test(
      'Undo retracts every write of its operation; an imported entry disappears',
      () {
        final ops = MediaOps();
        final imported = ops.entry(writerA, 1, uid(1), 'Old title');
        final edit = ops.op(writerA, 2, 'entry.edit', uid(1), {
          'values': {'title': 'New title'},
          'manual': {'target': '100%'},
        });
        ops.op(writerB, 3, 'entry.edit', uid(1), {
          'values': {'partOf': 'Saga'},
        });
        ops.op(writerA, 4, 'media.undo', mediaSpace, {'retracts': edit.id});
        var e = fold(ops).entries[uid(1)]!;
        expect(e.title, 'Old title');
        expect(e.isManual('target'), isFalse);
        expect(e.partOf, 'Saga');
        final undo = ops.op(writerA, 5, 'media.undo', mediaSpace, {
          'retracts': imported.id,
        });
        ops.op(writerA, 6, 'media.undo', mediaSpace, {'retracts': undo.id});
        // B's later edit does not keep a ghost: the entry's creation is
        // undone, so it no longer exists.
        expect(fold(ops).entries, isEmpty);
      },
    );

    test('the projection is independent of delivery order', () {
      final ops = MediaOps();
      ops.entry(writerA, 1, uid(1), 'A', autoSlots: [uid(100)]);
      ops.op(writerB, 1, 'entry.edit', uid(1), {
        'values': {'title': 'B wins the tie by writer'},
      });
      ops.op(writerA, 2, 'note.edit', uid(1), {
        'note': {
          'id': uid(800),
          'date': '2026-12-01',
          'text': 'mods',
          'playthrough': null,
        },
      });
      ops.op(writerB, 3, 'owned.edit', uid(1), {
        'owned': {'id': uid(700), 'platform': 'Switch', 'format': 'physical'},
      });
      final forward = jsonEncode(fold(ops).entries[uid(1)]!.toJson());
      final reversed = MediaState.fold(ops.all.reversed, today: today);
      expect(jsonEncode(reversed.entries[uid(1)]!.toJson()), forward);
      expect(reversed.entries[uid(1)]!.title, 'B wins the tie by writer');
    });
  });

  group('incremental projection', () {
    String snapshot(MediaState s) => jsonEncode({
      'entries': [
        for (final e
            in (s.entries.values.toList()
              ..sort((a, b) => a.id.compareTo(b.id))))
          e.toJson(),
      ],
      'lists': [for (final l in s.lists) l.toJson()],
      'slots': [for (final x in s.slots) x.toJson()],
      'listsOf': {
        for (final e
            in (s.listsOf.entries.toList()
              ..sort((a, b) => a.key.compareTo(b.key))))
          e.key: [for (final l in e.value) l.id],
      },
    });

    test('random batches and delivery orders equal a whole fold', () {
      final records = [
        for (final line in const LineSplitter().convert(
          File('test/fixtures/media/families-v1.operations').readAsStringSync(),
        ))
          MediaRecord.decode(line),
      ];
      // More history: concurrent edits, an out-of-order peer write and
      // an Undo of a list edit.
      final ops = MediaOps()..all.addAll(records);
      final extra = MediaOps();
      extra.op(writerB, 1005, 'entry.edit', uid(0x1), {
        'values': {'title': 'Bastion (peer, earlier clock)'},
      });
      final listEdit = extra.op(writerB, 1020, 'list.edit', uid(0x500), {
        'values': {'kind': 'Other'},
        'members': [
          {'entry': uid(0x1), 'excluded': true},
        ],
      });
      extra.op(writerB, 1021, 'media.undo', mediaSpace, {
        'retracts': listEdit.id,
      });
      extra.op(writerB, 1022, 'entry.status', uid(0x2), {
        'status': 'Backlog',
        'parkedReason': null,
        'playthrough': null,
      });
      final all = [...ops.all, ...extra.all];
      final whole = snapshot(MediaState.fold(all, today: today));
      for (var seed = 0; seed < 40; seed++) {
        final random = Random(seed);
        final order = [...all]..shuffle(random);
        final projection = MediaProjection();
        final delivered = <MediaRecord>[];
        while (delivered.length < order.length) {
          final n = 1 + random.nextInt(4);
          delivered.addAll(order.skip(delivered.length).take(n));
          projection.update(delivered, today: today);
        }
        expect(snapshot(projection.state), whole, reason: 'seed $seed');
      }
    });

    test('a newest write rebuilds only its entry and the lists naming it', () {
      final ops = MediaOps();
      for (var i = 1; i <= 50; i++) {
        ops.entry(writerA, i, uid(i), 'G$i');
      }
      ops.op(writerA, 100, 'list.edit', uid(500), {
        'values': {'name': 'L', 'kind': 'Other', 'position': 0},
        'members': [
          for (var i = 1; i <= 10; i++) {'entry': uid(i), 'manualPosition': i},
        ],
      });
      ops.op(writerA, 101, 'list.edit', uid(501), {
        'values': {'name': 'M', 'kind': 'Other', 'position': 1},
        'members': [
          {'entry': uid(20), 'manualPosition': 0},
        ],
      });
      final projection = MediaProjection()..update(ops.all, today: today);
      final entries = projection.rebuiltEntries,
          lists = projection.rebuiltLists,
          replays = projection.replays;
      final change = statusChange(
        projection.state,
        uid(3),
        MediaStatusAction.start,
      );
      final started = ops.op(
        writerA,
        102,
        change.family,
        change.subject,
        change.value,
      );
      projection.update(ops.all, today: today);
      expect(projection.rebuiltEntries - entries, 1);
      expect(projection.rebuiltLists - lists, 1);
      expect(projection.replays, replays);
      expect(projection.state.lists.first.next!.title, 'G1');
      // An Undo replays only its target's subject.
      final undo = ops.op(writerA, 103, 'media.undo', mediaSpace, {
        'retracts': started.id,
      });
      projection.update(ops.all, today: today);
      expect(projection.replays, replays + 1);
      expect(projection.state.entries[uid(3)]!.status, 'Backlog');
      expect(undo.family, 'media.undo');
    });

    test('a projection ahead of the admitted set starts over', () {
      final ops = MediaOps();
      ops.entry(writerA, 1, uid(1), 'Kept');
      final phantom = ops.entry(writerA, 2, uid(2), 'Never published');
      final projection = MediaProjection()..update(ops.all, today: today);
      final admitted = ops.all.where((r) => r != phantom).toList();
      expect(projection.update(admitted, today: today).entries.keys, [uid(1)]);
    });
  });

  group('codec', () {
    test('records round-trip their exact bytes', () {
      final ops = MediaOps();
      final r = ops.entry(writerA, 1, uid(1), 'Ünïcode — title');
      expect(MediaRecord.decode(r.encode()).encode(), r.encode());
    });

    test(
      'unknown fields, families and revisions stop with the update message',
      () {
        final ops = MediaOps();
        final r = ops.op(writerA, 1, 'slot.edit', uid(100), {
          'values': {'name': 'Modern'},
        });
        final json = jsonDecode(r.encode()) as Map<String, dynamic>;
        Map<String, dynamic> rehash(Map<String, dynamic> j) {
          final op = CurrentOperation(
            module: j['module'] as String,
            space: j['space'] as String,
            author: j['author'] as String,
            writer: writerA,
            sequence: 1,
            clock: j['clock'] as String,
            subject: j['subject'] as String,
            family: (j['operation'] as Map)['family'] as String,
            revision: (j['operation'] as Map)['revision'] as int,
            value: j['value'] as Map<String, dynamic>,
            predecessor: j['predecessor'] as String,
          );
          return op.toJson();
        }

        for (final mutate in <void Function(Map<String, dynamic>)>[
          (j) => (j['value']['values'] as Map)['colour'] = 'red',
          (j) => j['operation'] = {'family': 'slot.edit', 'revision': 2},
          (j) => j['operation'] = {'family': 'entry.rate', 'revision': 1},
        ]) {
          final copy = jsonDecode(jsonEncode(json)) as Map<String, dynamic>;
          mutate(copy);
          final raw = canonical(rehash(copy));
          expect(
            () => MediaRecord.decode(raw),
            throwsA(
              isA<FormatException>().having(
                (e) => e.message,
                'message',
                contains('Update the app; history was preserved'),
              ),
            ),
          );
        }
      },
    );

    test('bounds: title 500, text 200, notes 20,000', () {
      final ops = MediaOps();
      expect(
        () => ops.entry(writerA, 1, uid(1), 'x' * 501),
        throwsFormatException,
      );
      expect(
        () => ops.op(writerA, 1, 'owned.edit', uid(1), {
          'owned': {'id': uid(2), 'platform': 'p' * 201},
        }),
        throwsFormatException,
      );
      expect(
        () => ops.op(writerA, 1, 'note.edit', uid(1), {
          'note': {'id': uid(2), 'text': 'n' * 20001},
        }),
        throwsFormatException,
      );
      ops.op(writerA, 1, 'note.edit', uid(1), {
        'note': {'id': uid(2), 'text': 'n' * 20000},
      });
    });
  });
}

String canonical(Map<String, dynamic> j) => canonicalDataJson(j);
