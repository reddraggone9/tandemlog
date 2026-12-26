import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/catalog/catalog.dart';

import 'support/media_catalog_fake.dart';

/// A minimal stand-in for the Media store: entries with a manual link and
/// an automatic layer, lists with automatic members. Applies catalogue
/// changes the way the store's automatic actions do.
class FakeStore implements CatalogWriter {
  final Map<String, FakeEntry> entries = {};
  final Map<String, FakeList> lists = {};
  final List<List<CatalogChange>> writes = [];

  void add(
    String id,
    String title, {
    int? manualLink,
    int? year,
    bool personal = false,
    String type = 'Game',
    String? addonOf,
  }) => entries[id] = FakeEntry(
    title,
    manualLink: manualLink,
    year: year,
    personal: personal,
    type: type,
    addonOf: addonOf,
  );

  void list(
    String id,
    String name,
    CatalogListKind kind, {
    Set<String> manual = const {},
  }) => lists[id] = FakeList(name, kind, manual);

  @override
  Future<void> apply(List<CatalogChange> changes) async {
    writes.add(changes);
    for (final c in changes) {
      switch (c) {
        case CatalogEntryAuto(:final entryId, :final set, :final remove):
          final e = entries[entryId]!;
          for (final f in remove) {
            e.auto.remove(f);
          }
          set.forEach((k, v) {
            e.auto[k] = k == 'ids'
                ? {...?(e.auto['ids'] as Map?), ...(v as Map)}
                : v;
          });
        case CatalogEntryCreate(:final entryId, :final title, :final auto):
          entries[entryId] = FakeEntry(title)..auto.addAll(auto);
        case CatalogListAuto(
          :final listId,
          :final source,
          :final add,
          :final drop,
        ):
          final l = lists[listId]!;
          if (source != null) l.source = source;
          l.members
            ..removeWhere(drop.contains)
            ..addAll(add);
      }
    }
  }

  int get changeCount => writes.fold(0, (n, w) => n + w.length);

  CatalogSnapshot snapshot() => CatalogSnapshot(
    entries: [
      for (final MapEntry(key: id, value: e) in entries.entries)
        CatalogEntryView(
          id: id,
          title: e.title,
          type: e.type,
          addonOf: e.addonOf,
          deleted: e.deleted,
          link:
              e.manualLink ??
              int.tryParse('${(e.auto['ids'] as Map?)?['igdb'] ?? ''}'),
          year: e.year,
          auto: Map.of(e.auto),
          personal: e.personal,
        ),
    ],
    lists: [
      for (final MapEntry(key: id, value: l) in lists.entries)
        CatalogListView(
          id: id,
          name: l.name,
          kind: l.kind,
          source: l.source,
          autoMembers: l.members.toSet(),
          manualMembers: l.manual,
          refused: l.refused,
        ),
    ],
  );
}

class FakeEntry {
  FakeEntry(
    this.title, {
    this.manualLink,
    this.year,
    this.personal = false,
    this.type = 'Game',
    this.addonOf,
  });
  final String title, type;
  final String? addonOf;
  int? manualLink;
  final int? year;
  final bool personal;
  bool deleted = false;
  final Map<String, Object?> auto = {};
}

class FakeList {
  FakeList(this.name, this.kind, this.manual);
  final String name;
  final CatalogListKind kind;
  final Set<String> manual;
  final Set<String> refused = {};
  CatalogListSource? source;
  List<String> members = [];
}

