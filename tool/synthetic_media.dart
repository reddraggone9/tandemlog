// QA-only: the Media part of the synthetic start workload
// (initialize_synthetic_text_fixture.dart). Invented data in the sizes of a
// real household library after its import (design/performance-gate.md, native
// cold start): what a start pays for Media follows from bytes and operations.
import 'dart:convert';

import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_import.dart';
import 'package:tandemlog/media/media_store.dart';

const _pad = 'Synthetic';

Map<String, Object?> _entry(int i) {
  final year = 1985 + i % 40, month = 1 + i % 9;
  final released = '$year-0$month-1${i % 9}';
  final watched = i % 14 == 0;
  return {
    'key': 'start:$i',
    if (i % 3 == 0) 'type': 'Episode',
    'title': '$_pad media title number $i',
    if (i % 3 == 0) 'partOf': '$_pad series ${i ~/ 60}',
    'added': '20${10 + i % 15}-0$month-1${i % 9}',
    'source': '*',
    'manual': {
      if (i % 2 == 0) 'released': released,
      if (i % 2 == 0) 'ids': {'reference': '$_pad reference page $i'},
    },
    'auto': {
      if (i % 5 < 2)
        'igdb': {
          'released': released,
          'genres': ['Genre ${i % 12}', 'Genre ${i % 7 + 12}'],
          'developers': ['$_pad studio ${i % 90}'],
          'publishers': ['$_pad publisher ${i % 60}'],
          'platforms': [for (var p = 0; p <= i % 5; p++) 'Platform $p'],
          'cover': {'provider': 'igdb', 'id': 'co${10000 + i}'},
          'ids': {'igdb': 10000 + i},
          'gameType': 'main',
          'igdbRatings': i % 900,
          if (i % 2 == 0)
            'versions': [
              for (var v = 0; v < 3; v++)
                {
                  'id': '${900000 + i * 3 + v}',
                  'name': '$_pad media title number $i, version $v',
                  'released': released,
                  'platforms': ['Platform $v'],
                },
            ],
        },
      if (i % 5 == 2 || i % 5 == 3)
        'tmdb': {
          'released': released,
          'genres': ['Genre ${i % 9}', 'Genre ${i % 5 + 9}'],
          'cover': {
            'provider': 'tmdb',
            'id': '/syntheticcover${100000 + i}.jpg',
          },
          'ids': {'tmdb': 'tv/${20000 + i}'},
        },
      if (i % 2 == 0)
        'critics': {
          'hltbMainHours': 5 + i % 60,
          'hltb100Hours': 10 + i % 90,
          'metacritic': 60 + i % 40,
          'ids': {'critics': '$_pad-media-title-number-$i'},
        },
      if (i % 14 == 1)
        'shop': {
          'lastPlayed': '2026-0$month-0$month',
          'playHours': 1 + i % 30,
          'ids': {'shop': '${30000 + i}'},
        },
    },
    if (i % 3 == 1)
      'owned': [
        {'platform': 'Platform ${i % 8}', 'format': 'digital'},
      ],
    if (i % 53 == 0) 'notes': '$_pad note. ${'Words of it. ' * (i % 40)}',
    'playthroughs': [
      if (i % 5 == 0)
        {
          'key': 'p',
          'state': 'finished',
          'who': watched ? ['A', 'B'] : ['A'],
          'started': '2020-01-01',
          'finished': '2020-02-01',
        }
      else if (i % 211 == 1)
        {
          'key': 'p',
          'state': 'inProgress',
          'who': ['A'],
          'started': '2026-0$month-01',
        },
    ],
  };
}

/// [entries] in import actions of 1,000, then [lists] of 45 members each,
/// some with runs and a queue.
List<int> syntheticMediaPlan(int entries, int lists) => utf8.encode(
  jsonEncode({
    'format': 'tandemlog.media-import-plan',
    'version': 2,
    'inputs': [
      {'kind': 'synthetic', 'path': 'synthetic', 'sha256': 'c' * 64},
    ],
    'actions': [
      for (var from = 0; from < entries; from += 1000)
        {
          'label': 'Entries from $from',
          if (from == 0)
            'sources': [
              {'id': 'critics', 'name': '$_pad critics'},
              {'id': 'shop', 'name': '$_pad shop'},
            ],
          'entries': [
            for (var i = from; i < entries && i < from + 1000; i++) _entry(i),
          ],
        },
      {
        'label': 'Lists, runs and a queue',
        'lists': [
          for (var l = 0; l < lists; l++)
            {
              'key': 'start:$l',
              'name': '$_pad list $l',
              'kind': l % 3 == 0
                  ? 'Other'
                  : (l % 3 == 1 ? 'Series' : 'Developer'),
              'members': [
                for (var m = 0; m < 45; m++)
                  {'entry': 'start:${(l * 45 + m) % entries}'},
              ],
            },
        ],
        'runs': [
          for (var l = 0; l < lists; l++)
            {
              'key': 'start:$l',
              'list': 'start:$l',
              'person': 'A',
              'queue': 'Solo',
              'goal': 'all',
            },
        ],
        'queues': [
          {
            'person': 'A',
            'queue': 'Solo',
            'rows': [
              for (var l = 0; l < lists; l++) {'run': 'start:$l'},
              for (var i = 2; i < entries && i < 2500; i += 5)
                {'entry': 'start:$i'},
            ],
          },
        ],
      },
    ],
  }),
);

/// Writes the library as import actions, then [updates] single changes as
/// scheduled sources and people make them, and returns what a reader must
/// find.
Future<void> seedSyntheticMedia(
  MediaStore media, {
  required int entries,
  required int lists,
  required int updates,
  required String Function(String name) people,
}) async {
  final plan = MediaImportPlan.decode(syntheticMediaPlan(entries, lists));
  for (final action in plan.actions) {
    final written = await media.apply(
      (state) => action
          .changes(state, people: people, textEngine: media.textEngine)
          .$1,
      provenance: plan.provenance(action.index),
    );
    if (written.isEmpty) throw StateError('Synthetic Media wrote nothing.');
  }
  for (var u = 0; u < updates; u++) {
    final entry = entryIdForKey('start:${u * 11 % entries}');
    final written = await media.apply(
      (state) => [
        ?autoEntryChange(
          state,
          entry,
          source: 'shop',
          auto: {'playMinutes': 5000 + u, 'lastPlayed': '2026-10-1${u % 9}'},
        ),
      ],
    );
    if (written.length != 1) throw StateError('Synthetic update $u differs.');
  }
}

/// What the measured start must have loaded.
Map<String, int> syntheticMediaCounts(MediaStore media) => {
  'operations': media.records.length,
  'entries': media.state.entries.length,
  'lists': media.state.lists.length,
};
