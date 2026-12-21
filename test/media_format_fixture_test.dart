import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/storage/unified_record.dart';

import 'media_r2_fixture_freeze_test.dart'
    show
        notesProjectionOf,
        projectionOf,
        rewatchProjectionOf,
        watchesProjectionOf;

const _dir = 'test/fixtures/media';

/// Format r2, frozen 2026-12-10 (README.md).
const _r2 = {
  'families-r2.operations':
      '4bce339c30d31e2051bd2e19c203f1c410849e0d124df9c0ca4409e7649db47a',
  'families-r2.projection.json':
      'dfcb889c85aea075259cf046dc50501235713ef706b46452d67114e76354bddc',
  'import-action-r2.applog':
      '4343c15949ba1e5277993a68329c454b32d457e2c08c7f3c109760bb70209b29',
};

/// The notes-field families (rc.7), frozen 2026-12-13 (README.md).
const _notes = {
  'notes-r2.operations':
      'ef22032d06cc299af7767bf9dd9b46a068c6c749e4664ea92b57a03630703bc6',
  'notes-r2.projection.json':
      'ef29ec963456d8d51873dd93540b2ca64cdad067eaf01661505bcb1be9d57459',
};

/// A rewatch's own episode count (rc.8), frozen 2026-12-16 (README.md).
const _rewatch = {
  'rewatch-r2.operations':
      'b8e2f9678debcd34b755600a652e0da2f760724582a8e383f984dcfc46c9be7d',
  'rewatch-r2.projection.json':
      '327e2c48ccc846b78300a6d826a422aa678bb16aca4c07e4c677befb152095c0',
  // TMDB match candidates with overview and votes (rc.8), 2026-12-16.
  'matches-r2.operations':
      'fa3edb42626380ab5ba54e0b39ae3be56ca7cbd043d6ed0a5fa7480a8723dd6b',
  // A link TMDB no longer has (rc.8), 2026-12-16.
  'linkgone-r2.operations':
      'e910df2eceff402ea971809987412928cefdbd852aafc3e22b1d887adb9a9773',
};

/// Recorded watches and counting from a date (rc.12), frozen 2026-12-21.
const _watches = {
  'watches-r2.operations':
      '719f46711e617b6f8eb292b0fab3dd9420257ef2d409b671d6c585c0444bcc01',
  'watches-r2.projection.json':
      'da88122f29a35883047ba7e20a308b605af3165a7725c76198ddac9f2d339783',
};

List<String> _lines(String name) =>
    const LineSplitter().convert(File('$_dir/$name').readAsStringSync());

