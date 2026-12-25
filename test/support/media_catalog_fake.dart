// Invented IGDB-shaped data and an in-process fake of the Twitch token
// endpoint, the IGDB API and the image CDN. No network in tests; every
// title, id and company here is made up.
import 'dart:convert';

import 'package:tandemlog/media/catalog/catalog.dart';

/// Fixed "now" for the catalogue tests.
final catalogNow = DateTime.utc(2026, 12, 10, 12);

int _ts(int y, [int m = 1, int d = 1]) =>
    DateTime.utc(y, m, d).millisecondsSinceEpoch ~/ 1000;

Map<String, Object?> _platform(int id, String name, [String? abbr]) => {
  'id': id,
  'name': name,
  'abbreviation': ?abbr,
};

final _console = _platform(9801, 'Lumen Station', 'LS');
final _console2 = _platform(9802, 'Lumen Station 2', 'LS2');
final _handheld = _platform(9803, 'Pocket Lumen', 'PL');
final _phone = _platform(34, 'Android');
final _iphone = _platform(39, 'iOS');
final _javaPhone = _platform(55, 'Legacy Mobile Device');
final _browser = _platform(82, 'Web browser');

/// One IGDB release record; [status] 6 full release, 4 offline, 5 cancelled;
/// [region] 8 worldwide, 5 Japan.
Map<String, Object?> release(
  int platform,
  int date,
  int status, {
  int? region,
}) => {
  'id': date + platform + status,
  'platform': platform,
  'date': date,
  'date_format': 0,
  'status': status,
  'release_region': ?region,
};

Map<String, Object?> game(
  int id,
  String name, {
  int type = 0,
  int? status,
  int? released,
  List<Map<String, Object?>>? platforms,
  int ratings = 0,
  List<int> collections = const [],
  List<int> franchises = const [],
  int? parent,
  int? versionParent,
  String? versionTitle,
  List<int> remakes = const [],
  List<int> remasters = const [],
  List<int> ports = const [],
  List<int> dlcs = const [],
  List<int> expansions = const [],
  String? cover,
  List<String> alt = const [],
  List<Map<String, Object?>>? releaseDates,
  String developer = 'Brightmoth Works',
}) => {
  'id': id,
  'name': name,
  'game_type': type,
  'game_status': ?status,
  'first_release_date': ?released,
  'release_dates': ?releaseDates,
  'platforms': platforms ?? [_console],
  'genres': [
    {'id': 31, 'name': 'Adventure'},
  ],
  'involved_companies': [
    {
      'id': id * 10,
      'company': {'id': 7001, 'name': developer},
      'developer': true,
      'publisher': false,
    },
    {
      'id': id * 10 + 1,
      'company': {'id': 7002, 'name': 'Paper Kite Publishing'},
      'developer': false,
      'publisher': true,
    },
  ],
  if (collections.isNotEmpty) 'collections': collections,
  if (franchises.isNotEmpty) 'franchises': franchises,
  'parent_game': ?parent,
  'version_parent': ?versionParent,
  'version_title': ?versionTitle,
  if (remakes.isNotEmpty) 'remakes': remakes,
  if (remasters.isNotEmpty) 'remasters': remasters,
  if (ports.isNotEmpty) 'ports': ports,
  if (dlcs.isNotEmpty) 'dlcs': dlcs,
  if (expansions.isNotEmpty) 'expansions': expansions,
  'total_rating_count': ratings,
  if (cover != null) 'cover': {'id': id + 50000, 'image_id': cover},
  if (alt.isNotEmpty)
    'alternative_names': [
      for (final a in alt) {'id': id * 7, 'name': a},
    ],
};

