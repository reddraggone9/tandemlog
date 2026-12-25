/// IGDB game as the catalogue uses it. Parsing is lenient: a field IGDB
/// leaves out reads as empty, an unexpected shape is ignored.
library;

/// IGDB `game_type` ids (formerly `category`).
enum CatalogGameType {
  main(0, 'main'),
  dlc(1, 'dlc'),
  expansion(2, 'expansion'),
  bundle(3, 'bundle'),
  standaloneExpansion(4, 'standaloneExpansion'),
  mod(5, 'mod'),
  episode(6, 'episode'),
  season(7, 'season'),
  remake(8, 'remake'),
  remaster(9, 'remaster'),
  expandedGame(10, 'expandedGame'),
  port(11, 'port'),
  fork(12, 'fork'),
  pack(13, 'pack'),
  update(14, 'update');

  const CatalogGameType(this.igdb, this.token);
  final int igdb;

  /// Stable token stored in the automatic `gameType` field.
  final String token;

  static CatalogGameType fromIgdb(Object? v) {
    final id = v is int ? v : (v is Map ? v['id'] : null);
    for (final t in values) {
      if (t.igdb == id) return t;
    }
    return main;
  }

  static CatalogGameType? fromToken(String? token) {
    for (final t in values) {
      if (t.token == token) return t;
    }
    return null;
  }

  /// Short label for Add results and the entry page; null for a main game.
  String? get label => switch (this) {
    main || fork => null,
    dlc => 'DLC',
    expansion => 'Expansion',
    bundle => 'Bundle',
    standaloneExpansion => 'Standalone expansion',
    mod => 'Mod',
    episode => 'Episode',
    season => 'Season',
    remake => 'Remake',
    remaster => 'Remaster',
    expandedGame => 'Expanded edition',
    port => 'Port',
    pack => 'Pack',
    update => 'Update',
  };

  /// Re-releases that fold into the game they re-release (a version).
  bool get isVersion =>
      this == remaster || this == port || this == expandedGame;

  /// Never shown anywhere: bundles, packs, mods, updates.
  bool get isNeverShown =>
      this == bundle || this == pack || this == mod || this == update;
}

/// Release date with its real precision (IGDB stores a year-only date as
/// 31 December; `date_format` says which parts are real).
class CatalogDate implements Comparable<CatalogDate> {
  const CatalogDate(this.year, [this.month, this.day]);
  final int year;
  final int? month, day;

  /// YYYY, YYYY-MM or YYYY-MM-DD, the Media layer's date shape.
  String get text {
    String two(int v) => v.toString().padLeft(2, '0');
    if (month == null) return '$year';
    if (day == null) return '$year-${two(month!)}';
    return '$year-${two(month!)}-${two(day!)}';
  }

  /// Latest moment the date can mean (a year counts as its last day).
  DateTime get latest => day != null
      ? DateTime.utc(year, month!, day!)
      : month != null
      ? DateTime.utc(year, month! + 1, 0)
      : DateTime.utc(year, 12, 31);

  /// Earliest moment the date can mean.
  DateTime get earliest => DateTime.utc(year, month ?? 1, day ?? 1);

  @override
  int compareTo(CatalogDate other) {
    final c = year.compareTo(other.year);
    if (c != 0) return c;
    final m = (month ?? 0).compareTo(other.month ?? 0);
    if (m != 0) return m;
    return (day ?? 0).compareTo(other.day ?? 0);
  }

  @override
  bool operator ==(Object other) =>
      other is CatalogDate && compareTo(other) == 0;
  @override
  int get hashCode => Object.hash(year, month, day);
  @override
  String toString() => text;
}

class CatalogPlatform {
  const CatalogPlatform(this.id, this.name, this.abbreviation);
  final int id;
  final String name;
  final String? abbreviation;
  String get short => abbreviation ?? name;
}

/// IGDB platform ids of phones and browsers.
const catalogMobilePlatforms = {34, 39, 55, 73, 74, 82, 405};

/// The phone platforms a game can still be put on today: Android and iOS. The
/// others (Java phones, BlackBerry, Windows Phone, Windows Mobile) have no
/// store left, and what ran only in a browser has mostly gone with Flash.
const catalogLivePhonePlatforms = {34, 39};

class CatalogGame {
  CatalogGame({
    required this.id,
    required this.name,
    this.type = CatalogGameType.main,
    this.status,
    this.released,
    this.closed,
    this.platforms = const [],
    this.genres = const [],
    this.developers = const [],
    this.publishers = const [],
    this.collections = const [],
    this.franchises = const [],
    this.parentGame,
    this.versionParent,
    this.versionTitle,
    this.remakes = const [],
    this.remasters = const [],
    this.ports = const [],
    this.expandedGames = const [],
    this.dlcs = const [],
    this.expansions = const [],
    this.standaloneExpansions = const [],
    this.ratingCount = 0,
    this.coverImageId,
    this.alternativeNames = const [],
  });

