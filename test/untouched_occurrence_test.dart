import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/application/checklist_completion_command.dart';
import 'package:tandemlog/domain/event.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';
import 'package:tandemlog/text/native_text_engine.dart';
import 'package:tandemlog/text/recurring_text.dart';
import 'package:uuid/uuid.dart';

/// Counts the readings of the folder, each a wait for Android's provider.
class _CountingFolder extends LocalLogFolder {
  _CountingFolder(super.location);
  int lists = 0;
  @override
  Future<List<LogFileInfo>> list() {
    lists++;
    return super.list();
  }
}

/// The usual state of a repeating task is a next occurrence nobody has touched:
/// it has no record of its own. The first thing done to it must not check the
/// whole history before it is saved, because a tick that isn't saved yet is
/// lost when Android ends the app.
void main() {
  final library = Platform.environment['TANDEMLOG_TEXT_LIBRARY'];
  late Directory root;
  late NativeTextEngine engine;
  late _CountingFolder folder;
  final user = const Uuid().v4();
  String next(String task) => const Uuid().v5(task, 'successor');

  setUp(() async {
    root = await Directory.systemTemp.createTemp('untouched-');
    engine = NativeTextEngine(libraryPath: library);
    folder = _CountingFolder(
      (await Directory('${root.path}/shared').create()).path,
    );
  });
  tearDown(() async {
    engine.dispose();
    await root.delete(recursive: true);
  });

  Future<TaskStore> open(String profile) => TaskStore.open(
    folder,
    '${root.path}/$profile',
    textEngine: engine,
    initializeNewWorkspaceText: profile == 'a',
  );

  /// Rows and ready records are what a check of everything finds.
  void expectRight(TaskStore store, {String? reason}) {
    final tasks = store.unified!.snapshot.tasks;
    final whole = TaskSemanticValidator(
      space: store.space,
      writer: store.writer,
      textEngine: engine,
    );
    try {
      expect(
        store.unified!.snapshot.readyTaskIds,
        whole.validate(tasks.toList()),
        reason: reason,
      );
    } finally {
      whole.close();
    }
    expect(
      store.rows,
      TaskStore.validateSemanticHistory(
        tasks,
        space: store.space,
        writer: store.writer,
        textEngine: engine,
      ),
      reason: reason,
    );
  }

  Future<String> repeating(
    TaskStore store,
    String title, {
    int items = 0,
  }) async {
    final id = const Uuid().v4();
    expect((await store.createTasks({id: title}, user)).succeeded, isTrue);
    await store.edit(
      id,
      {
        'schedule': {'dueDate': '2030-05-10', 'recurrence': 'every day'},
      },
      tags: ['chore'],
      observedTagRefs: {},
    );
    for (var i = 0; i < items; i++) {
      await store.addChecklistItem(id, '$title item $i');
    }
    return id;
  }

  Future<LogEvent> tick(TaskStore store, String task, int day) =>
      store.complete(
        task,
        localZoneId: 'UTC',
        completionInstant: DateTime.utc(2030, 5, day),
      );

  String? due(TaskStore store, String task) =>
      ((store.visibleTaskRow(task)?['schedule'] as Map?)?['dueDate'])
          as String?;

  for (final items in [0, 2]) {
    test(
      'first actions on an untouched occurrence; $items checklist items',
      () async {
        final store = await open('a');
        try {
          await store.command(user, 'user.created', {'name': 'Synthetic Kim'});
          final parents = [
            for (var i = 0; i < 7; i++)
              await repeating(store, 'Synthetic $i', items: items),
          ];
          for (final parent in parents) {
            await tick(store, parent, 10);
          }
          final untouched = parents.map(next).toList();
          for (final id in untouched) {
            expect(
              store.unified!.snapshot.tasks.where((e) => e.entity == id),
              isEmpty,
            );
            expect(due(store, id), '2030-05-11');
          }
          Future<void> point(String what, Future<void> Function() act) async {
            final full = store.unified!.fullTaskReadinessRuns;
            final effects = store.unified!.fullEffectValidationRuns;
            await act();
            expect(store.unified!.fullTaskReadinessRuns, full, reason: what);
            expect(
              store.unified!.fullEffectValidationRuns,
              effects,
              reason: what,
            );
            expectRight(store, reason: what);
          }

          late LogEvent ticked;
          await point('tick', () async {
            ticked = await tick(store, untouched[0], 11);
          });
          expect(store.visibleTaskRow(untouched[0])!['completed'], isTrue);
          expect(due(store, next(untouched[0])), '2030-05-12');
          await point('tick the one after it', () async {
            await tick(store, next(untouched[0]), 12);
          });
          expect(due(store, next(next(untouched[0]))), '2030-05-13');

          await point('tick another', () async {
            ticked = await tick(store, untouched[1], 11);
          });
          await point('undo', () async {
            final result = await store.undoOperations([ticked.id]);
            expect(result.error, isNull);
            expect(result.removedSuccessorCount, 1);
          });
          expect(store.visibleTaskRow(untouched[1])!['completed'], isFalse);
          expect(due(store, untouched[1]), '2030-05-11');
          expect(store.visibleTaskRow(next(untouched[1])), isNull);
          await point('tick again', () => tick(store, untouched[1], 11));
          expect(due(store, next(untouched[1])), '2030-05-12');

          await point('delete', () async {
            await store.command(untouched[2], 'task.deleted', {});
          });
          await point('move it', () async {
            await store.moveBefore(untouched[3], untouched[0]);
          });
          await point('move another before it', () async {
            await store.moveBefore(untouched[0], untouched[4]);
          });
          await point(
            'move an untouched one before an untouched one',
            () async {
              await store.moveBefore(untouched[5], untouched[6]);
            },
          );
        } finally {
          await store.close();
        }
      },
      skip: library == null,
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }

  test(
    'an Undo that leaves a next occurrence somebody already worked on',
    () async {
      final store = await open('a');
      try {
        await store.command(user, 'user.created', {'name': 'Synthetic Kim'});
        final parent = await repeating(store, 'Synthetic');
        final first = await tick(store, parent, 10);
        final second = await tick(store, next(parent), 11);
        final full = store.unified!.fullTaskReadinessRuns;
        final result = await store.undoOperations([first.id]);
        expect(result.error, isNull);
        expect(result.retainedSuccessorCount, 1);
        expect(store.unified!.fullTaskReadinessRuns, full);
        expectRight(store);
        expect((await store.undoOperations([second.id])).error, isNull);
        expect(store.unified!.fullTaskReadinessRuns, full);
        expectRight(store);
        expect(due(store, next(parent)), '2030-05-11');
      } finally {
        await store.close();
      }
    },
    skip: library == null,
  );

  test('a tick reads the folder once before it is reserved', () async {
    final store = await open('a');
    try {
      await store.command(user, 'user.created', {'name': 'Synthetic Kim'});
      final parent = await repeating(store, 'Synthetic');
      await tick(store, parent, 10);
      final before = folder.lists;
      int? reservedAt;
      await ChecklistCompletionCommand(store).complete(
        next(parent),
        completionInstant: DateTime.utc(2030, 5, 11),
        localZoneId: 'UTC',
        confirmUnfinished: (_) async => fail('Nothing to ask.'),
        onPrepared: (_) => reservedAt = folder.lists - before,
      );
      expect(reservedAt, 1);
    } finally {
      await store.close();
    }
  }, skip: library == null);

  test('a tick of a task another device deleted saves nothing', () async {
    final store = await open('a'), other = await open('b');
    try {
      await store.command(user, 'user.created', {'name': 'Synthetic Kim'});
      final parent = await repeating(store, 'Synthetic');
      await tick(store, parent, 10);
      await other.refresh();
      await other.command(next(parent), 'task.deleted', {});
      expect(store.visibleTaskRow(next(parent)), isNotNull);
      final saved = await ChecklistCompletionCommand(store).complete(
        next(parent),
        completionInstant: DateTime.utc(2030, 5, 11),
        localZoneId: 'UTC',
        confirmUnfinished: (_) async => fail('Nothing to ask.'),
        onPrepared: (_) => fail('Nothing to save.'),
      );
      expect(saved, isNull);
    } finally {
      await other.close();
      await store.close();
    }
  }, skip: library == null);

  for (final during in [false, true]) {
    test(
      'a tick of an occurrence another device cancelled '
      '${during ? 'during the question' : 'before it'} saves nothing',
      () async {
        final store = await open('a'), other = await open('b');
        try {
          await store.command(user, 'user.created', {'name': 'Synthetic Kim'});
          final parent = await repeating(
            store,
            'Synthetic',
            items: during ? 1 : 0,
          );
          final first = await tick(store, parent, 10);
          await other.refresh();
          Future<void> cancel() async =>
              expect((await other.undoOperations([first.id])).error, isNull);
          if (!during) await cancel();
          expect(store.visibleTaskRow(next(parent)), isNotNull);
          var asked = 0;
          final saved = await ChecklistCompletionCommand(store).complete(
            next(parent),
            completionInstant: DateTime.utc(2030, 5, 11),
            localZoneId: 'UTC',
            confirmUnfinished: (_) async {
              asked++;
              await cancel();
              return true;
            },
            onPrepared: (_) => fail('Nothing to save.'),
          );
          expect(saved, isNull);
          expect(asked, during ? 1 : 0);
          expect(store.visibleTaskRow(next(parent)), isNull);
          expect(store.visibleTaskRow(parent)!['completed'], isFalse);
          expectRight(store);
        } finally {
          await other.close();
          await store.close();
        }
      },
      skip: library == null,
    );
  }

  test('the order follows when an item changes the seed', () async {
    final store = await open('a');
    try {
      await store.command(user, 'user.created', {'name': 'Synthetic Kim'});
      final parent = await repeating(store, 'Synthetic', items: 1);
      final other = await repeating(store, 'Synthetic other');
      final first = await tick(store, parent, 10);
      expect((await store.undoOperations([first.id])).error, isNull);
      await store.moveBefore(other, parent);
      await tick(store, parent, 12);
      final child = next(parent);
      List<Object?> order() => [
        for (final row in store.rows)
          if (row['id'] == child || row['id'] == other) row['id'],
      ];
      expect(order(), [other, child]);
      await store.setChecklistCompleted(
        store.checklistItems(child).single['id'] as String,
        true,
      );
      // The first completion counts again, and its place was before the move.
      expect(order(), [child, other]);
      expectRight(store);
    } finally {
      await store.close();
    }
  }, skip: library == null);

  final seeds = int.parse(Platform.environment['UNTOUCHED_SEEDS'] ?? '6');
  for (var seed = 1; seed <= seeds; seed++) {
    test(
      'random work on repeating tasks, two devices ($seed)',
      () async {
        final random = Random(seed);
        final a = await open('a'), b = await open('b');
        try {
          await a.command(user, 'user.created', {'name': 'Synthetic Kim'});
          final roots = [
            for (var i = 0; i < 3; i++)
              await repeating(a, 'Synthetic $i', items: i),
          ];
          await b.refresh();
          final done = <String>[];
          var point = 0;
          for (var i = 0; i < 60; i++) {
            final s = random.nextInt(3) == 0 ? b : a;
            final open = [
              for (final row in s.rows)
                if (row['kind'] == 'task') row['id'] as String,
              ...roots,
            ];
            final task = open[random.nextInt(open.length)];
            final full = s.unified!.fullTaskReadinessRuns;
            try {
              switch (random.nextInt(9)) {
                case 0 || 1 || 2:
                  done.add((await tick(s, task, 10 + random.nextInt(9))).id);
                case 3 || 4 when done.isNotEmpty:
                  await s.undoOperations([done[random.nextInt(done.length)]]);
                case 5:
                  await s.moveBefore(task, open[random.nextInt(open.length)]);
                case 6 when random.nextInt(3) == 0:
                  await s.command(task, 'task.deleted', {});
                case 7:
                  final items = s.checklistItems(task);
                  if (items.isNotEmpty) {
                    await s.setChecklistCompleted(
                      items.first['id'] as String,
                      random.nextBool(),
                    );
                  }
                default:
                  // Now and then the devices don't see each other's work.
                  await (random.nextBool() ? a : b).refresh();
              }
            } on FormatFailure {
              // Some random actions are refused; the state after them counts.
            }
            if (s.unified!.fullTaskReadinessRuns == full) point++;
            expectRight(s, reason: 'seed $seed step $i');
          }
          expect(point, greaterThan(30));
          await a.refresh();
          await b.refresh();
          expectRight(a);
          expect(a.rows, b.rows);
        } finally {
          await b.close();
          await a.close();
        }
      },
      skip: library == null,
      timeout: const Timeout(Duration(minutes: 4)),
    );
  }

  test(
    'a tick after many reads its history once, and ends the same',
    () async {
      final store = await open('a');
      try {
        await store.command(user, 'user.created', {'name': 'Synthetic Kim'});
        var id = await repeating(store, 'Water the ferns', items: 1);
        Future<int> indexedBy(Future<void> Function() action) async {
          final before = RecurringTextInput.indexedRecords;
          await action();
          return RecurringTextInput.indexedRecords - before;
        }

        final counts = <int>[];
        for (var i = 0; i < 60; i++) {
          counts.add(
            await indexedBy(
              () => store.complete(
                id,
                localZoneId: 'UTC',
                completionInstant: DateTime.utc(2030, 5, 10 + i),
              ),
            ),
          );
          id = next(id);
          if (i % 20 == 19) expectRight(store, reason: 'after ${i + 1}');
        }
        final records = store.unified!.snapshot.tasks.length;
        expect(counts.last, lessThan(records * 8), reason: '$counts');
        expect(store.visibleTaskRow(id)!['title'], 'Water the ferns');
      } finally {
        await store.close();
      }
    },
    skip: library == null,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
