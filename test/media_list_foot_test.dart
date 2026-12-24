import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';
import 'package:tandemlog/media/ui/media_ui_common.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_ui_pages_test.dart' show Library, people, pump;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// Rows that don't count fold into one line at a list's end (design/media.md
// §11 "Folded at the list's end", request 2026-12-24), on invented titles.

const _name = 'Lantern Saga, Tide & Ember';

class _Fixture {
  _Fixture({int counted = 24, int out = 40}) {
    for (var i = 0; i < counted; i++) {
      ids.add(
        ops.add(
          'Lantern Saga ${i + 1}',
          auto: {'released': '${2027 - (counted - 1 - i) ~/ 2}-03-01'},
        ),
      );
    }
    for (var i = 0; i < out; i++) {
      outs.add(
        ops.add(
          'Ember Chronicle ${i + 1}',
          auto: {'released': '${2022 - (out - 1 - i) ~/ 3}-06-01'},
        ),
      );
    }
    ops.apply(
      (s) => [
        createListChange(id: list, name: _name, kind: 'Other'),
        listChange(
          list,
          members: [
            for (final (i, e) in [...ids, ...outs].indexed)
              {'entry': e, 'in': true, 'manualPosition': i},
          ],
        ),
        if (outs.isNotEmpty)
          listChange(
            list,
            members: [
              for (final e in outs) {'entry': e, 'excluded': true},
            ],
          ),
      ],
    );
  }
  final ops = MediaOps();
  final ids = <String>[], outs = <String>[];
  final list = uid(0x700), runId = uid(0x701);

  /// A Solo run of only the first [n] games.
  void run(int n) => ops.apply(
    (s) => createRunChanges(
      s,
      id: runId,
      list: list,
      person: kim,
      queue: 'Solo',
      scope: 'chosen',
      members: {for (final e in ids.take(n)) e: true},
    ),
  );
}

class _Page extends StatefulWidget {
  const _Page(this.f, this.opened, {super.key});
  final _Fixture f;
  final List<String> opened;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  Future<void> write(
    String label,
    List<MediaChange> Function(MediaState) plan,
  ) async => setState(() => widget.f.ops.apply(plan));

  @override
  Widget build(BuildContext context) => MediaListPage(
    state: widget.f.ops.state,
    listId: widget.f.list,
    person: kim,
    people: people,
    onApply: write,
    onOpenEntry: (id, {section}) => widget.opened.add(id),
  );
}

Future<List<String>> _pump(
  WidgetTester tester,
  _Fixture f, {
  double width = 390,
  double height = 800,
}) async {
  final opened = <String>[];
  await pump(
    tester,
    Library(),
    (_, _) => _Page(f, opened, key: ObjectKey(f)),
    width: width,
    height: height,
  );
  return opened;
}

const _title = 'Not counted in $_name';
final _line = find.byKey(const ValueKey('media-list-not-counted'));
Finder _row(String id) => find.byKey(ValueKey('media-member-row-$id'));

ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byKey(const ValueKey('media-list-rows')),
        matching: find.byType(Scrollable),
      ),
    )
    .position;

Future<void> _toEnd(WidgetTester tester) async {
  final p = _position(tester);
  while (p.pixels < p.maxScrollExtent) {
    p.jumpTo(p.maxScrollExtent);
    await tester.pumpAndSettle();
  }
}

