import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/main.dart';

import '../integration_test/native_text_fixtures.dart';
import '../integration_test/profile_fixture.dart';
import 'section_navigation_host_test.dart' as host;

// A new search or filter shows its first results, also from far down the task
// list, as in Food and Media (request 2026-12-24). Invented tasks.

void main() {
  host.nativeHostLibraryPath = Platform.environment['TANDEMLOG_TEXT_LIBRARY']!;
  testWidgets('a new search or filter starts at the top of the task list', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 800);
    addTearDown(tester.view.reset);
    final data = (await tester.runAsync(host.fixture))!;
    await tester.runAsync(() async {
      final writer = await openNativeFixtureStore(
        data.folder,
        '${data.root.path}/extra',
        nativeLibraryPath: host.nativeHostLibraryPath,
      );
      try {
        for (var n = 1; n <= 40; n++) {
          await writer.createNativeFixtureTask(
            '00000000-0000-4000-8000-${(9000 + n).toString().padLeft(12, '0')}',
            {'title': 'Errand $n', 'description': '', 'assignee': data.user},
          );
        }
      } finally {
        await writer.close();
      }
      await seedNativeProfile(data.profile, {
        'folder': data.folder.location,
        'user': data.user,
      });
    });
    await tester.pumpWidget(
      TandemlogApp(
        profilePath: data.profile,
        textEngineFactory: host.createHostTextEngine,
        timeSourceFactory: host.createHostTimeSource,
      ),
    );
    await host.ready(
      tester,
      () => find.textContaining('Errand').evaluate().isNotEmpty,
    );
    final resources = host.hostResources(tester);
    try {
      await tester.pumpAndSettle();
      final page = tester.state(find.byType(TasksPage)) as dynamic;
      final scroll = page.taskScroll as ScrollController;
      Future<void> down() async {
        scroll.jumpTo(600);
        await tester.pumpAndSettle();
        expect(scroll.offset, 600);
      }

      await down();
      if (find.byKey(const ValueKey('open-search')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const ValueKey('open-search')));
        await tester.pumpAndSettle();
        expect(scroll.offset, 600, reason: 'the same tasks');
      }
      await tester.enterText(
        find.byKey(const ValueKey('task-search')),
        'Errand',
      );
      await tester.pumpAndSettle();
      expect(scroll.offset, 0);
      await down();
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(scroll.offset, 0);
      await down();
      await tester.tap(find.byKey(const ValueKey('task-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Everyone'));
      await tester.pumpAndSettle();
      expect(scroll.offset, 0);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await down();
      page.setState(() {});
      await tester.pumpAndSettle();
      expect(scroll.offset, 600, reason: 'nothing new was asked for');
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await host.waitForHostShutdown(tester, resources);
      await tester.runAsync(() => data.root.delete(recursive: true));
    }
  });
}
