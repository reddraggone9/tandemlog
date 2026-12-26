import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';
import 'package:tandemlog/text/native_text_engine.dart';
import 'package:uuid/uuid.dart';

import '../integration_test/native_text_fixtures.dart';

/// Android stops backgrounded apps without a clean close. The history store
/// is current after every commit; the Task projection witness is kept by a
/// start that got its lists on screen, and sealed again when the app is idle
/// after a change, when it is backgrounded and when it closes. A write
/// invalidates only the witness: until the next seal the history still reopens
/// from the store, the Task rows strictly.
void main() {
  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('warm-reseal-');
    addTearDown(() => root.delete(recursive: true));
  });

  /// The profile as a stopped process leaves it: copied while still open.
  Future<String> killedCopy(String profile, String name) async {
    final target = Directory('${root.path}/$name');
    await target.create();
    await for (final entry in Directory(profile).list()) {
      if (entry is File) {
        await entry.copy('${target.path}/${entry.uri.pathSegments.last}');
      }
    }
    return target.path;
  }

  Future<TaskStore> reopen(LocalLogFolder folder, String profile) =>
      TaskStore.open(
        folder,
        profile,
        textEngine: NativeTextEngine(
          libraryPath: Platform.environment['TANDEMLOG_TEXT_LIBRARY'],
        ),
      );

  test('a sealed, then stopped, process reopens warm', () async {
    final data = await Directory('${root.path}/data').create();
    final folder = LocalLogFolder(data.path);
    final person = const Uuid().v4();
    final store = await openNativeFixtureStore(
      folder,
      '${root.path}/profile',
      nativeLibraryPath: Platform.environment['TANDEMLOG_TEXT_LIBRARY'],
    );
    await store.command(person, 'user.created', {'name': 'Synthetic Kim'});
    for (var i = 0; i < 5; i++) {
      await store.createNativeFixtureTask(const Uuid().v4(), {
        'title': 'Synthetic chore $i',
        'description': '',
        'assignee': person,
      });
    }
    final rows = jsonEncode(store.rows);

    // Without a seal, a stopped process rebuilds the Task rows strictly but
    // still reads its history from the store.
    final unsealed = await reopen(
      folder,
      await killedCopy('${root.path}/profile', 'unsealed'),
    );
    expect(jsonEncode(unsealed.rows), rows);
    expect(unsealed.warmProjectionReuses, 0);
    expect(unsealed.unified!.decodedCacheReuses, greaterThan(0));
    expect(unsealed.unified!.decodedRecords, 0);
    await unsealed.close(sealCache: false);

    await store.sealWarmCaches();
    final sealed = await reopen(
      folder,
      await killedCopy('${root.path}/profile', 'sealed'),
    );
    expect(jsonEncode(sealed.rows), rows);
    expect(sealed.warmProjectionReuses, 1);
    expect(sealed.unified!.decodedCacheReuses, greaterThan(0));
    await sealed.close(sealCache: false);

    // A write after the seal makes the Task witness stale: correct rows,
    // strict Task rebuild, history still from the store.
    await store.createNativeFixtureTask(const Uuid().v4(), {
      'title': 'Synthetic after the seal',
      'description': '',
      'assignee': person,
    });
    final after = jsonEncode(store.rows);
    final stale = await reopen(
      folder,
      await killedCopy('${root.path}/profile', 'stale'),
    );
    expect(jsonEncode(stale.rows), after);
    expect(stale.warmProjectionReuses, 0);
    expect(stale.unified!.decodedRecords, 0);
    await stale.close(sealCache: false);
    await store.close();
  });

  // A real household history passed 4 MB in November 2026, and the old decoded-history
  // blob's size estimate then skipped it silently. The store has no cap
  // beyond the log limits: twice the phone's history still reopens warm.
  test('a history twice the phone copy still reopens warm', () async {
    final data = await Directory('${root.path}/data').create();
    final folder = LocalLogFolder(data.path);
    final person = const Uuid().v4();
    final store = await openNativeFixtureStore(
      folder,
      '${root.path}/profile',
      nativeLibraryPath: Platform.environment['TANDEMLOG_TEXT_LIBRARY'],
    );
    await store.command(person, 'user.created', {'name': 'Synthetic Kim'});
    var bytes = 0;
    for (var i = 0; bytes <= 2 * 4300 * 1024; i++) {
      await store.createNativeFixtureTask(const Uuid().v4(), {
        'title': 'Synthetic chore $i',
        'description': List.generate(
          300,
          (j) => 'step ${i * 300 + j} of a checklist',
        ).join('\n'),
        'assignee': person,
      });
      if (i % 25 == 24) {
        bytes = 0;
        await for (final file in data.list()) {
          if (file is File) bytes += await file.length();
        }
      }
    }
    final records = store.unified!.snapshot.records.length;
    final rows = jsonEncode(store.rows);

    await store.sealWarmCaches();
    final sealed = await reopen(
      folder,
      await killedCopy('${root.path}/profile', 'sealed'),
    );
    expect(jsonEncode(sealed.rows), rows);
    expect(sealed.warmProjectionReuses, 1);
    expect(sealed.unified!.decodedCacheReuses, records);
    expect(sealed.unified!.decodedRecords, 0);
    await sealed.close(sealCache: false);

    await store.createNativeFixtureTask(const Uuid().v4(), {
      'title': 'Synthetic after the seal',
      'description': '',
      'assignee': person,
    });
    final after = jsonEncode(store.rows);
    final stale = await reopen(
      folder,
      await killedCopy('${root.path}/profile', 'stale'),
    );
    expect(jsonEncode(stale.rows), after);
    expect(stale.warmProjectionReuses, 0);
    expect(stale.unified!.decodedCacheReuses, records + 1);
    expect(stale.unified!.decodedRecords, 0);
    await stale.close(sealCache: false);
    await store.close();
  }, timeout: const Timeout(Duration(minutes: 6)));

  group('an app stopped in front', () {
    late LocalLogFolder folder;
    late TaskStore store;
    late String person;
    Future<void> add(String title) => store.createNativeFixtureTask(
      const Uuid().v4(),
      {'title': title, 'description': '', 'assignee': person},
    );
    var copies = 0;
    Future<TaskStore> killed() async => reopen(
      folder,
      await killedCopy('${root.path}/profile', 'killed${copies++}'),
    );

    setUp(() async {
      folder = LocalLogFolder(
        (await Directory('${root.path}/data').create()).path,
      );
      person = const Uuid().v4();
      final first = store = await openNativeFixtureStore(
        folder,
        '${root.path}/profile',
        nativeLibraryPath: Platform.environment['TANDEMLOG_TEXT_LIBRARY'],
      );
      await store.command(person, 'user.created', {'name': 'Synthetic Kim'});
      for (var i = 0; i < 5; i++) {
        await add('Synthetic chore $i');
      }
      await first.close();
      store = await reopen(folder, '${root.path}/profile');
      expect(store.warmProjectionReuses, 1);
      addTearDown(() => store.close());
    });

    test('before its lists are shown: the next start is strict', () async {
      final next = await killed();
      expect(next.warmProjectionReuses, 0);
      expect(jsonEncode(next.rows), jsonEncode(store.rows));
      await next.close(sealCache: false);
    });

    test(
      'after that: the next start is warm, and so is the one after',
      () async {
        expect(await store.keepWarmProof(), isTrue);
        for (var i = 0; i < 2; i++) {
          final next = await killed();
          expect(next.warmProjectionReuses, 1);
          expect(jsonEncode(next.rows), jsonEncode(store.rows));
          await next.close(sealCache: false);
        }
        // Kept once; there is nothing left to unmark.
        expect(await store.keepWarmProof(), isFalse);
      },
    );

    test('a change before the proof is kept leaves none to keep', () async {
      await add('Synthetic early change');
      expect(await store.keepWarmProof(), isFalse);
      final next = await killed();
      expect(next.warmProjectionReuses, 0);
      expect(jsonEncode(next.rows), jsonEncode(store.rows));
      await next.close(sealCache: false);
    });

    test('a change after it is strict until sealed again', () async {
      expect(await store.keepWarmProof(), isTrue);
      await add('Synthetic change');
      final stale = await killed();
      expect(stale.warmProjectionReuses, 0);
      expect(jsonEncode(stale.rows), jsonEncode(store.rows));
      await stale.close(sealCache: false);
      expect(await store.sealWarmCachesInSteps(), isTrue);
      final next = await killed();
      expect(next.warmProjectionReuses, 1);
      expect(jsonEncode(next.rows), jsonEncode(store.rows));
      await next.close(sealCache: false);
    });

    test('a change while sealing in steps ends that seal', () async {
      await add('Synthetic change');
      final sealing = store.sealWarmCachesInSteps();
      await add('Synthetic change meanwhile');
      expect(await sealing, isFalse);
      final stale = await killed();
      expect(stale.warmProjectionReuses, 0);
      expect(jsonEncode(stale.rows), jsonEncode(store.rows));
      await stale.close(sealCache: false);
      expect(await store.sealWarmCachesInSteps(), isTrue);
      expect(await store.sealWarmCachesInSteps(), isTrue); // Already sealed.
    });

    test('stopped between two steps, the half-done seal is no proof', () async {
      await add('Synthetic change');
      final steps = store.unified!.taskProjectionSealSteps(store);
      var more = steps.moveNext();
      while (more && steps.current) {
        final next = await killed();
        expect(next.warmProjectionReuses, 0);
        await next.close(sealCache: false);
        more = steps.moveNext();
      }
      expect(more, isTrue, reason: 'ends with the seal');
      final next = await killed();
      expect(next.warmProjectionReuses, 1);
      await next.close(sealCache: false);
    });

    test('a row changed after any one step ends that seal', () async {
      await add('Synthetic change');
      final views = store.tables.views;
      for (var cut = 1; ; cut++) {
        final steps = store.unified!.taskProjectionSealSteps(store);
        var done = 0, sealed = false;
        while (steps.moveNext()) {
          if (sealed = !steps.current) break;
          if (++done == cut) store.db.execute("UPDATE $views SET raw=raw||' '");
        }
        if (done < cut) {
          expect(sealed, isTrue, reason: 'undisturbed it seals');
          expect(cut, greaterThan(9), reason: 'a step per guarded table');
          break;
        }
        expect(sealed, isFalse, reason: 'changed after step $cut');
        store.db.execute('UPDATE $views SET raw=rtrim(raw)');
      }
    });

    test('rows changed behind the app are never sealed in steps', () async {
      await add('Synthetic change');
      store.db.execute(
        "UPDATE ${store.tables.views} SET raw=json_set(raw,'\$.title','x') WHERE rowid IN (SELECT rowid FROM ${store.tables.views} LIMIT 1)",
      );
      expect(await store.sealWarmCachesInSteps(), isFalse);
      final next = await killed();
      expect(next.warmProjectionReuses, 0);
      await next.close(sealCache: false);
    });
  });
}
