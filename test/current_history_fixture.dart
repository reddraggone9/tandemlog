import 'dart:typed_data';
import 'package:tandemlog/domain/event.dart';
import 'package:tandemlog/storage/task_store.dart';
import 'package:tandemlog/food/food_record.dart';

import 'support/v6_history.dart';

/// A peer file (format v6): its installation header, then [event] rebuilt as
/// the peer's first live op (id 1, ms clock from [fixtureMs]).
Uint8List peerBytesFor(TaskStore owner, LogEvent event) {
  // Live op ids are derived from the writer's own file (format v6), so the
  // event's id must be the one the file gives it: tests refer to it.
  if (event.sequence != 1) {
    throw ArgumentError('A peer file holding one op gives it id 1.');
  }
  final log = AppLogBuilder.forManifest(owner.unified!.manifest, event.writer);
  final ms = fixtureMs(event.clock);
  log.joined(ms: ms > 0 ? ms - 1 : 0);
  log.task(event);
  return log.bytes;
}

// A peer publishes complete current actions: its installation header, then
// one action per Food record, rebuilt with derived ids and ms clocks (the
// operation order follows the clock).
Uint8List peerFoodBytesFor(TaskStore owner, List<FoodRecord> records) {
  final log = AppLogBuilder.forManifest(
    owner.unified!.manifest,
    records.first.writer,
  );
  final first = fixtureMs(records.first.clock);
  log.joined(ms: first > 0 ? first - 1 : 0);
  for (final (i, original) in records.indexed) {
    if (original.sequence != i + 1) {
      throw ArgumentError('Peer op ids are 1, 2, ... in file order.');
    }
    final ms = fixtureMs(original.clock);
    log.add([
      foodOf(original),
    ], ms: log.lastMs != null && ms <= log.lastMs! ? null : ms);
  }
  return log.bytes;
}
