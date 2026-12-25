import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_import.dart';
import 'package:tandemlog/media/media_notes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/media_store.dart';
import 'package:tandemlog/storage/local_profile_database.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';

import 'support/media_ops.dart';

// Writes the frozen r2 fixtures (test/fixtures/media/README.md) once. Runs
// only with TANDEMLOG_FREEZE_MEDIA_R2=1; the fixture test reads the bytes,
// never this code, so later builder changes cannot move them.
const _dir = 'test/fixtures/media';
const _today = '2026-12-10';

List<int> _plan() => utf8.encode(
  jsonEncode({
    'format': 'tandemlog.media-import-plan',
    'version': 2,
    'inputs': [
      {'kind': 'library', 'path': 'library.json', 'sha256': 'd' * 64},
    ],
    'actions': [
      {
        'label': 'Library',
        'entries': [
          {
            'key': 'lib:1',
            'title': 'Lantern Road',
            'added': '2020-02-02',
            'auto': {
              'released': '2019-05-01',
              'ids': {'igdb': 7001},
              'hltbMainHours': 12,
            },
            'owned': [
              {'platform': 'PC', 'format': 'digital'},
            ],
            'playthroughs': [
              {
                'key': 'p1',
                'state': 'finished',
                'who': ['Kim', 'Dana'],
                'started': '2020-02',
                'finished': '2020-03-15',
                'level': 'Credits',
                'verdict': 'Loved it',
                'hours': 14,
              },
            ],
          },
        ],
      },
    ],
  }),
);

List<MediaRecord> fixtureRecords() {
  final ops = MediaOps(today: _today);
  final plan = MediaImportPlan.decode(_plan());
  ops.apply(
    (s) => plan.actions.single.changes(s, people: testPerson).$1,
    writer: writerB,
  );
  final road = entryIdForKey('lib:1');
  final isles = uid(0x11);
  final slot = uid(0x21), list = uid(0x31), run = uid(0x41);
  ops.apply(
    (s) => [
      slotChange(slot, {
        'name': 'Evening',
        'person': kim,
        'position': 0,
        'candidates': 'tags',
      }),
    ],
  );
  ops.apply(
    (s) => [
      addEntryChange(id: isles, title: 'Copper Isles', added: '2026-11-01'),
      queueAddChange(s, kim, 'Solo', isles, kind: 'entry'),
    ],
  );
  ops.apply(
    (s) => [
      sourceChange(s, 'tracker', {
        'name': 'Example tracker',
        'description': 'Invented play-time source',
        'schedule': 'hourly',
      })!,
    ],
  );
  ops.apply(
    (s) => [
      autoEntryChange(
        s,
        isles,
        source: 'tracker',
        auto: {
          'objectives': {'open': 2, 'label': 'Plan'},
          'lastPlayed': '2026-12-08',
          'playMinutes': 95,
        },
      )!,
    ],
  );
  ops.apply(
    (s) => [
      editEntryChange(s, isles, manual: {'metacritic': 77})!,
    ],
    writer: writerB,
  );
  ops.apply(
    (s) => startChanges(
      s,
      isles,
      person: kim,
      ongoing: true,
      started: '2026-12-01',
      slots: [slot],
    ),
  );
  ops.apply(
    (s) => [
      ownedChange(s, isles, {
        'id': uid(0x61),
        'platform': 'Switch',
        'format': 'physical',
        'via': null,
      }),
    ],
  );
  ops.apply(
    (s) => [
      createListChange(
        id: list,
        name: 'Lantern series',
        kind: 'Series',
        owners: [kim, dana],
      ),
      listChange(
        list,
        members: [
          {'entry': road, 'in': true},
          {'entry': isles, 'in': true},
        ],
      ),
    ],
  );
  ops.apply(
    (s) => createRunChanges(
      s,
      id: run,
      list: list,
      person: dana,
      queue: 'Together',
      goal: 'campaigns',
      household: [kim, dana],
    ),
    writer: writerB,
  );
  ops.apply((s) => [settingChange(s, 'igdb.clientId', 'invented-client-id')!]);
  final undone = ops.apply(
    (s) => [
      ?editEntryChange(s, isles, values: {'title': 'Copper Isles DX'}),
    ],
  );
  ops.apply((s) => undoChanges(mediaSpace, undone));
  return ops.all;
}

