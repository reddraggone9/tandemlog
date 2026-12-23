import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../application/task_text_session.dart';
import '../application/text_save_command.dart';
import '../application/workspace_session.dart';
import '../domain/schedule.dart';
import '../food/inventory.dart';
import '../storage/local_profile_database.dart';
import '../storage/local_settings.dart';
import '../storage/log_folder.dart';
import '../storage/profile_lock.dart';
import '../text/native_text_engine.dart';
import 'agent_profile.dart';
import 'agent_workspace.dart';
import 'command.dart';
import '../media/media_record.dart'
    show mediaSettingId, mediaSettings, mediaSourceId;
import 'commands_media.dart' show mediaUndo, settingObservation;
import 'commands_read.dart';
import 'render.dart';
import 'overlay_folder.dart';
import 'registry.dart';
import 'text_undo.dart';
import '../storage/unified_record.dart' show UnifiedRecord;

const _ifRev = AgentArg(
  'if-rev',
  'string',
  'Current rev of the item (from list/show). Required for existing items.',
  required: true,
);
const _requestId = AgentArg(
  'request-id',
  'string',
  'UUID making a retried create idempotent; new IDs derive from it.',
);

/// IDs derived from `--request-id`, so a retried create is a no-op.
List<String>? requestIds(
  AgentCall call,
  int count, [
  String kind = 'container',
]) {
  final request = call.string('request-id');
  if (request == null) return null;
  if (!Uuid.isValidUUID(fromString: request)) {
    throw const AgentFailure(
      'validation',
      '--request-id must be a UUID.',
      details: {'field': 'request-id', 'error': 'invalid'},
    );
  }
  return [for (var i = 0; i < count; i++) const Uuid().v5(request, '$kind:$i')];
}

/// Own canonical action IDs (`writer:sequence`) appended since [before].
List<String> newActions(AgentCall call, int before) {
  final own =
      call.ws.session.history.snapshot.recordsByWriter[call.ws.writer] ??
      const [];
  return [
    for (final r in own)
      if (r.sequence > before) '${r.writer}:${r.sequence}',
  ];
}

int ownHead(AgentCall call) =>
    call
        .ws
        .session
        .history
        .snapshot
        .recordsByWriter[call.ws.writer]
        ?.lastOrNull
        ?.sequence ??
    0;

String _taskId(AgentCall call, String input) => resolveId(
  input,
  call.ws.session.tasks.rows
      .where((r) => r['kind'] == 'task')
      .map((r) => r['id'] as String),
  'task',
);

/// Fail fast on a stale or missing rev; the same check repeats inside the
/// store's serialized append so a peer arrival in between is also caught.
bool Function() taskGuard(AgentCall call, Map<String, String> expected) {
  for (final e in expected.entries) {
    final actual = taskRev(call, e.key);
    if (actual != e.value) {
      throw AgentFailure(
        'stale',
        'Task ${shortId(e.key)} changed (rev $actual, expected ${e.value}). Read it again.',
        details: {'id': e.key, 'rev': actual, 'expected': e.value},
      );
    }
  }
  return call.commitGuard(
    () => expected.entries.every((e) => taskRev(call, e.key) == e.value),
  );
}

/// Own records appended since [before].
List<UnifiedRecord> newRecords(AgentCall call, int before) => [
  for (final r
      in call.ws.session.history.snapshot.recordsByWriter[call.ws.writer] ??
          const <UnifiedRecord>[])
    if (r.sequence > before) r,
];

/// Task entities and Food targets (containers, products, purchases) whose
/// current revisions an Undo of [record] must name.
({Set<String> tasks, Set<String> food}) undoScope(UnifiedRecord record) {
  final tasks = <String>{}, food = <String>{};
  for (final e in record.effects) {
    if (e.task != null) tasks.add(e.task!.entity);
    final f = e.food;
    if (f != null) {
      food.addAll(f.operation.targets);
      if (f.operation.into != null) food.add(f.operation.into!);
    }
  }
  return (tasks: tasks, food: food);
}

const _creations = {
  'task.created',
  'task.createdWithText',
  'user.created',
  'checklist.itemCreated',
};
const _undoTypes = {
  'task.operationUndone',
  'task.textEditUndone',
  'task.recurringCompletionUndone',
};

/// Why an Undo of [record] is refused whole, or null if it can be undone.
String? undoRefusal(UnifiedRecord record) {
  final task = [
    for (final e in record.effects)
      if (e.task != null) e.task!,
  ];
  final food = [
    for (final e in record.effects)
      if (e.food != null) e.food!,
  ];
  if (task.any((e) => _undoTypes.contains(e.type)) ||
      food.any((r) => r.operation.action == FoodAction.undo)) {
    return 'This action is itself an Undo and is not undone again; redo the change instead. Nothing was changed.';
  }
  if (task.isNotEmpty && food.isNotEmpty) {
    return 'Mixed Task and Food actions cannot be undone as one unit yet. Nothing was changed.';
  }
  if (task.any((e) => _creations.contains(e.type))) {
    return 'Creating an item is not undone; delete it instead. Nothing was changed.';
  }
  if (task.any((e) => e.type == 'task.textEdited') && task.length != 1) {
    return 'This action mixes text with other operations. Nothing was changed.';
  }
  return null;
}

String _revText(String? rev) => rev ?? 'none';

/// Current rev of a Task entity or Food target named by an action.
String? currentRev(AgentCall call, String id, {required bool task}) =>
    task ? taskRev(call, id) : foodTargetRev(foodState(call), id);

