// Media dialogs with text fields stay usable with the keyboard up: the
// content scrolls instead of overflowing, and the primary action stays
// reachable (review 12-14: the owned-copy dialog overflowed at 384 dp).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/ui/media_edit_dialogs.dart';
import 'package:tandemlog/media/ui/media_key_settings.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_ui_pages_test.dart' show Library;
import 'support/media_ops.dart';

Future<void> _show(
  WidgetTester tester, {
  required Size size,
  required double scale,
  required double keyboard,
  Widget Function(BuildContext)? body,
  Widget Function()? dialog,
  Future<void> Function()? open,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      theme: tandemlogTheme(Brightness.dark),
      home: Scaffold(
        body: Builder(
          builder: (ctx) => body != null
              ? ListView(children: [body(ctx)])
              : Center(
                  child: TextButton(
                    key: const ValueKey('open'),
                    onPressed: () => showDialog<Object>(
                      context: ctx,
                      builder: (_) => dialog!(),
                    ),
                    child: const Text('open'),
                  ),
                ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (open != null) {
    await open();
  } else {
    await tester.tap(find.byKey(const ValueKey('open')));
  }
  await tester.pumpAndSettle();
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
  await tester.pumpAndSettle();
}

void main() {
  // Real glyph metrics: the test font's square glyphs hide the overflow.
  setUpAll(loadSdkRoboto);

  for (final (size, scale) in [
    (const Size(384, 832), 0.9),
    (const Size(412, 915), 1.3),
    (const Size(360, 640), 1.0),
  ]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()} at ${scale}x';
    testWidgets('owned copy dialog scrolls with the keyboard up, $tag', (
      tester,
    ) async {
      await _show(
        tester,
        size: size,
        scale: scale,
        keyboard: 300,
        dialog: () => const MediaOwnedDialog(
          title: 'Starfall',
          id: 'c1',
          people: {kim: 'Kim', dana: 'Dana'},
          me: kim,
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(
        find.byKey(const ValueKey('media-owned-owner')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey('media-owned-save')).hitTestable(),
        findsOneWidget,
      );
    });
  }

  testWidgets('catalogue key dialog scrolls with the keyboard up', (
    tester,
  ) async {
    final lib = Library();
    await _show(
      tester,
      size: const Size(360, 640),
      scale: 2.0,
      keyboard: 300,
      body: (ctx) =>
          MediaKeySettings(state: lib.state, onApply: (l, p) async {}),
      open: () => tester.tap(find.byKey(const ValueKey('media-key-igdb'))),
    );
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('media-key-save')).hitTestable(),
      findsOneWidget,
    );
  });
}
