import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:tandemlog/food/food_purchase_import.dart';
import 'package:tandemlog/food/food_record.dart';
import 'package:tandemlog/food/food_store.dart';
import 'package:tandemlog/food/inventory.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';
import 'package:tandemlog/text/native_text_engine.dart';

import 'support/historical_reader_dependencies.dart';
import 'support/v6_history.dart';

// Real bytes from this build against the real stable 2026.11.1 reader
// (design/food-shelf-life.md): lib/ from the published commit runs in its own
// process with its own profile, exactly as an un-updated device does, and
// meets a Keeps for edit (product.edit revision 2) or a prefilled receipt
// birth (container.add revision 3).
const _stable = 'ef71b8806fb93da3a9d2ce82f3610e86d044f05e';
const _stableDecoder =
    'bd2e749ce1cc5d02322148b0758166785fd15af2f015d792bcd72a513b74044f';
const _update = 'Update the app; history was preserved';
const _conversion = 'Use the coordinated offline conversion';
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
              throw StateError('Stable 2026.11.1 hung on $cmd: $_errors'),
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
    _stable,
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
  final tree = '$root/stable116';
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
    _stableDecoder,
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

/// The one action the updated device writes, and the revision that an older
/// install must refuse.
final _modes = <String, (String, int, Future<void> Function(FoodStore) action)>{
  'Keeps for edit': (
    'product.edit',
    2,
    (food) async {
      final soup = food.state.containers.single;
      await food.changeDetails(
        [soup.id],
        soup.details,
        const [],
        products: FoodProductChange(
          roots: [soup.product],
          changes: const {
            'keepsFor': {'count': 2, 'unit': 'week'},
          },
        ),
      );
    },
  ),
  'receipt import with the usual location': (
    'container.add',
    3,
    (food) async {
      await food.commitPurchaseImport(
        FoodPurchaseImportPlan(
          space: food.space,
          importId: '11111111-1111-4111-8111-111111111111',
          sourceSha256: 'a' * 64,
          lines: [
            FoodPurchaseLine(
              sourceKind: 'test',
              sourceKey: 'old-reader#1',
              date: '2031-03-01',
              store: 'Synthetic store',
              amount: 250,
              quantity: 1,
              name: 'Synthetic soup',
            ),
          ],
        ),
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
  _Reader? reader;
  Directory? root;
  // setUpAll still runs when every test in the file is skipped.
  setUpAll(() async {
    if (skip != false) return;
    root = await Directory.systemTemp.createTemp('shelf-life-old-reader-');
    reader = await _startReader(root!.path);
    expect(
      (await reader!.ok('whoami'))['library'],
      startsWith(File('${root!.path}/stable116').absolute.path),
    );
  });
  tearDownAll(() async {
    reader?.process.kill();
    await root?.delete(recursive: true);
  });

  for (final MapEntry(key: mode, value: (family, revision, action))
      in _modes.entries) {
    test(
      '$mode: new revision; real stable 2026.11.1 stops at the v6 workspace, own and peer',
      () async {
        final engine = NativeTextEngine(libraryPath: _library);
        final base = await Directory(
          '${root!.path}/${mode.replaceAll(' ', '-')}',
        ).create();
        final shared = '${base.path}/shared',
            main = '${base.path}/main',
            peer = '${base.path}/peer';
        await Directory(shared).create();
        await reader!.ok('seed', {
          'folder': shared,
          'main': main,
          'peer': peer,
          'useEngine': true,
        });
        // History format v6 (ADR0039): the folder is converted offline before
        // any updated device writes, so a stable 2026.11.1 install never
        // meets a v6 record; it stops at the v6 manifest. The updated device
        // here starts a v6 workspace in the same folder (the v5 bytes leave)
        // with the same prerequisites the old seed wrote.
        for (final entity in Directory(shared).listSync()) {
          entity.deleteSync(recursive: true);
        }
        final writer = await TaskStore.open(
          LocalLogFolder(shared),
          '${base.path}/updated',
          textEngine: engine,
        );
        final writerId = writer.writer;
        final food = await FoodStore.openUnified(writer.unified!);
        final Uint8List prior;
        try {
          await writer.command(const Uuid().v4(), 'user.created', {
            'name': 'Synthetic',
          });
          await food.add(
            const FoodDetails(
              name: 'Synthetic soup',
              expiry: '2030-01-01',
              location: 'Pantry',
            ),
            1,
          );
          prior = await File('$shared/$writerId.applog').readAsBytes();
          await action(food);
        } finally {
          await food.close();
          await writer.close();
        }

        final after = await File('$shared/$writerId.applog').readAsBytes();
        final delivered = Uint8List.sublistView(after, prior.length);
        // Exactly one complete outer action, holding the new revision.
        final lines = LineSplitter.split(utf8.decode(delivered)).toList();
        expect(lines, hasLength(1));
        final effects = decodeFolderLog(shared, writerId).last.effects;
        final newer = [
          for (final effect in effects)
            if (effect.food != null &&
                effect.food!.currentOperation.family == family &&
                effect.food!.currentOperation.revision == revision)
              effect.food!,
        ];
        expect(newer, isNotEmpty, reason: '$family r$revision');
        // Nothing else in the action is beyond the old install.
        for (final effect in effects) {
          final FoodRecord record = effect.food!;
          final op = record.currentOperation;
          expect(
            newer.contains(record) ||
                op.revision <= (op.family == 'container.add' ? 2 : 1),
            isTrue,
            reason: '${op.family} r${op.revision}',
          );
        }

        // The old install with its own profiles (both bound to this folder)
        // stops at the v6 manifest and changes neither the folder nor its
        // profile.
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
