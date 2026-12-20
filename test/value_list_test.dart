import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/domain/value_list.dart';
import 'package:tandemlog/media/member_titles.dart';

void main() {
  group('joinValues (request 2026-12-19: " · ", not commas)', () {
    test('a value holding a comma stays readable as one value', () {
      expect(
        joinValues(['Lampwick Co., Ltd.', 'Brightmoth Works']),
        'Lampwick Co., Ltd. · Brightmoth Works',
      );
    });
    test('trims, drops blanks, limits, one line', () {
      expect(
        joinValues([' PC ', '', 'PS4', 'Switch', 'Xbox'], limit: 3),
        'PC · PS4 · Switch +1',
        reason: 'a cut list says how many it leaves out (rc.11)',
      );
      expect(
        joinValues(['PC', 'PS4', 'Switch'], limit: 3),
        'PC · PS4 · Switch',
      );
      expect(joinValues(const []), '');
      expect(joinValues(['Puzzle']), 'Puzzle');
      expect(joinValues(['A', 'B']).contains('\n'), isFalse);
    });
  });

  test(
    'memberRowTitles: a trademark sign does not stop shortening (rc.11)',
    () {
      expect(
        memberRowTitles('Batman', [
          'Batman™: Arkham Origins Blackgate - Deluxe Edition',
          'Batman: Arkham Knight',
          'Batman® - Return to Arkham',
          'Batmanaster: Not It',
        ]),
        [
          'Arkham Origins Blackgate - Deluxe Edition',
          'Arkham Knight',
          'Return to Arkham',
          'Batmanaster: Not It',
        ],
      );
      expect(memberRowTitles('Batman™', ['Batman: Arkham City']), [
        'Arkham City',
      ]);
    },
  );

  group('memberRowTitles (requests 2026-12-19, N7 and row by row)', () {
    const list = 'Is It Fine to Chase Comets from a Lighthouse?';
    test('a subtitle after the name is shown alone, ignoring case; the '
        'title that is only the name and a title without a separator are '
        'kept whole', () {
      final titles = [
        'Is it Fine to Chase Comets from a Lighthouse?',
        'Is it Fine to Chase Comets from a Lighthouse?: Season 2',
        'Is it Fine to Chase Comets from a Lighthouse?: Season 3',
        'Is It Fine to Chase Comets from a Lighthouse?: Tide of the Harbor',
        'Is It Fine to Chase Comets from a Lighthouse? On the Side: '
            'Lantern Watch',
      ];
      expect(memberRowTitles(list, titles), [
        'Is it Fine to Chase Comets from a Lighthouse?',
        'Season 2',
        'Season 3',
        'Tide of the Harbor',
        'Is It Fine to Chase Comets from a Lighthouse? On the Side: '
            'Lantern Watch',
      ]);
    });
    test('row by row: a list mixes subtitles and full titles', () {
      expect(
        memberRowTitles('The Legend of Zelda', [
          'The Legend of Zelda',
          'The Legend of Zelda: Ocarina of Time',
          'Zelda II: The Adventure of Link',
          'Hyrule Warriors',
        ]),
        [
          'The Legend of Zelda',
          'Ocarina of Time',
          'Zelda II: The Adventure of Link',
          'Hyrule Warriors',
        ],
      );
    });
    test('no bare numbers or fragments (the 12-19 review cases)', () {
      final cases = {
        'Bayonetta': ['Bayonetta 2', 'Bayonetta 3'],
        'Sonic': ['Sonic the Hedgehog', 'Sonic the Hedgehog 2'],
        'Super Smash Bros.': ['Super Smash Bros. for Wii U'],
        'Mega Man': ['Mega Man & Bass', 'Mega Man X'],
        'Kingdom Hearts': ['Kingdom Hearts III: Re Mind'],
        'Spider': ['Spider-Man: Miles Morales'],
        'Kingdom': ['Kingdom Hearts Re:Chain of Memories'],
        'Mana': ['Manaketes', 'Mana Khemia'],
        // A possessive is not a subtitle: "Yoshi's Story" stays whole.
        'Yoshi': ["Yoshi's Story", "Yoshi’s New Island"],
      };
      for (final MapEntry(key: list, value: titles) in cases.entries) {
        expect(memberRowTitles(list, titles), titles, reason: list);
      }
    });
    test('separators: a colon, or a spaced hyphen, en dash or em dash', () {
      expect(
        memberRowTitles('Final Fantasy', [
          'Final Fantasy VII',
          'Final Fantasy - Crystal Chronicles',
          'final fantasy: Tactics',
          'Final Fantasy — Dissidia',
          'Final Fantasy – Type-0',
          'Final Fantasy—Unspaced',
        ]),
        [
          'Final Fantasy VII',
          'Crystal Chronicles',
          'Tactics',
          'Dissidia',
          'Type-0',
          'Final Fantasy—Unspaced',
        ],
      );
    });
    test('never an empty row; one member is decided the same way', () {
      expect(memberRowTitles('Halo', ['Halo', 'halo ']), ['Halo', 'halo ']);
      expect(memberRowTitles('Halo', ['Halo: ', 'Halo 2']), [
        'Halo: ',
        'Halo 2',
      ]);
      expect(memberRowTitles('Halo', ['Halo: Reach']), ['Reach']);
      expect(memberRowTitles('', ['A', 'B']), ['A', 'B']);
    });
  });
}
