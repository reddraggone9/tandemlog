import 'event.dart';

/// A completion embeds the single authoritative seed for a derived occurrence.
/// This is a materialized creation only; never append it to canonical history.
///
/// [snapshot] is the completion's full successor snapshot: the stored one
/// (revision 3) or the one rebuilt by [deriveSuccessorSnapshot] (revision 5).
LogEvent successorCreation(
  LogEvent completion, {
  Map<String, dynamic>? snapshot,
}) {
  snapshot ??= completion.data['successor'] as Map<String, dynamic>;
  if (!snapshot.containsKey('title')) {
    throw FormatFailure(
      'Derived successor needs its parent history in ${completion.id}.',
    );
  }
  final id = snapshot['id'] as String;
  final data = Map<String, dynamic>.from(snapshot)..remove('id');
  data['tagOrigin'] = id;
  return LogEvent(
    completion.space,
    completion.writer,
    completion.sequence,
    completion.clock,
    id,
    'task.created',
    data,
  );
}

/// Whether [completion] stores only its successor's computed dates
/// (`task.complete/5`).
bool hasDerivedSuccessor(LogEvent completion) =>
    completion.data.containsKey('next');

/// The successor snapshot of a revision-5 completion, rebuilt from the
/// parent's history inside the completion's own frontier: what the
/// completing writer saw. Title, notes, assignee and tags are the parent's;
/// the schedule is the parent's with the stored `next` fields over it. Dates
/// are never recomputed here (no zone, tzdb or recurrence code is involved).
///
/// [parentEvents] are the parent's own events and [parentSeeds] the
/// completions naming the parent as their successor; only those inside the
/// frontier count. [seedSnapshot] gives a seed's full snapshot. The writer
/// stores revision 5 only when this rebuilds exactly the snapshot it would
/// otherwise store, so every reader with the same frontier rebuilds it too.
Map<String, dynamic> deriveSuccessorSnapshot(
  LogEvent completion,
  Iterable<LogEvent> parentEvents,
  Iterable<LogEvent> parentSeeds,
  Map<String, dynamic> Function(LogEvent seed) seedSnapshot,
) {
  final proof = completion.data['inheritance'] ?? completion.data['checklist'];
  final frontiers = proof is Map ? proof['frontiers'] : null;
  final next = completion.data['next'];
  if (frontiers is! Map || next is! Map) {
    throw FormatFailure('Derived successor needs its frontier.');
  }
  bool inside(LogEvent event) {
    final head = frontiers[event.writer];
    return head != null && event.sequence <= proofFrontierSeq(head);
  }

  final seeds = parentSeeds
      .where((seed) => seed.id != completion.id && inside(seed))
      .toList();
  if (seeds.length > 1) {
    throw FormatFailure(
      'Derived successor has several parent seeds in ${completion.id}.',
    );
  }
  final history = [
    ...parentEvents.where(
      (event) => event.entity == completion.entity && inside(event),
    ),
    for (final seed in seeds)
      successorCreation(seed, snapshot: seedSnapshot(seed)),
  ]..sort(compareEvents);
  final state = history.isEmpty ? null : project(history);
  if (state == null || state['kind'] != 'task' || state['schedule'] is! Map) {
    throw FormatFailure(
      'Derived successor parent is unavailable in ${completion.id}.',
    );
  }
  final snapshot = <String, dynamic>{
    'id': (completion.data['successor'] as Map)['id'],
    'title': state['title'],
    'description': state['description'],
    'assignee': state['assignee'],
    'tags': state['tags'],
    // Every key, as TaskSchedule.toJson writes it: absent means null.
    'schedule': <String, dynamic>{
      for (final key in scheduleFieldNames)
        key: next.containsKey(key)
            ? next[key]
            : (state['schedule'] as Map)[key],
    },
  };
  validateTask(snapshot, successor: true);
  return snapshot;
}

/// Minimal input used by both SQLite materialization and standalone exporters.
/// Callers provide actions in canonical event order (clock, writer, sequence).
class OrderAction {
  final String entity, type;
  final String? before, successor;
  const OrderAction(this.entity, this.type, {this.before, this.successor});
  factory OrderAction.fromEvent(LogEvent event) => OrderAction(
    event.entity,
    event.type,
    before: event.data['before'] as String?,
    successor: (event.data['successor'] as Map?)?['id'] as String?,
  );
}

List<String> projectOrder(
  Iterable<String> availableInCreationOrder,
  Iterable<OrderAction> actions,
) {
  final available = availableInCreationOrder.toSet();
  final ordered = <String>[];
  // Every placed ID remains in the order: moves only remove it temporarily.
  // Keep membership separately so creation/fallback do not scan the growing
  // list for every ID. Deferred moves and insertion order stay unchanged.
  final placed = <String>{};
  final pending = <(String, String?)>[];
  final seeded = <String>{};
  bool move(String entity, String? before) {
    if (!placed.contains(entity) ||
        (before != null && !placed.contains(before))) {
      return false;
    }
    ordered.remove(entity);
    ordered.insert(
      before == null ? ordered.length : ordered.indexOf(before),
      entity,
    );
    return true;
  }

  void settlePending() =>
      pending.removeWhere((action) => move(action.$1, action.$2));
  for (final action in actions) {
    if (isTaskCompletion(action.type)) {
      final next = action.successor;
      if (next == null || !seeded.add(next) || !available.contains(next)) {
        continue;
      }
      if (placed.add(next)) ordered.add(next);
      if (!move(next, action.entity)) pending.add((next, action.entity));
      settlePending();
    } else if (action.type == 'task.moved') {
      if (!move(action.entity, action.before)) {
        pending.add((action.entity, action.before));
      }
    } else if ((action.type == 'task.created' ||
            action.type == 'task.createdWithText' ||
            action.type == 'user.created') &&
        available.contains(action.entity) &&
        !placed.contains(action.entity)) {
      ordered.add(action.entity);
      placed.add(action.entity);
      settlePending();
    }
  }
  for (final id in available) {
    if (placed.add(id)) ordered.add(id);
  }
  settlePending();
  return ordered;
}

/// Cleanup only retracts an untouched proposal. Any independent history or
/// anchor dependency preserves its original seed, including late arrivals.
class SuccessorSelection {
  final LogEvent seed;
  final bool suppressed;
  const SuccessorSelection(this.seed, this.suppressed);
}

SuccessorSelection selectSuccessor(
  List<LogEvent> seeds,
  Iterable<LogEvent> parentHistory, {
  required bool protected,
}) {
  seeds.sort(compareEvents);
  if (protected) return SuccessorSelection(seeds.first, false);
  final cancelled = parentHistory
      .where((e) => e.type == 'task.recurringCompletionUndone')
      .map((e) => e.data['completion'])
      .toSet();
  final surviving = seeds.where((e) => !cancelled.contains(e.id));
  return surviving.isEmpty
      ? SuccessorSelection(seeds.first, true)
      : SuccessorSelection(surviving.first, false);
}