/// Write output: action IDs, every affected item with its new rev, and the
/// complete Undo command (with current revs) when the action can be undone.
AgentResult writeResult(
  AgentCall call,
  int before,
  String summary,
  List<String> taskIds, {
  List<String> containerIds = const [],
  Map<String, Object?> extra = const {},
  int exitCode = 0,
}) {
  final actions = newActions(call, before);
  final records = newRecords(call, before);
  final state = foodState(call);
  final affected = <Map<String, Object?>>[];
  final seen = <String>{};
  void addTask(String id) {
    if (seen.add(id)) affected.add({'id': id, 'rev': taskRev(call, id)});
  }

  void addFood(String id) {
    final rev = foodTargetRev(state, id);
    if (rev != null && seen.add(id)) affected.add({'id': id, 'rev': rev});
  }

  taskIds.forEach(addTask);
  containerIds.forEach(addFood);
  for (final r in records) {
    final scope = undoScope(r);
    scope.tasks.forEach(addTask);
    scope.food.forEach(addFood);
  }
  String? undo;
  if (records.length == 1 && undoRefusal(records.single) == null) {
    final scope = undoScope(records.single);
    undo = [
      'tandemlog-cli undo ${actions.single}',
      for (final id in scope.tasks) '--rev=$id=${_revText(taskRev(call, id))}',
      for (final id in scope.food)
        '--rev=$id=${_revText(foodTargetRev(state, id))}',
    ].join(' ');
  }
  return AgentResult(
    {'actions': actions, 'affected': affected, 'undo': ?undo, ...extra},
    [
      summary,
      for (final a in affected) '${shortId(a['id'] as String)} rev ${a['rev']}',
      if (undo != null) 'undo: $undo',
    ].join('\n'),
    exitCode: exitCode,
  );
}

/// Every schedule field a person can set in the app's task editor, as CLI
/// arguments (argument → `TaskSchedule` key). `tasks edit` declares them all;
/// a new schedule field added here reaches the agent with it.
const scheduleArgs = <(AgentArg, String)>[
  (
    AgentArg('start', 'string', 'Start date YYYY-MM-DD, or "none".'),
    'startDate',
  ),
  (
    AgentArg('start-time', 'string', 'Start time HH:MM, or "none".'),
    'startTime',
  ),
  (AgentArg('due', 'string', 'Due date YYYY-MM-DD, or "none".'), 'dueDate'),
  (AgentArg('due-time', 'string', 'Due time HH:MM, or "none".'), 'dueTime'),
  (
    AgentArg('occurrence', 'string', 'This occurrence date, or "none".'),
    'scheduledDate',
  ),
  (
    AgentArg('occurrence-time', 'string', 'This occurrence time, or "none".'),
    'scheduledTime',
  ),
  (
    AgentArg('zone', 'string', 'IANA zone for times, or "none" (floating).'),
    'timeZone',
  ),
  (
    AgentArg(
      'repeat',
      'string',
      'Repeat rule, or "none". $supportedRecurrenceGrammar',
    ),
    'recurrence',
  ),
  (
    AgentArg(
      'due-min-days',
      'string',
      'Sort-date bound: minimum days (whole number 0–365000), or "none".',
    ),
    'dueMinDays',
  ),
  (
    AgentArg(
      'due-max-days',
      'string',
      'Sort-date bound: maximum days (whole number 0–365000), or "none".',
    ),
    'dueMaxDays',
  ),
];

/// The schedule fields given on the command line, as `TaskSchedule` JSON
/// values (null clears); absent arguments are left out.
Map<String, dynamic> scheduleArgValues(AgentCall call) => {
  for (final (arg, key) in scheduleArgs)
    if (call.string(arg.name) case final v?)
      key: v == 'none'
          ? null
          : (key == 'dueMinDays' || key == 'dueMaxDays')
          ? int.tryParse(v.trim()) ??
                (throw AgentFailure(
                  'validation',
                  'Sort-date bounds must be whole numbers of days, or "none".',
                  details: {'field': arg.name, 'error': 'invalid'},
                ))
          : v,
};

