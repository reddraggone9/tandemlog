import 'media_state.dart';
import 'search_text.dart';

/// Groups inside a list (design/media.md §11 "Groups in a list"; request
/// 2026-12-22): neighbouring rows of one series, or one stretch of a show's
/// episodes, that the list page folds and moves as one block. Presentation
/// only: the list stays flat, and nothing here is stored.
class MediaListGroup {
  const MediaListGroup({
    required this.key,
    required this.title,
    required this.start,
    required this.end,
    this.years,
    this.show,
  });

  /// Names this group in its list for remembering a fold: what it groups
  /// plus which occurrence of it this is.
  final String key;

  /// `Copper & Finch`, `Harbor S1`, `Harbor S2E1–E7`, or for shows that
  /// alternate `Harbor S3 · Beacon S1`.
  final String title;

  /// The rows it holds: [start] (inclusive) to [end] (exclusive) of the
  /// entries given to [mediaListGroups].
  final int start, end;
  int get length => end - start;

  /// `2014–2015`, for a stretch of several shows (its name alone doesn't
  /// say where in the list it is).
  final String? years;

  /// The show's name when every row is an episode of that one show: its rows
  /// then show only the episode.
  final String? show;
}

/// Whether a list with these groups shows them unless a person says
/// otherwise: when they hold at least half of its [rows]. A few small groups
/// in a long list by release date would only hide rows here and there.
bool mediaGroupsByDefault(List<MediaListGroup> groups, int rows) =>
    groups.fold<int>(0, (n, g) => n + g.length) * 2 >= rows;

/// Fewer neighbours than this stay ordinary rows: a header over two rows
/// makes a list longer, not shorter.
const mediaGroupAtLeast = 3;

/// The groups of [entries], the rows of [list] in list order (add-ons left
/// out: they follow their game). Neighbours only, so the order never
/// changes: a series that comes back later in the list is a second group.
/// None when one group would hold every row.
///
/// Films, games, books, shows and seasons group by `partOf`, else (not in a
/// Series list, which is one series already) by a Series list that holds
/// them, else by the name their titles share (`Gloamhold`, `Gloamhold 2`,
/// `Gloamhold: Mercenary`) unless the list itself is named that. Of several series, the
/// one that covers the most neighbours here; on a tie the smaller one.
/// Episodes group by show and season; where seasons alternate episode by
/// episode, the whole stretch is one group in watch order, and a show in it
/// that starts its next season starts the next group.
List<MediaListGroup> mediaListGroups(
  MediaState state,
  MediaList list,
  List<MediaEntry> entries,
) {
  final spans = <_Span>[];
  final units = [for (final e in entries) mediaEpisodeUnit(state, e)];
  final totals = <String, int>{};
  for (final u in units) {
    if (u != null) totals[u.key] = (totals[u.key] ?? 0) + 1;
  }
  final names = <int, Map<String, _Name>>{};
  Map<String, _Name> namesAt(int i) =>
      names[i] ??= _names(state, list, entries[i]);
  var i = 0;
  while (i < entries.length) {
    if (units[i] != null) {
      var end = i + 1;
      while (end < entries.length && units[end] != null) {
        end++;
      }
      _episodeSpans(entries, units.cast(), totals, i, end, spans);
      i = end;
      continue;
    }
    _Name? best;
    var length = 0;
    for (final name in namesAt(i).entries) {
      var end = i + 1;
      while (end < entries.length &&
          units[end] == null &&
          namesAt(end).containsKey(name.key)) {
        end++;
      }
      final n = end - i;
      if (n > length ||
          (n == length &&
              (name.value.size < best!.size ||
                  (name.value.size == best.size &&
                      name.key.compareTo(best.key) < 0)))) {
        best = name.value;
        length = n;
      }
    }
    if (best == null || length < mediaGroupAtLeast) {
      i++;
      continue;
    }
    spans.add(_Span(best.key, best.title, i, i + length));
    i += length;
  }
  final seen = <String, int>{};
  return [
    for (final s in spans)
      if (s.length >= mediaGroupAtLeast && s.length < entries.length)
        MediaListGroup(
          key: () {
            final n = seen[s.key] = (seen[s.key] ?? 0) + 1;
            return n == 1 ? s.key : '${s.key}#$n';
          }(),
          title: s.title,
          start: s.start,
          end: s.end,
          years: s.years,
          show: s.show,
        ),
  ];
}