/// The invented "Starfall" series (collection 9001, franchise 9101) plus a
/// few unrelated games.
List<Map<String, Object?>> starfallWorld() => [
  game(
    101,
    'Starfall',
    released: _ts(2001, 3, 14),
    ratings: 150,
    collections: [9001],
    franchises: [9101],
    remasters: [151],
    remakes: [181],
    cover: 'cosf101',
  ),
  game(
    151,
    'Starfall HD',
    type: 9,
    released: _ts(2014, 5, 2),
    ratings: 40,
    collections: [9001],
    parent: 101,
    platforms: [_console2],
    cover: 'cosf151',
  ),
  game(
    152,
    'Starfall',
    released: _ts(2019, 8, 1),
    versionParent: 101,
    versionTitle: 'Pocket Edition',
    platforms: [_handheld],
    ratings: 3,
    collections: [9001],
  ),
  game(
    181,
    'Starfall Reborn',
    type: 8,
    released: _ts(2024, 10, 3),
    ratings: 80,
    collections: [9001],
    franchises: [9101],
    parent: 101,
    cover: 'cosf181',
  ),
  game(
    102,
    'Starfall II',
    released: _ts(2004, 11, 20),
    ratings: 90,
    collections: [9001],
    franchises: [9101],
    dlcs: [201, 202, 203, 204],
    expansions: [211],
    cover: 'cosf102',
    alt: ['Starfall 2'],
  ),
  game(
    201,
    'Starfall II: Crimson Tide',
    type: 1,
    released: _ts(2005, 6, 1),
    ratings: 15,
    parent: 102,
  ),
  game(
    202,
    'Starfall II: Hat Pack',
    type: 13,
    released: _ts(2005, 2, 1),
    ratings: 1,
    parent: 102,
  ),
  game(
    203,
    'Starfall II: Bonus Costume',
    type: 1,
    released: _ts(2005, 2, 1),
    ratings: 2,
    parent: 102,
  ),
  game(
    204,
    'Starfall II: Fresh Chapter',
    type: 1,
    released: _ts(2026, 11, 10),
    ratings: 0,
    parent: 102,
  ),
  game(
    211,
    'Starfall II: Beyond',
    type: 2,
    released: _ts(2006, 4, 4),
    ratings: 40,
    collections: [9001],
    parent: 102,
  ),
  game(
    103,
    'Starfall Tactics',
    released: _ts(2009, 9, 9),
    ratings: 5,
    collections: [9001],
  ),
  game(
    104,
    'Starfall Party',
    released: _ts(2016, 1, 1),
    ratings: 30,
    collections: [9001],
    platforms: [_phone],
  ),
  game(
    105,
    'Starfall Collection',
    type: 3,
    released: _ts(2015),
    ratings: 9,
    collections: [9001],
  ),
  game(
    107,
    'Starfall Kart Mod',
    type: 5,
    released: _ts(2012),
    collections: [9001],
  ),
  game(108, 'Starfall Online', status: 6, ratings: 2, collections: [9001]),
  game(
    106,
    'Starfall III',
    status: 2,
    ratings: 3,
    collections: [9001],
    franchises: [9101],
    releaseDates: [
      {'id': 1, 'date': _ts(2027, 12, 31), 'date_format': 2, 'y': 2027},
    ],
    released: _ts(2027, 12, 31),
  ),
  game(
    109,
    'Starfall Gaiden',
    released: _ts(2010, 2, 2),
    ratings: 4,
    collections: [9001],
  ),
  game(
    110,
    'Lumen All-Stars Brawl',
    released: _ts(2018, 7, 7),
    ratings: 200,
    franchises: [9101, 9102, 9103],
  ),
  // Unrelated games for matching.
  game(301, 'Moonwell', released: _ts(1999), ratings: 60),
  game(302, 'Moonwell', released: _ts(2021), ratings: 25, type: 8),
  game(303, 'Echo Garden', released: _ts(2011), ratings: 10),
  game(
    304,
    'Echo Garden',
    released: _ts(2011),
    ratings: 12,
    developer: 'Other Studio',
  ),
  game(305, 'Tidebound', released: _ts(2015), ratings: 300),
  game(306, 'Tidebound', released: _ts(2016), ratings: 4),
];

