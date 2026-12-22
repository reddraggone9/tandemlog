import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_import.dart';
import 'package:tandemlog/media/media_store.dart';
import 'package:tandemlog/storage/local_profile_database.dart';
import 'package:tandemlog/storage/local_settings.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';
import 'package:tandemlog/storage/unified_record.dart';

import 'support/media_ops.dart'
    show MediaOps, dana, kim, mediaTestEngine, testPerson;

const installation = '00000000-0000-4000-8000-000000000001';

/// A small invented plan in the shared format (design/media.md §5).
List<int> planBytes({String label = 'Library', bool second = true}) =>
    utf8.encode(
      jsonEncode({
        'format': 'tandemlog.media-import-plan',
        'version': 2,
        'inputs': [
          {'kind': 'library', 'path': 'library.json', 'sha256': 'a' * 64},
        ],
        'actions': [
          {
            'label': label,
            'sources': [
              {
                'id': 'tracker',
                'name': 'Example tracker',
                'description': 'Invented',
                'schedule': 'hourly',
                'notes': '',
              },
            ],
            'entries': [
              {
                'key': 'lib:1',
                'type': 'Game',
                'title': 'Lantern Road',
                'added': '2019-03-01',
                'manual': {'target': '100%'},
                'auto': {
                  'released': '2011-07-20',
                  'developers': ['Invented Studio'],
                  'hltbMainHours': 7.5,
                  'ids': {'igdb': 1234},
                },
                'owned': [
                  {'platform': 'PC', 'format': 'digital'},
                ],
                'notes': 'Go back for 100%',
                'playthroughs': [
                  {
                    'key': 'p1',
                    'state': 'finished',
                    'who': ['Kim'],
                    'started': '2019-03-02',
                    'finished': '2019-03-10',
                    'level': 'Credits',
                    'hours': 8,
                    'platform': 'PC',
                  },
                  {
                    'key': 'p2',
                    'state': 'planned',
                    'who': ['Kim'],
                  },
                ],
              },
              {
                'key': 'lib:2',
                'title': 'Copper Isles',
                'source': '*',
                'auto': {
                  'import': {'released': '2014-05-20'},
                  'tracker': {'playHours': 3},
                },
                'playthroughs': [
                  {
                    'key': 'p1',
                    'state': 'finished',
                    'who': ['Kim'],
                  },
                ],
              },
              {'key': 'note:3', 'title': 'Glass Harbor'},
            ],
          },
          if (second)
            {
              'label': 'Lists, queues and slots',
              'lists': [
                {
                  'key': 'dev:invented',
                  'name': 'Invented Studio',
                  'kind': 'Developer',
                  'notes': 'Lantern Road first',
                  'members': [
                    {'entry': 'note:3'},
                    {'entry': 'lib:2'},
                    {'entry': 'lib:1'},
                  ],
                },
              ],
              'runs': [
                {
                  'key': 'run:studio',
                  // The run waits for Lantern Road again (rc.12).
                  'replay': {'lib:1': '2026-01-01'},
                  'list': 'dev:invented',
                  'person': 'Kim',
                  'queue': 'Solo',
                  'goal': 'all',
                },
              ],
              'queues': [
                {
                  'person': 'Kim',
                  'queue': 'Solo',
                  'rows': [
                    {'run': 'run:studio'},
                    {'entry': 'note:3'},
                  ],
                },
              ],
              'slots': [
                {
                  'key': 'modern',
                  'name': 'Modern',
                  'person': 'Kim',
                  'position': 1,
                },
              ],
              'edits': [
                {
                  'entry': 'note:3',
                  'manual': {
                    'watches': {'Dana/undated/s1e1': true},
                  },
                },
              ],
            },
        ],
      }),
    );

