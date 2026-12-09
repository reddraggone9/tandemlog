import 'package:flutter/material.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'media_ops.dart';

const mediaToday = '2026-12-09';

/// Synthetic library for Media UI tests: five slots (two empty, one with a
/// list suggestion, one with no candidate), a few Series lists, part-of runs,
/// an excluded member and a list with notes. No household data.
class MediaUiLibrary {
  MediaUiLibrary({int longParts = 0}) {
    var n = 0;
    String next() => uid(++n);
    // Slots.
    for (final (i, name) in [
      'One-handed retro',
      'Modern',
      'Dual-screen handheld',
      'Series',
      'Hester watches',
    ].indexed) {
      final id = next();
      slots[name] = id;
      ops.op(writerA, ++clock, 'slot.edit', id, {
        'values': {
          'name': name,
          'position': i,
          'candidates': name == 'Series' ? 'series' : 'tags',
        },
      });
    }
    String add(
      String title, {
      String status = 'Backlog',
      String? released,
      String? added,
      String? partOf,
      Map<String, Object?> auto = const {},
      Map<String, bool> slotsOn = const {},
      List<Map<String, Object?>> playthroughs = const [],
      List<Map<String, Object?>> owned = const [],
      List<String> who = const ['Lee'],
    }) {
      final id = next();
      entries[title] = id;
      ops.op(writerA, ++clock, 'entry.import', id, {
        'values': {
          'type': 'Game',
          'title': title,
          'partOf': partOf,
          'status': status,
          'parkedReason': null,
          'who': who,
          'added': added,
        },
        'manual': const <String, Object?>{},
        'auto': {'released': ?released, ...auto},
        'slots': slotsOn,
        'autoSlots': const <String>[],
        'owned': owned,
        'notes': const <Object?>[],
        'playthroughs': [
          ...playthroughs,
          if (status == 'In progress')
            {
              'id': next(),
              'started': '2026-11-02',
              'finished': null,
              'level': 'unknown',
              'verdict': null,
              'ended': 'open',
              'minutes': null,
              'platform': null,
            },
        ],
      });
      return id;
    }

    // Zelda: one finished, one in progress elsewhere, Next = Twilight Princess.
    add(
      'Ocarina of Time',
      status: 'Finished',
      released: '1998-11-21',
      added: '2019-01-02',
      playthroughs: [
        finishedPlay(
          next(),
          started: '2023-02-01',
          finished: '2023-04-10',
          level: '100%',
        ),
      ],
      owned: [
        {'id': next(), 'platform': 'N64', 'format': 'physical'},
      ],
    );
    add(
      'The Minish Cap',
      status: 'In progress',
      released: '2004-11-04',
      added: '2019-01-03',
      slotsOn: {slots['Dual-screen handheld']!: true},
      auto: {'hltbMainMinutes': 900, 'hltb100Minutes': 1500},
    );
    add(
      'Twilight Princess',
      released: '2006-11-19',
      added: '2019-01-04',
      auto: {'hltbMainMinutes': 2700, 'hltb100Minutes': 4200, 'opencritic': 95},
      owned: [
        {'id': next(), 'platform': 'Wii', 'format': 'physical'},
      ],
    );
    add('Breath of the Wild', released: '2017-03-03', added: '2020-05-01');
    add('Tears of the Kingdom', released: '2030-05-12', added: '2023-05-12');
    add('Zelda (CD-i)', released: '1993-10-10', added: '2019-01-01');
    // Modern + Hester watches in progress.
    add(
      'Final Fantasy XVI',
      status: 'In progress',
      released: '2023-06-22',
      added: '2023-06-22',
      who: const ['Hester', 'Lee'],
      slotsOn: {slots['Modern']!: true, slots['Hester watches']!: true},
      auto: {'target': 'Credits', 'opencritic': 87},
    );
    add('Hades', released: '2020-09-17', added: '2021-01-01');
    add(
      'Bastion',
      released: '2011-07-20',
      added: '2018-03-01',
      auto: {'target': '100%'},
      playthroughs: [
        finishedPlay(next(), started: '2018-03-01', finished: '2018-03-15'),
      ],
    );
    add(
      'Harvest Moon: More Friends',
      released: '2003-04-18',
      added: '2017-07-07',
      slotsOn: {slots['One-handed retro']!: true},
    );
    add(
      'Hogwarts Legacy',
      status: 'Parked',
      released: '2023-02-10',
      added: '2023-02-10',
    );
    add(
      'Stardew Valley',
      status: 'In progress',
      released: '2016-02-26',
      added: '2016-03-01',
      who: const ['Hester', 'Lee'],
    );
    add(
      'Anthem',
      status: 'Dropped',
      released: '2019-02-22',
      added: '2019-02-22',
      playthroughs: [
        {
          'id': next(),
          'started': '2019-03-01',
          'finished': '2019-03-09',
          'level': 'unknown',
          'verdict': "Wish I'd spent the time elsewhere",
          'ended': 'dropped',
          'minutes': 600,
          'platform': 'PC',
        },
      ],
    );
    // Pokémon parts: a part-of run.
    for (final (i, part) in [
      'Bulbasaur',
      'Ivysaur',
      'Venusaur',
      'Charmander',
    ].indexed) {
      add(
        part,
        partOf: 'Pokémon Red',
        released: '1996-02-27',
        added: '2026-01-0${i + 1}',
        status: i < 2 ? 'Finished' : 'Backlog',
      );
    }
    // A long list.
    for (var i = 0; i < longParts; i++) {
      add(
        'Dex #${i + 1}',
        partOf: 'Living Dex ${i ~/ 151 + 1}',
        status: i < longParts * 3 ~/ 4 ? 'Finished' : 'Backlog',
        added: '2026-02-01',
      );
    }
    String list(
      String name,
      String kind,
      List<String> titles, {
      List<String> excluded = const [],
      String notes = '',
    }) {
      final id = next();
      lists[name] = id;
      ops.op(writerA, ++clock, 'list.edit', id, {
        'values': {
          'name': name,
          'kind': kind,
          'notes': notes,
          'position': lists.length * 1024,
        },
        'members': [
          for (final (i, t) in titles.indexed)
            {
              'entry': entries[t]!,
              'in': true,
              'excluded': excluded.contains(t),
              'manualPosition': i,
            },
        ],
      });
      return id;
    }

    list('Up Next', 'Other', ['Hades', 'Harvest Moon: More Friends']);
    list(
      'The Legend of Zelda',
      'Series',
      [
        'Zelda (CD-i)',
        'Ocarina of Time',
        'The Minish Cap',
        'Twilight Princess',
        'Breath of the Wild',
        'Tears of the Kingdom',
      ],
      excluded: ['Zelda (CD-i)'],
      notes: 'Play the 3DS remakes where they exist.\nSkip the CD-i games.',
    );
    list('Pokémon', 'Series', [
      'Bulbasaur',
      'Ivysaur',
      'Venusaur',
      'Charmander',
    ]);
    list('Supergiant Games', 'Developer', ['Bastion', 'Hades']);
    list('Empty series', 'Series', const []);
    if (longParts > 0) {
      list('Living Dex', 'Series', [
        for (var i = 0; i < longParts; i++) 'Dex #${i + 1}',
      ]);
    }
  }

