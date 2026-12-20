import 'completion_instant.dart';
import 'dart:convert';
import 'current_operation.dart';
import 'utf8_byte_limit.dart';
import 'event_chain.dart';
export 'event_chain.dart';
import 'event_clock.dart';
export 'event_clock.dart';
import 'package:uuid/uuid.dart';
import 'schedule.dart' hide validateSchedule;
import 'wall_time.dart';
import 'checklist.dart';

/// 128 bits as unpadded base64url (projection.dart successorDigest).
final _successorDigestShape = RegExp(r'^[A-Za-z0-9_-]{21}[AQgw]$');

const protocolVersion = 3;

/// Native commands whose prepared bytes survive an uncertain append outcome.
const nativeTextIntentTypes = {
  'task.createdWithText',
  'task.completedWithText',
  'task.completedKeepingSuccessor',
  'task.completedWithChecklist',
  'checklist.itemCreated',
  'task.textEdited',
  'task.textEditUndone',
  'text.baselineInitialized',
};
bool isTaskCompletion(String type) =>
    type == 'task.completed' ||
    type == 'task.completedWithText' ||
    type == 'task.completedKeepingSuccessor' ||
    type == 'task.completedWithChecklist';
bool isNativeTextCreation(String type) =>
    type == 'task.createdWithText' || type == 'checklist.itemCreated';
bool hasNativeTaskSuccessor(LogEvent event) =>
    event.type == 'task.completedWithText' ||
    (event.type == 'task.completedWithChecklist' &&
        event.data['inheritance'] != null);
bool isScalarSuccessorInitialization(LogEvent event) =>
    event.type == 'task.completed' ||
    (event.type == 'task.completedWithChecklist' &&
        !event.data.containsKey('inheritance'));

/// Same UUID namespace admission as the installed UUID implementation
/// (`Uuid.isValidUUID`, strict RFC 9562: the nil or max UUID, or version 0-8
/// with variant 8, 9, a or b), with canonical lowercase hyphenated spelling so
/// identities cannot alias by case. Checked by character: it runs for every
/// writer on every history refresh, and AOT regular expressions are
/// interpreted (tested against the package validator).
bool isCanonicalId(Object? value) {
  if (value is! String || value.length != 36) return false;
  for (var i = 0; i < 36; i++) {
    final c = value.codeUnitAt(i);
    if (i == 8 || i == 13 || i == 18 || i == 23) {
      if (c != 0x2d) return false;
    } else if (!(c >= 0x30 && c <= 0x39 || c >= 0x61 && c <= 0x66)) {
      return false;
    }
  }
  if (value == '00000000-0000-0000-0000-000000000000' ||
      value == 'ffffffff-ffff-ffff-ffff-ffffffffffff') {
    return true;
  }
  final variant = value.codeUnitAt(19);
  return value.codeUnitAt(14) <= 0x38 &&
      (variant == 0x38 ||
          variant == 0x39 ||
          variant == 0x61 ||
          variant == 0x62);
}

bool _validReference(Object? value, {bool tag = false}) {
  if (value is! String) return false;
  final parts = value.split(':');
  return parts.length == (tag ? 3 : 2) &&
      isCanonicalId(parts[0]) &&
      RegExp(r'^[1-9][0-9]*$').hasMatch(parts[1]) &&
      (!tag || RegExp(r'^(0|[1-9][0-9]*)$').hasMatch(parts[2]));
}

class FormatFailure implements Exception {
  final String message;
  FormatFailure(this.message);
  @override
  String toString() => message;
}

