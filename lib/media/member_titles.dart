import 'catalog/catalog_rules.dart' show catalogNorm, catalogSameTitle;
import 'media_state.dart';
import 'search_text.dart';

/// Member rows of a list without the list's own name in front, where what
/// follows is a real subtitle (requests 2026-12-19: "That sounds like a good
/// change", then "I don't think I like that" about rows cut to "2", "the
/// Hedgehog" or "for Wii U").
///
/// Decided row by row: a title is shortened only when it starts with the
/// list's name (ignoring case: "Is It Fine…" vs "Is it Fine…") followed by a
/// subtitle separator, a colon or a dash with spaces around it ("-", "–",
/// "—"). The row then shows what follows the separator: "The Legend of
/// Zelda: Ocarina of Time" in list "The Legend of Zelda" reads "Ocarina of
/// Time". Every other title stays whole ("Bayonetta 2", "Sonic the Hedgehog
/// 2", "Super Smash Bros. for Wii U", "Yoshi's Story"), so a list can mix
/// subtitles and full titles, and a full title still says which series it
/// belongs to. A title with nothing after the separator keeps its full
/// title, so no row is ever blank. The entry page keeps the full title.
///
/// Returns a row title per input title, in order (unchanged where nothing
/// is dropped).
List<String> memberRowTitles(String listName, List<String> titles) {
  final name = listName.trim().replaceAll(_marks, '');
  if (name.isEmpty) return titles;
  final lower = name.toLowerCase();
  String shorten(String title) {
    final t = title.trim();
    final end = _prefixEnd(t, lower);
    if (end == null) return title;
    final match = _subtitle.firstMatch(t.substring(end));
    final rest = match?.group(1)?.trim() ?? '';
    return rest.isEmpty ? title : rest;
  }

  return [for (final t in titles) shorten(t)];
}

/// Whether two add-on titles of the game [title] name the same one, with or
/// without the game's name in front: as Search compares them, or as the
/// catalogue does (punctuation and a leading "The" don't count).
bool mediaSameAddonTitle(String game, String a, String b) {
  Set<String> keys(String t) => {
    searchText(t).trim(),
    searchText(memberRowTitles(game, [t]).single).trim(),
  };
  final x = keys(a), y = keys(b);
  // A title without Latin letters has no catalogue form to compare.
  return x.any(
    (p) => y.any(
      (q) => p == q || catalogNorm(p).isNotEmpty && catalogSameTitle(p, q),
    ),
  );
}

/// Trademark signs a title carries and a list name usually doesn't
/// ("Batman™: Arkham Origins" in list "Batman"; rc.10 review: the ™ kept
/// that row whole while its siblings were shortened).
final _marks = RegExp('[™®©]');

/// Where [lower] (a lower-case name without trademark signs) ends at the
/// start of [title], skipping trademark signs in the title and any right
/// after the name; null when the title doesn't start with it.
int? _prefixEnd(String title, String lower) {
  var i = 0;
  void skipMarks() {
    while (i < title.length && _marks.hasMatch(title[i])) {
      i++;
    }
  }

  for (var j = 0; j < lower.length; j++) {
    skipMarks();
    // A character whose lower case changes length never matches: the row
    // keeps its full title, as for any other mismatch.
    if (i >= title.length || title[i].toLowerCase() != lower[j]) return null;
    i++;
  }
  skipMarks();
  return i;
}

/// What follows the list's name when the rest is a subtitle: a colon (any
/// spaces before it, at least one after), or a hyphen, en dash or em dash
/// with spaces on both sides. "Spider-Man" style joins and "Re:Mind" don't
/// count.
final _subtitle = RegExp(r'^(?:\s*:\s+|\s+[-–—]\s+)(.*)$', dotAll: true);

/// Line 2 of a run row: `2 of 17 · next: Title`. Inside a show or season
/// ([show], [MediaState.runShow]) how far they are in it comes first, and the
/// list's own count says what it counts (request 2026-12-24): `24 of 59 in
/// Kelp Street · 0 of 2 titles`. Its title leaves out the [list]'s name as the
/// list's rows do; one that is that name is just `24 of 59 episodes`.
String mediaRunLine(
  ({int done, int total, MediaEntry? next}) p, {
  ({MediaEntry entry, int watched, int total})? show,
  String list = '',
}) => show != null
    ? '${show.watched} of ${show.total} '
          '${show.entry.title.trim().toLowerCase() == list.trim().toLowerCase() ? 'episodes' : 'in ${memberRowTitles(list, [show.entry.title]).single}'}'
          ' · ${p.done} of ${p.total} titles'
    : [
        '${p.done} of ${p.total}',
        if (p.next != null) 'next: ${p.next!.title}',
      ].join(' · ');
