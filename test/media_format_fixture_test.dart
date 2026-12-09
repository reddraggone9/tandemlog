import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/storage/unified_record.dart';

const _dir = 'test/fixtures/media';
const _pins = {
  'families-v1.operations':
      'd3eae54740912ac3759894a6cbb3d43c1bbe33a9df9c4bf0cb9edbb1308c82fe',
  'families-v1.projection.json':
      '5e07150ed422ed109b000b370667f22e18a03371a50f468d494725a00042d2f7',
  'import-action-v1.applog':
      'eb39efa701f517afa8af1c9abbde94932e1059b8a3fed12f34aa39f2d0822fe5',
  // Added with the r1 format review (README).
  'families-v1.projection-r1.json':
      '8d7346763af0c11e41e60175ada19adf1d062abe8768f4e1c88b897d775b3db1',
  'review-r1.operations':
      '2e1abecb8ebf64ee97896375a20323ee77408fc0ca68a66a7de4e8969323a40b',
  'review-r1.projection.json':
      '0925132326f05107a796abc5001e0f17c48527918b4114e6d9911833969e7144',
  'import-families-v1.applog':
      '01788b3ddd7ab1b263680ff0dd99885a02ed7b751f8ffe7550ca30a490c7408f',
};

List<MediaRecord> _operations(String name) => [
  for (final line in const LineSplitter().convert(
    File('$_dir/$name').readAsStringSync(),
  ))
    MediaRecord.decode(line),
];

String _projection(Iterable<MediaRecord> records) {
  final state = MediaState.fold(records, today: '2026-12-09');
  return '${const JsonEncoder.withIndent('  ').convert({
    'today': '2026-12-09',
    'entries': [for (final e in state.entries.values) e.toJson()],
    'lists': [for (final l in state.lists) l.toJson()],
    'slots': [for (final s in state.slots) s.toJson()],
  })}\n';
}

const _bastion = '00000000-0000-4000-8000-000000000001';

void main() {
  test('fixture bytes are pinned', () {
    for (final MapEntry(key: name, value: digest) in _pins.entries) {
      expect(
        sha256.convert(File('$_dir/$name').readAsBytesSync()).toString(),
        digest,
        reason: name,
      );
    }
  });

  test('every family decodes and re-encodes byte for byte', () {
    final lines = const LineSplitter().convert(
      File('$_dir/families-v1.operations').readAsStringSync(),
    );
    final records = [for (final line in lines) MediaRecord.decode(line)];
    for (var i = 0; i < lines.length; i++) {
      expect(records[i].encode(), lines[i]);
      expect(records[i].operation.revision, 1);
      expect(records[i].operation.module, 'media');
    }
    expect(records.map((r) => r.family).toSet(), mediaFamilies);
  });

  test('frozen operations replay to the frozen projection in any order', () {
    final records = _operations('families-v1.operations');
    final expected = File(
      '$_dir/families-v1.projection-r1.json',
    ).readAsStringSync();
    expect(_projection(records), expected);
    expect(_projection(records.reversed), expected);
    for (var seed = 0; seed < 5; seed++) {
      expect(_projection([...records]..shuffle(Random(seed))), expected);
    }
  });

  test(
    'the r1 review changed only the replay rule in the first projection',
    () {
      // families-v1.projection.json predates the review: there the replay
      // Bastion was its list's Next and "finished" counted only Finished.
      final before =
          jsonDecode(
                File('$_dir/families-v1.projection.json').readAsStringSync(),
              )
              as Map<String, dynamic>;
      final after =
          jsonDecode(
                File('$_dir/families-v1.projection-r1.json').readAsStringSync(),
              )
              as Map<String, dynamic>;
      final list = (before['lists'] as List).single as Map<String, dynamic>;
      expect((list['finished'], list['next']), (0, _bastion));
      list
        ..remove('finished')
        ..['done'] = 1
        ..['next'] = null;
      expect(after, before);
    },
  );

  test('review rules: Undo of a creation, replay, partial dates, notes', () {
    final records = _operations('review-r1.operations');
    for (final (i, line)
        in const LineSplitter()
            .convert(File('$_dir/review-r1.operations').readAsStringSync())
            .indexed) {
      expect(records[i].encode(), line);
    }
    final expected = File('$_dir/review-r1.projection.json').readAsStringSync();
    expect(_projection(records), expected);
    for (var seed = 0; seed < 5; seed++) {
      expect(_projection([...records]..shuffle(Random(seed))), expected);
    }
    final state = MediaState.fold(records, today: '2026-12-09');
    // Pyre's app Add was undone after a peer's note: no ghost entry.
    expect(state.entries.values.map((e) => e.title), ['Bastion', 'Transistor']);
    final list = state.lists.single;
    expect((list.next!.title, list.done, list.total), ('Transistor', 1, 2));
    final bastion = state.entries.values.first;
    expect(bastion.playthroughs.map((p) => p.finished), ['2015-01-02', '2015']);
    expect(bastion.notes.map((n) => n.text), [
      'Written second',
      'Written first',
    ]);
  });

  test('an import action may carry every non-Undo Media family', () {
    final raw = File(
      '$_dir/import-families-v1.applog',
    ).readAsStringSync().trimRight();
    final action = UnifiedRecord.decode(raw);
    expect(action.encode(), raw);
    expect(action.provenance!['kind'], 'media.import');
    expect(action.effects.map((e) => e.media!.family), [
      'note.edit',
      'playthrough.edit',
      'owned.edit',
      'entry.auto',
    ]);
  });

  test(
    'a complete action with a media effect and import provenance decodes',
    () {
      final raw = File(
        '$_dir/import-action-v1.applog',
      ).readAsStringSync().trimRight();
      final action = UnifiedRecord.decode(raw);
      expect(action.encode(), raw);
      expect(action.effect.kind, 'media');
      expect(action.effect.media!.family, 'entry.import');
      expect(action.provenance!['kind'], 'media.import');
    },
  );

  test('the history store restores Media effects without re-hashing', () {
    final raw = File(
      '$_dir/import-action-v1.applog',
    ).readAsStringSync().trimRight();
    final action = UnifiedRecord.decode(raw);
    final restored = UnifiedDecodedCache.restoreStored([
      (raw, UnifiedDecodedCache.typedFields(action)),
    ]).single;
    final a = action.effect.media!, b = restored.effect.media!;
    expect(b.encode(), a.encode());
    expect(b.hash, a.hash);
    expect(b.id, a.id);
    expect(b.clock, a.clock);
    expect(b.value, a.value);
    expect(restored.encode(), raw);
    expect(
      MediaState.fold([b], today: '2026-12-09').entries.values.single.title,
      'Hades',
    );
  });
}
