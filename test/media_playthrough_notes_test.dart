import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/application/activity_log.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_import.dart';
import 'package:tandemlog/media/media_notes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_rows.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/media_store.dart';
import 'package:tandemlog/storage/local_profile_database.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';

import 'support/media_ops.dart';

// design/media.md §2 "Notes": beside the entry's one notes field, each
// playthrough has an optional one (request 2026-12-23: "Both"), the same
// undated, merging text.

const _wart = 'Lantern moss: bring some back from the old mill.';
const _list = '- [ ] Every bell\n- [ ] No lamp';

/// A game with a run with Dana and one of Kim's own.
class _Game {
  _Game() {
    game = ops.add('Pebble Realm');
    ops.apply(
      (s) => startChanges(
        s,
        game,
        person: kim,
        who: [kim, dana],
        started: '2026-10-01',
      ),
    );
    ops.apply(
      (s) =>
          startChanges(s, game, person: kim, who: [kim], started: '2026-11-01'),
    );
    final runs = ops.state.entries[game]!.playthroughs;
    together = runs.firstWhere((p) => p.who.length == 2).id;
    solo = runs.firstWhere((p) => p.who.length == 1).id;
  }
  final ops = MediaOps();
  late final String game, together, solo;

  MediaNotesBase base(String run, [MediaState? s]) =>
      MediaNotesBase.ofPlaythrough(s ?? ops.state, game, run);
  List<MediaRecord> note(
    String run,
    String text, {
    MediaNotesBase? from,
    String writer = writerA,
  }) => ops.apply(
    (s) => mediaNotesChanges(
      mediaTestEngine,
      from ?? base(run, s),
      text,
      list: false,
    ),
    writer: writer,
  );
  MediaPlaythrough run(String id, [MediaState? s]) => (s ?? ops.state)
      .entries[game]!
      .playthroughs
      .firstWhere((p) => p.id == id);
}