String projectionOf(Iterable<MediaRecord> records) {
  final s = MediaState.fold(records, today: _today);
  return '${const JsonEncoder.withIndent('  ').convert({
    'today': _today,
    'entries': [for (final e in s.entries.values) e.toJson()],
    'lists': [for (final l in s.lists) l.toJson()],
    'runs': [for (final r in s.runs) r.toJson()],
    'queues': {
      for (final q in s.queues.values) q.id: [
          for (final r in q.rows) {'target': r.target, 'kind': r.kind, 'position': r.position, 'saved': r.saved},
        ],
    },
    'slots': [for (final x in s.slots) x.toJson()],
    'sources': [for (final x in s.sources.values) x.toJson()],
    'settingsSet': s.settingsSet.toList()..sort(),
    'views': {
      for (final p in [kim, dana]) p: {
          'inProgress': [
            for (final g in s.view(p).inProgress) {
                'company': g.company.name,
                'others': g.others,
                'rows': [for (final r in g.rows) r.entry.id],
              },
          ],
          'ongoing': [for (final r in s.view(p).ongoing) r.entry.id],
          'solo': [for (final r in s.view(p).backlog('Solo')) r.row.target],
          'together': [for (final r in s.view(p).backlog('Together')) r.row.target],
          'finished': [for (final r in s.view(p).finished) r.entry.id],
        },
    },
  })}\n';
}

/// The notes fields (rc.7, design/media.md §2 "Notes"): two writers' saves
/// in a chain, a concurrent pair, Undo of one save, a list's notes.
List<MediaRecord> notesFixtureRecords() {
  final ops = MediaOps();
  final road = ops.add('Lantern Road', id: uid(0x801), added: '2026-01-02');
  ops.setNotes(road, 'Mainline first.');
  final kept = ops
      .setNotes(road, 'Mainline first.\n- [Guide](https://guide.example.test)')
      .single;
  final opened = ops.state;
  final kimBase = MediaNotesBase.entry(opened, road);
  final danaBase = MediaNotesBase.entry(opened, road);
  ops.apply(
    (s) => mediaNotesChanges(
      mediaTestEngine,
      kimBase,
      'Kim: co-op works.\n${kimBase.text}',
      list: false,
    ),
  );
  ops.apply(
    (s) => mediaNotesChanges(
      mediaTestEngine,
      danaBase,
      '${danaBase.text}\nDana: skip the swamp.',
      list: false,
    ),
    writer: writerB,
  );
  ops.apply((s) => [mediaNotesUndo(mediaTestEngine, s.notesOps(road), kept)]);
  ops.apply(
    (s) => createListWithNotes(
      mediaTestEngine,
      id: uid(0x804),
      name: 'Isles',
      notes: 'Release order.',
    ),
  );
  ops.apply(
    (s) => mediaNotesChanges(
      mediaTestEngine,
      MediaNotesBase.list(s, uid(0x804)),
      'Release order.\nFilms too.',
      list: true,
    ),
  );
  return ops.all;
}

String notesProjectionOf(Iterable<MediaRecord> records) {
  final s = MediaState.fold(
    records,
    today: _today,
    mergeNotes: mediaNotesMerge(mediaTestEngine),
  );
  return '${const JsonEncoder.withIndent('  ').convert({
    'entries': {
      for (final e in s.entries.values) e.id: {'notes': e.notesText},
    },
    'lists': {
      for (final l in s.lists) l.id: {'notes': l.notes},
    },
  })}\n';
}

/// A playthrough's own notes beside the entry's (2026-12-23): two runs, a
/// chain, a concurrent pair, Undo of one save, the entry's field untouched.
List<MediaRecord> playthroughNotesFixtureRecords() {
  final ops = MediaOps(today: '2026-12-23');
  final game = ops.add('Pebble Realm', id: uid(0x941), added: '2026-01-02');
  for (final (id, who) in [
    (uid(0x942), [kim, dana]),
    (uid(0x943), [kim]),
  ]) {
    ops.apply(
      (s) => [
        playthroughChange(s, game, {
          'id': id,
          'state': 'inProgress',
          'who': who,
        }),
      ],
    );
  }
  ops.setNotes(game, '- [ ] Ring every bell');
  List<MediaRecord> note(
    String text, {
    MediaNotesBase? from,
    String writer = writerA,
  }) => ops.apply(
    (s) => mediaNotesChanges(
      mediaTestEngine,
      from ?? MediaNotesBase.ofPlaythrough(s, game, uid(0x942)),
      text,
      list: false,
    ),
    writer: writer,
  );
  note('Moss: at the mill.');
  final kept = note('Moss: at the mill.\nTwo are grown.').single;
  final opened = MediaNotesBase.ofPlaythrough(ops.state, game, uid(0x942));
  note('Kim: near spawn.\n${opened.text}', from: opened);
  note('${opened.text}\nDana: took one.', from: opened, writer: writerB);
  ops.apply(
    (s) => [
      mediaNotesUndo(mediaTestEngine, s.notesOps(mediaNotesField(kept)), kept),
    ],
  );
  return ops.all;
}

