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

const installation = '00000000-0000-4000-8000-000000000001';

/// A small plan in the shared format (LOG.md "Import plan format").
List<int> planBytes({String label = 'Grouvee', bool second = true}) =>
    utf8.encode(
      jsonEncode({
        'format': 'tandemlog.media-import-plan',
        'version': 1,
        'sources': [
          {
            'kind': 'grouvee',
            'path': 'grouvee_export.json',
            'sha256': 'a' * 64,
          },
        ],
        'actions': [
          {
            'label': label,
            'entries': [
              {
                'key': 'grouvee:1',
                'type': 'Game',
                'title': 'Bastion',
                'status': 'Backlog',
                'who': ['Lee'],
                'added': '2019-03-01',
                'manual': {'target': '100%'},
                'auto': {
                  'released': '2011-07-20',
                  'developers': ['Supergiant Games'],
                  'hltbMainHours': 7.5,
                  'ids': {'igdb': 1234},
                },
                'owned': [
                  {'platform': 'PC', 'format': 'digital'},
                ],
                'notes': [
                  {
                    'key': 'status-1',
                    'date': '2019-04-01',
                    'text': 'Go back for 100%',
                  },
                ],
                'playthroughs': [
                  {
                    'key': 'r1',
                    'started': '2019-03-02',
                    'finished': '2019-03-10',
                    'level': 'Credits',
                    'ended': 'finished',
                    'hours': 8,
                    'platform': 'PC',
                  },
                ],
              },
              {
                'key': 'grouvee:2',
                'title': 'Transistor',
                'status': 'Finished',
                'who': ['Lee'],
                'auto': {'released': '2014-05-20'},
                'playthroughs': [
                  {'key': 'r1', 'level': 'unknown', 'ended': 'finished'},
                ],
              },
              {
                'key': 'note:hades',
                'title': 'Hades',
                'who': ['Hester', 'Lee'],
              },
            ],
          },
          if (second)
            {
              'label': 'Lists and slots',
              'lists': [
                {
                  'key': 'dev:supergiant',
                  'name': 'Supergiant Games',
                  'kind': 'Developer',
                  'notes': 'Bastion first',
                  'position': 3,
                  'members': [
                    {'entry': 'note:hades', 'excluded': false},
                    {'entry': 'grouvee:2', 'excluded': false},
                    {'entry': 'grouvee:1', 'excluded': false},
                  ],
                },
              ],
              'slots': [
                {'key': 'modern', 'name': 'Modern', 'position': 1},
                {'key': 'series', 'name': 'Series', 'position': 3},
              ],
              'edits': [
                {
                  'entry': 'note:hades',
                  'manual': {
                    'slots': {'modern': true},
                  },
                  'status': 'In progress',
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
        (state) => action.changes(state).$1,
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
      // Dry validation through the same append path writes nothing.
      final (planned, report) = plan.actions.first.changes(media.state);
      expect(report.entriesNew, ['grouvee:1', 'grouvee:2', 'note:hades']);
      expect(planned.map((c) => c.family), everyElement('entry.import'));
      final before = await File(
        '${folder.location}/$installation.applog',
      ).readAsBytes();
      await media.apply(
        (state) => plan.actions.first.changes(state).$1,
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
      expect(actions[0].effects.map((e) => e.media!.family).toList(), [
        'entry.import',
        'entry.import',
        'entry.import',
      ]);
      expect(actions[0].provenance!['kind'], 'media.import');
      expect(actions[0].provenance!['planHash'], plan.planHash);
      expect(actions[1].effects.map((e) => e.media!.family).toSet(), {
        'entry.edit',
        'entry.status',
        'list.edit',
        'slot.edit',
      });

      final state = media.state;
      final bastion = state.entries[entryIdForKey('grouvee:1')]!;
      expect(bastion.target, '100%');
      expect(bastion.hltbMainMinutes, 450);
      expect(bastion.ids, {'igdb': '1234'});
      expect(bastion.owned.single.platform, 'PC');
      expect(bastion.playthroughs.single.minutes, 480);
      expect(bastion.replay, isTrue);
      final hades = state.entries[entryIdForKey('note:hades')]!;
      expect(hades.status, 'In progress');
      expect(hades.who, ['Hester', 'Lee']);
      expect(hades.slots, {slotIdForKey('modern')});
      final list = state.lists.single;
      expect(
        [for (final m in list.members) m.entry.title],
        ['Bastion', 'Transistor', 'Hades'],
      );
      // Bastion is a replay (played) and Hades is In progress: no Next.
      expect(list.next, isNull);
      expect(list.done, 2);
      expect(state.slots.map((s) => s.name), ['Modern', 'Series']);
      expect(state.slots.last.candidates, 'series');
      expect(state.slots.first.filling.single.title, 'Hades');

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
        'version': 1,
        'sources': [
          {'kind': 'note', 'path': 'x.md', 'sha256': 'b' * 64},
        ],
        'actions': [
          {
            'label': 'one',
            'entries': [
              {'key': 'k', 'title': 'Pokemon Pinball'},
            ],
            'edits': [
              {
                'entry': 'k',
                'status': 'In progress',
                'who': ['Lee'],
              },
            ],
          },
        ],
      }),
    );
    final plan = MediaImportPlan.decode(bytes);
    final (changes, _) = plan.actions.single.changes(media.state);
    expect(changes.single.family, 'entry.import');
    expect((changes.single.value['values'] as Map)['status'], 'In progress');
  });

  test(
    'a plan naming an unknown entry or field is refused before writing',
    () async {
      final good = jsonDecode(utf8.decode(planBytes())) as Map<String, dynamic>;
      final bad = jsonDecode(jsonEncode(good)) as Map<String, dynamic>;
      ((bad['actions'] as List)[1]['lists'] as List)[0]['members'].add({
        'entry': 'missing',
      });
      final plan = MediaImportPlan.decode(utf8.encode(jsonEncode(bad)));
      await importPlan(MediaImportPlan.decode(planBytes(second: false)));
      expect(
        () => plan.actions[1].changes(media.state),
        throwsA(isA<MediaInputFailure>()),
      );
      final extra = jsonDecode(jsonEncode(good)) as Map<String, dynamic>;
      ((extra['actions'] as List)[0]['entries'] as List)[0]['rating'] = 5;
      expect(
        () => MediaImportPlan.decode(
          utf8.encode(jsonEncode(extra)),
        ).actions[0].changes(media.state),
        throwsA(isA<MediaInputFailure>()),
      );
    },
  );

  test('app commands, warm reopen and Undo of a whole action', () async {
    final id = newMediaId();
    await media.apply(
      (s) => [addEntryChange(id: id, title: 'Control', added: '2026-12-09')],
    );
    await media.apply(
      (s) => [
        editEntryChange(s, id, manual: {'target': '100%'})!,
        noteChange(s, id, {
          'id': newMediaId(),
          'date': '2026-12-09',
          'text': 'Ray-tracing mod by an ex-dev',
          'playthrough': null,
        }),
      ],
    );
    final edited = media.records.last;
    await media.apply(
      (s) => [statusChange(s, id, MediaStatusAction.start, date: '2026-12-09')],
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
      'media.undo',
    ]);
    final e = media.state.entries[id]!;
    expect(e.target, isNull);
    expect(e.notes, isEmpty);
    expect(e.status, 'In progress', reason: 'later status stays');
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
      final bastion = entryIdForKey('grouvee:1');
      expect(peer.state.entries[bastion]!.title, 'Bastion');
      await peer.apply(
        (s) => [statusChange(s, bastion, MediaStatusAction.start)],
      );
      await media.refresh();
      expect(media.state.entries[bastion]!.status, 'In progress');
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

  test('media.import provenance admits every Media family but Undo', () async {
    final plan = MediaImportPlan.decode(planBytes());
    await importPlan(MediaImportPlan.decode(planBytes(second: false)));
    final bastion = entryIdForKey('grouvee:1');
    // A later import (Grouvee comment history, enrichment, owned copies,
    // playthrough fixes) writes these families under import provenance.
    final records = await media.apply(
      (s) => [
        noteChange(s, bastion, {
          'id': newMediaId(),
          'date': '2019-05-01',
          'text': 'Comment history',
          'playthrough': null,
        }),
        playthroughChange(s, bastion, {
          'id': newMediaId(),
          'finished': '2015',
          'ended': 'finished',
        }),
        ownedChange(s, bastion, {
          'id': newMediaId(),
          'platform': 'Switch',
          'format': 'physical',
        }),
        autoEntryChange(s, bastion, auto: {'opencritic': 86})!,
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