List<AgentCommand> writeCommands() => [
  AgentCommand(
    'people add',
    'Add a person (as in the app\'s "Who is using Tandemlog?").',
    CommandKind.write,
    const [
      AgentArg('name', 'string', 'Name.', required: true, positional: true),
      _requestId,
    ],
    (call) async {
      final name = call.require('name').trim();
      if (name.isEmpty) {
        throw const AgentFailure(
          'validation',
          'Enter a name.',
          details: {'field': 'name', 'error': 'empty'},
        );
      }
      final request = call.string('request-id');
      final id = request == null
          ? const Uuid().v4()
          : const Uuid().v5(request, 'person');
      final store = call.ws.session.tasks;
      final before = ownHead(call);
      if (!store.hasEntity(id)) {
        await store.command(id, 'user.created', {'name': name});
      }
      return writeResult(
        call,
        before,
        'Added $name (${shortId(id)}).',
        const [],
        extra: {'id': id},
      );
    },
  ),
  AgentCommand(
    'tasks add',
    'Capture one task per title for an assignee.',
    CommandKind.write,
    const [
      AgentArg(
        'title',
        'string',
        'Task title (repeat for several tasks).',
        required: true,
        positional: true,
        repeated: true,
      ),
      AgentArg(
        'for',
        'string',
        'Assignee name or ID (default: profile person).',
      ),
      _requestId,
    ],
    (call) async {
      final person = call.string('for') ?? call.ws.settings.user;
      if (person == null) {
        throw const AgentFailure(
          'validation',
          'Choose an assignee with --for.',
          details: {'field': 'for', 'error': 'required'},
        );
      }
      final assignee = resolvePerson(call, person);
      final titles = call.strings('title').map((t) => t.trim()).toList();
      if (titles.any((t) => t.isEmpty)) {
        throw const AgentFailure(
          'validation',
          'A task title cannot be empty.',
          details: {'field': 'title', 'error': 'empty'},
        );
      }
      final request = call.string('request-id');
      if (request != null && !Uuid.isValidUUID(fromString: request)) {
        throw const AgentFailure(
          'validation',
          '--request-id must be a UUID.',
          details: {'field': 'request-id', 'error': 'invalid'},
        );
      }
      final ids = [
        for (var i = 0; i < titles.length; i++)
          request == null
              ? const Uuid().v4()
              : const Uuid().v5(request, 'task:$i'),
      ];
      final before = ownHead(call);
      final result = await call.ws.session.tasks.createTasks({
        for (var i = 0; i < titles.length; i++) ids[i]: titles[i],
      }, assignee);
      if (result.error != null && result.committedIds.isEmpty) {
        throw result.error!;
      }
      // A partial capture is reported with its actions and fails the call.
      final failure = result.succeeded
          ? null
          : AgentWorkspace.translate(result.error ?? 'Not all tasks added.');
      final error = failure is AgentFailure
          ? failure
          : AgentFailure('internal', '$failure');
      final added = result.committedIds.length;
      return writeResult(
        call,
        before,
        failure == null
            ? 'Added $added task${added == 1 ? '' : 's'}.'
            : 'Added $added of ${ids.length}; ${result.remainingIds.length} not added: ${error.message}',
        failure == null ? ids : result.committedIds,
        extra: {
          if (failure != null) ...{
            'remaining': result.remainingIds,
            'partial': true,
            'error': error.toJson(),
          },
        },
        exitCode: failure == null ? 0 : error.exitCode,
      );
    },
  ),
  AgentCommand(
    'tasks complete',
    'Complete a task (a repeating task advances once).',
    CommandKind.write,
    const [
      AgentArg(
        'id',
        'string',
        'Task ID or prefix.',
        required: true,
        positional: true,
      ),
      _ifRev,
    ],
    (call) async {
      final id = _taskId(call, call.require('id'));
      final guard = taskGuard(call, {id: call.require('if-rev')});
      final before = ownHead(call);
      await call.ws.session.tasks.complete(
        id,
        observeCompletionTime: () => viewTime(call, call.options.timeZone!),
        requireIncomplete: true,
        expectedChecklistSnapshot: jsonEncode(
          taskRow(call, id)?['checklist'] ?? [],
        ),
        canCommit: guard,
      );
      return writeResult(call, before, 'Completed ${shortId(id)}.', [id]);
    },
  ),
  AgentCommand(
    'tasks reopen',
    'Reopen a completed task.',
    CommandKind.write,
    const [
      AgentArg(
        'id',
        'string',
        'Task ID or prefix.',
        required: true,
        positional: true,
      ),
      _ifRev,
    ],
    (call) async {
      final id = _taskId(call, call.require('id'));
      final guard = taskGuard(call, {id: call.require('if-rev')});
      final store = call.ws.session.tasks;
      final active = store.activeCompletionIds(id);
      if (active.isEmpty) {
        throw const AgentFailure('validation', 'This task is not completed.');
      }
      final before = ownHead(call);
      await store.reopen(id, active, canCommit: guard);
      return writeResult(call, before, 'Reopened ${shortId(id)}.', [id]);
    },
  ),
  AgentCommand(
    'tasks delete',
    'Delete a task (recoverable with undo).',
    CommandKind.write,
    const [
      AgentArg(
        'id',
        'string',
        'Task ID or prefix.',
        required: true,
        positional: true,
      ),
      _ifRev,
    ],
    (call) async {
      final id = _taskId(call, call.require('id'));
      final guard = taskGuard(call, {id: call.require('if-rev')});
      final before = ownHead(call);
      await call.ws.session.tasks.deleteTask(
        id,
        expectedTaskSnapshot: null,
        canCommit: guard,
      );
      return writeResult(call, before, 'Deleted ${shortId(id)}.', [id]);
    },
    destructive: true,
  ),
  AgentCommand(
    'tasks edit',
    'Edit title, notes, schedule (with sort-date bounds), assignee or tags of one task.',
    CommandKind.write,
    [
      const AgentArg(
        'id',
        'string',
        'Task ID or prefix.',
        required: true,
        positional: true,
      ),
      _ifRev,
      const AgentArg('title', 'string', 'New title.'),
      const AgentArg('notes', 'string', 'New notes (replaces them).'),
      for (final (arg, _) in scheduleArgs) arg,
      const AgentArg('for', 'string', 'New assignee name or ID.'),
      const AgentArg('tag', 'string', 'Add a tag.', repeated: true),
      const AgentArg('untag', 'string', 'Remove a tag.', repeated: true),
    ],
    (call) async {
      final store = call.ws.session.tasks;
      final id = _taskId(call, call.require('id'));
      final guard = taskGuard(call, {id: call.require('if-rev')});
      final row = taskRow(call, id)!;
      final given = scheduleArgValues(call);
      final schedule = {
        ...Map<String, dynamic>.from(row['schedule'] as Map),
        ...given,
      };
      final scheduleChanged = given.isNotEmpty;
      final fields = <String, dynamic>{};
      if (scheduleChanged) {
        try {
          store.timeZonePolicy.assertScheduleAllowed(schedule);
          fields['schedule'] = TaskSchedule.fromJson(schedule).toJson();
        } on ScheduleValidationException catch (e) {
          throw AgentFailure(
            'validation',
            e.message,
            details: [
              for (final f in e.fields) {'field': f, 'error': e.message},
            ],
          );
        }
      }
      if (call.string('for') != null) {
        final assignee = resolvePerson(call, call.string('for')!);
        if (assignee != row['assignee']) fields['assignee'] = assignee;
      }
      final current = (row['tags'] as List? ?? const []).cast<String>();
      final tags = {...current, ...call.strings('tag')}
        ..removeAll(call.strings('untag'));
      final title = call.string('title')?.trim();
      if (title != null && title.isEmpty) {
        throw const AgentFailure(
          'validation',
          'A task title cannot be empty.',
          details: {'field': 'title', 'error': 'empty'},
        );
      }
      final textChanges = {
        if (title != null && title != row['title']) 'title': title,
        if (call.string('notes') != null &&
            call.string('notes') != row['description'])
          'description': call.string('notes')!,
      };
      final observedTagRefs = Map<String, String>.from(
        row['tagRefs'] as Map? ?? {},
      );
      final before = ownHead(call);
      if (textChanges.isEmpty) {
        if (fields.isEmpty &&
            tags.length == current.length &&
            tags.containsAll(current)) {
          return writeResult(call, before, 'No changes.', [id]);
        }
        await store.edit(
          id,
          fields,
          tags: tags.toList(),
          observedTagRefs: observedTagRefs,
          canCommit: guard,
        );
      } else {
        final capture = await store.captureTaskText(id);
        final session = TaskTextSession(capture);
        try {
          for (final e in textChanges.entries) {
            session.replace(e.key, e.value);
          }
          final saved = await TextSaveCommand(store, session).save(
            fields: fields,
            tags: tags.toList(),
            observedTagRefs: observedTagRefs,
            canCommit: guard,
          );
          if (saved.status == TextSaveStatus.unchanged) {
            return writeResult(call, before, 'No changes.', [id]);
          }
        } finally {
          session.cancel();
        }
      }
      return writeResult(call, before, 'Saved ${shortId(id)}.', [id]);
    },
  ),
  AgentCommand(
    'food add',
    'Add containers of one item (expiry required unless --inbox).',
    CommandKind.write,
    const [
      AgentArg('name', 'string', 'Item name.', required: true),
      AgentArg('brand', 'string', 'Brand.'),
      AgentArg('size', 'string', 'Size, e.g. "1 gal".'),
      AgentArg('expiry', 'string', 'Expiry date YYYY-MM-DD.'),
      AgentArg('inbox', 'boolean', 'Add to Inbox without an expiry.'),
      AgentArg('location', 'string', 'Location.'),
      AgentArg('count', 'integer', 'Number of containers (default 1).'),
      AgentArg(
        'tag',
        'string',
        'Tag to add to the food; levels separated by ">".',
        repeated: true,
      ),
      _requestId,
    ],
    (call) async {
      final count = call.integer('count') ?? 1;
      if (count < 1 || count > 100) {
        throw const AgentFailure(
          'validation',
          'Count must be 1–100.',
          details: {'field': 'count', 'error': 'range'},
        );
      }
      final expiry = call.string('expiry');
      if (expiry == null && !call.flag('inbox')) {
        throw const AgentFailure(
          'validation',
          'Enter an expiry date or use --inbox.',
          details: {'field': 'expiry', 'error': 'required'},
        );
      }
      final store = call.ws.session.food;
      final known = {for (final c in store.state.containers) c.id};
      final before = ownHead(call);
      await store.add(
        FoodDetails(
          name: call.require('name').trim(),
          brand: call.string('brand')?.trim() ?? '',
          size: call.string('size')?.trim() ?? '',
          expiry: expiry,
          location: call.string('location')?.trim() ?? '',
        ),
        count,
        ids: requestIds(call, count),
        addTags: [
          for (final text in call.strings('tag')) newFoodTag(call, text),
        ],
      );
      final added = [
        for (final c in store.state.containers)
          if (!known.contains(c.id)) c.id,
      ];
      return writeResult(
        call,
        before,
        'Added $count ${call.require('name')}.',
        const [],
        containerIds: added,
      );
    },
  ),
  AgentCommand(
    'food remove',
    'Remove containers (recoverable with restore or undo).',
    CommandKind.write,
    const [
      AgentArg(
        'id',
        'string',
        'Container ID or prefix.',
        required: true,
        positional: true,
        repeated: true,
      ),
      AgentArg(
        'if-rev',
        'string',
        'Rev of each container, in the same order.',
        required: true,
        repeated: true,
      ),
    ],
    (call) async {
      final ids = [
        for (final i in call.strings('id')) foodContainer(call, i).id,
      ];
      final guard = foodGuard(call, ids, call.strings('if-rev'));
      final before = ownHead(call);
      await call.ws.session.food.remove(ids, canCommit: guard);
      return writeResult(
        call,
        before,
        'Removed ${ids.length}.',
        const [],
        containerIds: ids,
      );
    },
    requiresPlan: true,
    planWhen: (args) => (args['id'] as List).length > 1,
    destructive: true,
  ),
  AgentCommand(
    'food restore',
    'Restore removed containers.',
    CommandKind.write,
    const [
      AgentArg(
        'id',
        'string',
        'Container ID or prefix.',
        required: true,
        positional: true,
        repeated: true,
      ),
      AgentArg(
        'if-rev',
        'string',
        'Rev of each container, in the same order.',
        required: true,
        repeated: true,
      ),
    ],
    (call) async {
      final containers = [
        for (final i in call.strings('id')) foodContainer(call, i),
      ];
      final guard = foodGuard(call, [
        for (final c in containers) c.id,
      ], call.strings('if-rev'));
      final before = ownHead(call);
      await call.ws.session.food.restore(containers, canCommit: guard);
      return writeResult(
        call,
        before,
        'Restored ${containers.length}.',
        const [],
        containerIds: [for (final c in containers) c.id],
      );
    },
    requiresPlan: true,
    planWhen: (args) => (args['id'] as List).length > 1,
  ),
  AgentCommand(
    'undo',
    'Undo one whole earlier action by this agent.',
    CommandKind.write,
    const [
      AgentArg(
        'action',
        'string',
        'Action ID from a write result (writer:sequence).',
        required: true,
        positional: true,
      ),
      AgentArg(
        'rev',
        'string',
        'Current revision of each item the action changed, as id=rev.',
        repeated: true,
      ),
    ],
    (call) => undoAction(call),
    // Undoing an add or import removes what it added.
    destructive: true,
  ),
];

