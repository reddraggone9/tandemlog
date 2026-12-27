@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:tandemlog/agent/agent_workspace.dart';
import 'package:tandemlog/agent/cli.dart';
import 'package:tandemlog/agent/mcp_server.dart';
import 'package:tandemlog/application/activity_log.dart';
import 'package:tandemlog/media/media_record.dart' show mediaCatalogEntryId;
import 'package:tandemlog/text/native_text_engine.dart';

/// In-process `tandemlog-cli media …` against private invented workspaces
/// (design/agent-interface.md "Media").
void main() {
  late Directory root;
  late Map<String, String> env;
  setUpAll(() {
    agentTextEngine = () => NativeTextEngine(
      libraryPath: Platform.environment['TANDEMLOG_TEXT_LIBRARY'],
    );
  });
  setUp(() async {
    root = await Directory.systemTemp.createTemp('tandemlog-media-cli-');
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
      'Media agent',
      '--create',
      '--profile',
      'default',
    ], environment: env);
    expect(code, 0, reason: out);
  });
  tearDown(() => root.delete(recursive: true));

  Future<(int, String)> cli(List<String> argv) =>
      runCli([...argv, '--profile', 'default'], environment: env);
  Future<Map<String, dynamic>> json(List<String> argv) async {
    final (code, out) = await cli([...argv, '--format', 'json']);
    final value = jsonDecode(out) as Map<String, dynamic>;
    return code == 0 ? value : {'exit': code, ...value};
  }

  Future<String> canonicalBytes() async {
    final files = await Directory(
      '${root.path}/ws',
    ).list(recursive: true).where((f) => f is File).cast<File>().toList();
    files.sort((a, b) => a.path.compareTo(b.path));
    return [
      for (final f in files)
        '${f.path} ${sha256.convert(await f.readAsBytes())}',
    ].join('\n');
  }

  Future<void> people() async {
    for (final name in ['Kim', 'Dana']) {
      final (code, out) = await cli(['people', 'add', name]);
      expect(code, 0, reason: out);
    }
  }

  Future<String> add(String title, List<String> more) async {
    final r = await json(['media', 'add', title, ...more]);
    expect(r['actions'], hasLength(1), reason: '$r');
    return (r['affected'] as List).first['id'] as String;
  }

  test('history repairs a damaged local copy of a Media row', () async {
    await people();
    final id = await add('Lantern Road', ['--for', 'Kim']);
    // Never the newest row: an open compares that one with the log.
    await add('Glass Harbor', ['--for', 'Kim']);
    // The profile's folder and path separator differ per system.
    final file = root
        .listSync(recursive: true)
        .whereType<File>()
        .singleWhere((f) => f.uri.pathSegments.last == 'local.sqlite');
    final db = sqlite3.open(file.path);
    final table = db
        .select(
          "SELECT name FROM sqlite_schema WHERE type='table' AND name GLOB 'history_*_records'",
        )
        .single['name'];
    db.execute(
      "UPDATE $table SET raw=replace(raw,'\"ops\"','\"opz\"') WHERE seq=(SELECT min(seq) FROM $table WHERE substr(typed,1,1)='M')",
    );
    expect(db.updatedRows, 1);
    db.close();
    final (code, out) = await cli(['history', id, '--format', 'json']);
    expect(code, 0, reason: out);
    expect(out, contains('media.entry'));
  });

  test('a planned show says since when, and planning again keeps it', () async {
    await people();
    final id = await add('Harbor Lights', ['--type', 'Show', '--for', 'Kim']);
    await json(['media', 'plan', id, '--for', 'Kim']);
    Future<Map> play() async =>
        ((await json(['media', 'show', id]))['playthroughs'] as List).single
            as Map;
    final playthrough = (await play())['id'] as String;
    Future<Object?> edit(List<String> more) => json([
      ...['media', 'playthrough', 'edit', id, playthrough, '--for', 'Kim'],
      ...more,
    ]);
    await edit(['--started', '2026-01-02']);
    await json(['media', 'plan', id, '--for', 'Kim', '--goal', 'Credits']);
    await edit(['--state', 'planned']);
    final planned = await play();
    expect(planned['plannedOn'], '2026-01-02', reason: '$planned');
    expect(planned['started'], isNull);
    final (code, out) = await cli(['media', 'show', id]);
    expect(code, 0, reason: out);
    expect(out, contains('planned · Kim · since 2026-01-02'));
  });

  test('no default person: commands for a person need --for', () async {
    await people();
    final r = await json(['media', 'add', 'Lantern Road']);
    expect(r['exit'], isNot(0));
    expect('$r', contains('--for'));
    final ok = await json(['media', 'add', 'Lantern Road', '--queue', 'none']);
    expect(ok['actions'], hasLength(1));
    expect(
      (await json(['media', 'backlog']))['exit'],
      isNot(0),
      reason: 'no person to show',
    );
  });

  test(
    'playthroughs, company, Ongoing objectives, queues and runs per person',
    () async {
      await people();
      final road = await add('Lantern Road', ['--for', 'Kim']);
      final isles = await add('Copper Isles', [
        '--for',
        'Kim',
        '--queue',
        'Together',
      ]);
      final meadow = await add('Endless Meadow', ['--for', 'Kim']);
      var backlog = await json(['media', 'backlog', '--for', 'Kim']);
      expect(
        [for (final r in backlog['rows'] as List) r['entry']['title']],
        ['Endless Meadow', 'Lantern Road'],
      );

      expect(
        (await json([
          'media',
          'start',
          road,
          '--for',
          'Kim',
          '--watcher',
          'Dana',
          '--goal',
          'Credits',
        ]))['actions'],
        hasLength(1),
      );
      await json([
        'media',
        'start',
        isles,
        '--for',
        'Kim',
        '--who',
        'Kim',
        '--who',
        'Dana',
      ]);
      await json(['media', 'start', meadow, '--for', 'Kim', '--ongoing']);
      var kim = await json(['media', 'inprogress', '--for', 'Kim']);
      expect(
        [
          for (final g in kim['groups'] as List)
            '${g['title']}: ${[for (final r in g['rows'] as List) r['title']].join('|')}',
        ],
        ['I play, Dana watches: Lantern Road', 'Together: Copper Isles'],
      );
      final dana = await json(['media', 'inprogress', '--for', 'Dana']);
      expect(
        [for (final g in dana['groups'] as List) g['title']],
        ['Kim plays, I watch', 'Together'],
      );
      expect(
        [
          for (final r
              in (await json(['media', 'ongoing', '--for', 'Kim']))['rows']
                  as List)
            r['title'],
        ],
        ['Endless Meadow'],
      );

      // A source's open objectives move the Ongoing game to In progress.
      expect(
        (await json([
          'media',
          'source',
          'set',
          'tracker',
          '--name',
          'Example tracker',
          '--schedule',
          'hourly',
        ]))['actions'],
        hasLength(1),
      );
      final auto = [
        'media',
        'auto',
        meadow,
        '--source',
        'tracker',
        '--set',
        'objectives={"open":4,"label":"Plan"}',
        '--set',
        'playHours=2.5',
        '--set',
        'watches.Dana/2026-12-01=true',
      ];
      expect((await json(auto))['actions'], hasLength(1));
      expect((await json(auto))['actions'], isEmpty, reason: 'no real change');
      kim = await json(['media', 'inprogress', '--for', 'Kim']);
      expect([
        for (final g in kim['groups'] as List) g['title'],
      ], contains('Solo'));
      final shown = await json(['media', 'show', meadow, '--for', 'Kim']);
      expect(shown['objectives'], {'open': 4, 'label': 'Plan'});
      // The source names Dana, so the hours are hers.
      expect(shown['playHours'], isNull);
      expect(
        (await json(['media', 'show', meadow, '--for', 'Dana']))['playHours'],
        2.5,
      );
      expect((shown['syncedFrom'] as List).single['name'], 'Example tracker');

      // Finish, Drop (row comes back), replay plan.
      await json([
        'media',
        'finish',
        road,
        '--for',
        'Kim',
        '--verdict',
        'Loved it',
        '--date',
        '2026-12-01',
      ]);
      final finished = await json(['media', 'finished', '--for', 'Kim']);
      expect((finished['rows'] as List).single['title'], 'Lantern Road');
      await json(['media', 'drop', isles, '--for', 'Kim']);
      backlog = await json([
        'media',
        'backlog',
        '--for',
        'Kim',
        '--queue',
        'Together',
      ]);
      expect(
        [for (final r in backlog['rows'] as List) r['entry']['title']],
        ['Copper Isles'],
      );

      // A run of a list in the Together queue, moved below the entry.
      await json([
        'media',
        'list',
        'add',
        'Lantern series',
        '--kind',
        'Series',
      ]);
      await json(['media', 'list', 'member', 'Lantern series', road]);
      await json(['media', 'list', 'member', 'Lantern series', isles]);
      final run = await json([
        'media',
        'run',
        'add',
        'Lantern series',
        '--queue',
        'Together',
        '--for',
        'Kim',
        '--goal',
        'campaigns',
        '--key',
        'lantern-together',
      ]);
      expect(run['actions'], hasLength(1));
      await json([
        'media',
        'queue',
        'move',
        'Lantern series Together',
        '--queue',
        'Together',
        '--for',
        'Kim',
        '--after',
        isles,
      ]);
      backlog = await json([
        'media',
        'backlog',
        '--for',
        'Kim',
        '--queue',
        'Together',
      ]);
      expect(
        [
          for (final r in backlog['rows'] as List)
            r['run']?['name'] ?? r['entry']['title'],
        ],
        ['Copper Isles', 'Lantern series'],
      );
      final runRow = (backlog['rows'] as List).last['run'] as Map;
      expect((runRow['done'], runRow['total']), (1, 2));

      // The Together queue is shared: Dana sees the same order and her
      // move reorders it for Kim too.
      List<Object?> titles(Map<String, dynamic> b) => [
        for (final r in b['rows'] as List)
          r['run']?['name'] ?? r['entry']['title'],
      ];
      Future<Map<String, dynamic>> together(String who) =>
          json(['media', 'backlog', '--for', who, '--queue', 'Together']);
      expect(titles(await together('Dana')), [
        'Copper Isles',
        'Lantern series',
      ]);
      await json([
        'media',
        'queue',
        'move',
        'Lantern series Together',
        '--queue',
        'Together',
        '--for',
        'Dana',
        '--to',
        'top',
      ]);
      expect(titles(await together('Kim')), ['Lantern series', 'Copper Isles']);
      expect(titles(await together('Dana')), titles(await together('Kim')));
    },
  );

  test('owned add-ons: under their game, in no queue', () async {
    await people();
    final tide = await add('Tidecaller', ['--for', 'Kim']);
    final r = await json([
      'media', 'owned', tide, '--addon', 'Heron Map Pack', //
      '--platform-text', 'Lumen Station', '--owner', 'Kim',
    ]);
    expect(r['actions'], hasLength(1), reason: '$r');
    final heron = (r['affected'] as List).last['id'] as String;
    var shown = await json(['media', 'show', heron]);
    expect(shown['addonOf'], tide);
    expect(shown['owned'], hasLength(1));
    shown = await json(['media', 'show', tide]);
    expect((shown['addonEntries'] as List).single, {
      'id': heron,
      'title': 'Heron Map Pack',
      'owned': 'owned on Lumen Station (Kim)',
    });
    // One Undo takes back the entry and its copy together.
    final gull = await json([
      'media', 'owned', tide, '--addon', 'Gull Map Pack', //
      '--platform-text', 'Lumen Station', '--owner', 'Kim',
    ]);
    await json(['media', 'undo', '${(gull['actions'] as List).single}']);
    shown = await json(['media', 'show', tide]);
    expect((shown['addonEntries'] as List).single['id'], heron);
    // An entry with a catalogue id gets the entry Include would make; no
    // queue row unless asked.
    final glass = await add('The Glass Trials', [
      '--addon-of', tide, '--set', 'ids.igdb=5201', //
    ]);
    expect(glass, mediaCatalogEntryId('igdb', '5201'));
    final again = await json([
      'media', 'add', 'Glass Trials', '--addon-of', tide, //
      '--set', 'ids.igdb=5201',
    ]);
    expect(again['exit'], isNot(0));
    final backlog = await json(['media', 'backlog', '--for', 'Kim']);
    expect(
      [for (final r in backlog['rows'] as List) r['entry']['title']],
      ['Tidecaller'],
    );
    // Placing an entry that was there, and taking it out again.
    final old = await add('Moonlit Extra', ['--queue', 'none']);
    await json(['media', 'edit', old, '--addon-of', 'Tidecaller']);
    expect((await json(['media', 'show', old]))['addonOf'], tide);
    final deep = await json(['media', 'edit', tide, '--addon-of', old]);
    expect(deep['exit'], isNot(0));
    await json(['media', 'edit', old, '--addon-of', '']);
    expect((await json(['media', 'show', old]))['addonOf'], isNull);
  });

  test('hours and last played per person', () async {
    await people();
    final road = await add('Lantern Road', ['--for', 'Kim']);
    Future<void> auto(String source, List<String> set) async {
      final r = await json([
        'media', 'auto', road, '--source', source, //
        for (final s in set) ...['--set', s],
      ]);
      expect(r['exit'], isNot(1));
      expect(r['error'], isNull);
    }

    await auto('desk', [
      'playHours=31',
      'lastPlayed=2026-03-14',
      'watches.Kim/2026-03-14=true',
    ]);
    await auto('deck', [
      'playHours=2',
      'lastPlayed=2026-09-08',
      'watches.Dana/2026-09-08=true',
    ]);
    Future<(Object?, Object?)> of(String who) async {
      final s = await json(['media', 'show', road, '--for', who]);
      return (s['playHours'], s['lastPlayed']);
    }

    expect(await of('Kim'), (31, '2026-03-14'));
    expect(await of('Dana'), (2, '2026-09-08'));
    await json([
      'media', 'played', road, '--for', 'Dana', '--date', '2026-11-02', //
    ]);
    await json(['media', 'edit', road, '--set', 'playHours.Dana=3.5']);
    expect(await of('Kim'), (31, '2026-03-14'));
    expect(await of('Dana'), (3.5, '2026-11-02'));
    await json(['media', 'edit', road, '--use-auto', 'playHours.Dana']);
    expect(await of('Dana'), (2, '2026-11-02'));
  });

  test('playthrough edit: --hours sets hours, unknown clears them', () async {
    await people();
    final road = await add('Lantern Road', ['--for', 'Kim']);
    await json(['media', 'start', road, '--for', 'Kim']);
    Future<Map<String, dynamic>> active() async {
      final show = await json(['media', 'show', road, '--for', 'Kim']);
      return (show['playthroughs'] as List)
          .cast<Map<String, dynamic>>()
          .singleWhere((p) => p['state'] == 'inProgress');
    }

    final pt = (await active())['id'] as String;
    // Last played as the app shows it: no source yet, so the run's start.
    final shown = await json(['media', 'show', road, '--for', 'Kim']);
    expect(shown['lastPlayed'], (await active())['started']);
    expect(shown['lastPlayedFrom'], 'started');
    expect(shown.containsKey('lastPlayedSources'), isFalse);
    Future<void> hours(String value) async {
      final r = await json([
        'media',
        'playthrough',
        'edit',
        road,
        pt,
        '--hours',
        value,
      ]);
      expect(r['actions'], hasLength(1), reason: '$r');
    }

    await hours('12.5');
    expect((await active())['minutes'], 750);
    await hours('unknown');
    expect((await active())['minutes'], isNull);
  });

  test('plan: intended platform and why; edit and clear the reason', () async {
    await people();
    final road = await add('Lantern Road', ['--for', 'Kim']);
    final r = await json([
      'media',
      'plan',
      road,
      '--for',
      'Kim',
      '--platform',
      'PS3',
      '--platform-reason',
      'The PC port is missing the expansion.',
    ]);
    expect(r['actions'], hasLength(1), reason: '$r');
    Future<Map<String, dynamic>> planned() async {
      final show = await json(['media', 'show', road, '--for', 'Kim']);
      return (show['playthroughs'] as List)
          .cast<Map<String, dynamic>>()
          .singleWhere((p) => p['state'] == 'planned');
    }

    var p = await planned();
    // Picked from IGDB's list: the name and its id (design/media.md §2).
    expect(p['platform'], 'PlayStation 3');
    expect(p['platformIgdb'], '9');
    expect(p['platformReason'], 'The PC port is missing the expansion.');
    // Planning again without them keeps both.
    await json(['media', 'plan', road, '--for', 'Kim', '--goal', '100%']);
    p = await planned();
    expect(p['goal'], '100%');
    expect(p['platformReason'], 'The PC port is missing the expansion.');
    // playthrough edit changes it; empty clears it (the key goes from show).
    await json([
      'media',
      'playthrough',
      'edit',
      road,
      p['id'] as String,
      '--platform-reason',
      'The port was patched; either works.',
    ]);
    expect(
      (await planned())['platformReason'],
      'The port was patched; either works.',
    );
    await json([
      'media',
      'playthrough',
      'edit',
      road,
      p['id'] as String,
      '--platform-reason',
      '',
    ]);
    expect((await planned()).containsKey('platformReason'), isFalse);
    // Starting the plan keeps the platform on the run.
    await json(['media', 'start', road, '--for', 'Kim']);
    final show = await json(['media', 'show', road, '--for', 'Kim']);
    final run = (show['playthroughs'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere((p) => p['state'] == 'inProgress');
    expect(run['platform'], 'PlayStation 3');
    expect(run['platformIgdb'], '9');
  });

  test('two runs of one game: start per company, finish names one', () async {
    await people();
    final farm = await add('Valley Farm', ['--for', 'Kim']);
    final together = await json([
      'media',
      'start',
      farm,
      '--for',
      'Kim',
      '--who',
      'Kim',
      '--who',
      'Dana',
    ]);
    expect(together['actions'], hasLength(1), reason: '$together');
    final solo = await json(['media', 'start', farm, '--for', 'Kim']);
    expect(solo['actions'], hasLength(1), reason: '$solo');
    // The same company again reuses the running one.
    final again = await json([
      'media',
      'start',
      farm,
      '--for',
      'Dana',
      '--who',
      'Kim',
      '--who',
      'Dana',
    ]);
    expect(again['actions'] ?? const [], isEmpty, reason: '$again');

    final groups =
        (await json(['media', 'inprogress', '--for', 'Kim']))['groups'] as List;
    expect(
      [
        for (final g in groups.cast<Map<String, dynamic>>())
          '${g['company']}: ${[for (final r in g['rows'] as List) r['title']].join()}',
      ],
      ['solo: Valley Farm', 'together: Valley Farm'],
    );
    final show = await json(['media', 'show', farm, '--for', 'Kim']);
    final runs = (show['runsInProgress'] as List).cast<Map<String, dynamic>>();
    expect([for (final r in runs) r['company']], ['solo', 'together']);

    // Finish without saying which run is refused; --playthrough picks one.
    final refused = await json(['media', 'finish', farm, '--for', 'Kim']);
    expect(refused['exit'], isNot(0), reason: '$refused');
    expect('$refused', contains('2 runs in progress'));
    final done = await json([
      'media',
      'finish',
      farm,
      '--for',
      'Kim',
      '--playthrough',
      runs.last['playthrough'] as String,
    ]);
    expect(done['actions'], hasLength(1), reason: '$done');
    final after = await json(['media', 'show', farm, '--for', 'Kim']);
    expect(after['runsInProgress'], isNull);
    expect(
      [
        for (final p
            in (after['playthroughs'] as List).cast<Map<String, dynamic>>())
          '${p['state']} ${(p['who'] as List).length}',
      ]..sort(),
      ['finished 2', 'inProgress 1'],
    );
  });

  test('queue add of a finished game dates its row so the row shows', () async {
    await people();
    final road = await add('Lantern Road', ['--for', 'Kim', '--queue', 'none']);
    await json([
      'media',
      'finish',
      road,
      '--for',
      'Kim',
      '--date',
      '2026-01-02',
    ]);
    final r = await json(['media', 'queue', 'add', road, '--for', 'Kim']);
    expect(r['actions'], hasLength(1), reason: '$r');
    final backlog = await json(['media', 'backlog', '--for', 'Kim']);
    expect(
      [for (final row in backlog['rows'] as List) row['entry']?['title']],
      ['Lantern Road'],
    );
    // The row counts from today (rc.12); no planned playthrough.
    expect((backlog['rows'] as List).single['since'], isNotNull);
    final show = await json(['media', 'show', road, '--for', 'Kim']);
    expect(
      [for (final p in show['playthroughs'] as List) p['state']],
      ['finished'],
    );
  });

  test('settings: value read from a file, never echoed or listed', () async {
    const secret = 'invented-secret-4f1c9a';
    final file = File('${root.path}/value')..writeAsStringSync('$secret\n');
    final args = [
      'media',
      'setting',
      'set',
      'igdb.clientSecret',
      '--value-file',
      file.path,
    ];
    final (dryCode, dry) = await cli([...args, '--dry-run']);
    expect(dryCode, 0, reason: dry);
    expect(dry, isNot(contains(secret)));
    final (code, out) = await cli([...args, '--format', 'json']);
    expect(code, 0, reason: out);
    expect(out, isNot(contains(secret)));
    final (_, listed) = await cli(['media', 'sources', '--format', 'json']);
    expect(listed, isNot(contains(secret)));
    expect(
      (jsonDecode(listed) as Map)['settings']['igdb.clientSecret'],
      isTrue,
    );
    final setting = (jsonDecode(out) as Map)['affected'][0]['id'] as String;
    final (historyCode, history) = await cli([
      'history',
      setting,
      '--format',
      'json',
    ]);
    expect(historyCode, 0, reason: history);
    expect(history, contains('media.setting.edit'));
    expect(history, isNot(contains(secret)));
    // The app's Activity names the change, never the value.
    final type = mediaActivityType('setting.edit', {
      'name': 'igdb.clientSecret',
      'value': secret,
    });
    expect(activityLabel(type), 'IGDB key changed');
    final removed = await json([
      'media',
      'setting',
      'set',
      'igdb.clientSecret',
      '--remove',
    ]);
    expect(removed['set'], isFalse);
  });

  test(
    'import plan v2: dry run, planned commit, retry writes nothing',
    () async {
      await people();
      final plan = File('${root.path}/plan.json')
        ..writeAsStringSync(
          jsonEncode({
            'format': 'tandemlog.media-import-plan',
            'version': 2,
            'inputs': [
              {'kind': 'library', 'path': 'library.json', 'sha256': 'e' * 64},
            ],
            'actions': [
              {
                'label': 'Games',
                'entries': [
                  {
                    'key': 'g1',
                    'title': 'Lantern Road',
                    'playthroughs': [
                      {
                        'key': 'p1',
                        'state': 'inProgress',
                        'who': ['Kim'],
                        'watchers': ['Dana'],
                      },
                    ],
                  },
                  {'key': 'g2', 'title': 'Copper Isles'},
                ],
                'queues': [
                  {
                    'person': 'Dana',
                    'queue': 'Solo',
                    'rows': [
                      {'entry': 'g2', 'saved': true},
                    ],
                  },
                ],
              },
            ],
          }),
        );
      final before = await canonicalBytes();
      final refused = await json(['media', 'import', plan.path]);
      expect(refused['exit'], isNot(0));
      final dry = await json(['media', 'import', plan.path, '--dry-run']);
      expect(await canonicalBytes(), before);
      // A dry run says what would be written, never "written" (review
      // 12-14: steps showed status written with an action ID).
      final step = (dry['steps'] as List).single as Map;
      expect((step['status'], step['action']), ('ready', null));
      final (_, dryText) = await cli([
        'media',
        'import',
        plan.path,
        '--dry-run',
      ]);
      expect(dryText, isNot(contains('action(s) written')));
      expect(dryText, contains(': ready'));
      final done = await json([
        'media',
        'import',
        plan.path,
        '--expect-plan',
        dry['planHash'] as String,
      ]);
      expect(done['actions'], hasLength(1), reason: '$done');
      final dana = await json(['media', 'backlog', '--for', 'Dana']);
      expect((dana['rows'] as List).single['saved'], isTrue);
      final again = await json(['media', 'import', plan.path, '--dry-run']);
      final retry = await json([
        'media',
        'import',
        plan.path,
        '--expect-plan',
        again['planHash'] as String,
      ]);
      expect(retry['actions'], isEmpty);

      // A plan naming someone who is not a person here is refused.
      final stranger = File('${root.path}/stranger.json')
        ..writeAsStringSync(
          plan.readAsStringSync().replaceAll('"Dana"', '"Ezra"'),
        );
      final bad = await json(['media', 'import', stranger.path, '--dry-run']);
      expect(bad['exit'], isNot(0));
      expect('$bad', contains('Ezra'));
    },
  );

  Map<String, dynamic> importPlan(List<Map<String, dynamic>> actions) => {
    'format': 'tandemlog.media-import-plan',
    'version': 2,
    'inputs': [
      {'kind': 'library', 'path': 'library.json', 'sha256': 'e' * 64},
    ],
    'actions': actions,
  };

  /// Dry run then planned commit; returns (dry, commit).
  Future<(Map<String, dynamic>, Map<String, dynamic>)> runImport(
    Map<String, dynamic> plan,
    String name,
  ) async {
    final file = File('${root.path}/$name.json')
      ..writeAsStringSync(jsonEncode(plan));
    final dry = await json(['media', 'import', file.path, '--dry-run']);
    if (dry['exit'] != null) return (dry, <String, dynamic>{});
    final done = await json([
      'media',
      'import',
      file.path,
      '--expect-plan',
      dry['planHash'] as String,
    ]);
    return (dry, done);
  }

  final queuedPlan = importPlan([
    {
      'label': 'Games',
      'entries': [
        {'key': 'g:eps', 'title': 'Epsilon'},
        {'key': 'g:zeta', 'title': 'Zeta'},
      ],
      'lists': [
        {
          'key': 'shelf',
          'name': 'Shelf',
          'kind': 'Other',
          'members': [
            {'entry': 'g:eps'},
            {'entry': 'g:zeta'},
          ],
        },
      ],
      'queues': [
        {
          'queue': 'Solo',
          'person': 'Kim',
          'rows': [
            {'entry': 'g:eps'},
            {'entry': 'g:zeta'},
          ],
        },
      ],
    },
  ]);

  test('import retry skips references to an entry a person deleted', () async {
    await people();
    var (_, done) = await runImport(queuedPlan, 'first');
    expect(done['actions'], hasLength(1), reason: '$done');
    final zeta = await json(['media', 'show', 'Zeta']);
    final del = await json(['media', 'edit', zeta['id'] as String, '--delete']);
    expect(del['exit'], isNull, reason: '$del');
    // A later plan also edits the deleted entry and puts it on a new list.
    final retried = importPlan([
      {
        ...(queuedPlan['actions'] as List).single as Map<String, dynamic>,
        'edits': [
          {
            'entry': 'g:zeta',
            'manual': {'target': 'Credits'},
          },
        ],
      },
      {
        'label': 'More',
        'lists': [
          {
            'key': 'other',
            'name': 'Other shelf',
            'kind': 'Other',
            'members': [
              {'entry': 'g:zeta'},
              {'entry': 'g:eps'},
            ],
          },
        ],
      },
    ]);
    final before = await canonicalBytes();
    final (dry, retry) = await runImport(retried, 'retry');
    expect(dry['exit'], isNull, reason: '$dry');
    final steps = dry['steps'] as List;
    expect(steps.first['status'], 'present', reason: '$dry');
    expect(steps.first['deletedEntryKeys'], ['g:zeta'], reason: '$dry');
    expect(retry['actions'], hasLength(1), reason: '$retry');
    expect(await canonicalBytes(), isNot(before));
    final lists = await json(['media', 'lists']);
    final other = (lists['lists'] as List).firstWhere(
      (l) => l['name'] == 'Other shelf',
    );
    expect(other['total'], 1, reason: '$lists');
    // A key that never named an entry is still refused.
    final (bad, _) = await runImport(
      importPlan([
        {
          'label': 'Bad',
          'queues': [
            {
              'queue': 'Solo',
              'person': 'Kim',
              'rows': [
                {'entry': 'g:never'},
              ],
            },
          ],
        },
      ]),
      'bad',
    );
    expect(bad['error']['kind'], 'validation', reason: '$bad');
  });

  test(
    'import retry leaves a queue row a person removed, and writes nothing',
    () async {
      await people();
      var (_, done) = await runImport(queuedPlan, 'first');
      expect(done['actions'], hasLength(1), reason: '$done');
      final removed = await json([
        'media',
        'queue',
        'remove',
        'Epsilon',
        '--for',
        'Kim',
      ]);
      expect(removed['exit'], isNull, reason: '$removed');
      final before = await canonicalBytes();
      final (dry, retry) = await runImport(queuedPlan, 'retry');
      expect(
        (dry['steps'] as List).single['status'],
        'present',
        reason: '$dry',
      );
      expect((dry['steps'] as List).single['queueRows'], 0, reason: '$dry');
      expect(retry['actions'], isEmpty, reason: '$retry');
      expect(await canonicalBytes(), before);
      final backlog = await json(['media', 'backlog', '--for', 'Kim']);
      expect(
        [for (final r in backlog['rows'] as List) r['entry']?['title']],
        ['Zeta'],
      );
    },
  );

  test('import refuses a list, run or slot key used twice', () async {
    await people();
    final entries = [
      {'key': 'g:a', 'title': 'Alpha'},
    ];
    List<Map<String, dynamic>> list(String key) => [
      {
        'key': key,
        'name': 'Shelf $key',
        'kind': 'Other',
        'members': [
          {'entry': 'g:a'},
        ],
      },
    ];
    for (final (what, actions) in [
      (
        'list',
        [
          {'label': 'one', 'entries': entries, 'lists': list('L')},
          {'label': 'two', 'lists': list('L')},
        ],
      ),
      (
        'slot',
        [
          {
            'label': 'one',
            'slots': [
              {'key': 'S', 'name': 'Slot A', 'person': 'Kim'},
              {'key': 'S', 'name': 'Slot B', 'person': 'Dana'},
            ],
          },
        ],
      ),
      (
        'run',
        [
          {
            'label': 'one',
            'entries': entries,
            'lists': list('L'),
            'runs': [
              {'key': 'R', 'list': 'L', 'queue': 'Solo', 'person': 'Kim'},
              {'key': 'R', 'list': 'L', 'queue': 'Solo', 'person': 'Dana'},
            ],
          },
        ],
      ),
    ]) {
      final (dry, _) = await runImport(importPlan(actions), what);
      expect(dry['error']?['kind'], 'validation', reason: '$what $dry');
      expect('${dry['error']['message']}', contains('repeats'));
    }
  });

  test('names without their accents; an exact name wins', () async {
    await people();
    Future<String> list(String name, String kind) async =>
        ((await json([
                      'media',
                      'list',
                      'add',
                      name,
                      '--kind',
                      kind,
                    ]))['affected']
                    as List)
                .first['id']
            as String;
    final vale = await list('Lémon Vale', 'Series');
    var r = await json([
      'media',
      'slot',
      'add',
      'Evenings',
      '--for',
      'Kim',
      '--series',
      'lemon vale',
    ]);
    expect(r['actions'], hasLength(1), reason: '$r');
    final slots = (await json([
      'media',
      'inprogress',
      '--for',
      'Kim',
    ]))['openSlots'];
    expect((slots as List).single['follows'], vale);
    // A second list with the plain name: the exact name means that one, in
    // both spellings, and a third spelling is ambiguous.
    final plain = await list('Lemon Vale', 'Other');
    expect((await json(['media', 'list', 'LEMON VALE']))['id'], plain);
    expect((await json(['media', 'list', 'lémon vale']))['id'], vale);
    r = await json(['media', 'list', 'lemón vale']);
    expect(r['error']?['kind'], 'ambiguous_id', reason: '$r');
  });

  test('empty slots under shows in progress solo read Solo', () async {
    await people();
    await json(['media', 'slot', 'add', 'Handheld', '--for', 'Kim']);
    final show = await add('Glass Weather', ['--type', 'Show', '--for', 'Kim']);
    await json([
      'media',
      'auto',
      show,
      '--source',
      'tracker',
      '--set',
      'episodes=4',
    ]);
    await json([
      'media',
      'watched',
      show,
      '--for',
      'Kim',
      '--episode',
      's1e1-e2',
    ]);
    final (_, out) = await cli(['media', 'inprogress', '--for', 'Kim']);
    final lines = out.trim().split('\n');
    final film = lines.indexOf('Just me'), solo = lines.indexOf('Solo');
    expect(film, 0, reason: '$lines');
    expect(solo, greaterThan(film), reason: '$lines');
    expect(lines[solo + 1], contains('Handheld'));
  });

  test('drop of a season watched as part of its show drops the show', () async {
    await people();
    Future<String> title(String name, String type, String tmdb, int n) async {
      final id = await add(name, ['--type', type, '--queue', 'none']);
      await json([
        'media',
        'auto',
        id,
        '--source',
        'tracker',
        '--set',
        'episodes=$n',
        '--set',
        'ids.tmdb="$tmdb"',
      ]);
      return id;
    }

    final show = await title('Glass Weather', 'Show', 'tv:41', 8);
    final season = await title(
      'Glass Weather: Season 1',
      'Season',
      'tv/41/season/1',
      4,
    );
    await json([
      'media',
      'watched',
      season,
      '--for',
      'Kim',
      '--episode',
      's1e1',
    ]);
    final (_, out) = await cli(['media', 'drop', season, '--for', 'Kim']);
    expect(out, contains('Dropped Glass Weather.'));
    final rows = (await json([
      'media',
      'inprogress',
      '--for',
      'Kim',
    ]))['groups'];
    expect(rows, isEmpty);
    final dropped = await json([
      'media',
      'finished',
      '--for',
      'Kim',
      '--dropped',
    ]);
    expect((dropped['rows'] as List).single['entry'] ?? dropped, isNotNull);
    expect('${dropped['rows']}', contains(show));
  });

  test('slot edit: rename, a series slot needs a series, delete', () async {
    await people();
    var r = await json([
      'media',
      'slot',
      'add',
      'Handheld',
      '--for',
      'Kim',
      '--key',
      'handheld',
    ]);
    expect(r['actions'], hasLength(1), reason: '$r');
    Future<List> open() async =>
        (await json(['media', 'inprogress', '--for', 'Kim']))['openSlots']
            as List;
    expect([for (final s in await open()) s['name']], ['Handheld']);
    r = await json(['media', 'slot', 'edit', 'Handheld', '--name', 'Portable']);
    expect(r['actions'], hasLength(1), reason: '$r');
    // A series slot needs its series, new or changed.
    for (final args in [
      ['edit', 'Portable', '--candidates', 'series'],
      ['add', 'Evenings', '--for', 'Kim', '--candidates', 'series'],
    ]) {
      final refused = await json(['media', 'slot', ...args]);
      expect(refused['error']?['kind'], 'validation', reason: '$refused');
      expect('${refused['error']['message']}', contains('needs a series'));
    }
    expect([for (final s in await open()) s['name']], ['Portable']);
    // Nothing differs: no action.
    r = await json(['media', 'slot', 'edit', 'Portable', '--name', 'Portable']);
    expect(r['actions'], isEmpty, reason: '$r');
    r = await json(['media', 'slot', 'edit', 'Portable', '--delete']);
    expect(r['actions'], hasLength(1), reason: '$r');
    expect(await open(), isEmpty);
  });

  test('run edit --last/--in-order and a slot that follows one series '
      '(rc.11)', () async {
    await people();
    await json(['media', 'list', 'add', 'Odyssey', '--kind', 'Series']);
    final a = await add('Odyssey Andromeda', [
      '--queue',
      'none',
      '--set',
      'released="2001-01-01"',
    ]);
    final b = await add('Odyssey Legendary', [
      '--queue',
      'none',
      '--set',
      'released="2002-01-01"',
    ]);
    await json(['media', 'list', 'member', 'Odyssey', a]);
    await json(['media', 'list', 'member', 'Odyssey', b]);
    var r = await json([
      'media',
      'run',
      'add',
      'Odyssey',
      '--queue',
      'Solo',
      '--for',
      'Kim',
    ]);
    expect(r['actions'], hasLength(1), reason: '$r');
    Future<Map> run() async =>
        ((await json(['media', 'list', 'Odyssey']))['runDetails'] as List)
                .single
            as Map;
    expect((await run())['nextEntry']['title'], 'Odyssey Andromeda');
    r = await json(['media', 'run', 'edit', 'Odyssey Solo', '--last', a]);
    expect(r['actions'], hasLength(1), reason: '$r');
    var details = await run();
    expect(details['nextEntry']['title'], 'Odyssey Legendary');
    expect(
      [for (final m in details['last'] as List) m['title']],
      ['Odyssey Andromeda'],
    );
    expect(details['total'], 2);
    r = await json([
      'media',
      'run',
      'edit',
      'Odyssey Solo',
      '--last',
      a,
      '--in-order',
      a,
    ]);
    expect(r['error']?['kind'], 'validation', reason: '$r');
    r = await json(['media', 'run', 'edit', 'Odyssey Solo', '--in-order', a]);
    expect(r['actions'], hasLength(1), reason: '$r');
    details = await run();
    expect(details['nextEntry']['title'], 'Odyssey Andromeda');
    expect(details.containsKey('last'), isFalse);

    // Counting from a date (rc.12): the run's day, members of their own.
    await json(['media', 'start', a, '--for', 'Kim']);
    await json(['media', 'finish', a, '--for', 'Kim', '--date', '2024-02-10']);
    expect((await run())['done'], 1);
    Future<Map> edit(List<String> args) async {
      final r = await json(['media', 'run', 'edit', 'Odyssey Solo', ...args]);
      expect(r['actions'], hasLength(1), reason: '$r');
      return run();
    }

    details = await edit(['--since', '2025-01-01']);
    expect((details['since'], details['done']), ('2025-01-01', 0));
    expect(details['toReplay'], 1);
    details = await edit(['--count-earlier', a]);
    expect(details['done'], 1);
    expect((details['countEarlier'] as List).single['id'], a);
    details = await edit(['--as-run', a]);
    expect(details['done'], 0);
    details = await edit(['--since', 'none', '--replay', '$a=2025-02-01']);
    expect(details['since'], isNull);
    expect(details['done'], 0);
    expect((details['replay'] as List).single['since'], '2025-02-01');
    details = await edit(['--as-run', a]);
    expect(details['done'], 1);
    for (final bad in [
      ['--since', '2025-01'],
      ['--replay', a, '--count-earlier', a],
    ]) {
      r = await json(['media', 'run', 'edit', 'Odyssey Solo', ...bad]);
      expect(r['error']?['kind'], 'validation', reason: '$bad: $r');
    }
    // Waiting again, it is the run's Next below.
    await edit(['--replay', a]);
    // A finished game added to the backlog waits from today on.
    await json(['media', 'queue', 'add', a, '--queue', 'Solo', '--for', 'Kim']);
    final solo = await json(['media', 'backlog', '--for', 'Kim']);
    expect(
      jsonEncode(solo),
      contains(RegExp('"since":"\\d{4}-\\d\\d-\\d\\d"')),
      reason: '$solo',
    );
    // A source's watches: who, which day; names in, names out.
    final film = await add('Paper Comet', ['--type', 'Movie', '--for', 'Kim']);
    r = await json([
      'media',
      'auto',
      film,
      '--source',
      'example',
      '--set',
      'watches.Kim/2025-03-01=true',
      '--set',
      'watches.Dana/2025-03-02=true',
    ]);
    expect(r['actions'], hasLength(1), reason: '$r');
    var shown = await json(['media', 'show', film]);
    expect(shown['lastWatched'], {'Dana': '2025-03-02', 'Kim': '2025-03-01'});
    await json([
      'media',
      'auto',
      film,
      '--source',
      'example',
      '--clear',
      'watches.Dana/2025-03-02',
    ]);
    shown = await json(['media', 'show', film]);
    expect(shown['watches'], [
      {'person': 'Kim', 'day': '2025-03-01'},
    ]);

    // A slot that follows Odyssey: named once, suggests its Next game.
    r = await json([
      'media',
      'slot',
      'add',
      'Odyssey',
      '--for',
      'Kim',
      '--series',
      'Odyssey',
    ]);
    expect(r['actions'], hasLength(1), reason: '$r');
    Future<List> open() async =>
        (await json(['media', 'inprogress', '--for', 'Kim']))['openSlots']
            as List;
    var slot = (await open()).single as Map;
    expect(slot['candidate']['title'], 'Odyssey Andromeda');
    expect(slot['follows'], isNotNull);
    final (_, text) = await cli(['media', 'inprogress', '--for', 'Kim']);
    expect(
      text,
      contains('Solo\nEmpty Odyssey slot · next: Odyssey Andromeda'),
    );
    // Not a Series list, or none: refused.
    await json(['media', 'list', 'add', 'Shelf', '--kind', 'Other']);
    r = await json(['media', 'slot', 'edit', 'Odyssey', '--series', 'Shelf']);
    expect(r['error']?['kind'], 'validation', reason: '$r');
    r = await json(['media', 'slot', 'edit', 'Odyssey', '--series', '']);
    expect(r['error']?['kind'], 'validation', reason: '$r');
    slot = (await open()).single as Map;
    expect(slot['follows'], isNotNull);
    // A tags slot follows nothing.
    r = await json([
      'media',
      'slot',
      'edit',
      'Odyssey',
      '--candidates',
      'tags',
      '--series',
      'Odyssey',
    ]);
    expect(r['error']?['kind'], 'validation', reason: '$r');
    // Its series is gone: it can't be set to follow it again.
    r = await json(['media', 'list', 'edit', 'Odyssey', '--delete']);
    expect(r['error'], isNull, reason: '$r');
    r = await json([
      'media',
      'slot',
      'edit',
      'Odyssey',
      '--candidates',
      'series',
    ]);
    expect(r['error']?['kind'], 'validation', reason: '$r');
  });

  test(
    'queue move --to-queue moves a row to the other queue as one action',
    () async {
      await people();
      final road = await add('Lantern Road', ['--for', 'Kim']);
      await add('Copper Isles', ['--for', 'Kim']);
      List<Object?> titles(Map<String, dynamic> b) => [
        for (final r in b['rows'] as List)
          r['run']?['name'] ?? r['entry']['title'],
      ];
      Future<Map<String, dynamic>> backlog(String queue) =>
          json(['media', 'backlog', '--for', 'Kim', '--queue', queue]);
      expect(titles(await backlog('Solo')), ['Copper Isles', 'Lantern Road']);
      final both = await json([
        'media',
        'queue',
        'move',
        road,
        '--for',
        'Kim',
        '--to-queue',
        'Together',
        '--to',
        'top',
      ]);
      expect(both['exit'], isNot(0), reason: 'one destination only');
      final moved = await json([
        'media',
        'queue',
        'move',
        road,
        '--for',
        'Kim',
        '--to-queue',
        'Together',
      ]);
      expect(moved['actions'], hasLength(1), reason: '$moved');
      expect(titles(await backlog('Solo')), ['Copper Isles']);
      expect(titles(await backlog('Together')), ['Lantern Road']);
      final undone = await json([
        'media',
        'undo',
        (moved['actions'] as List).single as String,
      ]);
      expect(undone['actions'], hasLength(1), reason: '$undone');
      expect(titles(await backlog('Solo')), ['Copper Isles', 'Lantern Road']);
      expect(titles(await backlog('Together')), isEmpty);

      // A run moves with its owner: Together's run becomes Kim's Solo run.
      await json([
        'media',
        'list',
        'add',
        'Lantern series',
        '--kind',
        'Series',
      ]);
      await json(['media', 'list', 'member', 'Lantern series', road]);
      await json([
        'media',
        'run',
        'add',
        'Lantern series',
        '--queue',
        'Together',
        '--for',
        'Kim',
        '--key',
        'lantern-together',
      ]);
      final runMoved = await json([
        'media',
        'queue',
        'move',
        'Lantern series Together',
        '--queue',
        'Together',
        '--for',
        'Kim',
        '--to-queue',
        'Solo',
      ]);
      expect(runMoved['actions'], hasLength(1), reason: '$runMoved');
      final solo = await backlog('Solo');
      expect(titles(solo).first, 'Lantern series');
      final run = (solo['rows'] as List).first['run'] as Map;
      expect(run['queue'], 'Solo');
      expect(titles(await backlog('Together')), isEmpty);
      final dana = await json([
        'media',
        'backlog',
        '--for',
        'Dana',
        '--queue',
        'Together',
      ]);
      expect(titles(dana), isEmpty);
    },
  );

  test('Undo of a whole action; stale rev writes nothing', () async {
    await people();
    final id = await add('Lantern Road', ['--for', 'Kim']);
    final shown = await json(['media', 'show', id]);
    final started = await json([
      'media',
      'start',
      id,
      '--for',
      'Kim',
      '--if-rev',
      shown['rev'] as String,
    ]);
    expect(started['actions'], hasLength(1));
    final bytes = await canonicalBytes();
    final stale = await json([
      'media',
      'finish',
      id,
      '--for',
      'Kim',
      '--if-rev',
      shown['rev'] as String,
    ]);
    expect(stale['exit'], isNot(0));
    expect(await canonicalBytes(), bytes);
    final undone = await json([
      'media',
      'undo',
      (started['actions'] as List).single as String,
    ]);
    expect(undone['actions'], hasLength(1));
    final kim = await json(['media', 'inprogress', '--for', 'Kim']);
    expect(kim['groups'], isEmpty);
  });

  test('a list over the output cap pages by its members', () async {
    await people();
    await json(['media', 'list', 'add', 'Long series', '--kind', 'Other']);
    final ids = <String>[];
    for (var i = 0; i < 60; i++) {
      final id = await add('Long game $i ${'x' * 450}', ['--queue', 'none']);
      await json(['media', 'list', 'member', 'Long series', id]);
      ids.add(id);
    }
    final seen = <String>[];
    String? cursor;
    for (var pages = 0; ; pages++) {
      expect(pages, lessThan(10), reason: 'the cursor must advance');
      final (code, out) = await cli([
        'media',
        'list',
        'Long series',
        '--limit',
        '100',
        if (cursor != null) ...['--cursor', cursor],
        '--format',
        'json',
      ]);
      expect(code, 0, reason: out);
      expect(utf8.encode(out).length, lessThanOrEqualTo(32 * 1024));
      final page = jsonDecode(out) as Map;
      seen.addAll([for (final m in page['members'] as List) m['id']]);
      cursor = page['next'] as String?;
      if (cursor == null) break;
      expect(page['truncated'], true);
      expect(page['shown'], (page['members'] as List).length);
    }
    expect(seen, ids);
    // jsonl streams the members.
    final (_, lines) = await cli([
      'media',
      'list',
      'Long series',
      '--limit',
      '100',
      '--format',
      'jsonl',
    ]);
    expect([
      for (final l in const LineSplitter().convert(lines)) jsonDecode(l)['id'],
    ], ids);
  });

  test('media list --full gives each member as media show does', () async {
    await people();
    await json(['media', 'list', 'add', 'Mixed series', '--kind', 'Series']);
    final game = await add('Lantern Road', ['--queue', 'none']);
    final film = await add('Lantern: The Movie', [
      '--queue',
      'none',
      '--type',
      'Movie',
      '--set',
      'ids.wiki="https://example.org/wiki/Lantern_film"',
    ]);
    await json([
      'media',
      'notes',
      'set',
      film,
      '--text',
      'US release: 2001-02-03',
    ]);
    await json([
      'media',
      'finish',
      film,
      '--for',
      'Kim',
      '--date',
      '2023-04-05',
      '--level',
      'Watched',
    ]);
    await json(['media', 'list', 'member', 'Mixed series', game]);
    await json(['media', 'list', 'member', 'Mixed series', film]);
    final plain = await json(['media', 'list', 'Mixed series']);
    expect((plain['members'] as List).first, isNot(contains('notes')));
    final (code, out) = await cli([
      'media',
      'list',
      'Mixed series',
      '--full',
      '--for',
      'Kim',
      '--limit',
      '100',
      '--format',
      'jsonl',
    ]);
    expect(code, 0, reason: out);
    final rows = [
      for (final l in const LineSplitter().convert(out))
        jsonDecode(l) as Map<String, Object?>,
    ];
    expect([for (final r in rows) r['id']], containsAll([game, film]));
    final f = rows.firstWhere((r) => r['id'] == film);
    expect((f['ids'] as Map)['wiki'], 'https://example.org/wiki/Lantern_film');
    expect(f['notes'], 'US release: 2001-02-03');
    expect(
      [for (final p in f['playthroughs'] as List) (p as Map)['finished']],
      ['2023-04-05'],
    );
    expect(f['state'], 'finished');
    expect(f, contains('isNext'));
    // Same facts as media show.
    final show = await json(['media', 'show', film]);
    expect(f['notes'], show['notes']);
    expect(f['display'], show['display']);
  });

  test('notes: one undated field; imported, get, set, append, list notes, '
      'Undo', () async {
    await people();
    final plan = File('${root.path}/plan.json')
      ..writeAsStringSync(
        jsonEncode({
          'format': 'tandemlog.media-import-plan',
          'version': 2,
          'inputs': [
            {'kind': 'library', 'path': 'library.json', 'sha256': 'f' * 64},
          ],
          'actions': [
            {
              'label': 'Notes',
              'entries': [
                {
                  'key': 'g1',
                  'title': 'Lantern Road',
                  'notes': 'Guide: https://guide.example.test',
                },
              ],
              'lists': [
                {
                  'key': 'l1',
                  'name': 'Lantern series',
                  'kind': 'Series',
                  'notes': 'Release order.',
                  'members': [
                    {'entry': 'g1'},
                  ],
                },
              ],
            },
          ],
        }),
      );
    final dryImport = await json(['media', 'import', plan.path, '--dry-run']);
    expect(dryImport['planHash'], isA<String>(), reason: '$dryImport');
    await json([
      'media',
      'import',
      plan.path,
      '--expect-plan',
      dryImport['planHash'] as String,
    ]);
    final shown = await json(['media', 'show', 'Lantern Road']);
    expect(shown['notes'], 'Guide: https://guide.example.test');
    expect(
      (await json([
        'media',
        'notes',
        'get',
        '--list',
        'Lantern series',
      ]))['notes'],
      'Release order.',
    );
    final again = await json(['media', 'import', plan.path, '--dry-run']);
    expect(
      ((again['steps'] as List).single as Map)['status'],
      isNot('written'),
      reason: '$again',
    );

    // Set, append, get; list notes through list edit.
    await json(['media', 'notes', 'set', 'Lantern Road', '--append', 'Co-op.']);
    final got = await json(['media', 'notes', 'get', 'Lantern Road']);
    expect(got['notes'], 'Guide: https://guide.example.test\n\nCo-op.');
    final edited = await json([
      'media',
      'list',
      'edit',
      'Lantern series',
      '--notes',
      'Release order; films too.',
    ]);
    expect(edited['exit'], isNull, reason: '$edited');
    expect(
      (await json([
        'media',
        'notes',
        'get',
        '--list',
        'Lantern series',
      ]))['notes'],
      'Release order; films too.',
    );
    // Undo of the append takes it back.
    final set = await json([
      'media',
      'notes',
      'set',
      'Lantern Road',
      '--text',
      'Replaced.',
    ]);
    final undo = await json([
      'media',
      'undo',
      (set['actions'] as List).single as String,
    ]);
    expect(undo['exit'], isNull, reason: '$undo');
    expect(
      (await json(['media', 'notes', 'get', 'Lantern Road']))['notes'],
      'Guide: https://guide.example.test\n\nCo-op.',
    );
    // An entry or --list, and --text or --append, never both.
    expect(
      (await json(['media', 'notes', 'set', 'Lantern Road']))['exit'],
      isNot(0),
    );
    expect((await json(['media', 'notes', 'get']))['exit'], isNot(0));
  });

  test('playthrough notes: set, get, shown and found beside the entry\'s, '
      'Undo', () async {
    await people();
    await add('Lantern Road', ['--queue', 'none']);
    for (final who in ['Kim', 'Dana']) {
      final done = await json([
        'media',
        'playthrough',
        'edit',
        'Lantern Road',
        'new',
        '--state',
        'inProgress',
        '--who',
        who,
        '--for',
        who,
      ]);
      expect(done['exit'], isNull, reason: '$done');
    }
    Future<List<Map>> runs() async =>
        ((await json(['media', 'show', 'Lantern Road']))['playthroughs']
                as List)
            .cast<Map>();
    final [first, second] = [for (final p in await runs()) p['id'] as String];
    await json(['media', 'notes', 'set', 'Lantern Road', '--text', 'Bells.']);
    final set = await json([
      'media',
      'notes',
      'set',
      'Lantern Road',
      '--playthrough',
      second,
      '--text',
      'Moss at the mill.',
    ]);
    expect(set['exit'], isNull, reason: '$set');
    expect(set['playthrough'], second);
    await json([
      'media',
      'notes',
      'set',
      'Lantern Road',
      '--playthrough',
      second,
      '--append',
      'Two are grown.',
    ]);
    Future<Object?> get([String? run]) async => (await json([
      'media',
      'notes',
      'get',
      'Lantern Road',
      if (run != null) ...['--playthrough', run],
    ]))['notes'];
    expect(await get(second), 'Moss at the mill.\n\nTwo are grown.');
    expect(await get(first), '');
    expect(await get(), 'Bells.');
    expect(
      {for (final p in await runs()) p['id']: p['notes']},
      {first: null, second: 'Moss at the mill.\n\nTwo are grown.'},
    );
    final found = await json(['media', 'search', 'moss at the']);
    expect(found['total'], 1);
    // Undo of the first save keeps what was appended to it.
    final undo = await json([
      'media',
      'undo',
      (set['actions'] as List).single as String,
    ]);
    expect(undo['exit'], isNull, reason: '$undo');
    expect('${await get(second)}'.trim(), 'Two are grown.');
    // A playthrough is an entry's, never a list's; an unknown one is refused.
    for (final wrong in [
      ['Lantern Road', '--playthrough', '00000000'],
      ['--list', 'x', '--playthrough', second],
    ]) {
      expect(
        (await json(['media', 'notes', 'get', ...wrong]))['exit'],
        isNot(0),
        reason: '$wrong',
      );
    }
  });

  test('ids.tmdb: kind/ID is accepted and stored as kind:ID', () async {
    final film = await add('Paper Comet', [
      '--queue',
      'none',
      '--type',
      'Movie',
    ]);
    final r = await json([
      'media',
      'edit',
      film,
      '--set',
      'ids.tmdb=movie/701',
    ]);
    expect(r['exit'], isNull, reason: '$r');
    final shown = await json(['media', 'show', film]);
    expect((shown['ids'] as Map)['tmdb'], 'movie:701');
  });

  test(
    'ids.tmdb: readable forms are normalised, a bare number is refused',
    () async {
      await people();
      final film = await add('Paper Comet', [
        '--queue',
        'none',
        '--type',
        'Movie',
      ]);
      Future<Object?> stored(String value) async {
        final r = await json([
          'media',
          'edit',
          film,
          '--set',
          'ids.tmdb=$value',
        ]);
        expect(r['exit'], isNull, reason: '$value $r');
        return ((await json(['media', 'show', film]))['ids'] as Map)['tmdb'];
      }

      expect(await stored('Movie/348'), 'movie:348');
      expect(await stored('TV:12'), 'tv:12');
      expect(
        await stored('https://www.themoviedb.org/movie/949-some-title'),
        'movie:949',
      );
      expect(await stored('themoviedb.org/tv/1399?language=en'), 'tv:1399');
      // A season link stays a season path: it names no title.
      expect(
        await stored('https://www.themoviedb.org/tv/1399-x/season/2'),
        'tv/1399/season/2',
      );
      for (final bad in [
        '603',
        '"603"',
        'tt0133093',
        'https://example.org/movie/5',
      ]) {
        final r = await json(['media', 'edit', film, '--set', 'ids.tmdb=$bad']);
        expect(r['error']?['kind'], 'validation', reason: '$bad $r');
        expect('${r['error']['message']}', contains('movie:ID'), reason: bad);
      }
      final auto = await json([
        'media',
        'auto',
        film,
        '--source',
        'jellyfin',
        '--set',
        'ids.tmdb=14160',
      ]);
      expect(auto['error']?['kind'], 'validation', reason: '$auto');

      Map<String, dynamic> plan(Object tmdb) => {
        'format': 'tandemlog.media-import-plan',
        'version': 2,
        'inputs': [
          {'kind': 'library', 'path': 'library.json', 'sha256': 'e' * 64},
        ],
        'actions': [
          {
            'label': 'Films',
            'entries': [
              {
                'key': 'f:1',
                'title': 'Glass Harbour',
                'type': 'Movie',
                'auto': {
                  'ids': {'tmdb': tmdb},
                },
              },
            ],
          },
        ],
      };
      final numeric = File('${root.path}/numeric.json')
        ..writeAsStringSync(jsonEncode(plan(329865)));
      final refused = await json([
        'media',
        'import',
        numeric.path,
        '--dry-run',
      ]);
      expect(refused['error']?['kind'], 'validation', reason: '$refused');
      expect('${refused['error']['message']}', contains('movie:ID'));
      final linked = File('${root.path}/linked.json')
        ..writeAsStringSync(
          jsonEncode(plan('https://www.themoviedb.org/movie/77-glass')),
        );
      final dry = await json(['media', 'import', linked.path, '--dry-run']);
      expect('${dry['effects']}', contains('movie:77'), reason: '$dry');
    },
  );

  test('MCP lists the Media tools with read-only hints on reads', () async {
    final server = McpServer(environment: env, profile: 'default');
    final list = await server.handle(
      jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'tools/list'}),
    );
    final annotations = {
      for (final t in (list!['result'] as Map)['tools'] as List)
        t['name']: t['annotations'],
    };
    for (final read in [
      'media_inprogress',
      'media_ongoing',
      'media_backlog',
      'media_finished',
      'media_show',
      'media_sources',
    ]) {
      expect(annotations[read]?['readOnlyHint'], isTrue, reason: read);
    }
    for (final write in [
      'media_source_set',
      'media_auto',
      'media_setting_set',
      'media_import',
    ]) {
      expect(annotations[write]?['readOnlyHint'], isFalse, reason: write);
    }
    // Every tool that can delete, remove, clear or replace what a person
    // entered is destructive (notes set replaces or clears the notes, list
    // member --remove, auto --clear/--replace, notes migrate drop).
    final destructive = {
      'media_edit',
      'media_notes_set',
      'media_owned',
      'media_playthrough_edit',
      'media_queue_remove',
      'media_run_edit',
      'media_slot_edit',
      'media_list_edit',
      'media_list_member',
      'media_auto',
      'media_setting_set',
      'media_undo',
    };
    for (final e in annotations.entries) {
      if (!(e.key as String).startsWith('media_')) continue;
      expect(
        e.value['destructiveHint'],
        destructive.contains(e.key),
        reason: '${e.key}',
      );
    }
  });

  test(
    'media watched: films and shows are watched, not started (rc.8)',
    () async {
      await people();
      final film = await add('Paper Comet', [
        '--type',
        'Movie',
        '--for',
        'Kim',
      ]);
      final show = await add('Tin Lantern', ['--type', 'Show', '--for', 'Kim']);
      final game = await add('Lantern Road', ['--for', 'Kim']);
      expect(
        (await json([
          'media',
          'auto',
          show,
          '--source',
          'tracker',
          '--set',
          'episodes=4',
        ]))['actions'],
        hasLength(1),
      );
      expect(
        (await json(['media', 'watched', game, '--for', 'Kim']))['exit'],
        isNot(0),
      );
      expect(
        (await json(['media', 'watched', show, '--for', 'Kim']))['exit'],
        isNot(0),
      );
      expect(
        (await json([
          'media',
          'watched',
          film,
          '--for',
          'Kim',
          '--episode',
          's1e1',
        ]))['exit'],
        isNot(0),
      );
      await json([
        'media',
        'watched',
        show,
        '--for',
        'Kim',
        '--episode',
        's1e1-e2',
      ]);
      var shown = await json(['media', 'show', show, '--for', 'Kim']);
      expect(shown['watched'], {'Kim': 2});
      final kim = await json(['media', 'inprogress', '--for', 'Kim']);
      expect([for (final g in kim['groups'] as List) g['title']], ['Just me']);
      await json([
        'media',
        'watched',
        show,
        '--for',
        'Kim',
        '--episode',
        'S1E3-S1E4',
      ]);
      shown = await json(['media', 'show', show, '--for', 'Kim']);
      expect(
        [for (final p in shown['playthroughs'] as List) (p as Map)['state']],
        ['finished'],
      );
      final r = await json([
        'media',
        'watched',
        film,
        '--for',
        'Kim',
        '--who',
        'Kim',
        '--who',
        'Dana',
      ]);
      expect(r['actions'], hasLength(1), reason: '$r');
      shown = await json(['media', 'show', film, '--for', 'Dana']);
      expect(
        [for (final p in shown['playthroughs'] as List) (p as Map)['state']],
        ['finished'],
      );
    },
  );
}