class _Span {
  _Span(this.key, this.title, this.start, this.end, {this.years, this.show});
  final String key, title;
  final int start, end;
  final String? years, show;
  int get length => end - start;
}

class _Name {
  const _Name(this.key, this.title, this.size);
  final String key, title;

  /// How many entries the series holds (the smaller one is more specific).
  final int size;
}

Map<String, _Name> _names(MediaState state, MediaList list, MediaEntry e) {
  final part = e.partOf?.trim() ?? '';
  if (part.isNotEmpty) {
    final key = 'part:${part.toLowerCase()}';
    return {key: _Name(key, part, 0)};
  }
  if (list.kind == 'Series') return const {};
  final out = <String, _Name>{};
  for (final l in state.listsOf[e.id] ?? const <MediaList>[]) {
    if (l.kind != 'Series' ||
        l.id == list.id ||
        l.excluded.any((m) => m.entry.id == e.id)) {
      continue;
    }
    final key = 'list:${l.id}';
    out[key] = _Name(key, l.name, l.members.length);
  }
  if (out.isNotEmpty) return out;
  final base = mediaTitleBase(e.title);
  final name = searchText(base);
  // The list is that series; one whose name only begins with the same letters
  // isn't.
  if (base.length < 3 ||
      RegExp(
        '^${RegExp.escape(name)}(?![\\p{L}\\p{N}])',
        unicode: true,
      ).hasMatch(searchText(list.name))) {
    return const {};
  }
  final key = 'title:$name';
  return {key: _Name(key, base, 0)};
}

final _marks = RegExp('[™®©]');

/// `Episode 1 - Dawn` is not of a series called Episode.
final _partWord = RegExp(
  r'^(?:Part|Vol\.?|Volume|Chapter|Episode)$',
  caseSensitive: false,
);
final _tail = RegExp(
  r'^(.+?)(?:\s*:\s+.+|\s+[-–—]\s+.+|'
  r',?\s+(?:(?:Part|Vol\.?|Volume|Chapter|Episode)\s+)?(?:\d{1,2}|[IVX]+)'
  r'(?:\s*:\s+.+|\s+[-–—]\s+.+)?)$',
);

/// The name a numbered or subtitled title starts with: `Gloamhold` of
/// `Gloamhold 2`, `Gloamhold Part II`, `Gloamhold 2 - Dusk` and `Gloamhold:
/// Mercenary`; any other title whole.
String mediaTitleBase(String title) {
  final t = title.replaceAll(_marks, '').trim();
  final base = _tail.firstMatch(t)?.group(1)?.trim();
  return base == null || _partWord.hasMatch(base) ? t : base;
}

/// The show and season an episode row belongs to, for grouping.
class MediaEpisodeUnit {
  const MediaEpisodeUnit(
    this.show, {
    this.season,
    this.episode,
    this.named = false,
    this.rest,
  });

  /// The show, or the part of one (`partOf` can name a story arc).
  final String show;

  /// Season and episode number, when [named] by the title or by the
  /// catalogue as this show's.
  final int? season, episode;

  /// [season] and [episode] are [show]'s own numbers (never an arc's).
  final bool named;

  /// What the title says after `Show S01E02`.
  final String? rest;

  String get key => season == null
      ? 'show:${show.toLowerCase()}'
      : 'show:${show.toLowerCase()} s$season';
  String get label => season == null
      ? show
      : season == 0
      ? '$show specials'
      : '$show S$season';
}

final _numbered = RegExp(
  r'^(.+?)[\s:,-]+S(\d{1,4})\s?E(\d{1,5})\b[\s:–—-]*(.*)$',
);
final _episodePath = RegExp(
  r'^tv[:/](\d+)[:/]season[:/](\d+)[:/]episode[:/](\d+)$',
);

