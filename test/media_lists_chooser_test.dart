import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/ui/media_lists_chooser.dart';

import 'support/media_ops.dart' show kim;
import 'support/media_ui_fixture.dart';

// Filter → All lists… (design/media.md §8 "Lists chooser") on invented data.
void main() {
  testWidgets('lists by name with progress; search; tap opens the list', (
    tester,
  ) async {
    final f = MediaUiFixture().build();
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MediaListsChooser(
          state: f.state,
          person: kim,
          onOpenList: opened.add,
        ),
      ),
    );
    final lists = f.state.lists;
    expect(lists, isNotEmpty);
    final first = lists.first;
    expect(find.text(first.name), findsWidgets);
    final p = f.state.listProgress(first, kim);
    if (p.total > 0) {
      expect(find.textContaining('${p.done} of ${p.total}'), findsWidgets);
    }
    await tester.enterText(
      find.byKey(const ValueKey('media-lists-search')),
      'zzzz-no-such-list',
    );
    await tester.pump();
    expect(find.text('Nothing matches'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('media-lists-search')),
      first.name,
    );
    await tester.pump();
    await tester.tap(find.byKey(ValueKey('media-lists-${first.id}')));
    expect(opened, [first.id]);
  });
}
