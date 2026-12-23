/// Shows and films from TMDB, mirroring the IGDB catalogue (design/media.md
/// "In-app catalogue"): Add search, link by TMDB id (`ids.tmdb` = `tv:ID`
/// or `movie:ID`, never by title), facts (released, genres, episodes,
/// poster) as automatic values with source `tmdb`. The key is the synced
/// setting `tmdb.apiKey` (a TMDB API Read Access Token), sent only as a
/// bearer header.
library;

import 'dart:async';

import '../media_record.dart' show maximumMatchOverview, mediaTmdbKey;
import 'catalog_facts.dart';
import 'catalog_http.dart';
import 'catalog_http_aside.dart';
import 'catalog_refresh.dart';
import 'catalog_rules.dart' show catalogSameTitle;

const tmdbSourceId = 'tmdb';
final _tmdbApi = Uri.parse('https://api.themoviedb.org/3/');

/// Automatic fields the TMDB fetch owns (`ids`: only `ids.tmdb`).
const tmdbOwnedFields = [
  'ids',
  'linkGone',
  'released',
  'genres',
  'episodes',
  'cover',
  'matches',
];

/// A TMDB title: `tv:1399` or `movie:603` (also read from the path form
/// `tv/1399`, `movie/603` that earlier import plans stored).
class TmdbRef {
  const TmdbRef(this.kind, this.id);
  final String kind;
  final int id;
  bool get isShow => kind == 'tv';
  String get key => '$kind:$id';

  static TmdbRef? parse(Object? v) {
    final key = mediaTmdbKey(v);
    if (key == null) return null;
    final at = key.indexOf(':');
    return TmdbRef(key.substring(0, at), int.parse(key.substring(at + 1)));
  }

  @override
  bool operator ==(Object other) =>
      other is TmdbRef && other.kind == kind && other.id == id;
  @override
  int get hashCode => Object.hash(kind, id);
  @override
  String toString() => key;
}

/// One show or film (search row or details).
class TmdbTitle {
  const TmdbTitle(
    this.ref,
    this.name, {
    this.released,
    this.posterId,
    this.votes = 0,
    this.genres = const [],
    this.episodes,
    this.overview,
  });
  final TmdbRef ref;

  /// TMDB's overview on one line, at most [maximumMatchOverview] characters
  /// (a Choose match row shows one line of it; rc.8 item 11).
  final String? overview;
  final String name;

  /// First air date / release date, `YYYY-MM-DD`.
  final String? released;

  /// Poster path without the slash and `.jpg` (cover id).
  final String? posterId;
  final int votes;
  final List<String> genres;
  final int? episodes;
  int? get year =>
      released == null ? null : int.tryParse(released!.split('-')[0]);

  /// Entry type it makes in Add.
  String get entryType => ref.isShow ? 'Show' : 'Movie';

  static TmdbTitle? parse(Map<String, Object?> j, {String? kind}) {
    final k = kind ?? j['media_type'];
    final id = j['id'];
    if ((k != 'tv' && k != 'movie') || id is! int) return null;
    final name = (k == 'tv' ? j['name'] : j['title']);
    if (name is! String || name.trim().isEmpty) return null;
    final date = k == 'tv' ? j['first_air_date'] : j['release_date'];
    final poster = j['poster_path'];
    final posterId = poster is String
        ? RegExp(r'^/([A-Za-z0-9]{1,64})\.jpg$').firstMatch(poster)?.group(1)
        : null;
    final genres = j['genres'];
    return TmdbTitle(
      TmdbRef(k as String, id),
      name.trim(),
      released: date is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)
          ? date
          : null,
      posterId: posterId,
      votes: (j['vote_count'] as num?)?.toInt() ?? 0,
      genres: [
        if (genres is List)
          for (final g in genres)
            if (g is Map && g['name'] is String) g['name'] as String,
      ],
      episodes: k == 'tv' ? (j['number_of_episodes'] as num?)?.toInt() : null,
      overview: _oneLine(j['overview']),
    );
  }

  /// Automatic values (absent = no value).
  Map<String, Object?> toAuto() => {
    'ids': {'tmdb': ref.key},
    'released': ?released,
    if (genres.isNotEmpty) 'genres': genres,
    'episodes': ?episodes,
    if (posterId != null) 'cover': {'provider': 'tmdb', 'id': posterId},
  };

  /// A "Choose match" candidate: with what tells namesakes apart (rc.8,
  /// request 2026-12-14: "I'm not sure how I'm supposed to pick between the
  /// identical 2026 entries"): poster, film or show (the id), a line of
  /// overview and the vote count the rows sort by.
  Map<String, Object?> match() => {
    'id': ref.key,
    'name': name,
    'released': ?released,
    if (posterId != null) 'cover': {'provider': 'tmdb', 'id': posterId},
    'overview': ?overview,
    if (votes > 0) 'ratings': votes,
  };
}