/// Wire validation is deliberately independent of Flutter and persistence.
class LogEvent {
  final String space, writer, entity, type;
  final int sequence;
  final EventClock clock;
  final Map<String, dynamic> data;
  final String? previousHash, hash;
  final String? attributedWriter, integrityHash;
  final int? operationRevision;
  final String? canonicalRaw;
  LogEvent(
    this.space,
    this.writer,
    this.sequence,
    this.clock,
    this.entity,
    this.type,
    this.data, {
    this.previousHash,
    this.hash,
    this.canonicalRaw,
    this.attributedWriter,
    this.integrityHash,
    this.operationRevision,
  });
  // Identity uses immutable envelope fields, independently of payload/replay.
  // Reuse its representation during repeated history/set reconstruction.
  late final String _id = '$writer:$sequence';
  String get id => _id;
  String get author => attributedWriter ?? writer;
  CurrentOperation currentOperation({String? previousHash}) {
    final predecessor =
        previousHash ??
        this.previousHash ??
        (sequence == 1 ? eventGenesisHash(space, writer) : null);
    if (!isEventHash(predecessor)) {
      throw FormatFailure(
        'A valid predecessor is required for this operation.',
      );
    }
    final payload = normalizeTaskAction(type, data);
    return CurrentOperation(
      module: 'tasks',
      space: space,
      author: author,
      writer: writer,
      sequence: sequence,
      clock: clock.toJson(),
      subject: entity,
      family: payload.family,
      revision:
          operationRevision ??
          (isTaskCompletion(type) && data.containsKey('next')
              ? (hasLeanCompletionProof(data) ? 6 : 5)
              : operationUsesExtendedRecurrence(payload.value)
              ? 4
              : isTaskCompletion(type) && data.containsKey('completedInstant')
              ? 3
              : operationUsesAdditionalZone(payload.value)
              ? 2
              : 1),
      value: payload.value,
      predecessor: predecessor!,
      referenceHash: hash,
    );
  }

  Map<String, dynamic> toJson({String? previousHash}) {
    try {
      return currentOperation(previousHash: previousHash).toJson();
    } on FormatException catch (error) {
      throw FormatFailure(error.message);
    }
  }

  String encode({String? previousHash}) {
    try {
      return currentOperation(previousHash: previousHash).encode();
    } on FormatException catch (error) {
      throw FormatFailure(error.message);
    }
  }

