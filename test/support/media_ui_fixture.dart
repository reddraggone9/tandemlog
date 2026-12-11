import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:tandemlog/media/media_catalog_access.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_state.dart';

import 'media_ops.dart';

/// An invented household for the Media views (tests, previews and review
/// screenshots): person Kim with Solo / watched / Together games, an
/// ongoing game with open objectives and one without, a slot, two runs of
/// one series (Solo and Together), finished and dropped games, and person
/// Dana who watches one of Kim's and has her own game. All titles invented.
class MediaUiFixture {
  MediaUiFixture({String today = '2026-12-10'}) : ops = MediaOps(today: today);
  final MediaOps ops;
  final ids = <String, String>{};
  late final String series, togetherRun, soloRun, slot;

  MediaState get state => ops.state;

  String _add(
    String title, {
    Map<String, Object?> auto = const {},
    String type = 'Game',
    String? cover,
  }) {
    final id = ops.add(
      title,
      type: type,
      auto: {
        ...auto,
        if (cover != null) 'cover': {'provider': 'igdb', 'id': cover},
      },
      source: 'igdb',
    );
    return ids[title] = id;
  }

  void _start(
    String title, {
    String person = kim,
    List<String>? who,
    List<String> watchers = const [],
    String? withText,
    String? started,
    bool ongoing = false,
    String? goal,
    List<String> slots = const [],
  }) => ops.apply(
    (s) => startChanges(
      s,
      ids[title]!,
      person: person,
      who: who,
      watchers: watchers,
      withText: withText,
      started: started,
      ongoing: ongoing,
      goal: goal,
      slots: slots,
    ),
  );

  void _note(String title, String text, String date, int n) => ops.apply(
    (s) => [
      noteChange(s, ids[title]!, {
        'id': uid(0x9000 + n),
        'date': date,
        'text': text,
        'playthrough': null,
      }),
    ],
  );

  void _queue(String person, String queue, String target, String kind) =>
      ops.apply(
        (s) => [
          queueAddChange(
            s,
            person,
            queue,
            target,
            kind: kind,
            household: [kim, dana],
          ),
        ],
      );

  void _finish(String title, String date, {String? level, String? verdict}) {
    _start(title, started: date);
    ops.apply(
      (s) => finishChanges(
        s,
        ids[title]!,
        person: kim,
        date: date,
        level: level,
        verdict: verdict,
      ),
    );
  }

