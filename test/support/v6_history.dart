import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:tandemlog/domain/event.dart';
import 'package:tandemlog/food/food_record.dart';
import 'package:tandemlog/food/inventory.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/unified_manifest.dart';
import 'package:tandemlog/storage/unified_record.dart';

/// Shared helpers for history format v6 fixtures (design/schema.md "History
/// format v6"). A line decodes only in its chain context, and live records
/// derive op ids, ms clocks and predecessors, so fixtures build peer files the
/// way the app appends ([AppLogBuilder]) and read files through a chain
/// ([decodeAppLog]).

typedef EffectBuilder =
    UnifiedEffect Function(int sequence, EventClock clock, String head);

/// Decodes the complete lines of one writer file of [manifest] in order. An
/// unterminated tail is ignored, as the app does.
List<UnifiedRecord> decodeAppLog(
  UnifiedManifest manifest,
  String writer,
  List<int> bytes,
) => decodeAppLines(
  manifest.space,
  manifest.epoch,
  writer,
  completeLines(bytes),
  sealedCount: manifest.anchoredCount(writer),
);

/// Decodes [lines] of one writer file from record 1.
List<UnifiedRecord> decodeAppLines(
  String space,
  String epoch,
  String writer,
  Iterable<String> lines, {
  int sealedCount = 0,
}) {
  final chain = UnifiedChain(space, epoch, writer, sealedCount: sealedCount);
  final out = <UnifiedRecord>[];
  for (final line in lines) {
    final r = chain.decode(line);
    chain.advance(r);
    out.add(r);
  }
  return out;
}

/// The chain after every complete line of one writer file of [manifest]:
/// what the next record of that writer needs.
UnifiedChain chainAfter(
  UnifiedManifest manifest,
  String writer,
  List<int> bytes,
) => UnifiedChain.after(
  manifest.space,
  manifest.epoch,
  writer,
  decodeAppLog(manifest, writer, bytes),
  sealedCount: manifest.anchoredCount(writer),
);

/// The manifest `anchored` and `conversions` arguments of a workspace whose
/// writer's records 1..[count] form a converted (sealed) prefix ending at
/// [head], converted from epoch [from] (format v6). The source head is
/// [head] too: these synthetic fixtures have no real source history.
({
  Map<String, Map<String, dynamic>> anchored,
  List<Map<String, dynamic>> conversions,
})
convertedPrefix(String from, String writer, int count, String head) => (
  anchored: {
    writer: {'count': count, 'head': head},
  },
  conversions: [
    {
      'from': from,
      'sources': {
        writer: {'count': count, 'head': head},
      },
    },
  ],
);

/// The ms part of [clock].
int msOf(EventClock clock) => (clock.value ~/ BigInt.from(1000000)).toInt();

/// The LF-terminated lines of [bytes] (an unterminated tail is dropped).
List<String> completeLines(List<int> bytes) {
  final text = utf8.decode(bytes);
  final end = text.lastIndexOf('\n');
  if (end < 0) return const [];
  return text.substring(0, end).split('\n');
}

/// The manifest of a folder on disk.
UnifiedManifest folderManifest(String folder) => UnifiedManifest.decode(
  File('$folder/tandemlog-space.json').readAsStringSync(),
);

/// Decodes `<writer>.applog` in [folder] with the folder's manifest.
List<UnifiedRecord> decodeFolderLog(String folder, String writer) =>
    decodeAppLog(
      folderManifest(folder),
      writer,
      File('$folder/${unifiedLogName(writer)}').readAsBytesSync(),
    );

/// Decodes `<writer>.applog` of an app folder with its manifest.
Future<List<UnifiedRecord>> readAppLog(LogFolder folder, String writer) async =>
    decodeAppLog(
      UnifiedManifest.decode(
        utf8.decode(await folder.read('tandemlog-space.json')),
      ),
      writer,
      await folder.read(unifiedLogName(writer)),
    );

/// The ms value whose first op clock is not before [clock] (format v6 stores
/// milliseconds; op i of a record is ms*10^6 + i ns).
int msAtOrAfter(EventClock clock) {
  final million = BigInt.from(1000000);
  final ms = clock.value ~/ million;
  return (clock.value % million == BigInt.zero ? ms : ms + BigInt.one).toInt();
}

/// The record ms for a fixture written with an old ns [clock]: a whole ms
/// maps exactly; small synthetic clocks (below 10^12 ns, not real times)
/// become that many ms, which keeps their order; other ns clocks round up.
int fixtureMs(EventClock clock) {
  final million = BigInt.from(1000000);
  if (clock.value % million == BigInt.zero) {
    return (clock.value ~/ million).toInt();
  }
  return clock.value < BigInt.from(1000000000000)
      ? clock.value.toInt()
      : msAtOrAfter(clock);
}

