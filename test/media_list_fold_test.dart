import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';
import 'package:tandemlog/media/ui/media_ui_common.dart';

import 'support/media_ops.dart';

// rc.12 (request 2026-12-20): a list page folds its leading finished rows,
// five or more, into one `N finished` row so Next comes first. Invented data.

const _people = {kim: 'Kim', dana: 'Dana'};

class _Fixture {
  _Fixture(int finished, {int open = 3, bool run = false}) {
    for (var i = 0; i < finished + open; i++) {
      ids.add(ops.add('Game ${i + 1}', auto: {'released': '${2001 + i}'}));
    }
    for (final e in ids.take(finished)) {
      ops.apply((s) => startChanges(s, e, person: kim, started: '2025-01'));
      ops.apply((s) => finishChanges(s, e, person: kim, date: '2025-02'));
    }
    ops.apply(
      (s) => [
        createListChange(id: list, name: 'Shelf', kind: 'Other'),
        listChange(
          list,
          members: [
            for (final (i, e) in ids.indexed)
              {'entry': e, 'in': true, 'manualPosition': i},
          ],
        ),
      ],
    );
    if (run) {
      ops.apply(
        (s) => createRunChanges(
          s,
          id: runId,
          list: list,
          person: kim,
          queue: 'Solo',
        ),
      );
    }
  }
  final ops = MediaOps();
  final ids = <String>[];
  final list = uid(0x700), runId = uid(0x701);
}

class _Host extends StatefulWidget {
  const _Host(this.f);
  final _Fixture f;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  Future<void> write(
    String label,
    List<MediaChange> Function(MediaState) plan,
  ) async => setState(() => widget.f.ops.apply(plan));

  @override
  Widget build(BuildContext context) => MediaListPage(
    state: widget.f.ops.state,
    listId: widget.f.list,
    person: kim,
    people: _people,
    onApply: write,
    onOpenEntry: (_, {section}) {},
  );
}

Future<void> _pump(WidgetTester tester, _Fixture f) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: _Host(f)));
  await tester.pumpAndSettle();
}

Finder _row(String id) => find.byKey(ValueKey('media-member-row-$id'));

void main() {
  testWidgets('six finished at the top fold into one row; Next comes first', (
    tester,
  ) async {
    final f = _Fixture(6);
    await _pump(tester, f);
    expect(find.text('6 finished'), findsOneWidget);
    for (final e in f.ids.take(6)) {
      expect(_row(e), findsNothing);
    }
    expect(_row(f.ids[6]), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('6 of 9'), findsOneWidget, reason: 'the count stays');

    await tester.tap(find.byKey(const ValueKey('media-list-finished')));
    await tester.pumpAndSettle();
    for (final e in f.ids) {
      expect(_row(e), findsOneWidget);
    }
    expect(
      tester.getTopLeft(_row(f.ids[0])).dy,
      greaterThan(
        tester.getTopLeft(find.byKey(const ValueKey('media-list-finished'))).dy,
      ),
      reason: 'they open below the row, in place',
    );
    // Folded again from the row under them (UX review rc.12).
    await tester.tap(find.byKey(const ValueKey('media-list-finished')));
    await tester.pumpAndSettle();
    expect(_row(f.ids[0]), findsNothing);
    expect(find.text('Hide 6 finished'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('media-list-finished')));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Hide 6 finished')).dy,
      greaterThan(tester.getTopLeft(_row(f.ids[5])).dy),
    );
    expect(
      tester.getTopLeft(find.text('Hide 6 finished')).dy,
      lessThan(tester.getTopLeft(_row(f.ids[6])).dy),
    );
    await tester.tap(find.text('Hide 6 finished'));
    await tester.pumpAndSettle();
    expect(_row(f.ids[0]), findsNothing);
    expect(find.text('6 finished'), findsOneWidget);
  });

  testWidgets('four finished stay rows; a search shows every match', (
    tester,
  ) async {
    await _pump(tester, _Fixture(4));
    expect(find.byKey(const ValueKey('media-list-finished')), findsNothing);
    expect(find.byType(MediaCover), findsNWidgets(7));

    final f = _Fixture(6);
    await _pump(tester, f);
    await tester.tap(find.byKey(const ValueKey('media-list-search-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('media-list-search')),
      'Game 2',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('media-list-finished')), findsNothing);
    expect(_row(f.ids[1]), findsOneWidget);
  });

  testWidgets('a run folds only up to a replay it counts', (tester) async {
    final f = _Fixture(7, run: true);
    // A replay of the sixth: the run means to play it again from there.
    f.ops.apply(
      (s) => [
        planChange(s, f.ids[5], person: kim, who: [kim]),
      ],
    );
    await _pump(tester, f);
    expect(find.text('5 finished'), findsOneWidget);
    expect(_row(f.ids[5]), findsOneWidget);
    expect(find.byIcon(Icons.replay), findsOneWidget);
  });

  testWidgets('a drop at the top lands after the folded rows', (tester) async {
    final f = _Fixture(5);
    await _pump(tester, f);
    final from = tester.getCenter(_row(f.ids[6]));
    final gesture = await tester.startGesture(from);
    await tester.pump(const Duration(seconds: 1));
    await gesture.moveBy(const Offset(0, -200));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    final order = [
      for (final m in f.ops.state.list(f.list)!.members) m.entry.title,
    ];
    expect(order.take(5), ['Game 1', 'Game 2', 'Game 3', 'Game 4', 'Game 5']);
    expect(order[5], 'Game 7', reason: 'first after the finished rows');
  });
}
