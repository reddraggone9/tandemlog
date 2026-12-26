import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/catalog/catalog.dart';

/// Which games of a followed IGDB franchise are the series' own and which are
/// guest appearances, on IGDB's own tags (the fixture: public catalogue data,
/// the games named here and every franchise they carry).
void main() {
  final data =
      (jsonDecode(File('test/fixtures/igdb_franchises.json').readAsStringSync())
              as Map)
          .cast<String, Object?>();
  List<Map<String, Object?>> rows(String key) => [
    for (final r in data[key]! as List) (r as Map).cast<String, Object?>(),
  ];
  final games = {
    for (final r in rows('games')) r['name']! as String: CatalogGame.parse(r)!,
  };
  final franchises = {
    for (final r in rows('franchises'))
      r['id']! as int: CatalogFranchise(r['id']! as int, r['name']! as String, {
        ...(r['games']! as List).cast<int>(),
      }),
  };
  final lists = {
    for (final r in rows('lists')) r['name']! as String: r['franchise']! as int,
  };

  const own = {
    'Megami Tensei': [
      'Persona 3',
      'Persona 4 Golden',
      'Persona 5 Royal',
      'Persona 5',
      'Persona Q: Shadow of the Labyrinth',
      'Shin Megami Tensei V',
      'Tokyo Mirage Sessions #FE', // with Fire Emblem: a joint game
    ],
    'Dragon Ball': ['Dragon Ball FighterZ', 'Dragon Ball Z: Kakarot'],
    'Metal Gear': ['Metal Gear Solid', 'Metal Gear Rising: Revengeance'],
    'LEGO': [
      'LEGO Dimensions', // 25 franchises
      'LEGO Marvel Super Heroes',
      'LEGO Batman 3: Beyond Gotham',
      'LEGO DC Super-Villains',
      'The LEGO Movie 2 Videogame',
      'LEGO City Undercover',
    ],
    'Batman': [
      'LEGO Batman 3: Beyond Gotham',
      'Batman: Arkham Knight',
      'Gotham Knights',
    ],
    'Star Wars': ['Star Wars Jedi: Survivor'],
    'Xeno': ['Xenosaga II to III: A Missing Year', 'Xenoblade Chronicles 3'],
  };
  const guests = {
    'Dragon Ball': ['Jump Force', 'Jump Ultimate Stars', 'J-Stars Victory Vs'],
    'Metal Gear': [
      'PlayStation All-Stars Battle Royale',
      'Konami Krazy Racers',
    ],
    'Batman': [
      'MultiVersus',
      'Suicide Squad: Kill the Justice League',
      'LEGO DC Super-Villains',
      'The LEGO Movie 2 Videogame',
    ],
    'Star Wars': ['SoulCalibur IV', 'Disney Infinity 3.0'],
    'The Legend of Heroes': ['Ys vs. Sora no Kiseki: Alternative Saga'],
  };
  for (final (expected, sets) in [(false, own), (true, guests)]) {
    for (final MapEntry(key: list, value: names) in sets.entries) {
      for (final name in names) {
        test('$name is ${expected ? 'a guest in' : 'one of'} $list', () {
          expect(
            catalogIsCrossover(games[name]!, lists[list]!, franchises),
            expected,
          );
        });
      }
    }
  }

  test('any of the family names makes a new game one of the series', () {
    final byName = {for (final f in franchises.values) f.name: f.id};
    final mt = byName['Megami Tensei']!;
    final smt = byName['Shin Megami Tensei']!, persona = byName['Persona']!;
    CatalogGame fresh(List<int> tags) => CatalogGame.parse({
      'id': 999999999,
      'name': 'An unnamed new game',
      'franchises': tags,
    })!;
    for (final tags in [
      [mt],
      [mt, smt],
      [mt, persona],
      [persona, smt, mt],
      // Even with a name IGDB makes for it that no other game has.
      [persona, smt, mt, 888888888],
    ]) {
      expect(catalogIsCrossover(fresh(tags), mt, franchises), isFalse);
    }
    // And from a list that follows one of the narrower names.
    for (final followed in [smt, persona]) {
      expect(
        catalogIsCrossover(fresh([mt, smt, persona]), followed, franchises),
        isFalse,
      );
    }
  });

  test('someone who has a crossover does not get it into the series', () {
    final g = games['PlayStation All-Stars Battle Royale']!;
    final m = catalogClassifyMembers(
      [g],
      now: DateTime.utc(2026, 12, 26),
      franchise: lists['Metal Gear'],
      franchises: franchises,
      own: {g.id},
    ).single;
    expect((m.kind, m.why), (CatalogMemberKind.hidden, 'crossover'));
  });
}
