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
/// [valueSeparator]. Empty when nothing is left. When [limit] leaves values
/// out it says how many (`PC · PS4 · Switch +2`: ux-principles 17, rc.10
/// review: the entry header looked like the whole list and left out a
/// platform the owner owns it on).
String joinValues(Iterable<String> values, {int? limit}) {
  final all = [
    for (final v in values)
      if (v.trim().isNotEmpty) v.trim(),
  ];
  if (limit == null || all.length <= limit) return all.join(valueSeparator);
  return '${all.take(limit).join(valueSeparator)} +${all.length - limit}';
}