/// [value] as one line of at most [maximumMatchOverview] characters (cut at
/// a word, with an ellipsis), or null when empty.
String? _oneLine(Object? value) {
  if (value is! String) return null;
  final text = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.isEmpty) return null;
  if (text.length <= maximumMatchOverview) return text;
  final cut = text.substring(0, maximumMatchOverview - 1);
  final space = cut.lastIndexOf(' ');
  return '${(space > 40 ? cut.substring(0, space) : cut).trimRight()}…';
}

/// TMDB v3 over [CatalogHttp]: bearer token, gentle pacing, 429/5xx
/// retries, 401 = key rejected, network failure = offline.
class TmdbClient {
  TmdbClient(
    this._http,
    this._token, {
    Future<void> Function(Duration)? sleep,
    this.maxAttempts = 3,
  }) : _sleep = sleep ?? Future<void>.delayed;
  final CatalogHttp _http;
  final String _token;
  final Future<void> Function(Duration) _sleep;
  final int maxAttempts;
  int requests = 0;

  Future<Map<String, Object?>> get(
    String path, [
    Map<String, String>? q,
  ]) async {
    if (!RegExp(r'^[a-z]+(/[a-z0-9]+)*$').hasMatch(path)) {
      throw ArgumentError.value(path, 'path');
    }
    final url = _tmdbApi.resolve(path).replace(queryParameters: q);
    for (var attempt = 1; ; attempt++) {
      requests++;
      final r = await _http.send(
        'GET',
        url,
        headers: {
          'authorization': 'Bearer ${_token.trim()}',
          'accept': 'application/json',
        },
      );
      if (r.status == 401) throw const CatalogKeyRejected(401);
      if ((r.status == 429 || r.status >= 500) && attempt < maxAttempts) {
        final s = int.tryParse(r.headers['retry-after'] ?? '');
        await _sleep(Duration(seconds: s != null && s <= 30 ? s : attempt * 2));
        continue;
      }
      if (r.status == 404) return const {};
      if (r.status != 200) throw CatalogRequestFailed(r.status, 'tmdb $path');
      final j = await r.json();
      if (j is! Map) throw CatalogRequestFailed(200, 'tmdb: not an object');
      return j.cast<String, Object?>();
    }
  }
}

class TmdbService {
  TmdbService(this.client);
  factory TmdbService.connect(String token, {CatalogHttp? http}) =>
      TmdbService(TmdbClient(http ?? AsideCatalogHttp(), token));
  final TmdbClient client;
  int _generation = 0;

  /// Add's results for shows and films: same-title first, then TMDB's
  /// order. One request. Null when a newer search started meanwhile.
  Future<List<TmdbTitle>?> search(String text, {int limit = 20}) async {
    final q = text.trim();
    if (q.length < 2) return const [];
    final g = ++_generation;
    final j = await client.get('search/multi', {
      'query': q,
      'include_adult': 'false',
    });
    if (g != _generation) return null;
    final rows = [
      for (final r in (j['results'] as List?) ?? const [])
        if (r is Map) ?TmdbTitle.parse(r.cast<String, Object?>()),
    ];
    final exact = [
      for (final t in rows)
        if (catalogSameTitle(t.name, q)) t,
    ];
    return [
      ...exact,
      for (final t in rows)
        if (!exact.contains(t)) t,
    ].take(limit).toList();
  }