  factory LogEvent.decode(String raw) {
    try {
      if (raw.length > 1024 * 1024 || exceedsUtf8ByteLimit(raw, 1024 * 1024)) {
        throw FormatFailure('Oversized event.');
      }
      final operation = CurrentOperation.decode(raw, module: 'tasks');
      final (action, payload) = taskActionFromCurrent(operation);
      final j = <String, dynamic>{
        'space': operation.space,
        'writer': operation.writer,
        'seq': operation.sequence,
        'clock': operation.clock,
        'entity': operation.subject,
        'type': action,
        'data': payload,
        'previousHash': operation.predecessor,
        'hash': operation.referenceHash,
      };
      if (!isCanonicalId(operation.author)) {
        throw FormatFailure('Invalid operation author.');
      }
      for (final key in ['space', 'writer', 'entity']) {
        if (j[key] is! String || !isCanonicalId(j[key])) {
          throw FormatFailure('Invalid $key identifier.');
        }
      }
      for (final key in ['seq']) {
        if (j[key] is! int || j[key] < 1 || j[key] > 9007199254740991) {
          throw FormatFailure('Invalid $key counter.');
        }
      }
      final d = j['data'] as Map<String, dynamic>;
      void text(String key, int max, {bool empty = false}) {
        if (d[key] is! String ||
            (d[key] as String).length > max ||
            (!empty && (d[key] as String).trim().isEmpty)) {
          throw FormatFailure('Invalid $key.');
        }
      }

      switch (j['type']) {
        case 'user.created':
          text('name', 100);
        case 'task.created':
        case 'task.createdWithText':
          text('title', 500);
          text('description', 10000, empty: true);
          if (d['assignee'] is! String || !isCanonicalId(d['assignee'])) {
            throw FormatFailure('Invalid assignee.');
          }
        case 'task.edited':
          if (!d.containsKey('title') &&
              !d.containsKey('description') &&
              !d.containsKey('schedule') &&
              !d.containsKey('tagChanges') &&
              !d.containsKey('assignee')) {
            throw FormatFailure('Empty edit.');
          }
          if (d.containsKey('assignee') && !isCanonicalId(d['assignee'])) {
            throw FormatFailure('Invalid assignee.');
          }
          if (d.containsKey('title')) text('title', 500);
          if (d.containsKey('description')) {
            text('description', 10000, empty: true);
          }
        case 'task.textEdited':
          validateTextChanges(d['changes']);
          if (d.containsKey('intent') && d['intent'] != 'undo') {
            throw FormatFailure('Unsupported native text intent.');
          }
          if (d.containsKey('assignee') && !isCanonicalId(d['assignee'])) {
            throw FormatFailure('Invalid assignee.');
          }
        case 'checklist.itemCreated':
          text('title', 500);
          text('description', 10000, empty: true);
          if (!isCanonicalId(d['parent']) || d['parent'] == j['entity']) {
            throw FormatFailure('Invalid checklist parent.');
          }
          validateTextSeedDescriptor(d['text']);
          if (!d.containsKey('before') ||
              (d['before'] != null &&
                  (!isCanonicalId(d['before']) ||
                      d['before'] == j['entity']))) {
            throw FormatFailure('Invalid checklist order anchor.');
          }
        case 'checklist.itemEdited':
          if (d['completed'] is! bool) {
            throw FormatFailure('Invalid checklist completion state.');
          }
        case 'checklist.itemMoved':
          if (!d.containsKey('before') ||
              (d['before'] != null &&
                  (!isCanonicalId(d['before']) ||
                      d['before'] == j['entity']))) {
            throw FormatFailure('Invalid checklist order anchor.');
          }
        case 'checklist.itemDeleted':
          break;
        case 'task.textEditUndone':
          if (!_validReference(d['operation'])) {
            throw FormatFailure('Invalid native text operation reference.');
          }
          validateTextChanges(d['changes'], empty: true);
        case 'text.baselineInitialized':
          if (j['entity'] != j['space']) {
            throw FormatFailure(
              'Text initialization must reference its workspace.',
            );
          }
          validateTextBaseline(d);
        case 'task.deleted':
          break;
        case 'task.moved':
          if (d['before'] != null &&
              (d['before'] is! String ||
                  !isCanonicalId(d['before']) ||
                  d['before'] == j['entity'])) {
            throw FormatFailure('Invalid order anchor.');
          }
          if (!d.containsKey('before')) {
            throw FormatFailure('Missing order anchor.');
          }
        case 'task.completed':
        case 'task.completedWithText':
        case 'task.completedKeepingSuccessor':
        case 'task.completedWithChecklist':
          if (d.containsKey('completedInstant')) {
            decodeCompletionInstant(d['completedInstant']);
          }
          if (d.containsKey('completedAt')) {
            if (d['completedAt'] is! String ||
                DateTime.tryParse(d['completedAt']) == null) {
              throw FormatFailure('Invalid completion date.');
            }
          }
          if (d.containsKey('completedAt')) {
            parseCivilDate((d['completedAt'] as String).substring(0, 10));
          }
          if (d.containsKey('next')) {
            // Revision 5: only the computed dates are stored; the snapshot
            // is rebuilt from the parent (deriveSuccessorSnapshot).
            final next = d['next'];
            final successor = d['successor'];
            if (operation.revision < 5 ||
                next is! Map<String, dynamic> ||
                next.isEmpty ||
                next.keys.any((k) => !scheduleFieldNames.contains(k)) ||
                successor is! Map ||
                successor.length != 2 ||
                successor['digest'] is! String ||
                !_successorDigestShape.hasMatch(successor['digest'])) {
              throw FormatFailure('Invalid derived successor.');
            }
            final proof = d['inheritance'] ?? d['checklist'];
            if (proof is! Map || proof['frontiers'] is! Map) {
              throw FormatFailure('Derived successor needs its frontier.');
            }
          }
          // Revision 6 is revision 5 with lean proofs; one spelling each.
          // The revision decides which spelling every proof must have (the
          // proof validators below check each entry), not the proof's shape
          // (review 12-19 #6).
          final leanProofs = operation.revision == 6;
          if (leanProofs &&
              (!d.containsKey('next') ||
                  d['inheritance'] == null && d['checklist'] == null)) {
            throw FormatFailure('Completion proof does not match revision.');
          }
          if (d.containsKey('successor')) {
            final next = d['successor'];
            if (next is! Map<String, dynamic> ||
                next['id'] is! String ||
                !isCanonicalId(next['id'])) {
              throw FormatFailure('Invalid successor.');
            }
            if (!d.containsKey('next')) validateTask(next, successor: true);
            if (next['id'] != const Uuid().v5(j['entity'], 'successor')) {
              throw FormatFailure('Invalid derived successor identity.');
            }
          }
          if (j['type'] == 'task.completedWithText') {
            if (!d.containsKey('successor') ||
                d['inheritance'] is! Map<String, dynamic>) {
              throw FormatFailure(
                'Native completion requires text inheritance.',
              );
            }
            validateTextInheritance(
              d['inheritance'] as Map<String, dynamic>,
              lean: leanProofs,
            );
          }
          if (j['type'] == 'task.completedWithChecklist') {
            if (d['successor'] is! Map<String, dynamic> ||
                (!d.containsKey('completedAt') &&
                    !d.containsKey('completedInstant'))) {
              throw FormatFailure('Checklist recurrence requires a successor.');
            }
            validateChecklistCopy(
              d['checklist'],
              (d['successor'] as Map)['id'] as String,
              lean: leanProofs,
            );
            if (d.containsKey('inheritance')) {
              if (d['inheritance'] is! Map<String, dynamic>) {
                throw FormatFailure('Invalid parent text inheritance.');
              }
              validateTextInheritance(
                d['inheritance'] as Map<String, dynamic>,
                lean: leanProofs,
              );
            }
          }
          if (j['type'] == 'task.completedKeepingSuccessor') {
            final retained = d['retainedSuccessor'];
            if ((!d.containsKey('completedAt') &&
                    !d.containsKey('completedInstant')) ||
                retained is! Map<String, dynamic> ||
                !_keys(retained, {'id', 'completion', 'hash'}) ||
                retained['id'] != const Uuid().v5(j['entity'], 'successor') ||
                !_validReference(retained['completion']) ||
                (retained['completion'] as String).length > 80 ||
                !isEventHash(retained['hash'])) {
              throw FormatFailure('Invalid retained historical successor.');
            }
            final source = (retained['completion'] as String).split(':');
            if (source.first == j['writer'] &&
                BigInt.parse(source.last) >= BigInt.from(j['seq'] as int)) {
              throw FormatFailure(
                'Historical completion cannot reference a forward operation.',
              );
            }
          }
          break;
        case 'task.completionUndone':
        case 'task.recurringCompletionUndone':
          text('completion', 80);
          if (!_validReference(d['completion'])) {
            throw FormatFailure('Invalid completion reference.');
          }
        case 'task.operationUndone':
          text('operation', 80);
          if (!_validReference(d['operation'])) {
            throw FormatFailure('Invalid operation reference.');
          }
        default:
          throw FormatFailure(
            'Unknown event ${j['type']}. Update the app; history was preserved.',
          );
      }
      if (j['type'] == 'task.created' || j['type'] == 'task.createdWithText') {
        validateTask(d);
      }
      if (j['type'] == 'task.createdWithText') {
        validateTextSeedDescriptor(d['text']);
      }
      if ((j['type'] == 'task.edited' || j['type'] == 'task.textEdited') &&
          d.containsKey('schedule')) {
        validateSchedule(d['schedule']);
      }
      if (d.containsKey('tagChanges')) validateTagChanges(d['tagChanges']);
      validateTaskActionFields(j['type'] as String, d);
      if (!isEventHash(j['previousHash']) || !isEventHash(j['hash'])) {
        throw FormatFailure('Invalid event chain hash.');
      }
      return LogEvent(
        j['space'],
        j['writer'],
        j['seq'],
        EventClock.fromJson(j['clock']),
        j['entity'],
        j['type'],
        _freezeJson(d) as Map<String, dynamic>,
        previousHash: j['previousHash'],
        hash: j['hash'],
        canonicalRaw: raw,
        attributedWriter: operation.author,
        integrityHash: operation.contentHash,
        operationRevision: operation.revision,
      );
    } on FormatFailure {
      rethrow;
    } on FormatException catch (error) {
      throw FormatFailure(error.message);
    } catch (_) {
      throw FormatFailure('Malformed event. History was preserved.');
    }
  }
}

