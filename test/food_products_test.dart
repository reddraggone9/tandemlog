import 'dart:io';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:tandemlog/domain/event.dart';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/application/food_undo_history.dart';
import 'package:tandemlog/domain/current_operation.dart';
import 'package:tandemlog/food/food_admission.dart';
import 'package:tandemlog/food/food_purchase_import.dart';
import 'package:tandemlog/food/food_record.dart';
import 'package:tandemlog/food/food_store.dart';
import 'package:tandemlog/food/inventory.dart';
import 'package:tandemlog/storage/local_profile_database.dart';
import 'package:tandemlog/storage/local_settings.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';

import 'support/frozen_recurrence_r3/current_operation.dart' as frozen;

const installation = '00000000-0000-4000-8000-000000000001';

void main() {
  late Directory root;
  late LocalProfileDatabase profile;
  late TaskStore tasks;
  late FoodStore food;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('food-products-');
    profile = await LocalProfileDatabase.open('${root.path}/profile');
    final data = await Directory('${root.path}/data').create();
    final folder = LocalLogFolder(data.path);
    tasks = await TaskStore.open(
      folder,
      profile.root,
      profileDatabase: profile,
      writerIdentity: installation,
    );
    await folder.create('$installation.applog', Uint8List(0));
    await tasks.refresh();
    food = await FoodStore.openUnified(tasks.unified!);
  });
  tearDown(() async {
    await food.close();
    await tasks.close();
    await profile.close();
    await root.delete(recursive: true);
  });

  List<FoodRecord> records() => [
    for (final action in tasks.unified!.snapshot.records)
      for (final effect in action.effects)
        if (effect.food != null) effect.food!,
  ];

  Future<void> withPeer(
    Future<void> Function(FoodStore peer, Directory data) run, {
    bool offline = false,
  }) async {
    final peerProfile = await LocalProfileDatabase.open('${root.path}/peer');
    await LocalSettings.initialize(peerProfile);
    final data = Directory('${root.path}/data');
    final peerData = offline
        ? await Directory('${root.path}/offline').create()
        : data;
    if (offline) {
      for (final file in data.listSync().whereType<File>()) {
        await file.copy('${peerData.path}/${file.uri.pathSegments.last}');
      }
    }
    final peerTasks = await TaskStore.open(
      LocalLogFolder(peerData.path),
      peerProfile.root,
      profileDatabase: peerProfile,
      writerIdentity:
          LocalSettings.protectedValues(peerProfile)['writer'] as String,
    );
    final peer = await FoodStore.openUnified(peerTasks.unified!);
    try {
      await run(peer, peerData);
    } finally {
      await peer.close();
      await peerTasks.close();
      await peerProfile.close();
    }
  }

  /// Full admission of every record must equal the incremental store state.
  void expectReplayEquivalent() {
    final full = admitFoodRecords(records()).state;
    expect(
      full.containers.map((e) => e.toJson()).toList(),
      food.state.containers.map((e) => e.toJson()).toList(),
    );
    expect(full.products.keys.toSet(), food.state.products.keys.toSet());
  }

  List<String> rows() => [
    for (final group in food.state.groups)
      '${group.details.name}|${group.details.brand}|${group.details.size}|'
          '${group.details.expiry}|${group.containers.length}',
  ];

  Future<FoodGroup> rowOf(String name, String expiry) async => food.state.groups
      .firstWhere((g) => g.details.name == name && g.details.expiry == expiry);

  test('ordinary Adds stay revision 1 and form implicit products', () async {
    await food.add(const FoodDetails(name: 'Milk', expiry: '2026-11-01'), 2);
    await food.add(const FoodDetails(name: 'Milk', expiry: '2026-11-03'), 1);
    final families = [
      for (final r in records())
        '${r.currentOperation.family}/${r.currentOperation.revision}',
    ];
    expect(families, ['container.add/1', 'container.add/1']);
    expect(food.state.products, hasLength(1));
    final product = food.state.products.values.single;
    expect(product.id, implicitFoodProductId(const FoodDetails(name: 'Milk')));
    expect(product.onHand, 3);
    expect(rows(), ['Milk|||2026-11-01|2', 'Milk|||2026-11-03|1']);
    expectReplayEquivalent();
  });

  test(
    'renaming a product renames every row of it, as one Undo action',
    () async {
      await food.add(const FoodDetails(name: 'Milk', expiry: '2026-11-01'), 2);
      await food.add(const FoodDetails(name: 'Milk', expiry: '2026-11-03'), 1);
      final row = await rowOf('Milk', '2026-11-01');
      await food.changeDetails(
        row.containers.map((e) => e.id).toList(),
        row.details,
        const [],
        products: FoodProductChange(
          roots: [row.product],
          changes: const {'name': 'Milk 2%', 'brand': 'Great Value'},
        ),
      );
      final edit = food.lastPreparedRecords;
      expect(edit.single.currentOperation.family, 'product.edit');
      expect(FoodUndoEntry('editing', edit).label, 'editing 1 product');
      // The first edit of an implicit product records its whole description.
      expect(edit.single.operation.product, {
        'name': 'Milk 2%',
        'brand': 'Great Value',
        'size': '',
      });
      expect(rows(), [
        'Milk 2%|Great Value||2026-11-01|2',
        'Milk 2%|Great Value||2026-11-03|1',
      ]);
      expectReplayEquivalent();
      await food.undoOperations(edit);
      expect(food.lastPreparedRecords.single.createdWith, isEmpty);
      expect(rows(), ['Milk|||2026-11-01|2', 'Milk|||2026-11-03|1']);
      expectReplayEquivalent();
    },
  );

  test('renaming into an existing product merges; Undo separates', () async {
    await food.add(const FoodDetails(name: 'Milk', expiry: '2026-11-01'), 2);
    await food.add(
      const FoodDetails(name: 'Whole milk', expiry: '2026-11-01'),
      1,
    );
    final row = await rowOf('Whole milk', '2026-11-01');
    await food.changeDetails(
      row.containers.map((e) => e.id).toList(),
      row.details,
      const [],
      products: FoodProductChange(
        roots: [row.product],
        changes: const {'name': 'milk'},
      ),
    );
    final merge = food.lastPreparedRecords;
    expect(merge.map((r) => r.currentOperation.family), [
      'product.edit',
      'product.merge',
    ]);
    expect(food.state.products, hasLength(1));
    expect(rows(), ['Milk|||2026-11-01|3']);
    expectReplayEquivalent();
    await food.undoOperations(merge);
    expect(food.state.products, hasLength(2));
    expect(rows(), ['Milk|||2026-11-01|2', 'Whole milk|||2026-11-01|1']);
    expectReplayEquivalent();
  });

  test('bulk unify merges products whose new descriptions coincide', () async {
    await food.add(const FoodDetails(name: 'Bars', expiry: '2026-12-01'), 3);
    await food.add(
      const FoodDetails(name: 'Protein bar', expiry: '2026-12-01'),
      1,
    );
    await food.add(
      const FoodDetails(name: 'Quest bar', expiry: '2026-12-05'),
      1,
    );
    final selected = food.state.groups.toList();
    await food.changeDetails(
      [for (final g in selected) ...g.containers.map((e) => e.id)],
      selected.first.details,
      const [],
      products: FoodProductChange(
        roots: {for (final g in selected) g.product}.toList(),
        changes: const {'name': 'Protein bar', 'brand': 'Quest'},
      ),
    );
    expect(food.state.products, hasLength(1));
    // The product with the most containers keeps its identity.
    expect(
      food.state.products.keys.single,
      implicitFoodProductId(const FoodDetails(name: 'Bars')),
    );
    expect(rows(), [
      'Protein bar|Quest||2026-12-01|4',
      'Protein bar|Quest||2026-12-05|1',
    ]);
    expectReplayEquivalent();
  });

  test('Add joins a product by case-insensitive description', () async {
    await food.add(const FoodDetails(name: 'Milk', expiry: '2026-11-01'), 1);
    final row = await rowOf('Milk', '2026-11-01');
    await food.changeDetails(
      [row.containers.single.id],
      row.details,
      const [],
      products: FoodProductChange(
        roots: [row.product],
        changes: const {'name': 'Milk 2%'},
      ),
    );
    await food.add(const FoodDetails(name: 'milk 2%', expiry: '2026-11-01'), 1);
    expect(food.lastPreparedRecords.single.currentOperation.revision, 2);
    expect(rows(), ['Milk 2%|||2026-11-01|2']);
    // The renamed product's old description now names a new product.
    await food.add(const FoodDetails(name: 'Milk', expiry: '2026-11-01'), 1);
    expect(food.lastPreparedRecords.map((r) => r.currentOperation.family), [
      'product.edit',
      'container.add',
    ]);
    expect(food.state.products, hasLength(2));
    expect(rows(), ['Milk 2%|||2026-11-01|2', 'Milk|||2026-11-01|1']..sort());
    expectReplayEquivalent();
  });

  test('keep-at-least minimums list products running low', () async {
    await food.add(const FoodDetails(name: 'Milk', expiry: '2026-11-01'), 1);
    final row = await rowOf('Milk', '2026-11-01');
    await food.changeDetails(
      [row.containers.single.id],
      row.details,
      const [],
      products: FoodProductChange(
        roots: [row.product],
        changes: const {
          'minimum': 2,
          'links': ['https://www.walmart.com/ip/10450114'],
        },
      ),
    );
    expect(food.state.runningLow.single.name, 'Milk');
    expect(food.state.runningLow.single.onHand, 1);
    expect(food.state.runningLow.single.links, [
      'https://www.walmart.com/ip/10450114',
    ]);
    await food.add(const FoodDetails(name: 'Milk', expiry: '2026-11-04'), 1);
    expect(food.state.runningLow, isEmpty);
    await food.remove([
      for (final g in food.state.groups) g.containers.first.id,
    ]);
    // A product with no containers left still shows (decision 5).
    expect(food.state.runningLow.single.onHand, 0);
    expectReplayEquivalent();
  });

  test('tags: one action with Add, one for a rename, one Undo each', () async {
    await food.add(
      const FoodDetails(name: 'Ginger chews', expiry: '2026-11-01'),
      1,
      addTags: const ['Snacks > Candy'],
    );
    expect(
      [for (final r in food.lastPreparedRecords) r.operation.action],
      [FoodAction.product, FoodAction.add],
    );
    expect(
      records().first.currentOperation.revision,
      3,
      reason: 'an app without tags stops instead of dropping them',
    );
    await food.add(
      const FoodDetails(name: 'Lemon drops', expiry: '2026-11-02'),
      1,
      addTags: const ['Snacks > Candy > Hard candy'],
    );
    final edit = records().first;
    expect(FoodRecord.decode(edit.encode()).encode(), edit.encode());
    expect(
      () => frozen.CurrentOperation.decode(edit.encode(), module: 'food'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('Update the app; history was preserved'),
        ),
      ),
    );
    for (final wrong in [1, 2]) {
      final forged = jsonDecode(edit.encode()) as Map<String, dynamic>;
      (forged['operation'] as Map)['revision'] = wrong;
      expect(
        () => FoodRecord.decode(jsonEncode(forged)),
        throwsFormatException,
      );
    }
    // The same food again keeps its tag and writes a plain Add.
    await food.add(
      const FoodDetails(name: 'Ginger chews', expiry: '2026-12-01'),
      1,
    );
    expect(food.lastPreparedRecords, hasLength(1));
    List<String> tags(String name) =>
        food.state.products.values.firstWhere((p) => p.name == name).tags;
    expect(tags('Ginger chews'), ['Snacks > Candy']);

    final planned = await food.renameTag('Snacks > Candy', 'Sweets');
    expect(planned, hasLength(2));
    expect(tags('Lemon drops'), ['Sweets > Hard candy']);
    final renamed = food.lastPreparedRecords;
    expectReplayEquivalent();
    await food.undoOperations(renamed);
    expect(tags('Lemon drops'), ['Snacks > Candy > Hard candy']);
    expect(tags('Ginger chews'), ['Snacks > Candy']);
    final count = records().length;
    expect(await food.renameTag('Sweets', null), isEmpty);
    expect(records(), hasLength(count), reason: 'nothing to change');
    expectReplayEquivalent();
  });

  test('two devices tag different foods and both changes stay', () async {
    await food.add(const FoodDetails(name: 'Milk', expiry: '2026-11-01'), 1);
    await food.add(const FoodDetails(name: 'Oats', expiry: '2026-11-01'), 1);
    String id(String name) => implicitFoodProductId(FoodDetails(name: name));
    await withPeer((peer, _) async {
      await peer.changeTags({
        id('Milk'): (tags) => changeFoodTags(tags, add: ['Dairy']),
      });
    });
    await food.changeTags({
      id('Oats'): (tags) => changeFoodTags(tags, add: ['Breakfast']),
      id('Milk'): (tags) => changeFoodTags(tags, add: ['Breakfast']),
    });
    expect(food.state.products[id('Milk')]!.tags, ['Breakfast', 'Dairy']);
    expect(food.state.products[id('Oats')]!.tags, ['Breakfast']);
    expectReplayEquivalent();
  });

  group('purchase import', () {
    test('new containers of a tagged food have its tags', () async {
      await food.add(
        const FoodDetails(name: 'Milk', expiry: '2026-11-01'),
        1,
        addTags: const ['Dairy'],
      );
      await food.commitPurchaseImport(
        FoodPurchaseImportPlan(
          space: food.space,
          importId: '11111111-1111-4111-8111-111111111111',
          sourceSha256: 'a' * 64,
          lines: [
            FoodPurchaseLine(
              sourceKind: 'ynab',
              sourceKey: 'txn-9#1',
              date: '2026-12-01',
              store: 'Walmart',
              amount: 696,
              quantity: 2,
              name: 'milk',
            ),
          ],
        ),
      );
      final inbox = food.state
          .view(FoodView.inbox, tags: {'Dairy'})
          .single
          .containers;
      expect(inbox, hasLength(2));
      expect(food.state.products.values.single.tags, ['Dairy']);
    });

    FoodPurchaseImportPlan plan(
      List<FoodPurchaseLine> lines, {
      String importId = '11111111-1111-4111-8111-111111111111',
    }) => FoodPurchaseImportPlan(
      space: food.space,
      importId: importId,
      sourceSha256: 'a' * 64,
      lines: lines,
    );
    FoodPurchaseLine milk({int quantity = 3, int amount = 1044}) =>
        FoodPurchaseLine(
          sourceKind: 'ynab',
          sourceKey: 'txn-1#2',
          date: DateTime.now().toUtc().toIso8601String().substring(0, 10),
          store: 'Walmart',
          amount: amount,
          quantity: quantity,
          name: 'milk',
          link: 'https://www.walmart.com/ip/10450114',
        );

    test(
      'purchase import refusal runs before reservation and leaves no bytes',
      () async {
        final before = records().length;
        final report = await food.dryRunPurchaseImport(plan([milk()]));
        expect(report.status, FoodPurchaseImportStatus.ready);
        await expectLater(
          food.commitPurchaseImport(plan([milk()]), canCommit: () => false),
          throwsA(isA<StaleFoodState>()),
        );
        expect(records().length, before);
        expect(food.state.catalog.purchases, isEmpty);
        expect(tasks.unified!.hasPending, false);
      },
    );

    test(
      'links recent hand entries and creates the rest in the Inbox',
      () async {
        await food.add(
          const FoodDetails(name: 'Milk', expiry: '2026-11-01'),
          1,
        );
        final hand = food.state.containers.single.id;
        final dry = await food.dryRunPurchaseImport(plan([milk()]));
        expect(dry.status, FoodPurchaseImportStatus.ready);
        expect(dry.lines.single.matched, [hand]);
        expect(dry.lines.single.created, hasLength(2));
        final before = records().length;
        expect(records().length, before);
        final report = await food.commitPurchaseImport(plan([milk()]));
        expect(report.lines.single.matched, [hand]);
        final product = food.state.products.values.single;
        expect(product.onHand, 3);
        expect(product.links, ['https://www.walmart.com/ip/10450114']);
        expect(product.last!.unitCost, closeTo(348, .001));
        expect(food.state.view(FoodView.inbox).single.containers, hasLength(2));
        expect(food.state.containers.map((c) => c.purchase).toSet(), {
          milk().purchaseId,
        });
        expectReplayEquivalent();
        // A retry writes nothing.
        final count = records().length;
        final retry = await food.commitPurchaseImport(plan([milk()]));
        expect(retry.status, FoodPurchaseImportStatus.committed);
        expect(records().length, count);
        // A different value for the same receipt line fails before writing.
        await expectLater(
          food.dryRunPurchaseImport(plan([milk(amount: 999)])),
          throwsFormatException,
        );
      },
    );

    test('immutable receipt retry survives rename and merge', () async {
      final receipt = plan([milk(quantity: 2)]);
      await food.commitPurchaseImport(receipt);
      final original = food.state.products.keys.single;
      await food.changeDetails(
        [food.state.containers.first.id],
        const FoodDetails(name: 'milk'),
        [],
        products: FoodProductChange(
          roots: [original],
          changes: const {'name': 'Milk 2%'},
        ),
      );
      final before = records().length;
      expect(
        (await food.commitPurchaseImport(receipt)).status,
        FoodPurchaseImportStatus.committed,
      );
      expect(records().length, before);
      await food.add(const FoodDetails(name: 'Other milk'), 1);
      await food.changeDetails(
        [food.state.containers.first.id],
        const FoodDetails(name: 'milk'),
        [],
        products: FoodProductChange(
          roots: [original],
          changes: const {'name': 'Other milk'},
        ),
      );
      expect(
        (await food.commitPurchaseImport(receipt)).status,
        FoodPurchaseImportStatus.committed,
      );
      expectReplayEquivalent();
    });

    test('Undo then retry preserves immutable import as a no-op', () async {
      final receipt = plan([milk(quantity: 2)]);
      await food.commitPurchaseImport(receipt);
      await food.undoOperations(food.lastPreparedRecords);
      final before = records().length;
      expect(
        (await food.commitPurchaseImport(receipt)).status,
        FoodPurchaseImportStatus.committed,
      );
      expect(records().length, before);
      expect(food.state.active, isEmpty);
      expectReplayEquivalent();
    });

    test(
      'offline same-receipt imports converge and retain both birth bases',
      () async {
        final receipt = plan([milk(quantity: 2)]);
        await withPeer((peer, peerData) async {
          await food.commitPurchaseImport(receipt);
          await peer.commitPurchaseImport(receipt);
          // Each installation edits its own original birth before sync.
          await food.changeDetails(
            [food.state.containers.first.id],
            const FoodDetails(name: 'milk', location: 'Pantry'),
            ['location'],
          );
          await peer.changeDetails(
            [peer.state.containers.last.id],
            const FoodDetails(name: 'milk', location: 'Fridge'),
            ['location'],
          );
          final log = File('${peerData.path}/${peer.writer}.applog');
          await log.copy('${root.path}/data/${peer.writer}.applog');
          await food.refresh();
          expect(food.state.active, hasLength(2));
          expect(food.state.catalog.purchases, hasLength(1));
          expect(food.state.containers.map((c) => c.details.location).toSet(), {
            'Pantry',
            'Fridge',
          });
          expectReplayEquivalent();
          final combined = records();
          final reverse = admitFoodRecords(combined.reversed.toList()).state;
          expect(
            reverse.containers.map((c) => c.toJson()).toList(),
            food.state.containers.map((c) => c.toJson()).toList(),
          );
        }, offline: true);
      },
    );

    test(
      'concurrent receipt matching reconciles hand entries against new units',
      () async {
        final receipt = plan([milk(quantity: 2)]);
        await withPeer((peer, peerData) async {
          await food.add(const FoodDetails(name: 'milk'), 1);
          final hand = food.state.containers.single.id;
          await food.commitPurchaseImport(receipt);
          await peer.commitPurchaseImport(receipt);
          await File(
            '${peerData.path}/${peer.writer}.applog',
          ).copy('${root.path}/data/${peer.writer}.applog');
          await food.refresh();
          expect(food.state.active, hasLength(2));
          expect(food.state.containers.map((c) => c.id), contains(hand));
          expectReplayEquivalent();
        }, offline: true);
      },
    );

    test('concurrent hand-only claims allocate source links once', () async {
      final receipt = plan([milk(quantity: 1)]);
      await withPeer((peer, peerData) async {
        await food.add(const FoodDetails(name: 'milk'), 1);
        await peer.add(const FoodDetails(name: 'milk'), 1);
        await food.commitPurchaseImport(receipt);
        await peer.commitPurchaseImport(receipt);
        await File(
          '${peerData.path}/${peer.writer}.applog',
        ).copy('${root.path}/data/${peer.writer}.applog');
        await food.refresh();
        expect(food.state.active, hasLength(2));
        expect(
          food.state.containers.where((c) => c.purchase != null),
          hasLength(1),
        );
        expectReplayEquivalent();
      }, offline: true);
    });

    test(
      'independent edit protects surplus receipt identity; Undo hides only surplus',
      () async {
        final receipt = plan([milk(quantity: 2)]);
        await withPeer((peer, peerData) async {
          await food.add(const FoodDetails(name: 'milk'), 1);
          await food.commitPurchaseImport(receipt);
          await peer.commitPurchaseImport(receipt);
          final surplus = importedFoodContainerId(milk().purchaseId, 1);
          await peer.changeDetails(
            [surplus],
            const FoodDetails(name: 'milk', location: 'Desk'),
            ['location'],
          );
          final edit = peer.lastPreparedRecords;
          Future<void> sync() async {
            await File(
              '${peerData.path}/${peer.writer}.applog',
            ).copy('${root.path}/data/${peer.writer}.applog');
            await food.refresh();
            expectReplayEquivalent();
          }

          await sync();
          final protected = food.state.containers.firstWhere(
            (c) => c.id == surplus,
          );
          expect(protected.details.location, 'Desk');
          expect(protected.purchase, isNull);
          expect(
            food.state.containers.where((c) => c.purchase != null),
            hasLength(2),
          );
          await peer.undoOperations(edit);
          await sync();
          expect(food.state.active, hasLength(2));
          expect(
            food.state.containers.map((c) => c.id),
            isNot(contains(surplus)),
          );
        }, offline: true);
      },
    );

    test('Undo of an import removes containers and the purchase', () async {
      await food.commitPurchaseImport(plan([milk(quantity: 2)]));
      expect(food.state.active, hasLength(2));
      await food.undoOperations(food.lastPreparedRecords);
      expect(food.state.active, isEmpty);
      expect(food.state.catalog.purchases, isEmpty);
      expectReplayEquivalent();
    });

    group('shelf life', () {
      final today = DateTime.now().toUtc().toIso8601String().substring(0, 10);
      const second = '22222222-2222-4222-8222-222222222222';
      Future<String> keepMilk(
        FoodStore store,
        Object? keepsFor, {
        String location = '',
      }) async {
        if (store.state.containers.isEmpty) {
          await store.add(FoodDetails(name: 'milk', location: location), 1);
          // Outside the receipt matching window, so imports create new units.
        }
        final root = store.state.products.keys.single;
        await store.changeDetails(
          [store.state.containers.first.id],
          const FoodDetails(name: 'milk'),
          [],
          products: FoodProductChange(
            roots: [root],
            changes: {'keepsFor': keepsFor},
          ),
        );
        return root;
      }

      FoodPurchaseLine old({int quantity = 2, String key = 'txn-9#1'}) =>
          FoodPurchaseLine(
            sourceKind: 'ynab',
            sourceKey: key,
            date: '2026-01-31',
            store: 'Walmart',
            amount: 500,
            quantity: quantity,
            name: 'milk',
          );

      test('Keeps for is product.edit revision 2 and round-trips', () async {
        final root = await keepMilk(food, {'count': 2, 'unit': 'week'});
        final edit = records().last;
        expect(edit.currentOperation.family, 'product.edit');
        expect(edit.currentOperation.revision, 2);
        expect(FoodRecord.decode(edit.encode()).encode(), edit.encode());
        expect(
          food.state.products[root]!.keepsFor,
          const FoodKeepsFor(2, 'week'),
        );
        await keepMilk(food, null);
        expect(records().last.currentOperation.revision, 2);
        expect(food.state.products[root]!.keepsFor, isNull);
        await food.undoOperations(food.lastPreparedRecords);
        expect(
          food.state.products[root]!.keepsFor,
          const FoodKeepsFor(2, 'week'),
        );
        expectReplayEquivalent();
      });

      test(
        'an install from before Keeps for stops at both new revisions and reads the rest',
        () async {
          await keepMilk(food, {
            'count': 1,
            'unit': 'week',
          }, location: 'Fridge');
          await food.commitPurchaseImport(plan([old()]));
          final revisions = <String>{};
          for (final record in records()) {
            final op = record.currentOperation;
            final newer =
                (op.family == 'product.edit' && op.revision == 2) ||
                (op.family == 'container.add' && op.revision == 3);
            revisions.add('${op.family} r${op.revision}');
            // The decoder of a build that predates this format.
            if (newer) {
              expect(
                () => frozen.CurrentOperation.decode(
                  record.encode(),
                  module: 'food',
                ),
                throwsA(
                  isA<FormatException>().having(
                    (e) => e.message,
                    'message',
                    contains('Update the app; history was preserved'),
                  ),
                ),
                reason: '${op.family} r${op.revision}',
              );
            } else {
              frozen.CurrentOperation.decode(record.encode(), module: 'food');
            }
            // A revision that does not match its payload is not this format.
            final forged = jsonDecode(record.encode()) as Map<String, dynamic>;
            (forged['operation'] as Map)['revision'] = op.revision == 1 ? 2 : 1;
            expect(
              () => FoodRecord.decode(jsonEncode(forged)),
              throwsFormatException,
            );
          }
          expect(
            revisions,
            containsAll(['product.edit r2', 'container.add r3']),
          );
        },
      );

      test('invalid Keeps for values are refused before any write', () async {
        await food.add(const FoodDetails(name: 'milk'), 1);
        final before = records().length;
        for (final bad in [
          {'count': 0, 'unit': 'day'},
          {'count': 1000, 'unit': 'day'},
          {'count': 121, 'unit': 'month'},
          {'count': 1, 'unit': 'year'},
          {'count': 1},
          '2 weeks',
        ]) {
          await expectLater(keepMilk(food, bad), throwsFormatException);
        }
        expect(records().length, before);
      });

      test(
        'import dates fresh food from the purchase day and fills the usual location',
        () async {
          await keepMilk(food, {
            'count': 1,
            'unit': 'month',
          }, location: 'Fridge');
          final dry = await food.dryRunPurchaseImport(plan([old()]));
          expect(dry.lines.single.expiry, '2026-02-28');
          expect(dry.lines.single.location, 'Fridge');
          final before = records().length;
          await food.commitPurchaseImport(plan([old()]));
          final births = records()
              .skip(before)
              .where((r) => r.operation.action == FoodAction.add)
              .toList();
          expect(births.single.currentOperation.revision, 3);
          expect(
            FoodRecord.decode(births.single.encode()).encode(),
            births.single.encode(),
          );
          final imported = food.state.containers
              .where((c) => c.purchase != null)
              .toList();
          expect(imported, hasLength(2));
          for (final c in imported) {
            expect(c.details.expiry, '2026-02-28');
            expect(c.details.estimated, true);
            expect(c.details.location, 'Fridge');
          }
          expect(
            food.state.view(FoodView.inbox).expand((g) => g.containers),
            hasLength(1),
          );
          // A retry finds the purchase and writes nothing.
          final after = records().length;
          await food.commitPurchaseImport(plan([old()]));
          expect(records().length, after);
          expectReplayEquivalent();
          await food.undoOperations(records().skip(before).toList());
          expect(
            food.state.containers.where((c) => c.purchase != null),
            isEmpty,
          );
          expectReplayEquivalent();
        },
      );

      test(
        'food without Keeps for arrives undated in the Inbox, with its usual location',
        () async {
          await food.add(
            const FoodDetails(name: 'milk', location: 'Fridge'),
            1,
          );
          final dry = await food.dryRunPurchaseImport(plan([old()]));
          expect(dry.lines.single.expiry, isNull);
          expect(dry.lines.single.location, 'Fridge');
          await food.commitPurchaseImport(plan([old()]));
          final imported = food.state.containers
              .where((c) => c.purchase != null)
              .toList();
          expect(imported, hasLength(2));
          for (final c in imported) {
            expect(c.details.expiry, isNull);
            expect(c.details.estimated, false);
            expect(c.details.location, 'Fridge');
          }
          expect(
            food.state.view(FoodView.inbox).expand((g) => g.containers),
            hasLength(3),
          );
          expectReplayEquivalent();
        },
      );

      test(
        'a product seen for the first time stays a revision 2 birth',
        () async {
          await food.commitPurchaseImport(plan([old()]));
          final birth = records().lastWhere(
            (r) => r.operation.action == FoodAction.add,
          );
          expect(birth.currentOperation.revision, 2);
          expect(birth.operation.link!.containsKey('prefill'), false);
          expect(
            food.state.containers.every((c) => c.details.expiry == null),
            true,
          );
        },
      );

      test(
        'clearing Keeps for sends the next import back to the Inbox',
        () async {
          await keepMilk(food, {'count': 5, 'unit': 'day'});
          await food.commitPurchaseImport(plan([old(key: 'a')]));
          await keepMilk(food, null);
          await food.commitPurchaseImport(
            plan([old(key: 'b')], importId: second),
          );
          final byPurchase = {
            for (final c in food.state.containers)
              if (c.purchase != null) c.purchase!: c.details.expiry,
          };
          expect(byPurchase.values.toSet(), {'2026-02-05', null});
          // Containers already estimated keep their dates.
          expect(
            food.state.containers.where((c) => c.details.estimated == true),
            hasLength(2),
          );
        },
      );

      test(
        'duplicate offline receipts with different Keeps for are both admitted',
        () async {
          await food.add(const FoodDetails(name: 'milk'), 1);
          await withPeer((peer, peerData) async {
            await keepMilk(food, {'count': 2, 'unit': 'week'});
            await keepMilk(peer, {'count': 5, 'unit': 'day'});
            await food.commitPurchaseImport(plan([old()]));
            await peer.commitPurchaseImport(plan([old()]));
            await File(
              '${peerData.path}/${peer.writer}.applog',
            ).copy('${root.path}/data/${peer.writer}.applog');
            await food.refresh();
            final imported = food.state.containers
                .where((c) => c.purchase != null)
                .toList();
            expect(imported, hasLength(2));
            expect(imported.map((c) => c.details.expiry).toSet(), hasLength(1));
            expect(imported.every((c) => c.details.estimated == true), true);
            expectReplayEquivalent();
          }, offline: true);
        },
      );

      test(
        'a prefilled surplus unit is still suppressed when a peer matched a hand entry',
        () async {
          await keepMilk(food, {
            'count': 2,
            'unit': 'week',
          }, location: 'Fridge');
          final receipt = plan([milk(quantity: 2)]);
          await withPeer((peer, peerData) async {
            // Only this device knows a second, recent hand entry.
            await food.add(const FoodDetails(name: 'milk'), 1);
            await food.commitPurchaseImport(receipt);
            await peer.commitPurchaseImport(receipt);
            await File(
              '${peerData.path}/${peer.writer}.applog',
            ).copy('${root.path}/data/${peer.writer}.applog');
            await food.refresh();
            expect(
              food.state.containers.where((c) => c.purchase != null),
              hasLength(2),
            );
            expect(food.state.active, hasLength(2));
            expectReplayEquivalent();
          }, offline: true);
        },
      );

      test(
        'merging keeps the shelf life only the merged-away product had',
        () async {
          await food.add(const FoodDetails(name: 'Carrots'), 2);
          await food.add(const FoodDetails(name: 'Carrot'), 1);
          final carrot = food.state.containers.firstWhere(
            (c) => c.details.name == 'Carrot',
          );
          await food.changeDetails(
            [carrot.id],
            const FoodDetails(name: 'Carrot'),
            [],
            products: FoodProductChange(
              roots: [carrot.product],
              changes: const {
                'keepsFor': {'count': 1, 'unit': 'month'},
              },
            ),
          );
          await food.changeDetails(
            [carrot.id],
            const FoodDetails(name: 'Carrots'),
            [],
            products: FoodProductChange(
              roots: [carrot.product],
              changes: const {'name': 'Carrots'},
            ),
          );
          final merged = food.state.products.values.single;
          expect(merged.containers, 3);
          expect(merged.keepsFor, const FoodKeepsFor(1, 'month'));
          await food.undoOperations(food.lastPreparedRecords);
          expect(food.state.products, hasLength(2));
          expectReplayEquivalent();
        },
      );

      test(
        'a shelf-life list is one action: edits, a new empty product, one Undo',
        () async {
          await food.add(const FoodDetails(name: 'Grapes'), 1);
          await food.add(const FoodDetails(name: 'Milk'), 1);
          final grapes = food.state.products.values
              .firstWhere((p) => p.name == 'Grapes')
              .id;
          final before = records().length;
          expect(
            await food.applyKeepsFor([
              const FoodKeepsForEntry(
                description: FoodDetails(name: 'Absent'),
                keepsFor: null,
              ),
            ]),
            isEmpty,
          );
          expect(
            food.state.products.values.any((p) => p.name == 'Absent'),
            isFalse,
          );
          final entries = [
            FoodKeepsForEntry(
              product: grapes,
              keepsFor: const FoodKeepsFor(2, 'week'),
            ),
            const FoodKeepsForEntry(
              description: FoodDetails(name: 'Carrots, cut'),
              keepsFor: FoodKeepsFor(2, 'week'),
            ),
          ];
          final planned = await food.applyKeepsFor(entries);
          expect(planned, hasLength(2));
          final written = records().skip(before).toList();
          expect(written.map((r) => r.currentOperation.revision), [2, 2]);
          expect(tasks.unified!.snapshot.records.last.effects, hasLength(2));
          final cut = food.state.products.values.firstWhere(
            (p) => p.name == 'Carrots, cut',
          );
          expect(cut.containers, 0);
          expect(cut.keepsFor, const FoodKeepsFor(2, 'week'));
          expect(
            cut.id,
            implicitFoodProductId(const FoodDetails(name: 'Carrots, cut')),
          );
          expect(
            food.state.products[grapes]!.keepsFor,
            const FoodKeepsFor(2, 'week'),
          );
          expectReplayEquivalent();
          // The same list again writes nothing.
          expect(await food.applyKeepsFor(entries), isEmpty);
          expect(records().length, before + 2);
          // A hand entry joins the empty product.
          await food.add(const FoodDetails(name: 'carrots, cut'), 1);
          expect(
            food.state.products.values.where(
              (p) => p.name.toLowerCase() == 'carrots, cut',
            ),
            hasLength(1),
          );
          expect(food.state.products[cut.id]!.containers, 1);
          await food.undoOperations(written);
          expect(food.state.products[grapes]!.keepsFor, isNull);
          expect(food.state.products[cut.id]!.keepsFor, isNull);
          expectReplayEquivalent();
          await expectLater(
            food.applyKeepsFor([
              FoodKeepsForEntry(
                product: grapes,
                keepsFor: const FoodKeepsFor(1, 'day'),
              ),
              const FoodKeepsForEntry(
                description: FoodDetails(name: 'grapes'),
                keepsFor: FoodKeepsFor(2, 'day'),
              ),
            ]),
            throwsFormatException,
          );
        },
      );

      test(
        'usual location follows the most recently placed container',
        () async {
          await food.add(
            const FoodDetails(name: 'milk', location: 'Pantry'),
            1,
          );
          await food.add(
            const FoodDetails(name: 'milk', location: 'Fridge'),
            1,
          );
          final root = food.state.products.keys.single;
          expect(foodUsualLocation(food.state, root), 'Fridge');
          final pantry = food.state.containers.firstWhere(
            (c) => c.details.location == 'Pantry',
          );
          await food.changeDetails(
            [pantry.id],
            const FoodDetails(name: 'milk', location: 'Garage'),
            ['location'],
          );
          expect(foodUsualLocation(food.state, root), 'Garage');
          // Eaten food still says where it lived.
          await food.remove([pantry.id]);
          expect(foodUsualLocation(food.state, root), 'Garage');
          // An edit of another field is not a placement.
          final fridge = food.state.containers.firstWhere(
            (c) => c.details.location == 'Fridge',
          );
          await food.changeDetails(
            [fridge.id],
            const FoodDetails(name: 'milk', expiry: '2026-12-01'),
            ['expiry'],
          );
          expect(foodUsualLocation(food.state, root), 'Garage');
        },
      );

      test('suggested date repeats the last gap the user set', () async {
        await food.commitPurchaseImport(plan([old(key: 'a', quantity: 1)]));
        final first = food.state.containers.single;
        expect(foodSuggestedExpiry(food.state, first), isNull);
        await food.changeDetails(
          [first.id],
          const FoodDetails(name: 'milk', expiry: '2026-02-20'),
          ['expiry', 'estimated'],
        );
        await food.commitPurchaseImport(
          plan([
            FoodPurchaseLine(
              sourceKind: 'ynab',
              sourceKey: 'b',
              date: today,
              store: 'Walmart',
              amount: 500,
              quantity: 1,
              name: 'milk',
            ),
          ], importId: second),
        );
        final next = food.state.containers.firstWhere(
          (c) => c.details.expiry == null,
        );
        expect(
          foodSuggestedExpiry(food.state, next),
          const FoodKeepsFor(20, 'day').addTo(today),
        );
        // Hand entries have no purchase day, so no suggestion.
        await food.add(
          const FoodDetails(name: 'milk'),
          1,
          ids: ['00000000-0000-4000-8000-0000000000aa'],
        );
      });

      test('estimated and hand-dated containers form separate rows', () async {
        await keepMilk(food, {'count': 1, 'unit': 'month'});
        await food.commitPurchaseImport(plan([old()]));
        final one = food.state.containers.firstWhere((c) => c.purchase != null);
        expect(food.state.view(FoodView.inventory), hasLength(1));
        await food.changeDetails(
          [one.id],
          FoodDetails(name: 'milk', expiry: one.details.expiry),
          ['expiry', 'estimated'],
        );
        final rows = food.state.view(FoodView.inventory);
        expect(rows, hasLength(2));
        expect(rows.map((g) => g.estimate).toSet(), {true, false});
        expect(rows.map((g) => g.rowKey).toSet(), hasLength(2));
      });
    });
  });

  test('Add plans after newly arrived peer rename is admitted', () async {
    await food.add(const FoodDetails(name: 'Milk'), 1);
    final original = food.state.products.keys.single;
    await withPeer((peer, _) async {
      await peer.changeDetails(
        [food.state.containers.first.id],
        const FoodDetails(name: 'Milk'),
        [],
        products: FoodProductChange(
          roots: [original],
          changes: const {'name': 'Milk 2%'},
        ),
      );
      expect(food.state.products[original]!.name, 'Milk');
      await food.add(const FoodDetails(name: 'Milk'), 1);
      expect(food.state.products.values.map((p) => p.name).toSet(), {
        'Milk',
        'Milk 2%',
      });
      expectReplayEquivalent();
    });
  });

  test('edit plans merge against newly arrived peer product', () async {
    await food.add(const FoodDetails(name: 'A'), 1);
    final original = food.state.products.keys.single;
    await withPeer((peer, _) async {
      await peer.add(const FoodDetails(name: 'B'), 1);
      await food.changeDetails(
        [food.state.containers.first.id],
        const FoodDetails(name: 'A'),
        [],
        products: FoodProductChange(
          roots: [original],
          changes: const {'name': 'B'},
        ),
      );
      expect(food.state.products, hasLength(1));
      expectReplayEquivalent();
    });
  });

  test('captured merged root refuses Save without losing draft', () async {
    await food.add(const FoodDetails(name: 'A'), 1);
    await food.add(const FoodDetails(name: 'B'), 1);
    final a = food.state.products.values.firstWhere((p) => p.name == 'A');
    await food.changeDetails(
      [food.state.containers.first.id],
      const FoodDetails(name: 'A'),
      [],
      products: FoodProductChange(roots: [a.id], changes: const {'name': 'B'}),
    );
    final before = records().length;
    await expectLater(
      food.changeDetails(
        [food.state.containers.first.id],
        const FoodDetails(name: 'A'),
        [],
        products: FoodProductChange(
          roots: [a.id],
          changes: const {'minimum': 3},
        ),
      ),
      throwsFormatException,
    );
    expect(records().length, before);
  });

  test('mixed-currency typical price uses only newest currency', () {
    FoodPurchase purchase(int day, int amount, String currency) => FoodPurchase(
      id: '$day',
      product: 'milk',
      date: '2026-10-${day.toString().padLeft(2, '0')}',
      store: '',
      amount: amount,
      currency: currency,
      quantity: 1,
    );
    FoodProductSummary summary(List<FoodPurchase> purchases) =>
        FoodProductSummary(
          id: 'milk',
          name: 'Milk',
          brand: '',
          size: '',
          links: [],
          minimum: null,
          onHand: 0,
          containers: 0,
          purchases: purchases,
        );
    final purchases = [
      purchase(28, 10000, 'EUR'),
      purchase(27, 100, 'USD'),
      purchase(26, 200, 'USD'),
    ];
    expect(
      summary(purchases).typicalUnitCost(DateTime.utc(2026, 10, 28)),
      isNull,
    );
    expect(
      summary([
        ...purchases,
        purchase(25, 30000, 'EUR'),
      ]).typicalUnitCost(DateTime.utc(2026, 10, 28)),
      20000,
    );
  });

  test('receipt matching uses UTC civil-day inclusive boundaries', () {
    final times = [
      '2026-10-26T23:59:59Z',
      '2026-10-27T00:00:00Z',
      '2026-11-11T23:59:59Z',
      '2026-11-12T00:00:00Z',
    ];
    final state = projectFood([
      for (var i = 0; i < times.length; i++)
        FoodOperation(
          id: '$installation:${i + 1}',
          order: i + 1,
          action: FoodAction.add,
          targets: [
            '00000000-0000-4000-8000-${(i + 1).toString().padLeft(12, '0')}',
          ],
          details: const FoodDetails(name: 'Milk'),
          createdAt: times[i],
        ),
    ]);
    final receipt = FoodPurchaseImportPlan(
      space: food.space,
      importId: '11111111-1111-4111-8111-111111111111',
      sourceSha256: 'a' * 64,
      lines: [
        FoodPurchaseLine(
          sourceKind: 'ynab',
          sourceKey: 'utc',
          date: '2026-10-28',
          store: '',
          amount: 100,
          quantity: 4,
          name: 'Milk',
        ),
      ],
    );
    expect(planFoodPurchaseImport(state, receipt).report.lines.single.matched, [
      state.containers[1].id,
      state.containers[2].id,
    ]);
  });

  test(
    'frozen concurrent receipt replay preserves original birth references',
    () async {
      final file = File(
        'test/fixtures/food-products/concurrent-receipt.operations',
      );
      final bytes = await file.readAsBytes();
      expect(
        sha256.convert(bytes).toString(),
        '9e66d5611bfd905e7b6f8f9cbdfe8ea6718098ca127efa509ef7f9d0aa438cff',
      );
      final fixture = const LineSplitter()
          .convert(utf8.decode(bytes))
          .map(FoodRecord.decode)
          .toList();
      final full = admitFoodRecords(fixture);
      expect(full.readyIds, hasLength(6));
      expect(full.state.containers, hasLength(1));
      expect(full.state.containers.single.details.location, 'Fridge');
      expect(full.births.values.single.id, fixture[1].id);
      for (final input in [
        fixture,
        fixture.reversed.toList(),
        [
          fixture[3],
          fixture[1],
          fixture[5],
          fixture[0],
          fixture[4],
          fixture[2],
        ],
      ]) {
        expect(
          admitFoodRecords(
            input,
          ).state.containers.map((c) => c.toJson()).toList(),
          full.state.containers.map((c) => c.toJson()).toList(),
        );
      }
      final first = admitFoodRecords(fixture.take(3).toList());
      expect(
        appendReadyFoodRecords(first, fixture.skip(3).toList()),
        isNull,
        reason: 'A second receipt birth requires full claim validation.',
      );
      FoodRecord altered(FoodRecord original, FoodOperation operation) =>
          FoodRecord(
            space: original.space,
            writer: original.writer,
            sequence: original.sequence,
            clock: original.clock,
            previousHash: original.previousHash,
            createdWith: original.createdWith,
            operation: operation,
          );
      // A linked arbitrary UUID is not receipt duplicate-claim authority.
      final arbitrary = '00000000-0000-4000-8000-000000000099';
      final adds = [fixture[1], fixture[4]]
          .map(
            (r) => altered(
              r,
              FoodOperation.fromJson({
                ...r.operation.toJson(),
                'targets': [arbitrary],
              }, unified: true),
            ),
          )
          .toList();
      expect(
        () => admitFoodRecords([fixture[0], fixture[3], ...adds]),
        throwsFormatException,
      );
      // Even valid deterministic IDs cannot claim different source values.
      final changed = altered(
        fixture[3],
        FoodOperation.fromJson({
          ...fixture[3].operation.toJson(),
          'purchase': {...fixture[3].operation.purchase!, 'amount': 999},
        }, unified: true),
      );
      expect(
        () => admitFoodRecords([fixture[0], fixture[1], changed, fixture[4]]),
        throwsFormatException,
      );
      // Ordinary original births still cannot be duplicated, even byte-equivalent.
      final ordinary = [fixture[1], fixture[4]]
          .map(
            (r) => altered(
              r,
              FoodOperation.fromJson({...r.operation.toJson()}..remove('link')),
            ),
          )
          .toList();
      expect(() => admitFoodRecords(ordinary), throwsFormatException);
      final unit = fixture[1].operation.targets.single;
      final undo = FoodRecord(
        space: fixture[0].space,
        writer: fixture[0].writer,
        sequence: 4,
        clock: EventClock(BigInt.from(10)),
        previousHash: fixture[2].hash,
        createdWith: {unit: fixture[1].id},
        operation: FoodOperation(
          id: '${fixture[0].writer}:4',
          order: 10,
          action: FoodAction.undo,
          targets: [unit],
          retracts: fixture[1].id,
        ),
      );
      // Undo of one claim must not retract the other writer's contribution.
      expect(
        admitFoodRecords([
          fixture[0],
          fixture[1],
          fixture[3],
          fixture[4],
          undo,
        ]).state.active,
        hasLength(1),
      );
    },
  );

  test(
    'offline product matches keep receipt units and prices on one canonical root',
    () async {
      final fixture = (await File(
        'test/fixtures/food-products/concurrent-receipt.operations',
      ).readAsLines()).map(FoodRecord.decode).map((r) => r.operation).toList();
      final other = implicitFoodProductId(
        const FoodDetails(name: 'Other milk'),
      );
      final original = fixture[0].purchase!['product'];
      final ops = [
        for (var i = 0; i < fixture.length; i++)
          if (i == 3)
            FoodOperation.fromJson({
              ...fixture[i].toJson(),
              'purchase': {...fixture[i].purchase!, 'product': other},
            }, unified: true)
          else if (i == 4)
            FoodOperation.fromJson({
              ...fixture[i].toJson(),
              'link': {...fixture[i].link!, 'product': other},
            }, unified: true)
          else
            fixture[i],
        FoodOperation(
          id: '00000000-0000-4000-8000-000000000030:1',
          order: 1,
          action: FoodAction.product,
          targets: [other],
          product: const {'name': 'Other milk', 'brand': '', 'size': ''},
        ),
      ];
      final state = projectFood(ops);
      expect(state.containers.single.product, other);
      expect(state.containers.single.details.name, 'Other milk');
      expect(
        state.catalog.resolve(state.catalog.purchases.values.single.product),
        other,
      );
      expect(state.products[other]!.purchases, hasLength(1));
      final undo = FoodOperation(
        id: '${fixture[3].id.split(':').first}:4',
        order: 10,
        action: FoodAction.undo,
        targets: fixture[3].targets,
        retracts: fixture[3].id,
      );
      final after = projectFood([...ops, undo]);
      expect(after.containers.single.product, original);
      expect(after.catalog.purchases.values.single.product, original);
      final reverse = projectFood(ops.reversed);
      expect(
        reverse.containers.single.toJson(),
        state.containers.single.toJson(),
      );
    },
  );

  test('hand-only conflicting source originals fail even after Undo', () async {
    final fixture = (await File(
      'test/fixtures/food-products/concurrent-receipt.operations',
    ).readAsLines()).map(FoodRecord.decode).toList();
    final a = fixture[0], b = fixture[3];
    final changed = FoodRecord(
      space: b.space,
      writer: b.writer,
      sequence: b.sequence,
      clock: b.clock,
      previousHash: b.previousHash,
      operation: FoodOperation.fromJson({
        ...b.operation.toJson(),
        'purchase': {...b.operation.purchase!, 'amount': 999},
      }, unified: true),
    );
    // No container births collide: original source evidence alone must reject.
    expect(() => admitFoodRecords([a, changed]), throwsFormatException);
    expect(
      () => projectFood([a.operation, changed.operation]),
      throwsFormatException,
    );
    final undo = FoodOperation(
      id: '${b.writer}:4',
      order: 10,
      action: FoodAction.undo,
      targets: b.operation.targets,
      retracts: changed.id,
    );
    expect(
      () => projectFood([a.operation, changed.operation, undo]),
      throwsFormatException,
    );
  });

  test('every new family round-trips through its exact bytes', () async {
    await food.add(const FoodDetails(name: 'Milk', expiry: '2026-11-01'), 1);
    final row = await rowOf('Milk', '2026-11-01');
    await food.add(
      const FoodDetails(name: 'Oat milk', expiry: '2026-11-01'),
      1,
    );
    await food.changeDetails(
      [row.containers.single.id],
      row.details,
      const [],
      products: FoodProductChange(
        roots: [row.product],
        changes: const {'name': 'Oat milk', 'minimum': 1},
      ),
    );
    for (final record in records()) {
      final decoded = FoodRecord.decode(record.encode());
      expect(decoded.encode(), record.encode());
      expect(decoded.hash, record.hash);
    }
  });

  test('unknown future Food families fail closed with the update message', () {
    final operation = CurrentOperation(
      module: 'food',
      space: '00000000-0000-4000-8000-0000000000aa',
      author: '00000000-0000-4000-8000-0000000000bb',
      writer: '00000000-0000-4000-8000-0000000000bb',
      sequence: 1,
      clock: '5',
      subject: '00000000-0000-4000-8000-0000000000aa',
      family: 'product.retire',
      revision: 1,
      value: {
        'values': {
          'targets': ['00000000-0000-4000-8000-0000000000cc'],
        },
        'creationBasis': <String, String>{},
      },
      predecessor: '0' * 64,
    );
    expect(
      () => FoodRecord.decode(operation.encode()),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('Update the app'),
        ),
      ),
    );
  });

  test('merge races resolve identically in every delivery order', () {
    final ops = <FoodOperation>[
      FoodOperation(
        id: 'aaaaaaaa-0000-4000-8000-000000000000:1',
        order: 1,
        action: FoodAction.add,
        targets: const ['00000000-0000-4000-8000-0000000000c1'],
        details: const FoodDetails(name: 'A'),
        createdAt: '2026-10-28T00:00:00Z',
      ),
      FoodOperation(
        id: 'aaaaaaaa-0000-4000-8000-000000000000:2',
        order: 2,
        action: FoodAction.add,
        targets: const ['00000000-0000-4000-8000-0000000000c2'],
        details: const FoodDetails(name: 'B'),
        createdAt: '2026-10-28T00:00:00Z',
      ),
    ];
    final a = implicitFoodProductId(const FoodDetails(name: 'A')),
        b = implicitFoodProductId(const FoodDetails(name: 'B'));
    final merges = [
      FoodOperation(
        id: 'bbbbbbbb-0000-4000-8000-000000000000:1',
        order: 10,
        action: FoodAction.merge,
        targets: [a],
        into: b,
      ),
      FoodOperation(
        id: 'cccccccc-0000-4000-8000-000000000000:1',
        order: 10,
        action: FoodAction.merge,
        targets: [b],
        into: a,
      ),
    ];
    final first = projectFood([...ops, ...merges]);
    final second = projectFood([...merges.reversed, ...ops.reversed]);
    expect(first.products.keys, [b]);
    expect(
      second.containers.map((e) => e.toJson()).toList(),
      first.containers.map((e) => e.toJson()).toList(),
    );
    expect(first.containers.map((c) => c.product).toSet(), {b});
  });
}