/// [e]'s show and season, or null when it isn't an episode or doesn't say.
MediaEpisodeUnit? mediaEpisodeUnit(MediaState state, MediaEntry e) {
  if (e.type != 'Episode') return null;
  final part = e.partOf?.trim() ?? '';
  final t = _numbered.firstMatch(e.title);
  if (t != null &&
      (part.isEmpty || part.toLowerCase() == t[1]!.trim().toLowerCase())) {
    // The name alone: after its number (`E4 The Quiet Pier`) the quotes the
    // title has around it say nothing, and the catalogue's names have none.
    var rest = t[4]!.trim();
    if (rest.length > 2 && rest.startsWith('“') && rest.endsWith('”')) {
      rest = rest.substring(1, rest.length - 1);
    }
    return MediaEpisodeUnit(
      part.isEmpty ? t[1]!.trim() : part,
      season: int.parse(t[2]!),
      episode: int.parse(t[3]!),
      named: true,
      rest: rest.isEmpty ? null : rest,
    );
  }
  final path = _episodePath.firstMatch(e.ids['tmdb'] ?? '');
  if (path != null) {
    // The numbers are the catalogue show's: they name this row only when
    // `partOf` is that show, not a story arc of it.
    final show = state.byCatalog('tmdb', 'tv:${path[1]}')?.title.trim();
    if (show != null &&
        (part.isEmpty || part.toLowerCase() == show.toLowerCase())) {
      return MediaEpisodeUnit(
        show,
        season: int.parse(path[2]!),
        episode: int.parse(path[3]!),
        named: true,
        rest: e.title,
      );
    }
  }
  return part.isEmpty ? null : MediaEpisodeUnit(part);
}

/// The groups of a stretch of episode rows, [from] to [to].
void _episodeSpans(
  List<MediaEntry> entries,
  List<MediaEpisodeUnit?> units,
  Map<String, int> totals,
  int from,
  int to,
  List<_Span> out,
) {
  final last = <String, int>{};
  for (var i = from; i < to; i++) {
    last[units[i]!.key] = i;
  }
  // Pieces no season reaches across; inside one, a show already in it that
  // goes on to another season starts the next.
  var start = from, reach = from;
  final seasons = <String, String>{};
  for (var i = from; i < to; i++) {
    final u = units[i]!;
    final show = u.show.toLowerCase();
    if (i > start && (seasons[show] ?? u.key) != u.key) {
      _piece(entries, units, totals, start, i, out);
      start = i;
      seasons.clear();
    }
    seasons[show] = u.key;
    if (last[u.key]! > reach) reach = last[u.key]!;
    if (i == reach) {
      _piece(entries, units, totals, start, i + 1, out);
      start = i + 1;
      reach = start;
      seasons.clear();
    }
  }
  if (start < to) _piece(entries, units, totals, start, to, out);
}

void _piece(
  List<MediaEntry> entries,
  List<MediaEpisodeUnit?> units,
  Map<String, int> totals,
  int from,
  int to,
  List<_Span> out,
) {
  final runs = <(int, int)>[];
  var start = from;
  for (var i = from + 1; i <= to; i++) {
    if (i == to || units[i]!.key != units[start]!.key) {
      runs.add((start, i));
      start = i;
    }
  }
  var inRuns = 0;
  for (final (a, b) in runs) {
    if (b - a >= mediaGroupAtLeast) inRuns += b - a;
  }
  final numbered = [
    for (var i = from; i < to; i++) units[i]!.named,
  ].every((n) => n);
  if (runs.length == 1 || !numbered || inRuns * 2 >= to - from) {
    for (final (a, b) in runs) {
      final u = units[a]!;
      out.add(_Span(u.key, _title(units, totals, a, b), a, b, show: u.show));
    }
    return;
  }
  // Shows that alternate: one group in watch order, named by all of them.
  final parts = <String, String>{
    for (var i = from; i < to; i++) units[i]!.key: units[i]!.label,
  };
  final years = <int>[
    for (var i = from; i < to; i++)
      ?int.tryParse((entries[i].released ?? '').split('-').first),
  ]..sort();
  out.add(
    _Span(
      'mix:${parts.keys.first}',
      parts.values.join(' · '),
      from,
      to,
      years: years.isEmpty
          ? null
          : years.first == years.last
          ? '${years.first}'
          : '${years.first}–${years.last}',
    ),
  );
}

/// `Harbor S1` when the group has all of the season the list has, else with
/// the episodes it holds: `Harbor S2E1–E7`.
String _title(
  List<MediaEpisodeUnit?> units,
  Map<String, int> totals,
  int from,
  int to,
) {
  final u = units[from]!;
  if (!u.named || u.season == 0 || totals[u.key] == to - from) return u.label;
  final numbers = [for (var i = from; i < to; i++) units[i]!.episode!]..sort();
  return numbers.first == numbers.last
      ? '${u.label}E${numbers.first}'
      : '${u.label}E${numbers.first}–E${numbers.last}';
}
