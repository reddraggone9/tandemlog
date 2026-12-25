import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/catalog/catalog.dart';

import 'support/media_catalog_fake.dart';

/// Pure catalogue rules (design/media.md "In-app catalogue"): matching,
/// DLC offers, the spin-off filter, list classification, versions folding.
/// Invented data only.
void main() {
  final world = {
    for (final j in starfallWorld()) j['id'] as int: CatalogGame.parse(j)!,
  };
  CatalogGame g(int id) => world[id]!;

  group('parse', () {
    test('reads type, companies, platforms, cover and date precision', () {
      final sf = g(101);
      expect(sf.type, CatalogGameType.main);
      expect(sf.released!.text, '2001-03-14');
      expect(sf.developers, ['Brightmoth Works']);
      expect(sf.publishers, ['Paper Kite Publishing']);
      expect(sf.platforms.single.short, 'LS');
      expect(sf.coverImageId, 'cosf101');
      expect(sf.franchises, [9101]);
      // A year-only release date stays a year (IGDB stores 31 December).
      expect(g(106).released!.text, '2027');
      expect(g(151).isVersion, isTrue);
      expect(g(151).versionOf, 101);
      expect(g(152).versionOf, 101);
    });

    test('ignores malformed rows and unsafe image ids', () {
      expect(CatalogGame.parse({'name': 'No id'}), isNull);
      expect(CatalogGame.parse({'id': 1, 'name': ' '}), isNull);
      final odd = CatalogGame.parse({
        'id': 5,
        'name': 'Odd',
        'cover': {'image_id': '../../etc/passwd'},
        'platforms': 'nope',
        'game_type': {'id': 8},
      })!;
      expect(odd.coverImageId, isNull);
      expect(odd.platforms, isEmpty);
      expect(odd.type, CatalogGameType.remake);
    });

    test('earliest release wins; a full date beats its own year', () {
      final j = game(
        900,
        'Dated',
        releaseDates: [
          {'id': 1, 'date': 1, 'date_format': 2, 'y': 2010},
          {
            'id': 2,
            'date': DateTime.utc(2010, 4, 2).millisecondsSinceEpoch ~/ 1000,
            'date_format': 0,
          },
          {
            'id': 3,
            'date': DateTime.utc(2012, 1, 1).millisecondsSinceEpoch ~/ 1000,
            'date_format': 0,
          },
        ],
      );
      expect(CatalogGame.parse(j)!.released!.text, '2010-04-02');
    });
  });

  group('match', () {
    test('a single exact main game links; roman numerals and accents fold', () {
      expect(catalogMatch('Starfall II', world.values.toList()).game!.id, 102);
      expect(catalogMatch('starfall 2', world.values.toList()).game!.id, 102);
      expect(catalogNorm('Pokémon & Friends™'), 'pokemon and friends');
      expect(catalogNorm('The Starfall'), 'starfall');
    });

    test('ports and editions with the same name fold into the original', () {
      // "Starfall" matches the 2001 game and its 2019 edition: one link.
      final m = catalogMatch('Starfall', world.values.toList());
      expect(m.game!.id, 101);
    });

    test('the year picks between same-name games', () {
      final all = world.values.toList();
      expect(catalogMatch('Moonwell', all, year: 2021).game!.id, 302);
      expect(catalogMatch('Moonwell', all, year: 1999).game!.id, 301);
    });

    test('a clear popularity winner links; a close call asks', () {
      final all = world.values.toList();
      expect(catalogMatch('Tidebound', all).game!.id, 305);
      final echo = catalogMatch('Echo Garden', all);
      expect(echo.isConfident, isFalse);
      expect(echo.candidates.map((c) => c.id), containsAll([303, 304]));
    });

    test('no same-name game is no match', () {
      expect(
        catalogMatch('Nothing Like It', world.values.toList()).isConfident,
        isFalse,
      );
      expect(
        catalogMatch('Nothing Like It', world.values.toList()).isAmbiguous,
        isFalse,
      );
    });
  });

  group('add-ons', () {
    test('DLC is offered with 10+ ratings or released within a year', () {
      expect(catalogOffersAddon(g(201), catalogNow), isTrue); // 15 ratings
      expect(catalogOffersAddon(g(203), catalogNow), isFalse); // 2, old
      expect(catalogOffersAddon(g(204), catalogNow), isTrue); // new
      expect(catalogOffersAddon(g(202), catalogNow), isFalse); // pack
      expect(
        catalogOffersAddon(g(211), catalogNow),
        isFalse,
      ); // expansion: a row
    });

    test('unreleased DLC is offered once it is out', () {
      final future = CatalogGame.parse(
        game(
          950,
          'Starfall II: Soon',
          type: 1,
          released: DateTime.utc(2027, 2, 1).millisecondsSinceEpoch ~/ 1000,
        ),
      )!;
      expect(catalogOffersAddon(future, catalogNow), isFalse);
      expect(catalogOffersAddon(future, DateTime.utc(2027, 3, 1)), isTrue);
    });
  });

  group('spin-off filter', () {
    test('older than two years with under 20 ratings is hidden', () {
      bool hidden(String date, int ratings, {bool mine = false}) {
        final p = date.split('-').map(int.parse).toList();
        return catalogHiddenBySpinoffRule(
          released: CatalogDate(
            p[0],
            p.length > 1 ? p[1] : null,
            p.length > 2 ? p[2] : null,
          ),
          ratingCount: ratings,
          addedByPerson: mine,
          now: catalogNow,
        );
      }

      expect(hidden('2009-09-09', 5), isTrue);
      expect(hidden('2009-09-09', 20), isFalse);
      expect(hidden('2025-06-01', 0), isFalse); // recent
      expect(hidden('2009-09-09', 5, mine: true), isFalse);
      // A year-only date counts from its last day.
      expect(hidden('2024', 0), isFalse);
      expect(hidden('2023', 0), isTrue);
    });
  });

  group('list classification', () {
    test('rows, hidden, versions, add-ons and dropped', () {
      final members = catalogClassifyMembers(
        world.values.where((x) => x.id < 300),
        now: catalogNow,
        viaCollection: {
          for (final x in world.values)
            if (x.collections.contains(9001)) x.id,
        },
        checkCrossovers: true,
      );
      Map<int, CatalogMemberKind> kinds = {
        for (final m in members) m.game.id: m.kind,
      };
      expect(kinds[101], CatalogMemberKind.row);
      expect(kinds[102], CatalogMemberKind.row);
      expect(kinds[181], CatalogMemberKind.row); // remake: own row
      expect(kinds[211], CatalogMemberKind.row); // expansion: own row
      expect(kinds[106], CatalogMemberKind.row); // unreleased
      expect(kinds[151], CatalogMemberKind.version); // remaster folds
      expect(kinds[152], CatalogMemberKind.version); // edition folds
      expect(kinds[201], CatalogMemberKind.addon);
      expect(kinds[203], CatalogMemberKind.addon);
      expect(kinds[103], CatalogMemberKind.hidden); // old, few ratings
      expect(kinds[109], CatalogMemberKind.hidden);
      expect(kinds[104], CatalogMemberKind.row); // phone only, still there
      expect(kinds[110], CatalogMemberKind.hidden); // crossover
      expect(kinds[105], CatalogMemberKind.dropped); // bundle
      expect(kinds[107], CatalogMemberKind.dropped); // mod
      expect(kinds[108], CatalogMemberKind.dropped); // cancelled
      expect(kinds[202], CatalogMemberKind.dropped); // pack
      final remake = members.firstWhere((m) => m.game.id == 181);
      expect(remake.parent, 101);
      expect(members.firstWhere((m) => m.game.id == 211).parent, 102);
      // Release order, unknown dates last.
      final rows = [
        for (final m in members)
          if (m.kind == CatalogMemberKind.row) m.game.id,
      ];
      expect(rows, [101, 102, 211, 104, 181, 106]);
    });

    test('never hides or folds what the person added', () {
      final members = catalogClassifyMembers(
        world.values.where((x) => x.id < 300),
        now: catalogNow,
        own: {109, 151, 105},
      );
      final kinds = {for (final m in members) m.game.id: m.kind};
      expect(kinds[109], CatalogMemberKind.row);
      expect(kinds[151], CatalogMemberKind.row);
      // A bundle stays out even when someone has an entry for it: the app
      // never shows that type in a list, so a row for it would be written
      // again on every pass (rc.6).
      expect(kinds[105], CatalogMemberKind.dropped);
      expect(kinds[103], CatalogMemberKind.hidden);
    });
  });

  group('phone games', () {
    final pond = {
      for (final j in lanternpondWorld()) j['id'] as int: CatalogGame.parse(j)!,
    };
    Map<int, CatalogMember> classify({
      Set<int> own = const {},
      Set<int>? linked,
      DateTime? now,
      List<Map<String, Object?>> more = const [],
    }) => {
      for (final m in catalogClassifyMembers(
        [...pond.values, for (final j in more) CatalogGame.parse(j)!],
        now: now ?? catalogNow,
        own: own,
        linked: linked,
      ))
        m.game.id: m,
    };

    test('one that still runs is a row by the same rules as any game', () {
      final m = classify();
      expect(m[404]!.kind, CatalogMemberKind.row);
      expect(m[405]!.kind, CatalogMemberKind.hidden);
      expect(m[405]!.why, 'few ratings');
      expect(m[410]!.kind, CatalogMemberKind.row); // not a phone game
    });

    test('one that is gone stays out, by every sign IGDB gives', () {
      final m = classify();
      for (final id in [402, 406, 407, 408, 409]) {
        expect(m[id]!.kind, CatalogMemberKind.hidden, reason: '$id');
        expect(m[id]!.why, catalogGone, reason: '$id');
      }
    });

    test('an announced end counts from its day', () {
      expect(pond[406]!.closed!.text, '2026-08-14');
      final before = classify(now: DateTime.utc(2026, 8, 13));
      expect(before[406]!.kind, CatalogMemberKind.row);
      final after = classify(now: DateTime.utc(2026, 8, 16));
      expect(after[406]!.why, catalogGone);
    });

    test('closed only when every platform ended and none came back', () {
      final day = catalogNow.millisecondsSinceEpoch ~/ 1000 - 1000 * 86400;
      CatalogDate? closed(List<(int, int, int)> records) => CatalogGame.parse(
        game(
          1,
          'Pond',
          platforms: [
            {'id': 34, 'name': 'Android'},
            {'id': 39, 'name': 'iOS'},
          ],
          releaseDates: [
            for (final (p, d, s) in records) release(p, day + d * 86400, s),
          ],
        ),
      )!.closed;
      expect(
        closed([(34, 0, 6), (34, 9, 4), (39, 0, 6), (39, 9, 5)]),
        isNotNull,
      );
      expect(closed([(34, 0, 6), (34, 9, 4), (39, 0, 6)]), isNull);
      expect(closed([(34, 0, 6), (34, 9, 4)]), isNull); // iOS: not known
      expect(closed([(34, 0, 4), (34, 9, 6), (39, 0, 4)]), isNull); // back
      expect(closed([(34, 0, 6), (34, 0, 4), (39, 0, 4)]), isNull);
    });

    test('an end in one region leaves the others open', () {
      final day = catalogNow.millisecondsSinceEpoch ~/ 1000 - 1000 * 86400;
      CatalogDate? closed(List<(int, int, int)> records) => CatalogGame.parse(
        game(
          1,
          'Pond',
          platforms: [
            {'id': 34, 'name': 'Android'},
          ],
          releaseDates: [
            for (final (region, d, s) in records)
              release(34, day + d * 86400, s, region: region),
          ],
        ),
      )!.closed;
      expect(closed([(5, 0, 6), (8, 5, 6), (5, 9, 4)]), isNull);
      expect(closed([(5, 0, 6), (8, 5, 6), (5, 9, 4), (8, 12, 4)]), isNotNull);
      expect(closed([(5, 0, 3), (1, 2, 3), (8, 9, 5)]), isNotNull);
      expect(closed([(5, 0, 6), (5, 9, 4)]), isNotNull);
    });

    test('the edition that still runs takes the place of a gone game', () {
      final m = classify();
      // Few ratings of its own: judged by the game it is what is left of.
      expect(m[403]!.kind, CatalogMemberKind.row);
      expect(m[403]!.standsFor, 402);
    });

    test('one edition stands, the others fold into it', () {
      final ports = [
        game(
          411,
          'Pocket Port',
          type: 11,
          status: 8,
          parent: 402,
          released: 1600000000,
          platforms: [
            {'id': 34, 'name': 'Android'},
          ],
        ),
        game(
          412,
          'Pocket Console',
          type: 11,
          parent: 402,
          released: 1750000000,
        ),
        game(
          413,
          'Pocket Console Port',
          type: 11,
          parent: 412,
          released: 1760000000,
        ),
      ];
      var m = classify(more: ports);
      expect(m[403]!.kind, CatalogMemberKind.row); // the oldest that runs
      expect(m[412]!.parent, 403);
      expect(m[411]!.kind, CatalogMemberKind.version); // gone itself
      expect(m[411]!.parent, 403);
      expect(m[413]!.parent, 412);
      // The one a person has comes first.
      m = classify(more: ports, own: {402, 412}, linked: {412});
      expect(m[412]!.kind, CatalogMemberKind.row);
      expect(m[403]!.kind, CatalogMemberKind.version);
      expect(m[403]!.parent, 412);
      expect(m[402]!.why, catalogGone);
    });

    test('only an edition that would be a row itself stands', () {
      const android = [
        {'id': 34, 'name': 'Android'},
      ];
      final worse = [
        // Older than 403, but: a fork, part of another game, shut down.
        game(
          421,
          'Pond Fork',
          type: 12,
          parent: 402,
          versionParent: 402,
          released: 1500000000,
          platforms: android,
        ),
        game(
          422,
          'Pond Corner',
          parent: 401,
          versionParent: 402,
          released: 1500000001,
          platforms: android,
        ),
        game(
          423,
          'Pond Console',
          type: 11,
          status: 5,
          parent: 402,
          released: 1500000002,
        ),
      ];
      expect(classify(more: worse)[403]!.standsFor, 402);
      // With none left the game is out, and so are they.
      pond.remove(403);
      addTearDown(
        () => pond[403] = CatalogGame.parse(
          lanternpondWorld().firstWhere((g) => g['id'] == 403),
        )!,
      );
      final m = classify(more: worse);
      for (final id in [402, 421, 422, 423]) {
        expect(m[id]!.kind, isNot(CatalogMemberKind.row), reason: '$id');
        expect(m[id]!.why, isNot('few ratings'), reason: '$id');
      }
    });

    test('a gone game somebody has stays, and its edition folds into it', () {
      final m = classify(own: {402, 406}, linked: {402, 406});
      expect(m[402]!.kind, CatalogMemberKind.row);
      expect(m[406]!.kind, CatalogMemberKind.row);
      expect(m[403]!.kind, CatalogMemberKind.version);
      expect(m[403]!.parent, 402);
    });

    test('the ratings the filter reads are the gone original\'s', () {
      Object? ratings(int id) => CatalogFacts.build(
        pond[id]!,
        pond,
        now: catalogNow,
      ).toAuto()['igdbRatings'];
      expect(ratings(403), 52);
      expect(ratings(405), 2);
    });
  });

  group('facts', () {
    test(
      'versions fold, add-ons follow the DLC rule, remake knows its original',
      () {
        final f = CatalogFacts.build(g(102), world, now: catalogNow).toAuto();
        expect(f['ids'], {'igdb': '102'});
        expect(f['released'], '2004-11-20');
        expect(f['gameType'], 'main');
        expect(f['igdbRatings'], 90);
        expect(f['cover'], {'provider': 'igdb', 'id': 'cosf102'});
        expect(
          [for (final a in f['addons'] as List) (a as Map)['id']],
          ['201', '204'],
        );
        final sf = CatalogFacts.build(g(101), world, now: catalogNow).toAuto();
        expect(
          [for (final v in sf['versions'] as List) (v as Map)['id']],
          ['151', '152'],
        );
        expect(
          (sf['versions'] as List)[1],
          containsPair('label', 'Pocket Edition'),
        );
        final remake = CatalogFacts.build(
          g(181),
          world,
          now: catalogNow,
        ).toAuto();
        expect(remake['remakeOf'], {'provider': 'igdb', 'id': '101'});
        expect(remake['gameType'], 'remake');
      },
    );

    test(
      'the diff writes only real changes and leaves other sources alone',
      () {
        final next = CatalogFacts.build(
          g(101),
          world,
          now: catalogNow,
        ).toAuto();
        final current = {
          ...next,
          'ids': {'igdb': '101', 'hltb': '55'},
          'hltbMainMinutes': 600,
        };
        expect(catalogAutoDiff(current, next).isEmpty, isTrue);
        final stale = {
          ...current,
          'released': '2000',
          'remakeOf': {'provider': 'igdb', 'id': '1'},
        };
        final d = catalogAutoDiff(stale, next);
        expect(d.set.keys, ['released']);
        expect(d.remove, {'remakeOf'});
      },
    );
  });

  test('Add links a picked version to its original', () {
    expect(catalogLinkFor(g(151)).igdbId, 101);
    expect(catalogLinkFor(g(151)).version, 151);
    expect(catalogLinkFor(g(181)).igdbId, 181);
    expect(catalogLinkFor(g(181)).version, isNull);
  });
}