Future<void> _search(WidgetTester tester, String text) async {
  await tester.tap(find.byKey(const ValueKey('media-list-search-toggle')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('media-list-search')), text);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  for (final width in [390.0, 1100.0]) {
    testWidgets('the list ends with what counts, then one line ($width)', (
      tester,
    ) async {
      final f = _Fixture();
      final opened = await _pump(tester, f, width: width);
      await _toEnd(tester);
      await captureUx(tester, 'foot-folded-${width.round()}');
      expect(find.text(_title), findsOneWidget);
      expect(
        find.descendant(of: _line, matching: find.text('40')),
        findsOneWidget,
      );
      expect(_row(f.outs.last), findsNothing);
      expect(
        tester.getBottomLeft(_row(f.ids.last)).dy,
        tester.getTopLeft(_line).dy,
        reason: 'the newest game that counts is the last row',
      );
      expect(tester.getBottomLeft(_line).dy, 800);

      // One tap opens it, and its first rows are on the screen.
      await tester.tap(_line);
      await tester.pumpAndSettle();
      await captureUx(tester, 'foot-open-${width.round()}');
      expect(tester.getTopLeft(_line).dy, lessThan(400));
      expect(_row(f.outs[2]).hitTestable(), findsOneWidget);
      expect(
        _row(f.outs.last),
        findsNothing,
        reason: 'rows are built as they scroll in',
      );
      await tester.tap(_row(f.outs.first));
      expect(opened, [f.outs.first]);

      // One tap folds it.
      await tester.tap(_line);
      await tester.pumpAndSettle();
      expect(_row(f.outs.first), findsNothing);
      expect(tester.getBottomLeft(_line).dy, 800);

      // And from its end.
      await tester.tap(_line);
      await tester.pumpAndSettle();
      await _toEnd(tester);
      await captureUx(tester, 'foot-end-${width.round()}');
      expect(_row(f.outs.last), findsOneWidget);
      await tester.tap(find.text('Hide 40 not counted'));
      await tester.pumpAndSettle();
      expect(_row(f.outs.last), findsNothing);
      expect(_line.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('one or two stay rows under a heading', (tester) async {
    for (final n in [1, 2]) {
      final f = _Fixture(counted: 6, out: n);
      await _pump(tester, f);
      await _toEnd(tester);
      expect(find.text(_title), findsOneWidget);
      expect(_line, findsNothing);
      for (final e in f.outs) {
        expect(_row(e), findsOneWidget);
      }
      await captureUx(tester, 'foot-few-$n');
    }
    final f = _Fixture(counted: 6, out: 3);
    await _pump(tester, f);
    expect(_line, findsOneWidget);
    expect(_row(f.outs.first), findsNothing);
    await captureUx(tester, 'foot-three');
  });

  testWidgets('no line without rows; open when nothing counts', (tester) async {
    await _pump(tester, _Fixture(counted: 6, out: 0));
    expect(find.text(_title), findsNothing);
    final f = _Fixture(counted: 0, out: 5);
    await _pump(tester, f);
    expect(_row(f.outs.first), findsOneWidget);
    await tester.tap(_line);
    await tester.pumpAndSettle();
    expect(_row(f.outs.first), findsNothing);
  });

  testWidgets('a search finds and shows what does not count', (tester) async {
    final f = _Fixture();
    await _pump(tester, f);
    await _search(tester, 'ember chronicle 3');
    expect(_line, findsNothing);
    expect(find.text(_title), findsOneWidget);
    expect(_row(f.outs[2]), findsOneWidget);
    expect(_row(f.outs[29]), findsOneWidget);
    await captureUx(tester, 'foot-search');
    // Its menu works there too.
    await tester.longPress(_row(f.outs[2]));
    await tester.pumpAndSettle();
    expect(find.text('Count in $_name again'), findsOneWidget);
    await tester.tapAt(const Offset(5, 400));
    await tester.pumpAndSettle();
    // Closing the search leaves it folded.
    await tester.tap(find.byKey(const ValueKey('media-list-search-toggle')));
    await tester.pumpAndSettle();
    await _toEnd(tester);
    expect(_line, findsOneWidget);
    expect(_row(f.outs[2]), findsNothing);
  });

  testWidgets('its rows keep their menu: touch, right click, keyboard', (
    tester,
  ) async {
    final f = _Fixture();
    await _pump(tester, f);
    await _toEnd(tester);
    await tester.tap(_line);
    await tester.pumpAndSettle();
    Future<void> dismiss() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }

    await tester.tap(_row(f.outs[1]), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('Remove from $_name'), findsOneWidget);
    await dismiss();
    Focus.of(
      tester.element(
        find.descendant(
          of: _row(f.outs[1]),
          matching: find.text('Ember Chronicle 2'),
        ),
      ),
    ).requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.pumpAndSettle();
    expect(find.text('Remove from $_name'), findsOneWidget);
    await dismiss();

    await tester.longPress(_row(f.outs[1]));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Count in $_name again'));
    await tester.pumpAndSettle();
    final list = f.ops.state.list(f.list)!;
    expect(list.excluded, hasLength(39));
    expect(list.members.map((m) => m.entry.id), contains(f.outs[1]));
    expect(
      find.descendant(of: _line, matching: find.text('39')),
      findsOneWidget,
    );
    expect(_row(f.outs[0]), findsOneWidget, reason: 'it stays open');
  });

  testWidgets('a third row taken out during the visit does not fold them', (
    tester,
  ) async {
    final f = _Fixture(counted: 6, out: 2);
    await _pump(tester, f);
    await tester.tap(_row(f.ids[3]), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text("Don't count in $_name"));
    await tester.pumpAndSettle();
    await _toEnd(tester);
    expect(_line, findsOneWidget);
    expect(_row(f.ids[3]), findsOneWidget);
    expect(_row(f.outs[0]), findsOneWidget);
  });

  testWidgets('three folded, one counted again and taken out: stays open', (
    tester,
  ) async {
    final f = _Fixture(counted: 6, out: 3);
    await _pump(tester, f);
    final page = tester.state<_PageState>(find.byType(_Page));
    Future<void> count(bool counts) async {
      await page.write(
        '',
        (s) => [
          listChange(
            f.list,
            members: [
              {'entry': f.outs[0], 'excluded': !counts},
            ],
          ),
        ],
      );
      await tester.pumpAndSettle();
    }

    expect(_row(f.outs[1]), findsNothing);
    await count(true);
    await _toEnd(tester);
    expect(_row(f.outs[1]), findsOneWidget);
    await count(false);
    await _toEnd(tester);
    expect(_line, findsOneWidget);
    expect(_row(f.outs[1]), findsOneWidget);
  });

  testWidgets('a run with nothing chosen shows what it leaves out', (
    tester,
  ) async {
    final f = _Fixture(counted: 4, out: 3)..run(0);
    await _pump(tester, f);
    expect(_row(f.ids[0]), findsOneWidget);
    await _toEnd(tester);
    expect(_line, findsOneWidget);
    expect(_row(f.outs[0]), findsNothing);
  });

  testWidgets('a row keeps the focus when its place in the list changes', (
    tester,
  ) async {
    final f = _Fixture(counted: 8, out: 3);
    await _pump(tester, f);
    FocusNode node() => Focus.of(
      tester.element(
        find.descendant(
          of: _row(f.ids[4]),
          matching: find.text('Lantern Saga 5'),
        ),
      ),
    );
    final focused = node()..requestFocus();
    await tester.pump();
    expect(focused.hasPrimaryFocus, isTrue);
    await tester.tap(_row(f.ids[1]), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text("Don't count in $_name"));
    await tester.pumpAndSettle();
    expect(_row(f.ids[1]), findsNothing);
    expect(node(), same(focused));
    expect(focused.hasPrimaryFocus, isTrue);
  });

  testWidgets('what a run leaves out has a line of its own', (tester) async {
    final f = _Fixture(out: 12)..run(6);
    await _pump(tester, f);
    await _toEnd(tester);
    final left = find.byKey(ValueKey('media-list-left-out-${f.runId}'));
    expect(find.text('Left out of Solo run'), findsOneWidget);
    expect(
      find.descendant(of: left, matching: find.text('18')),
      findsOneWidget,
    );
    expect(tester.getBottomLeft(left).dy, tester.getTopLeft(_line).dy);
    await captureUx(tester, 'foot-run');
    // Both open, the first folded from its end: its line comes back in view.
    await tester.tap(_line);
    await tester.pumpAndSettle();
    await tester.tap(left);
    await tester.pumpAndSettle();
    await captureUx(tester, 'foot-run-open');
    await tester.scrollUntilVisible(
      find.text('Hide 18 left out'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Hide 18 left out'));
    await tester.pumpAndSettle();
    expect(left.hitTestable(), findsOneWidget);
    expect(_row(f.ids.last), findsNothing);
    expect(_row(f.outs.first), findsOneWidget, reason: 'the other stays open');
  });

  testWidgets('a row dragged below the line lands last of those that count', (
    tester,
  ) async {
    final f = _Fixture(counted: 6, out: 12);
    await _pump(tester, f);
    await tester.tap(_line);
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(tester.getCenter(_row(f.ids[3])));
    await tester.pump(const Duration(seconds: 1));
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(0, 50));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    final list = f.ops.state.list(f.list)!;
    expect(list.members.last.entry.id, f.ids[3]);
    expect(list.excluded, hasLength(12));
  });

  testWidgets('a screen reader hears one button that says its state', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final f = _Fixture(counted: 6, out: 12);
    await _pump(tester, f);
    await _toEnd(tester);
    SemanticsNode node() => tester.getSemantics(_line);
    expect(node().label, contains(_title));
    expect(node().label, contains('12'));
    expect(
      node(),
      isSemantics(isButton: true, isExpanded: false, hasTapAction: true),
    );
    await tester.tap(_line);
    await tester.pumpAndSettle();
    expect(node(), isSemantics(isExpanded: true, hasTapAction: true));
    // Its rows can't be reordered, so they offer no such actions.
    final row = tester.getSemantics(_row(f.outs.first)).getSemanticsData();
    expect(row.customSemanticsActionIds ?? const <int>[], isEmpty);
    expect(row.hasAction(SemanticsAction.longPress), isTrue);
    semantics.dispose();
  });

  testWidgets('200% text on a phone: the number stays, nothing overflows', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final f = _Fixture();
    await _pump(tester, f, width: 360);
    await _toEnd(tester);
    expect(
      find.descendant(of: _line, matching: find.text('40')).hitTestable(),
      findsOneWidget,
    );
    await tester.tap(_line);
    await tester.pumpAndSettle();
    expect(_row(f.outs.first).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.byType(MediaCover), findsWidgets);
  });

  testWidgets('the last line stays above the gesture bar', (tester) async {
    tester.view.padding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.resetPadding);
    await _pump(tester, _Fixture());
    await _toEnd(tester);
    expect(tester.getBottomLeft(_line).dy, 800 - 34);
  });
}
