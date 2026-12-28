import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_list_group_rows.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';
import 'package:tandemlog/media/ui/media_ui_common.dart';
import 'package:tandemlog/presentation/list_reorder.dart';

import 'media_list_groups_test.dart' show Shelf, shelf;
import 'support/media_ops.dart';

// A drag that ends without a drop leaves everything as it was: the system took
// the touch away, or another device's change arrived meanwhile.

class _Host extends StatefulWidget {
  const _Host(this.ops, this.page, {super.key});
  final MediaOps ops;
  final Widget Function(MediaState state, MediaWrite write) page;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final labels = <String>[];

  /// Something another device wrote arrives.
  void arrives(void Function() write) => setState(write);

  @override
  Widget build(BuildContext context) => widget.page(
    widget.ops.state,
    (label, plan) async => setState(() {
      labels.add(label);
      widget.ops.apply(plan);
    }),
  );
}

Future<_HostState> _pump(
  WidgetTester tester,
  MediaOps ops,
  Widget Function(MediaState, MediaWrite) page,
) async {
  tester.view.physicalSize = const Size(400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey<_HostState>();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: _Host(ops, key: key, page)),
    ),
  );
  await tester.pumpAndSettle();
  return key.currentState!;
}

const _people = {kim: 'Kim', dana: 'Dana'};

Future<void> _move(WidgetTester tester, TestGesture g, double dy) async {
  for (var i = 0; i < 6; i++) {
    await g.moveBy(Offset(0, dy / 6));
    await tester.pump(const Duration(milliseconds: 30));
  }
}

/// The debug-only duplicate key report of a reorder under a drag.
void _dropKeyReport(WidgetTester tester) {
  final e = tester.takeException();
  if (e != null && !'$e'.contains('GlobalKey')) fail('$e');
}

