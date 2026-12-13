import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/media_ui_fixture.dart';
import 'support/ux_capture.dart';

// Review captures of rc.6's Filter menu (design/media.md §8 "Only what
// applies": empty filters left out, Not owned and Saved for watching for
// Games only, counted views only with rows) and the Media reorder handle
// (ux-principles 43). Widget-test captures on the invented Kim/Dana
// household, not a native build: PNGs only when TANDEMLOG_UX_CAPTURES names
// a directory.

Future<void> _pump(
  WidgetTester tester,
  (double, Brightness, double) look,
) async {
  final (scale, brightness, width) = look;
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  final f = MediaUiFixture().build();
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        key: ValueKey(look),
        debugShowCheckedModeBanner: false,
        theme: tandemlogTheme(brightness),
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: MediaPage(
              state: f.state,
              today: () => f.ops.today,
              person: kim,
              people: const {kim: 'Kim', dana: 'Dana'},
              userName: 'Kim',
              catalog: FakeMediaCatalog(),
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

Future<void> _menu(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('media-filter')));
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String key) async {
  await _menu(tester);
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

Future<void> _close(WidgetTester tester) async {
  await tester.tapAt(const Offset(5, 5));
  await tester.pumpAndSettle();
}

const _looks = [
  (0.9, Brightness.dark, 384.0, 'dark-384-090'),
  (2.0, Brightness.dark, 384.0, 'dark-384-200'),
  (1.0, Brightness.light, 1000.0, 'light-1000-100'),
];

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  testWidgets('Filter menu per view and kind; reorder handle', (tester) async {
    for (final (scale, brightness, width, tag) in _looks) {
      await _pump(tester, (scale, brightness, width));
      await _menu(tester);
      await captureUx(tester, 'rc6-04-menu-games-inprogress-$tag');
      await _close(tester);
      await _pick(tester, 'media-view-backlog-solo');
      expect(find.byIcon(Icons.drag_indicator), findsWidgets);
      await captureUx(tester, 'rc6-05-solo-backlog-handles-$tag');
      await _menu(tester);
      await captureUx(tester, 'rc6-06-menu-games-solo-$tag');
      await tester.tap(find.byKey(const ValueKey('media-kind-shows')));
      await tester.pumpAndSettle();
      await _menu(tester);
      await captureUx(tester, 'rc6-07-menu-shows-solo-$tag');
      await _close(tester);
    }
  });
}
