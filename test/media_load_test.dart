// The history store keeps a Media action as bytes until something reads it
// (design/history-store.md "Media rows"); MediaStore.load brings Media after
// the start. Whatever the order of events, what is shown equals a strict
// read of the logs.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_notes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/media_store.dart';
import 'package:tandemlog/storage/history_store.dart';
import 'package:tandemlog/storage/local_profile_database.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';
import 'package:tandemlog/storage/unified_record.dart';

import 'support/media_ops.dart';

const installation = '00000000-0000-4000-8000-000000000001';
const peerDevice = '00000000-0000-4000-8000-000000000002';
const today = '2026-12-10';

String snap(MediaState s) => jsonEncode({
  'entries': [
    for (final e
        in s.entries.values.toList()..sort((a, b) => a.id.compareTo(b.id)))
      e.toJson(),
  ],
  'lists': [for (final l in s.lists) l.toJson()],
  'runs': [for (final r in s.runs) r.toJson()],
});

class Opened {
  Opened(this.profile, this.tasks, this.media);
  final LocalProfileDatabase profile;
  final TaskStore tasks;
  final MediaStore media;
  Future<void> close() async {
    await media.close();
    await tasks.close(sealCache: false);
    await profile.close();
  }
}

void main() {
  late Directory root;
  late LocalLogFolder folder;
  final alpha = uid(0xa1), beta = uid(0xb1), shelf = uid(0x11);

  Future<Opened> open(
    String name, {
    bool create = false,
    StoreDecodeMemo? memo,
    String writer = installation,
  }) async {
    final profile = await LocalProfileDatabase.open('${root.path}/$name');
    final tasks = await TaskStore.open(
      folder,
      profile.root,
      profileDatabase: profile,
      writerIdentity: writer,
      textEngine: mediaTestEngine,
      storeMemo: memo,
    );
    if (create) await folder.create('$installation.applog', Uint8List(0));
    await tasks.refresh();
    return Opened(profile, tasks, await MediaStore.openUnified(tasks.unified!));
  }

  void tamper(String profile, void Function(Database db, String records) edit) {
    final db = sqlite3.open('${root.path}/$profile/local.sqlite');
    try {
      edit(
        db,
        db
                .select(
                  "SELECT name FROM sqlite_schema WHERE type='table' AND name GLOB 'history_*_records'",
                )
                .single['name']
            as String,
      );
    } finally {
      db.close();
    }
  }

  /// A strict open on a new profile is the oracle.
  var oracles = 0;
  Future<T> strict<T>(T Function(Opened o) read) async {
    final o = await open('oracle${oracles++}');
    expect(o.tasks.unified!.decodedCacheReuses, 0);
    final result = read(o);
    await o.close();
    return result;
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('media-load-');
    final data = await Directory('${root.path}/data').create();
    folder = LocalLogFolder(data.path);
    final o = await open('p', create: true);
    await o.media.apply(
      (s) => [
        addEntryChange(id: alpha, title: 'Alpha ☃'),
        addEntryChange(id: beta, title: 'Beta'),
        createListChange(id: shelf, name: 'Shelf'),
      ],
    );
    await o.media.apply((s) => [MediaOps.notes(s, alpha, 'First.\nSecond ☃.')]);
    await o.media.apply(
      (s) => [
        listChange(shelf, values: {'name': 'Shelf 2'}),
      ],
    );
    await o.media.apply(
      (s) => [
        editEntryChange(s, beta, values: {'title': 'Beta 2'})!,
      ],
    );
    await o.close();
  });
  tearDown(() => root.delete(recursive: true));

  List<UnifiedRecord> mediaActions(Opened o) => [
    for (final r in o.tasks.unified!.snapshot.records)
      if (r.effects.any((e) => e.isMedia)) r,
  ];

  test('a warm open decodes no Media, and knows its identities', () async {
    List<Object?> identity(UnifiedRecord r) => [
      r.recordId,
      r.hash,
      r.historical,
      r.provenance,
      for (final e in r.effects) ...[
        e.kind, e.key, e.id, e.space, e.writer, e.sequence, '${e.clock.value}',
        e.author, e.integrityHash, e.semanticHash, e.previousHash, e.isData, //
      ],
    ];
    List<Object?> content(UnifiedRecord r) => [
      r.encode(),
      jsonEncode(r.expandedJson()),
      for (final e in r.effects) e.validationDigest,
    ];
    final (ids, contents, state) = await strict(
      (o) => (
        mediaActions(o).map(identity).toList(),
        mediaActions(o).map(content).toList(),
        snap(o.media.state),
      ),
    );
    final o = await open('p');
    final actions = mediaActions(o);
    expect(actions, hasLength(4));
    expect(actions.map((r) => r.storedMedia), everyElement(isNotNull));
    expect(actions.map(identity).toList(), ids);
    expect(o.tasks.unified!.decodedRecords, 0);
    expect(o.media.loaded, isFalse);
    expect(o.media.loadStarted, isFalse);
    expect(actions.map((r) => r.storedMedia!.isDecoded), everyElement(isFalse));
    expect(o.media.folds, 0);
    await o.media.load();
    expect(o.media.loaded, isTrue);
    expect(o.media.folds, 1);
    expect(snap(o.media.state), state);
    expect(actions.map(content).toList(), contents);
    expect(
      identical(o.media.records.first, actions.first.effects.first.media),
      isTrue,
      reason: 'one copy',
    );
    await o.close();
  });

  test('the first reader gets complete data without a load', () async {
    final expected = await strict((o) => snap(o.media.state));
    final o = await open('p');
    expect(snap(o.media.state), expected);
    expect(o.media.loaded, isTrue);
    await o.media.load();
    expect(o.media.folds, 1);
    await o.close();
  });

  test('a write right after the open is planned against all Media', () async {
    final o = await open('p');
    await o.media.apply((s) {
      expect(s.entries[beta]!.title, 'Beta 2');
      expect(s.list(shelf)!.name, 'Shelf 2');
      return [
        editEntryChange(s, beta, values: {'title': 'Beta 3'})!,
      ];
    });
    expect(o.media.state.entries[beta]!.title, 'Beta 3');
    expect(snap(o.media.state), await strict((o) => snap(o.media.state)));
    await o.close();
  });

  test('a write, a refresh and an Undo while Media loads', () async {
    final o = await open('p');
    final loading = o.media.load();
    final written = o.media.apply(
      (s) => [
        editEntryChange(
          s,
          alpha,
          values: {'title': '${s.entries[alpha]!.title}!'},
        )!,
      ],
    );
    final refreshed = o.media.refresh();
    await Future.wait([loading, written, refreshed]);
    expect(o.media.state.entries[alpha]!.title, 'Alpha ☃!');
    await o.media.undo(await written);
    expect(o.media.state.entries[alpha]!.title, 'Alpha ☃');
    expect(snap(o.media.state), await strict((o) => snap(o.media.state)));
    await o.close();
  });

  test('closing while Media loads ends quietly', () async {
    final o = await open('p');
    final loading = o.media.load();
    await o.close();
    await loading;
    expect(o.media.loaded, isFalse);
    await o.media.load();
  });

  test('a workspace reopened in the same process loads aside again', () async {
    final memo = StoreDecodeMemo();
    final first = await open('p', memo: memo);
    await first.media.load();
    final expected = snap(first.media.state);
    await first.close();
    final again = await open('p', memo: memo);
    expect(again.tasks.unified!.storeRowsDecoded, 0);
    expect(again.media.loaded, isFalse);
    await again.media.load();
    expect(snap(again.media.state), expected);
    await again.close();
  });

  // Never the writer's newest row: the open compares that one with the log.
  void damageLine(Database db, String t) {
    db.execute(
      "UPDATE $t SET raw=replace(raw,'\"ops\"','\"opz\"') WHERE seq=(SELECT min(seq) FROM $t WHERE substr(typed,1,1)='M')",
    );
    expect(db.updatedRows, 1);
  }

  test('a damaged line: the load reads the logs again and repairs', () async {
    final expected = await strict((o) => snap(o.media.state));
    tamper('p', damageLine);
    final memo = StoreDecodeMemo();
    final o = await open('p', memo: memo);
    await o.media.load();
    expect(snap(o.media.state), expected);
    await o.close();
    final again = await open('p', memo: memo);
    expect(again.tasks.unified!.decodedRecords, 0, reason: 'repaired');
    await again.media.load();
    expect(snap(again.media.state), expected);
    await again.close();
  });

  test('a damaged line and a reader that can not wait: the next open '
      'repairs', () async {
    final expected = await strict((o) => snap(o.media.state));
    tamper('p', damageLine);
    final o = await open('p');
    expect(() => o.media.state, throwsA(anything));
    await o.close();
    final again = await open('p');
    expect(again.tasks.unified!.decodedCacheReuses, 0);
    expect(snap(again.media.state), expected);
    await again.close();
  });

  test('a damaged line is not written back when a peer record arrives after '
      'a reader failed on it', () async {
    tamper('p', damageLine);
    final o = await open('p');
    expect(() => o.media.state, throwsA(anything));
    final peer = await open('peer', writer: peerDevice);
    await peer.media.apply(
      (s) => [addEntryChange(id: uid(0xc1), title: 'Gamma')],
    );
    await peer.close();
    await o.tasks.refresh();
    expect(o.media.state.entries[uid(0xc1)]!.title, 'Gamma');
    await o.close();
    final again = await open('p');
    expect(again.tasks.unified!.decodedRecords, 0, reason: 'repaired');
    expect(again.media.state.entries, hasLength(3));
    await again.close();
  });

  test('notes that diverged show merged through the load itself', () async {
    final main = folder;
    final other = await Directory('${root.path}/data2').create();
    for (final f in Directory(main.location).listSync().whereType<File>()) {
      f.copySync('${other.path}/${f.uri.pathSegments.last}');
    }
    folder = LocalLogFolder(other.path);
    final peer = await open('peer', writer: peerDevice);
    await peer.media.apply(
      (s) => [MediaOps.notes(s, alpha, 'First.\nSecond ☃.\nDana last.')],
    );
    await peer.close();
    folder = main;
    final o = await open('p');
    await o.media.apply(
      (s) => [MediaOps.notes(s, alpha, 'Kim first.\nFirst.\nSecond ☃.')],
    );
    await o.close();
    File(
      '${other.path}/$peerDevice.applog',
    ).copySync('${main.location}/$peerDevice.applog');
    await (await open('p')).close(); // Takes the peer's record in.
    final warm = await open('p');
    expect(
      mediaActions(warm).map((r) => r.storedMedia),
      everyElement(isNotNull),
    );
    await warm.media.load();
    expect(
      warm.media.state.entries[alpha]!.notesText,
      'Kim first.\nFirst.\nSecond ☃.\nDana last.',
    );
    await warm.close();
  });

  test('a line that decodes but makes no sense is damage too', () async {
    final expected = await strict((o) => snap(o.media.state));
    void nonsense(Database db, String t) {
      db.execute(
        "UPDATE $t SET raw=replace(raw,'\"members\":[]','\"members\":11') WHERE seq=(SELECT min(seq) FROM $t WHERE substr(typed,1,1)='M')",
      );
      expect(db.updatedRows, 1);
      expect(
        db.select("SELECT 1 FROM $t WHERE instr(raw,'\"members\":11')"),
        isNotEmpty,
      );
    }

    tamper('p', nonsense);
    final o = await open('p');
    await o.media.load();
    expect(snap(o.media.state), expected);
    await o.close();
    tamper('p', nonsense);
    final sync = await open('p');
    expect(() => sync.media.state, throwsA(anything));
    await sync.close();
    final again = await open('p');
    expect(snap(again.media.state), expected);
    await again.close();
  });

  test('after a failed read the same store shows everything or fails', () async {
    // Gamma is in the damaged action's line and never edited later, so nothing
    // rebuilds it by chance.
    final gamma = uid(0xd1);
    final first = await open('p');
    await first.media.apply(
      (s) => [
        addEntryChange(id: gamma, title: 'Gamma'),
        createListChange(id: uid(0x12), name: 'Loose'),
      ],
    );
    await first.media.apply(
      (s) => [
        editEntryChange(s, beta, values: {'title': 'Beta 4'})!,
      ],
    );
    await first.close();
    final expected = await strict((o) => snap(o.media.state));
    for (final next in ['load', 'refresh', 'read']) {
      tamper('p', (db, t) {
        db.execute(
          "UPDATE $t SET raw=replace(raw,'\"members\":[]','\"members\":11') WHERE instr(raw,'Loose')",
        );
        expect(db.updatedRows, 1);
      });
      final o = await open('p');
      expect(() => o.media.state, throwsA(anything), reason: next);
      if (next == 'read') {
        expect(() => o.media.state, throwsA(anything));
        expect(o.media.loaded, isFalse);
      }
      if (next == 'refresh') await o.tasks.refresh();
      await o.media.load();
      expect(snap(o.media.state), expected, reason: next);
      await o.close();
    }
  });

  test('diverged notes that the engine rejects are damage too', () async {
    // The other isolate has no engine and folds them; only the merge fails.
    final main = folder;
    final other = await Directory('${root.path}/data3').create();
    for (final f in Directory(main.location).listSync().whereType<File>()) {
      f.copySync('${other.path}/${f.uri.pathSegments.last}');
    }
    folder = LocalLogFolder(other.path);
    final peer = await open('peer', writer: peerDevice);
    await peer.media.apply(
      (s) => [MediaOps.notes(s, alpha, 'First.\nSecond ☃.\nDana last.')],
    );
    await peer.close();
    folder = main;
    final o = await open('p');
    await o.media.apply(
      (s) => [MediaOps.notes(s, alpha, 'Kim first.\nFirst.\nSecond ☃.')],
    );
    await o.media.apply(
      (s) => [
        editEntryChange(s, beta, values: {'title': 'Beta 5'})!,
      ],
    );
    await o.close();
    File(
      '${other.path}/$peerDevice.applog',
    ).copySync('${main.location}/$peerDevice.applog');
    await (await open('p')).close();
    final expected = await strict((o) => snap(o.media.state));
    tamper('p', (db, t) {
      final row = db
          .select("SELECT writer,seq,raw FROM $t WHERE instr(raw,'Kim first.')")
          .single;
      final raw = row['raw'] as String;
      // Same length, still Base64.
      final broken = raw.replaceFirstMapped(
        RegExp(r'("update":")([^"]+)'),
        (m) => '${m[1]}${'/' * 8}${m[2]!.substring(8)}',
      );
      expect(broken, isNot(raw));
      db.execute('UPDATE $t SET raw=? WHERE writer=? AND seq=?', [
        broken,
        row['writer'],
        row['seq'],
      ]);
    });
    final damaged = await open('p');
    expect(damaged.tasks.unified!.decodedRecords, 0);
    await damaged.media.load();
    expect(snap(damaged.media.state), expected);
    await damaged.close();
  });

  test('an audit that is owed stays owed when a refresh fails', () async {
    final expected = await strict((o) => snap(o.media.state));
    tamper('p', damageLine);
    final o = await open('p');
    expect(() => o.media.state, throwsA(anything));
    // Not the log: a changed one is read again whole, owed or not.
    final manifest = File('${folder.location}/tandemlog-space.json');
    final good = manifest.readAsBytesSync();
    manifest.writeAsStringSync('{');
    await expectLater(o.tasks.refresh(), throwsA(anything));
    manifest.writeAsBytesSync(good);
    await o.tasks.refresh();
    expect(snap(o.media.state), expected);
    await o.close();
  });

  test('a reader fails on a damaged line while a refresh runs', () async {
    tamper('p', damageLine);
    final o = await open('p');
    final peer = await open('peer', writer: peerDevice);
    await peer.media.apply(
      (s) => [addEntryChange(id: uid(0xc1), title: 'Gamma')],
    );
    await peer.close();
    final refreshing = o.tasks.refresh();
    await Future<void>.delayed(Duration.zero);
    expect(() => o.media.state, throwsA(anything));
    await refreshing;
    await o.close();
    final again = await open('p');
    expect(again.media.state.entries, hasLength(3));
    await again.close();
  });

  test('a damaged header is never trusted: the open is strict', () async {
    final expected = await strict((o) => snap(o.media.state));
    for (final damage in [
      "typed='M'",
      "typed='M{}'||char(10)",
      "typed=substr(typed,1,length(typed)-1)",
      "typed=replace(typed,'\"media\":[','\"media\":[7,')",
      "start_offset=start_offset+100000",
    ]) {
      tamper('p', (db, t) {
        db.execute(
          "UPDATE $t SET $damage WHERE seq=(SELECT min(seq) FROM $t WHERE substr(typed,1,1)='M')",
        );
        expect(db.updatedRows, 1, reason: damage);
      });
      final o = await open('p');
      expect(o.tasks.unified!.decodedCacheReuses, 0, reason: damage);
      expect(snap(o.media.state), expected, reason: damage);
      await o.close();
    }
  });

  test('notes that diverged show merged after a load', () {
    final ops = MediaOps(today: today);
    final id = ops.add('Gamma');
    ops.setNotes(id, 'Base line.');
    final base = ops.state;
    for (final (writer, text) in [
      (writerA, 'Kim first.\nBase line.'),
      (writerB, 'Base line.\nDana last.'),
    ]) {
      ops.apply(
        (_) => mediaNotesChanges(
          mediaTestEngine,
          MediaNotesBase.entry(base, id),
          text,
          list: false,
        ),
        writer: writer,
      );
    }
    final merge = mediaNotesMerge(mediaTestEngine);
    final whole = MediaProjection(mergeNotes: merge)
      ..update(ops.all, today: today);
    final aside = MediaProjection()..update(ops.all, today: today);
    expect(snap(aside.state), isNot(snap(whole.state)));
    aside.adoptNotesMerge(merge, today: today);
    expect(snap(aside.state), snap(whole.state));
    expect(aside.state.entries[id]!.notesText, contains('Kim first.'));
    expect(aside.state.entries[id]!.notesText, contains('Dana last.'));
  });

  testWidgets('a page waits for the load, shows a failure and tries again', (
    tester,
  ) async {
    // The page starts the load itself, so its steps need both real time
    // (isolates) and pumps (this zone's microtasks).
    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 1000 && !done(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        // With a duration: a long read yields through timers of this zone.
        await tester.pump(const Duration(milliseconds: 5));
      }
      expect(done(), isTrue);
    }

    Future<void> closed(Opened o) async {
      var done = false;
      unawaited(o.close().then((_) => done = true));
      await until(() => done);
    }

    final o = (await tester.runAsync(() => open('p')))!;
    Widget page() => MaterialApp(
      home: Scaffold(
        body: MediaStoreBuilder(
          store: o.media,
          loading: (context, error, retry) =>
              MediaLoadingPage(error: error, onRetry: retry),
          builder: (context, state) => Text('${state.entries.length} entries'),
        ),
      ),
    );
    await tester.pumpWidget(page());
    expect(find.byType(MediaLoadingPage), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    expect(o.media.loaded, isFalse);
    await until(() => o.media.loaded);
    await tester.pump();
    expect(find.text('2 entries'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await closed(o);

    // The stored line and the log are both unreadable.
    tamper('p', damageLine);
    final broken = (await tester.runAsync(() => open('p')))!;
    final log = File('${folder.location}/$installation.applog');
    final good = log.readAsBytesSync();
    log.writeAsBytesSync([...good]..[10] = 0);
    Widget brokenPage() => MaterialApp(
      home: Scaffold(
        body: MediaStoreBuilder(
          store: broken.media,
          loading: (context, error, retry) =>
              MediaLoadingPage(error: error, onRetry: retry),
          builder: (context, state) => Text('${state.entries.length} entries'),
        ),
      ),
    );
    await tester.pumpWidget(brokenPage());
    await until(() => find.text('Try again').evaluate().isNotEmpty);
    expect(find.textContaining("Media can't be read"), findsOneWidget);
    log.writeAsBytesSync(good);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(find.text('Try again'), findsNothing);
    await until(() => broken.media.loaded);
    await tester.pump();
    expect(find.text('2 entries'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await closed(broken);
  });
}
