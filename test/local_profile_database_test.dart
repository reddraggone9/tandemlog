import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:tandemlog/storage/local_profile_database.dart';
import 'package:tandemlog/storage/profile_lock.dart';
import 'package:tandemlog/storage/scratch_database.dart';

void main() {
  late Directory root;
  LocalProfileDatabase? profile;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('tandemlog-db-proof-');
  });
  tearDown(() async {
    await profile?.close();
    profile = null;
    await root.delete(recursive: true);
  });

  test('idle checkpoints: after a quiet spell, never inside a transaction, '
      'none after close (rc.8)', () async {
    final profile = await LocalProfileDatabase.open(
      root.path,
      idleCheckpoint: const Duration(milliseconds: 50),
    );
    expect(
      profile.database.select('PRAGMA wal_autocheckpoint').single.values.single,
      LocalProfileDatabase.idleCheckpointBackstopPages,
    );
    profile.transaction(
      () => profile.database.execute('CREATE TABLE idle_probe (v TEXT)'),
    );
    for (var i = 0; i < 20; i++) {
      profile.transaction(
        () => profile.database.execute('INSERT INTO idle_probe VALUES (?)', [
          'x' * 4000,
        ]),
      );
    }
    final wal = File('${profile.root}/${LocalProfileDatabase.fileName}-wal');
    expect(wal.lengthSync(), greaterThan(0));
    expect(profile.idleCheckpoints, 0, reason: 'not while writing');
    // Writes keep pushing it back.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    profile.transaction(
      () => profile.database.execute("INSERT INTO idle_probe VALUES ('y')"),
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(profile.idleCheckpoints, 0);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(profile.idleCheckpoints, 1);
    // Everything is in the main file: a PASSIVE checkpoint now has nothing
    // left to copy.
    final r = profile.database
        .select('PRAGMA wal_checkpoint(PASSIVE)')
        .single
        .values;
    expect(r[1], r[2], reason: 'all frames checkpointed');
    profile.transaction(
      () => profile.database.execute("INSERT INTO idle_probe VALUES ('z')"),
    );
    await profile.close();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(profile.idleCheckpoints, 1, reason: 'cancelled by close');
  });

  test('without idle checkpoints SQLite keeps its default', () async {
    final profile = await LocalProfileDatabase.open(root.path);
    expect(
      profile.database.select('PRAGMA wal_autocheckpoint').single.values.single,
      1000,
    );
    await profile.close();
  });

  test('a scratch open sees its own changes and persists nothing', () async {
    profile = await LocalProfileDatabase.open(root.path);
    profile!.transaction(
      () => profile!.database.execute(
        "INSERT INTO profile_metadata VALUES ('kept','1')",
      ),
    );
    await profile!.close();
    profile = null;
    Map<String, String> files() => {
      for (final f in root.listSync())
        f.uri.pathSegments.last: base64.encode((f as File).readAsBytesSync()),
    };
    final before = files();
    profile = await LocalProfileDatabase.open(root.path, scratch: true);
    final db = profile!.database;
    List<Object?> keys() => db
        .select('SELECT key FROM profile_metadata ORDER BY key')
        .map((r) => r['key'])
        .toList();
    expect(db.autocommit, isTrue);
    profile!.transaction(
      () => db.execute("INSERT INTO profile_metadata VALUES ('scratch','1')"),
    );
    expect(keys(), containsAll(['kept', 'scratch']));
    // A transaction that fails before changing anything is rolled back
    // exactly and the session goes on.
    expect(
      () => profile!.transaction<void>(() => throw StateError('refused')),
      throwsStateError,
    );
    expect(keys(), contains('scratch'));
    // Stores' own BEGIN/COMMIT keep their meaning on the connection, and
    // their named savepoints work inside.
    db.execute('BEGIN IMMEDIATE');
    expect(db.autocommit, isFalse);
    expect(
      () => db.execute('BEGIN IMMEDIATE'),
      throwsA(isA<SqliteException>()),
    );
    db.execute("INSERT INTO profile_metadata VALUES ('own','1')");
    db.execute('SAVEPOINT inner_check');
    db.execute("INSERT INTO profile_metadata VALUES ('undone','1')");
    db.execute('ROLLBACK TO inner_check');
    db.execute('RELEASE inner_check');
    db.execute('COMMIT');
    expect(db.autocommit, isTrue);
    expect(keys(), containsAll(['kept', 'scratch', 'own']));
    expect(keys(), isNot(contains('undone')));
    // A transaction that can only throw (a validation) is rolled back
    // exactly, changes included, and the session goes on.
    expect(
      () => profile!.transaction<Never>(() {
        db.execute("INSERT INTO profile_metadata VALUES ('checked','1')");
        expect(db.autocommit, isFalse);
        throw StateError('validated');
      }),
      throwsStateError,
    );
    expect(keys(), isNot(contains('checked')));
    expect(keys(), contains('own'));
    // A statement outside any transaction cannot commit either.
    db.execute("INSERT INTO profile_metadata VALUES ('loose','1')");
    expect(keys(), contains('loose'));
    await profile!.close();
    profile = null;
    expect(files(), before);
    profile = await LocalProfileDatabase.open(root.path);
    final kept = profile!.database
        .select('SELECT key FROM profile_metadata ORDER BY key')
        .map((r) => r['key'])
        .toList();
    expect(kept, containsAll(['kept', 'schema']));
    expect(kept, isNot(contains('scratch')));
    expect(kept, isNot(contains('own')));
    expect(kept, isNot(contains('loose')));
  });

  test(
    'a scratch rollback that would undo changes stops the session',
    () async {
      profile = await LocalProfileDatabase.open(root.path);
      await profile!.close();
      final file = File('${root.path}/${LocalProfileDatabase.fileName}');
      final before = file.readAsBytesSync();
      profile = await LocalProfileDatabase.open(root.path, scratch: true);
      final db = profile!.database;
      // The failure being reported propagates unchanged...
      expect(
        () => profile!.transaction<void>(() {
          db.execute("INSERT INTO profile_metadata VALUES ('partial','1')");
          throw StateError('refused');
        }),
        throwsA(
          isA<StateError>().having((e) => e.message, 'message', 'refused'),
        ),
      );
      // ...and nothing later runs on the half-rolled-back view.
      expect(
        () => db.select('SELECT key FROM profile_metadata'),
        throwsA(isA<ScratchRollbackUnavailable>()),
      );
      expect(
        () => db.execute("INSERT INTO profile_metadata VALUES ('next','1')"),
        throwsA(isA<ScratchRollbackUnavailable>()),
      );
      await profile!.close();
      profile = null;
      expect(file.readAsBytesSync(), before);
      expect(root.listSync(), hasLength(1));
    },
  );

  test('a memory snapshot releases the file and persists nothing', () async {
    profile = await LocalProfileDatabase.open(root.path);
    profile!.transaction(
      () => profile!.database.execute(
        "INSERT INTO profile_metadata VALUES ('kept','1')",
      ),
    );
    await profile!.close();
    profile = null;
    Map<String, String> files() => {
      for (final f in root.listSync())
        f.uri.pathSegments.last: base64.encode((f as File).readAsBytesSync()),
    };
    final before = files();
    final snapshot = await LocalProfileDatabase.openMemorySnapshot(root.path);
    expect(snapshot.snapshot, isTrue);
    // The file is free: the real profile opens beside the snapshot.
    profile = await LocalProfileDatabase.open(root.path);
    snapshot.transaction(
      () => snapshot.database.execute(
        "INSERT INTO profile_metadata VALUES ('planned','1')",
      ),
    );
    List<Object?> keys(LocalProfileDatabase p) => p.database
        .select('SELECT key FROM profile_metadata ORDER BY key')
        .map((r) => r['key'])
        .toList();
    expect(keys(snapshot), containsAll(['kept', 'planned']));
    expect(keys(profile!), isNot(contains('planned')));
    await snapshot.close();
    // Closing the snapshot keeps the real open's same-process guard.
    await expectLater(
      LocalProfileDatabase.open(root.path),
      throwsA(isA<ProfileInUse>()),
    );
    await profile!.close();
    profile = null;
    expect(files(), before);
  });

  test('a scratch open clears an empty WAL a killed read left', () async {
    profile = await LocalProfileDatabase.open(root.path);
    await profile!.close();
    profile = null;
    final file = File('${root.path}/${LocalProfileDatabase.fileName}');
    final before = file.readAsBytesSync();
    // What a killed read leaves: SQLite's empty WAL, no frames.
    File('${file.path}-wal').writeAsBytesSync(const []);
    profile = await LocalProfileDatabase.open(root.path, scratch: true);
    await profile!.close();
    profile = null;
    expect(File('${file.path}-wal').existsSync(), isFalse);
    expect(file.readAsBytesSync(), before);
  });

  test('a scratch open never creates a profile', () async {
    await expectLater(
      LocalProfileDatabase.open(root.path, scratch: true),
      throwsA(anything),
    );
    expect(root.listSync(), isEmpty);
  });

  test(
    'one DB after clean close, with exclusive durable WAL configured',
    () async {
      profile = await LocalProfileDatabase.open(root.path);
      final db = profile!.database;
      expect(
        db.select('PRAGMA locking_mode').single.values.single,
        'exclusive',
      );
      expect(db.select('PRAGMA journal_mode').single.values.single, 'wal');
      expect(db.select('PRAGMA synchronous').single.values.single, 2);
      expect(File('${root.path}/local.sqlite-shm').existsSync(), isFalse);
      await profile!.close();
      await profile!.close();
      expect(root.listSync().map((f) => f.uri.pathSegments.last).toList(), [
        'local.sqlite',
      ]);
    },
  );

  test(
    'same process and symlink aliases fail before opening another handle',
    () async {
      profile = await LocalProfileDatabase.open(root.path);
      await expectLater(
        LocalProfileDatabase.open(root.path),
        throwsA(isA<ProfileInUse>()),
      );
      if (!Platform.isWindows) {
        final alias = Link('${root.path}-alias');
        await alias.create(root.path);
        try {
          await expectLater(
            LocalProfileDatabase.open(alias.path),
            throwsA(isA<ProfileInUse>()),
          );
        } finally {
          await alias.delete();
        }
      }
      profile!.database.execute('CREATE TABLE evidence (value TEXT)');
      profile!.database.execute("INSERT INTO evidence VALUES ('first')");
      await profile!.close();
      profile = await LocalProfileDatabase.open(root.path);
      expect(
        profile!.database.select('SELECT value FROM evidence').single['value'],
        'first',
      );
    },
  );

  test(
    'failed open retains unsupported database and releases process guard',
    () async {
      final db = sqlite3.open('${root.path}/local.sqlite');
      db.execute('PRAGMA user_version=999');
      db.execute('CREATE TABLE evidence (value TEXT)');
      db.execute("INSERT INTO evidence VALUES ('keep')");
      db.close();
      for (var attempt = 0; attempt < 2; attempt++) {
        await expectLater(
          LocalProfileDatabase.open(root.path),
          throwsA(isA<LocalDatabaseFailure>()),
        );
      }
      final retained = sqlite3.open('${root.path}/local.sqlite');
      expect(retained.select('PRAGMA user_version').single.values.single, 999);
      expect(
        retained.select('SELECT value FROM evidence').single['value'],
        'keep',
      );
      retained.close();
    },
  );

  for (final mode in ['commit', 'rollback', 'uncommitted']) {
    test('OS exclusion survives $mode and process death', () async {
      final child = await _startChild(root.path, mode);
      final errors = child.stderr.transform(utf8.decoder).join();
      try {
        expect(
          await child.stdout
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .first
              .timeout(const Duration(seconds: 45)),
          'ready',
        );
        await expectLater(
          LocalProfileDatabase.open(
            root.path,
          ).timeout(const Duration(seconds: 3)),
          throwsA(isA<ProfileInUse>()),
        );
      } finally {
        child.kill(ProcessSignal.sigkill);
        await child.exitCode.timeout(const Duration(seconds: 15));
      }
      expect(await errors, isEmpty);
      profile = await LocalProfileDatabase.open(root.path);
      final rows = profile!.database.select(
        'SELECT value FROM evidence ORDER BY rowid',
      );
      expect(
        rows.map((r) => r['value']).toList(),
        mode == 'commit' ? ['durable', 'committed'] : ['durable'],
      );
      expect(
        profile!.database.select('PRAGMA integrity_check').single.values.single,
        'ok',
      );
      await profile!.close();
      expect(root.listSync().map((f) => f.uri.pathSegments.last).toList(), [
        'local.sqlite',
      ]);
    });
  }

  test(
    'independent profiles can own DBs concurrently; this is not a workspace lease',
    () async {
      profile = await LocalProfileDatabase.open('${root.path}/first');
      final second = await LocalProfileDatabase.open('${root.path}/second');
      await second.close();
    },
  );

  for (final table in ['protected_app_heads', 'protected_app_workspaces']) {
    test(
      'missing $table fails closed instead of recreating safety authority',
      () async {
        profile = await LocalProfileDatabase.open(root.path);
        await profile!.close();
        final damaged = sqlite3.open('${root.path}/local.sqlite');
        damaged.execute('DROP TABLE $table');
        damaged.close();
        await expectLater(
          LocalProfileDatabase.open(root.path),
          throwsA(isA<LocalDatabaseFailure>()),
        );
        final retained = sqlite3.open('${root.path}/local.sqlite');
        expect(
          retained.select('SELECT name FROM sqlite_schema WHERE name=?', [
            table,
          ]),
          isEmpty,
        );
        retained.close();
      },
    );
  }
  test(
    'weakened protected schema fails closed despite matching columns',
    () async {
      profile = await LocalProfileDatabase.open(root.path);
      await profile!.close();
      final damaged = sqlite3.open('${root.path}/local.sqlite');
      damaged.execute('DROP TABLE protected_app_workspaces');
      damaged.execute(
        'CREATE TABLE protected_app_workspaces (space TEXT, epoch TEXT, manifest TEXT, observed TEXT)',
      );
      damaged.close();
      await expectLater(
        LocalProfileDatabase.open(root.path),
        throwsA(isA<LocalDatabaseFailure>()),
      );
    },
  );
  test(
    'old profile keeps identity and deliberately discards obsolete private values',
    () async {
      final old = sqlite3.open('${root.path}/local.sqlite');
      for (final sql in [
        'CREATE TABLE profile_metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        'CREATE TABLE protected_writer_guards (space TEXT NOT NULL, writer TEXT NOT NULL, raw BLOB NOT NULL, PRIMARY KEY(space,writer))',
        'CREATE TABLE protected_text_intents (space TEXT NOT NULL, writer TEXT NOT NULL, sequence INTEGER NOT NULL, id TEXT NOT NULL, entity TEXT NOT NULL, raw BLOB NOT NULL, PRIMARY KEY(space,writer,sequence), UNIQUE(space,id))',
        'CREATE TABLE protected_settings (singleton INTEGER PRIMARY KEY CHECK(singleton=1), writer TEXT NOT NULL, raw BLOB NOT NULL)',
        'CREATE TABLE migration_file_imports (path TEXT PRIMARY KEY, kind TEXT NOT NULL, hash TEXT NOT NULL)',
      ]) {
        old.execute(sql);
      }
      const writer = '00000000-0000-4000-8000-000000000001';
      final bytes = utf8.encode('{"writer":"$writer","extra":"preserve"}');
      old.execute("INSERT INTO profile_metadata VALUES ('schema','1')");
      old.execute('INSERT INTO protected_settings VALUES (1,?,?)', [
        writer,
        bytes,
      ]);
      old.execute('PRAGMA application_id=1414284354'); // 0x544c4442
      old.execute('PRAGMA user_version=1');
      old.close();
      profile = await LocalProfileDatabase.open(root.path);
      expect(
        profile!.database
            .select('SELECT raw FROM protected_settings')
            .single['raw'],
        utf8.encode(jsonEncode({'writer': writer})),
      );
      expect(
        profile!.database.select('PRAGMA user_version').single.values.single,
        LocalProfileDatabase.schemaVersion,
      );
    },
  );
}

Future<Process> _startChild(String root, String mode) {
  final executable = Platform.resolvedExecutable;
  final cache = executable.indexOf(
    '${Platform.pathSeparator}bin${Platform.pathSeparator}cache${Platform.pathSeparator}',
  );
  final dart = cache < 0
      ? executable
      : '${executable.substring(0, cache)}/bin/cache/dart-sdk/bin/dart${Platform.isWindows ? '.exe' : ''}';
  return Process.start(dart, [
    'run',
    '--verbosity=error',
    'test/support/local_profile_database_child.dart',
    root,
    mode,
  ]);
}
