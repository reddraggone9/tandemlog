import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/catalog/catalog.dart';
import 'package:tandemlog/media/media_episode_guide.dart';

// Seasons and episodes for an unfolded show (design/media.md §11 "Unfolding
// a show"), read from an invented TMDB.

class _Tmdb implements CatalogHttp {
  final paths = <String>[];
  bool offline = false;

  @override
  void close() {}

  @override
  Future<CatalogHttpResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    if (offline) throw const CatalogOffline('no route');
    paths.add(url.path);
    final Object json = url.path.endsWith('/season/1')
        ? {
            'episodes': [
              {'episode_number': 2, 'name': 'Low Tide'},
              {
                'episode_number': 1,
                'name': 'High Tide',
                'air_date': '2020-01-05',
              },
            ],
          }
        : {
            'id': 7,
            'name': 'Kelp Street',
            'seasons': [
              {'season_number': 0, 'episode_count': 3},
              {
                'season_number': 1,
                'episode_count': 2,
                'air_date': '2020-01-05',
              },
              {'season_number': 2, 'episode_count': 0},
            ],
          };
    return CatalogHttpResponse(200, utf8.encode(jsonEncode(json)));
  }
}

void main() {
  late Directory root;
  setUp(
    () async => root = await Directory.systemTemp.createTemp('media-guide-'),
  );
  tearDown(() => root.delete(recursive: true));

  test('one request each, kept for a week and shown offline', () async {
    final http = _Tmdb();
    var now = DateTime(2026, 12, 22);
    MediaEpisodeGuide guide({bool key = true}) => MediaEpisodeGuide(
      root,
      () => key ? TmdbService(TmdbClient(http, 'invented')) : null,
      now: () => now,
    );
    final first = guide();
    final seasons = (await first.seasons(7))!;
    expect(
      [for (final s in seasons) (s.number, s.episodes)],
      [(1, 2), (0, 3)],
      reason: 'specials last; a season with no episodes yet left out',
    );
    final episodes = (await first.episodes(7, 1))!;
    expect(
      [for (final e in episodes) (e.number, e.name, e.released)],
      [(1, 'High Tide', '2020-01-05'), (2, 'Low Tide', null)],
    );
    expect(http.paths, hasLength(2));

    // A new session reads its file; a week later it asks again.
    now = DateTime(2026, 12, 25);
    expect(await guide().episodes(7, 1), hasLength(2));
    expect(http.paths, hasLength(2));
    now = DateTime(2026, 12, 30);
    expect(await guide().episodes(7, 1), hasLength(2));
    expect(http.paths, hasLength(3));

    // Offline, or with the key gone, what is kept shows, however old.
    now = DateTime(2027, 3);
    http.offline = true;
    expect(await guide().seasons(7), hasLength(2));
    expect(await guide(key: false).seasons(7), hasLength(2));
    expect(await guide().seasons(8), isNull);
  });

  test('a damaged file is read again', () async {
    await File('${root.path}/tv-7.json').writeAsString('{"seasons":');
    final guide = MediaEpisodeGuide(
      root,
      () => TmdbService(TmdbClient(_Tmdb(), 'invented')),
    );
    expect(await guide.seasons(7), hasLength(2));
  });
}
