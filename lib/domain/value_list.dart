/// How every field that holds several values is shown: developers,
/// publishers, genres, platforms, slots, store links, aliases, tags.
///
/// The values stay on one line, joined with " · " (request 2026-12-19: join
/// with " · " rather than commas, and not one value per line: "The details
/// page is already tall"; "can we apply it in other places that use the
/// same pattern?"). A comma can't be the separator because a value may hold
/// one: "Lampwick Co., Ltd., Brightmoth Works" reads as three companies.
///
/// Prose that names people or things in a sentence ("Together with Dana and
/// Sam", "Milk, Eggs and 2 more") is a sentence, not a field, and keeps its
/// commas.
const valueSeparator = ' · ';

/// [values] trimmed, blanks dropped, at most [limit] of them, joined with
/// [valueSeparator]. Empty when nothing is left.
String joinValues(Iterable<String> values, {int? limit}) {
  final shown = values.map((v) => v.trim()).where((v) => v.isNotEmpty);
  return (limit == null ? shown : shown.take(limit)).join(valueSeparator);
}
