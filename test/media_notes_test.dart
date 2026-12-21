import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_notes.dart';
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

  test('list notes: a new list starts with them; concurrent edits merge', () {
    final ops = MediaOps();
    final list = newMediaId();
    ops.apply(
      (s) => createListWithNotes(
        mediaTestEngine,
        id: list,
        name: 'Starfall',
        notes: 'Release order.',
      ),
    );
    expect(ops.state.list(list)!.notes, 'Release order.');
    final base = MediaNotesBase.list(ops.state, list);
    for (final (writer, line) in [
      (writerA, 'Kim: films too.'),
      (writerB, 'Dana: books last.'),
    ]) {
      ops.apply(
        (s) => _save(s, list, 'Release order.\n$line', list: true, base: base),
        writer: writer,
      );
    }
    final merged = ops.state.list(list)!.notes;
    expect(merged, contains('Kim: films too.'));
    expect(merged, contains('Dana: books last.'));
    expect('Release order.'.allMatches(merged), hasLength(1));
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
