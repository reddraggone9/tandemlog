import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/catalog/catalog.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_catalog_fake.dart';
import 'support/media_ops.dart';

/// Shows and films from TMDB (invented titles), on the real records.
class _Records implements CatalogWriter {
  final ops = MediaOps();
  final projection = MediaProjection();
  var clock = 1;
  late MediaState state = projection.update(const [], today: '2026-12-10');

  void write(List<MediaChange> changes) {
    for (final c in changes) {
      ops.op(writerA, clock++, c.family, c.subject, c.value);
    }
    state = projection.update(ops.all, today: '2026-12-10');
  }

  @override
  Future<void> apply(List<CatalogChange> changes) async {
    final out = catalogMediaChanges(state, changes, today: '2026-12-10');
    if (out.isNotEmpty) write(out);
  }
}

Map<String, Object?> _show(
  int id,
  String name,
  String first, {
  int? episodes,
  String? poster,
}) => {
  'id': id,
  'media_type': 'tv',
  'name': name,
  'first_air_date': first,
  'poster_path': ?poster,
  'vote_count': 40,
  'genres': [
    {'id': 1, 'name': 'Drama'},
  ],
  'number_of_episodes': ?episodes,
};

Map<String, Object?> _movie(int id, String title, String date) => {
  'id': id,
  'media_type': 'movie',
  'title': title,
  'release_date': date,
  'poster_path': '/PcMv${id}Ab.jpg',
  'vote_count': 900,
  'genres': [
    {'id': 2, 'name': 'Animation'},
  ],
};

