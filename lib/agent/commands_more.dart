import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:uuid/uuid.dart';

import '../application/task_text_session.dart';
import '../application/text_save_command.dart';
import '../domain/wall_time.dart' show timeZoneLocation;
import '../food/food_purchase_import.dart';
import '../food/inventory.dart';
import '../storage/task_store.dart';
import 'agent_profile.dart';
import 'command.dart';
import 'commands_read.dart';
import 'agent_workspace.dart';
import 'commands_write.dart';
import 'render.dart';

const _revs = AgentArg(
  'rev',
  'string',
  'Current revision of each affected item as id=rev.',
  required: true,
  repeated: true,
);

/// `id=rev` pairs → full ID → rev, resolving ID prefixes against [ids].
Map<String, String> revMap(AgentCall call, Iterable<String> ids, String noun) {
  final out = <String, String>{};
  for (final pair in call.strings('rev')) {
    final eq = pair.lastIndexOf('=');
    if (eq < 1) {
      throw AgentFailure(
        'validation',
        'Write each revision as id=rev ("$pair").',
        details: {'field': 'rev', 'error': 'format'},
      );
    }
    out[resolveId(pair.substring(0, eq), ids, noun)] = pair.substring(eq + 1);
  }
  return out;
}

Iterable<String> _taskIds(AgentCall call) => call.ws.session.tasks.rows
    .where((r) => r['kind'] == 'task')
    .map((r) => r['id'] as String);

/// Every listed target must carry a revision; extra revisions (neighbors,
/// parents) are checked too.
Map<String, String> _requireRevs(
  AgentCall call,
  List<String> targets,
  Iterable<String> ids,
  String noun,
) {
  final revs = revMap(call, ids, noun);
  final missing = targets.where((t) => !revs.containsKey(t)).toList();
  if (missing.isNotEmpty) {
    throw AgentFailure(
      'validation',
      'Missing --rev for ${missing.map(shortId).join(', ')}.',
      details: {'field': 'rev', 'error': 'missing', 'ids': missing},
    );
  }
  return revs;
}

Map<String, dynamic>? _checklistItem(AgentCall call, String item) {
  for (final r in call.ws.session.tasks.rows) {
    for (final i in (r['checklist'] as List? ?? const [])) {
      if (i is Map && i['id'] == item) return Map<String, dynamic>.from(i);
    }
  }
  return null;
}

Iterable<String> _checklistIds(AgentCall call) => [
  for (final r in call.ws.session.tasks.rows)
    for (final i in (r['checklist'] as List? ?? const []))
      if (i is Map) i['id'] as String,
];

String _checklistParent(AgentCall call, String item) {
  for (final r in call.ws.session.tasks.rows) {
    for (final i in (r['checklist'] as List? ?? const [])) {
      if (i is Map && i['id'] == item) return r['id'] as String;
    }
  }
  throw AgentFailure('not_found', 'No checklist item ${shortId(item)}.');
}

Future<AgentResult> _textEdit(
  AgentCall call,
  String entity,
  Map<String, String> text,
  bool Function() guard, {
  Map<String, dynamic> fields = const {},
  List<String>? tags,
  Map<String, String> observedTagRefs = const {},
  required String result,
  required List<String> affected,
}) async {
  final store = call.ws.session.tasks;
  final before = ownHead(call);
  final capture = await store.captureTaskText(entity);
  final session = TaskTextSession(capture);
  try {
    for (final e in text.entries) {
      session.replace(e.key, e.value);
    }
    final saved = await TextSaveCommand(store, session).save(
      fields: fields,
      tags: tags ?? const [],
      observedTagRefs: observedTagRefs,
      canCommit: guard,
    );
    return writeResult(
      call,
      before,
      saved.status == TextSaveStatus.unchanged ? 'No changes.' : result,
      affected,
    );
  } finally {
    session.cancel();
  }
}

FoodDetails _withChanges(FoodDetails base, AgentCall call) => FoodDetails(
  name: call.string('name')?.trim() ?? base.name,
  brand: call.string('brand')?.trim() ?? base.brand,
  size: call.string('size')?.trim() ?? base.size,
  expiry: call.string('expiry') == null
      ? base.expiry
      : call.string('expiry') == 'none'
      ? null
      : call.string('expiry'),
  estimated: call.string('expiry') == null ? base.estimated : false,
  retention: call.string('retention')?.trim() ?? base.retention,
  location: call.string('location')?.trim() ?? base.location,
);

/// Today's date (YYYY-MM-DD) in the CLI's time zone.
String _today(AgentCall call) {
  final now = tz.TZDateTime.now(timeZoneLocation(call.options.timeZone!));
  return DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).toIso8601String().substring(0, 10);
}

const _foodFieldArgs = [
  AgentArg('expiry', 'string', 'Expiry date YYYY-MM-DD, or "none".'),
  AgentArg('location', 'string', 'Location.'),
  AgentArg('retention', 'string', 'Retention reason ("" to clear).'),
  AgentArg('name', 'string', 'Product name (changes the product).'),
  AgentArg('brand', 'string', 'Product brand (changes the product).'),
  AgentArg('size', 'string', 'Product size (changes the product).'),
];

/// Product-level edits travel with the product's containers, as from the
/// app's row editor; a product without containers cannot be edited there.
List<String> _productContainers(AgentCall call, List<String> products) {
  final ids = [
    for (final c in foodState(call).containers)
      if (products.contains(c.product)) c.id,
  ];
  if (ids.isEmpty) {
    throw const AgentFailure(
      'validation',
      'This product has no containers to edit it through.',
    );
  }
  return ids;
}

