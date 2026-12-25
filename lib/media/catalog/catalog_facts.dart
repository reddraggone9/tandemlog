/// Automatic values the catalogue writes for one entry, and the diff that
/// keeps fetches to real changes.
library;

import 'catalog_game.dart';
import 'catalog_rules.dart';

/// Source id of every value the in-app catalogue writes (labelled by the
/// app; outside sources register their own records).
const catalogSourceId = 'igdb';

/// Automatic-layer fields the catalogue owns. A refresh or relink replaces
/// exactly these and nothing else; `ids` is merged per source (only
/// `ids.igdb` is the catalogue's).
const catalogOwnedFields = [
  'ids',
  'released',
  'platforms',
  'genres',
  'developers',
  'publishers',
  'gameType',
  'remakeOf',
  'versions',
  'addons',
  'igdbRatings',
  'cover',
  'matches',
];

/// One catalogue item in the store's `versions`, `addons` or `matches`
/// shape (design/media.md §2): `{id, name, label?, released?, platforms?,
/// ratings?, gameType?}`; which keys each field allows is the store's.
class CatalogRef {
  const CatalogRef(this.game);
  final CatalogGame game;

  /// A folded version: label = IGDB's version title (≤ 40 characters).
  Map<String, Object?> version() => {
    ..._base(),
    'label': ?_label,
    if (game.platforms.isNotEmpty)
      'platforms': [for (final p in game.platforms) p.short],
    'gameType': game.type.token,
  };

  /// An offered add-on (ratings drive the offer rule).
  Map<String, Object?> addon() => {..._base(), 'ratings': game.ratingCount};

  /// A "Choose match" candidate.
  Map<String, Object?> match() => {
    ..._base(),
    if (game.platforms.isNotEmpty)
      'platforms': [for (final p in game.platforms) p.short],
    'gameType': game.type.token,
    if (game.coverImageId != null)
      'cover': {'provider': 'igdb', 'id': game.coverImageId},
  };

  Map<String, Object?> _base() => {
    'id': '${game.id}',
    'name': game.name,
    if (game.released != null) 'released': game.released!.text,
  };

  String? get _label {
    final t = game.versionTitle?.trim();
    if (t == null || t.isEmpty) return null;
    return t.length <= 40 ? t : t.substring(0, 40);
  }
}

/// Facts for one linked game.
class CatalogFacts {
  CatalogFacts(
    this.game, {
    this.remakeOf,
    this.versions = const [],
    this.addons = const [],
    int? ratings,
  }) : ratings = ratings ?? game.ratingCount;
  final CatalogGame game;
  final CatalogGame? remakeOf;
  final List<CatalogGame> versions, addons;

  /// What "Hidden by filter" goes by ([catalogRatings]).
  final int ratings;

  /// Values for the automatic layer (absent = no value).
  Map<String, Object?> toAuto() => {
    'ids': {'igdb': '${game.id}'},
    if (game.released != null) 'released': game.released!.text,
    if (game.platforms.isNotEmpty)
      'platforms': [for (final p in game.platforms) p.name],
    if (game.genres.isNotEmpty) 'genres': game.genres,
    if (game.developers.isNotEmpty) 'developers': game.developers,
    if (game.publishers.isNotEmpty) 'publishers': game.publishers,
    'gameType': game.type.token,
    if (remakeOf != null)
      'remakeOf': {'provider': 'igdb', 'id': '${remakeOf!.id}'},
    if (versions.isNotEmpty)
      'versions': [for (final v in versions.take(50)) CatalogRef(v).version()],
    if (addons.isNotEmpty)
      'addons': [for (final a in addons.take(200)) CatalogRef(a).addon()],
    'igdbRatings': ratings,
    if (game.coverImageId != null)
      'cover': {'provider': 'igdb', 'id': game.coverImageId},
  };

  /// Builds facts for [game] from the related games fetched with it.
  /// [related] holds versions, add-ons, version children and originals.
  static CatalogFacts build(
    CatalogGame game,
    Map<int, CatalogGame> related, {
    required DateTime now,
  }) {
    CatalogGame? original;
    if (game.type == CatalogGameType.remake) {
      for (final r in related.values) {
        if (r.remakes.contains(game.id)) original = r;
      }
      original ??= game.parentGame == null ? null : related[game.parentGame];
    }
    final versionIds = <int>{
      ...game.remasters,
      ...game.ports,
      ...game.expandedGames,
      for (final r in related.values)
        if (r.versionParent == game.id) r.id,
    };
    final versions = [
      for (final id in versionIds)
        if (related[id] case final v? when !v.cancelled) v,
    ]..sort(catalogReleaseOrder);
    final addons = [
      for (final id in game.dlcs)
        if (related[id] case final a? when catalogOffersAddon(a, now)) a,
    ]..sort(catalogReleaseOrder);
    return CatalogFacts(
      game,
      remakeOf: original,
      versions: versions,
      addons: addons,
      ratings: catalogRatings(game, related, now),
    );
  }
}

/// The catalogue's change to an entry's automatic layer.
class CatalogAutoDiff {
  const CatalogAutoDiff(this.set, this.remove);

  /// Fields to write (for `ids`, only `{igdb: …}`).
  final Map<String, Object?> set;

  /// Catalogue-owned fields to clear (relink, or IGDB dropped the value).
  final Set<String> remove;
  bool get isEmpty => set.isEmpty && remove.isEmpty;
}

/// Compares the catalogue-owned part of [current] (the entry's automatic
/// layer) with [next]; other sources' fields and other ids are untouched.
/// An empty diff means nothing is written.
CatalogAutoDiff catalogAutoDiff(
  Map<String, Object?> current,
  Map<String, Object?> next, {
  List<String> fields = catalogOwnedFields,
  String idKey = 'igdb',
}) {
  final set = <String, Object?>{}, remove = <String>{};
  for (final f in fields) {
    if (f == 'ids') {
      final have = current['ids'] is Map
          ? (current['ids'] as Map)[idKey]
          : null;
      final want = next['ids'] is Map ? (next['ids'] as Map)[idKey] : null;
      if (want != null && have != want) set['ids'] = {idKey: want};
      continue;
    }
    final want = next[f];
    if (want == null) {
      if (current[f] != null) remove.add(f);
    } else if (!catalogJsonEquals(current[f], want)) {
      set[f] = want;
    }
  }
  return CatalogAutoDiff(set, remove);
}

/// Deep equality for JSON-shaped values (maps by key, lists by order,
/// numbers by value).
bool catalogJsonEquals(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !catalogJsonEquals(a[k], b[k])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!catalogJsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
