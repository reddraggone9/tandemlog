import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/catalog/catalog.dart';

import 'support/media_catalog_fake.dart';

/// Token, rate limit, retries, offline and batching of the IGDB client,
/// and the Add search, against the in-process fake (no network).
void main() {
  late FakeTime time;
  late FakeCatalogHttp http;
  late CatalogService service;

  setUp(() {
    time = FakeTime(catalogNow);
    http = FakeCatalogHttp(starfallWorld(), clock: time.call);
    service = fakeService(http, time);
  });

  test('the secret travels only in the token request body', () async {
    await service.igdb.query(
      'games',
      'fields name; where id = (101); limit 1;',
    );
    final token = http.requests.first;
    expect(token.url.host, 'id.twitch.tv');
    expect(token.url.query, isEmpty);
    expect(token.body, contains('client_secret=invented-secret'));
    for (final r in http.igdbRequests) {
      expect(r.url.toString(), isNot(contains('invented-secret')));
      expect(r.body, isNot(contains('invented-secret')));
      expect(r.headers.values.join(), isNot(contains('invented-secret')));
    }
    expect(CatalogKey('a', 'b').toString(), isNot(contains('b')));
  });

  test('one token for many requests; renewed once on 401', () async {
    for (var i = 0; i < 3; i++) {
      await service.igdb.query(
        'games',
        'fields name; where id = (101); limit 1;',
      );
    }
    expect(http.tokensIssued, 1);
    var rejectOnce = true;
    http.intercept = (r) {
      if (r.url.host == 'api.igdb.com' && rejectOnce) {
        rejectOnce = false;
        return const CatalogHttpResponse(401, []);
      }
      return null;
    };
    final rows = await service.igdb.query(
      'games',
      'fields name; where id = (101); limit 1;',
    );
    expect(rows.single['name'], 'Starfall');
    expect(http.tokensIssued, 2);
  });

  test('a wrong key is reported, not retried', () async {
    final bad = FakeCatalogHttp(starfallWorld(), clock: time.call);
    final tokens = TwitchTokenClient(
      bad,
      const CatalogKey('invented-client', 'wrong'),
    );
    final client = IgdbClient(bad, tokens, now: time.call, sleep: time.sleep);
    await expectLater(
      client.query('games', 'fields name; limit 1;'),
      throwsA(isA<CatalogKeyRejected>()),
    );
    expect(bad.requests, hasLength(1));
    final none = TwitchTokenClient(bad, const CatalogKey('', ''));
    await expectLater(none.token(), throwsA(isA<CatalogNoKey>()));
    expect(bad.requests, hasLength(1));
  });

  test('stays under 4 requests per second', () async {
    for (var i = 0; i < 9; i++) {
      await service.igdb.query(
        'games',
        'fields name; where id = (101); limit 1;',
      );
    }
    final at = [for (final r in http.igdbRequests) r.at];
    for (var i = 4; i < at.length; i++) {
      expect(
        at[i].difference(at[i - 4]),
        greaterThanOrEqualTo(const Duration(seconds: 1)),
      );
    }
  });

  test('concurrent callers are serialized and paced', () async {
    await Future.wait([
      for (var i = 0; i < 6; i++)
        service.igdb.query('games', 'fields name; where id = (101); limit 1;'),
    ]);
    final at = [for (final r in http.igdbRequests) r.at];
    for (var i = 1; i < at.length; i++) {
      expect(
        at[i].difference(at[i - 1]),
        greaterThanOrEqualTo(const Duration(milliseconds: 250)),
      );
    }
  });

  test(
    '429 honours Retry-After; 5xx backs off; gives up after 4 tries',
    () async {
      var failures = 2;
      http.intercept = (r) {
        if (r.url.host != 'api.igdb.com' || failures == 0) return null;
        failures--;
        return failures == 1
            ? const CatalogHttpResponse(429, [], headers: {'retry-after': '3'})
            : const CatalogHttpResponse(503, []);
      };
      final rows = await service.igdb.query(
        'games',
        'fields name; where id = (101); limit 1;',
      );
      expect(rows, hasLength(1));
      expect(time.sleeps, contains(const Duration(seconds: 3)));
      expect(time.sleeps, contains(const Duration(seconds: 1)));

      http.intercept = (r) => r.url.host == 'api.igdb.com'
          ? const CatalogHttpResponse(500, [])
          : null;
      final before = http.igdbRequests.length;
      await expectLater(
        service.igdb.query('games', 'fields name; limit 1;'),
        throwsA(isA<CatalogRequestFailed>()),
      );
      expect(http.igdbRequests.length - before, 4);
    },
  );

  test('a 400 is not retried', () async {
    http.intercept = (r) => r.url.host == 'api.igdb.com'
        ? CatalogHttpResponse(400, utf8.encode('Syntax Error'))
        : null;
    await expectLater(
      service.igdb.query('games', 'nonsense'),
      throwsA(isA<CatalogRequestFailed>()),
    );
    expect(http.igdbRequests, hasLength(1));
  });

  test('offline fails fast without retries', () async {
    http.offline = true;
    await expectLater(
      service.igdb.query('games', 'fields name; limit 1;'),
      throwsA(isA<CatalogOffline>()),
    );
    expect(http.requests, hasLength(1));
    expect(time.sleeps, isEmpty);
  });

  test('id lookups go in batches of 500', () async {
    await service.igdb.byIds('games', [
      for (var i = 1; i <= 1200; i++) i,
    ], 'name');
    expect(http.igdbRequests, hasLength(3));
  });

  test('only catalogue hosts over HTTPS', () {
    expect(
      () => checkCatalogUrl(Uri.parse('https://example.org/x')),
      throwsArgumentError,
    );
    expect(
      () => checkCatalogUrl(Uri.parse('http://api.igdb.com/v4/games')),
      throwsArgumentError,
    );
    checkCatalogUrl(
      Uri.parse(
        'https://images.igdb.com/igdb/image/upload/t_cover_small/a.jpg',
      ),
    );
    expect(
      () => IgdbClient(
        http,
        TwitchTokenClient(http, const CatalogKey('a', 'b')),
      ).query('../x', ''),
      throwsArgumentError,
    );
  });

  test('Apicalypse strings are escaped', () {
    expect(igdbString(r'Say "hi" \o/'), r'"Say \"hi\" \\o/"');
  });

  group('Add search', () {
    test(
      'same-name games first, main before versions; noise left out',
      () async {
        final r = (await service.search('Starfall'))!;
        expect(r.first.igdbId, 101);
        expect(r.first.exact, isTrue);
        expect(r.first.year, 2001);
        expect(r.first.platforms, ['LS']);
        expect(r.first.coverImageId, 'cosf101');
        final ids = [for (final x in r) x.igdbId];
        expect(ids.indexOf(152), greaterThan(ids.indexOf(101)));
        expect(ids, isNot(contains(105))); // bundle
        expect(ids, isNot(contains(107))); // mod
        expect(ids, isNot(contains(202))); // pack
        expect(ids, isNot(contains(108))); // cancelled
        final reborn = r.firstWhere((x) => x.igdbId == 181);
        expect(reborn.typeLabel, 'Remake');
        expect(r.firstWhere((x) => x.igdbId == 151).typeLabel, 'Remaster');
        expect(r.firstWhere((x) => x.igdbId == 151).link.igdbId, 101);
        expect(http.igdbRequests, hasLength(2));
      },
    );

    test('a newer search supersedes an older one', () async {
      final first = service.search('Star');
      final second = service.search('Starfall II');
      expect(await first, isNull);
      expect((await second)!.first.igdbId, 102);
    });

    test('one letter searches nothing', () async {
      expect(await service.search('S'), isEmpty);
      expect(http.requests, isEmpty);
    });
  });

  test('matchMany batches exact names, then searches the rest', () async {
    final r = await service.matchMany([
      (title: 'Starfall II', year: null),
      (title: 'Moonwell', year: 2021),
      (title: 'Echo Garden', year: null),
      (title: 'Never Made', year: null),
    ]);
    expect(r['Starfall II']!.game!.id, 102);
    expect(r['Moonwell']!.game!.id, 302);
    expect(r['Echo Garden']!.isAmbiguous, isTrue);
    expect(r['Never Made']!.isConfident, isFalse);
    // 1 batched exact-name request + 2 searches for the unresolved.
    expect(http.igdbRequests, hasLength(3));
  });
}
