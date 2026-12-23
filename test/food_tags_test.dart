import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/food/food_record.dart';
import 'package:tandemlog/food/food_rows.dart';
import 'package:tandemlog/food/inventory.dart';

const _writer = '00000000-0000-4000-8000-000000000091';
String _id(int n) => '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

FoodOperation _add(int order, String name, {String brand = ''}) =>
    FoodOperation(
      id: '$_writer:$order',
      order: order,
      action: FoodAction.add,
      targets: [_id(order)],
      details: FoodDetails(name: name, brand: brand, expiry: '2031-01-01'),
      contents: const Contents.fraction(1, 1),
      createdAt: '2030-12-01T00:00:00Z',
    );

/// Applies planned steps as the store would, in order.
List<FoodOperation> _apply(
  List<FoodOperation> events,
  List<FoodProductStep> steps,
) => [
  ...events,
  for (final (i, step) in steps.indexed)
    switch (step) {
      FoodProductEdit(:final product, :final values) => FoodOperation(
        id: '$_writer:${events.length + i + 1}',
        order: events.length + i + 1,
        action: FoodAction.product,
        targets: [product],
        product: values,
      ),
      FoodProductMerge(:final source, :final into) => FoodOperation(
        id: '$_writer:${events.length + i + 1}',
        order: events.length + i + 1,
        action: FoodAction.merge,
        targets: [source],
        into: into,
      ),
    },
];

FoodProductSummary _named(FoodState state, String name) =>
    state.products.values.firstWhere((p) => p.name == name);

/// Tags [names] with [tags], as an edit of each food.
List<FoodOperation> _tag(
  List<FoodOperation> events,
  Map<String, List<String>> tags,
) {
  final state = projectFood(events);
  return _apply(events, [
    for (final MapEntry(:key, :value) in tags.entries)
      ...planFoodProductChanges(
        state,
        [_named(state, key).id],
        {'addTags': value},
      ),
  ]);
}