int compareEvents(LogEvent a, LogEvent b) {
  final c = a.clock.compareTo(b.clock);
  return c != 0
      ? c
      : (a.writer != b.writer
            ? a.writer.compareTo(b.writer)
            : a.sequence.compareTo(b.sequence));
}

/// Replay is a pure function of an event set; never emits authoritative events.
Map<String, dynamic>? project(List<LogEvent> events) {
  if (events.any((event) => isChecklistCreation(event.type))) {
    return projectChecklistItem(events);
  }
  events.sort(compareEvents);
  Map<String, dynamic>? state;
  final completions = <String>{};
  final undone = <String>{};
  final tagAdds = <String, String>{};
  final tagRemoves = <String>{};
  final retracted = retractedOperationIds(events);
  for (final e in events) {
    if (e.type == 'user.created' ||
        e.type == 'task.created' ||
        e.type == 'task.createdWithText') {
      if (state != null) {
        throw FormatFailure('Duplicate entity creation: ${e.entity}');
      }
      state = {
        'id': e.entity,
        'kind': e.type == 'user.created' ? 'user' : 'task',
        ...e.data,
        'order': '${e.clock.sortKey}:${e.writer}',
        // Raw captures need triage. Populated creations and derived recurring
        // occurrences have already been organized, even before their first edit.
        'inbox':
            (e.type == 'task.created' || e.type == 'task.createdWithText') &&
            e.data['tagOrigin'] == null &&
            (e.data['description'] as String? ?? '').trim().isEmpty &&
            (e.data['tags'] as List? ?? []).isEmpty &&
            (e.data['schedule'] as Map? ?? {}).values.every((v) => v == null),
        'schedule': TaskSchedule().toJson(),
        'tags': <String>[],
        ...e.data,
      };
      final initialTags = e.data['tags'] as List? ?? [];
      for (var i = 0; i < initialTags.length; i++) {
        final tag = initialTags[i] as String;
        final token = e.data['tagOrigin'] is String
            ? '${const Uuid().v5(e.data['tagOrigin'] as String, 'tag:$tag')}:1:0'
            : '${e.id}:$i';
        tagAdds[token] = tag;
      }
    }
  }
  if (state == null) return null; // dependencies may arrive later
  if (events.any((event) => event.type.startsWith('checklist.'))) {
    throw FormatFailure('Checklist operation references a non-item entity.');
  }
  if (state['kind'] != 'task' &&
      events.any((e) => e.type.startsWith('task.'))) {
    throw FormatFailure('Task event references a user entity.');
  }
  for (final e in events) {
    if (retracted.contains(e.id)) continue;
    if (e.type == 'task.edited' || e.type == 'task.textEdited') {
      state.addAll(
        Map<String, dynamic>.from(e.data)
          ..remove('tagChanges')
          ..remove('changes')
          ..remove('intent'),
      );
      state['inbox'] = false;
    }
    if (e.data.containsKey('tagChanges')) {
      state['inbox'] = false;
      final changes = e.data['tagChanges'] as Map;
      final added = changes['add'] as List;
      for (var i = 0; i < added.length; i++) {
        tagAdds['${e.id}:$i'] = added[i] as String;
      }
      tagRemoves.addAll((changes['remove'] as List).cast<String>());
    }
    if (isTaskCompletion(e.type)) completions.add(e.id);
    if (e.type == 'task.completionUndone') {
      undone.add(e.data['completion'] as String);
    }
  }
  state['deleted'] = events.any(
    (e) => e.type == 'task.deleted' && !retracted.contains(e.id),
  );
  state.remove('tagOrigin');
  state.remove(
    'text',
  ); // Native initialization metadata belongs to canonical context.
  state['tagRefs'] = Map.fromEntries(
    tagAdds.entries.where((e) => !tagRemoves.contains(e.key)),
  );
  state['tags'] = (state['tagRefs'] as Map).values.toSet().toList()..sort();
  final active = completions.difference(undone);
  state['completed'] = active.isNotEmpty;
  final activeEvents = events.where(
    (event) => isTaskCompletion(event.type) && active.contains(event.id),
  );
  state['completionOrder'] = activeEvents.isEmpty
      ? null
      : '${activeEvents.last.clock.sortKey}:${activeEvents.last.writer}:${activeEvents.last.sequence.toString().padLeft(20, '0')}';
  state.remove('completedAt');
  final instant = activeEvents.isEmpty
      ? null
      : activeEvents.last.data['completedInstant'];
  state['completedInstant'] = instant;
  state['completedMicros'] = instant == null
      ? null
      : decodeCompletionInstant(instant).microsecondsSinceEpoch;
  return state;
}

