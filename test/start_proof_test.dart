import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:tandemlog/application/workspace_session.dart';
import 'package:tandemlog/domain/event_chain.dart';
import 'package:tandemlog/storage/local_profile_database.dart';
import 'package:tandemlog/storage/local_settings.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';
import 'package:tandemlog/storage/unified_history.dart';
import 'package:tandemlog/text/native_text_engine.dart';
import 'package:uuid/uuid.dart';

import '../integration_test/native_text_fixtures.dart';

/// The proof for a fast start is written in the transaction of the change it
/// covers (design/history-store.md, "Task projection proof"). So a process
/// may be stopped at any moment, and a start with nothing new writes nothing.
/// These tests stop a process by copying its open profile.
class _Folder extends LocalLogFolder {
  _Folder(super.location);

  /// Runs once, right after the next append reached the log: the record is
  /// there, the profile has not taken it over yet.
  Future<void> Function()? afterAppend;
  Object? failBefore;
  @override
  Future<void> append(String name, Uint8List bytes) async {
    final failure = failBefore;
    failBefore = null;
    if (failure != null) throw failure;
    await super.append(name, bytes);
    final hook = afterAppend;
    afterAppend = null;
    await hook?.call();
  }
}

void main() {
  final library = Platform.environment['TANDEMLOG_TEXT_LIBRARY'];
  late Directory root;
  late _Folder folder;
  late String person;
  var copies = 0;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('start-proof-');
    addTearDown(() async {
      // Windows refuses to delete an open file; notice it on Linux as well.
      final left = <String>[
        if (Platform.isLinux)
          await for (final fd in Directory('/proc/self/fd').list())
            if (await fd.resolveSymbolicLinks().catchError((_) => '')
                case final file when file.startsWith(root.path))
              file,
      ];
      await root.delete(recursive: true);
      expect(left, isEmpty, reason: 'still open');
    });
    folder = _Folder((await Directory('${root.path}/data').create()).path);
    person = const Uuid().v4();
  });

  Future<String> killedCopy(String profile) async {
    final target = await Directory('${root.path}/killed${copies++}').create();
    await for (final entry in Directory(profile).list()) {
      if (entry is File) {
        await entry.copy('${target.path}/${entry.uri.pathSegments.last}');
      }
    }
    return target.path;
  }

  Future<TaskStore> open(
    String profile, {
    bool deferPeerCatchUp = false,
    void Function(String, int)? onTiming,
    DateTime Function()? now,
  }) => TaskStore.open(
    LocalLogFolder(folder.location),
    profile,
    textEngine: NativeTextEngine(libraryPath: library),
    deferPeerCatchUp: deferPeerCatchUp,
    onTiming: onTiming,
    now: now,
  );

  Future<TaskStore> create(String name, {bool sharedText = true}) =>
      openNativeFixtureStore(
        folder,
        '${root.path}/$name',
        nativeLibraryPath: library,
        initializeNewWorkspaceText: sharedText,
      );

  Future<void> add(TaskStore store, String title) =>
      store.createNativeFixtureTask(const Uuid().v4(), {
        'title': title,
        'description': '',
        'assignee': person,
      });

  Future<TaskStore> withTasks() async {
    final store = await create('profile');
    await store.command(person, 'user.created', {'name': 'Synthetic Kim'});
    for (var i = 0; i < 5; i++) {
      await add(store, 'Synthetic chore $i');
    }
    return store;
  }

  /// Every projected row, the ones a list never shows included.
  String projection(TaskStore store) {
    final t = store.tables;
    return jsonEncode([
      for (final table in [
        t.events,
        t.views,
        t.streams,
        t.streamRanges,
        t.textFields,
        t.textActors,
        t.textOutbox,
        t.positions,
      ])
        [
          table.split('_').last,
          for (final row in store.db.select(
            'SELECT * FROM $table ORDER BY 1,2',
          ))
            [
              for (final v in row.values)
                v is List<int>
                    ? base64.encode(v)
                    : v is String && v.startsWith('{')
                    ? canonicalDataJson(jsonDecode(v)) // Key order may differ.
                    : v,
            ],
        ],
      for (final row in store.db.select(
        "SELECT * FROM ${t.metadata} WHERE key IN ('order_projection','text_baseline_verified') ORDER BY 1",
      ))
        row.values,
    ]);
  }

  String? proof(TaskStore store) =>
      store.db
              .select(
                "SELECT value FROM profile_metadata WHERE key LIKE 'app5.task.cache.%'",
              )
              .firstOrNull?['value']
          as String?;

  /// The same profile without its proof: every row from the history.
  Future<TaskStore> rebuilt(
    String profile, {
    bool deferPeerCatchUp = false,
  }) async {
    final copy = await killedCopy(profile);
    final store = await open(copy, deferPeerCatchUp: deferPeerCatchUp);
    store.db.execute(
      "DELETE FROM profile_metadata WHERE key LIKE 'app5.task.cache.%'",
    );
    await store.close(sealCache: false);
    final strict = await open(copy, deferPeerCatchUp: deferPeerCatchUp);
    expect(strict.warmProjectionReuses, 0);
    return strict;
  }

  Future<void> expectFastAndRight(String profile, {String? reason}) async {
    // As the app opens: other devices' news comes after the first list.
    final fast = await open(await killedCopy(profile), deferPeerCatchUp: true);
    final strict = await rebuilt(profile, deferPeerCatchUp: true);
    expect(fast.warmProjectionReuses, 1, reason: reason);
    expect(fast.unified!.decodedRecords, 0, reason: reason);
    expect(projection(fast), projection(strict), reason: reason);
    expect(jsonEncode(fast.rows), jsonEncode(strict.rows), reason: reason);
    await fast.close(sealCache: false);
    await strict.close(sealCache: false);
  }

  Future<void> expectRebuiltAndRight(String profile, {String? reason}) async {
    final copy = await killedCopy(profile);
    final next = await open(copy);
    final strict = await rebuilt(profile);
    expect(next.warmProjectionReuses, 0, reason: reason);
    expect(projection(next), projection(strict), reason: reason);
    await next.close(sealCache: false);
    await strict.close(sealCache: false);
    // The rebuild leaves a proof of its own.
    final after = await open(copy);
    expect(after.warmProjectionReuses, 1, reason: reason);
    await after.close(sealCache: false);
  }

  /// The database and its log, byte for byte.
  Future<Map<String, String>> files(String profile) async => {
    for (final name in ['local.sqlite', 'local.sqlite-wal'])
      if (await File('$profile/$name').exists())
        name: base64.encode(await File('$profile/$name').readAsBytes()),
  };

  test('stopped right after a change: fast, and the change is there', () async {
    final store = await withTasks();
    await add(store, 'Synthetic last word');
    final copy = await killedCopy('${root.path}/profile');
    final next = await open(copy);
    expect(next.warmProjectionReuses, 1);
    expect(next.rows.map((r) => r['title']), contains('Synthetic last word'));
    await next.close(sealCache: false);
    final done = store.rows.firstWhere((r) => r['kind'] == 'task');
    await store.complete(
      done['id'] as String,
      localZoneId: 'UTC',
      completionInstant: DateTime.utc(2030, 5, 10),
    );
    await expectFastAndRight('${root.path}/profile');
    await store.close();
  });

  test('a change compares the rows it wrote, not all of them', () async {
    var store = await withTasks();
    expect(store.unified!.wholeTaskProjectionComparisons, lessThan(3));
    await store.close();
    store = await open('${root.path}/profile');
    for (var i = 0; i < 10; i++) {
      await add(store, 'Synthetic extra $i');
    }
    expect(store.warmProjectionReuses, 1);
    expect(store.unified!.wholeTaskProjectionComparisons, 0);
    expect(store.unified!.touchedTaskRowComparisons, inInclusiveRange(10, 80));
    await expectFastAndRight('${root.path}/profile');
    await store.close();
  });

  test('text written again and again', () async {
    final store = await withTasks();
    final task = store.rows.lastWhere((r) => r['kind'] == 'task')['id'];
    for (var i = 0; i < 4; i++) {
      await store.editNativeFixtureTask(task as String, {
        'title': 'Synthetic title $i',
        'description': 'Synthetic notes $i',
      });
      await expectFastAndRight('${root.path}/profile');
    }
    // Reading a task's text again writes nothing.
    final before = proof(store);
    final release = await store.captureTaskText(task as String);
    store.releaseTextCapture(release);
    expect(proof(store), before);
    await store.close();
  });

  test('an open with nothing new writes nothing', () async {
    final store = await withTasks();
    final killed = await killedCopy('${root.path}/profile');
    await store.close();
    final closed = await killedCopy('${root.path}/profile');
    for (final profile in [killed, closed]) {
      for (final defer in [true, false]) {
        final before = await files(profile);
        final next = await open(profile, deferPeerCatchUp: defer);
        expect(next.warmProjectionReuses, 1);
        expect(next.rows, isNotEmpty);
        await next.refresh();
        final after = await files(profile);
        // An empty log beside the database is no write.
        after.removeWhere((name, bytes) => bytes.isEmpty);
        before.removeWhere((name, bytes) => bytes.isEmpty);
        expect(after.keys, before.keys);
        for (final name in before.keys) {
          expect(after[name] == before[name], isTrue, reason: name);
        }
        await next.close();
      }
    }
  });

  test('stopped during an open: the next one is as fast', () async {
    final store = await withTasks();
    var profile = await killedCopy('${root.path}/profile');
    for (var i = 0; i < 3; i++) {
      String? during;
      final next = await open(
        profile,
        onTiming: (_, _) {
          final target = Directory('${root.path}/during$i')..createSync();
          for (final f in Directory(profile).listSync().whereType<File>()) {
            f.copySync('${target.path}/${f.uri.pathSegments.last}');
          }
          during = target.path;
        },
      );
      expect(next.warmProjectionReuses, 1);
      await next.close(sealCache: false);
      profile = during!;
    }
    await expectFastAndRight(profile);
    await store.close();
  });

  test(
    'stopped between the log and the database: nothing is replayed',
    () async {
      final store = await withTasks();
      late String cut;
      folder.afterAppend = () async =>
          cut = await killedCopy('${root.path}/profile');
      await add(store, 'Synthetic in the log only');
      final next = await open(cut);
      expect(
        next.rows.map((r) => r['title']),
        contains('Synthetic in the log only'),
      );
      expect(next.unified!.fullTaskProjectionRebuilds, 0);
      expect(projection(next), projection(store));
      await next.close(sealCache: false);
      await expectFastAndRight(cut);
      await store.close();
    },
  );

  test('changes from another device: only those are processed', () async {
    final store = await withTasks();
    final peer = await create('peer', sharedText: false);
    await add(peer, 'Synthetic known');
    await store.refresh();
    await store.close();
    await add(peer, 'Synthetic from elsewhere');
    await peer.close();
    final next = await open('${root.path}/profile', deferPeerCatchUp: true);
    expect(next.warmProjectionReuses, 1);
    await next.refresh();
    expect(
      next.rows.map((r) => r['title']),
      contains('Synthetic from elsewhere'),
    );
    expect(next.unified!.fullTaskProjectionRebuilds, 0);
    expect(next.unified!.wholeTaskProjectionComparisons, 0);
    await expectFastAndRight('${root.path}/profile');
    await next.close();
  });

  test('a failed append leaves the proof of the state before it', () async {
    final store = await withTasks();
    folder.failBefore = const FileSystemException('synthetic');
    await expectLater(add(store, 'Synthetic lost'), throwsA(anything));
    await expectFastAndRight('${root.path}/profile');
    await store.close();
  });

  test('a proof from 2026.12.1 still counts', () async {
    final store = await withTasks();
    final events = store.unified!.snapshot.tasks.toList();
    final now = jsonDecode(proof(store)!) as Map;
    final old = jsonEncode({
      'generation': 6,
      'manifest': now['manifest'],
      'native': true,
      'revision': TaskStore.canonicalTaskRevision(events),
      'ready': events.map((e) => e.id).toList()..sort(),
    });
    store.db.execute(
      "UPDATE profile_metadata SET value=? WHERE key LIKE 'app5.task.cache.%'",
      [old],
    );
    final next = await open(await killedCopy('${root.path}/profile'));
    expect(next.warmProjectionReuses, 1);
    await add(next, 'Synthetic after the update');
    expect(jsonDecode(proof(next)!)['generation'], 7);
    await next.close(sealCache: false);
    await store.close();
  });

  group('a wrong copy is not used:', () {
    late TaskStore store;
    setUp(() async {
      store = await withTasks();
      // Not tearDown: that runs after the folder is deleted.
      addTearDown(() => store.close());
    });
    void forge() => store.db.execute(
      "UPDATE ${store.tables.views} SET raw=json_set(raw,'\$.title','Forged') WHERE rowid IN (SELECT max(rowid) FROM ${store.tables.views})",
    );

    test('a row changed by anything but a change of the app', () async {
      forge();
      expect(proof(store), isNull);
      await expectRebuiltAndRight('${root.path}/profile');
    });

    test('and no later change may cover it up', () async {
      forge();
      for (var i = 0; i < 3; i++) {
        await add(store, 'Synthetic after it $i');
        expect(proof(store), isNull);
      }
      await store.sealWarmCaches();
      expect(proof(store), isNull);
      await expectRebuiltAndRight('${root.path}/profile');
    });

    test('a change that computed its rows wrongly', () async {
      // Stands in for a fault in the projection of one of the two copies.
      final views = store.tables.views;
      store.db.execute(
        "CREATE TEMP TRIGGER fault AFTER INSERT ON main.$views WHEN json_extract(NEW.raw,'\$.title')='Synthetic hit' "
        "BEGIN UPDATE $views SET raw=json_set(raw,'\$.title','Synthetic miss') WHERE id=NEW.id; END",
      );
      await add(store, 'Synthetic fine');
      expect(proof(store), isNotNull);
      await add(store, 'Synthetic hit');
      expect(store.rows.map((r) => r['title']), contains('Synthetic miss'));
      expect(proof(store), isNull);
      await expectRebuiltAndRight('${root.path}/profile');
    });

    test('a row that a change forgot to write', () async {
      final views = store.tables.views;
      store.db.execute(
        "CREATE TEMP TRIGGER fault BEFORE INSERT ON main.$views WHEN json_extract(NEW.raw,'\$.title')='Synthetic hit' "
        'BEGIN SELECT RAISE(IGNORE); END',
      );
      // An edit, so the order is not compared as well.
      final task = store.rows.lastWhere((r) => r['kind'] == 'task')['id'];
      await store.editNativeFixtureTask(task as String, {
        'title': 'Synthetic hit',
      });
      expect(
        store.rows.map((r) => r['title']),
        isNot(contains('Synthetic hit')),
      );
      expect(proof(store), isNull);
      store.db.execute('DROP TRIGGER temp.fault');
      await expectRebuiltAndRight('${root.path}/profile');
    });

    test('a position changed by anything else, then an edit', () async {
      store.db.execute(
        'UPDATE ${store.tables.positions} SET rank=99 WHERE rank=1',
      );
      final task = store.rows.lastWhere((r) => r['kind'] == 'task')['id'];
      await store.editNativeFixtureTask(task as String, {
        'title': 'Synthetic edit',
      });
      expect(proof(store), isNull);
      await expectRebuiltAndRight('${root.path}/profile');
    });

    for (final (what, sql) in [
      ('a title', "UPDATE @views SET raw=json_set(raw,'\$.title','Forged')"),
      ('a position', 'UPDATE @positions SET rank=99 WHERE rank=1'),
      (
        'a missing row',
        'DELETE FROM @views WHERE rowid IN (SELECT max(rowid) FROM @views)',
      ),
    ]) {
      test('$what changed after an open read it', () async {
        final copy = await killedCopy('${root.path}/profile');
        final folderHere = LocalLogFolder(folder.location);
        final profile = await LocalProfileDatabase.open(copy);
        final history = await UnifiedHistory.open(
          folderHere,
          profile: profile,
          writer: LocalSettings.protectedValues(profile)['writer'] as String,
          textEngine: NativeTextEngine(libraryPath: library),
        );
        profile.database.execute(
          sql
              .replaceAll('@views', store.tables.views)
              .replaceAll('@positions', store.tables.positions),
        );
        final tasks = await TaskStore.openUnified(history);
        await tasks.close();
        await history.close();
        await profile.close();
        final next = await open(copy);
        expect(next.warmProjectionReuses, 0);
        expect(projection(next), projection(store));
        await next.close(sealCache: false);
      });
    }

    test('an order that differs', () async {
      final positions = store.tables.positions;
      store.db.execute(
        'CREATE TEMP TRIGGER fault AFTER INSERT ON main.$positions WHEN NEW.rank>5 '
        'BEGIN UPDATE $positions SET rank=99 WHERE id=NEW.id; END',
      );
      await add(store, 'Synthetic reorder');
      expect(proof(store), isNull);
      await expectRebuiltAndRight('${root.path}/profile');
    });

    test('rows that lost their guards', () async {
      final trigger =
          store.db
                  .select(
                    "SELECT name FROM sqlite_schema WHERE type='trigger' AND name LIKE '%views_proof_update'",
                  )
                  .single['name']
              as String;
      store.db.execute('DROP TRIGGER $trigger');
      forge();
      expect(proof(store), isNotNull);
      final copy = await killedCopy('${root.path}/profile');
      final next = await open(copy);
      expect(next.rows.map((r) => r['title']), isNot(contains('Forged')));
      await next.close(sealCache: false);
    });

    test('rows whose record differs from the history, or is missing', () async {
      final good = proof(store)!;
      final events = store.tables.events;
      for (final damage in [
        "UPDATE $events SET raw=raw||' ' WHERE seq=3",
        'DELETE FROM $events WHERE seq=3',
      ]) {
        final copy = await killedCopy('${root.path}/profile');
        final before = await open(copy);
        before.db.execute(damage);
        before.db.execute(
          "INSERT INTO profile_metadata SELECT 'app5.task.cache.${before.tables.events.split('_')[1]}',?",
          [good],
        );
        await before.close(sealCache: false);
        final next = await open(copy);
        expect(next.warmProjectionReuses, 0, reason: damage);
        expect(projection(next), projection(store), reason: damage);
        await next.close(sealCache: false);
      }
    });

    test('a proof of another workspace state or code', () async {
      final good = jsonDecode(proof(store)!) as Map<String, dynamic>;
      for (final change in <Map<String, dynamic>>[
        {'manifest': 'another'},
        {'native': false},
        {'generation': 8},
        {'events': 1},
        {
          'waiting': ['unknown'],
        },
      ]) {
        final copy = await killedCopy('${root.path}/profile');
        final before = await open(copy);
        before.db.execute(
          "UPDATE profile_metadata SET value=? WHERE key LIKE 'app5.task.cache.%'",
          [
            jsonEncode({...good, ...change}),
          ],
        );
        await before.close(sealCache: false);
        final next = await open(copy);
        expect(next.warmProjectionReuses, 0, reason: '$change');
        await next.close(sealCache: false);
      }
    });

    test('stored rows on which an open failed', () async {
      final copy = await killedCopy('${root.path}/profile');
      await expectLater(
        open(
          copy,
          now: () => '${StackTrace.current}'.contains('_stageUnifiedProjection')
              ? throw StateError('synthetic')
              : DateTime.now(),
        ),
        throwsStateError,
      );
      final next = await open(copy);
      expect(next.warmProjectionReuses, 0);
      expect(projection(next), projection(store));
      await next.close(sealCache: false);
    });

    test(
      'but a failure between Food and Media costs no rebuild, one after them does',
      () async {
        final copy = await killedCopy('${root.path}/profile');
        // A phase is reported when its part is done; after Media comes the date
        // migration, which reads Task rows again.
        for (final (part, reuses) in [('food', 1), ('media', 0)]) {
          var reached = false;
          final profile = await LocalProfileDatabase.open(copy);
          await expectLater(
            WorkspaceSession.open(
              LocalLogFolder(folder.location),
              profile: profile,
              writer:
                  LocalSettings.protectedValues(profile)['writer'] as String,
              textEngine: NativeTextEngine(libraryPath: library),
              onPhase: (name) {
                if (name != part) return;
                reached = true;
                throw StateError('synthetic');
              },
            ),
            throwsStateError,
          );
          await profile.close();
          expect(reached, isTrue);
          final next = await open(copy);
          expect(next.warmProjectionReuses, reuses, reason: part);
          await next.close(sealCache: false);
        }
      },
    );

    /// A profile that proves a wrong row, as a code fault might leave one.
    Future<String> wrongButProved() async {
      final good = proof(store)!;
      final key = store.db
          .select(
            "SELECT key FROM profile_metadata WHERE key LIKE 'app5.task.cache.%'",
          )
          .single['key'];
      final copy = await killedCopy('${root.path}/profile');
      final first = await open(copy);
      first.db.execute(
        "UPDATE ${first.tables.views} SET raw=json_set(raw,'\$.title','Forged') WHERE rowid IN (SELECT max(rowid) FROM ${first.tables.views})",
      );
      first.db.execute('INSERT INTO profile_metadata VALUES (?,?)', [
        key,
        good,
      ]);
      await first.close(sealCache: false);
      return copy;
    }

    for (final (how, leave)
        in <(String, Future<void> Function(TaskStore, String))>[
          ('killed', (s, _) => s.close(sealCache: false)),
          (
            'Home, then killed',
            (s, _) async {
              await s.sealWarmCaches();
              await s.close(sealCache: false);
            },
          ),
          ('closed', (s, _) => s.close()),
          (
            'another change, then closed',
            (s, _) async {
              await add(s, 'Synthetic later');
              await s.close();
            },
          ),
        ]) {
      test('stored rows that could not be shown; $how', () async {
        final copy = await wrongButProved();
        final first = await open(copy);
        expect(first.rows.map((r) => r['title']), contains('Forged'));
        await first.distrustStoredRows();
        await leave(first, copy);
        final next = await open(copy);
        expect(next.warmProjectionReuses, 0);
        expect(next.rows.map((r) => r['title']), isNot(contains('Forged')));
        // It built these rows itself: there is nothing to distrust.
        await next.distrustStoredRows();
        expect(proof(next), isNotNull);
        await next.close(sealCache: false);
      });
    }

    test('and the proof goes at the second try if the first one fails', () async {
      final copy = await wrongButProved();
      final first = await open(copy);
      first.db.execute(
        "CREATE TEMP TRIGGER no_delete BEFORE DELETE ON main.profile_metadata BEGIN SELECT RAISE(ABORT,'synthetic'); END",
      );
      await first.distrustStoredRows();
      expect(proof(first), isNotNull);
      first.db.execute('DROP TRIGGER temp.no_delete');
      await first.distrustStoredRows();
      expect(proof(first), isNull);
      await first.close(sealCache: false);
    });

    test('the same when the log was ahead of the database', () async {
      final copy = await wrongButProved();
      await add(store, 'Synthetic in the log only');
      final first = await open(copy);
      expect(first.warmProjectionReuses, 0);
      expect(first.rows.map((r) => r['title']), contains('Forged'));
      await first.distrustStoredRows();
      await first.close();
      final next = await open(copy);
      expect(next.rows.map((r) => r['title']), isNot(contains('Forged')));
      await next.close(sealCache: false);
    });
  });

  // Longer: START_PROOF_SEEDS=60 START_PROOF_OPS=120 flutter test …
  final seeds = int.parse(Platform.environment['START_PROOF_SEEDS'] ?? '4');
  final from = int.parse(Platform.environment['START_PROOF_FROM'] ?? '1');
  final ops = int.parse(Platform.environment['START_PROOF_OPS'] ?? '40');
  for (var seed = from; seed < from + seeds; seed++) {
    test(
      'random work on two devices, stopped after every step ($seed)',
      () async {
        final random = Random(seed);
        final baseline = random.nextBool();
        var profile = '${root.path}/a';
        var a = await create('a', sharedText: baseline);
        final b = await create('b', sharedText: baseline);
        await a.command(person, 'user.created', {'name': 'Synthetic Kim'});
        final done = <String>[];
        var checked = 0;

        Future<void> edit(TaskStore s) async {
          final tasks = [
            for (final row in s.rows)
              if (row['kind'] == 'task' && row['deleted'] != true)
                row['id'] as String,
          ];
          final k = random.nextInt(15);
          if (tasks.isEmpty || k < 2) {
            final id = const Uuid().v4();
            final data = {
              'title': 'Synthetic ${random.nextInt(999)}',
              'description': 'd',
              'assignee': person,
              if (random.nextBool())
                'schedule': {
                  'dueDate': '2030-05-10',
                  'recurrence': 'every day',
                },
            };
            if (baseline || random.nextBool()) {
              await s.createNativeFixtureTask(id, data);
            } else {
              await s.command(id, 'task.created', data);
            }
            return;
          }
          final task = tasks[random.nextInt(tasks.length)];
          if (k > 11) {
            await s.editNativeFixtureTask(task, switch (k) {
              12 => {'title': 'Synthetic title ${random.nextInt(99)}'},
              13 => {'description': 'Synthetic notes ${random.nextInt(99)}'},
              _ => {
                'schedule': {'dueDate': '2030-06-${10 + random.nextInt(9)}'},
              },
            });
            return;
          }
          if (k < 5) {
            await s.addChecklistItem(task, 'item ${random.nextInt(99)}');
          } else if (k < 8) {
            final event = await s.complete(
              task,
              localZoneId: 'UTC',
              completionInstant: DateTime.utc(2030, 5, 10 + random.nextInt(9)),
            );
            done.add(event.id);
          } else if (k == 8 && done.isNotEmpty) {
            await s.undoOperations([
              done.removeAt(random.nextInt(done.length)),
            ]);
          } else if (k == 9) {
            await s.command(task, 'task.deleted', {});
          } else if (k == 10) {
            final items = s.checklistItems(task);
            if (items.isNotEmpty) {
              await s.command(
                items.first['id'] as String,
                'checklist.itemEdited',
                {'completed': true},
              );
            }
          } else {
            await s.moveBefore(task, tasks[random.nextInt(tasks.length)]);
          }
        }

        for (var i = 0; i < ops; i++) {
          final k = random.nextInt(14);
          try {
            if (k < 6) {
              await edit(a);
            } else if (k < 9) {
              await b.refresh();
              await edit(b);
              if (random.nextBool()) await a.refresh();
            } else if (k == 9) {
              await a.refresh();
            } else if (k == 10) {
              // A change of the rows that is rolled back.
              a.profileDatabase!.transaction(() {
                a.db.execute('DELETE FROM ${a.tables.views}');
                throw const FormatException('synthetic');
              });
            } else if (k == 11) {
              folder.failBefore = const FileSystemException('synthetic');
              await edit(a);
            } else {
              final copy = await killedCopy(profile);
              await a.close(sealCache: k == 12);
              if (k == 13) profile = copy;
              a = await TaskStore.open(
                folder,
                profile,
                textEngine: NativeTextEngine(libraryPath: library),
              );
            }
          } on TestFailure {
            rethrow;
          } on SqliteException {
            rethrow; // Never a reason to refuse an action.
          } catch (_) {
            // Some random actions are refused; the state after them counts.
          }
          folder.failBefore = null;
          if (a.unified!.hasPending && random.nextBool()) {
            await a.unified!.recoverPrepared();
          }
          if (proof(a) == null) {
            // Only while an action waits for confirmation in the log.
            expect(a.unified!.hasPending, isTrue, reason: 'seed $seed $i:$k');
            continue;
          }
          checked++;
          await expectFastAndRight(profile, reason: 'seed $seed step $i:$k');
        }
        expect(checked, greaterThan(ops ~/ 2));
        await a.close(sealCache: false);
        await b.close(sealCache: false);
      },
      timeout: const Timeout(Duration(minutes: 20)),
    );
  }
}