void main() {
  test('isFoodTag agrees with parseFoodTag on every spelling', () {
    final random = Random(7);
    const parts = [
      ' ',
      ' ',
      '>',
      ' > ',
      '-',
      '->',
      'a',
      'B',
      'é',
      '\u00a0',
      '→',
      '›',
      '\t',
      '\u0000',
      '\ufeff',
      '~',
      'x > y',
    ];
    var valid = 0;
    for (var i = 0; i < 60000; i++) {
      final tag = [
        for (var n = random.nextInt(12); n >= 0; n--)
          parts[random.nextInt(parts.length)],
      ].join();
      expect(isFoodTag(tag), parseFoodTag(tag) == tag, reason: '"$tag"');
      if (isFoodTag(tag)) valid++;
    }
    expect(valid, greaterThan(500));
    for (final n in [199, 200, 201]) {
      expect(isFoodTag('a' * n), n <= 200);
    }
    expect(isFoodTag(List.filled(6, 'a').join(' > ')), isTrue);
    expect(isFoodTag(List.filled(7, 'a').join(' > ')), isFalse);
  });

  test('a tag is read however its levels are separated', () {
    for (final text in [
      'Snacks > Candy > Hard candy',
      'Snacks -> Candy -> Hard candy',
      ' Snacks>Candy ›  Hard   candy ',
      'Snacks → Candy→Hard candy',
    ]) {
      expect(parseFoodTag(text), 'Snacks > Candy > Hard candy', reason: text);
    }
    expect(parseFoodTag('Dairy-Free'), 'Dairy-Free');
    for (final bad in [
      '',
      '  ',
      '>',
      'Snacks >',
      '> Candy',
      'A > > B',
      'a>b>c>d>e>f>g',
      'x' * 201,
      'a\u0000',
    ]) {
      expect(parseFoodTag(bad), isNull, reason: bad);
    }
  });

  test('a stored list holds only well-formed tags, once each', () {
    expect(isFoodTagList(<Object?>[]), isTrue);
    expect(isFoodTagList(['Snacks > Candy', 'Dairy-free']), isTrue);
    for (final bad in <Object?>[
      null,
      'Snacks',
      [1],
      ['Snacks>Candy'],
      ['Snacks', 'snacks'],
      List.generate(51, (i) => 'Tag $i'),
    ]) {
      expect(isFoodTagList(bad), isFalse, reason: '$bad');
    }
  });

  test('typing joins the spelling already in use, level by level', () {
    const known = ['Snacks', 'Snacks > Candy'];
    expect(spellFoodTag('snacks > candy', known), 'Snacks > Candy');
    expect(spellFoodTag('SNACKS > Nuts', known), 'Snacks > Nuts');
    expect(spellFoodTag('Drinks', known), 'Drinks');
    expect(foodTagQuery('snacks->ca', known), 'Snacks > ca');
    expect(foodTagQuery('snacks >', known), 'snacks >');
  });

  test('a parent is implied, not kept twice', () {
    expect(
      tidyFoodTags(['Snacks', 'Snacks > Candy', 'snacks > candy', 'Baking']),
      ['Baking', 'Snacks > Candy'],
    );
    // A shared beginning is not a shared level.
    expect(tidyFoodTags(['Snack', 'Snacks > Candy']), hasLength(2));
    expect(foodTagsWithParents(['Snacks > Candy > Hard candy', 'Baking']), [
      'Baking',
      'Snacks',
      'Snacks > Candy',
      'Snacks > Candy > Hard candy',
    ]);
  });

  test('filter: any within a top-level tag, all across them', () {
    const lemon = ['Snacks > Candy > Hard candy'],
        almonds = ['Dairy-free', 'Snacks > Nuts'],
        shreds = ['Dairy-free'];
    expect(matchesFoodTags(lemon, ['Snacks']), isTrue);
    expect(matchesFoodTags(lemon, ['snacks > candy']), isTrue);
    expect(matchesFoodTags(lemon, ['Snacks > Nuts']), isFalse);
    expect(matchesFoodTags(lemon, ['Snacks > Nuts', 'Snacks > Candy']), isTrue);
    expect(matchesFoodTags(almonds, ['Snacks', 'Dairy-free']), isTrue);
    expect(matchesFoodTags(shreds, ['Snacks', 'Dairy-free']), isFalse);
    expect(matchesFoodTags(lemon, ['Snacks', 'Dairy-free']), isFalse);
    expect(matchesFoodTags(const [], const []), isTrue);
  });

  test('renaming moves what lies below, joins, or takes off', () {
    const tags = ['Baking', 'Snacks > Candy > Hard candy'];
    expect(renameFoodTag(tags, 'Snacks > Candy', 'Sweets'), [
      'Baking',
      'Sweets > Hard candy',
    ]);
    expect(renameFoodTag(tags, 'Snacks', 'Baking'), [
      'Baking > Candy > Hard candy',
    ]);
    expect(renameFoodTag(tags, 'Snacks', null), ['Baking']);
    expect(renameFoodTag(['Snack'], 'Snacks', null), ['Snack']);
  });

  test('tags belong to the food: every container, later ones included', () {
    var events = [_add(1, 'Lemon drops'), _add(2, 'Milk')];
    events = _tag(events, {
      'Lemon drops': ['Snacks > Candy > Hard candy'],
    });
    events = [...events, _add(events.length + 1, 'Lemon drops')];
    final state = projectFood(events);
    expect(state.tags, [
      'Snacks',
      'Snacks > Candy',
      'Snacks > Candy > Hard candy',
    ]);
    final rows = FoodRows(
      state: state,
      view: FoodView.inventory,
      query: '',
      tags: {'Snacks > Candy'},
    ).rows;
    expect(rows.single.details.name, 'Lemon drops');
    expect(rows.single.containers, hasLength(2));
  });

  test('Search looks in tags', () {
    final state = projectFood(
      _tag(
        [_add(1, 'Ginger chews'), _add(2, 'Milk'), _add(3, 'Oat bar')],
        {
          'Ginger chews': ['Snacks > Candy'],
          'Oat bar': ['Snacks', 'Dairy-free'],
        },
      ),
    );
    List<String> found(String query) => [
      for (final g in FoodRows(
        state: state,
        view: FoodView.inventory,
        query: query,
      ).rows)
        g.details.name,
    ];
    expect(found('candy'), ['Ginger chews']);
    expect(found('dairy-free snack'), ['Oat bar']);
    expect(found('snacks'), unorderedEquals(['Ginger chews', 'Oat bar']));
    expect(found('milk'), ['Milk']);
  });

  test('tag edits are product.edit revision 3 and carry the description', () {
    final events = _tag(
      [_add(1, 'Milk', brand: 'Acme')],
      {
        'Milk': ['Dairy'],
      },
    );
    final op = events.last;
    expect(op.product, {
      'name': 'Milk',
      'brand': 'Acme',
      'size': '',
      'tags': ['Dairy'],
    });
    expect(foodOperationRevision(op), 3);
    expect(
      FoodOperation.fromJson(op.toJson(), unified: true).product,
      op.product,
    );
    expect(
      () => validateFoodProductValues({
        'tags': ['Snacks>Candy'],
      }),
      throwsFormatException,
    );
  });

  test('a tag change adds to and takes off each food\'s own tags', () {
    var events = _tag(
      [_add(1, 'Chews'), _add(2, 'Bar')],
      {
        'Chews': ['Snacks > Candy', 'Travel'],
        'Bar': ['Snacks > Bars'],
      },
    );
    final state = projectFood(events);
    events = _apply(
      events,
      planFoodProductChanges(
        state,
        [_named(state, 'Chews').id, _named(state, 'Bar').id],
        {
          'addTags': ['Pantry'],
          'removeTags': ['Travel'],
        },
      ),
    );
    final next = projectFood(events);
    expect(_named(next, 'Chews').tags, ['Pantry', 'Snacks > Candy']);
    expect(_named(next, 'Bar').tags, ['Pantry', 'Snacks > Bars']);
    // Nothing to change plans nothing.
    expect(
      planFoodProductChanges(
        next,
        [_named(next, 'Bar').id],
        {
          'addTags': ['Snacks'],
        },
      ),
      isEmpty,
    );
  });

  test('tagging foods with the same description never merges them', () {
    final events = [
      _add(1, 'Basil pesto', brand: 'Acme'),
      _add(2, 'basil pesto', brand: 'Acme'),
    ];
    final state = projectFood(events);
    expect(state.products, hasLength(2));
    final steps = planFoodProductChanges(state, state.products.keys.toList(), {
      'addTags': ['Sauces'],
    });
    expect(steps, everyElement(isA<FoodProductEdit>()));
    expect(steps, hasLength(2));
  });

  test('merging two foods keeps the tags of both; other edits keep tags', () {
    var events = _tag(
      [_add(1, 'Chews'), _add(2, 'Ginger chews')],
      {
        'Chews': ['Snacks > Candy'],
        'Ginger chews': ['Travel'],
      },
    );
    var state = projectFood(events);
    events = _apply(
      events,
      planFoodProductChanges(
        state,
        [_named(state, 'Chews').id],
        {'name': 'Ginger chews'},
      ),
    );
    state = projectFood(events);
    expect(state.products.values.single.tags, ['Snacks > Candy', 'Travel']);
    final renamed =
        planFoodProductChanges(
              state,
              [state.products.keys.single],
              {'brand': 'Acme'},
            ).single
            as FoodProductEdit;
    expect(renamed.values.containsKey('tags'), isFalse);
  });

  test('a rename covers every food with the tag or one below it', () {
    final state = projectFood(
      _tag(
        [_add(1, 'Chews'), _add(2, 'Drops'), _add(3, 'Milk')],
        {
          'Chews': ['Snacks > Candy'],
          'Drops': ['Snacks > Candy > Hard candy'],
          'Milk': ['Dairy'],
        },
      ),
    );
    final steps = planFoodTagRename(state, 'Snacks > Candy', 'Sweets');
    expect(
      [for (final s in steps) s.values['tags']],
      unorderedEquals([
        ['Sweets'],
        ['Sweets > Hard candy'],
      ]),
    );
    expect(planFoodTagRename(state, 'Sweets', null), isEmpty);
  });
}