/// Check container revs now and again inside the store's append.
bool Function() foodGuard(AgentCall call, List<String> ids, List<String> revs) {
  if (ids.length != revs.length) {
    throw const AgentFailure(
      'validation',
      'Give one --if-rev per container, in order.',
      details: {'field': 'if-rev', 'error': 'count'},
    );
  }
  String? actual(String id) {
    for (final c in foodState(call).containers) {
      if (c.id == id) return foodRev(c);
    }
    return null;
  }

  for (var i = 0; i < ids.length; i++) {
    final rev = actual(ids[i]);
    if (rev != revs[i]) {
      throw AgentFailure(
        'stale',
        'Container ${shortId(ids[i])} changed (rev $rev, expected ${revs[i]}). Read it again.',
        details: {'id': ids[i], 'rev': rev, 'expected': revs[i]},
      );
    }
  }
  return call.commitGuard(() {
    for (var i = 0; i < ids.length; i++) {
      if (actual(ids[i]) != revs[i]) return false;
    }
    return true;
  });
}

/// Whole-action Undo of this installation's own action, across processes.
/// Text contributions are retracted selectively (text_undo.dart); anything
/// that cannot be undone refuses the whole action (`undo_unavailable`).
Future<AgentResult> undoAction(AgentCall call) async {
  final input = call.require('action');
  final parts = input.split(':');
  final seq = parts.length == 2 ? int.tryParse(parts[1]) : null;
  if (seq == null || parts[0].isEmpty) {
    throw const AgentFailure(
      'validation',
      'Use the action ID from a write result (writer:sequence).',
      details: {'field': 'action', 'error': 'invalid'},
    );
  }
  final snapshot = call.ws.session.history.snapshot;
  final writer = call.ws.writer;
  if (!writer.startsWith(parts[0].toLowerCase())) {
    throw const AgentFailure(
      'validation',
      'An agent can undo only its own actions.',
      details: {'field': 'action', 'error': 'not_own'},
    );
  }
  final record = (snapshot.recordsByWriter[writer] ?? const [])
      .where((r) => r.sequence == seq)
      .firstOrNull;
  if (record == null) throw AgentFailure('not_found', 'No action $input.');
  if (record.effects.any((e) => e.media != null)) return mediaUndo(call);
  final refusal = undoRefusal(record);
  if (refusal != null) throw AgentFailure('undo_unavailable', refusal);
  final taskOps = [
    for (final e in record.effects)
      if (e.task != null) e.task!,
  ];
  final foodOps = [
    for (final e in record.effects)
      if (e.food != null) e.food!,
  ];
  final before = ownHead(call);
  final scope = undoScope(record);
  final guard = _undoGuard(call, scope.tasks, scope.food);
  final text = taskOps.where((e) => e.type == 'task.textEdited').toList();
  if (text.isNotEmpty) {
    final target = text.single;
    if (_undone(snapshot, target.id)) {
      return writeResult(
        call,
        before,
        'Already undone.',
        scope.tasks.toList(),
        extra: {'alreadyUndone': true},
      );
    }
    final changes = await AgentTextUndo(
      call.ws.session.tasks,
      call.ws.textEngine,
      writer,
    ).prepare(target);
    await call.ws.session.tasks.command(target.entity, 'task.textEditUndone', {
      'operation': target.id,
      'changes': changes,
    }, canCommit: guard);
  } else if (taskOps.isNotEmpty) {
    final result = await call.ws.session.tasks.undoOperations([
      for (final e in taskOps) e.id,
    ], canCommit: guard);
    if (result.error != null) throw result.error!;
  } else {
    await call.ws.session.food.undoOperations(foodOps, canCommit: guard);
  }
  if (newActions(call, before).isEmpty) {
    return writeResult(
      call,
      before,
      'Already undone.',
      scope.tasks.toList(),
      containerIds: scope.food.toList(),
      extra: {'alreadyUndone': true},
    );
  }
  return writeResult(
    call,
    before,
    'Undid $input.',
    scope.tasks.where((id) => taskRow(call, id) != null).toList(),
    containerIds: scope.food.toList(),
  );
}

