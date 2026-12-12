import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/presentation/section_menu.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/media_ui_fixture.dart';
import 'support/ux_capture.dart';

// Review captures of the Media top bar and Filter menu (design/media.md §8
// Toolbar / Filter menu) at phone widths and enlarged text, light and dark.
// Widget-test captures on the invented Kim/Dana household, not a native
// build: PNGs are written only when TANDEMLOG_UX_CAPTURES names a directory.

Future<void> _pump(
  WidgetTester tester, {
  Brightness brightness = Brightness.dark,
  double width = 384,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 840);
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
            body: SafeArea(
              child: MediaPage(
                state: f.state,
                today: () => f.ops.today,
                person: kim,
                people: const {kim: 'Kim', dana: 'Dana'},
                userName: 'Kim',
                identityMenu: (child) => child ?? const SizedBox.shrink(),
                sectionMenu: (compact) => SectionMenu(
                  section: AppSection.media,
                  compact: compact,
                  onSelected: (_) {},
                ),
                catalog: FakeMediaCatalog(),
                onUndo: () {},
                onOpenLists: () {},
                onApply: (label, plan) async {
                  f.ops.apply(plan);
                  setState(() {});
                },
              ),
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

Future<void> _choose(WidgetTester tester, String key) async {
  await _menu(tester);
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// Backlog, Solo queue: through the bar's switch where one exists (before),
/// else through the Filter menu.
Future<void> _backlog(WidgetTester tester, {bool together = false}) async {
  await _menu(tester);
  final direct = find.byKey(
    ValueKey('media-view-backlog-${together ? 'together' : 'solo'}'),
  );
  if (direct.evaluate().isNotEmpty) {
    await tester.tap(direct);
    await tester.pumpAndSettle();
    return;
  }
  await tester.tap(find.byKey(const ValueKey('media-view-backlog')));
  await tester.pumpAndSettle();
  if (together) {
    await tester.tap(find.byKey(const ValueKey('media-queue-Together')));
    await tester.pumpAndSettle();
  }
}

/// The bar is one row: every bar control's centre within the first row.
void _expectOneRow(WidgetTester tester) {
  final header = tester.getRect(find.byKey(const ValueKey('task-header')));
  expect(find.text('K'), findsOneWidget, reason: 'the person avatar shows');
  for (final key in ['media-add', 'undo-media-action', 'media-filter']) {
    final r = tester.getRect(find.byKey(ValueKey(key)));
    expect(r.top, lessThan(header.top + 8), reason: '$key on the first row');
    expect(r.right, lessThanOrEqualTo(header.right + 0.5), reason: key);
  }
  expect(header.height, lessThan(80), reason: 'one row');
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  const widths = {'360': 360.0, '384': 384.0, '412': 412.0};
  for (final b in Brightness.values) {
    final theme = b == Brightness.dark ? 'dark' : 'light';
    for (final (pct, scale) in [('090', .9), ('100', 1.0), ('200', 2.0)]) {
      for (final MapEntry(key: w, value: width) in widths.entries) {
        // His phone (384, 0.9) in both themes; the rest in dark only,
        // plus light at 384.
        if (scale == .9 && w != '384') continue;
        if (b == Brightness.light && w != '384') continue;
        final tag = '$theme-$w-$pct';
        testWidgets('top bar and menu $tag', (tester) async {
          await _pump(tester, brightness: b, width: width, textScale: scale);
          await _backlog(tester);
          await captureUx(tester, 'backlog-solo-$tag');
          _expectOneRow(tester);
          await _menu(tester);
          await captureUx(tester, 'filter-menu-$tag');
          // Marks grow with the text up to 160%, so they stay as visible
          // as the labels.
          expect(
            tester.getSize(
              find
                  .descendant(
                    of: find.byKey(const ValueKey('media-view-inProgress')),
                    matching: find.byType(Icon),
                  )
                  .first,
            ),
            Size.square(22 * scale.clamp(1.0, 1.6)),
          );
          await tester.tapAt(const Offset(4, 830));
          await tester.pumpAndSettle();
          await _backlog(tester, together: true);
          await captureUx(tester, 'backlog-together-$tag');
          _expectOneRow(tester);
          await _choose(tester, 'media-filter-notOwned');
          await captureUx(tester, 'backlog-together-notowned-$tag');
          await _choose(tester, 'media-filter-notOwned');
          await _choose(tester, 'media-view-inProgress');
          await captureUx(tester, 'in-progress-$tag');
          _expectOneRow(tester);
        });
      }
    }
  }

  for (final b in Brightness.values) {
    final theme = b == Brightness.dark ? 'dark' : 'light';
    testWidgets('wide top bar $theme', (tester) async {
      await _pump(tester, brightness: b, width: 1000);
      await _backlog(tester);
      final undo = tester.getRect(
        find.byKey(const ValueKey('undo-media-action')),
      );
      final filter = tester.getRect(find.byKey(const ValueKey('media-filter')));
      expect(filter.left - undo.right, greaterThanOrEqualTo(8));
      await captureUx(tester, 'backlog-solo-$theme-wide');
      await _menu(tester);
      await captureUx(tester, 'filter-menu-$theme-wide');
    });
  }
}
