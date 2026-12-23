import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/food/food_page.dart';
import 'package:tandemlog/food/inventory.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/ux_capture.dart';

// Tags on foods, on invented data. The host applies every command to its own
// history, so what the page shows next is what the app would show.
// TANDEMLOG_UX_CAPTURES writes review captures (widget renders, not native).

const _writer = '00000000-0000-4000-8000-000000000092';
String _id(int n) => '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

class _Host extends StatefulWidget {
  const _Host();
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final events = <FoodOperation>[];
  late FoodState state;

  void _add(FoodDetails details) => events.add(
    FoodOperation(
      id: '$_writer:${events.length + 1}',
      order: events.length + 1,
      action: FoodAction.add,
      targets: [_id(events.length + 1)],
      details: details,
      contents: const Contents.fraction(1, 1),
      createdAt: '2030-12-01T00:00:00Z',
    ),
  );

  void _product(String id, Map<String, Object?> values) => events.add(
    FoodOperation(
      id: '$_writer:${events.length + 1}',
      order: events.length + 1,
      action: FoodAction.product,
      targets: [id],
      product: values,
    ),
  );

  void _steps(List<FoodProductStep> steps) {
    for (final step in steps.cast<FoodProductEdit>()) {
      _product(step.product, step.values);
    }
  }

  @override
  void initState() {
    super.initState();
    const foods = <(String, String, String, List<String>)>[
      ('Lemon drops', 'Hollow Oak', '9 oz', ['Snacks > Candy > Hard candy']),
      ('Ginger chews', 'Fernway', '3 oz', ['Snacks > Candy', 'Travel']),
      ('Whole milk', 'Hollow Oak', '1 gallon', []),
      ('Black beans', '', '15 oz', []),
      ('Roasted almonds', 'Fernway', '1 lb', ['Snacks > Nuts', 'Dairy-free']),
      ('Oat bars', 'Marlow', '12 bars', ['Snacks > Bars', 'Dairy-free']),
      ('Dairy-free shreds', 'Marlow', '8 oz', ['Dairy-free']),
    ];
    for (final (i, (name, brand, size, _)) in foods.indexed) {
      _add(
        FoodDetails(
          name: name,
          brand: brand,
          size: size,
          expiry: '2031-0${i + 1}-15',
          location: i.isEven ? 'Pantry' : 'Kitchen',
        ),
      );
    }
    state = projectFood(events);
    for (final (name, _, _, tags) in foods) {
      if (tags.isEmpty) continue;
      final id = state.products.values.firstWhere((p) => p.name == name).id;
      _steps(planFoodProductChanges(state, [id], {'addTags': tags}).toList());
    }
    state = projectFood(events);
  }

  void _apply(void Function() change) => setState(() {
    final before = events.length;
    change();
    actions.add(events.length - before);
    state = projectFood(events);
  });

  /// Events per action. Undo drops the last action, which gives the page the
  /// same state as the app's inverse operations.
  final actions = <int>[];

  void _undo() => setState(() {
    events.removeRange(events.length - actions.removeLast(), events.length);
    state = projectFood(events);
  });

  List<String> tagsOf(String name) =>
      state.products.values.firstWhere((p) => p.name == name).tags;

  @override
  Widget build(BuildContext context) => FoodInventoryPage(
    state: state,
    now: () => DateTime(2030, 12, 20),
    onAdd: (details, count) => _apply(() => _add(details)),
    onAddTagged: (details, count, add, remove) => _apply(() {
      _product(implicitFoodProductId(details), {
        'name': details.name,
        'brand': details.brand,
        'size': details.size,
        'tags': changeFoodTags(const [], add: add, remove: remove),
      });
      _add(details);
    }),
    onRenameTag: (from, to) =>
        _apply(() => _steps(planFoodTagRename(state, from, to))),
    onUndo: actions.isEmpty ? null : _undo,
    onRemove: (_) {},
    onRestore: (_) {},
    onDetails: (items, _, fields, products) => _apply(
      () => _steps(
        planFoodProductChanges(state, products.roots, products.changes),
      ),
    ),
  );
}

