import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/agent/commands_write.dart' show scheduleArgs;
import 'package:tandemlog/agent/registry.dart';
import 'package:tandemlog/domain/schedule.dart';
import 'package:tandemlog/food/inventory.dart';

/// Every store write the app's UI calls has an agent command (design
/// agent-interface.md section 8). A new UI write without a mapping fails here.
const storeFiles = [
  'lib/storage/task_store.dart',
  'lib/storage/checklist_store.dart',
  'lib/food/food_store.dart',
  'lib/media/media_store.dart',
  'lib/storage/unified_history.dart',
];
const uiFiles = [
  'lib/main.dart',
  'lib/food/food_page.dart',
  'lib/food/food_editor.dart',
];

/// Store method → agent commands that cover it.
const covered = {
  'createTasks': ['tasks add'],
  'complete': ['tasks complete'],
  'reopen': ['tasks reopen'],
  'deleteTask': ['tasks delete'],
  'deleteTasks': ['tasks bulk-delete'],
  'edit': ['tasks edit'],
  'editNativeTask': ['tasks edit', 'checklist edit'],
  'bulkEdit': ['tasks bulk-edit'],
  'moveBefore': ['tasks move'],
  'moveBlockBefore': ['tasks bulk-move'],
  'command': ['people add', 'checklist check', 'checklist uncheck'],
  'addChecklistItem': ['checklist add'],
  'setChecklistCompleted': ['checklist check', 'checklist uncheck'],
  'deleteChecklistItem': ['checklist delete'],
  'moveChecklistItem': ['checklist move'],
  'add': ['food add', 'food add-another'],
  'remove': ['food remove'],
  'restore': ['food restore'],
  'changeDetails': [
    'food edit',
    'food move-some',
    'products set',
    'products merge',
  ],
  'commitPurchaseImport': ['purchases import'],
  'applyKeepsFor': ['products keeps-for'],
  'changeTags': ['products tag'],
  'renameTag': ['products rename-tag'],
  'undoOperations': ['undo'],
  // Every Media write goes through MediaStore.apply.
  'apply': [
    'media add',
    'media edit',
    'media start',
    'media finish',
    'media drop',
    'media plan',
    'media goal',
    'media played',
    'media addon',
    'media notes set',
    'media playthrough edit',
    'media owned',
    'media queue add',
    'media queue move',
    'media queue remove',
    'media queue saved',
    'media run add',
    'media run edit',
    'media list add',
    'media list edit',
    'media list member',
    'media slot add',
    'media slot edit',
    'media source set',
    'media auto',
    'media setting set',
    'media import',
  ],
  'undo': ['media undo', 'undo'],
  'undoRemovals': ['undo'],
  'verifyHistory': ['verify'],
};

/// Reads, lifecycle and recovery plumbing, and device-local settings
/// (device name) that the agent interface deliberately excludes.
const excluded = {
  'applyInProfileQueue',
  'captureTaskText',
  'close',
  'create',
  'list',
  'read',
  'refresh',
  'recoverPrepared',
  'retryTextOperation',
  'initializeSharedText',
  'migrateOccurrenceDates',
  // Reads what the workspace holds; writes nothing.
  'load',
  'renameDevice',
  'sealWarmCaches',
  'sealWarmCachesInSteps',
  'keepWarmProof',
};

void main() {
  test('every UI store write has an agent command', () {
    final methods = <String>{
      for (final f in storeFiles)
        for (final m in RegExp(
          r'^  Future<[^\n]*?> ([a-z][A-Za-z]*)\(',
          multiLine: true,
        ).allMatches(File(f).readAsStringSync()))
          m.group(1)!,
    };
    final used = <String>{
      for (final f in uiFiles)
        for (final m in RegExp(
          r'\.([a-z][A-Za-z]*)\(',
        ).allMatches(File(f).readAsStringSync()))
          if (methods.contains(m.group(1))) m.group(1)!,
    };
    // Guard against a scan that silently matches nothing.
    expect(used.length, greaterThan(15));
    final names = {for (final c in registry) c.name};
    final unmapped = used.difference({...covered.keys, ...excluded});
    expect(unmapped, isEmpty, reason: 'Add agent commands for $unmapped');
    for (final e in covered.entries) {
      expect(
        names.containsAll(e.value),
        isTrue,
        reason: '${e.key}: missing ${e.value.toSet().difference(names)}',
      );
    }
  });

  /// Field-level parity: every field a person sets in the app's editors has
  /// an argument on the commands that cover that editor.
  test('every field the app\'s editors set has an agent argument', () {
    Set<String> argsOf(String command) => {
      for (final a in registry.singleWhere((c) => c.name == command).args)
        a.name,
    };
    // Task editor and bulk editor: every TaskSchedule field.
    expect({for (final (_, key) in scheduleArgs) key}, TaskSchedule.keys);
    final schedule = {for (final (arg, _) in scheduleArgs) arg.name};
    for (final command in ['tasks edit', 'tasks bulk-edit']) {
      expect(
        argsOf(command).containsAll(schedule),
        isTrue,
        reason: '$command lacks ${schedule.difference(argsOf(command))}',
      );
    }
    expect(argsOf('tasks edit'), containsAll(['title', 'notes', 'for', 'tag']));
    expect(argsOf('tasks bulk-edit'), containsAll(['for', 'tag', 'untag']));
    // Food row editor: container and product fields; product page fields.
    final food = const FoodDetails(name: '').toJson().keys.toSet()
      ..remove('estimated'); // no longer user-facing (inventory.dart)
    expect(argsOf('food edit').containsAll(food), isTrue);
    expect(
      argsOf('products set'),
      containsAll(['link', 'min', 'keeps-for', 'tag', 'untag']),
    );
    expect(argsOf('checklist edit'), containsAll(['title', 'notes']));
  });
}
