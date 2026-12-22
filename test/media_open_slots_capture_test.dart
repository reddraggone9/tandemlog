import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/media_ui_fixture.dart';
import 'support/ux_capture.dart';

// Review captures of empty slots in In progress and the slot editor
// (design/media.md §8 "Empty slots", §12 "Slots"), on invented data;
// TANDEMLOG_UX_VARIANT adds light and 200% text.

Future<void> _pump(
  WidgetTester tester,
  MediaUiFixture f,
  double width, {
  String person = kim,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        theme: tandemlogTheme(uxBrightness),
        debugShowCheckedModeBanner: false,
        builder: uxBuilder,
        home: Scaffold(
          body: MediaPage(
            state: f.state,
            today: () => f.ops.today,
            person: person,
            people: const {kim: 'Kim', dana: 'Dana'},
            userName: person == kim ? 'Kim' : 'Dana',
            catalog: FakeMediaCatalog(covers: true),
            onApply: (_, _) async {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  // The covers decode outside the fake clock.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  for (final width in [390.0, 900.0]) {
    final w = width.round();
    testWidgets('empty slots end Solo; with nothing solo; Dana; the editor '
        '($w)', (tester) async {
      final f = MediaUiFixture().build();
      f.ops.apply(
        (s) => [
          slotChange(uid(0x701), {'name': 'Orbit Saga', 'list': f.series}),
          slotChange(uid(0x702), {
            'name': 'Evenings',
            'person': dana,
            'position': 0,
            'candidates': 'tags',
          }),
        ],
      );
      await _pump(tester, f, width);
      expect(find.text('Empty Orbit Saga slot'), findsOneWidget);
      await captureUx(tester, 'open-slots-solo-$w');
      await tester.longPress(find.byKey(ValueKey('media-slot-${uid(0x701)}')));
      await tester.pumpAndSettle();
      await captureUx(tester, 'open-slots-editor-$w');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      f.ops.apply(
        (s) => [
          for (final t in ['Lantern Road', 'Harvest Hollow', 'Realm Eternal'])
            ...dropChanges(s, f.ids[t]!, person: kim, date: '2026-12-09'),
        ],
      );
      await _pump(tester, f, width);
      expect(find.text('Empty Handheld slot'), findsOneWidget);
      await captureUx(tester, 'open-slots-nothing-solo-$w');
      await _pump(tester, f, width, person: dana);
      expect(find.textContaining(RegExp(r'^Empty .+ slot$')), findsOneWidget);
      await captureUx(tester, 'open-slots-dana-$w');
    });
  }
}
