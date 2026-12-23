import 'package:tandemlog/presentation/list_row_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/food/inventory.dart';
import 'package:tandemlog/food/food_page.dart';
import 'package:tandemlog/presentation/tag_input.dart';
import '../tool/food_preview.dart';
import 'food_expiry_guidance_test.dart' show selectFoodView;

const writer = '00000000-0000-4000-8000-000000000010';
String id(int n) => '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';
FoodOperation add(int n, List<String> ids) => FoodOperation(
  id: '$writer:$n',
  order: n,
  action: FoodAction.add,
  targets: ids,
  details: const FoodDetails(name: 'Rice', expiry: '2026-10-15'),
  createdAt: '2026-10-10T00:00:00Z',
  contents: const Contents.fraction(1, 1),
);
Future<void> editReviewBeans(WidgetTester tester) async {
  await tester.pumpWidget(
    FoodPreviewApp(
      initialOperations: [
        FoodOperation(
          id: '$writer:1',
          order: 1,
          action: FoodAction.add,
          targets: [id(1)],
          details: const FoodDetails(
            name: 'Review beans',
            expiry: '2027-06-01',
          ),
          createdAt: '2026-10-10T00:00:00Z',
          contents: const Contents.fraction(1, 1),
        ),
      ],
    ),
  );
  await tester.pumpAndSettle();
  await tester.pumpAndSettle();
  await tester.tap(find.text('Review beans'));
  await tester.pumpAndSettle();
}

/// The Tags field is a TagInput too.
final _retention = find.byWidgetPredicate(
  (w) => w is TagInput && w.queryLabel == 'Retention reason',
);

void main() {
  testWidgets(
    '101-container group removal and Undo use bounded captured batches',
    (tester) async {
      final events = [
        add(1, List.generate(100, (i) => id(i + 1))),
        add(2, [id(101)]),
      ];
      await tester.pumpWidget(FoodPreviewApp(initialOperations: events));
      await tester.pumpAndSettle();
      final page = tester.widget<FoodInventoryPage>(
        find.byType(FoodInventoryPage),
      );
      page.onRemove(
        page.state.groups.single.containers.map((e) => e.id).toList(),
      );
      await tester.pumpAndSettle();
      final removed = tester.widget<FoodInventoryPage>(
        find.byType(FoodInventoryPage),
      );
      expect(removed.state.deleted, hasLength(101));
      removed.onUndo!();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FoodInventoryPage>(find.byType(FoodInventoryPage))
            .state
            .active,
        hasLength(101),
      );
      expect(tester.takeException(), isNull);
    },
  );
  test(
    'known wrong-kind edit reference fails even while target creation missing',
    () {
      final seed = add(1, [id(1)]);
      final orphan = FoodOperation(
        id: '$writer:2',
        order: 2,
        action: FoodAction.edit,
        targets: [id(2)],
        contents: const Contents.fraction(1, 2),
        observedEdits: [seed.id],
      );
      expect(() => projectFood([seed, orphan]), throwsFormatException);
    },
  );
  testWidgets('typed retention reason survives direct Edit Save', (
    tester,
  ) async {
    await editReviewBeans(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Food name'),
      'Review beans',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Expiration'),
      '2027-06-01',
    );
    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Retention reason',
      ),
      'Review trip',
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Retention reason',
      ),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(FilledButton, 'Save').hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final page = tester.widget<FoodInventoryPage>(
      find.byType(FoodInventoryPage),
    );
    expect(
      page.state.active.where((e) => e.details.name == 'Review beans'),
      hasLength(1),
    );
    expect(
      page.state.active
          .singleWhere((e) => e.details.name == 'Review beans')
          .details
          .retention,
      'Review trip',
    );
    await selectFoodView(tester, FoodView.retained);
    await tester.pumpAndSettle();
    expect(find.byType(ExpansionTile), findsNothing);
    expect(find.widgetWithText(ListRowSurface, 'Review trip'), findsOneWidget);
    expect(find.text('Review beans'), findsOneWidget);
  });
  testWidgets('repeated dialog Cancel callback cannot pop food page', (
    tester,
  ) async {
    await tester.pumpWidget(const FoodPreviewApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add food'));
    await tester.pumpAndSettle();
    final cancel = tester
        .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
        .onPressed!;
    cancel();
    cancel();
    await tester.pumpAndSettle();
    expect(find.byType(FoodInventoryPage), findsOneWidget);
  });
  test('known removal before physical creation is rejected', () {
    final seed = add(2, [id(1)]);
    final remove = FoodOperation(
      id: '$writer:1',
      order: 1,
      action: FoodAction.remove,
      targets: [id(1)],
    );
    expect(() => projectFood([seed, remove]), throwsFormatException);
  });
  testWidgets('active retention composition is not staged by submit', (
    tester,
  ) async {
    await editReviewBeans(tester);
    final query = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'Retention reason',
    );
    final field = tester.widget<TextField>(query);
    field.controller!.value = const TextEditingValue(
      text: 'Partial',
      selection: TextSelection.collapsed(offset: 7),
      composing: TextRange(start: 0, end: 7),
    );
    await tester.pump();
    field.onSubmitted!('Partial');
    await tester.pump();
    expect(tester.widget<TagInput>(_retention).selected, isEmpty);
  });
}
