import 'profile_fixture.dart';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tandemlog/main.dart';

import 'package:tandemlog/presentation/list_reorder.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';
import 'package:uuid/uuid.dart';

import 'native_text_fixtures.dart';
import 'task_flow_test.dart' show waitForUi;

// Tasks drag polish (rc.9, report 2026-12-18 on Windows, four tasks, dragging
// "test 3" up over "test 2"):
// (1) "when dragging a task, you can briefly see two copies of the task (1)
//     the one being dragged and underneath that (2) the task in its original
//     place that then 'swipe' animates away";
// (2) "it's not really clear why the drag reorder didn't take on the first
//     few attempts": the lifted row covered test 2 while test 2 had not made
//     room, and a drop there was no move;
// (3) "there's a 'swipe in' animation when I drop the task looks odd ... It
//     was fully visible when I dropped it, so then reappearing from nothing
//     after drop looks weird."
// Goal: a drag looks like one row moving and every drop that looks like a
// move is one. Window: the size of the report's screenshots (708 x 590 with
// a 31 px title bar).

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerTaskDragPolishTests();
}

class _Scene {
  _Scene(this.tester, this.peer, this.ids, this.root);
  final WidgetTester tester;
  final TaskStore peer;
  final List<String> ids;
  final Directory root;

  Finder row(int i) =>
      find.byKey(ValueKey('task-drop-${ids[i]}'), skipOffstage: false);

  /// The one [type] in row [i]'s block that holds the row itself.
  Finder _inBlock(int i, Type type) {
    final block = find.byKey(
      ValueKey('task-block-${ids[i]}'),
      skipOffstage: false,
    );
    final mine = find.descendant(
      of: block,
      matching: find.byType(type),
      skipOffstage: false,
    );
    final holding = [
      for (final e in mine.evaluate())
        if (find
            .descendant(
              of: find.byWidget(e.widget),
              matching: row(i),
              skipOffstage: false,
            )
            .evaluate()
            .isNotEmpty)
          e,
    ];
    // The innermost one: the last in tree order.
    return find.byWidget(holding.last.widget, skipOffstage: false);
  }

  Finder handle(int i) =>
      find.descendant(of: row(i), matching: find.byType(Draggable<String>));

  Future<List<String>> order() async {
    await peer.refresh();
    return [
      for (final r in peer.rows)
        if (r['kind'] == 'task') r['id'] as String,
    ];
  }

  /// How much of row [i] is drawn: its fold's height while the row itself
  /// is opaque, plus an open gap showing the landed picture of it.
  double shownHeight(int i) {
    final block = find.byKey(
      ValueKey('task-block-${ids[i]}'),
      skipOffstage: false,
    );
    final fold = _inBlock(i, ReorderFold);
    final opacity = tester.widget<Opacity>(_inBlock(i, Opacity)).opacity;
    var shown = opacity == 0 ? 0.0 : tester.getSize(fold).height;
    // The landed picture sits in the gap above or below the row it lands by.
    for (final gap in find.byType(ReorderGap, skipOffstage: false).evaluate()) {
      final shot = find.descendant(
        of: find.byWidget(gap.widget),
        matching: find.byKey(const ValueKey('task-landing-row')),
      );
      if (shot.evaluate().isNotEmpty) {
        shown += tester.getSize(find.byWidget(gap.widget)).height;
      }
    }
    expect(block, findsOneWidget);
    return shown;
  }

  /// The source row drawn at its own place while a drag runs: its opacity
  /// times how much of it is unfolded.
  double sourceGhost(int i) {
    final fold = _inBlock(i, ReorderFold);
    final opacity = tester.widget<Opacity>(_inBlock(i, Opacity)).opacity;
    return opacity * tester.getSize(fold).height;
  }
}

Future<_Scene> _open(WidgetTester tester) async {
  final root = await Directory.systemTemp.createTemp('task-drag-polish-');
  final data = await Directory('${root.path}/data').create();
  final profile = await Directory('${root.path}/profile').create();
  final peer = await openNativeFixtureStore(
    LocalLogFolder(data.path),
    '${root.path}/peer',
  );
  final user = const Uuid().v4();
  final ids = List.generate(4, (_) => const Uuid().v4());
  await peer.command(user, 'user.created', {'name': 'Synthetic household'});
  for (var i = 0; i < ids.length; i++) {
    await peer.createNativeFixtureTask(ids[i], {
      'title': 'test ${i + 1}',
      'description': '',
      'assignee': user,
      'tags': <String>[],
    });
  }
  for (final id in ids) {
    await peer.moveBefore(id, null);
  }
  await seedNativeProfile(profile.path, {
    'folder': data.path,
    'user': user,
    'appearance': 'dark',
  });
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(708, 559);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('drag-polish-scene'),
      child: TandemlogApp(
        profilePath: profile.path,
        folderFactory: (_) => LocalLogFolder(data.path),
      ),
    ),
  );
  final scene = _Scene(tester, peer, ids, root);
  await waitForUi(tester, () => scene.row(3).evaluate().isNotEmpty);
  await tester.pumpAndSettle();
  expect(await scene.order(), ids, reason: 'test 1..4 in order');
  await waitForUi(
    tester,
    () =>
        tester
            .widget<Draggable<String>>(scene.handle(2))
            .maxSimultaneousDrags !=
        0,
  );
  return scene;
}

