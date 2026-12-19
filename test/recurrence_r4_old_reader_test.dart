import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/domain/event.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';
import 'package:tandemlog/text/native_text_engine.dart';
import 'package:uuid/uuid.dart';
import '../integration_test/native_text_fixtures.dart';
import 'support/frozen_recurrence_r3/current_operation.dart' as frozen;
import 'support/historical_reader_dependencies.dart';
import 'support/v6_history.dart';

// Real bytes from the current writer against the real RC109 reader. The frozen
// operation decoder alone cannot show what an old device does with a whole
// workspace, so lib/ from the published RC109 commit runs in its own process
// and owns its own profile, exactly as an un-updated device does.
const _rc109 = '2409743be75f7acd4d0d1259e800308cc47681c6';
const _rc109Decoder =
    '9a889789b38d881f2b3aa1b6839587e483f39c6c4d3c33e13794d789e0646d28';
const _update = 'Update the app; history was preserved';
const _conversion = 'Use the coordinated offline conversion';
const _rule = 'every 2 months on the 2nd Tuesday';
final _library = Platform.environment['TANDEMLOG_TEXT_LIBRARY'];

class _Reader {
  _Reader(this.process) {
    process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) => _waiting.removeAt(0).complete(jsonDecode(line)));
    process.stderr.transform(utf8.decoder).listen(_errors.write);
  }
  final Process process;
  final _waiting = <Completer<Object?>>[];
  final _errors = StringBuffer();

  Future<Map<String, dynamic>> call(String cmd, [Map<String, Object?>? args]) {
    final reply = Completer<Object?>();
    _waiting.add(reply);
    process.stdin.writeln(jsonEncode({'cmd': cmd, ...?args}));
    return reply.future
        .timeout(
          const Duration(minutes: 2),
          onTimeout: () => throw StateError('RC109 hung on $cmd: $_errors'),
        )
        .then((value) => value! as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> ok(String cmd, [Map<String, Object?>? args]) =>
      call(cmd, args).then((reply) {
        expect(reply['ok'], isTrue, reason: '$cmd: $reply');
        return reply['value'] as Map<String, dynamic>;
      });

  Future<void> refused(String cmd, [Map<String, Object?>? args]) async {
    final reply = await call(cmd, args);
    expect(reply['ok'], isFalse, reason: '$cmd was accepted: $reply');
    expect(reply['error'], contains(_update), reason: cmd);
  }
}

Future<Map<String, String>> _bytes(String folder) async => {
  await for (final entity in Directory(folder).list())
    if (entity is File)
      entity.uri.pathSegments.last: base64Encode(await entity.readAsBytes()),
};

Future<_Reader> _startReader(String root) async {
  Future<ProcessResult> git(List<String> args) =>
      Process.run('git', args, stdoutEncoding: null);
  final archive = await git([
    'archive',
    _rc109,
    'lib',
    'pubspec.yaml',
    'pubspec.lock',
  ]);
  expect(
    archive.exitCode,
    0,
    reason:
        'CI needs fetch-depth 0 so the published reader remains available: ${archive.stderr}',
  );
  final tree = '$root/rc109';
  await Directory('$tree/.dart_tool').create(recursive: true);
  final tar = await Process.start('tar', ['-x', '-C', tree]);
  tar.stdin.add(archive.stdout as List<int>);
  await tar.stdin.close();
  expect(await tar.exitCode, 0);
  expect(
    sha256
        .convert(
          await File('$tree/lib/domain/current_operation.dart').readAsBytes(),
        )
        .toString(),
    _rc109Decoder,
  );
  await prepareHistoricalReader(
    tree: tree,
    dart: _dart(),
    driver: 'test/support/rc109_reader/driver.dart',
  );
  return _Reader(
    await Process.start(_dart(), [
      '--packages=$tree/.dart_tool/package_config.json',
      '$tree/driver.dart',
      _library!,
    ]),
  );
}

String _dart() {
  final executable = Platform.resolvedExecutable;
  final cache = executable.indexOf('/bin/cache/');
  return cache < 0
      ? 'dart'
      : '${executable.substring(0, cache)}/bin/cache/dart-sdk/bin/dart';
}

typedef _Fixture = ({
  String root,
  String shared,
  String main,
  String peer,
  String user,
  String legacy,
  NativeTextEngine? engine,
});

/// What each mode's sole delivered record must be. Retained completions carry
/// no schedule at all: their revision comes from the parent rule.
Map<String, Future<LogEvent> Function(_Fixture, TaskStore)> _actions() {
  Future<String> authored(
    _Fixture f,
    Future<void> Function(TaskStore other, String id) build,
  ) async {
    // A third updated device authors the prerequisite and is not delivered.
    // A completion can only be r4's first arrival through reordered delivery.
    final other = await TaskStore.open(
      LocalLogFolder(f.shared),
      '${f.root}/author',
      textEngine: f.engine,
    );
    final id = const Uuid().v4();
    try {
      await build(other, id);
    } finally {
      await other.close();
    }
    return id;
  }

  Map<String, dynamic> schedule() => {
    'dueDate': '2030-05-14',
    'recurrence': _rule,
  };
  Future<LogEvent> finish(TaskStore w, String id) async {
    await w.refresh();
    return w.complete(
      id,
      completionInstant: DateTime.utc(2030, 5, 14, 12),
      localZoneId: 'UTC',
    );
  }

  return {
    'create': (f, w) => w.createNativeFixtureTask(const Uuid().v4(), {
      'title': 'Expanded',
      'description': '',
      'assignee': f.user,
      'schedule': schedule(),
    }),
    'update': (f, w) =>
        w.command(f.legacy, 'task.edited', {'schedule': schedule()}),
    'complete snapshot': (f, w) async {
      final id = await authored(
        f,
        (a, id) => a.command(id, 'task.created', {
          'title': 'Expanded',
          'description': '',
          'assignee': f.user,
          'schedule': schedule(),
        }),
      );
      return finish(w, id);
    },
    'complete text': (f, w) async {
      final id = await authored(
        f,
        (a, id) => a.createNativeFixtureTask(id, {
          'title': 'Expanded',
          'description': '',
          'assignee': f.user,
          'schedule': schedule(),
        }),
      );
      return finish(w, id);
    },
    'complete checklist': (f, w) async {
      final id = await authored(f, (a, id) async {
        await a.createNativeFixtureTask(id, {
          'title': 'Expanded',
          'description': '',
          'assignee': f.user,
          'schedule': schedule(),
        });
        await a.addChecklistItem(id, 'Synthetic item');
      });
      return finish(w, id);
    },
    'complete retained': (f, w) async {
      final id = await authored(f, (a, id) async {
        await a.createNativeFixtureTask(id, {
          'title': 'Expanded',
          'description': '',
          'assignee': f.user,
          'schedule': schedule(),
        });
        final first = await a.complete(
          id,
          completionInstant: DateTime.utc(2030, 5, 14, 12),
          localZoneId: 'UTC',
        );
        await a.command(const Uuid().v5(id, 'successor'), 'task.edited', {
          'schedule': {'dueDate': '2030-08-20', 'recurrence': _rule},
        });
        await a.reopen(id, [first.id]);
      });
      return finish(w, id);
    },
  };
}

const _modes = {
  'create': 'task.createdWithText',
  'update': 'task.edited',
  'complete snapshot': 'task.completed',
  'complete text': 'task.completedWithText',
  'complete checklist': 'task.completedWithChecklist',
  'complete retained': 'task.completedKeepingSuccessor',
};

void main() {
  final skip = Platform.isWindows
      ? 'Linux CI proves the wire behavior; the harness uses POSIX tooling.'
      : _library == null
      ? 'Requires the production text engine.'
      : false;
  _Reader? reader;
  Directory? root;
  // setUpAll still runs when every test in the file is skipped.
  setUpAll(() async {
    if (skip != false) return;
    root = await Directory.systemTemp.createTemp('r4-old-reader-');
    reader = await _startReader(root!.path);
    expect(
      (await reader!.ok('whoami'))['library'],
      startsWith(File('${root!.path}/rc109').absolute.path),
    );
  });
  tearDownAll(() async {
    reader?.process.kill();
    await root?.delete(recursive: true);
  });

  for (final action in _modes.keys) {
    test(
      '$action: real r4 record; real RC109 stops at the v6 workspace, own and peer',
      () async {
        final engine = NativeTextEngine(libraryPath: _library);
        final base = await Directory(
          '${root!.path}/${action.replaceAll(' ', '-')}',
        ).create();
        final shared = '${base.path}/shared',
            main = '${base.path}/main',
            peer = '${base.path}/peer';
        await Directory(shared).create();
        await reader!.ok('seed', {
          'folder': shared,
          'main': main,
          'peer': peer,
          // Only an engine-less workspace writes snapshot mode with a successor.
          'useEngine': action != 'complete snapshot',
        });
        final textEngine = action == 'complete snapshot' ? null : engine;
        // History format v6 (ADR0039): the folder is converted offline before
        // any updated device writes, so an RC109 install never meets a v6
        // record; it stops at the v6 manifest. The updated device here starts
        // a v6 workspace in the same folder (the v5 bytes leave) with the
        // same prerequisites the RC109 seed wrote.
        for (final entity in Directory(shared).listSync()) {
          entity.deleteSync(recursive: true);
        }
        final user = const Uuid().v4(), legacy = const Uuid().v4();
        final fixture = (
          root: base.path,
          shared: shared,
          main: main,
          peer: peer,
          user: user,
          legacy: legacy,
          engine: textEngine,
        );

        // The updated device acts.
        final writer = await TaskStore.open(
          LocalLogFolder(shared),
          '${base.path}/updated',
          textEngine: textEngine,
        );
        final LogEvent event;
        final Uint8List prior;
        final String writerId = writer.writer;
        try {
          await writer.command(user, 'user.created', {'name': 'Synthetic'});
          await writer.command(legacy, 'task.created', {
            'title': 'Legacy repeat',
            'description': '',
            'assignee': user,
            'schedule': {'dueDate': '2030-05-10', 'recurrence': 'every week'},
          });
          prior = await File('$shared/$writerId.applog').readAsBytes();
          event = await _actions()[action]!(fixture, writer);
        } finally {
          await writer.close();
        }
        expect(event.type, _modes[action]);
        // Text and checklist completions store a derived successor with lean
        // proofs (r6).
        expect(
          event.operationRevision,
          action == 'complete text' || action == 'complete checklist' ? 6 : 4,
        );
        // No schedule is carried by retained: the parent rule requires r4.
        if (action == 'complete retained') {
          expect(event.data, isNot(contains('successor')));
        }
        expect(
          () => frozen.CurrentOperation.decode(
            event.canonicalRaw!,
            module: 'tasks',
          ),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains(_update),
            ),
          ),
        );

        final after = await File('$shared/$writerId.applog').readAsBytes();
        final delivered = Uint8List.sublistView(after, prior.length);
        // Exactly one complete outer action carrying exactly this operation.
        final lines = LineSplitter.split(utf8.decode(delivered)).toList();
        expect(lines, hasLength(1));
        final record = decodeFolderLog(shared, writerId).last;
        expect(record.effects.single.task!.encode(), event.canonicalRaw);

        // RC109 with its own profiles (both bound to this folder) stops at
        // the v6 manifest and changes neither the folder nor its profile.
        for (final profile in [main, peer]) {
          final canonical = await _bytes(shared);
          final before = await reader!.ok('dump', {'profile': profile});
          final reply = await reader!.call('open', {
            'folder': shared,
            'profile': profile,
          });
          expect(reply['ok'], isFalse, reason: '$profile opened v6: $reply');
          expect(reply['error'], contains(_conversion));
          expect(await _bytes(shared), canonical);
          final afterDump = await reader!.ok('dump', {'profile': profile});
          expect(afterDump['dump'], before['dump'], reason: 'protected heads');
        }
        engine.dispose();
      },
      skip: skip,
      timeout: const Timeout(Duration(minutes: 5)),
    );
  }
}
