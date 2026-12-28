import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';
import 'package:tandemlog/text/native_text_engine.dart';
import 'package:uuid/uuid.dart';

import '../integration_test/native_text_fixtures.dart';

// A repeating task with a checklist completed twice, and the file with what the
// second completion had seen arrives late: that completion waits, everything
// else goes on (12-28: refresh failed and saves were refused until it came).
void main() {
  final library = Platform.environment['TANDEMLOG_TEXT_LIBRARY'];

  for (final undone in [false, true]) {
    test(
      undone ? 'completed, undone, completed' : 'completed on two devices',
      () async {
        final root = await Directory.systemTemp.createTemp('late-');
        addTearDown(() => root.delete(recursive: true));
        final person = const Uuid().v4(), task = const Uuid().v4();
        final dirs = [
          for (var i = 0; i < 3; i++)
            (await Directory('${root.path}/d$i').create()).path,
        ];
        Future<TaskStore> open(int i) => TaskStore.open(
          LocalLogFolder(dirs[i]),
          '${root.path}/p$i',
          textEngine: NativeTextEngine(libraryPath: library),
        );
        final s = <TaskStore>[];
        // The files device [f] has, or only the one of [of], reach [t].
        Future<void> send(int f, int t, [int? of]) async {
          await for (final e in Directory(dirs[f]).list(recursive: true)) {
            if (e is! File) continue;
            final target = File(
              '${dirs[t]}/${e.path.substring(dirs[f].length + 1)}',
            );
            if (s.length > t && target.path.contains(s[t].unified!.writer)) {
              continue;
            }
            if (of != null && !target.path.contains(s[of].unified!.writer)) {
              continue;
            }
            await target.parent.create(recursive: true);
            await e.copy(target.path);
          }
        }

        Future<void> add(int i, String title) => s[i].createNativeFixtureTask(
          const Uuid().v4(),
          {'title': title, 'description': '', 'assignee': person},
        );
        Future<String> complete(int i) async => (await s[i].complete(
          task,
          localZoneId: 'UTC',
          completionInstant: DateTime.utc(2030, 5, 10),
        )).id;
        List<Object?> titles(TaskStore x) => [
          for (final r in x.rows)
            if (r['kind'] == 'task') r['title'],
        ];

        s.add(
          await openNativeFixtureStore(
            LocalLogFolder(dirs[0]),
            '${root.path}/p0',
            nativeLibraryPath: library,
          ),
        );
        await s[0].command(person, 'user.created', {'name': 'Synthetic Kim'});
        await s[0].createNativeFixtureTask(task, {
          'title': 'Clean',
          'description': '',
          'assignee': person,
          'schedule': {'dueDate': '2030-05-10', 'recurrence': 'every day'},
        });
        await s[0].addChecklistItem(task, 'Sink');
        for (final i in [1, 2]) {
          await send(0, i);
          s.add(await open(i));
          await s[i].refresh();
        }
        for (final i in [1, 2]) {
          await add(i, 'Own $i');
        }
        for (final f in [0, 1, 2]) {
          for (final t in [0, 1, 2]) {
            if (f != t) await send(f, t);
          }
        }
        for (final x in s) {
          await x.refresh();
        }

        if (undone) {
          await s[0].undoOperations([await complete(0)]);
          await send(0, 2);
          await s[2].refresh();
        } else {
          await complete(2);
        }
        // Device 0 completes it (again) having seen something of device 1's.
        await add(1, 'Late');
        await send(1, 0);
        await s[0].refresh();
        await complete(0);
        await send(0, 2, 0);

        await s[2].refresh();
        expect(titles(s[2]), contains('Own 1'));
        expect(titles(s[2]), isNot(contains('Late')));
        await s[2].close();
        s[2] = await open(2);
        expect(titles(s[2]), contains('Clean'));

        await send(0, 2, 1);
        await s[2].refresh();
        await add(2, 'After');
        expect(titles(s[2]), containsAll(['Late', 'After']));
        // The one ticked and the next, once.
        expect(titles(s[2]).where((t) => t == 'Clean'), hasLength(2));
        // Everyone ends with the same tasks.
        for (final (f, t) in [(2, 0), (0, 1), (2, 1)]) {
          await send(f, t);
        }
        for (final i in [0, 1]) {
          await s[i].refresh();
          expect(titles(s[i])..sort(), titles(s[2])..sort());
        }
        for (final x in s) {
          await x.close();
        }
      },
    );
  }
}
