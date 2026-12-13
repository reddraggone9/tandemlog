import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Picks a platform through the chooser (design/media.md §2): opens it from
/// the Platform field [field], searches [search], then taps the IGDB row
/// whose name starts with [row], or `Use "<search>"` when [row] is null (a
/// platform IGDB lacks), or None when [none].
Future<void> pickPlatform(
  WidgetTester tester,
  String field, {
  String search = '',
  String? row,
  bool none = false,
}) async {
  await tester.tap(find.byKey(ValueKey(field)));
  await tester.pumpAndSettle();
  if (search.isNotEmpty) {
    await tester.enterText(
      find.byKey(const ValueKey('media-platform-search')),
      search,
    );
    await tester.pumpAndSettle();
  }
  final list = find.byKey(const ValueKey('media-platform-list'));
  final Finder target;
  if (none) {
    target = find.descendant(of: list, matching: find.text('None'));
  } else if (row != null) {
    target = find.descendant(
      of: list,
      matching: find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().startsWith(row),
      ),
    );
  } else {
    target = find.byKey(const ValueKey('media-platform-typed'));
  }
  await tester.ensureVisible(target.first);
  await tester.tap(target.first);
  await tester.pumpAndSettle();
}
