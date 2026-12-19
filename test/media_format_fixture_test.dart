import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/storage/unified_record.dart';

import 'media_r2_fixture_freeze_test.dart'
    show notesProjectionOf, projectionOf, rewatchProjectionOf;

const _dir = 'test/fixtures/media';

/// Format r1 (the replaced prerelease format): kept only to prove refusal.
const _r1 = {
  'families-v1.operations':
      'd3eae54740912ac3759894a6cbb3d43c1bbe33a9df9c4bf0cb9edbb1308c82fe',
  'families-v1.projection.json':
      '5e07150ed422ed109b000b370667f22e18a03371a50f468d494725a00042d2f7',
  'import-action-v1.applog':
      'eb39efa701f517afa8af1c9abbde94932e1059b8a3fed12f34aa39f2d0822fe5',
  'families-v1.projection-r1.json':
      '8d7346763af0c11e41e60175ada19adf1d062abe8768f4e1c88b897d775b3db1',
  'review-r1.operations':
      '2e1abecb8ebf64ee97896375a20323ee77408fc0ca68a66a7de4e8969323a40b',
  'review-r1.projection.json':
      '0925132326f05107a796abc5001e0f17c48527918b4114e6d9911833969e7144',
  'import-families-v1.applog':
      '01788b3ddd7ab1b263680ff0dd99885a02ed7b751f8ffe7550ca30a490c7408f',
};

/// Format r2, frozen 2026-12-10 (README.md).
const _r2 = {
  'families-r2.operations':
      '3f286a9f753220a450895b925ddc126b34d3e6f552f53860059976645c6bf23b',
  'families-r2.projection.json':
      'ac9a701c2052cde631f00d6f7dbf829c939541f9be2a7832dee687b33797e265',
  'import-action-r2.applog':
      '387f3a7867efd3f54f2a3a588dfbca46119dff453307824ff5a5451ff364ff18',
};

/// The notes-field families (rc.7), frozen 2026-12-13 (README.md).
const _notes = {
  'notes-r2.operations':
      '41350924d874794a79d896d0bb5181b37d51d5a3ad828ebffd83a77c7d5773fd',
  'notes-r2.projection.json':
      'c669366c1c16040ce14104489aa150e87f3427aa21cb8996967ecd01fd5568ce',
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

/// The v5 action fixtures re-expressed in history format v6
/// (tool/normalization/media_fixtures_v6.py, 2026-12-19; hex hashes, round 3): record 1 of a
/// converted (sealed) prefix holding the same operations (byte-identical
/// for r2; the refused r1 copies use neutral person names).
const _v6 = {
  'import-action-v1.v6.applog':
      '97ad6303631c53bfd6c28db3cd3bf6e8d0d5aca6c7d1315db1e88419a6de943e',
  'import-families-v1.v6.applog':
      '5e27dc12b10ac2702696c267127a7ee01c8ab63375253062c7f91d75d266aef1',
  'import-action-r2.v6.applog':
      '21d7fef5fa7accf5fd09e0b2cb5149c976582501e445838b815ded243039b6a8',
};

/// The chain a v6 action fixture decodes in: the space, epoch and writer of
/// its v5 original, with a converted prefix of one record.
UnifiedChain _chainOf(String v5Name) {
  final v5 =
      jsonDecode(File('$_dir/$v5Name').readAsLinesSync().first)
          as Map<String, dynamic>;
  return UnifiedChain(
    v5['space'] as String,
    v5['epoch'] as String,
    v5['writer'] as String,
    sealedCount: 1,
  );
}

/// The v6 line of a v5 action fixture.
String _v6Line(String v5Name) => File(
  '$_dir/${v5Name.replaceFirst('.applog', '.v6.applog')}',
).readAsStringSync().trimRight();

List<String> _lines(String name) =>
    const LineSplitter().convert(File('$_dir/$name').readAsStringSync());

void main() {
  test('fixture bytes are pinned', () {
    for (final MapEntry(key: name, value: digest) in {
      ..._r1,
      ..._r2,
      ..._notes,
      ..._rewatch,
      ..._v6,
    }.entries) {
      expect(
        sha256.convert(File('$_dir/$name').readAsBytesSync()).toString(),
        digest,
        reason: name,
      );
    }
  });

  test('every r1 record is refused whole with the r1 message', () {
    for (final name in ['families-v1.operations', 'review-r1.operations']) {
      for (final line in _lines(name)) {
        expect(
          () => MediaRecord.decode(line),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              mediaRetiredR1Message,
            ),
          ),
          reason: name,
        );
      }
    }
    for (final name in [
      'import-action-v1.applog',
      'import-families-v1.applog',
    ]) {
      // A v5 line is refused before its operations (format v6).
      expect(
        () => _chainOf(
          name,
        ).decode(File('$_dir/$name').readAsStringSync().trimRight()),
        throwsA(predicate((e) => '$e'.contains('Update the app'))),
        reason: name,
      );
      // The same operations in a v6 action: refused whole with the r1 message.
      expect(
        () => _chainOf(name).decode(_v6Line(name)),
        throwsA(predicate((e) => '$e'.contains(mediaRetiredR1Message))),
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
    // the notes fields added in rc.7 (and older notes they take in).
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
    final raw = _v6Line('import-action-r2.applog');
    final action = _chainOf('import-action-r2.applog').decode(raw);
    expect(action.encode(), raw);
    // The operation inside is byte-identical to the frozen v5 action's.
    final v5 =
        jsonDecode(
              File('$_dir/import-action-r2.applog').readAsLinesSync().first,
            )
            as Map<String, dynamic>;
    expect(action.effect.raw, ((v5['effects'] as List).single as Map)['raw']);
    expect(action.provenance, v5['provenance']);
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