  /// One title for an unlinked Show or Movie entry: the single same-title
  /// result of that kind (the year decides between several), else several
  /// (Choose match), else none.
  Future<({TmdbTitle? link, List<TmdbTitle> choices})> match(
    String title,
    String kind, {
    int? year,
  }) async {
    final j = await client.get('search/$kind', {
      'query': title,
      'include_adult': 'false',
    });
    final same = [
      for (final r in (j['results'] as List?) ?? const [])
        if (r is Map)
          if (TmdbTitle.parse(r.cast<String, Object?>(), kind: kind)
              case final t? when catalogSameTitle(t.name, title))
            t,
    ];
    var pick = same;
    if (year != null && same.length > 1) {
      final inYear = [
        for (final t in same)
          if (t.year == year) t,
      ];
      if (inYear.isNotEmpty) pick = inYear;
    }
    if (pick.length > 1) {
      // One famous title among obscure namesakes: at least 100 votes and
      // ten times the next.
      final byVotes = [...pick]..sort((a, b) => b.votes.compareTo(a.votes));
      if (byVotes[0].votes >= 100 &&
          byVotes[0].votes >= 10 * byVotes[1].votes) {
        pick = [byVotes[0]];
      }
    }
    if (pick.length == 1) {
      return (link: pick.single, choices: const <TmdbTitle>[]);
    }
    // Most-voted first: the famous one is usually the one meant.
    final ranked = [...pick]..sort((a, b) => b.votes.compareTo(a.votes));
    return (link: null, choices: ranked.take(8).toList());
  }

  /// Details for [ref] (released, genres, episodes, poster).
  Future<TmdbTitle?> details(TmdbRef ref) async {
    final j = await client.get('${ref.kind}/${ref.id}');
    return j.isEmpty ? null : TmdbTitle.parse(j, kind: ref.kind);
  }

  /// The seasons of show [show], specials last (one request). Null when
  /// TMDB has no such show.
  Future<List<TmdbSeasonInfo>?> seasons(int show) async {
    final j = await client.get('tv/$show');
    if (j.isEmpty) return null;
    final out = [
      for (final s in (j['seasons'] as List?) ?? const [])
        if (s is Map && s['season_number'] is int)
          TmdbSeasonInfo(
            s['season_number'] as int,
            episodes: (s['episode_count'] as num?)?.toInt() ?? 0,
            released: _date(s['air_date']),
          ),
    ];
    int rank(TmdbSeasonInfo s) => s.number == 0 ? 1 << 30 : s.number;
    return out..sort((a, b) => rank(a).compareTo(rank(b)));
  }

  /// One season of show [show] with its episodes (one request): the
  /// season's poster and air date, each episode's still and air date.
  /// Null when TMDB has no such season.
  Future<TmdbSeason?> season(int show, int season) async {
    final j = await client.get('tv/$show/season/$season');
    if (j.isEmpty) return null;
    return TmdbSeason(
      released: _date(j['air_date']),
      posterId: tmdbImageId(j['poster_path']),
      episodes: {
        for (final e in (j['episodes'] as List?) ?? const [])
          if (e is Map && e['episode_number'] is int)
            e['episode_number'] as int: (
              released: _date(e['air_date']),
              stillId: tmdbImageId(e['still_path']),
              name: _oneLine(e['name']),
            ),
      },
    );
  }
}

String? _date(Object? v) =>
    v is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v) ? v : null;

/// TMDB image path (`/abc.jpg`) as a cover id (no slash, no `.jpg`); posters
/// and episode stills come from the same image host.
String? tmdbImageId(Object? path) => path is String
    ? RegExp(r'^/([A-Za-z0-9]{1,64})\.jpg$').firstMatch(path)?.group(1)
    : null;

/// A season from TMDB: its poster, air date and episodes by number.
class TmdbSeason {
  const TmdbSeason({this.released, this.posterId, this.episodes = const {}});
  final String? released, posterId;
  final Map<int, ({String? released, String? stillId, String? name})> episodes;
}

/// A season as the show's own page lists it.
class TmdbSeasonInfo {
  const TmdbSeasonInfo(this.number, {this.episodes = 0, this.released});
  final int number, episodes;
  final String? released;
}

