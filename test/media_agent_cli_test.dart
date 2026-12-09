@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/agent/agent_workspace.dart';
import 'package:tandemlog/agent/cli.dart';
import 'package:tandemlog/agent/mcp_server.dart';
import 'package:tandemlog/text/native_text_engine.dart';

/// In-process `tandemlog-cli media …` against private synthetic workspaces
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
      'Vex-media',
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

  Future<void> fiveSlots() async {
    for (final (i, name) in [
      'One-handed retro',
      'Modern',
      'Dual-screen handheld',
      'Series',
      'Hester watches',
    ].indexed) {
      final r = await json([
        'media',
        'slot',
        'add',
        name,
        '--key',
        name.toLowerCase(),
        '--position',
        '$i',
      ]);
      expect(r['actions'], hasLength(1), reason: '$r');
    }
    // A retry with the same keys writes nothing.
    final again = await json([
      'media',
      'slot',
      'add',
      'Modern',
      '--key',
      'modern',
    ]);
    expect(again['actions'], isEmpty);
  }

  test(
    'slots, lists, add, status, edit layers, notes, Undo; reads write nothing',
    () async {
      await fiveSlots();
      final zelda = await json([
        'media',
        'list',
        'add',
        'The Legend of Zelda',
        '--kind',
        'Series',
      ]);
      expect(zelda['actions'], hasLength(1));
      for (final (title, released) in [
        ('Ocarina of Time', '1998-11-21'),
        ('Twilight Princess', '2006-11-19'),
        ('Minish Cap', '2004-11-04'),
      ]) {
        final added = await json([
          'media',
          'add',
          title,
          '--list',
          'The Legend of Zelda',
          '--set',
          'released="$released"',
          '--added',
          '2026-01-01',
        ]);
        expect(added['actions'], hasLength(1), reason: '$added');
        expect(added['undo'], startsWith('tandemlog-cli media undo '));
      }
      await json([
        'media',
        'status',
        'Ocarina of Time',
        'finish',
        '--date',
        '2025-01-01',
        '--verdict',
        'Loved it',
      ]);
      final minish = await json([
        'media',
        'status',
        'Minish Cap',
        'start',
        '--date',
        '2026-12-01',
      ]);
      expect(minish['actions'], hasLength(1));
      await json([
        'media',
        'edit',
        'Minish Cap',
        '--slot',
        'Dual-screen handheld=on',
        '--slot',
        'Series=on',
      ]);

      final before = await canonicalBytes();
      final list = await json(['media', 'list', 'The Legend of Zelda']);
      expect(
        [for (final m in list['members'] as List) m['title']],
        ['Ocarina of Time', 'Minish Cap', 'Twilight Princess'],
      );
      expect(list['next']['title'], 'Twilight Princess');
      expect(list['finished'], 1);
      final slots = await json(['media', 'slots']);
      final byName = {for (final s in slots['slots'] as List) s['name']: s};
      expect(
        (byName['Series']['filling'] as List).single['title'],
        'Minish Cap',
      );
      expect(byName['Dual-screen handheld']['open'], isFalse);
      expect(byName['Modern']['open'], isTrue);
      expect(byName['Modern']['candidate'], isNull);
      final lists = await json(['media', 'lists']);
      expect(
        (lists['lists'] as List).single['next']['title'],
        'Twilight Princess',
      );
      final search = await json(['media', 'search', 'zelda']);
      expect(search['total'], 0, reason: 'titles, not list names');
      expect(
        (await json(['media', 'search', '--status', 'In progress']))['total'],
        1,
      );
      expect(await canonicalBytes(), before, reason: 'reads write nothing');

      // Manual vs automatic: enrichment never overrides Lee's target.
      await json([
        'media',
        'edit',
        'Twilight Princess',
        '--set',
        'target="100%"',
      ]);
      final auto = await json([
        'media',
        'auto',
        'Twilight Princess',
        '--set',
        'target="Credits"',
        '--set',
        'hltbMainHours=40',
        '--set',
        'hltb100Hours=58.5',
        '--set',
        'ids.igdb=1036',
        '--auto-slot',
        'Modern',
      ]);
      expect(auto['actions'], hasLength(1));
      var shown = await json(['media', 'show', 'Twilight Princess']);
      expect(shown['target'], '100%');
      expect(shown['auto']['target'], 'Credits');
      expect(shown['hltbMainHours'], 40);
      expect(shown['hltb100Hours'], 58.5);
      expect(shown['ids'], {'igdb': '1036'});
      expect(shown['slots'], ['Modern']);
      // Same facts again: no real change, nothing written.
      final repeat = await json([
        'media',
        'auto',
        'Twilight Princess',
        '--set',
        'target="Credits"',
        '--set',
        'hltbMainHours=40',
        '--auto-slot',
        'Modern',
      ]);
      expect(repeat['actions'], isEmpty);
      // Manual off sticks through enrichment; Use automatic restores.
      await json([
        'media',
        'edit',
        'Twilight Princess',
        '--slot',
        'Modern=off',
        '--use-auto',
        'target',
      ]);
      await json([
        'media',
        'auto',
        'Twilight Princess',
        '--auto-slot',
        'Modern',
        '--set',
        'opencritic=95',
      ]);
      shown = await json(['media', 'show', 'Twilight Princess']);
      expect(shown['slots'], isEmpty);
      expect(shown['target'], 'Credits');
      expect(shown['opencritic'], 95);

      // Notes and Undo (both the media command and the generic undo).
      final note = await json([
        'media',
        'note',
        'add',
        'Minish Cap',
        '--text',
        'Kinstones: 70% done',
      ]);
      shown = await json(['media', 'show', 'Minish Cap']);
      expect((shown['notes'] as List).single['text'], 'Kinstones: 70% done');
      final undo = await json((note['undo'] as String).split(' ').sublist(1));
      expect(undo['actions'], hasLength(1));
      expect((await json(['media', 'show', 'Minish Cap']))['notes'], isEmpty);
      final again = await json((note['undo'] as String).split(' ').sublist(1));
      expect(again['alreadyUndone'], isTrue);
      final edit = await json([
        'media',
        'edit',
        'Minish Cap',
        '--part-of',
        'GBA',
      ]);
      final generic = await json([
        'undo',
        (edit['actions'] as List).single as String,
      ]);
      expect(generic['actions'], hasLength(1));
      expect((await json(['media', 'show', 'Minish Cap']))['partOf'], isNull);
    },
  );

  test('stale rev and dry run write nothing', () async {
    await json(['media', 'add', 'Hades']);
    final shown = await json(['media', 'show', 'Hades']);
    final bytes = await canonicalBytes();
    final dry = await json(['media', 'status', 'Hades', 'start', '--dry-run']);
    expect(dry['dryRun'], isTrue);
    expect((dry['effects'] as List).single['fields']['status'], {
      'from': 'Backlog',
      'to': 'In progress',
    });
    expect(await canonicalBytes(), bytes);
    final stale = await json([
      'media',
      'status',
      'Hades',
      'start',
      '--if-rev',
      'deadbeef',
    ]);
    expect(stale['exit'], 6);
    expect(await canonicalBytes(), bytes);
    final ok = await json([
      'media',
      'status',
      'Hades',
      'start',
      '--if-rev',
      shown['rev'] as String,
    ]);
    expect(ok['actions'], hasLength(1));
  });

  test(
    'import --plan: dry run, planned commit, one action per plan action, retry is a no-op',
    () async {
      final plan = File('${root.path}/plan.json')
        ..writeAsStringSync(
          jsonEncode({
            'format': 'tandemlog.media-import-plan',
            'version': 1,
            'sources': [
              {'kind': 'grouvee', 'path': 'export.json', 'sha256': 'a' * 64},
            ],
            'actions': [
              {
                'label': 'Grouvee entries',
                'entries': [
                  for (var i = 0; i < 25; i++)
                    {
                      'key': 'grouvee:$i',
                      'title': 'Game $i',
                      'status': i.isEven ? 'Backlog' : 'Finished',
                      'who': ['Lee'],
                      'added':
                          '2020-01-${(i % 28 + 1).toString().padLeft(2, '0')}',
                      'auto': {'released': '${2000 + i}'},
                    },
                ],
              },
              {
                'label': 'Lists',
                'lists': [
                  {
                    'key': 'up-next',
                    'name': 'Up Next',
                    'kind': 'Other',
                    'position': 0,
                    'members': [
                      {'entry': 'grouvee:4'},
                      {'entry': 'grouvee:2'},
                    ],
                  },
                ],
              },
              {
                'label': 'Slots',
                'slots': [
                  {'key': 'modern', 'name': 'Modern', 'position': 1},
                ],
                'edits': [
                  {
                    'entry': 'grouvee:2',
                    'manual': {
                      'slots': {'modern': true},
                    },
                  },
                ],
              },
            ],
          }),
        );
      final bytes = await canonicalBytes();
      final noPlan = await json(['media', 'import', '--plan', plan.path]);
      expect(noPlan['exit'], 2, reason: 'needs --expect-plan');
      final dry = await json([
        'media',
        'import',
        '--plan',
        plan.path,
        '--dry-run',
      ]);
      expect(dry['dryRun'], isTrue);
      expect(dry['effects'], hasLength(25 + 1 + 1));
      expect(await canonicalBytes(), bytes);
      final done = await json([
        'media',
        'import',
        '--plan',
        plan.path,
        '--expect-plan',
        dry['planHash'] as String,
      ]);
      expect(done['actions'], hasLength(3), reason: '$done');
      expect(
        [for (final s in done['steps'] as List) s['status']],
        ['written', 'written', 'written'],
      );
      final lists = await json(['media', 'lists']);
      expect((lists['lists'] as List).single['next']['title'], 'Game 4');
      final slots = await json(['media', 'slots']);
      expect((slots['slots'] as List).single['candidate']['title'], 'Game 2');

      // Retry: the dry run plans no effects and the commit writes nothing.
      final retryDry = await json([
        'media',
        'import',
        '--plan',
        plan.path,
        '--dry-run',
      ]);
      expect(retryDry['effects'], isEmpty);
      final after = await canonicalBytes();
      final retry = await json([
        'media',
        'import',
        '--plan',
        plan.path,
        '--expect-plan',
        retryDry['planHash'] as String,
      ]);
      expect(retry['actions'], isEmpty);
      expect(
        [for (final s in retry['steps'] as List) s['status']],
        ['present', 'present', 'present'],
      );
      expect(await canonicalBytes(), after);
    },
  );

  test(
    'MCP exposes media tools with read-only and destructive hints',
    () async {
      final server = McpServer(environment: env, profile: 'default');
      final list = await server.handle(
        jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'tools/list'}),
      );
      final annotations = {
        for (final t in (list!['result'] as Map)['tools'] as List)
          t['name']: t['annotations'],
      };
      for (final read in [
        'media_slots',
        'media_lists',
        'media_list',
        'media_show',
        'media_search',
      ]) {
        expect(annotations[read]['readOnlyHint'], isTrue, reason: read);
      }
      for (final write in [
        'media_add',
        'media_status',
        'media_auto',
        'media_import',
        'media_slot_add',
      ]) {
        expect(annotations[write]['readOnlyHint'], isFalse, reason: write);
      }
      for (final destructive in [
        'media_edit',
        'media_undo',
        'media_list_edit',
        'media_note_edit',
      ]) {
        expect(
          annotations[destructive]['destructiveHint'],
          isTrue,
          reason: destructive,
        );
      }
      final call = await server.handle(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 2,
          'method': 'tools/call',
          'params': {
            'name': 'media_add',
            'arguments': {'title': 'Control'},
          },
        }),
      );
      expect((call!['result'] as Map)['isError'], false);
      final show = await json(['media', 'show', 'Control']);
      expect(show['status'], 'Backlog');
    },
  );
}
