import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/catalog/catalog.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_platforms.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';

/// rc.5 (design/media.md §2 "Platform from a list", §3 "Ownership from
/// sources", "Owned, unplanned"): platforms picked from IGDB's list as an
/// atomic name + id pair; copies a source reports; the Owned, unplanned
/// view. Invented titles only.
void main() {
  group('platform list', () {
    test('every platform string the household writes resolves to one row '
        'with its short label', () {
      const expected = {
        'PS3': (9, 'PS3'),
        'SNES': (19, 'SNES'),
        'GBA': (24, 'GBA'),
        '3DS': (37, '3DS'),
        'PSP': (38, 'PSP'),
        'PS2': (8, 'PS2'),
        'PC': (6, 'PC'),
        'PC (Microsoft Windows)': (6, 'PC'),
        'Switch': (130, 'Switch'),
        'DS': (20, 'DS'),
        'GameCube': (21, 'GameCube'),
        'PS1': (7, 'PS1'),
        'PS4': (48, 'PS4'),
        'Xbox Series X|S': (169, 'Xbox Series X|S'),
        'Game Boy Color': (22, 'GBC'),
        'NES': (18, 'NES'),
        'Wii': (5, 'Wii'),
        'Xbox 360': (12, 'Xbox 360'),
        'N64': (4, 'N64'),
        'GBC': (22, 'GBC'),
        'GB': (33, 'GB'),
        'Android': (34, 'Android'),
        'Xbox One': (49, 'Xbox One'),
        'Family Computer Disk System': (51, 'FDS'),
        'Linux': (3, 'Linux'),
        'PS5': (167, 'PS5'),
        'Wii U': (41, 'Wii U'),
        'Nintendo Switch 2': (508, 'Switch 2'),
        'Game Boy Advance': (24, 'GBA'),
        'igdb:9': (9, 'PS3'),
        'windows': (6, 'PC'),
      };
      for (final x in expected.entries) {
        final m = MediaPlatforms.resolve(x.key);
        expect(m, isA<MediaPlatformFound>(), reason: x.key);
        final p = (m as MediaPlatformFound).platform;
        expect((p.id, p.short), x.value, reason: x.key);
      }
    });

    test('what IGDB lacks is refused with the nearest rows', () {
      for (final text in ['Console', 'Meta Quest', 'PS3 or Xbox 360']) {
        expect(
          MediaPlatforms.resolve(text),
          isA<MediaPlatformUnknown>(),
          reason: text,
        );
      }
      final near = MediaPlatforms.resolve('Meta Quest') as MediaPlatformUnknown;
      expect(near.nearest.map((p) => p.id), containsAll([386, 471]));
      expect(near.nearest.length, lessThanOrEqualTo(5));
    });

    test('a name IGDB joins with "/" resolves from either half', () {
      // Each half, and a half without its maker (a first word that begins
      // several platform names).
      for (final MapEntry(:key, :value) in {
        'Genesis': 29,
        'Mega Drive': 29,
        'sega mega drive': 29,
        'Master System': 64,
        'Sega Master System': 64,
        'Mark III': 64,
        'TurboGrafx-16': 86,
        'PC Engine': 86,
        // A variant of a joined name carries its extra word to each half.
        'PC Engine CD': 150,
        'TurboGrafx-16 CD': 150,
        'Atari ST': 63,
        'Atari STE': 63,
        'Videopac G7000': 133,
      }.entries) {
        final m = MediaPlatforms.resolve(key);
        expect(m, isA<MediaPlatformFound>(), reason: key);
        expect((m as MediaPlatformFound).platform.id, value, reason: key);
      }
      // A part without a letter means the slash is part of one name.
      for (final text in ['Commodore Plus', '4', 'Dragon 64', '128']) {
        expect(
          MediaPlatforms.resolve(text),
          isNot(isA<MediaPlatformFound>()),
          reason: text,
        );
      }
    });

    test('the bundled list: 220 rows, consoles first, search by any name', () {
      expect(MediaPlatforms.all, hasLength(220));
      expect(MediaPlatforms.all.first.type, 1);
      expect(MediaPlatforms.search('gamecube').first.id, 21);
      expect(MediaPlatforms.search('pokemon').map((p) => p.id), [166]);
      expect(MediaPlatforms.search('xbox').map((p) => p.id), contains(12));
      expect(MediaPlatforms.label('PlayStation 3', '9'), 'PS3');
      expect(MediaPlatforms.label('Console', null), 'Console');
    });
  });

  group('platform pair (atomic)', () {
    late MediaOps ops;
    late String entry, pt;
    setUp(() {
      ops = MediaOps();
      entry = ops.add('Lantern Road');
      pt = uid(500);
      ops.apply(
        (s) => [
          planChange(
            s,
            entry,
            person: kim,
            playthroughId: pt,
            platform: 'PlayStation 3',
            platformIgdb: '9',
          ),
        ],
      );
    });
    MediaPlaythrough play() =>
        ops.state.entries[entry]!.playthroughs.singleWhere((p) => p.id == pt);

    test('picked: the name with its id; rows show the short label', () {
      expect(play().platform, 'PlayStation 3');
      expect(play().platformIgdb, '9');
      expect(play().platformLabel, 'PS3');
    });

    test('typed after picked: the old id no longer counts; Undo restores '
        'it', () {
      final typed = ops.apply(
        (s) => [
          playthroughChange(s, entry, {'id': pt, 'platform': 'Console'}),
        ],
      );
      expect(play().platform, 'Console');
      expect(play().platformIgdb, isNull);
      expect(play().platformLabel, 'Console');
      ops.apply((s) => undoChanges(mediaSpace, typed));
      expect(play().platform, 'PlayStation 3');
      expect(play().platformIgdb, '9');
    });

    test('concurrent: the winning name decides whether its id counts', () {
      // Another device types a name at a later clock: text wins, no id.
      ops.op(writerB, 5000, 'playthrough.edit', entry, {
        'playthrough': {'id': pt, 'platform': 'Console'},
      });
      expect(play().platform, 'Console');
      expect(play().platformIgdb, isNull);
      // Then this device picks Xbox 360 later still: both from that write.
      ops.op(writerA, 6000, 'playthrough.edit', entry, {
        'playthrough': {'id': pt, 'platform': 'Xbox 360', 'platformIgdb': '12'},
      });
      expect(play().platformIgdb, '12');
      // An earlier peer write of only a name never pairs with the later id.
      ops.op(writerB, 5500, 'playthrough.edit', entry, {
        'playthrough': {'id': pt, 'platform': 'Wii'},
      });
      expect(play().platform, 'Xbox 360');
      expect(play().platformIgdb, '12');
    });

    test('an id needs a name beside it', () {
      for (final bad in [
        {'id': pt, 'platformIgdb': '9'},
        {'id': pt, 'platform': null, 'platformIgdb': '9'},
        {'id': pt, 'platform': 'PlayStation 3', 'platformIgdb': 'ps3'},
      ]) {
        expect(
          () => ops.op(writerA, 9000, 'playthrough.edit', entry, {
            'playthrough': bad,
          }),
          throwsFormatException,
          reason: '$bad',
        );
      }
      expect(
        () => ops.op(writerA, 9000, 'owned.edit', entry, {
          'owned': {'id': uid(9), 'platformIgdb': '6'},
        }),
        throwsFormatException,
      );
    });

    test('no reason without a platform; clearing the platform clears it', () {
      expect(
        () => planChange(
          MediaState.fold(const [], today: '2026-12-10'),
          entry,
          person: kim,
          platformReason: 'Why',
        ),
        throwsA(anything),
      );
      ops.apply(
        (s) => [
          planChange(s, entry, person: kim, platformReason: 'Ports differ'),
        ],
      );
      expect(play().platformReason, 'Ports differ');
      ops.apply((s) => [planChange(s, entry, person: kim, platform: '')]);
      expect(play().platform, isNull);
      expect(play().platformReason, isNull);
      expect(
        () => planChange(ops.state, entry, person: kim, platformReason: 'x'),
        throwsA(isA<MediaInputFailure>()),
      );
    });
  });

  group('owned copies from sources', () {
    late MediaOps ops;
    setUp(() => ops = MediaOps());
    Map<String, Object?> steam({String? person}) => {
      'platform': 'PC (Microsoft Windows)',
      'platformIgdb': '6',
      'format': 'digital',
      'via': 'Steam',
      'person': ?person,
    };

    test('a source copy: owned, not personal, says where it came from', () {
      final e = ops.add(
        'Lantern Road',
        source: 'steam',
        auto: {
          'owned': [steam(person: kim)],
        },
      );
      final entry = ops.state.entries[e]!;
      expect(entry.owns, isTrue);
      expect(entry.personal, isFalse);
      expect(entry.owned, isEmpty);
      expect(entry.autoOwned.single.source, 'steam');
      expect(entry.ownedCopies.single.platformLabel, 'PC');
      expect(entry.ownsFor(kim), isTrue);
      expect(entry.ownsFor(dana), isFalse);
      expect(entry.sourcesOf('owned'), ['steam']);
      // The catalogue's snapshot uses the same definition.
      expect(catalogSnapshotOf(ops.state).byId[e]!.personal, isFalse);
    });

    test("a person's matching copy stands for the source's (one line)", () {
      final e = ops.add(
        'Lantern Road',
        source: 'steam',
        auto: {
          'owned': [steam()],
        },
      );
      ops.apply(
        (s) => [
          ownedChange(s, e, {
            'id': uid(77),
            'platform': 'PC (Microsoft Windows)',
            'format': 'digital',
            'via': null,
          }),
        ],
      );
      final entry = ops.state.entries[e]!;
      expect(entry.ownedCopies, hasLength(1));
      expect(entry.ownedCopies.single.automatic, isFalse);
      expect(entry.ownedCopies.single.store, 'Steam');
      expect(entry.personal, isTrue);
      // A physical copy is another copy.
      ops.apply(
        (s) => [
          ownedChange(s, e, {'id': uid(77), 'format': 'physical'}),
        ],
      );
      expect(ops.state.entries[e]!.ownedCopies, hasLength(2));
    });

    test('sources add up (union); null removes one source\'s copies', () {
      final e = ops.add(
        'Lantern Road',
        source: 'steam',
        auto: {
          'owned': [steam()],
        },
      );
      ops.apply(
        (s) => [
          ?autoEntryChange(
            s,
            e,
            source: 'gog',
            auto: {
              'owned': [
                {'platform': 'Linux', 'platformIgdb': '3', 'format': 'digital'},
              ],
            },
          ),
        ],
      );
      expect(ops.state.entries[e]!.autoOwned.map((o) => o.source), [
        'gog',
        'steam',
      ]);
      ops.apply(
        (s) => [
          ?autoEntryChange(s, e, source: 'steam', auto: {'owned': null}),
        ],
      );
      expect(ops.state.entries[e]!.autoOwned.single.source, 'gog');
    });

    test('the owned field is checked: non-empty, at most 20, known keys', () {
      for (final bad in [
        <Object?>[],
        List.filled(21, steam()),
        [
          {...steam(), 'price': 5},
        ],
        [
          {'format': 'digital'},
        ],
        [
          {...steam(), 'person': 'Kim'},
        ],
      ]) {
        expect(
          () => validateMediaLayerField('owned', bad, manual: false),
          throwsFormatException,
          reason: '$bad',
        );
      }
      expect(
        () => validateMediaLayerField('owned', [steam()], manual: true),
        throwsFormatException,
      );
    });
  });

  group('copies with an owner (rc.6)', () {
    late MediaOps ops;
    setUp(() => ops = MediaOps());
    MediaChange copy(
      MediaState s,
      String e,
      int id, {
      String? person,
      String platform = 'Wii',
    }) => ownedChange(s, e, {
      'id': uid(id),
      'platform': platform,
      'format': 'physical',
      'via': null,
      'person': ?person,
    });

    test("a person's copy counts for them and not for another person; "
        'shared counts for everyone', () {
      final kims = ops.add('Kite Harbor');
      final shared = ops.add('Moss Garden');
      ops.apply((s) => [copy(s, kims, 1, person: kim), copy(s, shared, 2)]);
      final k = ops.state.entries[kims]!;
      expect(k.owned.single.person, kim);
      expect(k.owns, isTrue);
      expect(k.personal, isTrue);
      expect((k.ownsFor(kim), k.ownsFor(dana)), (true, false));
      expect(ops.state.entries[shared]!.ownsFor(dana), isTrue);
      expect(ops.state.view(kim).ownedNotPlanned.map((e) => e.id), [
        kims,
        shared,
      ]);
      expect(ops.state.view(dana).ownedNotPlanned.map((e) => e.id), [shared]);
      // Editable: hand it to the other person, then share it (null).
      ops.apply(
        (s) => [
          ownedChange(s, kims, {'id': uid(1), 'person': dana}),
        ],
      );
      expect(ops.state.view(kim).ownedNotPlanned.map((e) => e.id), [shared]);
      ops.apply(
        (s) => [
          ownedChange(s, kims, {'id': uid(1), 'person': null}),
        ],
      );
      final now = ops.state.entries[kims]!.owned.single;
      expect((now.person, now.platform, now.format), (null, 'Wii', 'physical'));
      expect(ops.state.view(dana).ownedNotPlanned.map((e) => e.id), [
        kims,
        shared,
      ]);
    });

    test("a person's copy stands only for a source copy of their own "
        'account or the household', () {
      Map<String, Object?> steam(String? person) => {
        'owned': [
          {
            'platform': 'PC (Microsoft Windows)',
            'platformIgdb': '6',
            'format': 'digital',
            'via': 'Steam',
            'person': ?person,
          },
        ],
      };
      final e = ops.add('Lantern Road', source: 'steam', auto: steam(dana));
      ops.apply(
        (s) => [
          copy(s, e, 3, person: kim, platform: 'PC (Microsoft Windows)'),
          ownedChange(s, e, {'id': uid(3), 'format': 'digital'}),
        ],
      );
      // Kim's copy and Dana's Steam account: two copies.
      expect(ops.state.entries[e]!.ownedCopies, hasLength(2));
      final f = ops.add('Moss Garden', source: 'steam', auto: steam(kim));
      ops.apply(
        (s) => [
          copy(s, f, 4, person: kim, platform: 'PC (Microsoft Windows)'),
          ownedChange(s, f, {'id': uid(4), 'format': 'digital'}),
        ],
      );
      final one = ops.state.entries[f]!.ownedCopies.single;
      expect((one.automatic, one.person, one.store), (false, kim, 'Steam'));
    });

    test('owned.person is a person ID; a copy without one is written as '
        'before', () {
      final e = ops.add('Kite Harbor');
      expect(
        () => ops.apply((s) => [copy(s, e, 5, person: 'Kim')]),
        throwsFormatException,
      );
      final c = copy(ops.state, e, 6);
      expect((c.value['owned'] as Map).containsKey('person'), isFalse);
    });
  });

  group('Owned, unplanned', () {
    test('owned games on none of the person\'s plans, A–Z', () {
      final ops = MediaOps();
      Map<String, Object?> copy({String? person}) => {
        'owned': [
          {
            'platform': 'PC (Microsoft Windows)',
            'platformIgdb': '6',
            'format': 'digital',
            'via': 'Steam',
            'person': ?person,
          },
        ],
      };
      final plain = ops.add('Moss Garden', source: 'steam', auto: copy());
      final the = ops.add('The Amber Shore', source: 'steam', auto: copy());
      final kims = ops.add(
        'Kite Harbor',
        source: 'steam',
        auto: copy(person: kim),
      );
      final queued = ops.add('Queued Isle', source: 'steam', auto: copy());
      final planned = ops.add('Planned Pass', source: 'steam', auto: copy());
      final dropped = ops.add('Dropped Dunes', source: 'steam', auto: copy());
      final done = ops.add('Done Delta', source: 'steam', auto: copy());
      final bundle = ops.add(
        'Bundle Box',
        source: 'steam',
        auto: {...copy(), 'gameType': 'bundle'},
      );
      final notOwned = ops.add('Unowned Uplands');
      final mine = ops.add('Boxed Bay');
      ops.apply(
        (s) => [
          queueAddChange(s, kim, 'Solo', queued, kind: 'entry'),
          planChange(s, planned, person: kim),
          ownedChange(s, mine, {
            'id': uid(41),
            'platform': 'Wii',
            'format': 'physical',
            'via': null,
          }),
        ],
      );
      ops.apply((s) => startChanges(s, dropped, person: kim));
      ops.apply((s) => dropChanges(s, dropped, person: kim));
      // Dropping adds a queue row; take it out again, the game stays out.
      ops.apply((s) => [queueRemoveChange(s, kim, 'Solo', dropped)]);
      ops.apply((s) => finishChanges(s, done, person: kim, date: '2025'));
      final kimView = ops.state.view(kim).ownedNotPlanned.map((e) => e.id);
      expect(kimView, [the, mine, kims, plain]);
      expect(kimView, isNot(contains(bundle)));
      expect(kimView, isNot(contains(notOwned)));
      // Dana: Kim's account's copy isn't hers; everything else is.
      final danaView = ops.state.view(dana).ownedNotPlanned.map((e) => e.id);
      expect(danaView, isNot(contains(kims)));
      expect(danaView, containsAll([queued, planned, dropped, done]));
      // Adding it to a backlog takes it out of the view.
      ops.apply(
        (s) => [queueAddChange(s, kim, 'Together', plain, kind: 'entry')],
      );
      expect(
        ops.state.view(kim).ownedNotPlanned.map((e) => e.id),
        isNot(contains(plain)),
      );
      expect(ops.state.view(kim).counts['ownedNotPlanned'], 3);
    });
  });
}