Future<List<int>> readAgentInput(String path, String field) async {
  try {
    return await File(path).readAsBytes();
  } on FileSystemException catch (e) {
    throw AgentFailure(
      'validation',
      'Cannot read $path: ${e.osError?.message ?? e.message}',
      details: {'field': field, 'error': 'unreadable'},
    );
  }
}

/// Plan files never overwrite silently and never land in the synced
/// workspace folder, where peers would see a stray file.
Future<void> _writePlan(AgentCall call, String out, String content) async {
  final file = File(out).absolute;
  final parent = await file.parent.exists()
      ? await file.parent.resolveSymbolicLinks()
      : file.parent.path;
  final folder = call.ws.settings.folder;
  if (folder != null) {
    final workspace = await Directory(folder).exists()
        ? await Directory(folder).resolveSymbolicLinks()
        : folder;
    final sep = Platform.pathSeparator;
    if (parent == workspace || parent.startsWith('$workspace$sep')) {
      throw AgentFailure(
        'validation',
        'Write the plan outside the workspace folder ($workspace).',
        details: {'field': 'out', 'error': 'inside_workspace'},
      );
    }
  }
  if (!call.flag('force') && await file.exists()) {
    throw AgentFailure(
      'validation',
      '$out exists; choose another --out or pass --force.',
      details: {'field': 'out', 'error': 'exists'},
    );
  }
  try {
    if (!call.flag('force')) await file.create(exclusive: true);
    await file.writeAsString(content, flush: true);
  } on FileSystemException catch (e) {
    throw AgentFailure(
      'validation',
      'Cannot write $out: ${e.osError?.message ?? e.message}',
      details: {'field': 'out', 'error': 'unwritable'},
    );
  }
}

