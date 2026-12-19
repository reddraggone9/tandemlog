import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_import.dart';
import 'package:tandemlog/media/media_store.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';
import 'package:tandemlog/text/native_text_engine.dart';

import 'support/historical_reader_dependencies.dart';
import 'support/v6_history.dart';

// Real bytes from this build against two real older readers
// (design/media.md "Older installs"): the published stable 2026.12.0 (no
// Media) and the 2026.12.1-rc.1 test build (Media format r1). lib/ from each
// commit runs in its own process with its own profile, exactly as an
// un-updated device does, and meets the first r2 Media action. The driver is
// the generic historical reader driver (Tasks + Food API unchanged since
// 2026.11.1).
const _readers = {
  'stable 2026.12.0': (
    'f4be8389690a2c145245bf4ac93073baa3c116d6',
    '175fcf2df09fa7e114ec6bfcb91782c56b460f27651bc16fe9f706d00b75c3e3',
  ),
  'rc 2026.12.1-rc.1 (Media r1)': (
    '343e2de7ecb8cbda446b67e5b20270ae962bcc4b',
    '175fcf2df09fa7e114ec6bfcb91782c56b460f27651bc16fe9f706d00b75c3e3',
  ),
};
const _update = 'Update the app; history was preserved';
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
          onTimeout: () =>
              throw StateError('The older reader hung on $cmd: $_errors'),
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

Future<void> _copy(String from, String to) async {
  final target = Directory(to);
  if (await target.exists()) await target.delete(recursive: true);
  await target.create(recursive: true);
  await for (final entity in Directory(from).list()) {
    final name = entity.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
    if (entity is File) {
      await entity.copy('$to/$name');
    } else if (entity is Directory) {
      await _copy(entity.path, '$to/$name');
    }
  }
}

Future<Map<String, String>> _bytes(String folder) async => {
  await for (final entity in Directory(folder).list())
    if (entity is File)
      entity.uri.pathSegments.last: base64Encode(await entity.readAsBytes()),
};

