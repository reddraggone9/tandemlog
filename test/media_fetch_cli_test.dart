@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/agent/agent_workspace.dart';
import 'package:tandemlog/agent/cli.dart';
import 'package:tandemlog/agent/commands_media_fetch.dart';
import 'package:tandemlog/text/native_text_engine.dart';

import 'support/media_catalog_fake.dart';

/// `tandemlog-cli media fetch` in process, against a private invented
/// workspace and the invented "Starfall" catalogue.
void main() {
  late Directory root;
  late Map<String, String> env;
  late FakeCatalogHttp http;
  Future<(int, String)> cli(List<String> argv) =>
      runCli([...argv, '--profile', 'default'], environment: env);
  List<FileSystemEntity> ledgers() => [
    for (final f in Directory(root.path).listSync(recursive: true))
      if (f.path.endsWith('media-catalog-ledger.json')) f,
  ];
  setUpAll(() {
    agentTextEngine = () => NativeTextEngine(
      libraryPath: Platform.environment['TANDEMLOG_TEXT_LIBRARY'],
    );
  });
  setUp(() async {
    root = await Directory.systemTemp.createTemp('tandemlog-media-fetch-');
    await Directory('${root.path}/ws').create();
    env = {
      'HOME': root.path,
      'XDG_DATA_HOME': '${root.path}/data',
      'APPDATA': '${root.path}/appdata',
      'TZ': 'America/Chicago',
    };
    // Real clock: the IGDB client paces itself; the fake answers at once.
    http = FakeCatalogHttp(starfallWorld());
    debugMediaFetchHttp = () => http;
    final (code, out) = await runCli([
      'init',
      '--workspace',
      '${root.path}/ws',
      '--name',
      'Media fetch',
      '--create',
      '--profile',
      'default',
    ], environment: env);
    expect(code, 0, reason: out);
    final (pc, po) = await cli(['people', 'add', 'Kim']);
    expect(pc, 0, reason: po);
  });
  tearDown(() async {
    debugMediaFetchHttp = null;
    await root.delete(recursive: true);
  });

  Future<Map<String, dynamic>> json(List<String> argv) async {
    final (code, out) = await cli([...argv, '--format', 'json']);
    final value = jsonDecode(out) as Map<String, dynamic>;
    return code == 0 ? value : {'exit': code, ...value};
  }

  Future<void> key() async {
    for (final (name, value) in [
      ('igdb.clientId', http.clientId),
      ('igdb.clientSecret', http.secret),
    ]) {
      final f = File('${root.path}/v')..writeAsStringSync(value);
      final r = await json([
        'media',
        'setting',
        'set',
        name,
        '--value-file',
        f.path,
      ]);
      expect(r['actions'], hasLength(1), reason: '$r');
    }
  }

  test('no key: refused before any request', () async {
    final r = await json(['media', 'fetch']);
    expect(r['exit'], 2);
    expect('$r', contains('No IGDB key'));
    expect(http.requests, isEmpty);
  });

  test('--search shows Add results and writes nothing', () async {
    await key();
    final r = await json(['media', 'fetch', '--search', 'Starfall HD']);
    final rows = r['results'] as List;
    final hd = rows.firstWhere((x) => x['igdb'] == '151') as Map;
    expect(hd['links'], '101');
    expect(hd['version'], '151');
    expect(r.containsKey('actions'), isFalse);
  });

  test('a pass links, fills and follows a list; dry run first', () async {
    await key();
    final add = await json(['media', 'add', 'Starfall II', '--for', 'Kim']);
    expect(add['actions'], hasLength(1), reason: '$add');
    final list = await json([
      'media',
      'list',
      'add',
      'Starfall',
      '--kind',
      'Series',
    ]);
    expect(list['actions'], hasLength(1), reason: '$list');

    final dry = await json(['media', 'fetch', '--dry-run']);
    expect(dry['exit'], isNull, reason: '$dry');
    expect(ledgers(), isEmpty); // a dry run remembers nothing

    final r = await json(['media', 'fetch']);
    expect(r['matched'], 1, reason: '$r');
    expect(r['created'], greaterThan(0));
    expect(r['actions'], isNotEmpty);
    expect(ledgers(), hasLength(1));
    final shown = await json(['media', 'show', 'Starfall II']);
    expect('$shown', contains('2004-11-20'));

    // Nothing due: no request, no action.
    final before = http.igdbRequests.length;
    final again = await json(['media', 'fetch']);
    expect(again['actions'], isEmpty, reason: '$again');
    expect(http.igdbRequests.length, before);
  });
}