/// Retractions are idempotent, name earlier original operations, and are never
/// themselves Undo targets. Known reference validity is checked by ingestion.
Set<String> retractedOperationIds(Iterable<LogEvent> events) => events
    .where(
      (e) =>
          e.type == 'task.operationUndone' ||
          e.type == 'task.textEditUndone' ||
          e.type == 'task.recurringCompletionUndone',
    )
    .map(
      (e) =>
          (e.type == 'task.operationUndone' || e.type == 'task.textEditUndone'
                  ? e.data['operation']
                  : e.data['completion'])
              as String,
    )
    .toSet();

void validateTags(dynamic value) {
  if (value is! List ||
      value.length > 100 ||
      value.any((x) => x is! String || x.trim().isEmpty || x.length > 200)) {
    throw FormatFailure('Invalid tags.');
  }
  final reserved = RegExp(
    r'^#?(?:due-(?:min|max)-[0-9]+-days?|start-time-[0-9]{4})$',
  );
  if (value.any((tag) => reserved.hasMatch(tag as String))) {
    throw FormatFailure(
      'Reserved scheduling tag. Use task schedule fields; existing history was preserved and requires a compatible fresh import.',
    );
  }
}

/// Additive required creation meaning. Old task.created records remain unchanged.
/// Native seed/content agreement is checked by the text adapter before admission.
void validateTextSeedDescriptor(dynamic value) {
  if (value is! Map<String, dynamic> ||
      value.keys.toSet().difference({'codec', 'adapter', 'seeds'}).isNotEmpty ||
      value['codec'] != 'yrs-v1' ||
      value['adapter'] != 1 ||
      value['seeds'] is! Map<String, dynamic>) {
    throw FormatFailure('Unsupported native text seed descriptor.');
  }
  final seeds = value['seeds'] as Map<String, dynamic>;
  if (seeds.length != 2 ||
      !seeds.containsKey('title') ||
      !seeds.containsKey('description') ||
      seeds.values.any((seed) => !isEventHash(seed))) {
    throw FormatFailure('Invalid native text seed hashes.');
  }
}

