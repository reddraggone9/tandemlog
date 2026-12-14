import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_notes.dart';
import 'package:tandemlog/media/media_notes_migration.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/media_store.dart';
import 'package:tandemlog/storage/local_profile_database.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';

import 'support/media_ops.dart';

// design/media.md §2 "Notes": one undated Markdown field per entry and per
// list (request 2026-12-13), saved as collaborative text like task notes.

List<MediaChange> _save(
  MediaState s,
  String id,
  String text, {
  bool list = false,
  MediaNotesBase? base,
}) => mediaNotesChanges(
  mediaTestEngine,
  base ?? (list ? MediaNotesBase.list(s, id) : MediaNotesBase.entry(s, id)),
  text,
  list: list,
);

void main() {
  test('one chain of saves: the newest text, no native merge', () {
    final ops = MediaOps();
    final id = ops.add('Lantern Road');
    ops.setNotes(id, 'Mainline first.');
    ops.setNotes(
      id,
      'Mainline first.\n\n- [Guide](https://guide.example.test)',
    );
    final projection = MediaProjection(
      mergeNotes: mediaNotesMerge(mediaTestEngine),
    );
    final s = projection.update(ops.all, today: '2026-12-10');
    expect(
      s.entries[id]!.notesText,
      'Mainline first.\n\n- [Guide](https://guide.example.test)',
    );
    expect(projection.notesMerges, 0);
    final saves = s.notesOps(id);
    expect(saves.map((r) => r.family), ['entry.notes', 'entry.notes']);
    expect(saves.first.value.containsKey('after'), isFalse);
    expect(saves.last.value['after'], saves.first.id);
    // Native merge of the same saves gives the same text.
    expect(mediaMergeNotes(mediaTestEngine, saves), s.entries[id]!.notesText);
  });

  test('two people editing at once both keep their words', () {
    final ops = MediaOps();
    final id = ops.add('Copper Isles');
    ops.setNotes(id, 'Ferry at dawn.');
    final opened = ops.state;
    // Kim and Dana open the notes at the same moment and each saves.
    final kimBase = MediaNotesBase.entry(opened, id);
    final danaBase = MediaNotesBase.entry(opened, id);
    ops.apply(
      (s) => _save(s, id, 'Kim: co-op works.\nFerry at dawn.', base: kimBase),
    );
    ops.apply(
      (s) =>
          _save(s, id, 'Ferry at dawn.\nDana: skip the swamp.', base: danaBase),
      writer: writerB,
    );
    final projection = MediaProjection(
      mergeNotes: mediaNotesMerge(mediaTestEngine),
    );
    final text = projection
        .update(ops.all, today: '2026-12-10')
        .entries[id]!
        .notesText;
    expect(text, 'Kim: co-op works.\nFerry at dawn.\nDana: skip the swamp.');
    expect(projection.notesMerges, 1);
    // Any delivery order gives the same field.
    for (final order in [
      ops.all.reversed.toList(),
      [...ops.all]..shuffle(),
    ]) {
      expect(
        MediaState.fold(
          order,
          today: '2026-12-10',
          mergeNotes: mediaNotesMerge(mediaTestEngine),
        ).entries[id]!.notesText,
        text,
      );
    }
    // A later save from the merged field continues from both.
    ops.setNotes(id, '$text\nBoth: done with act 1.');
    expect(ops.state.entries[id]!.notesText, endsWith('act 1.'));
    expect(ops.state.entries[id]!.notesText, startsWith('Kim: co-op'));
  });

  test('the same save made twice from one base merges as one', () {
    final ops = MediaOps();
    final id = ops.add('Quiet Signal');
    final base = MediaNotesBase.entry(ops.state, id);
    final a = _save(ops.state, id, 'Lighting mod first.', base: base);
    final b = _save(ops.state, id, 'Lighting mod first.', base: base);
    // Deterministic: a dry run and its commit write the same bytes.
    expect(jsonEncode(b.single.value), jsonEncode(a.single.value));
    ops.apply((_) => a);
    ops.apply((_) => b, writer: writerB);
    expect(ops.state.entries[id]!.notesText, 'Lighting mod first.');
  });

  test('Undo takes back one save and keeps a later one', () {
    final ops = MediaOps();
    final id = ops.add('Lantern Road');
    ops.setNotes(id, 'Alpha.');
    final second = ops.setNotes(id, 'Alpha.\nBravo.').single;
    ops.setNotes(id, 'Alpha.\nBravo.\nCharlie.', writer: writerB);
    ops.apply((s) => [mediaNotesUndo(mediaTestEngine, s.notesOps(id), second)]);
    final undo = ops.all.last;
    expect(undo.family, 'entry.notes');
    expect(undo.value['undoes'], second.id);
    expect(ops.state.entries[id]!.notesText, 'Alpha.\nCharlie.');
    // Undoing the very last save restores the text before it.
    ops.apply((s) => [mediaNotesUndo(mediaTestEngine, s.notesOps(id), undo)]);
    expect(ops.state.entries[id]!.notesText, 'Alpha.\nBravo.\nCharlie.');
  });

  test('older dated notes show after the field; a save takes them in', () {
    final ops = MediaOps();
    final id = ops.add('Copper Isles');
    ops.apply(
      (s) => [
        noteChange(s, id, {
          'id': uid(0x601),
          'date': '2026-01-02',
          'text': 'Older: second chapter.',
        }),
        noteChange(s, id, {
          'id': uid(0x602),
          'date': null,
          'text': 'Undated reference.',
        }),
      ],
    );
    var e = ops.state.entries[id]!;
    expect(e.notesField, isEmpty);
    expect(e.notesText, 'Older: second chapter.\n\nUndated reference.');
    final base = MediaNotesBase.entry(ops.state, id);
    expect(base.legacy, [uid(0x601), uid(0x602)]);
    ops.apply((s) => _save(s, id, base.text));
    e = ops.state.entries[id]!;
    expect(e.legacyNotes, isEmpty);
    expect(e.notesField, 'Older: second chapter.\n\nUndated reference.');
    expect(e.notesText, e.notesField);
  });

  // Review 12-14: two different saves that take older notes in from the same
  // view (offline, or `media notes migrate` beside a person's edit) must not
  // write the older text twice; each keeps its own edit.
  group('older notes taken in by two saves at once appear once', () {
    late MediaOps ops;
    late String id;
    setUp(() {
      ops = MediaOps();
      id = ops.add('Copper Isles');
      ops.apply(
        (s) => [
          noteChange(s, id, {
            'id': uid(0x601),
            'date': '2026-01-02',
            'text': 'Beat the first gym.',
          }),
          noteChange(s, id, {
            'id': uid(0x602),
            'date': '2026-02-01',
            'text': 'Trade for the ghost.',
          }),
        ],
      );
    });
    int n(String text, String s) => s.allMatches(text).length;

    test('migrate on one device, an edit on the other', () {
      final view = ops.state;
      final item = mediaNotesToMigrate(view).single;
      final base = MediaNotesBase.entry(view, id);
      ops.apply(
        (_) => mediaNotesMigrationChanges(mediaTestEngine, view, item, {}),
      );
      ops.apply(
        (_) => _save(view, id, '${base.text}\n\nPlaying on the 3DS.'),
        writer: writerB,
      );
      final e = ops.state.entries[id]!;
      expect(n(e.notesText, 'first gym'), 1);
      expect(n(e.notesText, 'ghost'), 1);
      expect(n(e.notesText, '3DS'), 1);
      expect(e.legacyNotes, isEmpty);
    });

    test('two people\'s first edits', () {
      final view = ops.state;
      final base = MediaNotesBase.entry(view, id);
      ops.apply((_) => _save(view, id, 'Kim: replay later.\n\n${base.text}'));
      ops.apply(
        (_) => _save(view, id, '${base.text}\n\nDana: watch only.'),
        writer: writerB,
      );
      final t = ops.state.entries[id]!.notesText;
      expect(n(t, 'first gym'), 1);
      expect(n(t, 'Kim:'), 1);
      expect(n(t, 'Dana:'), 1);
    });

    test('a dropped note stays dropped beside a plain take-in', () {
      final view = ops.state;
      final item = mediaNotesToMigrate(view).single;
      ops.apply(
        (_) => mediaNotesMigrationChanges(mediaTestEngine, view, item, {
          uid(0x601): const MediaNoteDecision(drop: true),
        }),
      );
      ops.apply(
        (_) => mediaNotesMigrationChanges(mediaTestEngine, view, item, {}),
        writer: writerB,
      );
      final t = ops.state.entries[id]!.notesText;
      expect(n(t, 'first gym'), 0);
      expect(n(t, 'ghost'), 1);
    });

    test('beside an existing field', () {
      ops.setNotes(id, 'Field first.');
      // setNotes took the older notes in; add newer older notes again.
      ops.apply(
        (s) => [
          noteChange(s, id, {
            'id': uid(0x603),
            'date': '2026-03-01',
            'text': 'Imported later.',
          }),
        ],
      );
      final view = ops.state;
      final base = MediaNotesBase.entry(view, id);
      expect(base.legacy, [uid(0x603)]);
      ops.apply((_) => _save(view, id, '${base.text} A'));
      ops.apply((_) => _save(view, id, 'B ${base.text}'), writer: writerB);
      final t = ops.state.entries[id]!.notesText;
      expect(n(t, 'Imported later.'), 1);
      expect(n(t, 'Field first.'), 1);
    });

    test('list notes', () {
      final list = newMediaId();
      ops.apply(
        (s) => [
          createListChange(id: list, name: 'Kanto', notes: 'Release order.'),
        ],
      );
      final view = ops.state;
      final base = MediaNotesBase.list(view, list);
      ops.apply((_) => _save(view, list, '${base.text}\nKim.', list: true));
      ops.apply(
        (_) => _save(view, list, '${base.text}\nDana.', list: true),
        writer: writerB,
      );
      final t = ops.state.list(list)!.notes;
      expect(n(t, 'Release order.'), 1);
      expect(n(t, 'Kim.'), 1);
      expect(n(t, 'Dana.'), 1);
    });

    test('one device: take-in and edit stay one chain (no merge)', () {
      final base = MediaNotesBase.entry(ops.state, id);
      ops.apply((s) => _save(s, id, '${base.text}\nMore.'));
      ops.setNotes(id, 'Rewritten.');
      final chain = ops.state.notesOps(id);
      expect(chain.first.value['takeIn'], isTrue);
      expect(mediaNotesChained(chain), isTrue);
      expect(ops.state.entries[id]!.notesText, 'Rewritten.');
    });

    test('two devices with their own take-ins are merged, not chained', () {
      final view = ops.state;
      final base = MediaNotesBase.entry(view, id);
      ops.apply((_) => _save(view, id, '${base.text} A'));
      ops.apply((_) => _save(view, id, '${base.text} B'), writer: writerB);
      expect(mediaNotesChained(ops.state.notesOps(id)), isFalse);
    });

    test('Undo of a take-in save gives the older notes back once', () {
      final view = ops.state;
      final base = MediaNotesBase.entry(view, id);
      ops.apply((_) => _save(view, id, '${base.text}\nMore.'));
      // The store's Undo: each notes operation of the action, from one view.
      final action = ops.state.notesOps(id);
      expect(action, hasLength(2), reason: 'the take-in, then the edit');
      ops.apply(
        (s) => [
          for (final r in action)
            mediaNotesUndo(mediaTestEngine, s.notesOps(id), r),
        ],
      );
      expect(ops.state.entries[id]!.notesField, isEmpty);
    });
  });

  test('list notes: the field, older list notes, concurrent edits', () {
    final ops = MediaOps();
    final list = newMediaId();
    ops.apply(
      (s) => [
        createListChange(id: list, name: 'Starfall', notes: 'Release order.'),
      ],
    );
    expect(ops.state.list(list)!.notes, 'Release order.');
    expect(ops.state.list(list)!.legacyNotes, 'Release order.');
    final opened = ops.state;
    final a = MediaNotesBase.list(opened, list);
    final b = MediaNotesBase.list(opened, list);
    ops.apply(
      (s) => _save(
        s,
        list,
        'Release order.\nKim: films too.',
        list: true,
        base: a,
      ),
    );
    final l = ops.state.list(list)!;
    expect(l.legacyNotes, isEmpty, reason: 'the save took the older notes in');
    expect(l.notesField, 'Release order.\nKim: films too.');
    // A second editor opened before Kim's save: its own base still had the
    // older notes; its save merges with Kim's.
    ops.apply(
      (s) => _save(
        s,
        list,
        'Release order.\nDana: books last.',
        list: true,
        base: b,
      ),
      writer: writerB,
    );
    final merged = ops.state.list(list)!.notes;
    expect(merged, contains('Kim: films too.'));
    expect(merged, contains('Dana: books last.'));
    // New lists with notes start in the field.
    final other = newMediaId();
    ops.apply(
      (s) => createListWithNotes(
        mediaTestEngine,
        id: other,
        name: 'Other',
        notes: 'Start here.',
      ),
    );
    expect(ops.state.list(other)!.notesField, 'Start here.');
    expect(ops.state.list(other)!.legacyNotes, isEmpty);
  });

  test('bounds: 20,000 UTF-16 code units per save', () {
    final ops = MediaOps();
    final id = ops.add('Long Notes');
    expect(
      () => _save(ops.state, id, 'x' * 20001),
      throwsA(isA<MediaInputFailure>()),
    );
    ops.setNotes(id, 'x' * 20000);
    expect(ops.state.entries[id]!.notesText.length, 20000);
    expect(
      () => validateMediaValue('entry.notes', id, mediaSpace, {
        'update': 'AAA=',
        'text': 'x',
        'extra': 1,
      }),
      throwsFormatException,
    );
    expect(
      () => validateMediaValue('entry.notes', id, mediaSpace, {
        'update': 'not base64!',
        'text': 'x',
      }),
      throwsFormatException,
    );
  });

  group('migration', () {
    MediaOps library() {
      final ops = MediaOps();
      final game = ops.add('Copper Isles', id: uid(0x700));
      ops.apply(
        (s) => [
          noteChange(s, game, {
            'id': uid(0x701),
            'date': '2023-07-01',
            'text': 'About a third of the way through.',
          }),
          noteChange(s, game, {
            'id': uid(0x702),
            'date': '2026-12-13',
            'text': 'File: on the backup drive.',
          }),
          noteChange(s, game, {
            'id': uid(0x703),
            'date': null,
            'text': 'Co-op with a friend.',
          }),
        ],
      );
      final film = ops.add('Copper Isles: The Film', id: uid(0x710));
      ops.apply(
        (s) => [
          noteChange(s, film, {
            'id': uid(0x711),
            'date': null,
            'text': 'Listed as: The Film',
          }),
        ],
      );
      ops.apply(
        (s) => [
          createListChange(id: uid(0x720), name: 'Isles', notes: 'Org block.'),
        ],
      );
      return ops;
    }

    test('finds every entry and list with older notes', () {
      final items = mediaNotesToMigrate(library().state);
      expect(
        [for (final i in items) (i.subject, i.list, i.notes.length)],
        [(uid(0x700), false, 3), (uid(0x710), false, 1), (uid(0x720), true, 1)],
      );
    });

    test('joins them as shown, without dates; decisions apply', () {
      final ops = library();
      final decisions = decodeMediaNoteDecisions(
        utf8.encode(
          jsonEncode({
            'version': 1,
            'notes': {
              uid(0x701): {
                'playthrough': {
                  'state': 'dropped',
                  'who': [kim],
                  'watchers': <String>[],
                  'with': 'Robin',
                  'started': '2023-07',
                  'finished': '2023-07',
                  'level': 'unknown',
                },
              },
              uid(0x702): {'drop': true},
              uid(0x703): {'text': 'Co-op with Robin.'},
            },
          }),
        ),
      );
      final items = mediaNotesToMigrate(ops.state);
      ops.apply(
        (s) => [
          for (final i in items)
            ...mediaNotesMigrationChanges(mediaTestEngine, s, i, decisions),
        ],
      );
      final s = ops.state;
      expect(mediaNotesToMigrate(s), isEmpty);
      final game = s.entries[uid(0x700)]!;
      expect(game.notesText, 'Co-op with Robin.');
      final play = game.playthroughs.single;
      expect(
        (play.state, play.withText, play.started),
        ('dropped', 'Robin', '2023-07'),
      );
      expect(
        play.id,
        mediaDerivedId('media-playthrough', 'notes-migration:${uid(0x701)}'),
      );
      expect(s.entries[uid(0x710)]!.notesText, 'Listed as: The Film');
      expect(s.list(uid(0x720))!.notesField, 'Org block.');
      expect(s.list(uid(0x720))!.legacyNotes, isEmpty);
      // Running it again finds nothing more to do.
      expect(mediaNotesToMigrate(s), isEmpty);
    });

    test('decisions are checked before anything is written', () {
      for (final bad in [
        {'version': 2, 'notes': {}},
        {
          'version': 1,
          'notes': {
            uid(1): {'drop': false},
          },
        },
        {
          'version': 1,
          'notes': {
            uid(1): {'drop': true, 'text': 'x'},
          },
        },
        {
          'version': 1,
          'notes': {
            'not-an-id': {'drop': true},
          },
        },
      ]) {
        expect(
          () => decodeMediaNoteDecisions(utf8.encode(jsonEncode(bad))),
          throwsA(isA<MediaInputFailure>()),
          reason: '$bad',
        );
      }
    });
  });

  test(
    'the store merges natively and Undo of a notes action compensates',
    () async {
      final root = await Directory.systemTemp.createTemp('media-notes-');
      final profile = await LocalProfileDatabase.open('${root.path}/profile');
      final data = await Directory('${root.path}/data').create();
      final folder = LocalLogFolder(data.path);
      const writer = '00000000-0000-4000-8000-0000000000f2';
      final tasks = await TaskStore.open(
        folder,
        profile.root,
        profileDatabase: profile,
        writerIdentity: writer,
        textEngine: mediaTestEngine,
      );
      await folder.create('$writer.applog', Uint8List(0));
      await tasks.refresh();
      final media = await MediaStore.openUnified(tasks.unified!);
      try {
        final id = newMediaId();
        await media.apply(
          (s) => [
            addEntryChange(id: id, title: 'Quiet Signal', added: '2026-12-09'),
          ],
        );
        await media.apply(
          (s) => mediaNotesChanges(
            media.textEngine,
            MediaNotesBase.entry(s, id),
            'Lighting mod first.',
            list: false,
          ),
        );
        final saved = media.records.last;
        await media.apply(
          (s) => mediaNotesChanges(
            media.textEngine,
            MediaNotesBase.entry(s, id),
            'Lighting mod first.\nThen the remaster patch.',
            list: false,
          ),
        );
        expect(
          media.state.entries[id]!.notesText,
          'Lighting mod first.\nThen the remaster patch.',
        );
        final undo = await media.undo([saved]);
        expect(undo.single.family, 'entry.notes');
        expect(undo.single.value['undoes'], saved.id);
        expect(
          media.state.entries[id]!.notesText,
          '\nThen the remaster patch.',
        );
        // Undoing the same action again writes nothing.
        expect(await media.undo([saved]), isEmpty);
      } finally {
        await media.close();
        await tasks.close();
        await profile.close();
        await root.delete(recursive: true);
      }
    },
  );
}