  final ops = MediaOps();
  int clock = 0;
  final slots = <String, String>{};
  final entries = <String, String>{};
  final lists = <String, String>{};

  MediaState get state => MediaState.fold(ops.all, today: mediaToday);

  /// Appends [changes] as one local action; returns its records.
  List<MediaRecord> append(List<MediaChange> changes) => [
    for (final c in changes)
      ops.op(writerA, ++clock, c.family, c.subject, c.value),
  ];
}

/// Hosts [MediaPage] over [MediaUiLibrary] with an in-memory history and a
/// session Undo, so widget tests exercise the real page and editor.
class MediaPageHarness extends StatefulWidget {
  const MediaPageHarness({super.key, required this.library, this.theme});
  final MediaUiLibrary library;
  final ThemeData? theme;
  @override
  State<MediaPageHarness> createState() => MediaPageHarnessState();
}

class MediaPageHarnessState extends State<MediaPageHarness> {
  late MediaState state = widget.library.state;
  final undo = <({String label, List<MediaRecord> records})>[];
  final pageKey = GlobalKey<MediaPageState>();
  int writes = 0;

  Future<void> apply(
    String label,
    List<MediaChange> Function(MediaState) plan,
  ) async {
    final changes = plan(state);
    if (changes.isEmpty) return;
    final records = widget.library.append(changes);
    writes++;
    setState(() {
      undo.add((label: label, records: records));
      state = widget.library.state;
    });
  }

  Future<void> undoLatest() async {
    final last = undo.removeLast();
    widget.library.append(undoChanges(mediaSpace, last.records));
    setState(() => state = widget.library.state);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: widget.theme,
    home: MediaPage(
      key: pageKey,
      state: state,
      today: () => mediaToday,
      onApply: apply,
      people: const ['Hester', 'Lee'],
      userName: 'Lee',
      undoLabel: undo.isEmpty ? 'Undo' : 'Undo ${undo.last.label}',
      onUndo: undo.isEmpty ? null : undoLatest,
    ),
  );
}