/// Wire admission is separate from native codec and ownership validation.
/// Exact decoded bytes are retained; permissive base64 aliases are rejected.
void validateTextChanges(dynamic value, {bool empty = false}) {
  if (value is! Map<String, dynamic> ||
      (!empty && value.isEmpty) ||
      value.keys.any((key) => key != 'title' && key != 'description')) {
    throw FormatFailure('Invalid native text changes.');
  }
  for (final change in value.values) {
    if (change is! Map<String, dynamic> ||
        change.length != 4 ||
        !isEventHash(change['context']) ||
        !isCanonicalId(change['allocation']) ||
        change['actor'] is! int ||
        change['actor'] < 2 ||
        change['actor'] > 9007199254740991 ||
        change['update'] is! String) {
      throw FormatFailure('Invalid native text change descriptor.');
    }
    final encoded = change['update'] as String;
    // Limit before decoding, independently of the whole canonical event cap.
    if (encoded.isEmpty || encoded.length > 1398104) {
      throw FormatFailure('Oversized or empty native text update.');
    }
    try {
      final bytes = base64Decode(encoded);
      if (bytes.isEmpty ||
          bytes.length > 1024 * 1024 ||
          base64Encode(bytes) != encoded) {
        throw FormatFailure('Noncanonical native text update.');
      }
    } on FormatException {
      throw FormatFailure('Malformed native text update.');
    }
  }
}

void validateTextBaseline(Map<String, dynamic> data) {
  if (data['codec'] != 'yrs-v1' ||
      data['adapter'] != 1 ||
      data['frontiers'] is! Map<String, dynamic> ||
      !isEventHash(data['seedDigest'])) {
    throw FormatFailure('Unsupported text initialization descriptor.');
  }
  for (final entry in (data['frontiers'] as Map<String, dynamic>).entries) {
    final head = entry.value;
    if (!isCanonicalId(entry.key) ||
        head is! Map<String, dynamic> ||
        head.length != 2 ||
        head['seq'] is! int ||
        head['seq'] < 0 ||
        head['seq'] > 9007199254740991 ||
        !isEventHash(head['hash'])) {
      throw FormatFailure('Invalid text initialization frontier.');
    }
  }
}

/// The fields of a task schedule (TaskSchedule.toJson).
const scheduleFieldNames = {
  'startDate',
  'scheduledDate',
  'dueDate',
  'startTime',
  'scheduledTime',
  'dueTime',
  'timeZone',
  'recurrence',
  'dueMinDays',
  'dueMaxDays',
};

void validateSchedule(dynamic value) {
  try {
    final schedule = TaskSchedule.fromJson(value as Map<String, dynamic>);
    if (schedule.timeZone != null) timeZoneLocation(schedule.timeZone!);
  } catch (_) {
    throw FormatFailure('Invalid task schedule.');
  }
}

