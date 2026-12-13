import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/media/ui/media_ui_common.dart' show MediaWrite;
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// Review captures of rc.6 (design/media.md §13 "Whose copy"): the owned-copy
// dialog's Owner field (new copy and an existing one) and the entry page's
// Owned lines with the viewer's, another person's, a shared and a source
// copy. Widget-test captures on the invented Kim/Dana household, not a
// native build: PNGs only when TANDEMLOG_UX_CAPTURES names a directory.
// Dark and light, 384 dp and 1000 dp wide, 90% and 200% text.

class _World {
  _World() {
    harbor = ops.add(
      'Harbor Lights',
      source: 'steam',
      auto: {
        'owned': [
          {
            'platform': 'PC (Microsoft Windows)',
            'platformIgdb': '6',
            'format': 'digital',
            'via': 'Steam',
            'person': dana,
          },
        ],
      },
    );
    ops.apply(
      (s) => [
        ?sourceChange(s, 'steam', {
          'name': 'Steam',
          'description': 'Owned games from the Steam library.',
        }),
        ownedChange(s, harbor, {
          'id': uid(61),
          'platform': 'PlayStation 3',
          'platformIgdb': '9',
          'format': 'physical',
          'via': null,
          'person': kim,
        }),
        ownedChange(s, harbor, {
          'id': uid(62),
          'platform': 'Nintendo Switch',
          'platformIgdb': '130',
          'format': 'digital',
          'via': 'eShop',
          'person': dana,
        }),
        ownedChange(s, harbor, {
          'id': uid(63),
          'platform': 'Xbox 360',
          'platformIgdb': '12',
          'format': 'physical',
          'via': null,
        }),
      ],
    );
  }
  final ops = MediaOps();
  late final String harbor;
}

class _Host extends StatefulWidget {
  const _Host(this.world, this.page);
  final _World world;
  final Widget Function(MediaState, MediaWrite) page;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  Future<void> write(
    String label,
    List<MediaChange> Function(MediaState) plan,
  ) async => setState(() => widget.world.ops.apply(plan));

  @override
  Widget build(BuildContext context) =>
      widget.page(widget.world.ops.state, write);
}

Future<void> _pump(
  WidgetTester tester,
  _World w,
  (double, Brightness, double) look,
) async {
  final (scale, brightness, width) = look;
  tester.view.physicalSize = Size(width, 832);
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
        key: ValueKey(look),
        debugShowCheckedModeBanner: false,
        theme: tandemlogTheme(brightness),
        home: Scaffold(
          body: _Host(
            w,
            (s, write) => MediaEntryPage(
              state: s,
              entryId: w.harbor,
              person: kim,
              people: const {kim: 'Kim', dana: 'Dana'},
              onApply: write,
              onOpenList: (_, {runId}) {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

const _looks = [
  (0.9, Brightness.dark, 384.0, 'dark-384-090'),
  (2.0, Brightness.dark, 384.0, 'dark-384-200'),
  (1.0, Brightness.light, 384.0, 'light-384-100'),
  (1.0, Brightness.dark, 1000.0, 'dark-1000-100'),
  (2.0, Brightness.light, 1000.0, 'light-1000-200'),
];

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  testWidgets('Owned lines and the Owner field', (tester) async {
    for (final (scale, brightness, width, tag) in _looks) {
      final w = _World();
      await _pump(tester, w, (scale, brightness, width));
      final dana = find.byKey(ValueKey('media-entry-owned-${uid(62)}'));
      await tester.scrollUntilVisible(
        dana,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Owned'));
      await tester.pumpAndSettle();
      expect(find.textContaining("Dana's"), findsWidgets);
      await captureUx(tester, 'rc6-01-owned-lines-$tag');
      // An existing copy (Dana's) opens its editor on Dana.
      await _tap(tester, find.byKey(ValueKey('media-entry-owned-${uid(62)}')));
      expect(find.text('Owner'), findsOneWidget);
      await tester.ensureVisible(find.text('Shared'));
      await tester.pumpAndSettle();
      await captureUx(tester, 'rc6-02-owner-edit-$tag');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      // A new copy starts on the viewer.
      await _tap(tester, find.byKey(const ValueKey('media-entry-menu')));
      await _tap(tester, find.byKey(const ValueKey('media-entry-menu-owned')));
      await captureUx(tester, 'rc6-03-owner-new-$tag');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }
  });
}
