/// What the app and `tandemlog-cli media fetch` ask the catalogue: Add
/// search, title matching, entry facts and list fills. Network only through
/// [IgdbClient]; every rule is in catalog_rules.dart.
library;

import '../member_titles.dart' show memberRowTitles;
import 'catalog_facts.dart';
import 'catalog_game.dart';
import 'catalog_http.dart';
import 'catalog_http_aside.dart';
import 'catalog_rules.dart';
import 'catalog_slices.dart';
import 'igdb_client.dart';

/// One row of Add's catalogue results.
class CatalogSearchResult {
  const CatalogSearchResult(this.game, {this.exact = false});
  final CatalogGame game;

  /// Same name as typed (shown before the other results).
  final bool exact;
  int get igdbId => game.id;
  String get title => game.name;
  int? get year => game.released?.year;
  List<String> get platforms => [for (final p in game.platforms) p.short];

  /// "Remake", "Remaster", "Port", "DLC", "Expansion"… or null.
  String? get typeLabel => game.type.label;
  String? get coverImageId => game.coverImageId;

  /// What Add links: a port/remaster/edition links its original and
  /// records itself as the version pick.
  CatalogLink get link => catalogLinkFor(game);
}

class CatalogLink {
  const CatalogLink(this.igdbId, {this.version});
  final int igdbId;

  /// The picked release when it is a version of [igdbId].
  final int? version;
}

/// Link target for a picked game: versions fold into their original.
CatalogLink catalogLinkFor(CatalogGame g) {
  final parent = g.versionOf;
  return parent == null
      ? CatalogLink(g.id)
      : CatalogLink(parent, version: g.id);
}

enum CatalogListKind { series, developer }

/// The catalogue item a Series or Developer list follows: the store's list
/// `catalog` value `{provider: igdb, kind, id}`.
enum CatalogListSourceKind { collection, franchise, company }

class CatalogListSource {
  const CatalogListSource(this.kind, this.id);
  final CatalogListSourceKind kind;
  final int id;

  Map<String, Object?> toJson() => {
    'provider': 'igdb',
    'kind': kind.name,
    'id': '$id',
  };

  static CatalogListSource? fromJson(Object? v) {
    if (v is! Map || v['provider'] != 'igdb') return null;
    final id = int.tryParse('${v['id']}');
    final kind = CatalogListSourceKind.values
        .where((k) => k.name == v['kind'])
        .firstOrNull;
    return id == null || kind == null ? null : CatalogListSource(kind, id);
  }

  @override
  bool operator ==(Object other) =>
      other is CatalogListSource && other.kind == kind && other.id == id;
  @override
  int get hashCode => Object.hash(kind, id);
}