bool _undone(dynamic snapshot, String operation) {
  for (final r in snapshot.records) {
    for (final e in r.effects) {
      final t = e.task;
      if (t != null &&
          (t.type == 'task.textEditUndone' ||
              t.type == 'task.operationUndone') &&
          t.data['operation'] == operation) {
        return true;
      }
    }
  }
  return false;
}

/// Undo names the current revision of everything the action changed, so it
/// never silently reverts over a change the agent has not seen. A target that
/// no longer exists (for example a retracted purchase) has rev `none`.
bool Function() _undoGuard(
  AgentCall call,
  Set<String> tasks,
  Set<String> food,
) {
  final given = <String, String>{};
  for (final pair in call.strings('rev')) {
    final eq = pair.lastIndexOf('=');
    if (eq < 1) {
      throw AgentFailure(
        'validation',
        'Write each revision as id=rev ("$pair").',
        details: {'field': 'rev', 'error': 'format'},
      );
    }
    given[resolveId(pair.substring(0, eq), {...tasks, ...food}, 'item')] = pair
        .substring(eq + 1);
  }
  String current(String id) =>
      _revText(currentRev(call, id, task: tasks.contains(id)));

  final missing = [
    for (final id in {...tasks, ...food})
      if (!given.containsKey(id)) id,
  ];
  if (missing.isNotEmpty) {
    throw AgentFailure(
      'validation',
      'Undo needs --rev for ${missing.map(shortId).join(', ')}.',
      details: {
        'field': 'rev',
        'error': 'missing',
        'revs': {for (final id in missing) id: current(id)},
      },
    );
  }
  for (final e in given.entries) {
    final now = current(e.key);
    if (now != e.value) {
      throw AgentFailure(
        'stale',
        'Item ${shortId(e.key)} changed (rev $now, expected ${e.value}). Read it again.',
        details: {'id': e.key, 'rev': now, 'expected': e.value},
      );
    }
  }
  return call.commitGuard(
    () => given.entries.every((e) => current(e.key) == e.value),
  );
}

