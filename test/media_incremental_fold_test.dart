// design/media.md §3 "Incremental": "The result always equals a fold of the
// whole set." The incremental projection (MediaProjection.update fed growing
// admitted sets, as MediaStore._stage does on every refresh) against a whole
// fold of the same set (what a restart or another device computes), with
// peers' records arriving in pieces and out of canonical order (review
// 12-14: an offline device's late records could make the running app pick a
// different automatic source than a restart).
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';

const writerC = '00000000-0000-4000-8000-00000000000d';
const today = '2026-12-10';

String snap(MediaState s) => jsonEncode({
  'entries': [
    for (final e
        in (s.entries.values.toList()..sort((a, b) => a.id.compareTo(b.id))))
      e.toJson(),
  ],
  'lists': [for (final l in s.lists) l.toJson()],
  'runs': [for (final r in s.runs) r.toJson()],
});

Map<String, dynamic> autoValue(String source, String released) => {
  'source': source,
  'auto': {'released': released},
};

void main() {
  test('deterministic: in-place source write after an order-free replay', () {
    final ops = MediaOps();
    final a = uid(0xa1), b = uid(0xb1), list = uid(0x11);
    final batches = <List<MediaRecord>>[];
    // 1. Entry A (writer a) and a list edited 50 times by writer b.
    batches.add([
      ops.op(
        writerA,
        1000,
        'entry.edit',
        a,
        addEntryChange(id: a, title: 'Alpha').value,
      ),
      ops.op(
        writerB,
        3000,
        'list.edit',
        list,
        createListChange(id: list, name: 'Shelf').value,
      ),
      for (var i = 1; i < 50; i++)
        ops.op(
          writerB,
          3000 + i,
          'list.edit',
          list,
          listChange(list, values: {'name': 'Shelf $i'}).value,
        ),
    ]);
    // 2. Writer b: entry B, two igdb writes, Undo of the second (a replay
    //    that renumbers canonical order with ~55 operations known).
    final b1 = ops.op(
      writerB,
      3050,
      'entry.edit',
      b,
      addEntryChange(id: b, title: 'Beta').value,
    );
    final b2 = ops.op(
      writerB,
      3051,
      'entry.auto',
      b,
      autoValue('igdb', '1999'),
    );
    final b3 = ops.op(
      writerB,
      3052,
      'entry.auto',
      b,
      autoValue('igdb', '1998'),
    );
    final b4 = ops.op(writerB, 3053, 'media.undo', mediaSpace, {
      'retracts': b3.id,
    });
    batches.add([b1, b2, b3, b4]);
    // 3. Offline writer c's igdb write on A arrives (clock 2000, before the
    //    list edits): newest of A, applied in place.
    final e = ops.op(writerC, 2000, 'entry.auto', a, autoValue('igdb', '2001'));
    batches.add([e]);
    // 4. Writer b undoes a list rename: a replay of the list only.
    batches.add([
      ops.op(writerB, 3054, 'media.undo', mediaSpace, {
        'retracts': batches[0][10].id,
      }),
    ]);
    // 5. Writer c's next write on A (a different source, clock 2001, after
    //    its igdb write) arrives.
    final x = ops.op(
      writerC,
      2001,
      'entry.auto',
      a,
      autoValue('import', '2002'),
    );
    batches.add([x]);

    final p = MediaProjection();
    final delivered = <MediaRecord>[];
    MediaState? inc;
    for (final batch in batches) {
      delivered.addAll(batch);
      inc = p.update(List.of(delivered), today: today);
    }
    final full = MediaState.fold(ops.all, today: today);
    // A fresh projection fed the same final set (restart) agrees with the fold.
    expect(snap(MediaProjection().update(ops.all, today: today)), snap(full));
    expect(snap(inc!), snap(full));
  });

  test('randomized: per-writer prefix delivery vs whole fold', () {
    var mismatches = 0;
    final examples = <String>[];
    for (var seed = 0; seed < 300; seed++) {
      final rnd = Random(seed);
      final ops = MediaOps();
      final writers = [writerA, writerB, writerC];
      final entries = [uid(0xe1), uid(0xe2)];
      final list = uid(0x21);
      final clocks = {for (final w in writers) w: 1000 + rnd.nextInt(500)};
      final mine = {for (final w in writers) w: <MediaRecord>[]};
      // Entries and the list exist first (writer a).
      for (final en in entries) {
        mine[writerA]!.add(
          ops.op(
            writerA,
            clocks[writerA] = clocks[writerA]! + 1,
            'entry.edit',
            en,
            addEntryChange(id: en, title: 'E$en').value,
          ),
        );
      }
      mine[writerA]!.add(
        ops.op(
          writerA,
          clocks[writerA] = clocks[writerA]! + 1,
          'list.edit',
          list,
          createListChange(id: list, name: 'L').value,
        ),
      );
      for (var i = 0; i < 40; i++) {
        final w = writers[rnd.nextInt(3)];
        clocks[w] = clocks[w]! + 1 + rnd.nextInt(60);
        final c = clocks[w]!;
        final k = rnd.nextInt(10);
        final en = entries[rnd.nextInt(2)];
        MediaRecord r;
        if (k < 4) {
          r = ops.op(
            w,
            c,
            'entry.auto',
            en,
            autoValue(
              ['igdb', 'import', 'tracker'][rnd.nextInt(3)],
              '${1990 + rnd.nextInt(30)}',
            ),
          );
        } else if (k < 6) {
          r = ops.op(
            w,
            c,
            'list.edit',
            list,
            listChange(list, values: {'name': 'L$i'}).value,
          );
        } else if (k < 8) {
          r = ops.op(w, c, 'playthrough.edit', en, {
            'playthrough': {
              'id': uid(0x900 + rnd.nextInt(3)),
              'state': 'planned',
              'who': [kim],
            },
          });
        } else {
          final own = mine[w]!.where((m) => m.family != 'media.undo').toList();
          if (own.isEmpty) continue;
          r = ops.op(w, c, 'media.undo', mediaSpace, {
            'retracts': own[rnd.nextInt(own.length)].id,
          });
        }
        mine[w]!.add(r);
      }
      // Deliver: each step extends some writers' log prefixes (Syncthing).
      final at = {for (final w in writers) w: 0};
      final p = MediaProjection();
      MediaState? inc;
      while (writers.any((w) => at[w]! < mine[w]!.length)) {
        for (final w in writers) {
          if (rnd.nextBool()) {
            at[w] = min(mine[w]!.length, at[w]! + 1 + rnd.nextInt(4));
          }
        }
        final set = [for (final w in writers) ...mine[w]!.take(at[w]!)];
        inc = p.update(set, today: today);
      }
      final full = MediaState.fold(ops.all, today: today);
      if (snap(inc!) != snap(full)) {
        mismatches++;
        if (examples.length < 3) {
          for (final en in entries) {
            final i = inc.entries[en]!, f = full.entries[en]!;
            if (jsonEncode(i.toJson()) != jsonEncode(f.toJson())) {
              examples.add(
                'seed $seed entry $en: incremental released='
                '${i.field('released')} from ${i.sourcesOf('released')}; '
                'fold released=${f.field('released')} from '
                '${f.sourcesOf('released')}; play order inc='
                '${i.playthroughs.map((p) => p.id.substring(33))} fold='
                '${f.playthroughs.map((p) => p.id.substring(33))}',
              );
            }
          }
        }
      }
    }
    expect(mismatches, 0, reason: examples.join('\n'));
  });

  test(
    'randomized: an offline device (earlier clocks) syncs while others edit',
    () {
      var mismatches = 0;
      final examples = <String>[];
      for (var seed = 0; seed < 300; seed++) {
        final rnd = Random(seed);
        final ops = MediaOps();
        final online = [writerA, writerB];
        final entries = [uid(0xe1), uid(0xe2), uid(0xe3)];
        final lists = [uid(0x21), uid(0x22)];
        final mine = {
          writerA: <MediaRecord>[],
          writerB: <MediaRecord>[],
          writerC: <MediaRecord>[],
        };
        var ca = 1000;
        for (final en in entries) {
          mine[writerA]!.add(
            ops.op(
              writerA,
              ca++,
              'entry.edit',
              en,
              addEntryChange(id: en, title: 'E$en').value,
            ),
          );
        }
        for (final l in lists) {
          mine[writerA]!.add(
            ops.op(
              writerA,
              ca++,
              'list.edit',
              l,
              createListChange(id: l, name: 'L').value,
            ),
          );
        }
        MediaRecord gen(String w, int c, int i) {
          final k = rnd.nextInt(10);
          final en = entries[rnd.nextInt(entries.length)];
          if (k < 4) {
            return ops.op(
              w,
              c,
              'entry.auto',
              en,
              autoValue(
                ['igdb', 'import', 'tracker'][rnd.nextInt(3)],
                '${1990 + rnd.nextInt(30)}',
              ),
            );
          } else if (k < 7) {
            final l = lists[rnd.nextInt(2)];
            return ops.op(
              w,
              c,
              'list.edit',
              l,
              listChange(l, values: {'name': 'L$i'}).value,
            );
          } else if (k < 8) {
            return ops.op(w, c, 'playthrough.edit', en, {
              'playthrough': {
                'id': uid(0x900 + rnd.nextInt(3)),
                'state': 'planned',
                'who': [kim],
              },
            });
          }
          final own = mine[w]!.where((m) => m.family != 'media.undo').toList();
          if (own.isEmpty) {
            return ops.op(
              w,
              c,
              'list.edit',
              lists[0],
              listChange(lists[0], values: {'name': 'L$i'}).value,
            );
          }
          return ops.op(w, c, 'media.undo', mediaSpace, {
            'retracts': own[rnd.nextInt(own.length)].id,
          });
        }

        // Offline device c writes 20 operations early (clocks 1100..), the
        // online pair 80 later (clocks 2000..).
        var cc = 1100;
        for (var i = 0; i < 20; i++) {
          cc += 1 + rnd.nextInt(20);
          mine[writerC]!.add(gen(writerC, cc, i));
        }
        final oc = {writerA: 2000, writerB: 2000};
        for (var i = 0; i < 80; i++) {
          final w = online[rnd.nextInt(2)];
          oc[w] = oc[w]! + 1 + rnd.nextInt(20);
          mine[w]!.add(gen(w, oc[w]!, i));
        }
        final writers = [writerA, writerB, writerC];
        final at = {for (final w in writers) w: 0};
        final p = MediaProjection();
        MediaState? inc;
        var steps = 0;
        while (writers.any((w) => at[w]! < mine[w]!.length)) {
          steps++;
          for (final w in writers) {
            // c comes back online after a while; Syncthing hands its log over
            // in a few pieces.
            if (w == writerC && steps < 6) continue;
            if (rnd.nextBool()) {
              at[w] = min(mine[w]!.length, at[w]! + 1 + rnd.nextInt(6));
            }
          }
          inc = p.update([
            for (final w in writers) ...mine[w]!.take(at[w]!),
          ], today: today);
        }
        final full = MediaState.fold(ops.all, today: today);
        if (snap(inc!) != snap(full)) {
          mismatches++;
          if (examples.length < 3) {
            for (final en in entries) {
              final i = inc.entries[en], f = full.entries[en];
              if (jsonEncode(i?.toJson()) != jsonEncode(f?.toJson())) {
                examples.add(
                  'seed $seed: incremental released='
                  '${i?.field('released')} ${i?.sourcesOf('released')} vs fold '
                  '${f?.field('released')} ${f?.sourcesOf('released')}; '
                  'plays inc=${i?.playthroughs.map((p) => p.id.substring(33))}'
                  ' fold=${f?.playthroughs.map((p) => p.id.substring(33))}',
                );
              }
            }
          }
        }
      }
      expect(mismatches, 0, reason: examples.join('\n'));
    },
  );
}
