/// What every Media search compares: lower case, accents folded, so
/// "pokemon" finds Pokémon and "Pokémon" finds a title typed without it.
/// Fold both the query and the text. Punctuation counts as typed.
String searchText(String s) {
  final lower = s.toLowerCase();
  // Every title and note runs through here on each keystroke, and most have
  // no accents: a pass over the code units, from `ß`, the lowest letter that
  // folds, to the last combining accent, costs a fraction of matching the
  // expression.
  for (var i = 0; i < lower.length; i++) {
    final c = lower.codeUnitAt(i);
    if (c >= 0xdf && c <= 0x36f) {
      return lower.replaceAllMapped(_accented, (m) => accentFold[m[0]] ?? '');
    }
  }
  return lower;
}

final _accented = RegExp('[${accentFold.keys.join()}\u0300-\u036f]');

/// Accented Latin letters (lower case) and what they are typed as.
const accentFold = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ā': 'a',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ē': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ī': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ō': 'o',
  'ø': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ū': 'u',
  'ý': 'y',
  'ÿ': 'y',
  'ß': 'ss',
  'æ': 'ae',
  'œ': 'oe',
};