void main() {
  late Directory root;
  late LocalProfileDatabase profile;
  late TaskStore tasks;
  late MediaStore media;
  late LocalLogFolder folder;

  Future<void> open({bool create = false}) async {
    tasks = await TaskStore.open(
      folder,
      profile.root,
      profileDatabase: profile,
      writerIdentity: installation,
      textEngine: mediaTestEngine,
    );
    if (create) await folder.create('$installation.applog', Uint8List(0));
    await tasks.refresh();
    media = await MediaStore.openUnified(tasks.unified!);
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('media-store-');
    profile = await LocalProfileDatabase.open('${root.path}/profile');
    final data = await Directory('${root.path}/data').create();
    folder = LocalLogFolder(data.path);
    await open(create: true);
  });
  tearDown(() async {
    await media.close();
    await tasks.close();
    await profile.close();
    await root.delete(recursive: true);
  });

  List<UnifiedRecord> mediaActions() => [
    for (final r in tasks.unified!.snapshot.records)
      if (r.effects.any((e) => e.media != null)) r,
  ];

  Future<List<String>> importPlan(MediaImportPlan plan) async {
    final written = <String>[];
    for (final action in plan.actions) {
      final records = await media.apply(
        (state) => action
            .changes(state, people: testPerson, textEngine: mediaTestEngine)
            .$1,
        provenance: plan.provenance(action.index),
      );
      if (records.isNotEmpty) written.add(records.first.id);
    }
    return written;
  }

  test(
    'import: one action per plan action, one entry.import per entry; retry writes nothing',
    () async {
      final plan = MediaImportPlan.decode(planBytes());
      final (planned, report) = plan.actions.first.changes(
        media.state,
        people: testPerson,
        textEngine: mediaTestEngine,
      );
      expect(report.entriesNew, ['lib:1', 'lib:2', 'note:3']);
      expect(planned.map((c) => c.family).toSet(), {
        'entry.import',
        'entry.notes',
        'source.edit',
      });
      // Dry validation through the same append path writes nothing.
      final before = await File(
        '${folder.location}/$installation.applog',
      ).readAsBytes();
      await media.apply(
        (state) => plan.actions.first
            .changes(state, people: testPerson, textEngine: mediaTestEngine)
            .$1,
        provenance: plan.provenance(0),
        validateOnly: true,
      );
      expect(
        await File('${folder.location}/$installation.applog').readAsBytes(),
        before,
      );

      final written = await importPlan(plan);
      expect(written, hasLength(2));
      final actions = mediaActions();
      expect(actions, hasLength(2));
      expect(actions[0].provenance!['kind'], 'media.import');
      expect(actions[0].provenance!['planHash'], plan.planHash);
      expect(actions[1].effects.map((e) => e.media!.family).toSet(), {
        'entry.edit',
        'list.edit',
        'list.notes',
        'run.edit',
        'queue.edit',
        'slot.edit',
      });

      final state = media.state;
      final road = state.entries[entryIdForKey('lib:1')]!;
      expect(road.target, '100%');
      expect(road.hltbMainMinutes, 450);
      expect(road.ids, {'igdb': '1234'});
      expect(road.sourcesOf('released'), ['import']);
      expect(road.owned.single.platform, 'PC');
      expect(road.playthroughs.first.minutes, 480);
      expect(road.plannedOf(kim), isNotNull, reason: 'replay planned');
      final isles = state.entries[entryIdForKey('lib:2')]!;
      expect(isles.playMinutes, 180);
      expect(isles.sourcesOf('playMinutes'), ['tracker']);
      final harbor = state.entries[entryIdForKey('note:3')]!;
      expect(harbor.watches.single, (person: dana, day: null, episode: 's1e1'));
      expect(state.sources['tracker']!.name, 'Example tracker');
      final list = state.lists.single;
      expect(
        [for (final m in list.members) m.entry.title],
        ['Lantern Road', 'Copper Isles', 'Glass Harbor'],
      );
      final view = state.view(kim);
      expect(
        [
          for (final r in view.backlog('Solo'))
            r.run?.list.name ?? r.entry!.title,
        ],
        ['Invented Studio', 'Glass Harbor'],
      );
      final run = state.runs.single;
      final p = state.runProgress(run);
      // Lantern Road is done but the run replays it from a day: the run
      // counts it as not done and it is Next.
      expect((p.done, p.total, p.next?.title), (1, 3, 'Lantern Road'));
      expect(state.slots.single.person, kim);

      // A retried import (same or regenerated plan) finds everything present.
      final count = tasks.unified!.snapshot.records.length;
      expect(await importPlan(MediaImportPlan.decode(planBytes())), isEmpty);
      expect(
        await importPlan(MediaImportPlan.decode(planBytes(label: 'Again'))),
        isEmpty,
      );
      expect(tasks.unified!.snapshot.records.length, count);
    },
  );

  test('edits in the same action merge into the entry effect', () async {
    final bytes = utf8.encode(
      jsonEncode({
        'format': 'tandemlog.media-import-plan',
        'version': 2,
        'inputs': [
          {'kind': 'note', 'path': 'x.md', 'sha256': 'b' * 64},
        ],
        'actions': [
          {
            'label': 'one',
            'entries': [
              {'key': 'k', 'title': 'Pinball Grove'},
            ],
            'edits': [
              {
                'entry': 'k',
                'manual': {'target': 'Credits'},
              },
            ],
          },
        ],
      }),
    );
    final plan = MediaImportPlan.decode(bytes);
    final (changes, _) = plan.actions.single.changes(
      media.state,
      people: testPerson,
      textEngine: mediaTestEngine,
    );
    expect(changes.single.family, 'entry.import');
    expect((changes.single.value['manual'] as Map)['target'], 'Credits');
  });

  test('two copies on one platform from two stores stay two copies', () async {
    final good = jsonDecode(utf8.decode(planBytes())) as Map<String, dynamic>;
    final entry =
        ((good['actions'] as List)[0]['entries'] as List)[0]
            as Map<String, dynamic>;
    entry['owned'] = [
      {'platform': 'PC', 'format': 'digital', 'via': 'GOG'},
      {'platform': 'PC', 'format': 'digital', 'via': 'Epic'},
      {'platform': 'PC', 'format': 'digital'},
    ];
    await importPlan(MediaImportPlan.decode(utf8.encode(jsonEncode(good))));
    final road = media.state.entries[entryIdForKey('lib:1')]!;
    expect(road.owned.map((o) => o.via).toSet(), {'GOG', 'Epic', null});
    // A copy without a store keeps its earlier id.
    expect(
      road.owned.map((o) => o.id),
      contains(childId('media-owned', 'lib:1', 'PC\ndigital')),
    );
  });

  test("a plan's copy can name whose it is (rc.6); without one it imports "
      'as before', () async {
    final good = jsonDecode(utf8.decode(planBytes())) as Map<String, dynamic>;
    final entry =
        ((good['actions'] as List)[0]['entries'] as List)[0]
            as Map<String, dynamic>;
    entry['owned'] = [
      {'platform': 'Wii', 'format': 'physical', 'person': 'Kim'},
      {'platform': 'PC', 'format': 'digital'},
    ];
    final plan = MediaImportPlan.decode(utf8.encode(jsonEncode(good)));
    expect(plan.people, contains('Kim'));
    final (changes, _) = plan.actions[0].changes(
      media.state,
      people: testPerson,
      textEngine: mediaTestEngine,
    );
    final copies = [
      for (final c in changes)
        if (c.family == 'entry.import') ...(c.value['owned'] as List),
    ].cast<Map>();
    expect(
      copies.firstWhere((o) => o['platform'] == 'PC').containsKey('person'),
      isFalse,
    );
    await importPlan(plan);
    final road = media.state.entries[entryIdForKey('lib:1')]!;
    expect(
      {for (final o in road.owned) o.platform: o.person},
      {'Wii': kim, 'PC': null},
    );
    // An unknown name is refused like any other person.
    entry['owned'] = [
      {'platform': 'Wii', 'format': 'physical', 'person': 'Ezra'},
    ];
    expect(
      () => MediaImportPlan.decode(utf8.encode(jsonEncode(good))).actions[0]
          .changes(
            media.state,
            people: testPerson,
            textEngine: mediaTestEngine,
          ),
      throwsA(isA<MediaInputFailure>()),
    );
  });

  test('a plan naming an unknown person, entry or field is refused', () async {
    final good = jsonDecode(utf8.decode(planBytes())) as Map<String, dynamic>;
    final bad = jsonDecode(jsonEncode(good)) as Map<String, dynamic>;
    ((bad['actions'] as List)[1]['lists'] as List)[0]['members'].add({
      'entry': 'missing',
    });
    await importPlan(MediaImportPlan.decode(planBytes(second: false)));
    expect(
      () => MediaImportPlan.decode(utf8.encode(jsonEncode(bad))).actions[1]
          .changes(
            media.state,
            people: testPerson,
            textEngine: mediaTestEngine,
          ),
      throwsA(isA<MediaInputFailure>()),
    );
    final stranger = jsonDecode(jsonEncode(good)) as Map<String, dynamic>;
    ((stranger['actions'] as List)[1]['queues'] as List)[0]['person'] = 'Ezra';
    final strangerPlan = MediaImportPlan.decode(
      utf8.encode(jsonEncode(stranger)),
    );
    expect(strangerPlan.people, contains('Ezra'));
    expect(
      () => strangerPlan.actions[1].changes(
        media.state,
        people: testPerson,
        textEngine: mediaTestEngine,
      ),
      throwsA(isA<MediaInputFailure>()),
    );
    final extra = jsonDecode(jsonEncode(good)) as Map<String, dynamic>;
    ((extra['actions'] as List)[0]['entries'] as List)[0]['rating'] = 5;
    expect(
      () => MediaImportPlan.decode(utf8.encode(jsonEncode(extra))).actions[0]
          .changes(
            media.state,
            people: testPerson,
            textEngine: mediaTestEngine,
          ),
      throwsA(isA<MediaInputFailure>()),
    );
    final v1 = jsonDecode(jsonEncode(good)) as Map<String, dynamic>;
    v1['version'] = 1;
    expect(
      () => MediaImportPlan.decode(utf8.encode(jsonEncode(v1))),
      throwsA(isA<MediaInputFailure>()),
    );
  });

  test('app commands, warm reopen and Undo of a whole action', () async {
    final id = newMediaId();
    await media.apply(
      (s) => [
        addEntryChange(id: id, title: 'Quiet Signal', added: '2026-12-09'),
      ],
    );
    await media.apply(
      (s) => [
        editEntryChange(s, id, manual: {'target': '100%'})!,
        MediaOps.notes(s, id, 'Try the lighting mod'),
      ],
    );
    final edited = media.records.last;
    await media.apply(
      (s) => startChanges(s, id, person: kim, started: '2026-12-09'),
    );
    final json = jsonEncode(media.state.entries[id]!.toJson());

    // Warm reopen restores Media from the history store and folds the same.
    await media.close();
    await tasks.close();
    await open();
    expect(jsonEncode(media.state.entries[id]!.toJson()), json);

    final editAction = [
      for (final r in mediaActions())
        if (r.effects.any((e) => e.media!.id == edited.id)) r,
    ].single;
    final count = mediaActions().length;
    await media.undo([for (final e in editAction.effects) e.media!]);
    expect(mediaActions().length, count + 1, reason: 'one Undo action');
    expect(mediaActions().last.effects.map((e) => e.media!.family), [
      'media.undo',
      // A notes save is taken back by a compensating save.
      'entry.notes',
    ]);
    final e = media.state.entries[id]!;
    expect(e.target, isNull);
    expect(e.notesText, isEmpty);
    expect(e.activeOf(kim)?.state, 'inProgress', reason: 'later start stays');
    // Undoing again writes nothing.
    expect(
      await media.undo([for (final e in editAction.effects) e.media!]),
      isEmpty,
    );
  });

  test('two installations converge through the shared folder', () async {
    await importPlan(MediaImportPlan.decode(planBytes()));
    final peerProfile = await LocalProfileDatabase.open('${root.path}/peer');
    await LocalSettings.initialize(peerProfile);
    final peerWriter =
        LocalSettings.protectedValues(peerProfile)['writer'] as String;
    final peerTasks = await TaskStore.open(
      folder,
      peerProfile.root,
      profileDatabase: peerProfile,
      writerIdentity: peerWriter,
    );
    await peerTasks.refresh();
    final peer = await MediaStore.openUnified(peerTasks.unified!);
    try {
      final road = entryIdForKey('lib:1');
      expect(peer.state.entries[road]!.title, 'Lantern Road');
      await peer.apply((s) => startChanges(s, road, person: kim));
      await media.refresh();
      expect(media.state.entries[road]!.activeOf(kim)?.state, 'inProgress');
      expect(
        jsonEncode(media.state.lists.single.toJson()),
        jsonEncode(peer.state.lists.single.toJson()),
      );
    } finally {
      await peer.close();
      await peerTasks.close();
      await peerProfile.close();
    }
  });

  test('an import run that replays a game outside its list is refused', () {
    for (final field in ['replay', 'countEarlier']) {
      MediaImportPlan plan(String key) => MediaImportPlan.decode(
        utf8.encode(
          jsonEncode({
            'format': 'tandemlog.media-import-plan',
            'version': 2,
            'inputs': [
              {'kind': 'test', 'path': 'synthetic', 'sha256': 'c' * 64},
            ],
            'actions': [
              {
                'label': 'Runs',
                'entries': [
                  {'key': 'in', 'title': 'In'},
                  {'key': 'out', 'title': 'Out'},
                ],
                'lists': [
                  {
                    'key': 'l',
                    'name': 'L',
                    'members': [
                      {'entry': 'in'},
                    ],
                  },
                ],
                'runs': [
                  {
                    'key': 'r',
                    'list': 'l',
                    'queue': 'Solo',
                    'person': 'Kim',
                    field: field == 'replay' ? {key: '2025-01-01'} : [key],
                  },
                ],
              },
            ],
          }),
        ),
      );
      List<MediaChange> run(String key) =>
          plan(key).actions.single.changes(media.state, people: testPerson).$1;
      expect(run('in').last.family, 'run.edit');
      expect(() => run('out'), throwsA(isA<MediaInputFailure>()));
    }
  });

  test('media.import provenance admits every Media family but Undo', () async {
    final plan = MediaImportPlan.decode(planBytes());
    await importPlan(MediaImportPlan.decode(planBytes(second: false)));
    final road = entryIdForKey('lib:1');
    // A later import (comment history, enrichment, owned copies,
    // playthrough fixes) writes these families under import provenance.
    final records = await media.apply(
      (s) => [
        MediaOps.notes(s, road, 'Comment history'),
        playthroughChange(s, road, {
          'id': newMediaId(),
          'state': 'finished',
          'who': [kim],
          'watchers': <String>[],
          'with': null,
          'goal': null,
          'started': null,
          'finished': '2015',
          'level': 'unknown',
          'verdict': null,
          'minutes': null,
          'platform': null,
          'slots': <String>[],
        }),
        ownedChange(s, road, {
          'id': newMediaId(),
          'platform': 'Switch',
          'format': 'physical',
          'via': null,
        }),
        autoEntryChange(s, road, source: 'import', auto: {'metacritic': 86})!,
      ],
      provenance: plan.provenance(5),
    );
    expect(records, hasLength(4));
    final written = mediaActions().last;
    expect(written.provenance!['kind'], 'media.import');
    // Undo is never part of an import.
    await expectLater(
      media.apply(
        (s) => undoChanges(written.space, [written.effects.first.media!]),
        provenance: plan.provenance(6),
      ),
      throwsA(anything),
    );
    expect(mediaActions().last.hash, written.hash);
  });
}
