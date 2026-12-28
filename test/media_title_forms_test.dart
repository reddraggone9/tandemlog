import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/catalog/catalog.dart';
import 'package:tandemlog/media/list_groups.dart';
import 'package:tandemlog/media/media_changes.dart';

import 'media_list_groups_test.dart' show Shelf;
import 'support/media_catalog_fake.dart';

// The forms a title comes in, on invented ones: numerals, possessives and the
// ways to number a part.
void main() {
  group(
    'a title matched with others in one go links to the game of its name:',
    () {
      for (final (names, links) in [
        (['Boltman X', 'Boltman 10'], ['Boltman X', 'Boltman 10']),
        (['Boltman 10'], ['Boltman 10']),
      ]) {
        test('$names', () async {
          final http = FakeCatalogHttp([
            game(1, 'Boltman X', released: 757382400, ratings: 400),
            game(2, 'Boltman 10', released: 1267401600, ratings: 90),
          ]);
          final found = await fakeService(
            http,
            FakeTime(catalogNow),
          ).matchMany([for (final n in names) (title: n, year: null)]);
          expect([for (final m in found.values) m.game?.name], links);
        });
      }

      test('a match by numeral alone gives way to a main game of the name', () {
        CatalogGame g(int id, String name, int ratings) =>
            CatalogGame(id: id, name: name, ratingCount: ratings);
        final both = [g(1, 'Boltman X', 400), g(2, 'Boltman 10', 90)];
        expect(catalogMatch('Boltman 10', both).game?.id, 2);
        expect(catalogMatch('Boltman X', both).game?.id, 1);
        expect(catalogMatch('Boltman 10', [both.first]).game?.id, 1);
      });

      test('a known year says more than the numeral', () {
        final seven = [
          CatalogGame(
            id: 1,
            name: 'Boltman VII',
            ratingCount: 1500,
            released: const CatalogDate(1997),
          ),
          CatalogGame(
            id: 2,
            name: 'Boltman 7',
            ratingCount: 1,
            released: const CatalogDate(2005),
          ),
        ];
        expect(catalogMatch('Boltman 7', seven, year: 1997).game?.id, 1);
        expect(catalogMatch('Boltman 7', seven, year: 2005).game?.id, 2);
        expect(
          catalogMatch('Boltman 7', seven).game?.id,
          1,
          reason: 'hardly anybody knows the other',
        );
      });

      test('titles in another script are the same only when they are', () {
        expect(catalogSameTitle('ペルソナ', 'ゼルダ'), isFalse);
        expect(catalogSameTitle('ペルソナ', 'ペルソナ'), isTrue);
        expect(catalogSameTitle('ペルソナ', 'Boltman'), isFalse);
      });
    },
  );

  test('a title with the followed name in the possessive is its own', () {
    final franchises = {
      1: const CatalogFranchise(1, 'Kelpo', {1, 2, 11, 12, 13, 14}),
      2: const CatalogFranchise(2, 'Marno', {1, 2, 21, 22, 23, 24}),
      3: const CatalogFranchise(3, 'Yosho', {1, 2, 31, 32, 33, 34}),
    };
    bool crossover(String name) => catalogIsCrossover(
      CatalogGame(id: 1, name: name, franchises: const [1, 2, 3]),
      1,
      franchises,
    );
    for (final own in ['Kelpo Woods', "Kelpo's Woods", 'Kelpo’s Woods']) {
      expect(crossover(own), isFalse, reason: own);
    }
    for (final guest in ['Party Woods', "Kelpora's Woods"]) {
      expect(crossover(guest), isTrue, reason: guest);
    }
  });

  group('neighbours of one series group,', () {
    List<String> groups(String list, List<String> titles) {
      final s = Shelf();
      s.ops.apply(
        (_) => [
          listChange(s.list, values: {'name': list}),
        ],
      );
      titles.forEach(s.add);
      final l = s.ops.state.list(s.list)!;
      return [
        for (final g in mediaListGroups(s.ops.state, l, [
          for (final m in l.members) m.entry,
        ]))
          '${g.title} ${g.end - g.start}',
      ];
    }

    for (final titles in [
      ['Kiln', 'Kiln Part II', 'Kiln Part III'],
      ['Kiln', 'Kiln Vol. 2', 'Kiln Vol. 3'],
      ['Kiln', 'Kiln, Part 2', 'Kiln, Part 3'],
      ['Kiln', 'Kiln 2 - Ember', 'Kiln 3 – Ash'],
      ['Kiln', 'Kiln Chapter 2', 'Kiln: Chapter 3'],
      ['Kilñ', 'Kiln 2', 'Kiln 3'],
    ]) {
      test(titles.join(', '), () {
        expect(groups('Shelf', [...titles, 'Paper Orchard']), [
          '${titles.first} 3',
        ]);
      });
    }

    test('a part of nothing in particular doesn\'t', () {
      expect(
        groups('Shelf', [
          'Episode 1 - Dawn',
          'Episode 2 - Noon',
          'Episode 3',
          'Paper Orchard',
        ]),
        isEmpty,
      );
    });

    test('unless the list has that name', () {
      const titles = ['Kiln', 'Kiln 2', 'Kiln 3', 'Paper Orchard'];
      expect(groups('Kiln', titles), isEmpty);
      expect(groups('Kiln: the lot', titles), isEmpty);
      expect(groups('Kilnhouse favourites', titles), ['Kiln 3']);
    });
  });
}
