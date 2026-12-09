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
};

String _projection(Iterable<MediaRecord> records) {
  final state = MediaState.fold(records, today: '2026-12-09');
  return '${const JsonEncoder.withIndent('  ').convert({
    'today': '2026-12-09',
    'entries': [for (final e in state.entries.values) e.toJson()],
    'lists': [for (final l in state.lists) l.toJson()],
    'slots': [for (final s in state.slots) s.toJson()],
  })}\n';
}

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
    final records = [
      for (final line in const LineSplitter().convert(
        File('$_dir/families-v1.operations').readAsStringSync(),
      ))
        MediaRecord.decode(line),
    ];
    final expected = File(
      '$_dir/families-v1.projection.json',
    ).readAsStringSync();
    expect(_projection(records), expected);
    expect(_projection(records.reversed), expected);
    for (var seed = 0; seed < 5; seed++) {
      expect(_projection([...records]..shuffle(Random(seed))), expected);
    }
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