/// Builds one writer file the way the app appends: each record gets the next
/// own op ids, ms clocks (op i = ms*10^6 + i) and chained predecessors.
class AppLogBuilder {
  AppLogBuilder(
    String space,
    String epoch,
    String writer, {
    int sealedCount = 0,
  }) : chain = UnifiedChain(space, epoch, writer, sealedCount: sealedCount);

  /// Continues an existing writer file ([records] from record 1).
  AppLogBuilder.after(
    String space,
    String epoch,
    String writer,
    List<UnifiedRecord> records, {
    int sealedCount = 0,
  }) : chain = UnifiedChain.after(
         space,
         epoch,
         writer,
         records,
         sealedCount: sealedCount,
       ) {
    this.records.addAll(records);
  }

  /// A builder for an existing app folder's manifest.
  AppLogBuilder.forManifest(UnifiedManifest m, String writer)
    : this(m.space, m.epoch, writer);

  UnifiedChain chain;
  final records = <UnifiedRecord>[];

  /// Drops the last record (to replace it with a different one).
  UnifiedRecord dropLast() {
    final last = records.removeLast();
    chain = UnifiedChain.after(
      chain.space,
      chain.epoch,
      chain.writer,
      records,
      sealedCount: chain.sealedCount,
    );
    return last;
  }

  String get writer => chain.writer;
  String get space => chain.space;

  /// The ms of the last record, or null.
  int? get lastMs => chain.clock == null
      ? null
      : (chain.clock!.value ~/ BigInt.from(1000000)).toInt();

  /// Appends a record built from [builders] at [ms] (default: one ms after
  /// the previous record). [observed] is the complete frontier of OTHER
  /// writers (default: unchanged).
  UnifiedRecord add(
    List<EffectBuilder> builders, {
    int? ms,
    Map<String, UnifiedFrontier>? observed,
    Map<String, dynamic>? provenance,
  }) {
    final r = chain.nextLive(
      builders,
      ms: ms ?? (lastMs ?? 1797000000000) + 1,
      observed: observed,
      provenance: provenance,
    );
    final decoded = chain.decode(r.encode());
    chain.advance(decoded);
    records.add(decoded);
    return decoded;
  }

  /// Appends the installation header (`writer.joined`).
  UnifiedRecord joined({int? ms, Map<String, UnifiedFrontier>? observed}) =>
      add([(s, c, h) => UnifiedEffect.joined()], ms: ms, observed: observed);

  /// Appends one record holding the Task effect [event], rebuilt with this
  /// writer's next id, the record clock and the chained predecessor.
  UnifiedRecord task(
    LogEvent event, {
    int? ms,
    Map<String, UnifiedFrontier>? observed,
  }) => add([taskOf(event)], ms: ms ?? _msFor(event.clock), observed: observed);

  int? _msFor(EventClock clock) {
    final ms = fixtureMs(clock);
    final last = lastMs;
    return last != null && ms <= last ? null : ms;
  }

  List<String> get lines => [for (final r in records) r.encode()];
  Uint8List get bytes =>
      Uint8List.fromList(utf8.encode(lines.map((l) => '$l\n').join()));
}

/// Rebuilds a Task event at the given id, clock and predecessor (writer,
/// entity, type, data, revision and attribution are kept).
EffectBuilder taskOf(LogEvent e, {String kind = 'task'}) =>
    (sequence, clock, head) => UnifiedEffect(
      kind,
      LogEvent(
        e.space,
        e.writer,
        sequence,
        clock,
        e.entity,
        e.type,
        e.data,
        attributedWriter: e.attributedWriter,
        operationRevision: e.operationRevision,
      ).encode(previousHash: head),
    );

/// Rebuilds a Food operation at the given id and clock: the operation id is
/// `writer:sequence` and its order the clock (FoodRecord identity rules).
/// [createdWith] defaults to the original basis.
EffectBuilder foodOf(
  FoodRecord r, {
  Map<String, String>? createdWith,
  FoodOperation Function(String id, int order)? operation,
}) => (sequence, clock, head) {
  final id = '${r.writer}:$sequence', order = clock.value.toInt();
  final op =
      operation?.call(id, order) ??
      FoodOperation.fromJson({
        ...r.operation.toJson(),
        'id': id,
        'order': '$order',
      }, unified: true);
  return UnifiedEffect(
    'food',
    FoodRecord(
      space: r.space,
      writer: r.writer,
      sequence: sequence,
      clock: clock,
      previousHash: head,
      createdWith: createdWith ?? r.createdWith,
      operation: op,
    ).encode(),
  );
};

/// Rebuilds a Media operation at the given id, clock and predecessor.
EffectBuilder mediaOf(MediaRecord r) =>
    (sequence, clock, head) => UnifiedEffect(
      'media',
      MediaRecord(
        space: r.space,
        writer: r.writer,
        sequence: sequence,
        clock: clock,
        previousHash: head,
        family: r.family,
        subject: r.subject,
        value: r.value,
      ).encode(),
    );
