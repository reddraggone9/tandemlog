import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/search_text.dart';

void main() {
  test('case and accents fold, precomposed or combining', () {
    expect(searchText('Pokémon'), 'pokemon');
    expect(searchText('POKÉMON'), 'pokemon');
    expect(searchText('Poke\u0301mon'), 'pokemon');
    expect(searchText('Ærøskøbing Straße'), 'aeroskobing strasse');
  });

  test('letters with a bar, caron, comma or hook fold too', () {
    expect(searchText('Łódź Škoda Đorđe'), 'lodz skoda dorde');
    expect(searchText('Țară Şehir ışık İzmir'), 'tara sehir isik izmir');
    expect(searchText('Þór Guðrún Ħal'), 'thor gudrun hal');
    expect(searchText('Phở Việt Nguyễn'), 'pho viet nguyen');
  });

  test('every folded letter gives plain letters, in both cases', () {
    for (final MapEntry(key: letter, value: plain) in accentFold.entries) {
      expect(plain, matches(RegExp(r'^[a-z]+$')), reason: letter);
      expect(searchText('x$letter'), 'x$plain');
      expect(searchText('x${letter.toUpperCase()}'), 'x$plain'.toLowerCase());
    }
  });

  test('everything else stays as typed', () {
    expect(searchText('The Orbit: Part 2 & more'), 'the orbit: part 2 & more');
    expect(searchText('ゼルダの伝説'), 'ゼルダの伝説');
    expect(searchText('10 ÷ 2 — “quoted” ™'), '10 ÷ 2 — “quoted” ™');
    expect(searchText(''), '');
  });
}