  /// Builds the fixture (idempotent per instance: call once).
  MediaUiFixture build() {
    slot = uid(0x700);
    ops.apply(
      (s) => [
        slotChange(slot, {
          'name': 'Handheld',
          'person': kim,
          'position': 0,
          'candidates': 'tags',
        }),
        slotChange(uid(0x701), {
          'name': 'Series',
          'person': kim,
          'position': 1,
          'candidates': 'series',
        }),
      ],
    );
    // In progress: Solo.
    _add(
      'Lantern Road',
      cover: 'c1',
      auto: {
        'lastPlayed': '2026-12-08',
        'hltbMainMinutes': 930,
        'metacritic': 89,
      },
    );
    _start('Lantern Road', started: '2026-11-20', slots: [slot]);
    _add(
      'Harvest Hollow',
      cover: 'c2',
      auto: {'lastPlayed': '2026-11-24', 'hltbMainMinutes': 2130},
    );
    _start('Harvest Hollow', started: '2026-10-01');
    _note(
      'Harvest Hollow',
      'Upgrade the backpack, then the barn',
      '2026-11-24',
      1,
    );
    // Watched by Dana.
    _add(
      'Crystal Throne XI',
      cover: 'c3',
      auto: {
        'lastPlayed': '2026-11-07',
        'hltbMainMinutes': 2310,
        'metacritic': 87,
      },
    );
    _start('Crystal Throne XI', watchers: [dana], started: '2026-09-01');
    // Together, and with an outside friend.
    _add(
      'Glass Harbor',
      cover: 'c4',
      auto: {'lastPlayed': '2026-12-05', 'playMinutes': 1500},
    );
    _start('Glass Harbor', who: [kim, dana], started: '2026-11-01');
    _add('Block Frontier', cover: 'c5', auto: {'lastPlayed': '2026-12-02'});
    _start('Block Frontier', who: [kim, dana], started: '2026-06-01');
    _add('Velvet Signal', auto: {'hltbMainMinutes': 300, 'metacritic': 73});
    _start('Velvet Signal', withText: 'a cousin', started: '2026-10-16');
    // Ongoing with open objectives (In progress) and without (Ongoing).
    _add(
      'Realm Eternal',
      cover: 'c6',
      auto: {'lastPlayed': '2026-12-07', 'playMinutes': 34560},
    );
    _start('Realm Eternal', ongoing: true, started: '2024-12-01');
    ops.apply(
      (s) => [
        autoEntryChange(
          s,
          ids['Realm Eternal']!,
          source: 'planner',
          auto: {
            'objectives': {'open': 23, 'label': 'Planner'},
          },
        )!,
      ],
    );
    _add(
      'Pocket Garden',
      auto: {'lastPlayed': '2026-10-25', 'playMinutes': 270},
    );
    _start('Pocket Garden', ongoing: true, started: '2026-01-01');
    _add('Wander Pals');
    _start('Wander Pals', ongoing: true, started: '2025-05-01');
    // Dana's own game.
    _add('Moonlit Bakery', cover: 'c2', auto: {'lastPlayed': '2026-12-09'});
    _start('Moonlit Bakery', person: dana, started: '2026-12-01');

    // A series with two runs.
    series = uid(0x800);
    final members = [
      for (final (i, t) in [
        'Orbit Saga',
        'Orbit Saga 2',
        'Orbit Saga 3',
        'Orbit: Echoes',
        'Orbit Saga 4',
      ].indexed)
        _add(
          t,
          auto: {'released': '${2001 + i * 3}-11-15'},
          cover: 'c${1 + i % 6}',
        ),
    ];
    ops.apply(
      (s) => [
        createListChange(id: series, name: 'Orbit Saga', kind: 'Series'),
        listChange(
          series,
          members: [
            for (final m in members) {'entry': m, 'in': true},
          ],
        ),
      ],
    );
    togetherRun = uid(0x810);
    soloRun = uid(0x811);
    ops.apply(
      (s) => createRunChanges(
        s,
        id: soloRun,
        list: series,
        person: kim,
        queue: 'Solo',
        goal: 'achievements',
      ),
    );
    _finish('Orbit Saga', '2025-03-02', level: '100%', verdict: 'Loved it');
    _finish('Orbit Saga 2', '2026-02-01', level: 'Credits');
    ops.apply(
      (s) => createRunChanges(
        s,
        id: togetherRun,
        list: series,
        person: kim,
        queue: 'Together',
        household: [kim, dana],
      ),
    );

    // Backlog (added bottom-up: new rows go on top).
    _add(
      'Dust Atlas',
      auto: {
        'released': '2009-04-02',
        'hltbMainMinutes': 2430,
        'metacritic': 86,
      },
    );
    _queue(kim, 'Solo', ids['Dust Atlas']!, 'entry');
    _add(
      'Quiet Engine',
      cover: 'c3',
      auto: {'released': '2019-08-27', 'metacritic': 86},
    );
    _queue(kim, 'Solo', ids['Quiet Engine']!, 'entry');
    _queue(kim, 'Solo', soloRun, 'run');
    _add('Starfall Tactics', auto: {'released': '2027-03-01'});
    _queue(kim, 'Solo', ids['Starfall Tactics']!, 'entry');
    _add(
      'Paper Moon Rising',
      cover: 'c1',
      auto: {
        'released': '2024-05-09',
        'hltbMainMinutes': 630,
        'metacritic': 86,
      },
    );
    _queue(kim, 'Solo', ids['Paper Moon Rising']!, 'entry');
    _note('Paper Moon Rising', 'A gift from a friend', '2025-12-25', 2);
    _add('Tide Keepers', cover: 'c5', auto: {'released': '2021-03-01'});
    _queue(kim, 'Solo', ids['Tide Keepers']!, 'entry');
    ops.apply((s) => [?queueSavedChange(s, kim, ids['Tide Keepers']!, true)]);
    _add('Twin Lanterns', cover: 'c4', auto: {'released': '2018-03-23'});
    _queue(kim, 'Together', ids['Twin Lanterns']!, 'entry');
    _note('Twin Lanterns', 'Co-op: one controller each', '2026-11-30', 3);
    _queue(kim, 'Together', togetherRun, 'run');
    _add('Cardboard Kart', cover: 'c6', auto: {'released': '2023-10-20'});
    // The Together queue is shared: Dana adds to the same one.
    _queue(dana, 'Together', ids['Cardboard Kart']!, 'entry');

    // Finished and dropped.
    _add('Silver Pocket', cover: 'c2');
    _finish('Silver Pocket', '2026-10-13', level: '100%', verdict: 'Loved it');
    _add('Night Market', cover: 'c4');
    _finish(
      'Night Market',
      '2026-05-10',
      level: 'Credits',
      verdict: 'Glad I played it',
    );
    _add('Old Lighthouse', cover: 'c6');
    _finish('Old Lighthouse', '2025-11-08', level: 'Credits + extras');
    ops.apply((s) => [planChange(s, ids['Old Lighthouse']!, person: kim)]);
    _add('Long Winter');
    _start('Long Winter', started: '2025-01-01');
    ops.apply(
      (s) =>
          dropChanges(s, ids['Long Winter']!, person: kim, date: '2025-02-01'),
    );
    // A show.
    _add('Harbor Lights', type: 'Show', auto: {'episodes': 30});
    _queue(kim, 'Solo', ids['Harbor Lights']!, 'entry');
    return this;
  }
}

