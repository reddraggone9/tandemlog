import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/domain/event_chain.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';
import 'package:uuid/uuid.dart';

import '../integration_test/native_text_fixtures.dart';

/// Stored Task rows are reused by the next start, also by a newer app. If the
/// code now projects the same records to other rows, that start would show the
/// old ones: bump `TaskSemanticValidator._proofGeneration` (each device then
/// rebuilds its rows once) and update both numbers here.
void main() {
  test('the same records project to the rows of proof generation 7', () async {
    final root = await Directory.systemTemp.createTemp('projection-rows-');
    addTearDown(() => root.delete(recursive: true));
    final folder = LocalLogFolder(
      (await Directory('${root.path}/data').create()).path,
    );
    // Moves at every look at the clock, so an action that looks once less
    // changes the hash below without changing how rows are computed: compare
    // the rows with the stamps left out before bumping the generation.
    var tick = DateTime.utc(2030, 5, 1);
    final store = await openNativeFixtureStore(
      folder,
      '${root.path}/profile',
      now: () => tick = tick.add(const Duration(seconds: 1)),
      nativeLibraryPath: Platform.environment['TANDEMLOG_TEXT_LIBRARY'],
    );
    addTearDown(store.close);
    final person = const Uuid().v4();
    await store.command(person, 'user.created', {'name': 'Synthetic Kim'});
    Future<String> add(String title, [Map<String, dynamic>? schedule]) async {
      final id = const Uuid().v4();
      await store.createNativeFixtureTask(id, {
        'title': title,
        'description': 'Notes of $title',
        'assignee': person,
        'schedule': ?schedule,
      });
      return id;
    }

    final daily = await add('A daily', {
      'dueDate': '2030-05-10',
      'recurrence': 'every day',
    });
    final plain = await add('B plain');
    final gone = await add('C deleted');
    final moved = await add('D moved');
    final undone = await add('E undone');
    await store.addChecklistItem(daily, 'a step');
    await store.addChecklistItem(plain, 'another step');
    await store.editNativeFixtureTask(plain, {
      'title': 'B plain, edited',
      'description': 'Other notes',
    });
    await store.complete(
      daily,
      localZoneId: 'UTC',
      completionInstant: DateTime.utc(2030, 5, 10, 9),
    );
    final done = await store.complete(
      undone,
      localZoneId: 'UTC',
      completionInstant: DateTime.utc(2030, 5, 10, 10),
    );
    await store.undoOperations([done.id]);
    await store.command(gone, 'task.deleted', {});
    await store.moveBefore(moved, plain);

    final t = store.tables;
    final views = [
      for (final row in store.db.select(
        'SELECT v.raw, p.rank FROM ${t.views} v LEFT JOIN ${t.positions} p ON p.id=v.id',
      ))
        (
          jsonDecode(row['raw'] as String) as Map<String, dynamic>,
          row['rank'] as int?,
        ),
    ];
    String key((Map<String, dynamic>, int?) v) => [
      '${v.$2 ?? 99}'.padLeft(3, '0'),
      for (final k in ['kind', 'title', 'name', 'completed', 'order']) v.$1[k],
    ].join(' ');
    views.sort((a, b) => key(a).compareTo(key(b)));
    // Ids and what is derived from them are random: number them as they come.
    final seen = <String, String>{};
    final rows = views
        .map((v) => '${v.$2} ${canonicalDataJson(v.$1)}')
        .join('\n')
        .replaceAllMapped(
          RegExp(
            r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|\b[0-9a-f]{64}\b',
          ),
          (m) => seen[m[0]!] ??= '#${seen.length}',
        );
    expect(
      jsonDecode(
        store.db
                .select(
                  "SELECT value FROM profile_metadata WHERE key LIKE 'app5.task.cache.%'",
                )
                .single['value']
            as String,
      )['generation'],
      7,
    );
    expect(
      sha256.convert(utf8.encode(rows)).toString(),
      '887ddc932cb2182c96dc9daebc2f5a94dee4363cdc1c7610f5e6204c3703094c',
      reason: 'Projected rows changed; see the top of this file.\n$rows',
    );
  });
}