void validateTask(Map<String, dynamic> d, {bool successor = false}) {
  if (d['title'] is! String ||
      (d['title'] as String).trim().isEmpty ||
      (d['title'] as String).length > 500 ||
      d['description'] is! String ||
      (d['description'] as String).length > 10000 ||
      d['assignee'] is! String ||
      !isCanonicalId(d['assignee'])) {
    throw FormatFailure('Invalid task snapshot.');
  }
  if (d.containsKey('schedule')) validateSchedule(d['schedule']);
  if (d.containsKey('tags')) validateTags(d['tags']);
  if (successor &&
      d.keys.any(
        (k) => !{
          'id',
          'title',
          'description',
          'assignee',
          'schedule',
          'tags',
        }.contains(k),
      )) {
    throw FormatFailure('Unknown successor field.');
  }
}

void validateTagChanges(dynamic changes) {
  if (changes is! Map<String, dynamic> ||
      changes.keys.toSet().difference({'add', 'remove'}).isNotEmpty) {
    throw FormatFailure('Invalid tag changes.');
  }
  validateTags(changes['add']);
  if (changes['remove'] is! List ||
      (changes['remove'] as List).any(
        (x) => x is! String || !_validReference(x, tag: true),
      )) {
    throw FormatFailure('Invalid tag removal references.');
  }
}

// Keep a decoded record's retained hash consistent with its admitted payload.
dynamic _freezeJson(dynamic value) {
  if (value is Map<String, dynamic>) {
    return Map<String, dynamic>.unmodifiable(
      value.map((key, item) => MapEntry(key, _freezeJson(item))),
    );
  }
  if (value is List) return List<dynamic>.unmodifiable(value.map(_freezeJson));
  return value;
}

/// Admission for immutable observed-parent proof metadata, independent of native
/// state decoding and persistence. Native callers separately verify field hashes.
/// [lean] comes from the operation revision at admission (6: lean); callers
/// working on admitted operations may omit it, because admission already
/// pinned one non-empty spelling, which [isLeanCompletionProof] then reads.
void validateTextInheritance(Map<String, dynamic> data, {bool? lean}) {
  if (!_keys(data, {'codec', 'adapter', 'frontiers', 'fields'}) ||
      data['codec'] != 'yrs-v1' ||
      data['adapter'] is! int ||
      !const {1, 2}.contains(data['adapter']) ||
      data['frontiers'] is! Map<String, dynamic> ||
      (data['frontiers'] as Map).isEmpty ||
      data['fields'] is! Map<String, dynamic>) {
    throw FormatFailure('Invalid text inheritance descriptor.');
  }
  final isLean = lean ?? isLeanCompletionProof(data);
  validateProofFrontiers(data['frontiers'], lean: isLean);
  validateTextInheritanceFields(
    data['fields'],
    data['adapter'] as int,
    lean: isLean,
  );
}

/// Revision 6 completion proofs (ADR0039 "lean completion proofs"): each
/// frontier entry is the namespace's sequence only, and each field proof
/// holds only `historyHash`. Revisions 3 and 5 hold `{seq, hash}` entries
/// and `parentContext`, `seedHash`, `historyHash` per field.
bool isLeanCompletionProof(Map<dynamic, dynamic> proof) {
  final frontiers = proof['frontiers'];
  return frontiers is Map &&
      frontiers.isNotEmpty &&
      frontiers.values.first is int;
}

/// Whether a completion's proofs are lean (revision 6): it has a proof and
/// every proof it has is lean.
bool hasLeanCompletionProof(Map<String, dynamic> data) {
  final proofs = [
    data['inheritance'],
    data['checklist'],
  ].where((proof) => proof != null);
  return proofs.isNotEmpty &&
      proofs.every((proof) => proof is Map && isLeanCompletionProof(proof));
}

/// The sequence of a proof frontier entry (`{seq, hash}` or lean).
int proofFrontierSeq(Object? head) =>
    head is int ? head : (head as Map)['seq'] as int;

/// The stored hash of a proof frontier entry; null for a lean entry, whose
/// operation is the reader's own admitted one at that sequence.
String? proofFrontierHash(Object? head) =>
    head is Map ? head['hash'] as String? : null;

