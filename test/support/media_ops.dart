import 'package:tandemlog/domain/event.dart';
import 'package:tandemlog/media/media_record.dart';

const mediaSpace = '5ace0000-0000-4000-8000-000000000001';
const writerA = '00000000-0000-4000-8000-00000000000a';
const writerB = '00000000-0000-4000-8000-00000000000b';

String uid(int n) =>
    '00000000-0000-4000-8000-${n.toRadixString(16).padLeft(12, '0')}';

/// Builds chained synthetic Media records per writer with explicit clocks.
class MediaOps {
  final _seq = <String, int>{};
  final _head = <String, String>{};
  final all = <MediaRecord>[];

  MediaRecord op(
    String writer,
    int clock,
    String family,
    String subject,
    Map<String, dynamic> value,
  ) {
    final sequence = (_seq[writer] ?? 0) + 1;
    final record = MediaRecord(
      space: mediaSpace,
      writer: writer,
      sequence: sequence,
      clock: EventClock(BigInt.from(clock)),
      previousHash: _head[writer] ?? '0' * 64,
      family: family,
      subject: subject,
      value: value,
    );
    _seq[writer] = sequence;
    _head[writer] = record.hash;
    all.add(record);
    return record;
  }

  MediaRecord entry(
    String writer,
    int clock,
    String id,
    String title, {
    String status = 'Backlog',
    Map<String, Object?> manual = const {},
    Map<String, Object?> auto = const {},
    Map<String, bool> slots = const {},
    List<String> autoSlots = const [],
    List<Map<String, Object?>> playthroughs = const [],
    List<Map<String, Object?>> notes = const [],
    List<Map<String, Object?>> owned = const [],
    String? added,
    List<String> who = const ['Lee'],
    String type = 'Game',
  }) => op(writer, clock, 'entry.import', id, {
    'values': {
      'type': type,
      'title': title,
      'partOf': null,
      'status': status,
      'parkedReason': null,
      'who': who,
      'added': added,
    },
    'manual': manual,
    'auto': auto,
    'slots': slots,
    'autoSlots': autoSlots,
    'owned': owned,
    'notes': notes,
    'playthroughs': playthroughs,
  });
}

Map<String, Object?> finishedPlay(
  String id, {
  String? started,
  String? finished,
  String level = 'Credits',
}) => {
  'id': id,
  'started': started,
  'finished': finished,
  'level': level,
  'verdict': null,
  'ended': 'finished',
  'minutes': null,
  'platform': null,
};
