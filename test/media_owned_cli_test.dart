@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/agent/agent_workspace.dart';
import 'package:tandemlog/agent/cli.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/text/native_text_engine.dart';

/// `tandemlog-cli media …` for platforms and ownership (design/media.md §2,
/// §3, §4; design/agent-interface.md "Media"), against private invented
/// workspaces: `--platform` resolution, `media platforms`, a source's owned
/// copies (`media auto --set owned`), `media auto create` and
/// `media owned-unplanned`.
void main() {
  late Directory root;
  late Map<String, String> env;
  setUpAll(() {
    agentTextEngine = () => NativeTextEngine(
      libraryPath: Platform.environment['TANDEMLOG_TEXT_LIBRARY'],
    );
  });
  setUp(() async {
    root = await Directory.systemTemp.createTemp('tandemlog-media-owned-');
    await Directory('${root.path}/ws').create();
    env = {
      'HOME': root.path,
      'XDG_DATA_HOME': '${root.path}/data',
      'APPDATA': '${root.path}/appdata',
      'TZ': 'America/Chicago',
    };
    final (code, out) = await runCli([
      'init',
      '--workspace',
      '${root.path}/ws',
      '--name',
      'Media owned',
      '--create',
      '--profile',
      'default',
    ], environment: env);
    expect(code, 0, reason: out);
    for (final name in ['Kim', 'Dana']) {
      final (c, o) = await runCli([
        'people',
        'add',
        name,
        '--profile',
        'default',
      ], environment: env);
      expect(c, 0, reason: o);
    }
  });
  tearDown(() => root.delete(recursive: true));

  Future<Map<String, dynamic>> json(List<String> argv) async {
    final (code, out) = await runCli([
      ...argv,
      '--profile',
      'default',
      '--format',
      'json',
    ], environment: env);
    final value = jsonDecode(out) as Map<String, dynamic>;
    return code == 0 ? value : {'exit': code, ...value};
  }

  Future<String> add(String title) async {
    final r = await json(['media', 'add', title, '--for', 'Kim']);
    expect(r['actions'], hasLength(1), reason: '$r');
    return (r['affected'] as List).first['id'] as String;
  }

  Future<Map<String, dynamic>> show(String id) =>
      json(['media', 'show', id, '--for', 'Kim']);

  test('media platforms lists IGDB rows; a query narrows them', () async {
    final all = await json(['media', 'platforms', '--limit', '500']);
    expect(all['total'], 220);
    final cube = await json(['media', 'platforms', 'gamecube']);
    final first = (cube['rows'] as List).first as Map;
    expect(first['id'], 'igdb:21');
    expect(first['short'], 'GameCube');
  });

  test('--platform resolves to one IGDB platform; --platform-text keeps '
      'what IGDB lacks', () async {
    final road = await add('Lantern Road');
    var r = await json([
      'media',
      'start',
      road,
      '--for',
      'Kim',
      '--platform',
      'gamecube',
    ]);
    expect(r['actions'], hasLength(1), reason: '$r');
    var p = ((await show(road))['playthroughs'] as List).single as Map;
    expect((p['platform'], p['platformIgdb']), ('Nintendo GameCube', '21'));
    r = await json([
      'media',
      'finish',
      road,
      '--for',
      'Kim',
      '--platform',
      'Console',
    ]);
    expect(r['exit'], 2);
    expect(
      ((r['error'] as Map)['details'] as Map)['error'],
      'unknown',
      reason: '$r',
    );
    r = await json([
      'media',
      'finish',
      road,
      '--for',
      'Kim',
      '--platform-text',
      'Console',
    ]);
    expect(r['actions'], hasLength(1), reason: '$r');
    p = ((await show(road))['playthroughs'] as List).single as Map;
    expect(p['platform'], 'Console');
    expect(p.containsKey('platformIgdb'), isFalse);
    r = await json([
      'media',
      'owned',
      road,
      '--platform',
      'igdb:130',
      '--copy-format',
      'physical',
    ]);
    expect(r['actions'], hasLength(1), reason: '$r');
    final items =
        (await json(['media', 'show', road, '--for', 'Kim']))['ownedItems']
            as List;
    expect((items.single as Map)['platformIgdb'], '130');
    expect((items.single as Map)['platform'], 'Nintendo Switch');
    expect((items.single as Map)['format'], 'physical');
    // The output option and the copy format once shared --format: the last
    // one won, so the copy format was silently dropped. A global option given
    // twice is now refused before anything is written.
    final (twice, twiceOut) = await runCli([
      'media',
      'owned',
      road,
      '--platform',
      'igdb:6',
      '--format',
      'digital',
      '--profile',
      'default',
      '--format',
      'json',
    ], environment: env);
    expect(twice, 2, reason: twiceOut);
    expect(twiceOut, contains('--format was given twice'));
    expect(
      (await json(['media', 'show', road, '--for', 'Kim']))['ownedItems'],
      hasLength(1),
    );
    r = await json([
      'media',
      'plan',
      road,
      '--for',
      'Kim',
      '--platform',
      'PS3',
      '--platform-text',
      'PS3',
    ]);
    expect(r['exit'], 2);
  });

  test("a person's copy: --owner, --shared, editable; Owned, unplanned "
      'follows it (rc.6)', () async {
    final bay = await add('Boxed Bay');
    var r = await json([
      'media',
      'owned',
      bay,
      '--platform',
      'wii',
      '--copy-format',
      'physical',
      '--owner',
      'Kim',
    ]);
    expect(r['actions'], hasLength(1), reason: '$r');
    final id = r['owned'] as String;
    var s = await json(['media', 'show', bay, '--for', 'Kim']);
    expect(s['owned'], ['Wii (physical, Kim)']);
    final item = (s['ownedItems'] as List).single as Map;
    expect(item['owner'], 'Kim');
    expect(item['person'], isA<String>());
    Future<List<Object?>> unplanned(String who) async => [
      for (final row
          in (await json(['media', 'owned-unplanned', '--for', who]))['rows']
              as List)
        (row as Map)['id'],
    ];
    // Added for Kim puts it in Kim's queue; take it out (the game stays).
    r = await json(['media', 'queue', 'remove', bay, '--for', 'Kim']);
    expect(r['actions'], hasLength(1), reason: '$r');
    expect(await unplanned('Kim'), [bay]);
    expect(await unplanned('Dana'), isEmpty);
    // Both at once is refused before anything is written.
    r = await json([
      'media',
      'owned',
      bay,
      '--id',
      id,
      '--owner',
      'Dana',
      '--shared',
    ]);
    expect(r['exit'], 2, reason: '$r');
    // Shared: everyone's again; platform and format stay.
    r = await json(['media', 'owned', bay, '--id', id, '--shared']);
    expect(r['actions'], hasLength(1), reason: '$r');
    s = await json(['media', 'show', bay, '--for', 'Kim']);
    expect(s['owned'], ['Wii (physical)']);
    expect(((s['ownedItems'] as List).single as Map)['person'], isNull);
    expect(await unplanned('Dana'), [bay]);
    // An empty store clears it (no store, as the app saves it).
    r = await json(['media', 'owned', bay, '--id', id, '--via', 'Shop']);
    expect(r['actions'], hasLength(1), reason: '$r');
    r = await json(['media', 'owned', bay, '--id', id, '--via', '']);
    expect(r['actions'], hasLength(1), reason: '$r');
    s = await json(['media', 'show', bay, '--for', 'Kim']);
    expect(((s['ownedItems'] as List).single as Map)['via'], isNull);
    // A new copy with no owner given, from a profile that opens as no one,
    // is shared.
    r = await json(['media', 'owned', bay, '--platform', 'pc']);
    expect(r['actions'], hasLength(1), reason: '$r');
    s = await json(['media', 'show', bay, '--for', 'Kim']);
    expect(
      [for (final o in s['ownedItems'] as List) (o as Map)['person']],
      [null, null],
    );
  });

  test("a source's owned copies: set, shown by source, cleared", () async {
    final road = await add('Lantern Road');
    final copy = jsonEncode([
      {'platform': 'PC', 'format': 'digital', 'via': 'Steam', 'person': 'Kim'},
    ]);
    var r = await json([
      'media',
      'auto',
      road,
      '--source',
      'steam',
      '--set',
      'owned=$copy',
    ]);
    expect(r['actions'], hasLength(1), reason: '$r');
    var s = await show(road);
    expect(s['owns'], isTrue);
    expect(s['owned'], isEmpty);
    final steam = ((s['ownedAuto'] as Map)['steam'] as List).single as Map;
    expect(steam['platform'], 'PC (Microsoft Windows)');
    expect(steam['platformIgdb'], '6');
    expect(steam['person'], 'Kim');
    // The same again writes nothing.
    r = await json([
      'media',
      'auto',
      road,
      '--source',
      'steam',
      '--set',
      'owned=$copy',
    ]);
    expect(r['actions'], isEmpty, reason: '$r');
    r = await json([
      'media',
      'auto',
      road,
      '--source',
      'steam',
      '--clear',
      'owned',
    ]);
    expect(r['actions'], hasLength(1), reason: '$r');
    s = await show(road);
    expect(s['owns'], isFalse);
    expect(s['ownedAuto'], isEmpty);
  });

  test('auto create: created automatically, converges, never recreates a '
      'deleted one', () async {
    final copy = jsonEncode([
      {'platform': 'igdb:6', 'format': 'digital', 'via': 'Steam'},
    ]);
    List<String> create() => [
      'media',
      'auto',
      'create',
      '--igdb',
      '4321',
      '--title',
      'Kite Harbor',
      '--source',
      'steam',
      '--set',
      'owned=$copy',
      '--set',
      'ids.steam=620',
    ];
    var r = await json(create());
    expect(r['status'], 'created', reason: '$r');
    final id = r['id'] as String;
    expect(id, mediaCatalogEntryId('igdb', '4321'));
    expect(r.containsKey('undo'), isFalse);
    final s = await json(['media', 'show', id, '--for', 'Kim']);
    expect((s['ids'] as Map)['igdb'], '4321');
    expect((s['ids'] as Map)['steam'], '620');
    expect(s['owns'], isTrue);
    // In the view; not once queued.
    var view = await json(['media', 'owned-unplanned', '--for', 'Kim']);
    expect([for (final x in view['rows'] as List) (x as Map)['id']], [id]);
    r = await json(create());
    expect(r['status'], 'exists', reason: '$r');
    expect(r['actions'], isEmpty);
    r = await json(['media', 'queue', 'add', id, '--for', 'Kim']);
    expect(r['actions'], hasLength(1), reason: '$r');
    view = await json(['media', 'owned-unplanned', '--for', 'Kim']);
    expect(view['rows'], isEmpty);
    r = await json(['media', 'edit', id, '--delete']);
    expect(r['actions'], hasLength(1), reason: '$r');
    r = await json(create());
    expect(r['status'], 'deleted', reason: '$r');
    expect(r['actions'], isEmpty);
  });
}