/// The lean (revision 6) form of a full completion proof (`inheritance` or a
/// checklist copy), or null when it has no lean form (adapter 1, a genesis
/// frontier entry).
Map<String, dynamic>? leanCompletionProof(Map<String, dynamic> proof) {
  if (proof['adapter'] != 2 || proof['frontiers'] is! Map) return null;
  final frontiers = <String, dynamic>{};
  for (final MapEntry(:key, :value) in (proof['frontiers'] as Map).entries) {
    final seq = proofFrontierSeq(value);
    if (seq < 1) return null;
    frontiers[key as String] = seq;
  }
  Map<String, dynamic> fields(Object? value) => {
    for (final MapEntry(:key, :value) in (value as Map).entries)
      key as String: {'historyHash': (value as Map)['historyHash']},
  };
  return {
    for (final MapEntry(:key, :value) in proof.entries)
      key: switch (key) {
        'frontiers' => frontiers,
        'fields' => fields(value),
        'items' => [
          for (final item in value as List)
            {
              ...(item as Map<String, dynamic>),
              'fields': fields(item['fields']),
            },
        ],
        _ => value,
      },
  };
}

/// The full proof a reader rebuilds from a lean one: each frontier entry
/// gets the hash of the operation at that sequence ([hashOf], by operation
/// id `namespace:seq`) and each field proof the context and seed hash of the
/// field it was copied from ([contextOf]: the parent for `fields`, the
/// source item for a checklist item). Writers compare this with the proof
/// they would otherwise store.
Map<String, dynamic> expandCompletionProof(
  Map<String, dynamic> lean, {
  required String parent,
  required String Function(String id) hashOf,
  required (String, String) Function(String entity, String field) contextOf,
}) {
  Map<String, dynamic> fields(Object? value, String entity) => {
    for (final MapEntry(:key, :value) in (value as Map).entries)
      key as String: () {
        final (context, seed) = contextOf(entity, key);
        return {
          'parentContext': context,
          'seedHash': seed,
          'historyHash': (value as Map)['historyHash'],
        };
      }(),
  };
  return {
    for (final MapEntry(:key, :value) in lean.entries)
      key: switch (key) {
        'frontiers' => {
          for (final MapEntry(:key, :value) in (value as Map).entries)
            key as String: {'seq': value, 'hash': hashOf('$key:$value')},
        },
        'fields' => fields(value, parent),
        'items' => [
          for (final item in value as List)
            {
              ...(item as Map<String, dynamic>),
              'fields': fields(item['fields'], item['source'] as String),
            },
        ],
        _ => value,
      },
  };
}

/// Admit a proof's frontier map: `{seq, hash}` entries, or lean sequences
/// (at least 1: a lean frontier names only namespaces with operations).
void validateProofFrontiers(Object? frontiers, {required bool lean}) {
  if (!lean) {
    // Reuse baseline frontier admission, including namespace and safe integers.
    validateTextBaseline({
      'codec': 'yrs-v1',
      'adapter': 1,
      'frontiers': frontiers,
      'seedDigest': '0' * 64,
    });
    return;
  }
  if (frontiers is! Map<String, dynamic>) {
    throw FormatFailure('Invalid text inheritance frontier.');
  }
  for (final entry in frontiers.entries) {
    final seq = entry.value;
    if (!isCanonicalId(entry.key) ||
        seq is! int ||
        seq < 1 ||
        seq > 9007199254740991) {
      throw FormatFailure('Invalid text inheritance frontier.');
    }
  }
}

/// Admit field proofs after the enclosing descriptor's shared frontiers.
void validateTextInheritanceFields(
  Object? fields,
  int adapter, {
  bool lean = false,
}) {
  if (!const {1, 2}.contains(adapter) ||
      lean && adapter != 2 ||
      fields is! Map<String, dynamic> ||
      !_keys(fields, {'title', 'description'})) {
    throw FormatFailure('Text inheritance requires both fields.');
  }
  for (final field in fields.values) {
    final proofHash = adapter == 1 ? 'stateHash' : 'historyHash';
    if (lean) {
      if (field is! Map<String, dynamic> ||
          !_keys(field, {'historyHash'}) ||
          !isEventHash(field['historyHash'])) {
        throw FormatFailure('Invalid inherited text field proof.');
      }
      continue;
    }
    if (field is! Map<String, dynamic> ||
        !_keys(field, {'parentContext', 'seedHash', proofHash}) ||
        !isEventHash(field['parentContext']) ||
        !isEventHash(field['seedHash']) ||
        !isEventHash(field[proofHash])) {
      throw FormatFailure('Invalid inherited text field proof.');
    }
  }
}

bool _keys(Map<String, dynamic> value, Set<String> expected) =>
    value.length == expected.length && value.keys.every(expected.contains);
