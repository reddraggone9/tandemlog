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
        'PC · PS4 · Switch',
      );
      expect(joinValues(const []), '');
      expect(joinValues(['Puzzle']), 'Puzzle');
      expect(joinValues(['A', 'B']).contains('\n'), isFalse);
    });
  });

  group('memberRowTitles (request 2026-12-19, N7)', () {
    const list = 'Is It Fine to Chase Comets from a Lighthouse?';
    test("a series list: prefix dropped ignoring case, leftover trimmed, the "
        'title that is only the name kept whole', () {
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
        'On the Side: Lantern Watch',
      ]);
    });
    test('unchanged unless every row starts with the name', () {
      final titles = ['Persona 3', 'Persona 4', 'Catherine'];
      expect(memberRowTitles('Persona', titles), titles);
    });
    test('only at a word end', () {
      final titles = ['Manaketes', 'Mana Khemia'];
      expect(memberRowTitles('Mana', titles), titles);
      // A possessive continues the word: "Yoshi's Story" is not "'s Story".
      final yoshi = ["Yoshi's Story", "Yoshi’s New Island"];
      expect(memberRowTitles('Yoshi', yoshi), yoshi);
    });
    test('separators a series name leaves', () {
      expect(
        memberRowTitles('Final Fantasy', [
          'Final Fantasy VII',
          'Final Fantasy - Crystal Chronicles',
          'final fantasy: Tactics',
          'Final Fantasy — Dissidia',
        ]),
        ['VII', 'Crystal Chronicles', 'Tactics', 'Dissidia'],
      );
    });
    test('never an empty row; a single member is left alone', () {
      expect(memberRowTitles('Halo', ['Halo', 'halo ']), ['Halo', 'halo ']);
      expect(memberRowTitles('Halo', ['Halo 2']), ['Halo 2']);
      expect(memberRowTitles('', ['A', 'B']), ['A', 'B']);
    });
  });
}