/// Dry run: perform the command on the real profile opened in scratch mode
/// (every profile change is rolled back at close) and a copy-on-write view of
/// the workspace, report the resulting typed effects and a planHash, discard.
/// `inputHash` identifies the observed state the plan was computed from; a
/// planned commit appends only while the workspace still has that state.
/// The identity lock is held throughout ([held] if the caller has it).
///
/// [isolated] runs the plan (its own full open, the command and both
/// observations) on a worker isolate, so a planned commit's real workspace
/// open, started by [afterRelease] on this isolate, proceeds in parallel
/// instead of after it. Two opens cannot share the profile's exclusive lease,
/// so the worker plans on a private in-memory snapshot of the profile and
/// [afterRelease] runs once the snapshot has released the file.
Future<AgentResult> dryRunWrite(
  AgentCommand command,
  Map<String, Object?> args,
  AgentOptions options,
  AgentProfile profile, {
  ProfileLock? held,
  void Function()? afterRelease,
  bool isolated = false,
}) async {
  await profile.requireAgentProfile();
  final lock = held ?? await profile.lock(options.wait);
  // The identity's own scratch folder: taking the lock swept any stale one,
  // so a killed dry run's copies last only until the next call.
  final scratch = profile.scratch;
  try {
    await scratch.create();
    // Copy-on-write: only files the command writes are copied. The profile
    // keeps the real workspace location, so its warm cache applies.
    final shadow = Directory('${scratch.path}/workspace');
    await shadow.create();
    final plan = isolated
        ? await _planOffThread(
            command.name,
            args,
            options,
            profile.root,
            shadow.path,
            agentTextEngine,
            afterRelease,
          )
        : await _plan(command, args, options, profile, shadow.path, lock);
    return AgentResult(plan.data, plan.text);
  } finally {
    // Remove it while still holding the lock, so it never meets another call.
    try {
      if (await scratch.exists()) await scratch.delete(recursive: true);
    } finally {
      if (held == null) await lock.close();
    }
  }
}

/// Plan on a worker isolate; [afterRelease] runs here once the worker's
/// snapshot has released the profile file (or its open failed). A worker
/// that never signals leaves [afterRelease] unrun.
Future<({Map<String, Object?> data, String text})> _planOffThread(
  String name,
  Map<String, Object?> args,
  AgentOptions options,
  String root,
  String shadow,
  NativeTextEngine Function() engine,
  void Function()? afterRelease,
) async {
  final released = ReceivePort();
  released.first.then((_) => afterRelease?.call(), onError: (_) {}).ignore();
  try {
    return await _runPlanWorker(
      name,
      args,
      options,
      root,
      shadow,
      engine,
      released.sendPort,
    );
  } finally {
    released.close();
  }
}

// Separate lexical scope: the worker receives only plain values (no lock,
// open file, database, callback or pending Future). Its globals start fresh,
// so the text engine factory is handed over; registry commands are looked up
// there. Failures are translated to their stable kinds inside the worker, so
// even a storage error that could not cross the isolate boundary keeps its
// kind.
Future<({Map<String, Object?> data, String text})> _runPlanWorker(
  String name,
  Map<String, Object?> args,
  AgentOptions options,
  String root,
  String shadow,
  NativeTextEngine Function() engine,
  SendPort released,
) => Isolate.run(() async {
  agentTextEngine = engine;
  try {
    return await _plan(
      registry.singleWhere((c) => c.name == name),
      args,
      options,
      AgentProfile(root),
      shadow,
      null,
      released: () => released.send(null),
    );
  } catch (e) {
    throw AgentWorkspace.translate(e);
  } finally {
    released.send(null);
  }
}, debugName: 'tandemlog-cli-plan');

/// [lock] is the identity lock held on this isolate; without it ([released]
/// given, on the worker) the plan opens an in-memory snapshot and calls
/// [released] once the profile file is free.
Future<({Map<String, Object?> data, String text})> _plan(
  AgentCommand command,
  Map<String, Object?> args,
  AgentOptions options,
  AgentProfile profile,
  String shadow,
  ProfileLock? lock, {
  void Function()? released,
}) async {
  final before = await AgentWorkspace.open(
    profile,
    readOnly: false,
    wait: options.wait,
    held: lock,
    folderFor: (location) => OverlayLogFolder(shadow, location),
    disposable: true,
    afterSnapshot: released,
  );
  final _Observed beforeState;
  AgentResult result;
  _Observed afterState;
  try {
    beforeState = _observe(AgentCall(args, before, options));
    result = await command.run(
      AgentCall(
        {...args}
          ..remove('dry-run')
          ..remove('expect-plan'),
        before,
        options,
        dryRun: true,
      ),
    );
    afterState = _observe(AgentCall(args, before, options));
  } finally {
    await before.close();
  }
  final effects = [
    ..._diff(beforeState.entities, afterState.entities),
    ..._orderEffects(beforeState.order, afterState.order),
  ]..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
  final planHash = revOf({
    'command': command.name,
    if (options.purchasePlanBytes != null)
      'inputDigest': sha256.convert(options.purchasePlanBytes!).toString(),
    'args': {...args}
      ..remove('dry-run')
      ..remove('expect-plan'),
    'effects': _stable(effects),
  });
  final outcome = {
    for (final e in result.data.entries)
      if (!const {'actions', 'affected', 'undo'}.contains(e.key))
        e.key: e.value,
  };
  return (
    data: <String, Object?>{
      ...outcome,
      'dryRun': true,
      'planHash': planHash,
      'effects': effects,
      'inputHash': beforeState.hash,
    },
    text: [
      'Dry run: ${command.name} (nothing written)',
      for (final e in effects)
        '${shortId(e['id'] as String)} ${e['change']}${e['fields'] == null ? '' : ' ${jsonEncode(e['fields'])}'}',
      'planHash: $planHash',
      if (result.data['affected'] == null) result.text,
    ].join('\n'),
  );
}