String playthroughNotesProjectionOf(Iterable<MediaRecord> records) {
  final e = MediaState.fold(
    records,
    today: '2026-12-23',
    mergeNotes: mediaNotesMerge(mediaTestEngine),
  ).entries[uid(0x941)]!;
  return '${const JsonEncoder.withIndent('  ').convert({
    'notes': e.notesText,
    'playthroughs': {for (final p in e.playthroughs) p.id: p.notes},
  })}\n';
}

/// A rewatch's own episode count (rc.8, playthrough `episodes`): a show
/// watched through, a rewatch planned, Watched up to 3 (starts it with its
/// own count), an Episode entry synced after its start, then the last
/// episode (finishes it).
List<MediaRecord> rewatchFixtureRecords() {
  final ops = MediaOps(today: '2026-12-16');
  final show = ops.add(
    'Tin Lantern',
    id: uid(0x901),
    type: 'Show',
    added: '2026-01-02',
    auto: {
      'episodes': 8,
      'watches': watchesOf({kim: 8}),
      'ids': {'tmdb': 'tv:41'},
    },
    source: 'jelly',
  );
  final ep = ops.add(
    'Tin Lantern S1E1',
    id: uid(0x902),
    type: 'Episode',
    added: '2026-01-02',
    auto: {
      'ids': {'tmdb': 'tv/41/season/1/episode/1'},
    },
    source: 'jelly',
  );
  ops.apply(
    (s) => [planChange(s, show, person: kim, playthroughId: uid(0x903))],
  );
  ops.apply(
    (s) => watchChanges(
      s,
      show,
      person: kim,
      episodes: ['s1e1', 's1e2', 's1e3'],
      day: '2026-12-15',
    ),
  );
  ops.apply(
    (s) => [
      autoEntryChange(
        s,
        ep,
        source: 'jelly',
        auto: {
          'watches': watchesOf({kim: 1}, day: '2026-12-16', whole: true),
        },
      )!,
    ],
  );
  ops.apply(
    (s) => watchChanges(
      s,
      show,
      person: kim,
      episodes: [for (var n = 2; n <= 8; n++) 's1e$n'],
      day: '2026-12-17',
    ),
  );
  return ops.all;
}

String rewatchProjectionOf(Iterable<MediaRecord> records) {
  final s = MediaState.fold(records, today: '2026-12-16');
  final e = s.entries[uid(0x901)]!;
  return '${const JsonEncoder.withIndent('  ').convert({
    'watched': e.watched,
    'playthroughs': [for (final p in e.playthroughs) p.toJson()],
    'runWatched': s.watchedNow(e, kim)?.watched,
  })}\n';
}

/// Counting from a date and recorded watches (rc.12): a show watched by two
/// people, a Solo run of it from a date with one member counting earlier
/// plays, a Solo row with a date, a watch taken back.
List<MediaRecord> watchesFixtureRecords() {
  final ops = MediaOps(today: '2026-12-28');
  final show = ops.add(
    'Tin Lantern',
    id: uid(0x931),
    type: 'Show',
    added: '2026-01-02',
    auto: {
      'episodes': 2,
      'watches': {
        mediaWatchKey(kim, '2024-05-01', 's1e1'): true,
        mediaWatchKey(dana, '2026-12-21', 's1e1'): true,
        mediaWatchKey(kim, '2026-12-21', 's1e1'): true,
      },
    },
    source: 'jelly',
  );
  final film = ops.add(
    'Wine Dark Sea',
    id: uid(0x932),
    type: 'Movie',
    added: '2026-01-02',
    auto: {
      'watches': {mediaWatchKey(kim, '2024-06-01'): true},
    },
    source: 'jelly',
  );
  ops.apply(
    (s) => [
      createListChange(id: uid(0x933), name: 'Lanterns'),
      listChange(
        uid(0x933),
        members: [
          for (final e in [show, film]) {'entry': e, 'in': true},
        ],
      ),
    ],
  );
  ops.apply(
    (s) => createRunChanges(
      s,
      id: uid(0x934),
      list: uid(0x933),
      person: kim,
      queue: 'Solo',
      household: [kim, dana],
    ),
  );
  ops.apply((s) => [runSinceChange(s, uid(0x934), '2026-12-20')]);
  ops.apply((s) => [runMemberSinceChange(s, uid(0x934), film, 'ever')]);
  ops.apply((s) => queueEntryChanges(s, kim, 'Solo', film, today: ops.today));
  for (final (day, episode, seen) in [
    ('2026-12-22', 's1e2', true),
    ('2026-12-23', 's1e1', true),
    ('2026-12-23', 's1e1', null),
  ]) {
    ops.apply(
      (s) => [
        autoEntryChange(
          s,
          show,
          source: 'jelly',
          auto: {
            'watches': {mediaWatchKey(kim, day, episode): seen},
          },
        )!,
      ],
    );
  }
  return ops.all;
}

