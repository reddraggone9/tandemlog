import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_catalog_access.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/media_ui_fixture.dart';
import 'support/ux_capture.dart';

// Review captures of the r2 Media views (design/media.md §8) on the invented
// Kim/Dana household. Widget-test captures, not a native build: PNGs are
// written only when TANDEMLOG_UX_CAPTURES names a directory.

Future<void> _pump(
  WidgetTester tester, {
  String person = kim,
  Brightness brightness = Brightness.dark,
  double width = 412,
  double textScale = 1,
  MediaCatalogAccess? catalog,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  final f = MediaUiFixture().build();
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: tandemlogTheme(brightness),
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: MediaPage(
              state: f.state,
              today: () => f.ops.today,
              person: person,
              people: const {kim: 'Kim', dana: 'Dana'},
              userName: person == kim ? 'Kim' : 'Dana',
              catalog: catalog ?? FakeMediaCatalog(covers: true),
              onApply: (label, plan) async {
                f.ops.apply(plan);
                setState(() {});
              },
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Decodes the placeholder covers (real async work the fake clock skips),
/// then captures.
Future<void> _shot(WidgetTester tester, String name) async {
  // Loads begun under the fake clock never finish: start them again on the
  // real clock, pumping frames (a decoded frame is handed out on one).
  var pending = 0;
  await tester.runAsync(() async {
    imageCache.clear();
    for (final e in find.byType(Image).evaluate().toList()) {
      pending++;
      precacheImage((e.widget as Image).image, e).whenComplete(() => pending--);
    }
  });
  for (var i = 0; pending > 0 && i < 100; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  expect(pending, 0, reason: 'covers decoded');
  await tester.pumpAndSettle();
  await captureUx(tester, name);
}

Future<void> _choose(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(const ValueKey('media-filter')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  testWidgets('In progress, Kim and Dana', (tester) async {
    await _pump(tester);
    expect(find.text('Dana watching'), findsOneWidget);
    await _shot(tester, '01-in-progress-kim');
    await _pump(tester, person: dana);
    expect(find.text('Watching Kim'), findsOneWidget);
    await _shot(tester, '02-in-progress-dana');
  });

  testWidgets('Ongoing, Finished, filter menu', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('media-filter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('media-view-ongoing')), findsOneWidget);
    await _shot(tester, '03-filter-menu');
    await tester.tap(find.byKey(const ValueKey('media-view-ongoing')));
    await tester.pumpAndSettle();
    await _shot(tester, '04-ongoing');
    await _choose(tester, 'media-view-finished');
    await _shot(tester, '05-finished');
  });

  testWidgets('Backlog Solo and the shared Together queue', (tester) async {
    for (final (person, name) in [(kim, 'kim'), (dana, 'dana')]) {
      await _pump(tester, person: person);
      await _choose(tester, 'media-view-backlog');
      if (person == kim) await _shot(tester, '06-backlog-solo-kim');
      await tester.tap(find.byKey(const ValueKey('media-queue-Together')));
      await tester.pumpAndSettle();
      expect(find.text('Cardboard Kart'), findsOneWidget);
      await _shot(tester, '07-backlog-together-$name');
    }
  });

  testWidgets('Add with catalogue results', (tester) async {
    final catalog = FakeMediaCatalog(
      covers: true,
      results: [
        for (final (i, (title, type)) in [
          ('Orbit Saga Remastered', 'Remaster'),
          ('Orbit Saga Tactics', null),
        ].indexed)
          MediaAddCandidate(
            title: title,
            year: 2026 - i * 4,
            typeLabel: type,
            platforms: const ['PC', 'Switch'],
            catalogId: '${9001 + i}',
            cover: {'provider': 'igdb', 'id': 'c${3 + i}'},
            build: (state, today) {
              final id = mediaCatalogEntryId('igdb', '${9001 + i}');
              return (id: id, changes: [addEntryChange(id: id, title: title)]);
            },
          ),
      ],
    );
    await _pump(tester, catalog: catalog);
    await tester.tap(find.byKey(const ValueKey('media-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('media-search')), 'orbit');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Add “orbit” as typed'), findsOneWidget);
    await _shot(tester, '08-add-results');
  });

  testWidgets('light, 390 px and 200% text', (tester) async {
    await _pump(tester, brightness: Brightness.light);
    await _shot(tester, '09-in-progress-kim-light');
    await _pump(tester, width: 390, textScale: 2);
    await _shot(tester, '10-in-progress-kim-390-200pct');
    await _choose(tester, 'media-view-backlog');
    await _shot(tester, '11-backlog-solo-kim-390-200pct');
  });
}