  final int id;
  final String name;
  final CatalogGameType type;

  /// IGDB `game_status`: 0 released, 2 alpha, 3 beta, 4 early access,
  /// 5 offline, 6 cancelled, 7 rumoured, 8 delisted.
  final int? status;
  final CatalogDate? released;

  /// The day it was over on the last of its platforms, when IGDB's release
  /// records end on every one ("Offline" or "Cancelled"). May lie
  /// ahead (an announced end). IGDB often leaves [status] empty on such a game.
  final CatalogDate? closed;
  final List<CatalogPlatform> platforms;
  final List<String> genres, developers, publishers;
  final List<int> collections, franchises;
  final int? parentGame, versionParent;
  final String? versionTitle;
  final List<int> remakes, remasters, ports, expandedGames;
  final List<int> dlcs, expansions, standaloneExpansions;

  /// IGDB `total_rating_count` (users + critics): the popularity measure
  /// behind the DLC and spin-off rules.
  final int ratingCount;
  final String? coverImageId;
  final List<String> alternativeNames;

  bool get cancelled => status == 6 || status == 7;

  /// A re-release that folds into another game: a version type, or an
  /// edition IGDB links with `version_parent`.
  bool get isVersion => type.isVersion || versionParent != null;

  /// The game a version re-releases, when IGDB says.
  int? get versionOf => versionParent ?? (type.isVersion ? parentGame : null);

  bool get mobileOnly =>
      platforms.isNotEmpty &&
      platforms.every((p) => catalogMobilePlatforms.contains(p.id));

  /// A phone or browser game nobody can start any more: shut down, taken out
  /// of the stores, or made only for phones without a store or for browsers.
  /// Such a game stays out of the lists unless a person has it.
  bool goneFromPhones(DateTime now) =>
      mobileOnly &&
      (status == 5 ||
          status == 8 ||
          (closed != null && closed!.latest.isBefore(now)) ||
          !platforms.any((p) => catalogLivePhonePlatforms.contains(p.id)));

  bool releasedBy(DateTime now) {
    final r = released;
    return r != null && !r.earliest.isAfter(now) && status != 6;
  }

  static CatalogGame? parse(Map<String, Object?> j) {
    final id = j['id'], name = j['name'];
    if (id is! int || name is! String || name.trim().isEmpty) return null;
    final devs = <String>[], pubs = <String>[];
    for (final ic in _maps(j['involved_companies'])) {
      final company = ic['company'];
      final n = company is Map ? company['name'] : null;
      if (n is! String || n.isEmpty) continue;
      if (ic['developer'] == true && !devs.contains(n)) devs.add(n);
      if (ic['publisher'] == true && !pubs.contains(n)) pubs.add(n);
    }
    final franchises = _ids(j['franchises']);
    final main = _id(j['franchise']);
    if (main != null && !franchises.contains(main)) franchises.insert(0, main);
    return CatalogGame(
      id: id,
      name: name.trim(),
      type: CatalogGameType.fromIgdb(j['game_type'] ?? j['category']),
      status: _id(j['game_status'] ?? j['status']),
      released: _released(j),
      closed: _closed(j),
      platforms: [
        for (final p in _maps(j['platforms']))
          if (p['id'] is int && p['name'] is String)
            CatalogPlatform(
              p['id'] as int,
              p['name'] as String,
              p['abbreviation'] is String ? p['abbreviation'] as String : null,
            ),
      ],
      genres: _names(j['genres']),
      developers: devs,
      publishers: pubs,
      collections: _ids(j['collections']),
      franchises: franchises,
      parentGame: _id(j['parent_game']),
      versionParent: _id(j['version_parent']),
      versionTitle: j['version_title'] is String
          ? j['version_title'] as String
          : null,
      remakes: _ids(j['remakes']),
      remasters: _ids(j['remasters']),
      ports: _ids(j['ports']),
      expandedGames: _ids(j['expanded_games']),
      dlcs: _ids(j['dlcs']),
      expansions: _ids(j['expansions']),
      standaloneExpansions: _ids(j['standalone_expansions']),
      ratingCount: (j['total_rating_count'] is num)
          ? (j['total_rating_count'] as num).toInt()
          : 0,
      coverImageId: _coverId(j['cover']),
      alternativeNames: _names(j['alternative_names']),
    );
  }
}