/// The invented "Lanternpond" series (collection 9201): a console game and
/// phone and browser games, some of them gone.
List<Map<String, Object?>> lanternpondWorld() => [
  game(
    401,
    'Lanternpond',
    released: _ts(2008, 5, 1),
    ratings: 90,
    collections: [9201],
  ),
  // Shut down, with an edition that still runs.
  game(
    402,
    'Lanternpond Pocket',
    status: 5,
    released: _ts(2015, 4, 9),
    ratings: 52,
    collections: [9201],
    platforms: [_phone, _iphone],
  ),
  game(
    403,
    'Lanternpond Pocket Complete',
    type: 10,
    released: _ts(2022, 3, 17),
    ratings: 7,
    collections: [9201],
    parent: 402,
    platforms: [_phone, _iphone],
  ),
  // Still running; the second has few ratings.
  game(
    404,
    'Lanternpond Heroes',
    released: _ts(2018, 2, 2),
    ratings: 60,
    collections: [9201],
    platforms: [_phone],
  ),
  game(
    405,
    'Lanternpond Dice',
    released: _ts(2016, 2, 2),
    ratings: 2,
    collections: [9201],
    platforms: [_iphone],
  ),
  // Gone, each by another sign.
  game(
    406,
    'Lanternpond Circuit',
    ratings: 33,
    collections: [9201],
    platforms: [_phone, _iphone],
    releaseDates: [
      release(34, _ts(2020, 2, 11), 6),
      release(34, _ts(2026, 8, 14), 4),
      release(39, _ts(2026, 8, 14), 4),
      release(39, _ts(2020, 2, 11), 6),
    ],
  ),
  game(
    407,
    'Lanternpond Blocks',
    status: 8,
    released: _ts(2013, 1, 22),
    ratings: 28,
    collections: [9201],
    platforms: [_phone],
  ),
  game(
    408,
    'Lanternpond Mobile',
    released: _ts(2005),
    ratings: 25,
    collections: [9201],
    platforms: [_javaPhone],
  ),
  game(
    409,
    'Lanternpond Puzzle Page',
    ratings: 0,
    collections: [9201],
    platforms: [_browser],
  ),
  // A console game with its servers off is none of this rule's business.
  game(
    410,
    'Lanternpond Online',
    status: 5,
    released: _ts(2012, 3, 3),
    ratings: 40,
    collections: [9201],
  ),
];

/// One request the fake saw.
class FakeRequest {
  FakeRequest(this.method, this.url, this.headers, this.body, this.at);
  final String method;
  final Uri url;
  final Map<String, String> headers;
  final String body;
  final DateTime at;
}

typedef FakeOverride = CatalogHttpResponse? Function(FakeRequest r);

/// Fake Twitch + IGDB + image CDN. Understands the Apicalypse subset the
/// catalogue sends.
class FakeCatalogHttp implements CatalogHttp {
  FakeCatalogHttp(
    List<Map<String, Object?>> games, {
    this.clock,
    this.clientId = 'invented-client',
    this.secret = 'invented-secret',
  }) : games = {for (final g in games) g['id'] as int: g};

  final Map<int, Map<String, Object?>> games;
  final List<Map<String, Object?>> collections = [
    {'id': 9001, 'name': 'Starfall'},
    {'id': 9002, 'name': 'Starfall Legends'},
    {'id': 9201, 'name': 'Lanternpond'},
  ];
  final List<Map<String, Object?>> franchises = [
    {'id': 9101, 'name': 'Starfall'},
    {'id': 9102, 'name': 'Lumen'},
    {'id': 9103, 'name': 'Brawlers'},
  ];
  final List<Map<String, Object?>> companies = [
    {'id': 7001, 'name': 'Brightmoth Works'},
  ];
  final DateTime Function()? clock;
  final String clientId, secret;
  final List<FakeRequest> requests = [];
  FakeOverride? intercept;
  bool offline = false;
  int tokensIssued = 0;
  final Map<String, List<int>> images = {};

  List<FakeRequest> get igdbRequests => [
    for (final r in requests)
      if (r.url.host == 'api.igdb.com') r,
  ];

