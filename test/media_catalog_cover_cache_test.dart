import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/catalog/catalog.dart';

import 'support/media_catalog_fake.dart';

/// Per-device cover cache: keyless CDN, size cap, eviction, offline.
void main() {
  late Directory dir;
  late FakeTime time;
  late FakeCatalogHttp http;

  List<int> jpeg(int size) => [0xFF, 0xD8, 0xFF, ...List.filled(size - 3, 7)];

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('cover-cache');
    time = FakeTime(catalogNow);
    http = FakeCatalogHttp(const [], clock: time.call);
    for (final id in ['coa', 'cob', 'coc', 'cod']) {
      http.images[id] = jpeg(400);
    }
  });
  tearDown(() => dir.delete(recursive: true));

  CoverCache cache({int maxBytes = 50 * 1024 * 1024}) =>
      CoverCache(dir, http: http, maxBytes: maxBytes, now: time.call);

  test('downloads keyless from the CDN once, then serves from disk', () async {
    final c = cache();
    expect(c.cached('coa', CoverSize.small), isNull);
    final f = await c.get('coa', CoverSize.small);
    expect(f, isNotNull);
    expect(await f!.length(), 400);
    final r = http.requests.single;
    expect(
      r.url.toString(),
      'https://images.igdb.com/igdb/image/upload/t_cover_small/coa.jpg',
    );
    expect(r.headers, isEmpty); // no key, no token
    expect(c.cached('coa', CoverSize.small)!.path, f.path);
    await c.get('coa', CoverSize.small);
    expect(http.requests, hasLength(1));
    // A new process finds it on disk.
    expect(cache().cached('coa', CoverSize.small), isNotNull);
  });

  // Review 12-14: the first lookup listed and stat-ed the whole folder on
  // the UI thread (56 ms at 6,000 covers). Before the index is read a
  // lookup checks just its own file; the index loads without blocking.
  test('the first lookup does not read the whole folder', () async {
    for (var i = 0; i < 50; i++) {
      File('${dir.path}/t_cover_small_old$i.jpg').writeAsBytesSync(jpeg(100));
    }
    File('${dir.path}/t_cover_small_coa.jpg').writeAsBytesSync(jpeg(400));
    final c = cache();
    expect(c.cached('coa', CoverSize.small), isNotNull);
    expect(c.cached('cob', CoverSize.small), isNull);
    expect(c.indexed, isFalse);
    await c.ready;
    expect(c.indexed, isTrue);
    expect(c.sizeBytes, 50 * 100 + 400);
    expect(c.cached('coa', CoverSize.small), isNotNull);
  });

  test('parallel requests for one cover download it once', () async {
    final c = cache();
    await Future.wait([
      for (var i = 0; i < 5; i++) c.get('cob', CoverSize.big),
    ]);
    expect(http.requests, hasLength(1));
  });

  test('size-capped: least recently used covers are evicted', () async {
    final c = cache(maxBytes: 1000);
    await c.get('coa', CoverSize.small);
    time.now = time.now.add(const Duration(minutes: 1));
    await c.get('cob', CoverSize.small);
    time.now = time.now.add(const Duration(minutes: 1));
    c.cached('coa', CoverSize.small); // used again
    time.now = time.now.add(const Duration(minutes: 1));
    await c.get('coc', CoverSize.small);
    expect(c.sizeBytes, lessThanOrEqualTo(1000));
    expect(c.cached('cob', CoverSize.small), isNull);
    expect(c.cached('coa', CoverSize.small), isNotNull);
    expect(c.cached('coc', CoverSize.small), isNotNull);
  });

  test(
    'offline or missing: null (the title initial shows), retried later',
    () async {
      final c = cache();
      http.offline = true;
      expect(await c.get('coa', CoverSize.small), isNull);
      http.offline = false;
      expect(await c.get('coa', CoverSize.small), isNull); // not hammered
      expect(http.requests, hasLength(1));
      time.now = time.now.add(const Duration(minutes: 11));
      expect(await c.get('coa', CoverSize.small), isNotNull);
      expect(await c.get('nosuch', CoverSize.small), isNull);
    },
  );

  test('refuses non-images and unsafe ids', () async {
    http.images['bad'] = [1, 2, 3, 4, 5];
    final c = cache();
    expect(await c.get('bad', CoverSize.small), isNull);
    expect(await c.get('../x', CoverSize.small), isNull);
    expect(() => coverUrl('a/b', CoverSize.small), throwsArgumentError);
    expect(dir.listSync(), isEmpty);
  });

  // rc.12 (request 2026-12-20): Pokémon manga covers from the Bulbagarden
  // Archives, by file name, through MediaWiki's hashed thumbnail path.
  test('a Bulbagarden cover is a thumbnail of the archived file', () async {
    const file = 'Pokémon_Adventures_VIZ_volume_50.png';
    expect(
      coverUrl(file, CoverSize.small, provider: 'bulbagarden').toString(),
      'https://archives.bulbagarden.net/media/upload/thumb/0/0e/'
      'Pok%C3%A9mon_Adventures_VIZ_volume_50.png/'
      '185px-Pok%C3%A9mon_Adventures_VIZ_volume_50.png',
    );
    expect(
      coverUrl(file, CoverSize.big, provider: 'bulbagarden').path,
      endsWith('/500px-Pok%C3%A9mon_Adventures_VIZ_volume_50.png'),
    );
    for (final bad in [
      '../x.png',
      'a/b.png',
      'a b.png',
      'a%2F.png',
      'cover.svg',
      'x.png?y',
    ]) {
      expect(
        isCoverImageId(bad, provider: 'bulbagarden'),
        isFalse,
        reason: bad,
      );
    }
    http.intercept = (r) => r.url.host == 'archives.bulbagarden.net'
        ? CatalogHttpResponse(200, [
            0x89,
            0x50,
            0x4E,
            0x47,
            ...List.filled(96, 1),
          ])
        : null;
    final c = cache();
    final f = await c.get(file, CoverSize.small, provider: 'bulbagarden');
    expect(f, isNotNull);
    expect(
      f!.uri.pathSegments.last,
      matches(RegExp(r'^bulbagarden_w185_[0-9a-f]{32}\.img$')),
    );
    expect(
      cache().cached(file, CoverSize.small, provider: 'bulbagarden'),
      isNotNull,
    );
  });

  test('prefetch fills what is missing; clear empties', () async {
    final c = cache();
    await c.prefetch(['coa', 'cob', 'coc', 'cod'], CoverSize.small);
    expect(http.requests, hasLength(4));
    expect(c.sizeBytes, 1600);
    await c.clear();
    expect(c.sizeBytes, 0);
    expect(c.cached('coa', CoverSize.small), isNull);
  });
}