List<AgentCommand> moreCommands() => [
  AgentCommand(
    'tasks move',
    'Move a task before another (same-date rule), or to the end.',
    CommandKind.write,
    const [
      AgentArg(
        'id',
        'string',
        'Task to move.',
        required: true,
        positional: true,
      ),
      AgentArg(
        'before',
        'string',
        'Task to place it before, or "end".',
        required: true,
      ),
      _revs,
    ],
    (call) async {
      final ids = _taskIds(call);
      final id = resolveId(call.require('id'), ids, 'task');
      final anchor = call.require('before') == 'end'
          ? null
          : resolveId(call.require('before'), ids, 'task');
      final revs = _requireRevs(call, [id, ?anchor], ids, 'task');
      final guard = taskGuard(call, revs);
      final before = ownHead(call);
      await call.ws.session.tasks.moveBefore(id, anchor, canCommit: guard);
      return writeResult(call, before, 'Moved ${shortId(id)}.', [id]);
    },
  ),
  AgentCommand(
    'tasks bulk-edit',
    'Apply schedule (any field of the bulk editor, with sort-date bounds), '
        'assignee and tag changes to several tasks as one action.',
    CommandKind.write,
    [
      const AgentArg(
        'id',
        'string',
        'Tasks to edit.',
        required: true,
        positional: true,
        repeated: true,
      ),
      _revs,
      for (final (arg, _) in scheduleArgs) arg,
      const AgentArg('for', 'string', 'New assignee.'),
      const AgentArg('tag', 'string', 'Add a tag.', repeated: true),
      const AgentArg('untag', 'string', 'Remove a tag.', repeated: true),
    ],
    (call) async {
      final all = _taskIds(call);
      final ids = [
        for (final i in call.strings('id')) resolveId(i, all, 'task'),
      ];
      final guard = taskGuard(call, _requireRevs(call, ids, all, 'task'));
      final patch = scheduleArgValues(call);
      final store = call.ws.session.tasks;
      if (patch.containsKey('timeZone')) {
        try {
          store.timeZonePolicy.assertScheduleAllowed(patch);
        } on FormatException catch (e) {
          throw AgentFailure(
            'validation',
            e.message,
            details: {'field': 'zone', 'error': e.message},
          );
        }
      }
      final before = ownHead(call);
      final result = await store.bulkEdit(
        ids,
        BulkTaskEdit(
          schedulePatch: patch,
          assignee: call.string('for') == null
              ? null
              : resolvePerson(call, call.string('for')!),
          addTags: call.strings('tag'),
          removeTags: call.strings('untag'),
        ),
        expectedTaskSnapshot: store.taskSnapshot,
        canCommit: guard,
      );
      if (result.error != null && result.committedIds.isEmpty) {
        throw result.error!;
      }
      // A partial edit is reported with its actions and fails the call.
      final failure = result.succeeded
          ? null
          : AgentWorkspace.translate(result.error ?? 'Not all tasks changed.');
      final error = failure is AgentFailure
          ? failure
          : AgentFailure('internal', '$failure');
      return writeResult(
        call,
        before,
        result.succeeded
            ? 'Edited ${result.committedIds.length} tasks.'
            : 'Edited ${result.committedIds.length} of ${ids.length}; ${result.remainingIds.length} not changed: ${error.message}',
        ids,
        extra: {
          'remaining': result.remainingIds,
          if (failure != null) ...{'partial': true, 'error': error.toJson()},
        },
        exitCode: failure == null ? 0 : error.exitCode,
      );
    },
    requiresPlan: true,
  ),
  AgentCommand(
    'tasks bulk-delete',
    'Delete several tasks as one action.',
    CommandKind.write,
    const [
      AgentArg(
        'id',
        'string',
        'Tasks to delete.',
        required: true,
        positional: true,
        repeated: true,
      ),
      _revs,
    ],
    (call) async {
      final all = _taskIds(call);
      final ids = [
        for (final i in call.strings('id')) resolveId(i, all, 'task'),
      ];
      final guard = taskGuard(call, _requireRevs(call, ids, all, 'task'));
      final store = call.ws.session.tasks;
      final before = ownHead(call);
      final result = await store.deleteTasks(
        ids,
        expectedTaskSnapshot: store.taskSnapshot,
        canCommit: guard,
      );
      if (result.error != null) throw result.error!;
      return writeResult(call, before, 'Deleted ${ids.length} tasks.', ids);
    },
    requiresPlan: true,
    destructive: true,
  ),
  AgentCommand(
    'tasks bulk-move',
    'Move several tasks before another task (or to the end), keeping their order.',
    CommandKind.write,
    const [
      AgentArg(
        'id',
        'string',
        'Tasks to move.',
        required: true,
        positional: true,
        repeated: true,
      ),
      AgentArg(
        'before',
        'string',
        'Task to place them before, or "end".',
        required: true,
      ),
      _revs,
    ],
    (call) async {
      final all = _taskIds(call);
      final ids = [
        for (final i in call.strings('id')) resolveId(i, all, 'task'),
      ];
      final anchor = call.require('before') == 'end'
          ? null
          : resolveId(call.require('before'), all, 'task');
      final guard = taskGuard(
        call,
        _requireRevs(call, [...ids, ?anchor], all, 'task'),
      );
      final store = call.ws.session.tasks;
      final before = ownHead(call);
      final result = await store.moveBlockBefore(
        ids,
        anchor,
        expectedTaskSnapshot: store.taskSnapshot,
        canCommit: guard,
      );
      if (result.error != null) throw result.error!;
      return writeResult(call, before, 'Moved ${ids.length} tasks.', ids);
    },
    requiresPlan: true,
  ),
  AgentCommand(
    'checklist add',
    'Add a checklist item to a task.',
    CommandKind.write,
    const [
      AgentArg(
        'task',
        'string',
        'Parent task.',
        required: true,
        positional: true,
      ),
      AgentArg(
        'title',
        'string',
        'Item text.',
        required: true,
        positional: true,
      ),
      AgentArg('notes', 'string', 'Item notes.'),
      AgentArg(
        'before',
        'string',
        'Existing item to insert before (default end).',
      ),
      AgentArg(
        'if-rev',
        'string',
        'Current rev of the parent task.',
        required: true,
      ),
      AgentArg('request-id', 'string', 'UUID making a retry idempotent.'),
    ],
    (call) async {
      final parent = resolveId(call.require('task'), _taskIds(call), 'task');
      final anchor = call.string('before') == null
          ? null
          : resolveId(
              call.string('before')!,
              _checklistIds(call),
              'checklist item',
            );
      // The parent's given rev and the anchor's rev as read now are both
      // checked again inside the append.
      final expected = {parent: call.require('if-rev')};
      if (anchor != null) expected[anchor] = taskRev(call, anchor);
      final guard = taskGuard(call, expected);
      final title = call.require('title').trim();
      if (title.isEmpty) {
        throw const AgentFailure(
          'validation',
          'Enter the item text.',
          details: {'field': 'title', 'error': 'empty'},
        );
      }
      final request = call.string('request-id');
      final id = request == null
          ? const Uuid().v4()
          : const Uuid().v5(request, 'checklist');
      final store = call.ws.session.tasks;
      final before = ownHead(call);
      if (!store.hasEntity(id)) {
        await store.addChecklistItem(
          parent,
          title,
          notes: call.string('notes') ?? '',
          before: anchor,
          id: id,
          canCommit: guard,
        );
      }
      return writeResult(
        call,
        before,
        'Added item ${shortId(id)}.',
        [parent],
        extra: {'id': id, 'rev': taskRev(call, id)},
      );
    },
  ),
  for (final (name, completed) in const [('check', true), ('uncheck', false)])
    AgentCommand(
      'checklist $name',
      '${completed ? 'Check' : 'Uncheck'} a checklist item.',
      CommandKind.write,
      const [
        AgentArg(
          'item',
          'string',
          'Checklist item.',
          required: true,
          positional: true,
        ),
        AgentArg(
          'if-rev',
          'string',
          'Current rev of the item.',
          required: true,
        ),
      ],
      (call) async {
        final item = resolveId(
          call.require('item'),
          _checklistIds(call),
          'checklist item',
        );
        final guard = taskGuard(call, {item: call.require('if-rev')});
        final before = ownHead(call);
        await call.ws.session.tasks.command(item, 'checklist.itemEdited', {
          'completed': completed,
        }, canCommit: guard);
        return writeResult(
          call,
          before,
          '${completed ? 'Checked' : 'Unchecked'} ${shortId(item)}.',
          [_checklistParent(call, item)],
          extra: {'item': item, 'rev': taskRev(call, item)},
        );
      },
    ),
  AgentCommand(
    'checklist edit',
    'Change a checklist item\'s text or notes.',
    CommandKind.write,
    const [
      AgentArg(
        'item',
        'string',
        'Checklist item.',
        required: true,
        positional: true,
      ),
      AgentArg('if-rev', 'string', 'Current rev of the item.', required: true),
      AgentArg('title', 'string', 'New text.'),
      AgentArg('notes', 'string', 'New notes.'),
    ],
    (call) async {
      final item = resolveId(
        call.require('item'),
        _checklistIds(call),
        'checklist item',
      );
      final guard = taskGuard(call, {item: call.require('if-rev')});
      final current = _checklistItem(call, item)!;
      final title = call.string('title')?.trim();
      if (title != null && title.isEmpty) {
        throw const AgentFailure(
          'validation',
          'Enter the item text.',
          details: {'field': 'title', 'error': 'empty'},
        );
      }
      return _textEdit(
        call,
        item,
        {
          if (title != null && title != current['title']) 'title': title,
          if (call.string('notes') != null &&
              call.string('notes') != current['description'])
            'description': call.string('notes')!,
        },
        guard,
        result: 'Saved item ${shortId(item)}.',
        affected: [_checklistParent(call, item)],
      );
    },
  ),
  AgentCommand(
    'checklist delete',
    'Delete a checklist item.',
    CommandKind.write,
    const [
      AgentArg(
        'item',
        'string',
        'Checklist item.',
        required: true,
        positional: true,
      ),
      AgentArg('if-rev', 'string', 'Current rev of the item.', required: true),
    ],
    (call) async {
      final item = resolveId(
        call.require('item'),
        _checklistIds(call),
        'checklist item',
      );
      final parent = _checklistParent(call, item);
      final guard = taskGuard(call, {item: call.require('if-rev')});
      final before = ownHead(call);
      await call.ws.session.tasks.command(
        item,
        'checklist.itemDeleted',
        {},
        canCommit: guard,
      );
      return writeResult(call, before, 'Deleted item ${shortId(item)}.', [
        parent,
      ]);
    },
    destructive: true,
  ),
  AgentCommand(
    'checklist move',
    'Move a checklist item before another, or to the end.',
    CommandKind.write,
    const [
      AgentArg(
        'item',
        'string',
        'Checklist item.',
        required: true,
        positional: true,
      ),
      AgentArg(
        'before',
        'string',
        'Item to place it before, or "end".',
        required: true,
      ),
      _revs,
    ],
    (call) async {
      final ids = _checklistIds(call);
      final item = resolveId(call.require('item'), ids, 'checklist item');
      final anchor = call.require('before') == 'end'
          ? null
          : resolveId(call.require('before'), ids, 'checklist item');
      final guard = taskGuard(
        call,
        _requireRevs(call, [item, ?anchor], ids, 'checklist item'),
      );
      final before = ownHead(call);
      await call.ws.session.tasks.moveChecklistItem(
        item,
        anchor,
        canCommit: guard,
      );
      return writeResult(call, before, 'Moved item ${shortId(item)}.', [
        _checklistParent(call, item),
      ]);
    },
  ),
  AgentCommand(
    'food edit',
    'Edit containers; name/brand/size change the product and may merge products.',
    CommandKind.write,
    [
      const AgentArg(
        'id',
        'string',
        'Containers to edit.',
        required: true,
        positional: true,
        repeated: true,
      ),
      _revs,
      ..._foodFieldArgs,
    ],
    (call) async {
      final state = foodState(call);
      final all = [for (final c in state.containers) c.id];
      final ids = [
        for (final i in call.strings('id')) resolveId(i, all, 'container'),
      ];
      final revs = _requireRevs(call, ids, all, 'container');
      final guard = foodGuard(call, revs.keys.toList(), revs.values.toList());
      final targets = [
        for (final c in state.containers)
          if (ids.contains(c.id)) c,
      ];
      final details = _withChanges(targets.first.details, call);
      details.validate();
      final after = details.toJson();
      const productFields = {'name', 'brand', 'size'};
      final fields = [
        for (final f in const ['expiry', 'location', 'retention'])
          if (call.string(f) != null &&
              targets.any((t) => t.details.toJson()[f] != after[f]))
            f,
      ];
      if (call.string('expiry') != null &&
          targets.any((t) => t.details.estimated != false)) {
        fields.add('estimated');
      }
      final changes = <String, Object?>{
        for (final f in productFields)
          if (call.string(f) != null &&
              targets.any((t) => t.details.toJson()[f] != after[f]))
            f: after[f],
      };
      final products = FoodProductChange(
        roots: {for (final t in targets) t.product}.toList(),
        changes: changes,
      );
      final before = ownHead(call);
      if (fields.isEmpty && products.isEmpty) {
        return writeResult(
          call,
          before,
          'No changes.',
          const [],
          containerIds: ids,
        );
      }
      final scope = state.containers
          .where(
            (c) => !ids.contains(c.id) && products.roots.contains(c.product),
          )
          .length;
      await call.ws.session.food.changeDetails(
        ids,
        details,
        fields,
        products: products,
        canCommit: guard,
      );
      return writeResult(
        call,
        before,
        'Saved ${ids.length} container${ids.length == 1 ? '' : 's'}.'
        '${changes.isEmpty || scope == 0 ? '' : ' Also changes $scope other containers.'}',
        const [],
        containerIds: ids,
        extra: {'alsoChanges': changes.isEmpty ? 0 : scope},
      );
    },
    requiresPlan: true,
    planWhen: (args) =>
        (args['id'] as List).length > 1 ||
        ['name', 'brand', 'size'].any(args.containsKey),
    // A product change may merge products.
    destructive: true,
  ),
  AgentCommand(
    'food add-another',
    'Add containers like an existing one (same product), as in the row menu.',
    CommandKind.write,
    [
      const AgentArg(
        'id',
        'string',
        'Existing container.',
        required: true,
        positional: true,
      ),
      const AgentArg('count', 'integer', 'Number of containers (default 1).'),
      const AgentArg(
        'expiry',
        'string',
        'Expiry date YYYY-MM-DD, or "none". Default: today + the product\'s '
            'Keeps for, else none.',
      ),
      const AgentArg('location', 'string', 'Location.'),
      const AgentArg(
        'request-id',
        'string',
        'UUID making a retried add idempotent.',
      ),
    ],
    (call) async {
      final source = foodContainer(call, call.require('id'));
      final store = call.ws.session.food;
      final known = {for (final c in store.state.containers) c.id};
      final count = call.integer('count') ?? 1;
      final before = ownHead(call);
      // As the app's Add another: Expiration starts blank or today + the
      // product's Keeps for, never the source's date; retention starts blank.
      final base = source.details;
      final keeps = store.state.products[source.product]?.keepsFor;
      await store.add(
        _withChanges(
          FoodDetails(
            name: base.name,
            brand: base.brand,
            size: base.size,
            expiry: keeps?.addTo(_today(call)),
            estimated: null,
            location: base.location,
          ),
          call,
        ),
        count,
        ids: requestIds(call, count),
      );
      return writeResult(
        call,
        before,
        'Added $count ${source.details.name}.',
        const [],
        containerIds: [
          for (final c in store.state.containers)
            if (!known.contains(c.id)) c.id,
        ],
      );
    },
  ),
  AgentCommand(
    'food move-some',
    'Give some of a row\'s containers a new Location, as the row menu\'s '
        'Move some…: one action, one Undo. The row is the named container\'s; '
        'its first --count current containers move (the dry run lists them).',
    CommandKind.write,
    const [
      AgentArg(
        'id',
        'string',
        'Any container in the row.',
        required: true,
        positional: true,
      ),
      AgentArg(
        'if-rev',
        'string',
        'Current rev of the named container.',
        required: true,
      ),
      AgentArg(
        'count',
        'integer',
        'How many to move, 1 to the row\'s count.',
        required: true,
      ),
      AgentArg(
        'location',
        'string',
        'The new Location ("" for none).',
        required: true,
      ),
    ],
    (call) async {
      final state = foodState(call);
      final named = foodContainer(call, call.require('id'));
      final guard = foodGuard(call, [named.id], [call.require('if-rev')]);
      if (named.deleted) {
        throw const AgentFailure(
          'validation',
          'Removed containers cannot be moved. Restore them first.',
          details: {'field': 'id', 'error': 'deleted'},
        );
      }
      // The row's containers now, as the page resolves them at Move time.
      final row = state
          .rows[foodRowKey(named, state.usesProducts ? named.product : '')]!;
      final count = call.integer('count')!;
      if (count < 1 || count > row.length) {
        throw AgentFailure(
          'validation',
          'Enter 1 to ${row.length}.',
          details: {'field': 'count', 'error': 'range', 'max': row.length},
        );
      }
      final location = call.require('location').trim();
      final details = named.details;
      if (location == details.location) {
        throw const AgentFailure(
          'validation',
          'Choose a different location.',
          details: {'field': 'location', 'error': 'unchanged'},
        );
      }
      final moved = FoodDetails(
        name: details.name,
        brand: details.brand,
        expiry: details.expiry,
        estimated: details.estimated,
        retention: details.retention,
        location: location,
        size: details.size,
      )..validate();
      final ids = [for (final c in row.take(count)) c.id];
      final before = ownHead(call);
      await call.ws.session.food.changeDetails(ids, moved, const [
        'location',
      ], canCommit: guard);
      return writeResult(
        call,
        before,
        'Moved $count ${details.name} to '
        '${location.isEmpty ? 'no location' : location}.',
        const [],
        containerIds: ids,
      );
    },
    // The command picks the containers, so the agent always sees them in a
    // dry run first; the commit is bound to that plan.
    requiresPlan: true,
  ),
  AgentCommand(
    'products set',
    'Set a product\'s store link, minimum to keep, Keeps for and tags.',
    CommandKind.write,
    const [
      AgentArg('id', 'string', 'Product.', required: true, positional: true),
      AgentArg(
        'if-rev',
        'string',
        'Current rev of the product.',
        required: true,
      ),
      AgentArg('link', 'string', 'Store link (https://…), or "none".'),
      AgentArg('min', 'string', 'Minimum to keep (whole number), or "none".'),
      AgentArg(
        'keeps-for',
        'string',
        'Shelf life of fresh food with no printed date ("5 days", "2 weeks", '
            '"3 months"), or "none". New imports and hand entries are dated '
            'from it; existing containers keep their dates.',
      ),
      AgentArg(
        'tag',
        'string',
        'Tag to add; levels separated by ">" ("Snacks > Candy").',
        repeated: true,
      ),
      AgentArg(
        'untag',
        'string',
        'Tag to take off, with the tags below it.',
        repeated: true,
      ),
    ],
    (call) async {
      final products = foodState(call).products;
      final id = resolveId(call.require('id'), products.keys, 'product');
      final product = products[id]!;
      String rev(dynamic p) => productJson(p)['rev'] as String;
      if (rev(product) != call.require('if-rev')) {
        throw AgentFailure(
          'stale',
          'Product ${shortId(id)} changed. Read it again.',
          details: {
            'id': id,
            'rev': rev(product),
            'expected': call.require('if-rev'),
          },
        );
      }
      final changes = <String, Object?>{};
      final link = call.string('link');
      if (link != null) {
        if (link != 'none' && !isFoodStoreLink(link)) {
          throw const AgentFailure(
            'validation',
            'Enter a web address starting with https://.',
            details: {'field': 'link', 'error': 'invalid'},
          );
        }
        changes['links'] = [
          if (link != 'none') link,
          ...product.links.skip(1).where((l) => l != link),
        ];
      }
      final min = call.string('min');
      if (min != null) {
        final value = min == 'none' ? null : int.tryParse(min);
        if (min != 'none' && (value == null || value < 0)) {
          throw const AgentFailure(
            'validation',
            'Minimum must be a whole number.',
            details: {'field': 'min', 'error': 'invalid'},
          );
        }
        changes['minimum'] = value;
      }
      final keeps = call.string('keeps-for');
      if (keeps != null) {
        final value = keeps == 'none' ? null : FoodKeepsFor.parse(keeps);
        if (keeps != 'none' && value == null) {
          throw const AgentFailure(
            'validation',
            'Keeps for must be a length of time. ${FoodKeepsFor.hint}',
            details: {'field': 'keeps-for', 'error': 'invalid'},
          );
        }
        changes['keepsFor'] = value?.toJson();
      }
      final add = [
        for (final text in call.strings('tag')) newFoodTag(call, text),
      ];
      final remove = [
        for (final text in call.strings('untag')) knownFoodTag(call, text),
      ];
      if (add.isNotEmpty) changes['addTags'] = add;
      if (remove.isNotEmpty) changes['removeTags'] = remove;
      final before = ownHead(call);
      final store = call.ws.session.food;
      await store.changeDetails(
        _productContainers(call, [id]),
        const FoodDetails(name: ''),
        const [],
        products: FoodProductChange(roots: [id], changes: changes),
        canCommit: call.commitGuard(() {
          final now = foodState(call).products[id];
          return now != null && rev(now) == call.require('if-rev');
        }),
      );
      final now = foodState(call).products[id];
      return writeResult(
        call,
        before,
        now == null ? 'Saved.' : 'Saved ${productLine(now)}',
        const [],
        containerIds: [id],
        extra: {'product': now == null ? null : productJson(now)},
      );
    },
  ),
  AgentCommand(
    'products keeps-for',
    'Set Keeps for on a list of products in one action (one Undo). The file '
        'is a JSON list of {"product": ID, "keepsFor": "2 weeks"} for existing '
        'products and {"name": …, "brand": …, "size": …, "keepsFor": …} for a '
        'description; a description with no product yet (cut or cooked food) '
        'is created with no containers, so Add suggests and dates it. '
        '"keepsFor": "none" clears. New imports and hand entries use the '
        'value; existing containers keep their dates.',
    CommandKind.write,
    const [
      AgentArg(
        'file',
        'string',
        'JSON list of shelf-life entries.',
        required: true,
        positional: true,
      ),
    ],
    (call) async {
      final state = foodState(call);
      Never invalid(String message) => throw AgentFailure(
        'validation',
        message,
        details: const {'field': 'file', 'error': 'invalid'},
      );
      final Object? decoded;
      try {
        decoded = jsonDecode(
          utf8.decode(await readAgentInput(call.require('file'), 'file')),
        );
      } on FormatException {
        invalid('The shelf-life list is not valid JSON.');
      }
      if (decoded is! List || decoded.isEmpty || decoded.length > 500) {
        invalid('The shelf-life list must hold 1 to 500 entries.');
      }
      final entries = <FoodKeepsForEntry>[];
      for (final (index, item) in decoded.indexed) {
        final line = 'Entry ${index + 1}';
        if (item is! Map ||
            item['keepsFor'] is! String ||
            item.keys.any(
              (k) => !const {
                'product',
                'name',
                'brand',
                'size',
                'keepsFor',
              }.contains(k),
            ) ||
            item.entries.any((e) => e.value is! String) ||
            (item['product'] == null) == (item['name'] == null) ||
            (item['product'] != null &&
                (item.containsKey('brand') || item.containsKey('size')))) {
          invalid(
            '$line needs "keepsFor" and either "product" or "name" '
            '(with optional "brand" and "size").',
          );
        }
        final text = item['keepsFor'] as String;
        final keeps = text == 'none' ? null : FoodKeepsFor.parse(text);
        if (text != 'none' && keeps == null) {
          invalid('$line: Keeps for "$text". ${FoodKeepsFor.hint}');
        }
        if (item['product'] != null) {
          entries.add(
            FoodKeepsForEntry(
              product: resolveId(
                item['product'] as String,
                state.products.keys,
                'product',
              ),
              keepsFor: keeps,
            ),
          );
        } else {
          entries.add(
            FoodKeepsForEntry(
              description: FoodDetails(
                name: (item['name'] as String).trim(),
                brand: (item['brand'] as String? ?? '').trim(),
                size: (item['size'] as String? ?? '').trim(),
              ),
              keepsFor: keeps,
            ),
          );
        }
      }
      final before = ownHead(call);
      final List<FoodProductEdit> planned;
      try {
        planned = await call.ws.session.food.applyKeepsFor(
          entries,
          canCommit: call.commitGuard(() => true),
        );
      } on FormatException catch (e) {
        invalid(e.message);
      }
      final now = foodState(call).products;
      final changed = [
        for (final step in planned)
          {
            'product': step.product,
            'name': now[step.product]?.name ?? step.values['name'],
            'keepsFor': FoodKeepsFor.fromJson(step.values['keepsFor'])?.label,
            'created': !state.products.containsKey(step.product),
          },
      ];
      return writeResult(
        call,
        before,
        [
          'Keeps for: ${changed.length} changed, '
              '${entries.length - changed.length} already set',
          for (final c in changed)
            '${c['name']} \u00b7 ${c['keepsFor'] ?? 'none'}'
                '${c['created'] == true ? ' (new product)' : ''}',
        ].join('\n'),
        const [],
        containerIds: [for (final step in planned) step.product],
        extra: {
          'changed': changed,
          'unchanged': entries.length - changed.length,
        },
      );
    },
    requiresPlan: true,
  ),
  AgentCommand(
    'products tag',
    'Add tags to a reviewed list of products in one action (one Undo). The '
        'file is a JSON list of {"product": ID, "tags": ["Snacks > Candy"]}; '
        'tags a product already has stay.',
    CommandKind.write,
    const [
      AgentArg(
        'file',
        'string',
        'JSON list of products and tags.',
        required: true,
        positional: true,
      ),
    ],
    (call) async {
      final state = foodState(call);
      Never invalid(String message) => throw AgentFailure(
        'validation',
        message,
        details: const {'field': 'file', 'error': 'invalid'},
      );
      final Object? decoded;
      try {
        decoded = jsonDecode(
          utf8.decode(await readAgentInput(call.require('file'), 'file')),
        );
      } on FormatException {
        invalid('The tag list is not valid JSON.');
      }
      if (decoded is! List || decoded.isEmpty || decoded.length > 500) {
        invalid('The tag list must hold 1 to 500 entries.');
      }
      final changes = <String, List<String> Function(List<String>)>{};
      for (final (index, item) in decoded.indexed) {
        if (item is! Map ||
            item.length != 2 ||
            item['product'] is! String ||
            item['tags'] is! List ||
            (item['tags'] as List).isEmpty ||
            (item['tags'] as List).any((t) => t is! String)) {
          invalid('Entry ${index + 1} needs "product" and a list of "tags".');
        }
        final id = resolveId(
          item['product'] as String,
          state.products.keys,
          'product',
        );
        final add = [
          for (final text in item['tags'] as List)
            newFoodTag(call, text as String),
        ];
        if (changes.containsKey(id)) invalid('A product is listed twice.');
        changes[id] = (tags) => changeFoodTags(tags, add: add);
      }
      final before = ownHead(call);
      final List<FoodProductEdit> planned;
      try {
        planned = await call.ws.session.food.changeTags(
          changes,
          canCommit: call.commitGuard(() => true),
        );
      } on FormatException catch (e) {
        invalid(e.message);
      }
      return _tagResult(
        call,
        before,
        planned,
        'Tags: ${planned.length} changed, '
        '${changes.length - planned.length} already set',
      );
    },
    requiresPlan: true,
  ),
  AgentCommand(
    'products rename-tag',
    'Rename or move a tag, with everything below it, on every product as one '
        'action; --remove takes it off instead.',
    CommandKind.write,
    const [
      AgentArg('tag', 'string', 'Tag now.', required: true, positional: true),
      AgentArg('to', 'string', 'New tag; an existing one joins the two.'),
      AgentArg('remove', 'boolean', 'Take the tag off every product.'),
    ],
    (call) async {
      final from = knownFoodTag(call, call.require('tag'));
      final to = call.string('to');
      if ((to == null) != call.flag('remove')) {
        throw const AgentFailure(
          'validation',
          'Give either --to or --remove.',
          details: {'field': 'to', 'error': 'invalid'},
        );
      }
      final before = ownHead(call);
      final planned = await call.ws.session.food.renameTag(
        from,
        to == null ? null : newFoodTag(call, to, except: from),
        canCommit: call.commitGuard(() => true),
      );
      return _tagResult(
        call,
        before,
        planned,
        '${to == null ? 'Removed' : 'Renamed'} $from on '
        '${planned.length} ${planned.length == 1 ? 'product' : 'products'}',
      );
    },
    requiresPlan: true,
  ),
  AgentCommand(
    'products merge',
    'Merge one product into another (containers and purchases move).',
    CommandKind.write,
    const [
      AgentArg(
        'source',
        'string',
        'Product to merge away.',
        required: true,
        positional: true,
      ),
      AgentArg('into', 'string', 'Product to keep.', required: true),
      AgentArg(
        'keep',
        'string',
        'Whose name/brand/size remain (default target).',
        choices: ['source', 'target'],
      ),
      _revs,
    ],
    (call) async {
      final products = foodState(call).products;
      final source = resolveId(
        call.require('source'),
        products.keys,
        'product',
      );
      final target = resolveId(call.require('into'), products.keys, 'product');
      if (source == target) {
        throw const AgentFailure(
          'validation',
          'Choose two different products.',
        );
      }
      final revs = _requireRevs(
        call,
        [source, target],
        products.keys,
        'product',
      );
      String rev(String id) =>
          productJson(foodState(call).products[id])['rev'] as String;
      for (final e in revs.entries) {
        if (rev(e.key) != e.value) {
          throw AgentFailure(
            'stale',
            'Product ${shortId(e.key)} changed. Read it again.',
            details: {'id': e.key, 'rev': rev(e.key), 'expected': e.value},
          );
        }
      }
      final keep = products[call.string('keep') == 'source' ? source : target]!;
      final before = ownHead(call);
      await call.ws.session.food.changeDetails(
        _productContainers(call, [source, target]),
        const FoodDetails(name: ''),
        const [],
        products: FoodProductChange(
          roots: call.string('keep') == 'source' ? [source, target] : [source],
          changes: {'name': keep.name, 'brand': keep.brand, 'size': keep.size},
        ),
        canCommit: call.commitGuard(
          () => revs.entries.every(
            (e) =>
                foodState(call).products[e.key] != null &&
                rev(e.key) == e.value,
          ),
        ),
      );
      return writeResult(
        call,
        before,
        'Merged ${shortId(source)} into ${shortId(target)}.',
        const [],
        containerIds: [source, target],
      );
    },
    requiresPlan: true,
    destructive: true,
  ),
  AgentCommand(
    'purchases plan',
    'Turn loose receipt lines into an immutable purchase-import plan file.',
    CommandKind.read,
    const [
      AgentArg(
        'lines',
        'string',
        'JSON file: array of lines.',
        required: true,
        positional: true,
      ),
      AgentArg(
        'out',
        'string',
        'Where to write the plan (default <lines>.plan.json); never inside the workspace folder.',
      ),
      AgentArg('force', 'boolean', 'Replace an existing plan file.'),
    ],
    (call) async {
      final path = call.require('lines');
      final bytes = await readAgentInput(path, 'lines');
      final Object? raw;
      try {
        raw = jsonDecode(utf8.decode(bytes));
      } on FormatException catch (e) {
        throw AgentFailure(
          'validation',
          'The lines file is not JSON: ${e.message}',
          details: {'field': 'lines', 'error': 'invalid'},
        );
      }
      if (raw is! List) {
        throw const AgentFailure(
          'validation',
          'The lines file must be a JSON array.',
          details: {'field': 'lines', 'error': 'invalid'},
        );
      }
      final sourceSha = sha256.convert(bytes).toString();
      final space = call.ws.session.history.manifest.space;
      final lines = <FoodPurchaseLine>[];
      final suggestions = <Map<String, Object?>>[];
      final state = foodState(call);
      for (var i = 0; i < raw.length; i++) {
        final j = Map<String, dynamic>.from(raw[i] as Map);
        j.putIfAbsent('currency', () => 'USD');
        try {
          lines.add(FoodPurchaseLine.fromJson(j));
        } on FormatException catch (e) {
          throw AgentFailure(
            'validation',
            'Line ${i + 1}: ${e.message}',
            details: {'field': 'lines[$i]', 'error': e.message},
          );
        }
        if (j['product'] == null) {
          final likely =
              likelyFoodProducts(
                    state,
                    name: '${j['name'] ?? ''}',
                    brand: '${j['brand'] ?? ''}',
                  )
                  .map(
                    (p) => {
                      'product': p.id,
                      'name': p.name,
                      'brand': p.brand,
                      'size': p.size,
                    },
                  )
                  .toList();
          if (likely.isNotEmpty) {
            suggestions.add({'line': i + 1, 'likely': likely});
          }
        }
      }
      final plan = FoodPurchaseImportPlan(
        space: space,
        importId: const Uuid().v5(space, 'purchase-import:$sourceSha'),
        sourceSha256: sourceSha,
        lines: lines,
      );
      final out = call.string('out') ?? '$path.plan.json';
      await _writePlan(call, out, plan.canonicalJson);
      return AgentResult(
        {
          'plan': out,
          'planHash': plan.planHash,
          'lines': lines.length,
          'suggestions': suggestions,
        },
        [
          'Wrote $out (${lines.length} lines, planHash ${plan.planHash.substring(0, 8)}).',
          for (final s in suggestions)
            'line ${s['line']}: existing products ${(s['likely'] as List).map((p) => '${p['name']} ${p['brand']} ${p['size']} (${shortId(p['product'] as String)})').join('; ')} — set "product" to link instead of creating a new one',
          'Next: tandemlog-cli purchases import $out --dry-run',
        ].join('\n'),
      );
    },
    writesFile: true,
    destructive: true,
  ),
  AgentCommand(
    'purchases import',
    'Record purchases from a plan as one action (dry run first).',
    CommandKind.write,
    const [
      AgentArg(
        'plan',
        'string',
        'Plan file from purchases plan.',
        required: true,
        positional: true,
      ),
    ],
    (call) async {
      final FoodPurchaseImportPlan plan;
      try {
        plan = FoodPurchaseImportPlan.decode(
          utf8.decode(
            call.options.purchasePlanBytes ??
                await readAgentInput(call.require('plan'), 'plan'),
          ),
        );
      } on FormatException catch (e) {
        throw AgentFailure(
          'validation',
          'Invalid purchase-import plan: ${e.message}',
          details: {'field': 'plan', 'error': 'invalid'},
        );
      }
      final store = call.ws.session.food;
      final before = ownHead(call);
      final report = await store.commitPurchaseImport(
        plan,
        canCommit: call.commitGuard(() => true),
      );
      final names = {
        for (final p in foodState(call).products.values) p.id: p.name,
      };
      final lines = [
        for (final l in report.lines)
          {
            'purchase': l.purchase,
            'product': l.product,
            'productName': names[l.product],
            'status': l.status.name,
            'newProduct': l.newProduct,
            'matched': l.matched,
            'created': l.created,
            // What new containers arrive with: a date estimated from the
            // product's Keeps for (null: undated, Inbox) and its usual place.
            'expiry': l.expiry,
            'location': l.location,
          },
      ];
      final result = writeResult(
        call,
        before,
        [
          'Purchase import: ${report.status.name} \u00b7 import plan ${report.planHash}',
          for (final l in lines)
            '${l['status']} ${l['productName'] ?? shortId(l['product'] as String)}${l['newProduct'] == true ? ' (new product)' : ''} \u00b7 matched ${(l['matched'] as List).length} \u00b7 ${l['expiry'] == null ? 'Inbox' : 'est. ${l['expiry']}'} +${(l['created'] as List).length}${(l['location'] as String).isEmpty ? '' : ' \u00b7 ${l['location']}'}',
        ].join('\n'),
        const [],
        extra: {
          'importPlanHash': report.planHash,
          'status': report.status.name,
          'lines': lines,
        },
      );
      return result;
    },
    requiresPlan: true,
    planCheckedInAppend: true,
  ),
];

AgentResult _tagResult(
  AgentCall call,
  int before,
  List<FoodProductEdit> planned,
  String heading,
) {
  final now = foodState(call).products;
  final changed = [
    for (final step in planned)
      {
        'product': step.product,
        'name': now[step.product]?.name,
        'tags': step.values['tags'],
      },
  ];
  return writeResult(
    call,
    before,
    [
      heading,
      for (final c in changed)
        '${c['name']} \u00b7 ${(c['tags'] as List).join(', ')}',
    ].join('\n'),
    const [],
    containerIds: [for (final step in planned) step.product],
    extra: {'changed': changed},
  );
}