/// A season or episode linked by its TMDB path (`tv/1429/season/3`,
/// `tv/1429/season/3/episode/5`; `:` separators read too).
({int show, int season, int? episode})? tmdbSeasonPath(Object? v) {
  if (v is! String) return null;
  final m = RegExp(
    r'^tv[:/]([0-9]{1,12})[:/]season[:/]([0-9]{1,4})(?:[:/]episode[:/]([0-9]{1,5}))?$',
  ).firstMatch(v.trim().toLowerCase());
  if (m == null) return null;
  return (
    show: int.parse(m[1]!),
    season: int.parse(m[2]!),
    episode: m[3] == null ? null : int.parse(m[3]!),
  );
}

/// Fields the season/episode fill writes (source `tmdb`).
const tmdbSeasonFields = ['released', 'episodes', 'cover'];

/// The TMDB part of a catalogue pass: unlinked Shows/Movies are matched
/// weekly; linked ones filled once, then films within a year of release
/// weekly and shows every 30 days (episode counts grow).
class TmdbRefresh implements CatalogPass {
  TmdbRefresh(
    this.service,
    this.ledger,
    this.writer, {
    DateTime Function()? now,
    this.maxRequests = 300,
  }) : _now = now ?? DateTime.now;
  final TmdbService service;
  final CatalogLedger ledger;
  final CatalogWriter writer;
  final DateTime Function() _now;
  final int maxRequests;

  bool _due(String key, Duration every, bool force) {
    if (force) return true;
    final t = ledger.checked(key);
    return t == null || _now().difference(t) >= every;
  }

  @override
  Future<CatalogRefreshResult> run(
    CatalogSnapshot snap, {
    CatalogScope scope = CatalogScope.due,
    bool Function()? keepGoing,
  }) async {
    final r = CatalogRefreshResult();
    final start = service.client.requests;
    bool go() {
      final ok =
          (keepGoing == null || keepGoing()) &&
          service.client.requests - start < maxRequests;
      if (!ok) r.stopped = true;
      return ok;
    }

    final watch = [
      for (final e in snap.entries)
        if ((e.type == 'Show' || e.type == 'Movie') &&
            !e.deleted &&
            (scope.entries == null || scope.entries!.contains(e.id)))
          e,
    ];
    try {
      final links = <String, TmdbRef>{};
      final changes = <CatalogChange>[];
      // Show posters read in this pass (the episode fallback, below).
      final fetchedPosters = <int, Object?>{};
      if (scope.match) {
        for (final e in watch) {
          if (e.tmdbLink != null || e.tmdbAuto['matches'] is List) continue;
          if (!_due('tmdb-match:${e.id}', catalogRecheck, scope.force)) {
            continue;
          }
          if (!go()) break;
          final m = await service.match(
            e.title,
            e.type == 'Show' ? 'tv' : 'movie',
            year: e.year,
          );
          ledger.mark('tmdb-match:${e.id}', _now());
          if (m.link != null) {
            r.matched++;
            links[e.id] = m.link!.ref;
            changes.add(
              CatalogEntryAuto(
                e.id,
                {
                  'ids': {'tmdb': m.link!.ref.key},
                },
                {},
                source: tmdbSourceId,
              ),
            );
          } else if (m.choices.isNotEmpty) {
            r.chooseMatch++;
            changes.add(
              CatalogEntryAuto(
                e.id,
                {
                  'matches': [for (final t in m.choices) t.match()],
                },
                {},
                source: tmdbSourceId,
              ),
            );
          } else {
            r.unmatched++;
          }
        }
      }
      if (scope.fill) {
        for (final e in watch) {
          final ref = links[e.id] ?? TmdbRef.parse(e.tmdbLink);
          if (ref == null) continue;
          final have = e.tmdbAuto['ids'] is Map
              ? (e.tmdbAuto['ids'] as Map)['tmdb']
              : null;
          final filled = have == ref.key && e.tmdbAuto.containsKey('released');
          final every = ref.isShow ? const Duration(days: 30) : catalogRecheck;
          final recent = !ref.isShow && _recent(e.tmdbAuto['released']);
          final key = 'tmdb-fill:${e.id}:${ref.key}';
          // Unfilled (no date yet, or gone from TMDB): tried again on the
          // same schedule, not on every pass (review 12-14). A new link
          // fills now: the key names it.
          if (!scope.force &&
              !((!filled || ref.isShow || recent) && _due(key, every, false))) {
            continue;
          }
          if (!go()) break;
          final t = await service.details(ref);
          ledger.mark(key, _now());
          if (t == null) {
            // Gone from TMDB (404): flagged in the app (rc.8 item 6), still
            // retried on the same schedule in case it comes back; a new link
            // or a later fill clears it.
            if (e.tmdbAuto['linkGone'] != ref.key) {
              r.gone++;
              changes.add(
                CatalogEntryAuto(
                  e.id,
                  {'linkGone': ref.key},
                  {},
                  source: tmdbSourceId,
                ),
              );
            }
            continue;
          }
          if (ref.isShow && t.posterId != null) {
            fetchedPosters[ref.id] = {'provider': 'tmdb', 'id': t.posterId};
          }
          final diff = catalogAutoDiff(
            e.tmdbAuto,
            t.toAuto(),
            fields: tmdbOwnedFields,
            idKey: 'tmdb',
          );
          if (diff.isEmpty) continue;
          r.filled++;
          changes.add(
            CatalogEntryAuto(e.id, diff.set, diff.remove, source: tmdbSourceId),
          );
        }
      }
      if (scope.fill) {
        await _seasons(snap, scope, changes, r, go, fetchedPosters);
      }
      if (changes.isNotEmpty) {
        r.changes.addAll(changes);
        await writer.apply(changes);
      }
    } on CatalogOffline {
      r.offline = true;
    } on CatalogKeyRejected {
      r.keyRejected = true;
    } finally {
      r.requests = service.client.requests - start;
      await ledger.save();
    }
    return r;
  }

