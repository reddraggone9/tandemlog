/// Member rows of a list without the list's own name in front (request
/// 2026-12-19, "That sounds like a good change": a series list cut all of
/// its rows to the same words).
///
/// Only when every title starts with the list's name: matched ignoring case
/// ("Is It Fine…" vs "Is it Fine…") and only at a word's end, so list
/// "Mana" leaves "Manaketes" alone and list "Yoshi" leaves "Yoshi's Story"
/// alone (an apostrophe continues the word). The ": " or " " left in front is
/// trimmed. A title that would be left empty (the list's name itself) keeps
/// its full title, so no row is ever blank. Fewer than two titles: nothing
/// to tell apart, so nothing changes. The entry page keeps the full title.
///
/// Returns a short title per input title, in order (unchanged where nothing
/// is dropped).
List<String> memberRowTitles(String listName, List<String> titles) {
  final name = listName.trim();
  if (name.isEmpty || titles.length < 2) return titles;
  final lower = name.toLowerCase();
  String? rest(String title) {
    final t = title.trim();
    if (!t.toLowerCase().startsWith(lower)) return null;
    final after = t.substring(name.length);
    // A word continues past the list's name: not the same name.
    if (after.isNotEmpty &&
        _wordChar(name.codeUnitAt(name.length - 1)) &&
        _wordChar(after.codeUnitAt(0))) {
      return null;
    }
    return after.replaceFirst(_leftover, '');
  }

  final rests = [for (final t in titles) rest(t)];
  if (rests.any((r) => r == null)) return titles;
  return [for (final (i, r) in rests.indexed) r!.isEmpty ? titles[i] : r];
}

/// The separator a series name leaves: spaces, ":", "-", "–", "—", ",".
final _leftover = RegExp(r'^[\s:,\-–—]+');

bool _wordChar(int c) =>
    c == 0x27 || // '
    c == 0x2019 || // ’
    (c >= 0x30 && c <= 0x39) ||
    (c >= 0x41 && c <= 0x5a) ||
    (c >= 0x61 && c <= 0x7a) ||
    c >= 0xc0;