  @override
  Future<CatalogHttpResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    checkCatalogUrl(url);
    final r = FakeRequest(
      method,
      url,
      headers,
      body == null ? '' : utf8.decode(body),
      (clock ?? DateTime.now)(),
    );
    requests.add(r);
    if (offline) throw const CatalogOffline('fake offline');
    final o = intercept?.call(r);
    if (o != null) return o;
    if (url.host == 'id.twitch.tv') return _token(r);
    if (url.host == 'images.igdb.com') {
      final name = url.pathSegments.last.replaceAll('.jpg', '');
      final bytes = images[name];
      return bytes == null
          ? const CatalogHttpResponse(404, [])
          : CatalogHttpResponse(200, bytes);
    }
    if (headers['authorization'] != 'Bearer token-$tokensIssued' ||
        headers['client-id'] != clientId) {
      return const CatalogHttpResponse(401, []);
    }
    final endpoint = url.pathSegments.last;
    return _json(_query(endpoint, r.body));
  }

  CatalogHttpResponse _token(FakeRequest r) {
    final form = Uri.splitQueryString(r.body);
    if (form['client_id'] != clientId || form['client_secret'] != secret) {
      return const CatalogHttpResponse(400, []);
    }
    tokensIssued++;
    return _json({
      'access_token': 'token-$tokensIssued',
      'expires_in': 4800000,
    });
  }

  static CatalogHttpResponse _json(Object o) =>
      CatalogHttpResponse(200, utf8.encode(jsonEncode(o)));

  List<Map<String, Object?>> _query(String endpoint, String body) {
    final search = RegExp(r'search "((?:[^"\\]|\\.)*)";').firstMatch(body);
    final where = RegExp(r'where (.*?);').firstMatch(body)?.group(1);
    final limit = int.parse(
      RegExp(r'limit (\d+);').firstMatch(body)?.group(1) ?? '10',
    );
    final offset = int.parse(
      RegExp(r'offset (\d+);').firstMatch(body)?.group(1) ?? '0',
    );
    final List<Map<String, Object?>> rows = switch (endpoint) {
      'games' => games.values.toList(),
      'collections' => collections,
      'franchises' => franchises,
      'companies' => companies,
      'involved_companies' => [
        for (final g in games.values)
          for (final ic in (g['involved_companies'] as List).cast<Map>())
            {
              'id': ic['id'],
              'game': g['id'],
              'company': (ic['company'] as Map)['id'],
              'developer': ic['developer'],
            },
      ],
      _ => throw StateError('endpoint $endpoint'),
    };
    var out = rows.where((row) => where == null || _matches(row, where));
    if (search != null) {
      final q = _unescape(search.group(1)!).toLowerCase();
      out = out.where((g) => (g['name'] as String).toLowerCase().contains(q));
    }
    final list = out.toList();
    if (search == null) {
      list.sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));
    }
    return list.skip(offset).take(limit).toList();
  }

  static String _unescape(String s) =>
      s.replaceAll(r'\"', '"').replaceAll(r'\\', r'\');

  bool _matches(Map<String, Object?> row, String where) {
    for (final alt in where.split(' | ')) {
      if (alt.split(' & ').every((c) => _cond(row, c.trim()))) return true;
    }
    return false;
  }

  bool _cond(Map<String, Object?> row, String c) {
    final contains = RegExp(r'^(\w+) ~ \*"(.*)"\*$').firstMatch(c);
    if (contains != null) {
      return '${row[contains.group(1)]}'.toLowerCase().contains(
        _unescape(contains.group(2)!).toLowerCase(),
      );
    }
    final same = RegExp(r'^(\w+) ~ "(.*)"$').firstMatch(c);
    if (same != null) {
      return '${row[same.group(1)]}'.toLowerCase() ==
          _unescape(same.group(2)!).toLowerCase();
    }
    final inList = RegExp(r'^(\w+) (=|!=) \(([\d,]*)\)$').firstMatch(c);
    if (inList != null) {
      final ids = inList.group(3)!.split(',').map(int.parse).toSet();
      final v = row[inList.group(1)];
      final values = v is List
          ? v.cast<int>()
          : v == null
          ? const <int>[]
          : [v as int];
      final hit = values.any(ids.contains);
      return inList.group(2) == '=' ? hit : !hit;
    }
    final isTrue = RegExp(r'^(\w+) = true$').firstMatch(c);
    if (isTrue != null) return row[isTrue.group(1)] == true;
    throw StateError('fake cannot evaluate "$c"');
  }

  @override
  void close() {}
}

/// Fake clock + sleep: sleeping advances the clock.
class FakeTime {
  FakeTime(this.now);
  DateTime now;
  final List<Duration> sleeps = [];
  DateTime call() => now;
  Future<void> sleep(Duration d) async {
    sleeps.add(d);
    now = now.add(d);
  }
}

CatalogService fakeService(FakeCatalogHttp http, FakeTime time) {
  final tokens = TwitchTokenClient(
    http,
    CatalogKey(http.clientId, http.secret),
    now: time.call,
  );
  return CatalogService(
    IgdbClient(http, tokens, now: time.call, sleep: time.sleep),
    now: time.call,
  );
}