  /// Season posters and episode stills (rc.8, request 2026-12-14: "all of
  /// these Pokémon episodes don't have pictures? A lot of seasons are
  /// missing pictures as well"): Season and Episode entries linked by their
  /// TMDB path, one request per season, re-read monthly like shows. An
  /// episode with no still gets the season's poster, then the show's.
  Future<void> _seasons(
    CatalogSnapshot snap,
    CatalogScope scope,
    List<CatalogChange> changes,
    CatalogRefreshResult r,
    bool Function() go,
    Map<int, Object?> fetchedPosters,
  ) async {
    final groups = <(int, int), List<(CatalogEntryView, int?)>>{};
    final showPoster = <int, Object?>{};
    for (final e in snap.entries) {
      if (e.deleted) continue;
      if (e.type == 'Show') {
        final ref = TmdbRef.parse(e.tmdbLink);
        if (ref != null) {
          showPoster[ref.id] = fetchedPosters[ref.id] ?? e.tmdbAuto['cover'];
        }
      }
      if (e.type != 'Season' && e.type != 'Episode') continue;
      if (scope.entries != null && !scope.entries!.contains(e.id)) continue;
      final p = tmdbSeasonPath(e.tmdbLink);
      if (p == null || (e.type == 'Episode') != (p.episode != null)) continue;
      (groups[(p.show, p.season)] ??= []).add((e, p.episode));
    }
    for (final MapEntry(key: (show, season), value: members)
        in groups.entries) {
      final key = 'tmdb-season:$show/$season';
      if (!_due(key, const Duration(days: 30), scope.force)) continue;
      if (!go()) break;
      final t = await service.season(show, season);
      ledger.mark(key, _now());
      if (t == null) continue;
      final poster = t.posterId == null
          ? showPoster[show]
          : {'provider': 'tmdb', 'id': t.posterId};
      for (final (e, episode) in members) {
        final ep = episode == null ? null : t.episodes[episode];
        if (episode != null && ep == null) continue;
        final auto = <String, Object?>{
          'released': ?(ep == null ? t.released : ep.released),
          if (ep == null && t.episodes.isNotEmpty)
            'episodes': t.episodes.length,
          'cover': ?(ep?.stillId == null
              ? poster
              : {'provider': 'tmdb', 'id': ep!.stillId}),
        };
        final diff = catalogAutoDiff(
          e.tmdbAuto,
          auto,
          fields: tmdbSeasonFields,
        );
        if (diff.isEmpty) continue;
        r.filled++;
        changes.add(
          CatalogEntryAuto(e.id, diff.set, diff.remove, source: tmdbSourceId),
        );
      }
    }
  }

  bool _recent(Object? released) {
    if (released is! String) return true;
    final d = DateTime.tryParse(released);
    return d == null || _now().difference(d).inDays <= catalogRecentDays;
  }
}