/// Order is reported separately as moves (see [_orderEffects]); the other
/// keys are device-local or derived.
const _volatile = {'order', 'completionOrder', 'completedMicros', 'tagRefs'};

/// Observation times differ between a dry run and its commit; the plan binds
/// targets and field changes, not the clock reading.
const _clockFields = {
  'completedInstant',
  'createdAt',
  'deletedAt',
  'deletedOrder',
};

Object? _stable(Object? value) => switch (value) {
  Map m => {
    for (final e in m.entries)
      if (!_clockFields.contains(e.key)) e.key: _stable(e.value),
  },
  List l => [for (final x in l) _stable(x)],
  _ => value,
};

/// What a plan can change: task and checklist rows, the visible task order,
/// Food containers, products (including merges) and purchases. Each entity is
/// held as its JSON encoding, made once: the hash and the diff compare those.
class _Observed {
  _Observed(this.entities, this.order, this.history);
  final Map<String, String> entities;
  final List<String> order;
  final Object history;

  /// One line per entity (JSON-encoded ID, then its encoding; neither holds
  /// a raw newline), then the order and history: an injective framing.
  String get hash {
    final digest = _DigestSink();
    final input = sha256.startChunkedConversion(digest);
    for (final e in entities.entries) {
      input.add(utf8.encode('${jsonEncode(e.key)}\n${e.value}\n'));
    }
    input.add(utf8.encode(jsonEncode([order, history])));
    input.close();
    return digest.value.toString();
  }
}

class _DigestSink implements Sink<Digest> {
  late Digest value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}

_Observed _observe(AgentCall call) {
  final rows = call.ws.session.tasks.rows;
  final state = call.ws.session.food.state;
  final catalog = state.catalog;
  final history = call.ws.session.history;
  final media = call.ws.session.media.state;
  final writers = history.snapshot.recordsByWriter.keys.toList()..sort();
  return _Observed(
    {
      for (final r in rows)
        r['id'] as String: jsonEncode({
          for (final e in r.entries)
            if (!_volatile.contains(e.key)) e.key: e.value,
        }),
      for (final c in state.containers) c.id: jsonEncode(c.toJson()),
      for (final id in catalog.aliases.keys)
        id: jsonEncode({'kind': 'product', 'mergedInto': catalog.resolve(id)}),
      for (final p in state.products.values)
        p.id: jsonEncode({
          'kind': 'product',
          'name': p.name,
          'brand': p.brand,
          'size': p.size,
          'links': p.links,
          'minimum': p.minimum,
        }),
      for (final x in catalog.purchases.values)
        x.id: jsonEncode({
          'kind': 'purchase',
          ...x.toJson(),
          'voided': x.voided,
        }),
      for (final e in media.entries.values)
        e.id: jsonEncode({'kind': 'media.entry', ...e.toJson()}),
      for (final l in media.lists)
        l.id: jsonEncode({'kind': 'media.list', ...l.toJson()}),
      for (final s in media.slots)
        s.id: jsonEncode({'kind': 'media.slot', ...s.toJson()}),
      for (final r in media.runs)
        r.id: jsonEncode({'kind': 'media.run', ...r.toJson()}),
      for (final q in media.queues.values)
        q.id: jsonEncode({
          'kind': 'media.queue',
          'people': q.people,
          'queue': q.queue,
          'rows': [
            for (final r in q.rows) [r.target, r.kind, r.position, r.saved],
          ],
        }),
      for (final s in media.sources.values)
        mediaSourceId(s.key): jsonEncode({
          'kind': 'media.source',
          ...s.toJson(),
        }),
      // Settings are observed without their values.
      for (final n in mediaSettings)
        mediaSettingId(n): jsonEncode(settingObservation(media, n)),
    },
    [
      for (final r in rows)
        if (r['kind'] == 'task') r['id'] as String,
    ],
    [
      history.manifest.digest,
      call.ws.writer,
      for (final writer in writers)
        [writer, history.snapshot.recordsByWriter[writer]!.last.hash],
    ],
  );
}

/// Hash of everything a plan observes, for the in-append plan check.
String observedStateHash(AgentCall call) => _observe(call).hash;

List<Map<String, Object?>> _diff(
  Map<String, String> before,
  Map<String, String> after,
) {
  final out = <Map<String, Object?>>[];
  final ids = [
    for (final e in before.entries)
      if (after[e.key] != e.value) e.key,
    for (final id in after.keys)
      if (!before.containsKey(id)) id,
  ]..sort();
  for (final id in ids) {
    final was = before[id], now = after[id];
    if (was == null) {
      out.add({'id': id, 'change': 'created', 'fields': jsonDecode(now!)});
    } else if (now == null) {
      out.add({'id': id, 'change': 'removed'});
    } else {
      final a = jsonDecode(was) as Map, b = jsonDecode(now) as Map;
      out.add({
        'id': id,
        'change': 'changed',
        'fields': {
          for (final k in {...a.keys, ...b.keys})
            if (jsonEncode(a[k]) != jsonEncode(b[k]))
              k: {'from': a[k], 'to': b[k]},
        },
      });
    }
  }
  return out;
}

