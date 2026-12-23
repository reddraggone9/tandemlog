/// What every Media search compares: lower case, accents folded, so
/// "pokemon" finds Pokémon and "Pokémon" finds a title typed without it.
/// Fold both the query and the text. Punctuation counts as typed.
String searchText(String s) {
  final lower = s.toLowerCase();
  // Every title and note runs through here on each keystroke, and most have
  // no accents: a pass over the code units costs a fraction of matching the
  // expression. The ranges run from `ß`, the lowest letter that folds, to the
  // last combining accent, and over Latin Extended Additional.
  for (var i = 0; i < lower.length; i++) {
    final c = lower.codeUnitAt(i);
    if (c >= 0xdf && c <= 0x36f || c >= 0x1e00 && c <= 0x1eff) {
      return lower.replaceAllMapped(_accented, (m) => accentFold[m[0]] ?? '');
    }
  }
  return lower;
}

final _accented = RegExp('[${accentFold.keys.join()}\u0300-\u036f]');

/// Accented and barred Latin letters (lower case) and what they are typed as.
final accentFold = {
  for (final (plain, letters) in _folds)
    for (final letter in letters.split('')) letter: plain,
};

/// Latin letters of European languages, Vietnamese and common romanizations.
/// Every one lies in the two ranges [searchText] looks for.
const _folds = [
  ('a', 'àáâãäåāăąǎǻạảấầẩẫậắằẳẵặ'),
  ('ae', 'æǽ'),
  ('c', 'çćĉċč'),
  ('d', 'ďđðḍḏ'),
  ('e', 'èéêëēĕėęěẹẻẽếềểễệ'),
  ('g', 'ĝğġģǧḡ'),
  ('h', 'ĥħḥḫ'),
  ('i', 'ìíîïĩīĭįıǐỉị'),
  ('ij', 'ĳ'),
  ('j', 'ĵǰ'),
  ('k', 'ķǩḱḳ'),
  ('l', 'ĺļľŀłḷ'),
  ('m', 'ḿṁṃ'),
  ('n', 'ñńņňŋǹṅṇ'),
  ('o', 'òóôõöøōŏőơǒǿọỏốồổỗộớờởỡợ'),
  ('oe', 'œ'),
  ('p', 'ṕṗ'),
  ('r', 'ŕŗřṛ'),
  ('s', 'śŝşšșṡṣ'),
  ('ss', 'ß'),
  ('t', 'ţťŧțṭ'),
  ('th', 'þ'),
  ('u', 'ùúûüũūŭůűųưǔụủứừửữự'),
  ('v', 'ṽṿ'),
  ('w', 'ŵẁẃẅẇẉ'),
  ('y', 'ýÿŷỳỵỷỹ'),
  ('z', 'źżžẑẓẕ'),
];