void main() {
  late FakeTime time;
  late FakeCatalogHttp http;
  late Map<String, Map<String, Object?>> titles;
  late List<String> paths;
  late Map<String, Map<String, Object?>> seasons;
  var episodes = 10;
  const token = 'invented-read-token';

  setUp(() {
    time = FakeTime(catalogNow);
    http = FakeCatalogHttp(const [], clock: time.call);
    paths = [];
    episodes = 10;
    seasons = {
      '501/2': {
        'air_date': '2020-04-01',
        'poster_path': '/HbLs2.jpg',
        'episodes': [
          {
            'episode_number': 1,
            'air_date': '2020-04-01',
            'still_path': '/HbLe1.jpg',
          },
          {'episode_number': 2, 'air_date': '2020-04-08'},
        ],
      },
      '501/3': {
        'air_date': '2021-04-01',
        'episodes': [
          {'episode_number': 1, 'air_date': '2021-04-01'},
        ],
      },
    };
    titles = {
      'tv:501': _show(
        501,
        'Harbor Lights',
        '2019-03-01',
        poster: '/HbL501x.jpg',
      ),
      'tv:502': _show(502, 'Harbor Lights', '2024-09-12'),
      'tv:503': _show(503, 'Lantern Street', '2025-10-01'),
      'movie:701': _movie(701, 'Paper Comet', '2003-07-19'),
      'movie:702': _movie(702, 'Paper Comet 2', '2026-06-01'),
    };
    http.intercept = (r) {
      if (r.url.host != 'api.themoviedb.org') return null;
      paths.add(r.url.path);
      if (r.headers['authorization'] != 'Bearer $token') {
        return const CatalogHttpResponse(401, []);
      }
      final path = r.url.path.replaceFirst('/3/', '');
      final q = r.url.queryParameters['query'] ?? '';
      Map<String, Object?>? body;
      List<Map<String, Object?>> found(String? kind) => [
        for (final t in titles.values)
          if ((kind == null || t['media_type'] == kind) &&
              '${t['name'] ?? t['title']}'.toLowerCase().contains(
                q.toLowerCase(),
              ))
            t,
      ];
      if (path == 'search/multi') body = {'results': found(null)};
      if (path == 'search/tv') body = {'results': found('tv')};
      if (path == 'search/movie') body = {'results': found('movie')};
      final sm = RegExp(r'^tv/(\d+)/season/(\d+)$').firstMatch(path);
      if (sm != null) {
        final t = seasons['${sm[1]}/${sm[2]}'];
        if (t == null) return const CatalogHttpResponse(404, []);
        body = t;
      }
      final m = RegExp(r'^(tv|movie)/(\d+)$').firstMatch(path);
      if (m != null) {
        final t = titles['${m[1]}:${m[2]}'];
        if (t == null) return const CatalogHttpResponse(404, []);
        body = {...t, if (m[1] == 'tv') 'number_of_episodes': episodes};
      }
      return CatalogHttpResponse(200, utf8.encode(jsonEncode(body ?? {})));
    };
  });

  TmdbService service() => TmdbService(TmdbClient(http, token));

  test('Add search: same title first, shows and films, poster ids', () async {
    final r = (await service().search('Paper Comet'))!;
    expect([for (final t in r) t.ref.key], ['movie:701', 'movie:702']);
    expect(r.first.entryType, 'Movie');
    expect(r.first.posterId, 'PcMv701Ab');
    expect(r.first.year, 2003);
    final shows = (await service().search('Harbor Lights'))!;
    expect(shows.first.entryType, 'Show');
    // The token travels only as a bearer header.
    for (final q in http.requests) {
      expect(q.url.toString(), isNot(contains(token)));
    }
  });

  test('link by title once, fill, then quiet; shows re-read monthly', () async {
    final store = _Records();
    store.write([
      addEntryChange(id: uid(1), title: 'Lantern Street', type: 'Show'),
      addEntryChange(id: uid(2), title: 'Paper Comet', type: 'Movie'),
      addEntryChange(id: uid(3), title: 'Harbor Lights', type: 'Show'),
      addEntryChange(id: uid(4), title: 'Never Aired', type: 'Show'),
      addEntryChange(id: uid(5), title: 'Paper Comet'), // a Game: not TMDB's
    ]);
    final ledger = MemoryCatalogLedger();
    TmdbRefresh refresh() =>
        TmdbRefresh(service(), ledger, store, now: time.call);
    final r = await refresh().run(catalogSnapshotOf(store.state));
    expect(r.matched, 2);
    expect(r.chooseMatch, 1);
    expect(r.unmatched, 1);
    final street = store.state.entries[uid(1)]!;
    expect(street.ids['tmdb'], 'tv:503');
    expect(street.autoBySource['ids']!['tmdb']!.value, {'tmdb': 'tv:503'});
    expect(street.episodes, 10);
    expect(street.released, '2025-10-01');
    final comet = store.state.entries[uid(2)]!;
    expect(comet.cover, {'provider': 'tmdb', 'id': 'PcMv701Ab'});
    expect(comet.list('genres'), ['Animation']);
    final harbor = store.state.entries[uid(3)]!;
    expect([for (final m in harbor.matches) m.id], ['tv:501', 'tv:502']);
    expect(store.state.entries[uid(5)]!.ids, isEmpty);

    final n = paths.length;
    final again = await refresh().run(catalogSnapshotOf(store.state));
    expect(again.changes, isEmpty);
    expect(paths.length, n);

    // A month later the show has more episodes; the 2003 film is not re-read.
    episodes = 12;
    time.now = time.now.add(const Duration(days: 31));
    await refresh().run(catalogSnapshotOf(store.state));
    expect(store.state.entries[uid(1)]!.episodes, 12);
    // The unmatched title is retried weekly; the old film is not re-read.
    expect(paths.sublist(n), ['/3/search/tv', '/3/tv/503']);
  });

  test('one famous title among obscure namesakes links itself', () async {
    titles['movie:703'] = {
      ..._movie(703, 'Paper Comet', '1961-01-01'),
      'vote_count': 12,
    };
    final m = await service().match('Paper Comet', 'movie');
    expect(m.link?.ref.key, 'movie:701');
    final shows = await service().match('Harbor Lights', 'tv');
    expect(shows.link, isNull); // 40 and 40 votes: the person chooses
    expect(shows.choices, hasLength(2));
  });

  test('Choose match candidates carry votes and a line of overview, most '
      'voted first (rc.8 item 11)', () async {
    titles['movie:703'] = {
      ..._movie(703, 'Paper Comet', '2003-02-01'),
      'vote_count': 6065,
      'overview': '  A courier   crosses the\nnight sky. ${'Long ' * 80}',
    };
    titles['movie:701'] = {
      ..._movie(701, 'Paper Comet', '2003-07-19'),
      'vote_count': 900,
    };
    final m = await service().match('Paper Comet', 'movie', year: 2003);
    expect(m.link, isNull, reason: '6065 is not ten times 900');
    expect([for (final t in m.choices) t.ref.key], ['movie:703', 'movie:701']);
    final first = m.choices.first.match();
    expect(first['ratings'], 6065);
    final overview = first['overview'] as String;
    expect(overview, startsWith('A courier crosses the night sky. Long'));
    expect(overview.length, lessThanOrEqualTo(maximumMatchOverview));
    expect(overview, endsWith('…'));
    // What it writes is valid in the matches field.
    validateMediaLayerField('matches', [first], manual: false);
    expect(
      () => validateMediaLayerField('matches', [
        {...first, 'overview': 'x' * (maximumMatchOverview + 1)},
      ], manual: false),
      throwsFormatException,
    );
  });

  test('a person\'s link is filled; a wrong key stops the pass', () async {
    final store = _Records();
    store.write([
      addEntryChange(id: uid(6), title: 'Harbor Lights', type: 'Show'),
    ]);
    store.write([
      editEntryChange(
        store.state,
        uid(6),
        manual: {
          'ids': {'tmdb': 'tv:502'},
        },
      )!,
    ]);
    await TmdbRefresh(
      service(),
      MemoryCatalogLedger(),
      store,
      now: time.call,
    ).run(catalogSnapshotOf(store.state));
    expect(store.state.entries[uid(6)]!.released, '2024-09-12');
    expect(store.state.entries[uid(6)]!.matches, isEmpty);

    final bad =
        await TmdbRefresh(
          TmdbService(TmdbClient(http, 'wrong')),
          MemoryCatalogLedger(),
          store,
          now: time.call,
        ).run(
          catalogSnapshotOf(store.state),
          scope: const CatalogScope(force: true),
        );
    expect(bad.keyRejected, isTrue);
  });

  // Review 12-14: a link that never counts as filled (an announced film with
  // no date yet, a dead id) was fetched again on every pass.
  test(
    'a link that stays unfilled is retried weekly, not every pass',
    () async {
      titles['movie:703'] = {
        ..._movie(703, 'Paper Comet 3', ''),
        'vote_count': 0,
      };
      final store = _Records();
      store.write([
        addEntryChange(id: uid(1), title: 'Paper Comet 3', type: 'Movie'),
        addEntryChange(id: uid(2), title: 'Gone Film', type: 'Movie'),
      ]);
      store.write([
        editEntryChange(
          store.state,
          uid(1),
          manual: {
            'ids': {'tmdb': 'movie:703'},
          },
        )!,
        editEntryChange(
          store.state,
          uid(2),
          manual: {
            'ids': {'tmdb': 'movie:704'},
          },
        )!,
      ]);
      final ledger = MemoryCatalogLedger();
      Future<int> pass(Duration later) async {
        time.now = time.now.add(later);
        final before = paths.length;
        await TmdbRefresh(
          service(),
          ledger,
          store,
          now: time.call,
        ).run(catalogSnapshotOf(store.state));
        return paths.where((p) => p.contains('/movie/70')).length -
            paths.take(before).where((p) => p.contains('/movie/70')).length;
      }

      expect(await pass(Duration.zero), 2);
      expect(await pass(const Duration(seconds: 5)), 0);
      expect(await pass(const Duration(hours: 2)), 0);
      expect(await pass(const Duration(days: 8)), 2);
    },
  );

  test('Add from TMDB creates a Show or Movie with the derived id', () async {
    final store = _Records();
    store.write([settingChange(store.state, 'tmdb.apiKey', token)!]);
    expect(catalogTmdbTokenOf(store.state), token);
    final pick = (await service().search('Lantern Street'))!.single;
    final add = tmdbAddChanges(store.state, pick, today: '2026-12-10');
    expect(add.id, mediaCatalogEntryId('tmdb', 'tv:503'));
    store.write(add.changes);
    final e = store.state.entries[add.id]!;
    expect(e.type, 'Show');
    expect(e.manual['ids'], {'tmdb': 'tv:503'});
    // Adding it again reuses it.
    expect(
      tmdbAddChanges(store.state, pick, today: '2026-12-10').changes,
      isEmpty,
    );
  });

  test('TMDB ids: kind:ID and the stored kind/ID path form are one title', () {
    for (final (v, key) in [
      ('movie:701', 'movie:701'),
      ('tv:501', 'tv:501'),
      ('movie/701', 'movie:701'),
      ('tv/501', 'tv:501'),
      (' tv/0501 ', 'tv:501'),
    ]) {
      expect(mediaTmdbKey(v), key, reason: v);
      expect(TmdbRef.parse(v)?.key, key, reason: v);
    }
    for (final v in [
      'tv/501/season/2',
      'tv/501/season/0/episode/3',
      '501',
      'person:9',
      'tv:',
      null,
      501,
    ]) {
      expect(mediaTmdbKey(v), isNull, reason: '$v');
      expect(TmdbRef.parse(v), isNull, reason: '$v');
    }
  });

  test('an imported path-form link (movie/701, tv/501) is filled, no '
      'match search, and found by Add as the same title', () async {
    final store = _Records();
    store.write([
      addEntryChange(id: uid(7), title: 'Paper Comet', type: 'Movie'),
      addEntryChange(id: uid(8), title: 'Harbor Lights', type: 'Show'),
      addEntryChange(id: uid(9), title: 'Harbor Lights S2', type: 'Season'),
    ]);
    // What earlier import plans stored in the import layer.
    store.write([
      for (final (id, tmdb) in [
        (uid(7), 'movie/701'),
        (uid(8), 'tv/501'),
        (uid(9), 'tv/501/season/2'),
      ])
        MediaChange('entry.auto', id, {
          'source': 'import',
          'auto': {
            'ids': {'tmdb': tmdb},
          },
        }),
    ]);
    final r = await TmdbRefresh(
      service(),
      MemoryCatalogLedger(),
      store,
      now: time.call,
    ).run(catalogSnapshotOf(store.state));
    expect(r.filled, 3, reason: 'the season too (rc.8)');
    expect(paths.where((p) => p.contains('search')), isEmpty);
    expect(store.state.entries[uid(7)]!.released, '2003-07-19');
    expect(store.state.entries[uid(8)]!.released, '2019-03-01');
    expect(store.state.entries[uid(8)]!.matches, isEmpty);
    // Add from TMDB finds them in either form; a season is not its show.
    expect(store.state.byCatalog('tmdb', 'movie:701')?.id, uid(7));
    expect(store.state.byCatalog('tmdb', 'movie/701')?.id, uid(7));
    expect(store.state.byCatalog('tmdb', 'tv:501')?.id, uid(8));
    final s2 = _Records();
    s2.write([
      addEntryChange(id: uid(10), title: 'Harbor Lights E3', type: 'Episode'),
      MediaChange('entry.auto', uid(10), {
        'source': 'import',
        'auto': {
          'ids': {'tmdb': 'tv:501'},
        },
      }),
    ]);
    expect(s2.state.byCatalog('tmdb', 'tv:501'), isNull);
  });

  test(
    'a link TMDB no longer has is flagged once, counted with Choose '
    'match, and cleared by a relink and the next fill (rc.8 item 6)',
    () async {
      final store = _Records();
      store.write([
        addEntryChange(id: uid(7), title: 'Paper Comet', type: 'Movie'),
        MediaChange('entry.auto', uid(7), {
          'source': 'import',
          'auto': {
            'ids': {'tmdb': 'movie/796'},
          },
        }),
      ]);
      final ledger = MemoryCatalogLedger();
      TmdbRefresh refresh() =>
          TmdbRefresh(service(), ledger, store, now: time.call);
      var r = await refresh().run(catalogSnapshotOf(store.state));
      expect(r.gone, 1);
      expect(r.toJson()['gone'], 1);
      var e = store.state.entries[uid(7)]!;
      expect(e.linkGone, isTrue);
      expect(store.state.view(kim).counts['chooseMatch'], 1);
      // Still retried weekly, never written again while it stays gone.
      time.now = time.now.add(const Duration(days: 8));
      r = await refresh().run(catalogSnapshotOf(store.state));
      expect(r.gone, 0);
      expect(r.changes, isEmpty);
      // A person relinks: the flag no longer applies, before any fill.
      store.write([
        editEntryChange(
          store.state,
          uid(7),
          manual: {
            'ids': {'tmdb': 'movie:701'},
          },
        )!,
      ]);
      expect(store.state.entries[uid(7)]!.linkGone, isFalse);
      expect(store.state.view(kim).counts['chooseMatch'], 0);
      await refresh().run(catalogSnapshotOf(store.state));
      e = store.state.entries[uid(7)]!;
      expect(e.released, '2003-07-19');
      expect(e.autoBySource['linkGone'], anyOf(isNull, isEmpty));
    },
  );

  test('seasons get their poster and episodes their still, else the '
      'season\'s then the show\'s poster (rc.8 item 13)', () async {
    final store = _Records();
    store.write([
      addEntryChange(id: uid(8), title: 'Harbor Lights', type: 'Show'),
      addEntryChange(id: uid(9), title: 'Harbor Lights S2', type: 'Season'),
      addEntryChange(id: uid(10), title: 'Harbor Lights S2E1', type: 'Episode'),
      addEntryChange(id: uid(11), title: 'Harbor Lights S2E2', type: 'Episode'),
      addEntryChange(id: uid(12), title: 'Harbor Lights S3E1', type: 'Episode'),
      addEntryChange(id: uid(13), title: 'Harbor Lights S2E9', type: 'Episode'),
    ]);
    store.write([
      for (final (id, tmdb) in [
        (uid(8), 'tv:501'),
        (uid(9), 'tv/501/season/2'),
        (uid(10), 'tv/501/season/2/episode/1'),
        (uid(11), 'tv/501/season/2/episode/2'),
        (uid(12), 'tv/501/season/3/episode/1'),
        (uid(13), 'tv/501/season/2/episode/9'),
      ])
        MediaChange('entry.auto', id, {
          'source': 'import',
          'auto': {
            'ids': {'tmdb': tmdb},
          },
        }),
    ]);
    final ledger = MemoryCatalogLedger();
    TmdbRefresh refresh() =>
        TmdbRefresh(service(), ledger, store, now: time.call);
    await refresh().run(catalogSnapshotOf(store.state));
    String? cover(int n) =>
        store.state.entries[uid(n)]!.cover?['id'] as String?;
    expect(cover(8), 'HbL501x');
    expect(cover(9), 'HbLs2');
    expect(store.state.entries[uid(9)]!.released, '2020-04-01');
    expect(store.state.entries[uid(9)]!.episodes, 2);
    expect(cover(10), 'HbLe1', reason: 'its own still');
    expect(store.state.entries[uid(10)]!.released, '2020-04-01');
    expect(cover(11), 'HbLs2', reason: 'no still: the season poster');
    expect(cover(12), 'HbL501x', reason: 'no season poster: the show\'s');
    expect(cover(13), isNull, reason: 'not on TMDB: nothing written');
    expect(paths.where((p) => p.contains('/season/')).toSet(), {
      '/3/tv/501/season/2',
      '/3/tv/501/season/3',
    }, reason: 'one request per season');
    // Quiet until the monthly re-read.
    final before = paths.length;
    await refresh().run(catalogSnapshotOf(store.state));
    expect(
      paths.where((p) => p.contains('/season/')).length,
      paths.sublist(0, before).where((p) => p.contains('/season/')).length,
    );
  });

  test('posters come keyless from TMDB\'s image host', () {
    expect(
      coverUrl('PcMv701Ab', CoverSize.small, provider: 'tmdb').toString(),
      'https://image.tmdb.org/t/p/w185/PcMv701Ab.jpg',
    );
    expect(isCoverImageId('../x', provider: 'tmdb'), isFalse);
    expect(isCoverImageId('PcMv701Ab'), isFalse); // not an IGDB id
  });
}