/// Tasks whose place in the visible order changed: every task outside one
/// longest kept subsequence, with the task it now precedes (`null` = end).
List<Map<String, Object?>> _orderEffects(
  List<String> before,
  List<String> after,
) {
  final position = {for (var i = 0; i < before.length; i++) before[i]: i};
  final common = [
    for (final id in after)
      if (position.containsKey(id)) id,
  ];
  // Longest increasing subsequence of old positions, in new order.
  final tails = <int>[], previous = List<int>.filled(common.length, -1);
  for (var i = 0; i < common.length; i++) {
    final p = position[common[i]]!;
    var lo = 0, hi = tails.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (position[common[tails[mid]]]! < p) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo > 0) previous[i] = tails[lo - 1];
    if (lo == tails.length) {
      tails.add(i);
    } else {
      tails[lo] = i;
    }
  }
  final kept = <String>{};
  for (var i = tails.isEmpty ? -1 : tails.last; i >= 0; i = previous[i]) {
    kept.add(common[i]);
  }
  final afterIndex = {for (var i = 0; i < after.length; i++) after[i]: i};
  String? next(List<String> list, int i) =>
      i + 1 < list.length ? list[i + 1] : null;
  return [
    for (final id in common)
      if (!kept.contains(id))
        {
          'id': id,
          'change': 'moved',
          'fields': {
            'before': {
              'from': next(before, position[id]!),
              'to': next(after, afterIndex[id]!),
            },
          },
        },
  ];
}

/// `refresh`: bring this agent's private cache up to date with the
/// workspace and keep it, so later reads start from it. The workspace opens
/// read-only, as for a read (anything that would need to write it fails as
/// `write_pending`); only the agent's own profile is written. Host
/// maintenance, run on a timer; not an MCP tool.
AgentCommand refreshCommand() => AgentCommand(
  'refresh',
  'Bring this agent\'s private cache up to date so later reads start fast; writes only the agent\'s own profile.',
  CommandKind.setup,
  const [],
  (call) async {
    final watch = Stopwatch()..start();
    final ws = await AgentWorkspace.open(
      call.profile!,
      readOnly: true,
      keepCache: true,
      wait: call.options.wait,
    );
    final int records;
    try {
      records = ws.session.history.snapshot.records.length;
    } finally {
      try {
        await ws.close();
      } catch (e) {
        throw AgentWorkspace.translate(e);
      }
    }
    return AgentResult({
      'refreshed': true,
      'records': records,
      'ms': watch.elapsedMilliseconds,
    }, 'Cache refreshed: $records records in ${watch.elapsedMilliseconds} ms.');
  },
);

/// `init`: create this agent's private profile and join the workspace.
AgentCommand initCommand() => AgentCommand(
  'init',
  'Create this agent\'s profile and join a synced workspace folder.',
  CommandKind.setup,
  const [
    AgentArg(
      'workspace',
      'string',
      'The synced TandemLog folder.',
      required: true,
    ),
    AgentArg(
      'name',
      'string',
      'Writer name shown to people, e.g. "Vex".',
      required: true,
    ),
    AgentArg('person', 'string', 'Default assignee name for captures.'),
    AgentArg(
      'create',
      'boolean',
      'Allow creating a new workspace in an empty folder.',
    ),
  ],
  (call) async {
    final profile = call.profile!;
    final folder = Directory(call.require('workspace')).absolute;
    if (!await folder.exists()) {
      throw AgentFailure(
        'validation',
        'No folder at ${folder.path}.',
        details: {'field': 'workspace', 'error': 'missing'},
      );
    }
    final location = await folder.resolveSymbolicLinks();
    if (await folder.list().isEmpty && !call.flag('create')) {
      throw const AgentFailure(
        'validation',
        'The folder is empty. Pass --create to start a new workspace there.',
        details: {'field': 'workspace', 'error': 'empty'},
      );
    }
    // Load native code before creating anything. The identity lock is held
    // for the whole of init, so concurrent inits of one profile serialize and
    // all but the first find it non-empty. On failure before joining, only
    // the files this init created are removed (never the lock or a peer's).
    final engine = agentTextEngine();
    ProfileLock? lock;
    var created = false;
    LocalProfileDatabase? db;
    WorkspaceSession? session;
    String? writer;
    var joined = false;
    try {
      lock = await profile.lock(call.options.wait);
      await profile.createMarker();
      created = true;
      db = await LocalProfileDatabase.open(profile.root);
      await LocalSettings.initialize(db);
      final settings = LocalSettings(db.root, profileDatabase: db);
      await settings.load();
      settings.folder = location;
      await settings.save();
      writer = settings.writer;
      session = await WorkspaceSession.open(
        LocalLogFolder(location),
        profile: db,
        writer: settings.writer,
        textEngine: engine,
      );
      // From here the installation exists in shared history; keep its
      // profile even if a later step fails, so it is never orphaned.
      joined = true;
      await session!.history.renameDevice(call.require('name'));
      String? warning;
      final person = call.string('person');
      if (person != null) {
        final users = {
          for (final r in session.tasks.rows)
            if (r['kind'] == 'user')
              r['id'] as String: r['name'] as String? ?? '',
        };
        final match = users.entries
            .where((e) => e.value.toLowerCase() == person.toLowerCase())
            .map((e) => e.key)
            .toList();
        if (match.length == 1) {
          settings.user = match.single;
          await settings.save();
        } else {
          warning =
              'No single person named "$person"; captures need --for until `people add` and a default exist.';
        }
      }
      return AgentResult(
        {
          'profile': profile.root,
          'writer': settings.writer,
          'workspace': location,
          'warning': ?warning,
        },
        'Initialized agent profile ${profile.root}\nwriter ${settings.writer} "${call.require('name')}"\nworkspace $location${warning == null ? '' : '\n$warning'}',
      );
    } finally {
      try {
        await session?.close();
        await db?.close();
      } finally {
        engine.dispose();
        // A join may have been written even if opening failed afterwards.
        if (created &&
            !joined &&
            !(writer != null &&
                await File(
                  '$location${Platform.pathSeparator}$writer.applog',
                ).exists())) {
          await profile.removeCreated();
        }
        await lock?.close();
      }
    }
  },
);