Future<_HostState> _pump(
  WidgetTester tester, {
  Size size = const Size(390, 844),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: tandemlogTheme(uxBrightness),
        builder: uxBuilder,
        home: const _Host(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.state<_HostState>(find.byType(_Host));
}

Future<void> _edit(WidgetTester tester, String name) async {
  await tester.tap(find.text(name).first);
  await tester.pumpAndSettle();
}

Finder _field(String key) => find.byKey(ValueKey(key));

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(_field(key));
  await tester.pumpAndSettle();
  await tester.tap(_field(key));
  await tester.enterText(_field(key), text);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('food-save-action')));
  await tester.pumpAndSettle();
}

Future<void> _moreFilters(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('food-filter')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('More filters…'));
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String key, String tag) async {
  await _type(tester, key, tag);
  await tester.tap(find.byKey(ValueKey('tag-option-$tag')));
  await tester.pumpAndSettle();
}

void main() => registerFoodTagsUiTests();

void registerFoodTagsUiTests() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  testWidgets('Edit: tags show, type to add a level, chip × takes off', (
    tester,
  ) async {
    final host = await _pump(tester);
    await _edit(tester, 'Ginger chews');
    expect(_field('selected-tag-Snacks > Candy'), findsOneWidget);
    await tester.ensureVisible(_field('food-tags-query'));
    await tester.pumpAndSettle();
    await captureUx(tester, 'edit');
    await _type(tester, 'food-tags-query', 'sna');
    await captureUx(tester, 'edit-suggestions');
    await _type(tester, 'food-tags-query', 'travel -> car');
    expect(find.text('Add “Travel > car”'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tag-create')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: _field('selected-tag-Snacks > Candy'),
        matching: find.byIcon(Icons.clear),
      ),
    );
    await tester.pumpAndSettle();
    await _save(tester);
    expect(host.tagsOf('Ginger chews'), ['Travel > car']);
  });

  testWidgets('Edit: typed text counts on Save and joins existing spelling', (
    tester,
  ) async {
    final host = await _pump(tester);
    await _edit(tester, 'Black beans');
    await _type(tester, 'food-tags-query', 'snacks>candy');
    await _save(tester);
    expect(host.tagsOf('Black beans'), ['Snacks > Candy']);
    await _edit(tester, 'Whole milk');
    await _type(tester, 'food-tags-query', 'snacks >');
    await _save(tester);
    expect(find.textContaining('Enter a tag.'), findsOneWidget);
    expect(host.tagsOf('Whole milk'), isEmpty);
  });

  testWidgets('Edit: opening and saving without a change writes nothing', (
    tester,
  ) async {
    final host = await _pump(tester);
    final before = host.events.length;
    await _edit(tester, 'Lemon drops');
    await _save(tester);
    expect(host.events, hasLength(before));
  });

  testWidgets('Add: a known food shows its tags; a new one can get some', (
    tester,
  ) async {
    final host = await _pump(tester);
    await tester.tap(find.byTooltip('Add food').first);
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextField, 'Food name');
    await tester.enterText(name, 'Black tea');
    await tester.enterText(
      find.byKey(const ValueKey('food-expiration')),
      '2031-09-01',
    );
    await tester.pumpAndSettle();
    await _type(tester, 'food-tags-query', 'Drinks > Tea');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await captureUx(tester, 'add');
    await _save(tester);
    expect(host.tagsOf('Black tea'), ['Drinks > Tea']);
  });

  testWidgets('Filter: Snacks and Dairy-free shows only what is both', (
    tester,
  ) async {
    await _pump(tester);
    await _moreFilters(tester);
    await _type(tester, 'food-tag-filter-query', 'snacks');
    await captureUx(tester, 'filter-suggestions');
    await _pick(tester, 'food-tag-filter-query', 'Snacks');
    await _pick(tester, 'food-tag-filter-query', 'Dairy-free');
    await captureUx(tester, 'filter');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.text('Roasted almonds'), findsOneWidget);
    expect(find.text('Oat bars'), findsOneWidget);
    expect(find.text('Lemon drops'), findsNothing);
    expect(find.text('Dairy-free shreds'), findsNothing);
    await captureUx(tester, 'filtered');
  });

  testWidgets('Search: candy finds foods whose name does not say it', (
    tester,
  ) async {
    await _pump(tester);
    await tester.enterText(find.byType(TextField).first, 'candy');
    await tester.pumpAndSettle();
    expect(find.text('Ginger chews'), findsOneWidget);
    expect(find.text('Lemon drops'), findsOneWidget);
    expect(find.text('Oat bars'), findsNothing);
    await captureUx(tester, 'search');
  });

  testWidgets('Rename: moves the tag on every food; the filter follows', (
    tester,
  ) async {
    final host = await _pump(tester);
    await _moreFilters(tester);
    expect(find.text('Rename tag…'), findsNothing);
    await _pick(tester, 'food-tag-filter-query', 'Snacks > Candy');
    await captureUx(tester, 'filter-one');
    await tester.tap(find.text('Rename tag…'));
    await tester.pumpAndSettle();
    expect(find.text('On 2 foods, with the tags below it'), findsOneWidget);
    await captureUx(tester, 'rename');
    await tester.enterText(
      find.byKey(const ValueKey('food-tag-name')),
      'snacks > nuts',
    );
    await tester.pumpAndSettle();
    expect(find.text('Joins Snacks > Nuts on 2 foods'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('food-tag-name')),
      'Sweets',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(host.tagsOf('Lemon drops'), ['Sweets > Hard candy']);
    expect(host.tagsOf('Ginger chews'), ['Sweets', 'Travel']);
    expect(_field('selected-tag-Sweets'), findsOneWidget);
    await tester.tap(find.text('Rename tag…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove tag'));
    await tester.pumpAndSettle();
    expect(host.tagsOf('Lemon drops'), isEmpty);
    expect(find.text('Rename tag…'), findsNothing);
  });

  Future<void> rename(WidgetTester tester, String to) async {
    await tester.tap(find.text('Rename tag…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('food-tag-name')), to);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
  }

  Future<void> apply(WidgetTester tester) async {
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
  }

  Future<void> undo(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('undo-food-action')));
    await tester.pumpAndSettle();
  }

  void showsCandy() {
    expect(find.text('Lemon drops'), findsOneWidget);
    expect(find.text('Ginger chews'), findsOneWidget);
    expect(find.text('Whole milk'), findsNothing);
    expect(find.text('Oat bars'), findsNothing);
  }

  testWidgets('Rename then Undo: the filter follows both', (tester) async {
    final host = await _pump(tester);
    // The filter is in use before the rename.
    await _moreFilters(tester);
    await _pick(tester, 'food-tag-filter-query', 'Snacks > Candy');
    await apply(tester);
    await _moreFilters(tester);
    await rename(tester, 'Sweets');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    showsCandy();
    // A second rename, so two Undos walk back through both.
    await _moreFilters(tester);
    await rename(tester, 'Treats > Sweets');
    await apply(tester);
    showsCandy();
    await undo(tester);
    expect(host.tagsOf('Ginger chews'), ['Sweets', 'Travel']);
    showsCandy();
    await undo(tester);
    expect(host.tagsOf('Ginger chews'), ['Snacks > Candy', 'Travel']);
    showsCandy();
    await _moreFilters(tester);
    expect(_field('selected-tag-Snacks > Candy'), findsOneWidget);
  });

  testWidgets('Undo of a rename: a filter chosen after it goes back too', (
    tester,
  ) async {
    await _pump(tester);
    await _moreFilters(tester);
    await _pick(tester, 'food-tag-filter-query', 'Snacks > Candy');
    await rename(tester, 'Sweets');
    await apply(tester);
    showsCandy();
    await undo(tester);
    showsCandy();
    await _moreFilters(tester);
    expect(_field('selected-tag-Snacks > Candy'), findsOneWidget);
  });

  testWidgets('Undo of a rename that joined another tag', (tester) async {
    await _pump(tester);
    await _moreFilters(tester);
    await _pick(tester, 'food-tag-filter-query', 'Snacks > Candy');
    await apply(tester);
    await _moreFilters(tester);
    await rename(tester, 'Snacks > Nuts');
    await apply(tester);
    expect(find.text('Roasted almonds'), findsOneWidget);
    await undo(tester);
    showsCandy();
    expect(find.text('Roasted almonds'), findsNothing);
  });

  testWidgets('Undo of Remove tag brings the filter back', (tester) async {
    await _pump(tester);
    await _moreFilters(tester);
    await _pick(tester, 'food-tag-filter-query', 'Snacks > Candy');
    await apply(tester);
    await _moreFilters(tester);
    await tester.tap(find.text('Rename tag…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove tag'));
    await tester.pumpAndSettle();
    await apply(tester);
    expect(find.text('Black beans'), findsOneWidget);
    await undo(tester);
    showsCandy();
  });

  testWidgets('A filter that leaves nothing says a filter is on', (
    tester,
  ) async {
    await _pump(tester);
    await _moreFilters(tester);
    await _pick(tester, 'food-tag-filter-query', 'Snacks > Candy');
    await _pick(tester, 'food-tag-filter-query', 'Dairy-free');
    await apply(tester);
    expect(find.text('No matching food'), findsOneWidget);
    expect(
      find.text('A filter is on. Change it in More filters… to see more.'),
      findsOneWidget,
    );
    expect(find.text('No food in stock'), findsNothing);
    await captureUx(tester, 'filtered-empty');
  });

  testWidgets('Search and filter show their first results from far down', (
    tester,
  ) async {
    await _pump(tester, size: const Size(390, 420));
    final list = tester
        .widget<CustomScrollView>(find.byType(CustomScrollView))
        .controller!;
    void down() => list.jumpTo(list.position.maxScrollExtent);
    down();
    expect(list.offset, greaterThan(100));
    await tester.enterText(find.byType(TextField).first, 'a');
    await tester.pumpAndSettle();
    expect(list.offset, 0);
    down();
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    expect(list.offset, 0);
    down();
    await _moreFilters(tester);
    await _pick(tester, 'food-tag-filter-query', 'Snacks');
    await apply(tester);
    expect(list.offset, 0);
    // Applying the same filter again keeps the place. Lower window: desktop
    // rows are denser, so the four snacks would fit and nothing would scroll.
    tester.view.physicalSize = const Size(390, 300);
    await tester.pumpAndSettle();
    down();
    final place = list.offset;
    expect(place, greaterThan(0));
    await _moreFilters(tester);
    await apply(tester);
    expect(list.offset, place);
  });

  testWidgets('Several foods: Add tags and Remove tags leave the rest', (
    tester,
  ) async {
    final host = await _pump(tester, size: const Size(1200, 844));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(find.text('Ginger chews'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Black beans'));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await _type(tester, 'food-tags-query', 'Pantry staples');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await _pick(tester, 'food-removeTags-query', 'Snacks > Candy');
    await captureUx(tester, 'bulk');
    await _save(tester);
    expect(host.tagsOf('Ginger chews'), ['Pantry staples', 'Travel']);
    expect(host.tagsOf('Black beans'), ['Pantry staples']);
  });

  testWidgets('No tags yet: More filters says where to add one', (
    tester,
  ) async {
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('ux-root'),
        child: MaterialApp(
          theme: tandemlogTheme(Brightness.dark),
          home: FoodInventoryPage(
            state: projectFood(const []),
            onAdd: (_, _) {},
            onRemove: (_) {},
            onRestore: (_) {},
            onDetails: (_, _, _, _) {},
          ),
        ),
      ),
    );
    await _moreFilters(tester);
    expect(_field('food-tag-filter-query'), findsNothing);
    expect(find.textContaining("No tags yet."), findsOneWidget);
    await captureUx(tester, "filter-no-tags");
    expect(_field('food-brand-filter-query'), findsOneWidget);
  });
}