class CatalogService {
  CatalogService(this.igdb, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  /// Service over the dart:io transport for [key].
  factory CatalogService.connect(
    CatalogKey key, {
    CatalogHttp? http,
    DateTime Function()? now,
  }) {
    final transport = http ?? AsideCatalogHttp();
    return CatalogService(
      IgdbClient(
        transport,
        TwitchTokenClient(transport, key, now: now),
        now: now,
      ),
      now: now,
    );
  }

  final IgdbClient igdb;
  final DateTime Function() _now;
  int _searchGeneration = 0;

  static const _searchExcluded = '(3,5,13,14)';

  /// Add's catalogue results for [text]: same-name games first (main games
  /// before versions), then IGDB's search order. Two requests. Returns null
  /// when a newer search started meanwhile (typing).
  Future<List<CatalogSearchResult>?> search(
    String text, {
    int limit = 20,
  }) async {
    final q = text.trim();
    if (q.length < 2) return const [];
    final generation = ++_searchGeneration;
    final found = await igdb.query(
      'games',
      'search ${igdbString(q)}; fields $catalogBriefFields; '
          'where game_type != $_searchExcluded; limit 30;',
    );
    if (generation != _searchGeneration) return null;
    final exact = await igdb.query(
      'games',
      'fields $catalogBriefFields; where name ~ ${igdbString(q)} '
          '& game_type != $_searchExcluded; limit 50;',
    );
    if (generation != _searchGeneration) return null;
    return catalogRankSearch(q, [...exact, ...found], limit: limit);
  }

  /// Matches one title (Add offline → online, import). Two requests.
  Future<CatalogMatch> match(String title, {int? year}) async {
    final r = await matchMany([(title: title, year: year)]);
    return r.values.single;
  }

  /// Matches many titles: exact names batched ten to a request, then one
  /// search per title still unresolved. Stops early when [keepGoing]
  /// says so (the unmatched are simply absent from the result).
  Future<Map<String, CatalogMatch>> matchMany(
    List<({String title, int? year})> titles, {
    bool Function()? keepGoing,
  }) async {
    final out = <String, CatalogMatch>{};
    final pool = <String, List<CatalogGame>>{};
    final unique = {for (final t in titles) t.title: t};
    final names = unique.keys.toList();
    for (var i = 0; i < names.length; i += 10) {
      if (keepGoing != null && !keepGoing()) return out;
      final chunk = names.sublist(
        i,
        i + 10 > names.length ? names.length : i + 10,
      );
      final rows = await igdb.query(
        'games',
        'fields $catalogBriefFields; where '
            '${chunk.map((n) => 'name ~ ${igdbString(n)}').join(' | ')}; limit 500;',
      );
      final games = [for (final r in rows) ?CatalogGame.parse(r)];
      for (final n in chunk) {
        pool[n] = [
          for (final g in games)
            if (catalogSameTitle(g.name, n)) g,
        ];
      }
    }
    for (final n in names) {
      final first = catalogMatch(n, pool[n]!, year: unique[n]!.year);
      if (first.isConfident) {
        out[n] = first;
        continue;
      }
      if (keepGoing != null && !keepGoing()) return out;
      final rows = await igdb.query(
        'games',
        'search ${igdbString(n)}; fields $catalogBriefFields; limit 20;',
      );
      out[n] = catalogMatch(n, [
        ...pool[n]!,
        for (final r in rows) ?CatalogGame.parse(r),
      ], year: unique[n]!.year);
    }
    return out;
  }

  /// Links for add-ons by title, only among the add-ons, expansions and
  /// packs the catalogue files under their game ([parent], its link): the
  /// add-on's id to the one with its name (with or without the game's in
  /// front), or null when there is none or more than one. An add-on not
  /// asked about when [keepGoing] stops it is absent.
  Future<Map<String, int?>> matchAddons(
    List<({String id, String title, String game, int parent})> addons, {
    bool Function()? keepGoing,
  }) async {
    final out = <String, int?>{};
    final parents = {for (final a in addons) a.parent}.toList()..sort();
    for (var i = 0; i < parents.length; i += 20) {
      if (keepGoing != null && !keepGoing()) return out;
      final chunk = parents.sublist(
        i,
        i + 20 > parents.length ? parents.length : i + 20,
      );
      // By pages: a music or train game alone can have over 500 add-ons.
      final rows = await igdb.all(
        'games',
        catalogBriefFields,
        'parent_game = (${chunk.join(',')}) '
            '& game_type = (${_addonTypes.join(',')})',
        keepGoing: keepGoing,
      );
      // Stopped between pages: some add-ons may not have been read.
      if (keepGoing != null && !keepGoing()) return out;
      final games = [for (final r in rows) ?CatalogGame.parse(r)];
      for (final a in addons) {
        if (!chunk.contains(a.parent)) continue;
        final want = memberRowTitles(a.game, [a.title]).single;
        final same = {
          for (final g in games)
            if (g.parentGame == a.parent &&
                !g.cancelled &&
                (catalogSameTitle(g.name, a.title) ||
                    catalogSameTitle(
                      memberRowTitles(a.game, [g.name]).single,
                      want,
                    )))
              g.id,
        };
        out[a.id] = same.length == 1 ? same.single : null;
      }
    }
    return out;
  }

  /// IGDB game types an add-on can have: DLC, expansion, standalone
  /// expansion, pack.
  static const _addonTypes = [1, 2, 4, 13];

  /// Facts for linked games: details, then their versions, add-ons,
  /// edition children and remake originals. About four requests per 500.
  Future<Map<int, CatalogFacts>> facts(
    Iterable<int> ids, {
    bool Function()? keepGoing,
  }) async {
    final want = ids.toSet();
    if (want.isEmpty) return {};
    final main = {
      for (final r in await igdb.byIds(
        'games',
        want,
        catalogGameFields,
        keepGoing: keepGoing,
      ))
        ...?_entry(CatalogGame.parse(r)),
    };
    final related = <int, CatalogGame>{};
    void keep(Iterable<Map<String, Object?>> rows) {
      for (final r in rows) {
        final g = CatalogGame.parse(r);
        if (g != null) related[g.id] = g;
      }
    }

    final mainIds = main.keys.toList()..sort();
    for (var i = 0; i < mainIds.length; i += IgdbClient.pageSize) {
      if (keepGoing != null && !keepGoing()) break;
      final chunk = mainIds.sublist(
        i,
        i + IgdbClient.pageSize > mainIds.length
            ? mainIds.length
            : i + IgdbClient.pageSize,
      );
      keep(
        await igdb.all(
          'games',
          catalogBriefFields,
          'version_parent = (${chunk.join(',')})',
          keepGoing: keepGoing,
        ),
      );
    }
    final remakes = [
      for (final g in main.values)
        if (g.type == CatalogGameType.remake) g.id,
    ];
    if (remakes.isNotEmpty && (keepGoing == null || keepGoing())) {
      keep(
        await igdb.all(
          'games',
          '$catalogBriefFields,remakes',
          'remakes = (${remakes.join(',')})',
          keepGoing: keepGoing,
        ),
      );
    }
    final refs = <int>{
      for (final g in main.values) ...[
        ...g.remasters,
        ...g.ports,
        ...g.expandedGames,
        ...g.dlcs,
        if (g.type == CatalogGameType.remake && g.parentGame != null)
          g.parentGame!,
        ?g.versionOf,
      ],
    }..removeAll(related.keys);
    if (refs.isNotEmpty) {
      keep(
        await igdb.byIds(
          'games',
          refs,
          catalogBriefFields,
          keepGoing: keepGoing,
        ),
      );
    }
    final now = _now();
    // Past a phone game that is gone the edition's ratings are its
    // original's: read on until one that isn't.
    for (var asked = <int>{}; ;) {
      final more = <int>{
        for (final g in [...main.values, ...related.values])
          if (g.goneFromPhones(now)) ?g.versionOf,
      }..removeAll({...related.keys, ...asked});
      asked = {...asked, ...more};
      for (final id in more.toList()) {
        if (main[id] case final g?) {
          related[id] = g;
          more.remove(id);
        }
      }
      if (more.isEmpty || (keepGoing != null && !keepGoing())) break;
      keep(
        await igdb.byIds(
          'games',
          more,
          catalogBriefFields,
          keepGoing: keepGoing,
        ),
      );
    }
    return {
      for (final g in main.values)
        g.id: CatalogFacts.build(g, related, now: now),
    };
  }

  /// The IGDB source a list name stands for: collections and franchises
  /// (Series) or companies (Developer) with the same normalized name.
  /// Null when nothing has that name (the list stays manual).
  Future<CatalogListSource?> resolveList(
    String name,
    CatalogListKind kind,
  ) async {
    Future<List<int>> named(String endpoint) async {
      final rows = await igdb.query(
        endpoint,
        'fields name; where name ~ *${igdbString(name.trim())}*; limit 100;',
      );
      return [
        for (final r in rows)
          if (r['id'] is int &&
              r['name'] is String &&
              catalogSameTitle(r['name'] as String, name))
            r['id'] as int,
      ];
    }

    // One item per list: a series follows its IGDB collection (the
    // numbered line), else the franchise of that name; a developer list
    // follows the company. The lowest id wins a name tie (stable).
    int? first(List<int> ids) =>
        ids.isEmpty ? null : ids.reduce((a, b) => a < b ? a : b);
    if (kind == CatalogListKind.developer) {
      final c = first(await named('companies'));
      return c == null
          ? null
          : CatalogListSource(CatalogListSourceKind.company, c);
    }
    final c = first(await named('collections'));
    if (c != null) {
      return CatalogListSource(CatalogListSourceKind.collection, c);
    }
    final f = first(await named('franchises'));
    return f == null
        ? null
        : CatalogListSource(CatalogListSourceKind.franchise, f);
  }

  /// Every game of [source], classified for the list ([own]: catalogue ids
  /// the person added or has as entries; never hidden).
  Future<List<CatalogMember>> listMembers(
    CatalogListSource source, {
    Set<int> own = const {},
    Set<int>? linked,
    bool Function()? keepGoing,
  }) async {
    final games = <int, CatalogGame>{};
    final slice = CatalogSlices();
    Future<void> keep(Iterable<Map<String, Object?>> rows) async {
      for (final r in rows) {
        if (slice.over) await slice.rest();
        final g = CatalogGame.parse(r);
        if (g != null) games[g.id] = g;
      }
    }

    final id = source.id;
    final clauses = switch (source.kind) {
      CatalogListSourceKind.collection => ['collections = ($id)'],
      CatalogListSourceKind.franchise => [
        'franchises = ($id)',
        'franchise = ($id)',
      ],
      CatalogListSourceKind.company => const <String>[],
    };
    if (clauses.isNotEmpty) {
      await keep(
        await igdb.all(
          'games',
          catalogGameFields,
          clauses.join(' | '),
          keepGoing: keepGoing,
        ),
      );
    }
    if (source.kind == CatalogListSourceKind.company) {
      final credits = await igdb.all(
        'involved_companies',
        'game',
        'company = ($id) & developer = true',
        keepGoing: keepGoing,
      );
      final ids = {
        for (final c in credits)
          if (c['game'] is int) c['game'] as int,
      }..removeAll(games.keys);
      await keep(
        await igdb.byIds('games', ids, catalogGameFields, keepGoing: keepGoing),
      );
    }
    final franchises = source.kind == CatalogListSourceKind.franchise
        ? await _franchises(games.values, id, keepGoing)
        : const <int, CatalogFranchise>{};
    return catalogClassifyMembers(
      games.values,
      now: _now(),
      franchise: source.kind == CatalogListSourceKind.franchise ? id : null,
      franchises: franchises,
      own: own,
      linked: linked,
    );
  }

  /// The franchises that [games] with more than one carry, with the ids of
  /// all their games: what tells a series' own names from its guests
  /// ([catalogIsCrossover]). One request for a list.
  Future<Map<int, CatalogFranchise>> _franchises(
    Iterable<CatalogGame> games,
    int followed,
    bool Function()? keepGoing,
  ) async {
    final ids = {
      for (final g in games)
        if (g.franchises.length > 1) ...g.franchises,
    };
    if (ids.isEmpty) return const {};
    final rows = await igdb.byIds(
      'franchises',
      {...ids, followed},
      'name,games',
      keepGoing: keepGoing,
    );
    return {
      for (final r in rows)
        if ((r['id'], r['name']) case (final int id, final String name))
          id: CatalogFranchise(id, name, {
            if (r['games'] case final List<Object?> games)
              ...games.whereType<int>(),
          }),
    };
  }

  void close() {}
}

Map<int, CatalogGame>? _entry(CatalogGame? g) => g == null ? null : {g.id: g};

/// Ranks search rows: same-name primary games, same-name others, then the
/// rest in IGDB's order; drops cancelled and never-shown types.
List<CatalogSearchResult> catalogRankSearch(
  String text,
  List<Map<String, Object?>> rows, {
  int limit = 20,
}) {
  final seen = <int>{};
  final exact = <CatalogSearchResult>[], rest = <CatalogSearchResult>[];
  for (final r in rows) {
    final g = CatalogGame.parse(r);
    if (g == null || !seen.add(g.id)) continue;
    if (g.cancelled || g.type.isNeverShown) continue;
    final same =
        catalogSameTitle(g.name, text) ||
        g.alternativeNames.any((n) => catalogSameTitle(n, text));
    (same ? exact : rest).add(CatalogSearchResult(g, exact: same));
  }
  int rank(CatalogSearchResult r) => r.game.isVersion
      ? 2
      : r.game.type == CatalogGameType.dlc
      ? 1
      : 0;
  exact.sort((a, b) {
    final c = rank(a).compareTo(rank(b));
    if (c != 0) return c;
    return b.game.ratingCount.compareTo(a.game.ratingCount);
  });
  return [...exact, ...rest].take(limit).toList();
}