void main() {
  group('the backlog, a selection dragged:', () {
    late MediaOps ops;
    late List<String> ids;
    setUp(() {
      ops = MediaOps();
      ids = [for (var i = 0; i < 5; i++) ops.add('Game ${i + 1}')];
      for (final id in ids.reversed) {
        ops.apply((s) => queueEntryChanges(s, kim, 'Solo', id));
      }
    });

    Finder row(int i) =>
        find.byKey(ValueKey('media-row-${ids[i]}'), skipOffstage: false);
    double height(WidgetTester tester, int i) => tester
        .getSize(
          find
              .ancestor(
                of: row(i),
                matching: find.byType(ReorderFold, skipOffstage: false),
              )
              .first,
        )
        .height;

    Future<(TestGesture, _HostState)> dragging(
      WidgetTester tester, {
      bool two = true,
    }) async {
      final host = await _pump(
        tester,
        ops,
        (state, write) => MediaPage(
          state: state,
          today: () => ops.today,
          person: kim,
          people: _people,
          userName: 'Kim',
          onApply: write,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('media-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-view-backlog-solo')));
      await tester.pumpAndSettle();
      if (two) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.tap(row(0));
        await tester.tap(row(2));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
      }
      final g = await tester.startGesture(
        tester.getCenter(
          find.descendant(
            of: row(2),
            matching: find.byIcon(Icons.drag_indicator),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await _move(tester, g, 40);
      await tester.pump(reorderDuration);
      if (two) expect(height(tester, 0), 0, reason: 'carried');
      return (g, host);
    }

    void unfolded(WidgetTester tester) {
      for (var i = 0; i < 5; i++) {
        expect(height(tester, i), greaterThan(40), reason: 'row $i');
      }
    }

    testWidgets('the touch is taken away', (tester) async {
      final (g, host) = await dragging(tester);
      await g.cancel();
      await tester.pumpAndSettle();
      unfolded(tester);
      expect(host.labels, isEmpty);
    });

    for (final late in [0, 120]) {
      testWidgets('dropped, a frame of the landing late by $late ms: all of it '
          'moves', (tester) async {
        final (g, host) = await dragging(tester);
        await _move(tester, g, 80);
        await g.up();
        for (var t = 0; t < 14; t++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pump(Duration(milliseconds: 16 + late));
        await tester.pumpAndSettle();
        unfolded(tester);
        expect(host.labels, ['Move 2 rows']);
      });
    }

    testWidgets('dropped where it was', (tester) async {
      final (g, host) = await dragging(tester);
      await _move(tester, g, -113); // and up by the row folded above it
      await g.up();
      await tester.pumpAndSettle();
      unfolded(tester);
      expect(host.labels, isEmpty);
    });

    testWidgets('a row arrives', (tester) async {
      final (g, host) = await dragging(tester);
      host.arrives(() {
        final e = ops.add('Peer Game');
        ops.apply((s) => queueEntryChanges(s, kim, 'Solo', e));
      });
      await tester.pump(const Duration(milliseconds: 100));
      _dropKeyReport(tester);
      await g.up();
      await tester.pumpAndSettle();
      unfolded(tester);
      expect(host.labels, isEmpty);
    });

    testWidgets('another device moves a row: no other row is moved instead', (
      tester,
    ) async {
      final (g, host) = await dragging(tester, two: false);
      host.arrives(
        () => ops.apply(
          (s) => moveQueueRowChanges(
            s,
            kim,
            'Solo',
            ids[0],
            const MediaQueueBottom(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      _dropKeyReport(tester);
      await _move(tester, g, 80);
      _dropKeyReport(tester);
      await g.up();
      await tester.pumpAndSettle();
      _dropKeyReport(tester);
      expect(host.labels, isNot(contains('Move Game 4')));
      expect(
        [for (final r in ops.state.view(kim).backlog('Solo')) r.entry!.title],
        ['Game 2', 'Game 3', 'Game 4', 'Game 5', 'Game 1'],
      );
    });
  });

  group('a list,', () {
    Widget page(Shelf f, MediaState state, MediaWrite write) => MediaListPage(
      state: state,
      listId: f.list,
      person: kim,
      people: _people,
      onApply: write,
      onOpenEntry: (id, {section}) {},
    );
    Finder header(String title) => find.ancestor(
      of: find.text(title),
      matching: find.byType(MediaGroupHeader),
    );

    for (final arrives in [false, true]) {
      testWidgets('an open group dragged: '
          '${arrives ? 'a title arrives' : 'the touch is taken away'}', (
        tester,
      ) async {
        final f = shelf();
        final host = await _pump(tester, f.ops, (s, w) => page(f, s, w));
        expect(find.text('Going Aloft'), findsOneWidget);
        final g = await tester.startGesture(
          tester.getCenter(header('Copper & Finch')),
        );
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pump(const Duration(milliseconds: 200));
        await _move(tester, g, 50);
        expect(find.text('Going Aloft'), findsNothing, reason: 'picked up');
        if (arrives) {
          host.arrives(() => f.add('Peer Game'));
          await tester.pump(const Duration(milliseconds: 100));
          _dropKeyReport(tester);
          await g.up();
        } else {
          await g.cancel();
        }
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(host.labels, isEmpty);
        expect(find.text('Going Aloft'), findsOneWidget);
      });
    }

    testWidgets('a row dragged while another device moves one: the drop moves '
        'no neighbour', (tester) async {
      final f = Shelf();
      for (final t in ['Ash', 'Birch', 'Cedar', 'Date', 'Elm']) {
        f.add(t);
      }
      final host = await _pump(tester, f.ops, (s, w) => page(f, s, w));
      final g = await tester.startGesture(
        tester.getCenter(
          find.byKey(ValueKey('media-member-row-${f.ids['Cedar']}')),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await _move(tester, g, 20);
      host.arrives(
        () => f.ops.apply(
          (s) => [
            placeMembersChange(s, f.list, [f.ids['Ash']!], after: f.ids['Elm']),
          ],
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      _dropKeyReport(tester);
      await _move(tester, g, 72);
      _dropKeyReport(tester);
      await g.up();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      _dropKeyReport(tester);
      expect(host.labels, isEmpty);
      expect(f.order, ['Birch', 'Cedar', 'Date', 'Elm', 'Ash']);
    });
  });
}