void main() {
  late FakeTime time;
  late FakeCatalogHttp http;
  late CatalogService service;
  late MemoryCatalogLedger ledger;
  late FakeStore store;

  CatalogRefresh refresh({bool dryRun = false}) =>
      CatalogRefresh(service, ledger, store, now: time.call, dryRun: dryRun);

  setUp(() {
    time = FakeTime(catalogNow);
    http = FakeCatalogHttp(starfallWorld(), clock: time.call);
    service = fakeService(http, time);
    ledger = MemoryCatalogLedger();
    store = FakeStore();
  });

  test('an add-on links only to one filed under its own game', () async {
    for (final g in [
      // A game of the same bare name, and add-ons of two games.
      game(8801, 'Cold Harbour', released: 946684800, ratings: 90),
      game(8802, 'Starfall: Heron Map Pack', type: 13, parent: 101),
      game(8803, 'Heron Map Pack', type: 1, parent: 201),
      game(8804, 'Cold Harbour', type: 5, parent: 101),
    ]) {
      http.games[g['id'] as int] = g;
    }
    store.add('base', 'Starfall', manualLink: 101);
    store.add('loose', 'Never Made');
    store.add('heron', 'Heron Map Pack', addonOf: 'base');
    store.add('cold', 'Cold Harbour', addonOf: 'base');
    store.add('waits', 'Heron Map Pack', addonOf: 'loose');
    final r = await refresh().run(store.snapshot());
    int? link(String id) =>
        int.tryParse('${(store.entries[id]!.auto['ids'] as Map?)?['igdb']}');
    expect(link('heron'), 8802);
    expect(link('cold'), isNull, reason: 'a game and a mod have that name');
    expect(link('waits'), isNull, reason: 'its game has no link yet');
    expect(store.entries['cold']!.auto.containsKey('matches'), isFalse);
    expect(r.matched, 1);
    expect(ledger.checked('match:cold'), isNotNull);
    expect(ledger.checked('match:waits'), isNull);
  });

  test('an add-on past the first page of its game\'s is found', () async {
    for (var i = 0; i < 510; i++) {
      final id = 9000 + i;
      http.games[id] = game(id, 'Track $i', type: 1, parent: 101);
    }
    store.add('base', 'Starfall', manualLink: 101);
    store.add('late', 'Track 505', addonOf: 'base');
    await refresh().run(store.snapshot());
    expect((store.entries['late']!.auto['ids'] as Map?)?['igdb'], '9505');
  });

  test(
    'an unlinked title links itself and is filled in the same pass',
    () async {
      store.add('e1', 'Starfall II');
      store.add('e2', 'Echo Garden');
      store.add('e3', 'Never Made');
      final r = await refresh().run(store.snapshot());
      expect(r.matched, 1);
      expect(r.chooseMatch, 1);
      expect(r.unmatched, 1);
      final e1 = store.entries['e1']!.auto;
      expect(e1['ids'], {'igdb': '102'});
      expect(e1['gameType'], 'main');
      expect(e1['released'], '2004-11-20');
      expect(e1['cover'], {'provider': 'igdb', 'id': 'cosf102'});
      expect((e1['addons'] as List).length, 2);
      expect(store.entries['e2']!.auto['matches'], hasLength(2));
      expect(store.entries['e3']!.auto, isEmpty);
    },
  );

  test('a catalogue entry has the same ID on every device and version', () {
    // Written out, not computed: made with another UUID library.
    expect(catalogEntryId(102), '18ee0297-4fee-5129-98db-13405de6a133');
  });

  test('a pass over a large library lets the screen draw meanwhile', () async {
    // Hashing thousands of IDs for each due list held the UI isolate for
    // 100 ms at a time on a phone (request 2026-12-22, dropped frames).
    store.add('mine', 'Starfall', manualLink: 101);
    for (var i = 0; i < 20000; i++) {
      store.add('e$i', 'Filler $i', manualLink: 100000 + i, year: 1990);
      store.entries['e$i']!.auto.addAll({
        'ids': {'igdb': '${100000 + i}'},
        'gameType': 'main',
        'released': '1990-01-01',
      });
    }
    store.lists['l1'] = FakeList('Starfall', CatalogListKind.series, {'mine'});
    var turns = 0, done = false;
    void turn() {
      turns++;
      if (!done) Timer(Duration.zero, turn);
    }

    await refresh().run(store.snapshot());
    // The same work with the list due again: count the event loop's turns.
    ledger.times.removeWhere((k, _) => k.startsWith('list:'));
    Timer(Duration.zero, turn);
    final r = await refresh().run(store.snapshot());
    done = true;
    expect(r.listsChanged, 0);
    expect(turns, greaterThan(5));
  });

  test('a second pass writes nothing and makes no request', () async {
    store.add('e1', 'Starfall', manualLink: 101);
    await refresh().run(store.snapshot());
    final writes = store.writes.length;
    final requests = http.requests.length;
    final again = await refresh().run(store.snapshot());
    expect(again.changes, isEmpty);
    expect(store.writes.length, writes);
    expect(http.requests.length, requests);
  });

  test(
    'a fresh device re-reads only what is due, and writes nothing',
    () async {
      store.add('old', 'Starfall', manualLink: 101);
      store.add('new', 'Starfall Reborn', manualLink: 181);
      await refresh().run(store.snapshot());
      // Another device: same data, empty ledger.
      final other = CatalogRefresh(
        service,
        MemoryCatalogLedger(),
        store,
        now: time.call,
      );
      final before = store.writes.length;
      final r = await other.run(store.snapshot());
      expect(r.changes, isEmpty);
      expect(store.writes.length, before);
      // Only the recent game (2024) was re-read; the 2001 game was not.
      final detail = http.igdbRequests.last.body;
      expect(detail, isNot(contains('101')));
    },
  );

  test(
    'recent and unreleased games are re-read weekly; old ones never',
    () async {
      store.add('old', 'Starfall', manualLink: 101);
      store.add('soon', 'Starfall III', manualLink: 106);
      await refresh().run(store.snapshot());
      final n = http.igdbRequests.length;
      time.now = time.now.add(const Duration(days: 3));
      await refresh().run(store.snapshot());
      expect(http.igdbRequests.length, n);
      // IGDB firms up the date.
      http.games[106] = {
        ...http.games[106]!,
        'release_dates': [
          {
            'id': 1,
            'date': DateTime.utc(2027, 3, 5).millisecondsSinceEpoch ~/ 1000,
            'date_format': 0,
          },
        ],
      };
      time.now = time.now.add(const Duration(days: 5));
      await refresh().run(store.snapshot());
      expect(http.igdbRequests.length, greaterThan(n));
      expect(store.entries['soon']!.auto['released'], '2027-03-05');
      final firstBody = http.igdbRequests[n].body;
      expect(firstBody, contains('106'));
      expect(firstBody, isNot(contains('101')));
    },
  );

  test('"Wrong game?" relink replaces automatic values only', () async {
    store.add('e', 'Starfall', manualLink: 181);
    await refresh().run(store.snapshot());
    expect(store.entries['e']!.auto['remakeOf'], isNotNull);
    store.entries['e']!.auto['hltbMainMinutes'] = 600; // another source
    store.entries['e']!.auto['ids'] = {
      ...store.entries['e']!.auto['ids'] as Map,
      'hltb': '77',
    };
    store.entries['e']!.manualLink = 101; // the person's pick
    await refresh().run(store.snapshot());
    final auto = store.entries['e']!.auto;
    expect(auto['ids'], {'igdb': '101', 'hltb': '77'});
    expect(auto.containsKey('remakeOf'), isFalse);
    expect(auto['gameType'], 'main');
    expect(auto['hltbMainMinutes'], 600);
    expect(auto['released'], '2001-03-14');
  });

  test('a series fill creates rows, folds versions, hides spin-offs', () async {
    store.add('mine', 'Starfall', manualLink: 101);
    store.add('gaiden', 'Starfall Gaiden', manualLink: 109);
    store.list('L', 'Starfall', CatalogListKind.series);
    final r = await refresh().run(store.snapshot());
    final l = store.lists['L']!;
    // A series follows its collection (not the wider franchise).
    expect(
      l.source,
      const CatalogListSource(CatalogListSourceKind.collection, 9001),
    );
    final members = [for (final id in l.members) store.entries[id]!.title];
    // Release order. Old, rarely rated games are members too (the store
    // files them under "Hidden by filter"); the bundle,
    // the mod and the cancelled game are not.
    expect(members, [
      'Starfall',
      'Starfall II',
      'Starfall II: Beyond',
      'Starfall Tactics',
      'Starfall Gaiden',
      'Starfall Party', // a phone game that still runs
      'Starfall Reborn',
      'Starfall III',
    ]);
    // The hand-added entries are reused, not duplicated.
    expect(l.members.first, 'mine');
    expect(l.members, contains('gaiden'));
    expect(store.entries.length, 2 + 6);
    expect(r.created, 6);
    final created = store.entries[catalogEntryId(181)]!;
    expect(created.auto['remakeOf'], {'provider': 'igdb', 'id': '101'});
    expect(store.entries[catalogEntryId(102)]!.auto['addons'], hasLength(2));
  });

  group('phone games in a series', () {
    setUp(() {
      http = FakeCatalogHttp(lanternpondWorld(), clock: time.call);
      service = fakeService(http, time);
      store.list('L', 'Lanternpond', CatalogListKind.series);
    });
    List<String> titles() => [
      for (final id in store.lists['L']!.members) store.entries[id]!.title,
    ];
    Future<CatalogRefreshResult> pass() =>
        refresh().run(store.snapshot(), scope: const CatalogScope(force: true));

    test(
      'those that run join; an edition stands for one that is gone',
      () async {
        await pass();
        expect(titles(), [
          'Lanternpond',
          'Lanternpond Online',
          'Lanternpond Dice',
          'Lanternpond Heroes',
          'Lanternpond Pocket Complete',
        ]);
        final edition = store.entries[catalogEntryId(403)]!;
        expect(edition.auto['igdbRatings'], 52);
        // And it settles: nothing more to write.
        final again = await pass();
        expect(again.changes, isEmpty);
      },
    );

    test('an edition added by hand stands once, by its own entry', () async {
      store.add('mine', 'Lanternpond Pocket Complete', manualLink: 403);
      await pass();
      expect(store.lists['L']!.members, contains('mine'));
      expect(titles().where((t) => t.contains('Pocket')), [
        'Lanternpond Pocket Complete',
      ]);
      expect(store.entries, isNot(contains(catalogEntryId(403))));
    });

    test('past an edition that is gone too, it settles', () async {
      http.games[403] = {...http.games[403]!, 'game_status': 8};
      http.games[414] = game(
        414,
        'Lanternpond Pocket Forever',
        type: 11,
        released: DateTime.utc(2025, 6, 1).millisecondsSinceEpoch ~/ 1000,
        collections: [9201],
        parent: 403,
      );
      for (var i = 0; i < 2; i++) {
        final r = await pass();
        expect(titles().where((t) => t.contains('Pocket')), [
          'Lanternpond Pocket Forever',
        ]);
        if (i > 0) expect(r.changes, isEmpty);
      }
      // Also by an entry added by hand.
      store = FakeStore()
        ..list('L', 'Lanternpond', CatalogListKind.series)
        ..add('mine', 'Lanternpond Pocket Forever', manualLink: 414);
      ledger = MemoryCatalogLedger();
      await pass();
      expect(store.lists['L']!.members, contains('mine'));
    });

    test('a cancelled phone game leaves its place to an edition', () async {
      http.games[402] = {
        ...http.games[402]!,
        'game_status': 6,
        'platforms': [
          {'id': 55, 'name': 'Legacy Mobile Device'},
        ],
      };
      await pass();
      expect(titles(), contains('Lanternpond Pocket Complete'));
      expect((await pass()).changes, isEmpty);
    });

    test('a game that is gone stays when someone has it', () async {
      store.add('old', 'Lanternpond Pocket', manualLink: 402);
      await pass();
      expect(store.lists['L']!.members, contains('old'));
      expect(titles(), isNot(contains('Lanternpond Pocket Complete')));
    });

    test('one that shuts down later leaves for its edition', () async {
      final gone = http.games[402]!;
      http.games[402] = {...gone, 'game_status': 0};
      await pass();
      expect(titles(), contains('Lanternpond Pocket'));
      expect(titles(), isNot(contains('Lanternpond Pocket Complete')));
      http.games[402] = gone;
      await pass();
      expect(titles(), isNot(contains('Lanternpond Pocket')));
      expect(titles(), contains('Lanternpond Pocket Complete'));
    });

    // Pocket (402) and what is left of it; a port of it that is gone; a
    // console game and its phone edition that is gone.
    Map<String, Object?> javaPort() => game(
      411,
      'Lanternpond Pocket Java',
      type: 11,
      parent: 402,
      collections: [9201],
      platforms: [
        {'id': 55, 'name': 'Legacy Mobile Device'},
      ],
    );
    Map<String, Object?> forever() => game(
      414,
      'Lanternpond Pocket Forever',
      type: 11,
      released: DateTime.utc(2025, 6, 1).millisecondsSinceEpoch ~/ 1000,
      collections: [9201],
      parent: 403,
    );
    Iterable<String> pocket() => titles().where((t) => t.contains('Pocket'));
    void close(int id, [int? status = 5]) =>
        http.games[id] = {...http.games[id]!, 'game_status': status};

    test('deleting a gone phone edition keeps the console game out', () async {
      http.games[415] = game(
        415,
        'Lanternpond on the Phone',
        versionParent: 401,
        collections: [9201],
        platforms: [
          {'id': 55, 'name': 'Legacy Mobile Device'},
        ],
      );
      store.add('old', 'Lanternpond on the Phone', manualLink: 415);
      store.entries['old']!.deleted = true;
      await pass();
      expect(titles(), isNot(contains('Lanternpond')));
      expect(titles(), contains('Lanternpond Heroes'));
    });

    test('deleting a gone port keeps the edition that runs out', () async {
      http.games[411] = javaPort();
      store.add('old', 'Lanternpond Pocket Java', manualLink: 411);
      store.entries['old']!.deleted = true;
      await pass();
      expect(pocket(), isEmpty);
    });

    test('a deleted edition that closes leaves no place to a newer', () async {
      await pass();
      store.entries[catalogEntryId(403)]!.deleted = true;
      close(403);
      http.games[414] = forever();
      await pass();
      // The store drops a deleted entry from its lists.
      store.lists['L']!.members.remove(catalogEntryId(403));
      expect(pocket(), isEmpty);
      expect((await pass()).changes, isEmpty);
    });

    group('turned down in the list, a game stays out as its edition', () {
      test('when it closes', () async {
        close(402, 0);
        await pass();
        expect(pocket(), ['Lanternpond Pocket']);
        store.lists['L']!.refused.add(catalogEntryId(402));
        close(402);
        await pass();
        expect(pocket(), isEmpty);
        expect((await pass()).changes, isEmpty);
        // Counted again, it stands.
        store.lists['L']!.refused.clear();
        await pass();
        expect(pocket(), ['Lanternpond Pocket Complete']);
      });

      test('when the edition closes too, or the game runs again', () async {
        await pass();
        store.lists['L']!.refused.add(catalogEntryId(403));
        await pass();
        // Turned down itself: still the catalogue's member, not shown.
        expect(pocket(), ['Lanternpond Pocket Complete']);
        close(403);
        http.games[414] = forever();
        await pass();
        expect(pocket(), isEmpty);
        close(402, 0);
        await pass();
        expect(pocket(), isEmpty);
      });

      test('but one somebody has comes in, and a console game stays', () async {
        close(402, 0);
        store.add('hd', 'Lanternpond HD', manualLink: 416);
        http.games[416] = game(
          416,
          'Lanternpond HD',
          type: 9,
          parent: 401,
          collections: [9201],
        );
        store.add('first', 'Lanternpond', manualLink: 401);
        await pass();
        // The remaster doesn't count: the original goes on as it is.
        store.lists['L']!.refused.addAll(['hd', catalogEntryId(402)]);
        store.add('mine', 'Lanternpond Pocket Complete', manualLink: 403);
        close(402);
        await pass();
        expect(store.lists['L']!.members, containsAll(['first', 'mine']));
      });
    });

    test('a remaster turned down leaves the listed original alone', () async {
      await pass();
      http.games[416] = game(
        416,
        'Lanternpond HD',
        type: 9,
        parent: 401,
        collections: [9201],
      );
      store.add('hd', 'Lanternpond HD', manualLink: 416);
      await pass();
      store.lists['L']!.refused.add('hd');
      expect((await pass()).listsChanged, 0);
      expect(titles(), contains('Lanternpond'));
    });

    Map<String, Object?> hd() => game(
      416,
      'Lanternpond HD',
      type: 9,
      ratings: 3,
      parent: 401,
      collections: [9201],
    );

    test('a game added by hand is not lost to a refused remaster', () async {
      http.games[416] = hd();
      await pass();
      store.add('hd', 'Lanternpond HD', manualLink: 416);
      store.lists['L']!.refused.add('hd');
      await pass();
      // Typed, and matched in the same pass that checks the list.
      store.add('typed', 'Lanternpond');
      await pass();
      expect(store.lists['L']!.members, contains('typed'));
      store.lists['L']!.refused.add(catalogEntryId(403));
      close(403);
      http.games[414] = forever();
      store.add('left', 'Lanternpond Pocket Forever');
      await pass();
      expect(store.lists['L']!.members, contains('left'));
    });

    test('a console game comes back though its remaster is refused', () async {
      http.games[416] = hd();
      await pass();
      store.add('hd', 'Lanternpond HD', manualLink: 416);
      store.lists['L']!.refused.add('hd');
      final original = http.games.remove(401)!;
      await pass();
      expect(titles(), isNot(contains('Lanternpond')));
      http.games[401] = original;
      await pass();
      expect(titles(), contains('Lanternpond'));
      // And its remaster keeps its own ratings.
      expect(store.entries['hd']!.auto['igdbRatings'], 3);
    });

    test('a removal that arrives after the edition came in holds', () async {
      close(402, 0);
      await pass();
      close(402);
      await pass(); // this device swaps them
      expect(pocket(), ['Lanternpond Pocket Complete']);
      store.lists['L']!.refused.add(catalogEntryId(402));
      await pass();
      expect(pocket(), isEmpty);
      expect((await pass()).changes, isEmpty);
    });

    test('tidying the old entry away leaves the edition in place', () async {
      close(402, 0);
      await pass();
      close(402);
      await pass();
      store.entries[catalogEntryId(402)]!.deleted = true;
      expect((await pass()).listsChanged, 0);
      expect(pocket(), ['Lanternpond Pocket Complete']);
    });

    test('deleting a duplicate turns nothing down', () async {
      close(402, 0);
      await pass();
      store.add('twin', 'Lanternpond Pocket', manualLink: 402);
      await pass();
      expect(store.lists['L']!.members, contains('twin'));
      store.entries['twin']!.deleted = true;
      await pass();
      store.lists['L']!.members.remove('twin');
      expect(pocket(), ['Lanternpond Pocket']);
      close(402);
      await pass();
      expect(pocket(), ['Lanternpond Pocket Complete']);
    });

    test('a deleted game stays out of a list with only its edition', () async {
      http.games[402] = {...http.games[402]!, 'collections': <int>[]};
      store.add('old', 'Lanternpond Pocket', manualLink: 402);
      store.entries['old']!.deleted = true;
      await pass();
      expect(pocket(), isEmpty);
      expect(titles(), contains('Lanternpond Heroes'));
    });

    test('a removed game stays out when it leaves the series too', () async {
      close(402, 0);
      await pass();
      store.lists['L']!.refused.add(catalogEntryId(402));
      close(402);
      http.games[402] = {...http.games[402]!, 'collections': <int>[]};
      await pass();
      expect(pocket(), isEmpty);
      expect((await pass()).changes, isEmpty);
    });

    test('deleting an edition of an edition keeps the game out', () async {
      for (final (id, up) in [(417, 401), (418, 417)]) {
        http.games[id] = game(
          id,
          'Lanternpond Port $id',
          type: 11,
          parent: up,
          collections: [9201],
        );
      }
      store.add('old', 'Lanternpond Port 418', manualLink: 418);
      store.entries['old']!.deleted = true;
      await pass();
      expect(titles().where((t) => t.contains('Port')), isEmpty);
      expect(titles(), isNot(contains('Lanternpond')));
    });

    test('a deleted game stays out as an edition filled elsewhere', () async {
      store.add('old', 'Lanternpond Pocket', manualLink: 402);
      store.entries['old']!.deleted = true;
      store.add(
        catalogEntryId(403),
        'Lanternpond Pocket Complete',
        manualLink: 403,
      );
      await pass();
      expect(pocket(), isEmpty);
    });

    test('an entry made while the original ran gets its ratings', () async {
      close(402, 0);
      store.add('mine', 'Lanternpond Pocket Complete', manualLink: 403);
      await pass();
      expect(store.entries['mine']!.auto['igdbRatings'], 7);
      close(402);
      time.now = time.now.add(const Duration(days: 8));
      await refresh().run(store.snapshot()); // an ordinary weekly pass
      expect(store.entries['mine']!.auto['igdbRatings'], 52);
      expect((await pass()).changes, isEmpty);
    });

    test('the ratings come from past every gone game before it', () async {
      close(403);
      http.games[414] = forever();
      await pass();
      final entry = store.entries[catalogEntryId(414)]!;
      expect(entry.auto['igdbRatings'], 52);
      expect((await pass()).changes, isEmpty);
    });

    test('a deleted game does not come back as its edition', () async {
      store.add('old', 'Lanternpond Pocket', manualLink: 402);
      store.entries['old']!.deleted = true;
      await pass();
      expect(titles().where((t) => t.contains('Pocket')), isEmpty);
    });
  });

  test(
    'two devices filling the same series converge on the same ids',
    () async {
      store.list('L', 'Starfall', CatalogListKind.series);
      await refresh().run(store.snapshot());
      final a = store.lists['L']!.members;

      final store2 = FakeStore()..list('L', 'Starfall', CatalogListKind.series);
      final http2 = FakeCatalogHttp(starfallWorld(), clock: time.call);
      await CatalogRefresh(
        fakeService(http2, time),
        MemoryCatalogLedger(),
        store2,
        now: time.call,
      ).run(store2.snapshot());
      expect(store2.lists['L']!.members, a);
      expect(a, contains(catalogEntryId(102)));
      expect(catalogEntryId(102), catalogEntryId(102));
      expect(catalogEntryId(102), isNot(catalogEntryId(101)));
    },
  );

  test('a removed fill entry is not brought back', () async {
    store.list('L', 'Starfall', CatalogListKind.series);
    await refresh().run(store.snapshot());
    store.entries[catalogEntryId(211)]!.deleted = true;
    final r = await refresh().run(
      store.snapshot(),
      scope: const CatalogScope(force: true),
    );
    expect(store.lists['L']!.members, isNot(contains(catalogEntryId(211))));
    expect(r.created, 0);
  });

  // media.md §10: "a person's additions, exclusions and deletions stay".
  // A deleted hand-added or imported entry is a deletion too: the list must
  // not create a catalogue entry for the same game in its place.
  group('a deleted hand-added entry is not replaced by a new one', () {
    test('linked to the member itself', () async {
      store.add('hand', 'Starfall II', manualLink: 102);
      store.list('L', 'Starfall', CatalogListKind.series);
      await refresh().run(store.snapshot());
      expect(store.lists['L']!.members, contains('hand'));
      store.entries['hand']!.deleted = true;
      time.now = time.now.add(const Duration(days: 8));
      final r = await refresh().run(
        store.snapshot(),
        scope: const CatalogScope(force: true),
      );
      expect(store.entries, isNot(contains(catalogEntryId(102))));
      expect(store.lists['L']!.members, isNot(contains(catalogEntryId(102))));
      expect(r.created, 0);
    });

    test('linked to a re-release standing for the original', () async {
      store.add('old', 'Starfall', manualLink: 151);
      store.list('L', 'Starfall', CatalogListKind.series);
      await refresh().run(store.snapshot());
      expect(store.lists['L']!.members.first, 'old');
      store.entries['old']!.deleted = true;
      final r = await refresh().run(
        store.snapshot(),
        scope: const CatalogScope(force: true),
      );
      expect(store.entries, isNot(contains(catalogEntryId(101))));
      expect(store.entries, isNot(contains(catalogEntryId(151))));
      expect(r.created, 0);
    });

    test('a live entry for the game still counts', () async {
      store.add('a', 'Starfall II', manualLink: 102);
      store.add('b', 'Starfall II (copy)', manualLink: 102);
      store.list('L', 'Starfall', CatalogListKind.series);
      await refresh().run(store.snapshot());
      store.entries['a']!.deleted = true;
      await refresh().run(
        store.snapshot(),
        scope: const CatalogScope(force: true),
      );
      expect(store.lists['L']!.members, contains('b'));
      expect(store.entries, isNot(contains(catalogEntryId(102))));
    });
  });

  test('a link the catalogue does not return is retried weekly', () async {
    store.add('typo', 'Typo Link Game', manualLink: 999999);
    await refresh().run(store.snapshot());
    final n = http.igdbRequests.length;
    expect(n, greaterThan(0));
    time.now = time.now.add(const Duration(seconds: 5));
    await refresh().run(store.snapshot());
    time.now = time.now.add(const Duration(hours: 3));
    await refresh().run(store.snapshot());
    expect(http.igdbRequests.length, n);
    time.now = time.now.add(const Duration(days: 8));
    await refresh().run(store.snapshot());
    expect(http.igdbRequests.length, greaterThan(n));
    // A new link fills at once.
    store.entries['typo']!.manualLink = 102;
    final m = http.igdbRequests.length;
    await refresh().run(store.snapshot());
    expect(http.igdbRequests.length, greaterThan(m));
    expect(store.entries['typo']!.auto['ids'], {'igdb': '102'});
  });

  // Review 12-14: two entries for one game (two devices added it offline):
  // every device must pick the same one as the list member, whatever order
  // its entries arrived in, or the member flips every week.
  test('of two entries for one game, every device picks the same', () async {
    Future<List<String>> members(List<String> order) async {
      final s = FakeStore();
      for (final id in order) {
        s.add(id, 'Starfall II', manualLink: 102);
      }
      s.list('L', 'Starfall', CatalogListKind.series);
      await CatalogRefresh(
        service,
        MemoryCatalogLedger(),
        s,
        now: time.call,
      ).run(s.snapshot());
      return [
        for (final m in s.lists['L']!.members)
          if (order.contains(m)) m,
      ];
    }

    final a = await members(['zeta', 'alpha']);
    final b = await members(['alpha', 'zeta']);
    expect(a, hasLength(1));
    expect(b, a);
  });

  test('duplicates are reported, the hand-added entry is used', () async {
    store.list('L', 'Starfall', CatalogListKind.series);
    await refresh().run(store.snapshot());
    store.add('hand', 'Starfall II (my copy)', manualLink: 102);
    final r = await refresh().run(
      store.snapshot(),
      scope: const CatalogScope(force: true),
    );
    expect(r.duplicates, [
      ['hand', catalogEntryId(102)],
    ]);
    expect(store.lists['L']!.members, contains('hand'));
    expect(store.lists['L']!.members, isNot(contains(catalogEntryId(102))));
  });

  group('an entry linked to a re-release counts as its original', () {
    // Imported entries can link a remaster, port or edition instead of the
    // original; the list reuses them instead of creating the original too.
    for (final (what, link) in [
      ('a remaster', 151),
      ('an edition (version_parent)', 152),
    ]) {
      test(what, () async {
        store.add('old', 'Starfall', manualLink: link);
        store.list('L', 'Starfall', CatalogListKind.series);
        await refresh().run(store.snapshot());
        final members = store.lists['L']!.members;
        expect(store.entries, isNot(contains(catalogEntryId(101))));
        expect(members.where((m) => m == 'old'), hasLength(1));
        expect(members.first, 'old'); // the original's place (2001)
        expect(members, isNot(contains(catalogEntryId(link))));
      });
    }

    test('a port outside the collection', () async {
      final world = [
        for (final g in starfallWorld())
          g['id'] == 101
              ? {
                  ...g,
                  'ports': [153],
                }
              : g,
        game(
          153,
          'Starfall',
          type: 11,
          released: DateTime.utc(2009).millisecondsSinceEpoch ~/ 1000,
          parent: 101,
          ratings: 12,
        ),
      ];
      http = FakeCatalogHttp(world, clock: time.call);
      service = fakeService(http, time);
      store.add('old', 'Starfall', manualLink: 153);
      store.list('L', 'Starfall', CatalogListKind.series);
      await refresh().run(store.snapshot());
      expect(store.entries, isNot(contains(catalogEntryId(101))));
      expect(store.lists['L']!.members.first, 'old');
    });

    test('entries for both stay members', () async {
      store.add('orig', 'Starfall', manualLink: 101);
      store.add('hd', 'Starfall HD', manualLink: 151);
      store.list('L', 'Starfall', CatalogListKind.series);
      await refresh().run(store.snapshot());
      expect(store.lists['L']!.members, containsAll(['orig', 'hd']));
      expect(store.entries, isNot(contains(catalogEntryId(101))));
    });
  });

  test('a Series list of films or shows does not follow IGDB', () async {
    store.add('film', 'Starfall: The Movie', type: 'Movie');
    store.list('L', 'Starfall', CatalogListKind.series, manual: {'film'});
    final r = await refresh().run(store.snapshot());
    expect(store.lists['L']!.source, isNull);
    expect(store.lists['L']!.members, isEmpty); // nothing filled in
    expect(r.created, 0);
    expect(http.requests, isEmpty);
  });

  test('a mixed list keeps following IGDB for its games only', () async {
    // A franchise list with a game and a film: the games come from IGDB,
    // the film stays where the person put it.
    store.add('game', 'Starfall', manualLink: 101);
    store.add('film', 'Starfall: The Movie', type: 'Movie');
    store.list(
      'L',
      'Starfall',
      CatalogListKind.series,
      manual: {'game', 'film'},
    );
    await refresh().run(store.snapshot());
    final l = store.lists['L']!;
    expect(l.source, isNotNull);
    expect(l.members, contains('game'));
    expect(l.members, isNot(contains('film')));
    expect(l.members.length, greaterThan(1)); // other games filled in
    expect(store.entries['film']!.deleted, isFalse);
    // A new release still arrives a week later.
    http.games[120] = game(
      120,
      'Starfall IV',
      status: 2,
      collections: [9001],
      released: DateTime.utc(2028, 1, 1).millisecondsSinceEpoch ~/ 1000,
    );
    time.now = time.now.add(const Duration(days: 8));
    await refresh().run(store.snapshot());
    expect(store.lists['L']!.members, contains(catalogEntryId(120)));
  });

  test('a followed list never drops a film or show member', () async {
    store.list('L', 'Starfall', CatalogListKind.series);
    await refresh().run(store.snapshot());
    final l = store.lists['L']!;
    expect(l.source, isNotNull);
    // A film and a show end up among the automatic members (an import, an
    // older device): the catalogue never takes them out.
    store.add('film', 'Starfall: The Movie', type: 'Movie');
    store.add('show', 'Starfall: The Series', type: 'Show');
    l.members.addAll(['film', 'show']);
    time.now = time.now.add(const Duration(days: 8));
    await refresh().run(store.snapshot());
    expect(l.members, containsAll(['film', 'show']));
    for (final w in store.writes) {
      for (final c in w) {
        if (c is CatalogListAuto) {
          expect(c.drop, isNot(contains('film')));
          expect(c.drop, isNot(contains('show')));
        }
      }
    }
  });

  test('an already linked list of only films is left alone', () async {
    store.add('film', 'Starfall: The Movie', type: 'Movie');
    store.list('L', 'Starfall', CatalogListKind.series, manual: {'film'});
    store.lists['L']!.source = const CatalogListSource(
      CatalogListSourceKind.collection,
      9001,
    );
    final r = await refresh().run(store.snapshot());
    expect(store.lists['L']!.members, isEmpty);
    expect(r.created, 0);
    expect(http.igdbRequests, isEmpty);
  });

  test('a developer list fills from developer credits', () async {
    store.list('D', 'Brightmoth Works', CatalogListKind.developer);
    await refresh().run(store.snapshot());
    final l = store.lists['D']!;
    expect(
      l.source,
      const CatalogListSource(CatalogListSourceKind.company, 7001),
    );
    expect(l.members, isNotEmpty);
  });

  test('membership is checked weekly, not on every open', () async {
    store.list('L', 'Starfall', CatalogListKind.series);
    await refresh().run(store.snapshot());
    final n = http.igdbRequests.length;
    await refresh().run(store.snapshot());
    expect(http.igdbRequests.length, n);
    // A new release appears by itself after a week.
    http.games[120] = game(
      120,
      'Starfall IV',
      status: 2,
      collections: [9001],
      released: DateTime.utc(2028, 1, 1).millisecondsSinceEpoch ~/ 1000,
    );
    time.now = time.now.add(const Duration(days: 8));
    await refresh().run(store.snapshot());
    expect(store.lists['L']!.members.last, catalogEntryId(120));
  });

  test('offline: stops, keeps what it has, marks nothing', () async {
    store.add('e1', 'Starfall II');
    http.offline = true;
    final r = await refresh().run(store.snapshot());
    expect(r.offline, isTrue);
    expect(store.writes, isEmpty);
    expect(ledger.times, isEmpty);
    http.offline = false;
    final again = await refresh().run(store.snapshot());
    expect(again.matched, 1);
  });

  test('a wrong key stops the pass and is reported', () async {
    final bad = FakeCatalogHttp(starfallWorld(), clock: time.call);
    final svc = CatalogService(
      IgdbClient(
        bad,
        TwitchTokenClient(bad, const CatalogKey('invented-client', 'nope')),
        now: time.call,
        sleep: time.sleep,
      ),
      now: time.call,
    );
    store.add('e1', 'Starfall II');
    final r = await CatalogRefresh(
      svc,
      ledger,
      store,
      now: time.call,
    ).run(store.snapshot());
    expect(r.keyRejected, isTrue);
    expect(store.writes, isEmpty);
  });

  test('dry run computes changes and writes nothing', () async {
    store.add('e1', 'Starfall II');
    final r = await refresh(dryRun: true).run(store.snapshot());
    expect(r.changes, isNotEmpty);
    expect(store.writes, isEmpty);
    expect(ledger.times, isEmpty);
  });

  test('keepGoing false stops before the next request', () async {
    store.add('e1', 'Starfall II');
    store.list('L', 'Starfall', CatalogListKind.series);
    var calls = 0;
    final r = await refresh().run(
      store.snapshot(),
      keepGoing: () => ++calls < 2,
    );
    expect(r.stopped, isTrue);
    expect(http.igdbRequests.length, lessThanOrEqualTo(1));
  });

  test('Media closing and reopening halfway never counts a part of a list '
      'as the whole', () async {
    store.add('mine', 'Starfall', manualLink: 101);
    store.list('L', 'Starfall', CatalogListKind.series);
    await refresh().run(store.snapshot());
    final members = store.lists['L']!.members.toSet();
    expect(members, isNotEmpty);
    // Closed at the n-th question only, open again at the next one.
    for (var n = 1; n < 8; n++) {
      ledger.times.removeWhere((k, _) => k.startsWith('list:'));
      var calls = 0;
      final r = await refresh().run(
        store.snapshot(),
        keepGoing: () => ++calls != n,
      );
      expect(store.lists['L']!.members, members, reason: 'closed at $n');
      if (r.stopped) {
        expect(ledger.times.keys, isNot(contains('list:L')), reason: '$n');
      }
    }
  });

  test('the ledger file survives a restart and damage', () async {
    final dir = await Directory.systemTemp.createTemp('catalog-ledger');
    addTearDown(() => dir.delete(recursive: true));
    final f = File('${dir.path}/ledger.json');
    final a = FileCatalogLedger(f)..mark('fill:x:1', catalogNow);
    await a.save();
    expect(FileCatalogLedger(f).checked('fill:x:1'), catalogNow);
    await f.writeAsString('{not json');
    expect(FileCatalogLedger(f).checked('fill:x:1'), isNull);
  });

  group('scheduler', () {
    test('never at startup, never with Media closed, never without a key', () {
      fakeAsync((fa) {
        // Built inside the fake zone: its request queue is a future.
        service = fakeService(http, time);
        var key = true;
        final s = CatalogScheduler(
          refresh: () => key ? refresh() : null,
          snapshot: store.snapshot,
          settle: const Duration(seconds: 1),
        );
        store.add('e1', 'Starfall II');
        fa.elapse(const Duration(minutes: 5));
        expect(http.requests, isEmpty); // startup: nothing
        s.mediaShown();
        s.mediaHidden();
        fa.elapse(const Duration(minutes: 5));
        expect(http.requests, isEmpty); // closed before it settled
        key = false;
        s.mediaShown();
        fa.elapse(const Duration(seconds: 5));
        expect(http.requests, isEmpty); // no key
        key = true;
        s.changed();
        fa.elapse(const Duration(seconds: 5));
        expect(store.entries['e1']!.auto['ids'], {'igdb': '102'});
        final n = http.requests.length;
        s.changed(); // its own write: nothing due, no request
        fa.elapse(const Duration(seconds: 5));
        expect(http.requests.length, n);
        s.mediaHidden();
        fa.elapse(const Duration(hours: 3));
        expect(http.requests.length, n);
        s.dispose();
      });
    });

    test('closing Media stops a pass at the next request', () {
      fakeAsync((fa) {
        service = fakeService(http, time);
        for (var i = 0; i < 30; i++) {
          store.add('e$i', 'Unknown Title $i');
        }
        late CatalogScheduler s;
        http.intercept = (r) {
          if (r.url.host == 'api.igdb.com' && http.igdbRequests.length == 2) {
            s.mediaHidden();
          }
          return null;
        };
        s = CatalogScheduler(
          refresh: refresh,
          snapshot: store.snapshot,
          settle: const Duration(seconds: 1),
        );
        s.mediaShown();
        fa.elapse(const Duration(seconds: 30));
        expect(http.igdbRequests, isNotEmpty);
        expect(http.igdbRequests.length, lessThanOrEqualTo(3));
      });
    });
  });
}