/// Lifts test 3 by its handle (with a small sideways nudge, as a hand).
Future<TestGesture> _lift(_Scene s) async {
  final gesture = await s.tester.startGesture(
    s.tester.getCenter(s.handle(2)),
    kind: PointerDeviceKind.mouse,
  );
  await gesture.moveBy(const Offset(-8, 0));
  await s.tester.pump();
  expect(find.byKey(const ValueKey('task-drag-feedback')), findsOneWidget);
  return gesture;
}

void registerTaskDragPolishTests() {
  testWidgets('drag polish (1): the lifted row is the only copy drawn', (
    tester,
  ) async {
    final s = await _open(tester);
    try {
      final h = tester.getSize(s.row(2)).height;
      final g = await _lift(s);
      expect(s.sourceGhost(2), 0, reason: 'lifted: its place is empty');
      // Over test 2, far enough that it makes room under any rule.
      await g.moveBy(Offset(0, -1.2 * h));
      var worst = 0.0;
      for (var t = 0; t < 30; t++) {
        await tester.pump(const Duration(milliseconds: 16));
        worst = worst > s.sourceGhost(2) ? worst : s.sourceGhost(2);
        if (t == 2 || t == 6) await _shot(tester, 'drag-1-moving-frame$t');
      }
      expect(
        worst,
        lessThan(1),
        reason:
            'The row left at its old place must not be drawn while it folds '
            'away (seen: two copies, the old one swiping away); drawn up to '
            '$worst px',
      );
      await g.up();
      await tester.pumpAndSettle();
    } finally {
      await tester.pumpWidget(const SizedBox());
      await s.root.delete(recursive: true);
    }
  });

  for (final cover in [0.6, 0.9]) {
    testWidgets(
      'drag polish (2): covering ${(cover * 100).round()}% of the row above '
      'opens room there, and the drop moves it',
      (tester) async {
        final s = await _open(tester);
        try {
          final h = tester.getSize(s.row(2)).height;
          final upperTop = tester.getTopLeft(s.row(1)).dy;
          final g = await _lift(s);
          await g.moveBy(Offset(0, -cover * h));
          await tester.pump(const Duration(milliseconds: 16));
          await tester.pump(const Duration(milliseconds: 300));
          await _shot(tester, 'drag-2-cover${(cover * 100).round()}-held');
          // Test 2 has slid down out of the lifted row's way.
          expect(
            tester.getTopLeft(s.row(1)).dy,
            greaterThan(upperTop + h / 2),
            reason:
                'The lifted row covers most of test 2, so test 2 makes room '
                '(seen: covered, not moved, and the drop reverted)',
          );
          await g.up();
          await tester.pumpAndSettle();
          await waitForUi(tester, () => true);
          expect(await s.order(), [s.ids[0], s.ids[2], s.ids[1], s.ids[3]]);
          expect(find.byType(SnackBar), findsNothing);
        } finally {
          await tester.pumpWidget(const SizedBox());
          await s.root.delete(recursive: true);
        }
      },
    );
  }

  testWidgets('drag polish (2): a small nudge stays home, quietly', (
    tester,
  ) async {
    final s = await _open(tester);
    try {
      final h = tester.getSize(s.row(2)).height;
      final upperTop = tester.getTopLeft(s.row(1)).dy;
      final g = await _lift(s);
      await g.moveBy(Offset(0, -0.3 * h));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getTopLeft(s.row(1)).dy, closeTo(upperTop, 1));
      await g.up();
      await tester.pumpAndSettle();
      expect(await s.order(), s.ids);
      expect(
        find.byType(SnackBar),
        findsNothing,
        reason: 'Letting go near home is no move and needs no explanation.',
      );
    } finally {
      await tester.pumpWidget(const SizedBox());
      await s.root.delete(recursive: true);
    }
  });

  testWidgets('drag polish (3): the dropped row stays drawn while it settles', (
    tester,
  ) async {
    final s = await _open(tester);
    try {
      final h = tester.getSize(s.row(2)).height;
      final g = await _lift(s);
      await g.moveBy(Offset(0, -1.2 * h));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 300));
      await g.up();
      final seen = <double>[];
      for (var t = 0; t < 90; t++) {
        await tester.pump(const Duration(milliseconds: 16));
        seen.add(s.shownHeight(2));
        if (t == 0 || t == 3 || t == 8 || t == 40) {
          await _shot(tester, 'drag-3-dropped-frame$t');
        }
        if (t % 10 == 9) {
          // Let the save's file work run between frames.
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
        }
      }
      await tester.pumpAndSettle();
      expect(await s.order(), [s.ids[0], s.ids[2], s.ids[1], s.ids[3]]);
      final low = seen.reduce((a, b) => a < b ? a : b);
      expect(
        low,
        greaterThan(h - 1),
        reason:
            'From the drop on, the row (or its landed picture) is fully '
            'drawn; seen it shrink to $low px of $h and grow back '
            '("reappearing from nothing"): $seen',
      );
    } finally {
      await tester.pumpWidget(const SizedBox());
      await s.root.delete(recursive: true);
    }
  });
}

/// Review frames (native Linux build, report-window size) when
/// TANDEMLOG_NATIVE_QA_SCREENSHOTS names a directory.
Future<void> _shot(WidgetTester tester, String name) async {
  final directory = Platform.environment['TANDEMLOG_NATIVE_QA_SCREENSHOTS'];
  if (directory == null) return;
  final scene = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('drag-polish-scene')),
  );
  await tester.runAsync(() async {
    final image = await scene.toImage(pixelRatio: 1);
    try {
      await Directory(directory).create(recursive: true);
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await File(
        '$directory/$name.png',
      ).writeAsBytes(bytes.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}