String watchesProjectionOf(Iterable<MediaRecord> records) {
  final s = MediaState.fold(records, today: '2026-12-28');
  final run = s.run(uid(0x934))!, p = s.runProgress(run);
  return '${const JsonEncoder.withIndent('  ').convert({
    'watches': {
      for (final e in s.entries.values) e.title: [for (final w in e.watches) '${w.person} ${w.day} ${w.episode}'],
    },
    'run': run.toJson(),
    'done': p.done,
    'next': p.next?.title,
    'solo': [for (final r in s.queue(kim, 'Solo')!.rows) '${r.target} ${r.since}'],
  })}\n';
}

/// TMDB Choose match candidates with overview and votes (rc.8 item 11).
List<MediaRecord> matchesFixtureRecords() {
  final ops = MediaOps(today: '2026-12-16');
  ops.add(
    'Wine Dark Sea',
    id: uid(0x911),
    type: 'Movie',
    added: '2026-01-02',
    auto: {
      'matches': [
        {
          'id': 'movie:12',
          'name': 'Wine Dark Sea',
          'released': '2026-07-17',
          'cover': {'provider': 'tmdb', 'id': 'abc123'},
          'overview': 'A king sails home from a long war.',
          'ratings': 6065,
        },
        {'id': 'tv:13', 'name': 'Wine Dark Sea', 'released': '2026'},
      ],
    },
    source: 'tmdb',
  );
  return ops.all;
}

/// A link TMDB no longer has (rc.8 item 6): an import link, the TMDB
/// source's `linkGone` for it.
List<MediaRecord> linkGoneFixtureRecords() {
  final ops = MediaOps(today: '2026-12-16');
  final e = ops.add(
    'Paper Comet',
    id: uid(0x921),
    type: 'Movie',
    added: '2026-01-02',
    auto: {
      'ids': {'tmdb': 'movie:796'},
    },
    source: 'import',
  );
  ops.apply(
    (s) => [
      autoEntryChange(s, e, source: 'tmdb', auto: {'linkGone': 'movie:796'})!,
    ],
  );
  return ops.all;
}