Future<_Reader> _startReader(String root, String commit, String decoder) async {
  Future<ProcessResult> git(List<String> args) =>
      Process.run('git', args, stdoutEncoding: null);
  final archive = await git([
    'archive',
    commit,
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
  final tree = '$root/reader-${commit.substring(0, 8)}';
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
    decoder,
  );
  await prepareHistoricalReader(
    tree: tree,
    dart: _dart(),
    driver: 'test/support/stable116_reader/driver.dart',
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

/// The one action the updated device writes: its family must reach the
/// older install, which must refuse it whole.
final _modes = <String, (String, Future<void> Function(MediaStore) action)>{
  'app Add (entry.edit)': (
    'entry.edit',
    (media) async {
      await media.apply(
        (s) => [addEntryChange(id: newMediaId(), title: 'Synthetic game')],
      );
    },
  ),
  'import plan v2 (entry.import, media.import provenance)': (
    'entry.import',
    (media) async {
      final plan = MediaImportPlan.decode(
        utf8.encode(
          jsonEncode({
            'format': 'tandemlog.media-import-plan',
            'version': 2,
            'inputs': [
              {'kind': 'test', 'path': 'synthetic', 'sha256': 'c' * 64},
            ],
            'actions': [
              {
                'label': 'Synthetic',
                'entries': [
                  {'key': 'synthetic:1', 'title': 'Synthetic game'},
                ],
              },
            ],
          }),
        ),
      );
      await media.apply(
        (s) => plan.actions.single
            .changes(s, people: (n) => throw StateError(n))
            .$1,
        provenance: plan.provenance(0),
      );
    },
  ),
};

void main() {
  final skip = Platform.isWindows
      ? 'Linux CI proves the wire behavior; the harness uses POSIX tooling.'
      : _library == null
      ? 'Requires the production text engine.'
      : false;
  for (final MapEntry(key: label, value: (commit, decoder))
      in _readers.entries) {
    group(label, () => _against(skip, commit, decoder));
  }
}

void _against(Object skip, String commit, String decoder) {
  _Reader? reader;
  Directory? root;
  // setUpAll still runs when every test in the file is skipped.
  setUpAll(() async {
    if (skip != false) return;
    root = await Directory.systemTemp.createTemp('media-old-reader-');
    reader = await _startReader(root!.path, commit, decoder);
    expect(
      (await reader!.ok('whoami'))['library'],
      startsWith(
        File('${root!.path}/reader-${commit.substring(0, 8)}').absolute.path,
      ),
    );
  });
  tearDownAll(() async {
    reader?.process.kill();
    await root?.delete(recursive: true);
  });

  for (final MapEntry(key: mode, value: (family, action)) in _modes.entries) {
    test(
      '$mode: refused whole, own and peer, running and reopen',
      () async {
        final engine = NativeTextEngine(libraryPath: _library);
        final base = await Directory(
          '${root!.path}/${mode.replaceAll(' ', '-')}',
        ).create();
        final shared = '${base.path}/shared',
            main = '${base.path}/main',
            peer = '${base.path}/peer';
        await Directory(shared).create();
        final seed = await reader!.ok('seed', {
          'folder': shared,
          'main': main,
          'peer': peer,
          'useEngine': true,
        });
        await _copy(shared, '${base.path}/saved-shared');
        await _copy(main, '${base.path}/saved-main');
        await _copy(peer, '${base.path}/saved-peer');
        final prefix = await _bytes(shared);

        // The peer device updates and acts. Its profile moves forward with it.
        final writer = await TaskStore.open(
          LocalLogFolder(shared),
          peer,
          textEngine: engine,
        );
        final media = await MediaStore.openUnified(writer.unified!);
        try {
          await action(media);
        } finally {
          await media.close();
          await writer.close();
        }

        final peerName = '${seed['peerWriter']}.applog';
        final prior = base64Decode(prefix[peerName]!);
        final after = await File('$shared/$peerName').readAsBytes();
        final delivered = Uint8List.sublistView(after, prior.length);
        // Exactly one complete outer action, holding only Media effects of
        // the expected family.
        final lines = LineSplitter.split(utf8.decode(delivered)).toList();
        expect(lines, hasLength(1));
        final effects = decodeFolderLog(
          shared,
          seed['peerWriter'] as String,
        ).last.effects;
        expect(effects.map((e) => e.kind).toSet(), {'media'});
        expect(effects.map((e) => e.media!.family).toSet(), {family});

        Future<void> restore() async {
          await _copy('${base.path}/saved-shared', shared);
          await _copy('${base.path}/saved-main', main);
          await _copy('${base.path}/saved-peer', peer);
          await File('$shared/$peerName').writeAsBytes(prior, flush: true);
        }

        for (final own in [false, true]) {
          final profile = own ? peer : main;
          final who = own ? 'own' : 'peer';

          // Running: the old install is open when the record arrives.
          await restore();
          final warm = await reader!.ok('open', {
            'folder': shared,
            'profile': profile,
          });
          expect(warm['safety'], isNull, reason: who);
          expect(warm['records'], greaterThan(0));
          expect(warm['food'], contains('Synthetic soup'));
          await File(
            '$shared/$peerName',
          ).writeAsBytes(delivered, mode: FileMode.append, flush: true);
          final canonical = await _bytes(shared);
          await reader!.refused('refresh');
          final held = await reader!.ok('state');
          expect(held['safety'], contains(_update), reason: who);
          expect(held['rows'], warm['rows'], reason: 'Task projection');
          expect(held['food'], warm['food'], reason: 'Food projection');
          expect(held['revision'], warm['revision']);
          expect(held['commonHead'], warm['commonHead']);
          expect(held['dump'], warm['dump'], reason: 'protected heads');
          await reader!.refused('taskWrite');
          await reader!.refused('foodWrite');
          expect(await _bytes(shared), canonical, reason: '$who wrote nothing');
          expect(
            await reader!.ok('state').then((s) => s['dump']),
            warm['dump'],
          );
          await reader!.ok('close');

          // Reopen with the record already delivered: refused, stably, and
          // the shared folder keeps every byte.
          await restore();
          await File(
            '$shared/$peerName',
          ).writeAsBytes(delivered, mode: FileMode.append, flush: true);
          final preserved = await _bytes(shared);
          await reader!.refused('open', {'folder': shared, 'profile': profile});
          expect(await _bytes(shared), preserved);
          await reader!.refused('open', {'folder': shared, 'profile': profile});
          expect(await _bytes(shared), preserved);
        }
        engine.dispose();
      },
      skip: skip == false ? null : skip as String,
      timeout: const Timeout(Duration(minutes: 5)),
    );
  }
}
