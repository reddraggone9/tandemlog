import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_ui_pages_test.dart' show Library, people;
import 'support/media_ops.dart';
import 'support/media_ui_fixture.dart';
import 'support/ux_capture.dart';

// Review captures of runs at the same time (design/media.md §3 "Runs at the
// same time", §11 Entry page "Several runs going" / "Start") on invented
// data. Widget-test captures, not a native build: PNGs are written only when
// TANDEMLOG_UX_CAPTURES names a directory.

const _variants = [
  ('dark-390', Brightness.dark, 390.0, 1.0),
  ('light-390', Brightness.light, 390.0, 1.0),
  ('dark-wide', Brightness.dark, 840.0, 1.0),
  ('dark-390-200pct', Brightness.dark, 390.0, 2.0),
];

Future<void> _host(
  WidgetTester tester,
  Brightness brightness,
  double width,
  double scale,
  Widget Function(void Function(void Function())) page, {
  double height = 1000,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: tandemlogTheme(brightness),
        home: StatefulBuilder(builder: (context, setState) => page(setState)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  for (final (name, brightness, width, scale) in _variants) {
    testWidgets('entry page with a solo and a together run ($name)', (
      tester,
    ) async {
      final lib = Library();
      lib.ops.apply(
        (s) => startChanges(
          s,
          lib.fifth,
          person: kim,
          who: [kim, dana],
          started: '2026-12-01',
        ),
      );
      await _host(
        tester,
        brightness,
        width,
        scale,
        (setState) => MediaEntryPage(
          state: lib.state,
          entryId: lib.fifth,
          person: kim,
          people: people,
          onApply: (label, plan) async => setState(() => lib.ops.apply(plan)),
          onOpenList: (_, {runId}) {},
        ),
        height: scale > 1 ? 1800 : 1200,
      );
      expect(find.text('Together with Dana'), findsOneWidget);
      await captureUx(tester, 'entry-two-runs-$name');
      // Start another run leaves out the companies already running.
      await tester.ensureVisible(
        find.byKey(const ValueKey('media-entry-start-another')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-entry-start-another')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('media-start-solo')), findsOneWidget);
      expect(find.byKey(ValueKey('media-start-together-$dana')), findsNothing);
      expect(find.byKey(ValueKey('media-start-watched-$dana')), findsNothing);
      await captureUx(tester, 'start-another-$name');
    });

    testWidgets('Start asks who it is with ($name)', (tester) async {
      final lib = Library();
      await _host(
        tester,
        brightness,
        width,
        scale,
        (setState) => MediaEntryPage(
          state: lib.state,
          entryId: lib.second,
          person: kim,
          people: people,
          onApply: (label, plan) async => setState(() => lib.ops.apply(plan)),
          onOpenList: (_, {runId}) {},
        ),
        height: 900,
      );
      await tester.tap(find.byKey(const ValueKey('media-entry-start')));
      await tester.pumpAndSettle();
      expect(find.text('Together with Dana'), findsOneWidget);
      await captureUx(tester, 'start-chooser-$name');
    });

    testWidgets('In progress with a game in Solo and Together ($name)', (
      tester,
    ) async {
      final f = MediaUiFixture().build();
      f.ops.apply(
        (s) => startChanges(
          s,
          f.ids['Glass Harbor']!,
          person: kim,
          started: '2026-12-09',
        ),
      );
      await _host(
        tester,
        brightness,
        width,
        scale,
        (setState) => Scaffold(
          body: MediaPage(
            state: f.state,
            today: () => f.ops.today,
            person: kim,
            people: const {kim: 'Kim', dana: 'Dana'},
            userName: 'Kim',
            catalog: FakeMediaCatalog(covers: true),
            onApply: (label, plan) async => setState(() => f.ops.apply(plan)),
          ),
        ),
        height: scale > 1 ? 1800 : 1200,
      );
      expect(find.text('Glass Harbor'), findsNWidgets(2));
      await captureUx(tester, 'inprogress-two-runs-$name');
    });
  }
}