const _covers = [
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGOwju4BAAH3ASOketZ8AAAAAElFTkSuQmCC',
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGPo8bIGAAJ3ARJDrrEBAAAAAElFTkSuQmCC',
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGOwrooGAAIEARFSEN+DAAAAAElFTkSuQmCC',
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGOoiu4BAAK0AWJWmtWeAAAAAElFTkSuQmCC',
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGPoqbIGAALXAUJ3flXmAAAAAElFTkSuQmCC',
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGPQz68CAAHpARmpcs4AAAAAAElFTkSuQmCC',
];

/// A catalogue without network: placeholder covers (solid colours) when
/// [covers] is on, canned Add results, and a record of schedule calls.
class FakeMediaCatalog extends ChangeNotifier implements MediaCatalogAccess {
  FakeMediaCatalog({this.covers = false, this.results = const []});
  final bool covers;
  final List<MediaAddCandidate> results;
  final calls = <String>[];
  final searches = <String>[];

  @override
  ImageProvider? cover(Map? cover, {bool big = false}) {
    final id = cover?['id'];
    if (!covers || id is! String || !id.startsWith('c')) return null;
    final i = (int.tryParse(id.substring(1)) ?? 1) - 1;
    return MemoryImage(base64Decode(_covers[i % _covers.length]));
  }

  @override
  bool canSearch({required bool games}) => true;

  @override
  Future<List<MediaAddCandidate>?> search(
    String text, {
    required bool games,
  }) async {
    searches.add(text);
    final q = text.toLowerCase();
    return [
      for (final r in results)
        if (r.title.toLowerCase().contains(q)) r,
    ];
  }

  @override
  void mediaShown() => calls.add('shown');
  @override
  void mediaHidden() => calls.add('hidden');
  @override
  void changed() => calls.add('changed');
}