void main() {
  test('each playthrough and the game keep their own text', () {
    final g = _Game();
    final before = jsonEncode(g.run(g.together).toJson());
    g.note(g.together, _wart);
    g.ops.setNotes(g.game, _list);
    final s = g.ops.state;
    expect(g.run(g.together, s).notes, _wart);
    expect(g.run(g.solo, s).notes, '');
    expect(s.entries[g.game]!.notesText, _list);
    // A playthrough without notes reads as before they existed.
    expect(g.run(g.solo, s).toJson().containsKey('notes'), isFalse);
    g.note(g.together, '');
    expect(jsonEncode(g.run(g.together).toJson()), before);
  });

  test('a row shows its own run, else the game', () {
    final g = _Game();
    g.note(g.together, '**Lantern moss:** at the mill\nmore');
    g.ops.setNotes(g.game, _list);
    final s = g.ops.state, e = s.entries[g.game]!;
    expect(
      mediaLatestNote(e, run: g.run(g.together, s)),
      'Lantern moss: at the mill',
    );
    expect(mediaLatestNote(e, run: g.run(g.solo, s)), mediaLatestNote(e));
    expect(mediaLatestNote(e), contains('Every bell'));
    // Two runs, two rows: the game's says whose it is; a run's own is bare.
    expect(
      mediaLatestNote(e, run: g.run(g.solo, s), several: true),
      'Game notes: ${mediaLatestNote(e)}',
    );
    expect(
      mediaLatestNote(e, run: g.run(g.together, s), several: true),
      'Lantern moss: at the mill',
    );
  });

  test('two people editing a shared playthrough at once keep both texts', () {
    final g = _Game();
    g.note(g.together, _wart);
    final opened = g.ops.state;
    g.note(
      g.together,
      'Kim: at spawn.\n$_wart',
      from: g.base(g.together, opened),
    );
    g.note(
      g.together,
      '$_wart\nDana: two are left.',
      from: g.base(g.together, opened),
      writer: writerB,
    );
    // Another run's and the game's saves in between are not part of it.
    g.note(g.solo, 'Alone.');
    g.ops.setNotes(g.game, _list);
    const merged = 'Kim: at spawn.\n$_wart\nDana: two are left.';
    expect(g.run(g.together).notes, merged);
    final json = jsonEncode(g.ops.state.entries[g.game]!.toJson());
    for (var seed = 0; seed < 8; seed++) {
      // Delivered in any order, one by one, the running app ends the same.
      final projection = MediaProjection(
        mergeNotes: mediaNotesMerge(mediaTestEngine),
      );
      final shuffled = [...g.ops.all]..shuffle(Random(seed));
      final seen = <MediaRecord>[];
      late MediaState s;
      for (final r in shuffled) {
        s = projection.update([...seen..add(r)], today: '2026-12-10');
      }
      expect(jsonEncode(s.entries[g.game]!.toJson()), json, reason: '$seed');
    }
  });

  test('Undo of one save keeps later ones and the other fields', () {
    final g = _Game();
    g.ops.setNotes(g.game, _list);
    g.note(g.together, 'Alpha.\n');
    final second = g.note(g.together, 'Alpha.\nBravo.\n').single;
    g.note(g.together, 'Alpha.\nBravo.\nCharlie.');
    g.ops.apply(
      (s) => [
        mediaNotesUndo(
          mediaTestEngine,
          s.notesOps(mediaNotesField(second)),
          second,
        ),
      ],
    );
    expect(g.ops.all.last.family, 'playthrough.notes');
    expect(g.ops.all.last.value['playthrough'], g.together);
    expect(g.run(g.together).notes, 'Alpha.\nCharlie.');
    expect(g.ops.state.entries[g.game]!.notesText, _list);
  });

  test('notes stay on the run: started from a plan, finished, deleted', () {
    final ops = MediaOps();
    final id = ops.add('Quiet Signal');
    final plan = newMediaId();
    ops.apply((s) => [planChange(s, id, person: kim, playthroughId: plan)]);
    ops.apply(
      (s) => mediaNotesChanges(
        mediaTestEngine,
        MediaNotesBase.ofPlaythrough(s, id, plan),
        'Try the other ending.',
        list: false,
      ),
    );
    MediaPlaythrough run() => ops.state.entries[id]!.playthroughs.single;
    ops.apply((s) => startChanges(s, id, person: kim, started: '2026-12-01'));
    expect((run().id, run().state), (plan, 'inProgress'));
    expect(run().notes, 'Try the other ending.');
    ops.apply((s) => finishChanges(s, id, person: kim, date: '2026-12-05'));
    expect(run().notes, 'Try the other ending.');
    ops.apply((s) => startChanges(s, id, person: kim, started: '2026-12-06'));
    final again = ops.state.entries[id]!.activeOf(kim)!;
    expect((again.id == plan, again.notes), (false, ''));
    ops.apply(
      (s) => [
        playthroughChange(s, id, {'id': plan, 'deleted': true}),
      ],
    );
    expect(ops.state.entries[id]!.playthroughs.single.id, again.id);
    expect(
      () => MediaNotesBase.ofPlaythrough(ops.state, id, plan),
      throwsA(isA<MediaInputFailure>()),
    );
  });

  test("search finds the notes of playthroughs the person is in", () {
    final g = _Game();
    g.note(g.solo, 'Copper key under the pier.');
    g.note(g.together, _wart);
    List<String> find(String q, {String? person}) => [
      for (final e in g.ops.state.search(q, person: person)) e.title,
    ];
    expect(find('lantern moss', person: kim), ['Pebble Realm']);
    expect(find('lantern moss', person: dana), ['Pebble Realm']);
    expect(find('copper key', person: kim), ['Pebble Realm']);
    expect(find('copper key', person: dana), isEmpty);
    expect(find('copper key'), ['Pebble Realm']);
  });

  test('the value is closed: whose notes, bounds, no unknown keys', () {
    final g = _Game();
    final value = Map<String, dynamic>.of(
      g.note(g.together, _wart).single.value,
    );
    void check(Map<String, dynamic> v) =>
        validateMediaValue('playthrough.notes', g.game, mediaSpace, v);
    check(value);
    for (final bad in [
      {...value}..remove('playthrough'),
      {...value, 'playthrough': 'x'},
      {...value, 'text': 'x' * 20001},
      {...value, 'date': '2026-12-10'},
    ]) {
      expect(() => check(bad), throwsFormatException, reason: '$bad');
    }
    // The entry's own field names no playthrough.
    expect(
      () => validateMediaValue('entry.notes', g.game, mediaSpace, value),
      throwsFormatException,
    );
  });

  test('an import plan gives a playthrough its notes', () {
    final plan = MediaImportPlan.decode(
      utf8.encode(
        jsonEncode({
          'format': 'tandemlog.media-import-plan',
          'version': 2,
          'inputs': [
            {'kind': 'library', 'path': 'library.json', 'sha256': 'd' * 64},
          ],
          'actions': [
            {
              'label': 'Library',
              'entries': [
                {
                  'key': 'g1',
                  'title': 'Pebble Realm',
                  'notes': _list,
                  'playthroughs': [
                    {
                      'key': 'p1',
                      'state': 'inProgress',
                      'who': ['Kim', 'Dana'],
                      'notes': _wart,
                    },
                    {
                      'key': 'p2',
                      'state': 'inProgress',
                      'who': ['Kim'],
                    },
                  ],
                },
              ],
            },
          ],
        }),
      ),
    );
    final ops = MediaOps();
    List<MediaChange> changes(MediaState s) => plan.actions.single
        .changes(s, people: testPerson, textEngine: mediaTestEngine)
        .$1;
    ops.apply(changes);
    final e = ops.state.entries.values.single;
    expect(e.notesText, _list);
    expect(
      {for (final p in e.playthroughs) p.who.length: p.notes},
      {2: _wart, 1: ''},
    );
    expect(changes(ops.state), isEmpty);
  });

  test('two devices through the store: written, synced, merged, undone, '
      'reopened', () async {
    final root = await Directory.systemTemp.createTemp('run-notes-');
    final data = await Directory('${root.path}/data').create();
    Future<(LocalProfileDatabase, TaskStore, MediaStore)> open(int n) async {
      final profile = await LocalProfileDatabase.open('${root.path}/p$n');
      final writer = '00000000-0000-4000-8000-0000000000e$n';
      final folder = LocalLogFolder(data.path);
      final tasks = await TaskStore.open(
        folder,
        profile.root,
        profileDatabase: profile,
        writerIdentity: writer,
        textEngine: mediaTestEngine,
      );
      if (!File('${data.path}/$writer.applog').existsSync()) {
        await folder.create('$writer.applog', Uint8List(0));
      }
      await tasks.refresh();
      return (profile, tasks, await MediaStore.openUnified(tasks.unified!));
    }

    Future<void> close((LocalProfileDatabase, TaskStore, MediaStore) d) async {
      await d.$3.close();
      await d.$2.close();
      await d.$1.close();
    }

    var a = await open(1);
    final b = await open(2);
    try {
      final id = newMediaId(), run = newMediaId();
      await a.$3.apply(
        (s) => [
          addEntryChange(id: id, title: 'Pebble Realm', added: '2026-12-09'),
        ],
      );
      await a.$3.apply(
        (s) => [
          playthroughChange(s, id, {
            'id': run,
            'state': 'inProgress',
            'who': [kim, dana],
          }),
        ],
      );
      String notes(MediaStore m) =>
          m.state.entries[id]!.playthroughs.single.notes;
      Future<List<MediaRecord>> save(
        MediaStore m,
        MediaNotesBase from,
        String text,
      ) => m.apply(
        (_) => mediaNotesChanges(m.textEngine, from, text, list: false),
      );
      await save(
        a.$3,
        MediaNotesBase.ofPlaythrough(a.$3.state, id, run),
        _wart,
      );
      await b.$3.refresh();
      expect(notes(b.$3), _wart);
      // Both open the notes, both save.
      final onA = MediaNotesBase.ofPlaythrough(a.$3.state, id, run);
      final onB = MediaNotesBase.ofPlaythrough(b.$3.state, id, run);
      final first = await save(a.$3, onA, 'Kim: at spawn.\n$_wart');
      await save(b.$3, onB, '$_wart\nDana: two are left.');
      await a.$3.refresh();
      const both = 'Kim: at spawn.\n$_wart\nDana: two are left.';
      expect((notes(a.$3), notes(b.$3)), (both, both));
      expect(
        activityLabel(
          mediaActivityType(first.single.family, first.single.value),
        ),
        'Media playthrough notes edited',
      );
      // Undo of Kim's save leaves Dana's.
      await a.$3.undo(first);
      await b.$3.refresh();
      expect(notes(b.$3), '$_wart\nDana: two are left.');
      await close(a);
      a = await open(1);
      expect(notes(a.$3), '$_wart\nDana: two are left.');
    } finally {
      await close(a);
      await close(b);
      await root.delete(recursive: true);
    }
  });
}
