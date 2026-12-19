import 'profile_fixture.dart';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tandemlog/main.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:uuid/uuid.dart';

import 'food_preview_workflow_test.dart' as pixels;
import 'native_text_fixtures.dart';
import 'task_flow_test.dart' show waitForUi;

// Review captures (native Linux build) of the three sections side by side at
// the size of a reported desktop window (708 x 590 with a 31 px title bar),
// empty, for rc.9 (request 2026-12-18: "The add button looks different in
// 'Media'"; "The search bar moves slightly and changes size"; "The empty
// list looks different between 'Tasks' and 'Food'. I prefer the former.").
// Also checks the shared geometry: Add and search field the same in all
// three. PNGs only when TANDEMLOG_NATIVE_QA_SCREENSHOTS names a directory.

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerSectionParityTests();
}

void registerSectionParityTests() {
  testWidgets('sections: one Add, one search field, one empty list', (
    tester,
  ) async {
    final root = await Directory.systemTemp.createTemp('section-parity-');
    final folder = await Directory('${root.path}/shared').create();
    final profile = await Directory('${root.path}/profile').create();
    final seed = await openNativeFixtureStore(
      LocalLogFolder(folder.path),
      '${root.path}/seed',
    );
    final user = const Uuid().v4();
    await seed.command(user, 'user.created', {'name': 'Synthetic household'});
    await seed.close();
    await seedNativeProfile(profile.path, {
      'folder': folder.path,
      'user': user,
      'appearance': 'dark',
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(708, 559);
    addTearDown(tester.view.reset);
    try {
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('parity-scene'),
          child: TandemlogApp(profilePath: profile.path),
        ),
      );
      await waitForUi(
        tester,
        () => find.byKey(const ValueKey('section-menu')).evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      final seen = <String, Map<String, Rect>>{};
      for (final section in ['tasks', 'food', 'media']) {
        if (section != 'tasks') {
          await pixels.tap(tester, find.byKey(const ValueKey('section-menu')));
          await tester.pumpAndSettle();
          await pixels.tap(tester, find.byKey(ValueKey('module-$section')));
          await tester.pumpAndSettle();
        }
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        final add = find.byKey(
          ValueKey(switch (section) {
            'tasks' => 'open-capture',
            'media' => 'media-add',
            _ => '',
          }),
        );
        final search = find.byKey(ValueKey('$section-search'));
        final textFields = find.byType(TextField);
        final empty = find.descendant(
          of: find.byKey(
            ValueKey(section == 'tasks' ? 'task-empty' : '$section-empty'),
          ),
          matching: find.byType(Text),
        );
        seen[section] = {
          if (add.evaluate().isNotEmpty) 'add': tester.getRect(add),
          'empty': tester.getRect(empty.first),
          'search': tester.getRect(
            search.evaluate().isNotEmpty ? search : textFields.first,
          ),
        };
        await _capture(tester, 'rc9-section-$section-empty');
      }
      debugPrint('SECTION_PARITY=$seen');
      final tasks = seen['tasks']!,
          media = seen['media']!,
          food = seen['food']!;
      // One search field: same place and size in all three.
      for (final other in [food, media]) {
        expect(other['search']!.top, closeTo(tasks['search']!.top, 0.5));
        expect(other['search']!.height, closeTo(tasks['search']!.height, 0.5));
        expect(other['search']!.left, closeTo(tasks['search']!.left, 0.5));
        expect(other['search']!.width, closeTo(tasks['search']!.width, 0.5));
      }
      // One empty list: its bold line at the same height in all three.
      for (final other in [food, media]) {
        expect(other['empty']!.top, closeTo(tasks['empty']!.top, 0.5));
      }
      // One Add: Media's is the shared outlined button, the same size.
      expect(media['add']!.height, closeTo(tasks['add']!.height, 0.5));
      expect(media['add']!.width, closeTo(tasks['add']!.width, 0.5));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('media-add')),
          matching: find.byWidgetPredicate((w) => w is OutlinedButton),
          matchRoot: true,
        ),
        findsOneWidget,
      );
    } finally {
      await tester.pumpWidget(const SizedBox());
      await root.delete(recursive: true);
    }
  });
}

Future<void> _capture(WidgetTester tester, String name) async {
  final directory = Platform.environment['TANDEMLOG_NATIVE_QA_SCREENSHOTS'];
  if (directory == null) return;
  final scene = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('parity-scene')),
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
