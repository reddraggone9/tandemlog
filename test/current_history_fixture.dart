import 'dart:typed_data';
import 'package:tandemlog/domain/event.dart';
import 'package:tandemlog/storage/task_store.dart';
import 'package:tandemlog/food/food_record.dart';

import 'support/v6_history.dart';

/// A peer file (format v6): its installation header, then [event] rebuilt as
/// the peer's first live op (id 1, ms clock at or after the event's clock).
Uint8List peerBytesFor(TaskStore owner, LogEvent event) {
  final log = AppLogBuilder.forManifest(owner.unified!.manifest, event.writer);
  final ms = msAtOrAfter(event.clock);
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
  final first = msAtOrAfter(records.first.clock);
  log.joined(ms: first > 0 ? first - 1 : 0);
  for (final original in records) {
    final ms = msAtOrAfter(original.clock);
    log.add([
      foodOf(original),
    ], ms: log.lastMs != null && ms <= log.lastMs! ? null : ms);
  }
  return log.bytes;
}
