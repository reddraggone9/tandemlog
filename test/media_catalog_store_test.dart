import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/catalog/catalog.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_catalog_fake.dart';
import 'support/media_ops.dart';

/// The catalogue on the real Media records and projection: every change it
/// makes is a valid r2 record, lands as automatic values with source
/// `igdb`, and the projection shows what the catalogue meant.
class _Records implements CatalogWriter {
  final ops = MediaOps();
  final projection = MediaProjection();
  var clock = 1;
  int actions = 0;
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
    if (out.isEmpty) return;
    actions++;
    write(out);
  }
}

void main() {
  late FakeTime time;
  late FakeCatalogHttp http;
  late MemoryCatalogLedger ledger;
  late _Records store;
  final list = uid(500);

  CatalogRefresh refresh() =>
      CatalogRefresh(fakeService(http, time), ledger, store, now: time.call);

  setUp(() {
    time = FakeTime(catalogNow);
    http = FakeCatalogHttp(starfallWorld(), clock: time.call);
    ledger = MemoryCatalogLedger();
    store = _Records();
  });

  test('the key is an ordinary synced setting; none set, none used', () {
    expect(catalogKeyOf(store.state), isNull);
    store.write([
      settingChange(store.state, 'igdb.clientId', 'invented-client')!,
    ]);
    expect(catalogKeyOf(store.state), isNull); // half a key
    store.write([
      settingChange(store.state, 'igdb.clientSecret', 'invented-secret')!,
    ]);
    final key = catalogKeyOf(store.state)!;
    expect(key.clientId, 'invented-client');
    expect('$key', isNot(contains('invented')));
  });

  group('a phone game that closes', () {
    String id(int igdb) => mediaCatalogEntryId('igdb', '$igdb');
    Future<int> pass() async => (await refresh().run(
      catalogSnapshotOf(store.state),
      scope: const CatalogScope(force: true),
    )).changes.length;
    List<String> shown() => [
      for (final m in store.state.list(list)!.members)
        if (m.entry.title.contains('Pocket')) m.entry.title,
    ];
    void status(int igdb, int? to) =>
        http.games[igdb] = {...http.games[igdb]!, 'game_status': to};

    setUp(() async {
      http = FakeCatalogHttp(lanternpondWorld(), clock: time.call);
      status(402, 0);
      store.write([
        createListChange(id: list, name: 'Lanternpond', kind: 'Series'),
      ]);
      await pass();
      expect(shown(), ['Lanternpond Pocket']);
    });

    for (final (how, down, up) in [
      ('removed', {'in': false}, {'in': true}),
      ('not counted', {'excluded': true}, {'excluded': false}),
    ]) {
      test('$how in its list: its edition stays out', () async {
        void say(int igdb, Map<String, Object?> what) => store.write([
          listChange(
            list,
            members: [
              {'entry': id(igdb), ...what},
            ],
          ),
        ]);
        say(402, down);
        await pass();
        expect(shown(), isEmpty);
        status(402, 5);
        await pass();
        final l = store.state.list(list)!;
        expect(
          [...l.members, ...l.excluded, ...l.hidden].map((m) {
            return m.entry.title;
          }),
          isNot(contains('Lanternpond Pocket Complete')),
        );
        expect(await pass(), 0);
        // Still so when it runs again and closes once more.
        status(402, 0);
        await pass();
        expect(shown(), isEmpty);
        status(402, 5);
        await pass();
        expect(shown(), isEmpty);
        // Taken back, the edition comes.
        say(402, up);
        await pass();
        expect(
          shown(),
          contains(
            how == 'removed'
                ? 'Lanternpond Pocket'
                : 'Lanternpond Pocket Complete',
          ),
        );
      });

      test('the edition $how: the game stays out when it runs again', () async {
        status(402, 5);
        await pass();
        expect(shown(), ['Lanternpond Pocket Complete']);
        store.write([
          listChange(
            list,
            members: [
              {'entry': id(403), ...down},
            ],
          ),
        ]);
        await pass();
        status(402, 0);
        await pass();
        expect(shown(), isEmpty);
        expect(await pass(), 0);
      });
    }

    for (final (where, change) in <(String, MediaChange Function())>[
      (
        'the Solo backlog',
        () => queueAddChange(store.state, kim, 'Solo', id(402), kind: 'entry'),
      ),
      (
        'the Together backlog',
        () => queueAddChange(
          store.state,
          kim,
          'Together',
          id(402),
          kind: 'entry',
        ),
      ),
      (
        'a plan',
        () => playthroughChange(store.state, id(402), {
          'id': uid(9),
          'state': 'planned',
          'who': [kim],
        }),
      ),
    ]) {
      test('stays when it is in $where', () async {
        store.write([change()]);
        status(402, 5);
        await pass();
        expect(shown(), ['Lanternpond Pocket']);
        expect(await pass(), 0);
      });
    }
  });

  test('a backlog row brings no crossover or remaster into a list', () async {
    const force = CatalogScope(force: true);
    store.write([createListChange(id: list, name: 'Starfall', kind: 'Series')]);
    await refresh().run(catalogSnapshotOf(store.state), scope: force);
    String id(int igdb) => mediaCatalogEntryId('igdb', '$igdb');
    // Filled in by other lists, then put in a backlog.
    await store.apply([
      for (final (x, title, type) in [
        (110, 'Lumen All-Stars Brawl', 'main'),
        (151, 'Starfall HD', 'remaster'),
      ])
        CatalogEntryCreate(id(x), title, {
          'ids': {'igdb': '$x'},
          'gameType': type,
        }),
    ]);
    for (final x in [110, 151]) {
      store.write([
        queueAddChange(store.state, kim, 'Solo', id(x), kind: 'entry'),
      ]);
    }
    for (final (kind, source) in [
      ('collection', '9001'),
      ('franchise', '9101'),
    ]) {
      store.write([
        listChange(
          list,
          values: {
            'catalog': {'provider': 'igdb', 'kind': kind, 'id': source},
          },
        ),
      ]);
      await refresh().run(catalogSnapshotOf(store.state), scope: force);
      final l = store.state.list(list)!;
      final all = [
        for (final m in [...l.members, ...l.hidden]) m.entry.title,
      ];
      expect(all, contains('Starfall'));
      expect(all, isNot(contains('Starfall HD')));
      expect(all, isNot(contains('Lumen All-Stars Brawl')));
    }
  });

  test('a followed franchise and its crossovers', () async {
    const force = CatalogScope(force: true);
    String id(int igdb) => mediaCatalogEntryId('igdb', '$igdb');
    bool has() =>
        store.state.list(list)!.members.any((m) => m.entry.id == id(110));
    Future<void> pass() =>
        refresh().run(catalogSnapshotOf(store.state), scope: force);
    store.write([
      createListChange(id: list, name: 'Starfall', kind: 'Series'),
      listChange(
        list,
        values: {
          'catalog': {'provider': 'igdb', 'kind': 'franchise', 'id': '9101'},
        },
      ),
      // Theirs, but not in this list.
      addEntryChange(id: id(110), title: 'Lumen All-Stars Brawl'),
    ]);
    store.write([
      editEntryChange(
        store.state,
        id(110),
        manual: {
          'ids': {'igdb': '110'},
        },
      )!,
    ]);
    await pass();
    expect(has(), isFalse);

    // IGDB's franchises turn out to be one family: it comes by itself.
    http.franchises.setAll(0, [
      {
        'id': 9101,
        'name': 'Starfall',
        'games': [101, 102, 103, 104, 110],
      },
      for (final (i, name) in [(9102, 'Lumen'), (9103, 'Brawlers')])
        {
          'id': i,
          'name': name,
          'games': [101, 102, 103, 110],
        },
    ]);
    await pass();
    expect(has(), isTrue);

    // Taken out by hand, it stays out.
    store.write([
      listChange(
        list,
        members: [
          {'entry': id(110), 'in': false},
        ],
      ),
    ]);
    await pass();
    expect(has(), isFalse);

    // Put in by hand, it stays in, also as a crossover.
    store.write([
      listChange(
        list,
        members: [
          {'entry': id(110), 'in': true},
        ],
      ),
    ]);
    http.franchises
      ..[1] = {'id': 9102, 'name': 'Lumen'}
      ..[2] = {'id': 9103, 'name': 'Brawlers'};
    await pass();
    expect(has(), isTrue);
  });

  test('a series fill lands as automatic members in release order', () async {
    store.write([
      createListChange(id: list, name: 'Starfall', kind: 'Series'),
      addEntryChange(id: uid(1), title: 'Starfall Gaiden'),
    ]);
    final r = await refresh().run(catalogSnapshotOf(store.state));
    expect(r.offline || r.keyRejected, isFalse);
    final l = store.state.list(list)!;
    expect(l.catalog, {'provider': 'igdb', 'kind': 'collection', 'id': '9001'});
    expect(
      [for (final m in l.members) m.entry.title],
      [
        'Starfall',
        'Starfall II',
        'Starfall II: Beyond',
        'Starfall Party',
        'Starfall Reborn',
        'Starfall III',
      ],
    );
    // Old with few ratings: members, behind "Hidden by filter". The hand-
    // added Gaiden was linked by title and reused, not duplicated (the
    // projection hides it too: nobody has played it).
    expect(
      [for (final m in l.hidden) m.entry.title],
      ['Starfall Tactics', 'Starfall Gaiden'],
    );
    expect(l.hidden.last.entry.id, uid(1));
    // Fill-created entries carry the derived catalogue id.
    final ii = store.state.entries[mediaCatalogEntryId('igdb', '102')]!;
    expect(ii.title, 'Starfall II');
    expect(ii.ids['igdb'], '102');
    expect(ii.autoBySource['released']!['igdb']!.value, '2004-11-20');
    expect(
      [for (final a in ii.addons) a.name],
      ['Starfall II: Crimson Tide', 'Starfall II: Fresh Chapter'],
    );
    expect(ii.undecidedAddons('2026-12-10'), hasLength(2));
    final reborn = store.state.entries[mediaCatalogEntryId('igdb', '181')]!;
    expect(reborn.remakeOf, {'provider': 'igdb', 'id': '101'});
    final sf = store.state.entries[mediaCatalogEntryId('igdb', '101')]!;
    expect([for (final v in sf.versions) v.label], [null, 'Pocket Edition']);
    expect(store.state.entries[uid(1)]!.ids['igdb'], '109');

    // A second pass is quiet: no request, no record.
    final records = store.ops.all.length;
    final requests = http.requests.length;
    final again = await refresh().run(catalogSnapshotOf(store.state));
    expect(again.changes, isEmpty);
    expect(store.ops.all.length, records);
    expect(http.requests.length, requests);
  });

  test('an entry of a type the app never shows (fork) is not made a list '
      'member, so a forced pass settles (rc.6)', () async {
    // A fork in the collection that someone already has an entry for: the
    // projection never shows that type, so a member flag on it was written
    // again on every pass.
    http = FakeCatalogHttp([
      ...starfallWorld(),
      game(
        160,
        'Starfall Arcade',
        type: 12,
        released: DateTime.utc(2010).millisecondsSinceEpoch ~/ 1000,
        ratings: 40,
        collections: [9001],
      ),
    ], clock: time.call);
    store.write([
      createListChange(id: list, name: 'Starfall', kind: 'Series'),
      addEntryChange(id: uid(3), title: 'Starfall Arcade'),
    ]);
    store.write([
      autoEntryChange(
        store.state,
        uid(3),
        source: 'igdb',
        auto: {
          'ids': {'igdb': '160'},
          'gameType': 'fork',
        },
      )!,
    ]);
    await refresh().run(
      catalogSnapshotOf(store.state),
      scope: const CatalogScope(force: true),
    );
    final records = store.ops.all.length;
    final again = await refresh().run(
      catalogSnapshotOf(store.state),
      scope: const CatalogScope(force: true),
    );
    expect(again.listsChanged, 0);
    expect(store.ops.all.length, records);
  });

  test('a person\'s exclusion and deletion survive a forced refill', () async {
    store.write([createListChange(id: list, name: 'Starfall', kind: 'Series')]);
    await refresh().run(catalogSnapshotOf(store.state));
    final beyond = mediaCatalogEntryId('igdb', '211');
    final reborn = mediaCatalogEntryId('igdb', '181');
    store.write([
      listChange(
        list,
        members: [
          {'entry': beyond, 'excluded': true},
        ],
      ),
      editEntryChange(store.state, reborn, values: {'deleted': true})!,
    ]);
    await refresh().run(
      catalogSnapshotOf(store.state),
      scope: const CatalogScope(force: true),
    );
    final l = store.state.list(list)!;
    expect([for (final m in l.excluded) m.entry.id], [beyond]);
    expect(store.state.entries[reborn]!.deleted, isTrue);
    expect([for (final m in l.members) m.entry.id], isNot(contains(reborn)));
  });

  // Review 12-14: a member a person removed ("Remove from list") was
  // re-flagged automatic on every weekly pass, one synced record each time.
  test('a removed member is not written again on later passes', () async {
    store.write([createListChange(id: list, name: 'Starfall', kind: 'Series')]);
    await refresh().run(catalogSnapshotOf(store.state));
    final ii = mediaCatalogEntryId('igdb', '102');
    store.write([
      listChange(
        list,
        members: [
          {'entry': ii, 'in': false},
        ],
      ),
    ]);
    for (var week = 1; week <= 2; week++) {
      time.now = time.now.add(const Duration(days: 8));
      final before = store.ops.all.length;
      await refresh().run(catalogSnapshotOf(store.state));
      expect(store.ops.all.length, before, reason: 'week $week');
    }
    expect(
      store.state.list(list)!.members.map((m) => m.entry.id),
      isNot(contains(ii)),
    );
  });

  test('Add from the catalogue reuses a filled entry', () async {
    store.write([createListChange(id: list, name: 'Starfall', kind: 'Series')]);
    await refresh().run(catalogSnapshotOf(store.state));
    final results = await fakeService(http, time).search('Starfall II');
    final pick = results!.firstWhere((r) => r.igdbId == 102);
    final add = catalogAddChanges(store.state, pick, today: '2026-12-10');
    expect(add.id, mediaCatalogEntryId('igdb', '102'));
    store.write(add.changes);
    expect(store.state.entries.values.where((e) => e.title == 'Starfall II'), [
      store.state.entries[add.id],
    ]);
    expect(store.state.entries[add.id]!.manual['ids'], {'igdb': '102'});

    // A version pick links the original and records the version.
    final hd = (await fakeService(
      http,
      time,
    ).search('Starfall HD'))!.firstWhere((r) => r.igdbId == 151);
    final v = catalogAddChanges(store.state, hd, today: '2026-12-10');
    expect(v.id, mediaCatalogEntryId('igdb', '101'));
    store.write(v.changes);
    expect(store.state.entries[v.id]!.version, '151');
    expect(store.state.entries[v.id]!.versionPick?.name, 'Starfall HD');
  });

  test('Choose match and "Wrong game?" on records', () async {
    store.write([
      addEntryChange(id: uid(2), title: 'Echo Garden'),
      addEntryChange(id: uid(3), title: 'Starfall'),
    ]);
    await refresh().run(catalogSnapshotOf(store.state));
    final echo = store.state.entries[uid(2)]!;
    expect(echo.needsMatch, isTrue);
    expect(echo.matches, hasLength(2));
    // The person picks the remake instead of the original.
    final sf = store.state.entries[uid(3)]!;
    expect(sf.ids['igdb'], '101');
    expect(sf.versions, isNotEmpty);
    store.write([
      editEntryChange(
        store.state,
        uid(3),
        manual: {
          'ids': {'igdb': '181'},
        },
      )!,
    ]);
    await refresh().run(catalogSnapshotOf(store.state));
    final relinked = store.state.entries[uid(3)]!;
    expect(relinked.autoBySource['ids']!['igdb']!.value, {'igdb': '181'});
    expect(relinked.gameType, 'remake');
    expect(relinked.versions, isEmpty); // the old game's values are gone
    expect(relinked.remakeOf, {'provider': 'igdb', 'id': '101'});
  });
}