void main() {
  test(
    'freeze the rc.8 linkGone fixture',
    () => File('$_dir/linkgone-r2.operations').writeAsStringSync(
      '${linkGoneFixtureRecords().map((r) => r.encode()).join('\n')}\n',
    ),
    skip: Platform.environment['TANDEMLOG_FREEZE_MEDIA_LINKGONE'] == '1'
        ? false
        : 'Set TANDEMLOG_FREEZE_MEDIA_LINKGONE=1 to write the linkGone fixture.',
  );
  test(
    'freeze the rc.8 matches fixture',
    () => File('$_dir/matches-r2.operations').writeAsStringSync(
      '${matchesFixtureRecords().map((r) => r.encode()).join('\n')}\n',
    ),
    skip: Platform.environment['TANDEMLOG_FREEZE_MEDIA_MATCHES'] == '1'
        ? false
        : 'Set TANDEMLOG_FREEZE_MEDIA_MATCHES=1 to write the matches fixture.',
  );
  test(
    'freeze the rc.8 rewatch fixtures',
    () {
      final records = rewatchFixtureRecords();
      File(
        '$_dir/rewatch-r2.operations',
      ).writeAsStringSync('${records.map((r) => r.encode()).join('\n')}\n');
      File(
        '$_dir/rewatch-r2.projection.json',
      ).writeAsStringSync(rewatchProjectionOf(records));
    },
    skip: Platform.environment['TANDEMLOG_FREEZE_MEDIA_REWATCH'] == '1'
        ? false
        : 'Set TANDEMLOG_FREEZE_MEDIA_REWATCH=1 to write the rewatch fixtures.',
  );
  test(
    'freeze the rc.12 watches and dates fixtures',
    () {
      final records = watchesFixtureRecords();
      File(
        '$_dir/watches-r2.operations',
      ).writeAsStringSync('${records.map((r) => r.encode()).join('\n')}\n');
      File(
        '$_dir/watches-r2.projection.json',
      ).writeAsStringSync(watchesProjectionOf(records));
    },
    skip: Platform.environment['TANDEMLOG_FREEZE_MEDIA_WATCHES'] == '1'
        ? false
        : 'Set TANDEMLOG_FREEZE_MEDIA_WATCHES=1 to write the watches fixtures.',
  );
  test(
    'freeze the playthrough notes fixtures',
    () {
      final records = playthroughNotesFixtureRecords();
      File(
        '$_dir/playthrough-notes-r2.operations',
      ).writeAsStringSync('${records.map((r) => r.encode()).join('\n')}\n');
      File(
        '$_dir/playthrough-notes-r2.projection.json',
      ).writeAsStringSync(playthroughNotesProjectionOf(records));
    },
    skip: Platform.environment['TANDEMLOG_FREEZE_MEDIA_RUN_NOTES'] == '1'
        ? false
        : 'Set TANDEMLOG_FREEZE_MEDIA_RUN_NOTES=1 to write the playthrough notes fixtures.',
  );
  final freeze = Platform.environment['TANDEMLOG_FREEZE_MEDIA_R2'] == '1';
  test(
    'freeze the r2 Media fixtures',
    () async {
      final records = fixtureRecords();
      File(
        '$_dir/families-r2.operations',
      ).writeAsStringSync('${records.map((r) => r.encode()).join('\n')}\n');
      File(
        '$_dir/families-r2.projection.json',
      ).writeAsStringSync(projectionOf(records));
      // One complete action with import provenance through the real store.
      final root = await Directory.systemTemp.createTemp('media-freeze-');
      try {
        final profile = await LocalProfileDatabase.open('${root.path}/profile');
        final data = await Directory('${root.path}/data').create();
        final folder = LocalLogFolder(data.path);
        const writer = '00000000-0000-4000-8000-0000000000f1';
        final tasks = await TaskStore.open(
          folder,
          profile.root,
          profileDatabase: profile,
          writerIdentity: writer,
        );
        await folder.create('$writer.applog', Uint8List(0));
        await tasks.refresh();
        final media = await MediaStore.openUnified(tasks.unified!);
        final manifest = tasks.unified!.manifest;
        final plan = MediaImportPlan.decode(_plan());
        await media.apply(
          (s) => plan.actions.single.changes(s, people: testPerson).$1,
          provenance: plan.provenance(0),
        );
        await media.close();
        await tasks.close();
        await profile.close();
        final lines = LineSplitter.split(
          File('${data.path}/$writer.applog').readAsStringSync(),
        ).where((l) => l.contains('"media.import"')).toList();
        File('$_dir/import-action-r2.applog').writeAsStringSync(
          '${jsonEncode({'space': manifest.space, 'epoch': manifest.epoch, 'writer': writer})}\n'
          '${lines.single}\n',
        );
      } finally {
        await root.delete(recursive: true);
      }
    },
    skip: freeze
        ? false
        : 'Set TANDEMLOG_FREEZE_MEDIA_R2=1 to write the frozen fixtures.',
  );
  test(
    'freeze the r2 notes-field fixtures',
    () {
      final records = notesFixtureRecords();
      File(
        '$_dir/notes-r2.operations',
      ).writeAsStringSync('${records.map((r) => r.encode()).join('\n')}\n');
      File(
        '$_dir/notes-r2.projection.json',
      ).writeAsStringSync(notesProjectionOf(records));
    },
    skip: Platform.environment['TANDEMLOG_FREEZE_MEDIA_NOTES'] == '1'
        ? false
        : 'Set TANDEMLOG_FREEZE_MEDIA_NOTES=1 to write the notes fixtures.',
  );
}