/// Every field the catalogue reads for a game, nested where it saves a
/// request (`platforms.name`, `cover.image_id`, companies).
const catalogGameFields =
    'name,game_type,game_status,first_release_date,'
    'release_dates.date,release_dates.date_format,release_dates.category,'
    'release_dates.y,release_dates.m,release_dates.platform,'
    'release_dates.status,release_dates.release_region,'
    'platforms.name,platforms.abbreviation,genres.name,'
    'involved_companies.company.name,involved_companies.developer,'
    'involved_companies.publisher,collections,franchise,franchises,'
    'parent_game,version_parent,version_title,remakes,remasters,ports,'
    'expanded_games,dlcs,expansions,standalone_expansions,'
    'total_rating_count,cover.image_id,alternative_names.name';

/// Enough for a search row, a version or an add-on.
const catalogBriefFields =
    'name,game_type,game_status,first_release_date,'
    'release_dates.date,release_dates.date_format,release_dates.category,'
    'release_dates.y,release_dates.m,release_dates.platform,'
    'release_dates.status,release_dates.release_region,'
    'platforms.name,platforms.abbreviation,parent_game,version_parent,'
    'version_title,collections,franchise,franchises,total_rating_count,'
    'cover.image_id,alternative_names.name';

int? _id(Object? v) =>
    v is int ? v : (v is Map && v['id'] is int ? v['id'] as int : null);

List<int> _ids(Object? v) => [
  if (v is List)
    for (final x in v)
      if (_id(x) != null) _id(x)!,
];

Iterable<Map<String, Object?>> _maps(Object? v) sync* {
  if (v is! List) return;
  for (final x in v) {
    if (x is Map) yield x.cast<String, Object?>();
  }
}

List<String> _names(Object? v) {
  final out = <String>[];
  for (final m in _maps(v)) {
    final n = m['name'];
    if (n is String && n.trim().isNotEmpty && !out.contains(n.trim())) {
      out.add(n.trim());
    }
  }
  return out;
}

String? _coverId(Object? v) {
  final id = v is Map ? v['image_id'] : null;
  return id is String && RegExp(r'^[a-z0-9_]{1,64}$').hasMatch(id) ? id : null;
}

/// [CatalogGame.closed] from the release records: `status` 4 Offline,
/// 5 Cancelled. An end in one region closes that region, a worldwide one all
/// of them; records without a date say nothing.
CatalogDate? _closed(Map<String, Object?> j) {
  const worldwide = 8;
  final platforms = {for (final p in _maps(j['platforms'])) ?_id(p['id'])};
  final records =
      [
        for (final r in _maps(j['release_dates']))
          if ((_id(r['platform']), r['date']) case (
            final int platform,
            final int date,
          ))
            (
              platform: platform,
              date: date,
              region: _id(r['release_region']) ?? worldwide,
              ends: const {4, 5}.contains(_id(r['status'])),
            ),
      ]..sort((a, b) {
        final c = a.date.compareTo(b.date);
        // On the same day the release comes last: the game counts as open.
        return c != 0 ? c : (a.ends ? 0 : 1) - (b.ends ? 0 : 1);
      });
  int? last;
  for (final p in platforms) {
    final open = <int>{};
    int? end;
    for (final r in records.where((r) => r.platform == p)) {
      if (!r.ends) {
        open.add(r.region);
        end = null;
        continue;
      }
      r.region == worldwide ? open.clear() : open.remove(r.region);
      if (open.isEmpty) end ??= r.date;
    }
    if (end == null) return null;
    if (last == null || end > last) last = end;
  }
  if (last == null) return null;
  final d = DateTime.fromMillisecondsSinceEpoch(last * 1000, isUtc: true);
  return CatalogDate(d.year, d.month, d.day);
}

/// Earliest release with its precision. `date_format`/`category`:
/// 0 full date, 1 month, 2 year, 3-6 quarter (year kept), 7 TBD.
CatalogDate? _released(Map<String, Object?> j) {
  CatalogDate? best;
  for (final r in _maps(j['release_dates'])) {
    final format = _id(r['date_format']) ?? _id(r['category']) ?? 0;
    if (format == 7) continue;
    final date = r['date'];
    DateTime? d;
    if (date is int) {
      d = DateTime.fromMillisecondsSinceEpoch(date * 1000, isUtc: true);
    }
    final y = r['y'] is int ? r['y'] as int : d?.year;
    if (y == null) continue;
    final m = r['m'] is int ? r['m'] as int : d?.month;
    final c = switch (format) {
      0 when d != null => CatalogDate(d.year, d.month, d.day),
      1 when m != null => CatalogDate(y, m),
      _ => CatalogDate(y),
    };
    // Smallest latest moment: a full date beats a year-only record of the
    // same year, an earlier year beats both.
    if (best == null || c.latest.isBefore(best.latest)) best = c;
  }
  if (best != null) return best;
  final first = j['first_release_date'];
  if (first is int) {
    final d = DateTime.fromMillisecondsSinceEpoch(first * 1000, isUtc: true);
    return CatalogDate(d.year, d.month, d.day);
  }
  return null;
}