void main() {
  test('fixture bytes are pinned', () {
    for (final MapEntry(key: name, value: digest) in {
      ..._r2,
      ..._notes,
      ..._rewatch,
      ..._watches,
    }.entries) {
      expect(
        sha256.convert(File('$_dir/$name').readAsBytesSync()).toString(),
        digest,
        reason: name,
      );
    }
  });

  test('every r2 family decodes and re-encodes byte for byte', () {
    final lines = _lines('families-r2.operations');
    final records = [for (final line in lines) MediaRecord.decode(line)];
    for (var i = 0; i < lines.length; i++) {
      expect(records[i].encode(), lines[i]);
      expect(records[i].operation.revision, 2);
      expect(records[i].operation.module, 'media');
    }
    final notes = [
      for (final line in _lines('notes-r2.operations'))
        MediaRecord.decode(line),
    ];
    for (final (i, line) in _lines('notes-r2.operations').indexed) {
      expect(notes[i].encode(), line);
      expect(notes[i].operation.revision, 2);
    }
    // The r2 fixture covers the families of 2026-12-10; the notes fixture
    // the notes fields added in rc.7.
    expect({
      ...records.map((r) => r.family),
      ...notes.map((r) => r.family),
    }, mediaFamilies);
    expect(
      notes.map((r) => r.family).toSet().containsAll(mediaNotesFamilies),
      isTrue,
    );
  });

  test('frozen notes saves merge to the frozen fields in any order', () {
    final records = [
      for (final line in _lines('notes-r2.operations'))
        MediaRecord.decode(line),
    ];
    final expected = File('$_dir/notes-r2.projection.json').readAsStringSync();
    expect(notesProjectionOf(records), expected);
    expect(notesProjectionOf(records.reversed), expected);
    for (var seed = 0; seed < 5; seed++) {
      expect(notesProjectionOf([...records]..shuffle(Random(seed))), expected);
    }
  });

  test('frozen r2 operations replay to the frozen projection in any order', () {
    final records = [
      for (final line in _lines('families-r2.operations'))
        MediaRecord.decode(line),
    ];
    final expected = File(
      '$_dir/families-r2.projection.json',
    ).readAsStringSync();
    expect(projectionOf(records), expected);
    expect(projectionOf(records.reversed), expected);
    for (var seed = 0; seed < 5; seed++) {
      expect(projectionOf([...records]..shuffle(Random(seed))), expected);
    }
    final state = MediaState.fold(records, today: '2026-12-10');
    // The Undo retracts the title edit; the Ongoing game with open
    // objectives is In progress.
    expect(state.visible.map((e) => e.title).toSet(), {
      'Lantern Road',
      'Copper Isles',
    });
    expect(
      state
          .view('00000000-0000-4000-8000-0000000000c1')
          .inProgress
          .single
          .rows
          .single
          .entry
          .title,
      'Copper Isles',
    );
  });

  test('a complete r2 action with import provenance decodes and restores', () {
    // The line as the store wrote it, and the chain it starts.
    final [chain, raw] = _lines('import-action-r2.applog');
    final c = jsonDecode(chain) as Map<String, dynamic>;
    final action = UnifiedChain(
      c['space'] as String,
      c['epoch'] as String,
      c['writer'] as String,
    ).decode(raw);
    expect(action.encode(), raw);
    expect(action.provenance!['kind'], 'media.import');
    expect(action.effects.map((e) => e.media!.family).single, 'entry.import');
    final restored = UnifiedDecodedCache.restoreStored([
      (raw, UnifiedDecodedCache.typedFields(action)),
    ]).single;
    final a = action.effect.media!, b = restored.effect.media!;
    expect(b.encode(), a.encode());
    expect(b.hash, a.hash);
    expect(b.id, a.id);
    expect(b.value, a.value);
    expect(restored.encode(), raw);
    expect(
      MediaState.fold([b], today: '2026-12-10').entries.values.single.title,
      'Lantern Road',
    );
  });

  test('frozen rc.8 rewatch saves re-encode and replay in any order', () {
    final lines = _lines('rewatch-r2.operations');
    final records = [for (final line in lines) MediaRecord.decode(line)];
    for (final (i, line) in lines.indexed) {
      expect(records[i].encode(), line);
    }
    final expected = File(
      '$_dir/rewatch-r2.projection.json',
    ).readAsStringSync();
    expect(rewatchProjectionOf(records), expected);
    for (var seed = 0; seed < 5; seed++) {
      expect(
        rewatchProjectionOf([...records]..shuffle(Random(seed))),
        expected,
      );
    }
  });

  test('frozen rc.12 watches and dates re-encode and replay in any order', () {
    final lines = _lines('watches-r2.operations');
    final records = [for (final line in lines) MediaRecord.decode(line)];
    for (final (i, line) in lines.indexed) {
      expect(records[i].encode(), line);
    }
    final expected = File(
      '$_dir/watches-r2.projection.json',
    ).readAsStringSync();
    for (var seed = 0; seed < 5; seed++) {
      expect(
        watchesProjectionOf([...records]..shuffle(Random(seed))),
        expected,
      );
    }
  });

  test('an install that does not know playthrough episodes refuses it whole '
      '(closed key set: rc.7 shows the Update screen and writes nothing)', () {
    final line = _lines(
      'rewatch-r2.operations',
    ).firstWhere((l) => l.contains('"episodes":3'));
    // Today's reader with the field unknown stands in for rc.7's.
    expect(
      () =>
          MediaRecord.decode(line.replaceFirst('"episodes":3', '"episodez":3')),
      throwsFormatException,
    );
  });

  test('frozen rc.8 match candidates read with overview and votes', () {
    final lines = _lines('matches-r2.operations');
    final records = [for (final line in lines) MediaRecord.decode(line)];
    for (final (i, line) in lines.indexed) {
      expect(records[i].encode(), line);
    }
    final s = MediaState.fold(records, today: '2026-12-16');
    final m = s.entries.values.single.matches;
    expect(
      [for (final x in m) (x.id, x.ratings, x.overview)],
      [
        ('movie:12', 6065, 'A king sails home from a long war.'),
        ('tv:13', null, null),
      ],
    );
    // A reader without the keys (rc.7) refuses the record whole.
    final line = lines.firstWhere((l) => l.contains('"overview"'));
    expect(
      () => MediaRecord.decode(line.replaceFirst('"overview"', '"overviex"')),
      throwsFormatException,
    );
  });

  test('frozen rc.8 linkGone reads as a dead link; rc.7 refuses it', () {
    final lines = _lines('linkgone-r2.operations');
    final records = [for (final line in lines) MediaRecord.decode(line)];
    for (final (i, line) in lines.indexed) {
      expect(records[i].encode(), line);
    }
    final s = MediaState.fold(records, today: '2026-12-16');
    expect(s.entries.values.single.linkGone, isTrue);
    final line = lines.firstWhere((l) => l.contains('"linkGone"'));
    expect(
      () => MediaRecord.decode(line.replaceFirst('"linkGone"', '"linkGonx"')),
      throwsFormatException,
    );
  });
}
