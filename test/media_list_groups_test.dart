import 'dart:math';

import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/list_groups.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_episode_guide.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_list_group_rows.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';

import 'support/media_ops.dart';

// Groups in a list (design/media.md §11 "Groups in a list", request
// 2026-12-22) on invented titles.

const _people = {kim: 'Kim', dana: 'Dana'};

class Shelf {
  Shelf({this.kind = 'Other', List<String> owners = const []}) {
    ops.apply(
      (s) => [
        createListChange(id: list, name: 'Shelf', kind: kind, owners: owners),
      ],
    );
  }
  final String kind;
  final ops = MediaOps();
  final list = uid(0x700);
  final ids = <String, String>{};
  var _series = 0x800;

  String add(
    String title, {
    String type = 'Game',
    String? partOf,
    Map<String, Object?> auto = const {},
  }) {
    final e = ops.add(title, type: type, auto: auto);
    if (partOf != null) {
      ops.apply(
        (s) => [
          MediaChange('entry.edit', e, {
            'values': {'partOf': partOf},
          }),
        ],
      );
    }
    ops.apply(
      (s) => [
        listChange(
          list,
          members: [
            {'entry': e, 'in': true, 'manualPosition': ids.length},
          ],
        ),
      ],
    );
    return ids[title] = e;
  }

  void series(String name, List<String> titles) {
    final id = uid(_series++);
    ops.apply(
      (s) => [
        createListChange(id: id, name: name, kind: 'Series'),
        listChange(
          id,
          members: [
            for (final t in titles) {'entry': ids[t]!, 'in': true},
          ],
        ),
      ],
    );
  }

  void finish(String title) {
    final e = ids[title]!;
    ops.apply((s) => startChanges(s, e, person: kim, started: '2025-01'));
    ops.apply((s) => finishChanges(s, e, person: kim, date: '2025-02'));
  }

  MediaList get value => ops.state.list(list)!;
  List<String> get order => [for (final m in value.members) m.entry.title];
  List<MediaListGroup> get groups {
    final s = ops.state, l = s.list(list)!;
    return mediaListGroups(s, l, [for (final m in l.members) m.entry]);
  }

  /// `Name: titles…` per group.
  List<String> get shape => [
    for (final g in groups) '${g.title} ${g.start}-${g.end}',
  ];
}

/// Three series and loose games, as a shelf to play through.
Shelf shelf() {
  final f = Shelf();
  for (final t in [
    'Lone Kiln',
    'Tide Runner',
    'Tide Runner 2: Undertow',
    'Tide Runner 3',
    'Copper & Finch',
    'Copper & Finch: Going Aloft',
    'Copper & Finch: Up the Chimney',
    'Copper & Finch: All for None',
    'Paper Orchard',
    'Gloamhold',
    'Gloamhold 2',
    'Gloamhold: Mercenary',
  ]) {
    f.add(t);
  }
  f.series('Tide Runner', [
    'Tide Runner',
    'Tide Runner 2: Undertow',
    'Tide Runner 3',
  ]);
  f.series('Copper & Finch', [
    for (final t in f.ids.keys)
      if (t.startsWith('Copper')) t,
  ]);
  return f;
}

class _Host extends StatefulWidget {
  const _Host(this.f, {this.episodes, this.openEntry});
  final Shelf f;
  final MediaEpisodeSource? episodes;
  final void Function(String)? openEntry;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final labels = <String>[];
  Future<void> write(
    String label,
    List<MediaChange> Function(MediaState) plan,
  ) async => setState(() {
    labels.add(label);
    widget.f.ops.apply(plan);
  });

  @override
  Widget build(BuildContext context) => MediaListPage(
    state: widget.f.ops.state,
    listId: widget.f.list,
    person: kim,
    people: _people,
    episodes: widget.episodes,
    onApply: write,
    onOpenEntry: (id, {section}) => widget.openEntry?.call(id),
  );
}

Future<void> _pump(
  WidgetTester tester,
  Shelf f, {
  double height = 2400,
  MediaEpisodeSource? episodes,
  void Function(String)? openEntry,
}) async {
  tester.view.physicalSize = Size(390, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: _Host(f, episodes: episodes, openEntry: openEntry),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _header(String title) => find.ancestor(
  of: find.text(title),
  matching: find.byType(MediaGroupHeader),
);
Finder _row(Shelf f, String title) =>
    find.byKey(ValueKey('media-member-row-${f.ids[title]}'));

Finder _watched() =>
    find.byWidgetPredicate((w) => w is Icon && w.semanticLabel == 'Watched');

Finder _line(String text) => find.ancestor(
  of: find.textContaining(text),
  matching: find.byType(MediaEpisodeLine),
);

/// The empty circle of the episode whose line has [text].
Finder _circle(String text) => find.descendant(
  of: _line(text),
  matching: find.byKey(const ValueKey('media-episode-mark')),
);

Future<void> _menu(WidgetTester tester, String item) async {
  await tester.tap(find.byKey(const ValueKey('media-list-menu')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

/// Long-press [from] and let go at [dy] below (negative: above) it.
Future<void> _drag(WidgetTester tester, Finder from, double dy) async {
  final g = await tester.startGesture(tester.getCenter(from));
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pump(const Duration(milliseconds: 200));
  for (var i = 0; i < 10; i++) {
    await g.moveBy(Offset(0, dy / 10));
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pump(const Duration(milliseconds: 300));
  await g.up();
  await tester.pumpAndSettle();
}

class GuideFake implements MediaEpisodeSource {
  GuideFake(
    this.shows, {
    this.online = true,
    this.names = const [],
    this.released = const {},
  });

  /// Air dates, by (season, episode).
  final Map<(int, int), String> released;

  /// Episode names, in turn (else `Part 3 of 1`).
  final List<String> names;
  final Map<int, Map<int, int>> shows;
  bool online;
  final reads = <String>[];
  @override
  bool get canLoad => true;
  @override
  Future<List<MediaGuideSeason>?> seasons(int show) async {
    reads.add('$show');
    if (!online) return null;
    return [
      for (final s in shows[show]!.entries) MediaGuideSeason(s.key, s.value),
    ];
  }

  @override
  Future<List<MediaGuideEpisode>?> episodes(int show, int season) async {
    reads.add('$show/$season');
    if (!online) return null;
    return [
      for (var i = 1; i <= shows[show]![season]!; i++)
        MediaGuideEpisode(
          i,
          name: names.isEmpty
              ? 'Part $i of $season'
              : names[(season * 5 + i) % names.length],
          released: released[(season, i)],
        ),
    ];
  }
}

void main() {
  group('which rows group', () {
    test('neighbours of a series; else the name titles share', () {
      expect(shelf().shape, [
        'Tide Runner 1-4',
        'Copper & Finch 4-8',
        'Gloamhold 9-12',
      ]);
    });

    test('two neighbours stay rows; a series that comes back is a second '
        'group; one group for everything is none', () {
      final f = Shelf();
      for (final t in ['A1', 'A2', 'A3', 'B1', 'B2', 'A4', 'A5', 'A6']) {
        f.add('Tale $t', partOf: t.startsWith('A') ? 'Ash' : 'Birch');
      }
      expect(f.shape, ['Ash 0-3', 'Ash 5-8']);
      expect(f.groups.map((g) => g.key).toSet(), hasLength(2));
      final one = Shelf();
      for (final t in ['1', '2', '3', '4']) {
        one.add('Tale $t', partOf: 'Ash');
      }
      expect(one.shape, isEmpty);
    });

    test('in several series, the one that covers most neighbours, then the '
        'smaller', () {
      final f = Shelf();
      for (final t in ['Brick Moon', 'Brick Sun', 'Brick Sea', 'Brick Bat']) {
        f.add(t);
      }
      f.add('Other');
      f.series('Moonwars', ['Brick Moon', 'Brick Sun', 'Brick Sea']);
      f.series('Brick', ['Brick Moon', 'Brick Sun', 'Brick Sea', 'Brick Bat']);
      expect(f.shape, ['Brick 0-4']);
      final g = Shelf();
      for (final t in ['Brick Moon', 'Brick Sun', 'Brick Sea', 'Lone', 'X']) {
        g.add(t);
      }
      g.series('Moonwars', ['Brick Moon', 'Brick Sun', 'Brick Sea']);
      g.series('Brick', ['Brick Moon', 'Brick Sun', 'Brick Sea', 'X']);
      expect(g.shape, ['Moonwars 0-3']);
    });

    test('a Series list is one series already', () {
      final f = Shelf(kind: 'Series');
      for (final t in ['Saga', 'Saga 2', 'Saga 3', 'Odd One']) {
        f.add(t);
      }
      expect(f.shape, isEmpty);
    });

    test('a show by season, with its episodes when the season is split', () {
      final f = Shelf();
      for (var i = 1; i <= 3; i++) {
        f.add('Harbor S1E$i “N$i”', type: 'Episode', partOf: 'Harbor');
      }
      for (var i = 1; i <= 4; i++) {
        f.add('Harbor S2E$i “M$i”', type: 'Episode', partOf: 'Harbor');
      }
      f.add('Harbor: The Film', type: 'Movie');
      for (var i = 5; i <= 7; i++) {
        f.add('Harbor S2E$i “M$i”', type: 'Episode', partOf: 'Harbor');
      }
      expect(f.shape, [
        'Harbor S1 0-3',
        'Harbor S2E1–E4 3-7',
        'Harbor S2E5–E7 8-11',
      ]);
    });

    test('shows that alternate are one stretch, until one of them starts its '
        'next season', () {
      final f = Shelf();
      void week(int harbor, int beacon, int n, String year) {
        for (final (show, season) in [('Harbor', harbor), ('Beacon', beacon)]) {
          f.add(
            '$show S${season}E$n “$season.$n”',
            type: 'Episode',
            partOf: show,
            auto: {'released': '$year-10-0$n'},
          );
        }
      }

      for (var n = 1; n <= 3; n++) {
        week(2, 1, n, '2014');
      }
      for (var n = 1; n <= 3; n++) {
        week(3, 2, n, '2015');
      }
      expect(f.shape, [
        'Harbor S2 · Beacon S1 0-6',
        'Harbor S3 · Beacon S2 6-12',
      ]);
      expect(f.groups.first.years, '2014');
    });

    test('a story arc is named, never numbered', () {
      final f = Shelf();
      for (var i = 1; i <= 3; i++) {
        f.add(
          'Chapter $i',
          type: 'Episode',
          partOf: 'Harvest arc',
          auto: {
            'ids': {'tmdb': 'tv/9/season/4/episode/$i'},
          },
        );
      }
      f.add('End');
      expect(f.shape, ['Harvest arc 0-3']);
    });

    test('grouped by default only when groups hold half the rows', () {
      expect(mediaGroupsByDefault(shelf().groups, 12), isTrue);
      expect(mediaGroupsByDefault(shelf().groups, 30), isFalse);
    });
  });

  group('moving a block', () {
    test('any block to any place ends exactly there, whatever was placed '
        'before', () {
      final random = Random(7);
      final f = Shelf();
      for (var i = 0; i < 9; i++) {
        f.add('T$i');
      }
      for (var round = 0; round < 60; round++) {
        final s = f.ops.state;
        final order = [for (final m in f.value.members) m.entry.id];
        final start = random.nextInt(9);
        final length = 1 + random.nextInt(min(4, 9 - start));
        final block = order.sublist(start, start + length);
        final rest = [...order]..removeRange(start, start + length);
        final at = random.nextInt(rest.length + 1);
        final change = placeMembersChange(
          s,
          f.list,
          block,
          after: at == 0 ? null : rest[at - 1],
        );
        f.ops.apply((_) => [change]);
        expect(
          [for (final m in f.value.members) m.entry.id],
          rest..insertAll(at, block),
          reason: 'round $round',
        );
      }
    });

    test('a row moved right after the same row again still moves', () {
      final f = Shelf();
      for (final t in ['A', 'B', 'C', 'D']) {
        f.add(t);
      }
      void place(String t, String after) => f.ops.apply(
        (s) => [placeMemberChange(s, f.list, f.ids[t]!, after: f.ids[after])],
      );
      place('D', 'A');
      place('B', 'A');
      expect(f.order, ['A', 'B', 'D', 'C']);
      place('D', 'A');
      expect(f.order, ['A', 'D', 'B', 'C']);
    });
  });

  group('list page', () {
    Shelf long() {
      final f = shelf();
      for (var i = 0; i < 12; i++) {
        f.add('Marrow Vale: Part $i');
      }
      return f;
    }

    testWidgets('a short list shows every group open; tapping folds one', (
      tester,
    ) async {
      final f = shelf();
      await _pump(tester, f);
      expect(find.byType(MediaGroupHeader), findsNWidgets(3));
      expect(_row(f, 'Tide Runner'), findsOneWidget);
      expect(find.text('Going Aloft'), findsOneWidget);
      await tester.tap(_header('Copper & Finch').first);
      await tester.pumpAndSettle();
      expect(find.text('Going Aloft'), findsNothing);
      expect(find.text('0 of 12'), findsOneWidget, reason: 'count stays');
    });

    testWidgets('a long list opens only the group with Next, which follows '
        'Next; leaving the list forgets folds', (tester) async {
      final f = long();
      f.finish('Lone Kiln');
      await _pump(tester, f);
      expect(_row(f, 'Tide Runner'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(find.text('Going Aloft'), findsNothing);
      expect(find.text('Part 3'), findsNothing);
      expect(find.byType(MediaGroupHeader), findsNWidgets(4));

      await tester.tap(_header('Copper & Finch'));
      await tester.pumpAndSettle();
      expect(find.text('Going Aloft'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, f);
      expect(find.text('Going Aloft'), findsNothing);
    });

    testWidgets('a folded group with Next names it', (tester) async {
      final f = long();
      f.finish('Lone Kiln');
      f.finish('Tide Runner');
      await _pump(tester, f);
      expect(find.text('1 of 3'), findsOneWidget);
      await tester.tap(_header('Tide Runner').first);
      await tester.pumpAndSettle();
      expect(find.text('Next: Tide Runner 2: Undertow'), findsOneWidget);
    });

    testWidgets('finished rows at the top stay one row and the same count; '
        'the group they reach into shows from Next', (tester) async {
      final f = long();
      for (final t in [
        'Lone Kiln',
        'Tide Runner',
        'Tide Runner 2: Undertow',
        'Tide Runner 3',
        'Copper & Finch',
      ]) {
        f.finish(t);
      }
      await _pump(tester, f);
      expect(find.text('5 finished'), findsOneWidget);
      expect(_header('Tide Runner'), findsNothing);
      expect(find.text('1 of 4'), findsOneWidget, reason: 'the whole group');
      expect(_row(f, 'Copper & Finch'), findsNothing);
      expect(_row(f, 'Copper & Finch: Going Aloft'), findsOneWidget);
      await tester.tap(find.text('5 finished'));
      await tester.pumpAndSettle();
      expect(_header('Tide Runner'), findsOneWidget);
      expect(_row(f, 'Copper & Finch'), findsOneWidget);
      expect(find.text('Hide 5 finished'), findsOneWidget);
    });

    testWidgets('dragging a header moves the whole block in one action', (
      tester,
    ) async {
      final f = long();
      f.finish('Lone Kiln');
      await _pump(tester, f);
      // Up over the open Tide Runner group's rows: lands above that group.
      await _drag(tester, _header('Copper & Finch'), -150);
      expect(f.order.sublist(0, 8), [
        'Lone Kiln',
        'Copper & Finch',
        'Copper & Finch: Going Aloft',
        'Copper & Finch: Up the Chimney',
        'Copper & Finch: All for None',
        'Tide Runner',
        'Tide Runner 2: Undertow',
        'Tide Runner 3',
      ]);
      final host = tester.state<_HostState>(find.byType(_Host));
      expect(host.labels, ['Move Copper & Finch']);
    });

    testWidgets('an open group folds under the finger while it is dragged', (
      tester,
    ) async {
      final f = shelf();
      await _pump(tester, f);
      final g = await tester.startGesture(
        tester.getCenter(_header('Copper & Finch').first),
      );
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Going Aloft'), findsNothing);
      for (var i = 0; i < 9; i++) {
        await g.moveBy(const Offset(0, 10));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pump(const Duration(milliseconds: 300));
      await g.up();
      await tester.pumpAndSettle();
      expect(f.order.indexOf('Paper Orchard'), 4);
      expect(f.order.indexOf('Copper & Finch'), 5);
      expect(find.text('Going Aloft'), findsOneWidget, reason: 'open again');
    });

    testWidgets('a long press let go, a right click and the menu key open the '
        'moves', (tester) async {
      final f = long();
      await _pump(tester, f);
      final at = tester.getCenter(_header('Copper & Finch'));
      final g = await tester.startGesture(at);
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump(const Duration(milliseconds: 200));
      await g.up();
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      await tester.tap(find.text('Move to top'));
      await tester.pumpAndSettle();
      expect(f.order.first, 'Copper & Finch');
      expect(f.order[4], 'Lone Kiln');

      // Keyboard: focus the header, Shift+F10, Move down.
      Focus.of(
        tester.element(
          find.descendant(
            of: _header('Copper & Finch').first,
            matching: find.byType(Row).first,
          ),
        ),
      ).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.text('Move up'), findsNothing, reason: 'already on top');
      await tester.tap(find.text('Move down'));
      await tester.pumpAndSettle();
      expect(f.order.first, 'Lone Kiln');
      expect(f.order[1], 'Copper & Finch');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    });

    testWidgets('a header says its state to assistive tech', (tester) async {
      final handle = tester.ensureSemantics();
      final f = long();
      await _pump(tester, f);
      expect(
        tester.getSemantics(_header('Copper & Finch')),
        isSemantics(
          label: 'Copper & Finch, 0 of 4 done',
          isButton: true,
          hasExpandedState: true,
          isExpanded: false,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('⋮ folds and opens all, and turns groups off', (tester) async {
      final f = long();
      await _pump(tester, f);
      await _menu(tester, 'Open all groups');
      expect(find.text('Going Aloft'), findsOneWidget);
      expect(find.text('Part 11'), findsOneWidget);
      await _menu(tester, 'Fold all groups');
      expect(find.text('Going Aloft'), findsNothing);
      await _menu(tester, 'Group by series');
      expect(find.byType(MediaGroupHeader), findsNothing);
      expect(find.text('Copper & Finch: Going Aloft'), findsOneWidget);
    });

    testWidgets('a long open group folds from under its rows', (tester) async {
      final f = long();
      await _pump(tester, f, height: 700);
      await _menu(tester, 'Open all groups');
      await tester.scrollUntilVisible(
        find.text('Fold Marrow Vale'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Fold Marrow Vale'));
      await tester.pumpAndSettle();
      expect(_header('Marrow Vale'), findsOneWidget);
      expect(find.text('Part 3'), findsNothing);
    });

    testWidgets('long notes show three lines until More, for this visit; '
        'short ones whole', (tester) async {
      final f = shelf();
      final more = find.byKey(const ValueKey('media-note-more'));
      f.ops.setNotes(f.list, 'Play in **any** order.', list: true);
      await _pump(tester, f);
      expect(more, findsNothing);
      f.ops.setNotes(
        f.list,
        [
          for (var i = 0; i < 12; i++) '- Point $i about this shelf.',
        ].join('\n'),
        list: true,
      );
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, f);
      double height() =>
          tester.getSize(find.byKey(const ValueKey('media-list-notes'))).height;
      final short = height();
      expect(short, lessThan(160));
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(height(), greaterThan(short * 1.5));
      expect(find.text('Less'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, f);
      expect(height(), short);
    });

    testWidgets('a search shows matches with no groups', (tester) async {
      final f = long();
      await _pump(tester, f);
      await tester.tap(find.byKey(const ValueKey('media-list-search-toggle')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('media-list-search')),
        'aloft',
      );
      await tester.pumpAndSettle();
      expect(find.byType(MediaGroupHeader), findsNothing);
      expect(_row(f, 'Copper & Finch: Going Aloft'), findsOneWidget);
    });
  });

  group('unfolding a show', () {
    Map<String, Object?> tv(int id, int episodes) => {
      'ids': {'tmdb': 'tv:$id'},
      'episodes': episodes,
    };

    testWidgets('one season: its episodes, with the watched ones marked, and '
        'nothing read before', (tester) async {
      final f = Shelf();
      final show = f.add('Kelp Street', type: 'Show', auto: tv(1, 4));
      f.add('A Film', type: 'Movie');
      f.ops.apply(
        (s) => watchChanges(s, show, person: kim, episodes: ['s1e1', 's1e2']),
      );
      final guide = GuideFake({
        1: {1: 4},
      });
      final opened = <String>[];
      await _pump(tester, f, episodes: guide, openEntry: opened.add);
      expect(guide.reads, isEmpty);
      expect(find.text('2 of 4'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('media-show-fold-$show')));
      await tester.pumpAndSettle();
      expect(guide.reads, ['1', '1/1']);
      expect(find.byType(MediaEpisodeLine), findsNWidgets(4));
      expect(_watched(), findsNWidgets(2));
      expect(f.value.members, hasLength(2), reason: 'no entries made');
      // A tap on the row only opens its menu; on its circle it marks.
      await tester.tap(find.text('E3 Part 3 of 1'));
      await tester.pumpAndSettle();
      expect(find.text('Watched today'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('2 of 4'), findsOneWidget);
      await tester.tap(_circle('E3 '));
      await tester.pumpAndSettle();
      expect(find.text('3 of 4'), findsOneWidget);
      expect(f.ops.state.entries[show]!.watches.first, (
        person: kim,
        day: f.ops.today,
        episode: 's1e3',
      ));
      await tester.tap(find.text('E1 Part 1 of 1'));
      await tester.pumpAndSettle();
      expect(find.text('Watched again today'), findsOneWidget);
      expect(find.text('Open'), findsNothing, reason: 'not an entry');
      await tester.tap(find.text('Not watched'));
      await tester.pumpAndSettle();
      expect(find.text('2 of 4'), findsOneWidget);
      expect(opened, isEmpty);
      // Up to here: no day claimed unless one is given.
      await tester.longPress(find.text('E4 Part 4 of 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Watched up to here…'));
      await tester.pumpAndSettle();
      expect(find.text('Watched up to S1E4'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final e = f.ops.state.entries[show]!;
      expect(e.watched, {kim: 4});
      expect(
        [for (final w in e.watches) (w.episode, w.day)],
        [('s1e3', f.ops.today), ('s1e1', null), ('s1e2', null), ('s1e4', null)],
      );
      expect(e.playthroughs.single.state, 'finished');
      await tester.tap(find.byKey(ValueKey('media-show-fold-$show')));
      await tester.pumpAndSettle();
      expect(find.byType(MediaEpisodeLine), findsNothing);
    });

    testWidgets('only the empty circle marks: a near miss, a watched one and '
        'an unaired one change nothing', (tester) async {
      final f = Shelf();
      final show = f.add('Kelp Street', type: 'Show', auto: tv(1, 4));
      f.ops.apply(
        (s) => watchChanges(
          s,
          show,
          person: kim,
          episodes: ['s1e1'],
          day: '2026-01-02',
        ),
      );
      await _pump(
        tester,
        f,
        episodes: GuideFake(
          {
            1: {1: 4},
          },
          released: {(1, 4): '2999-01-01'},
        ),
      );
      List<(String?, String?)> watches() => [
        for (final w in f.ops.state.entries[show]!.watches) (w.episode, w.day),
      ];
      final before = [('s1e1', '2026-01-02')];
      await tester.tap(find.byKey(ValueKey('media-show-fold-$show')));
      await tester.pumpAndSettle();
      // The circle's target: the row's height, to the row's end, slim rows.
      final row = tester.getRect(_line('E2 ')),
          target = tester.getRect(_circle('E2 '));
      expect(row.height, 40);
      expect(target.height, row.height);
      expect(target.width, greaterThanOrEqualTo(48));
      expect(target.right, row.right);
      // Beside it: the menu, where the finger was.
      final miss = Offset(target.left - 2, target.center.dy);
      await tester.tapAt(miss);
      await tester.pumpAndSettle();
      final item = find.byKey(const ValueKey('media-episode-today'));
      expect(item, findsOneWidget);
      expect(
        (tester.getTopLeft(item).dy - miss.dy).abs(),
        lessThan(24),
        reason: 'opens at the tap',
      );
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(watches(), before);
      // Watched: no control over its circle; a tap there is the row's.
      expect(_circle('E1 '), findsNothing);
      await tester.tap(_watched());
      await tester.pumpAndSettle();
      expect(find.text('Watched again today'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(watches(), before);
      // Unaired, and nothing known of it: no circle, no empty menu.
      expect(_circle('E4 '), findsNothing);
      await tester.tap(find.textContaining('E4 '));
      await tester.longPress(find.textContaining('E4 '));
      await tester.tap(
        find.textContaining('E4 '),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenuItem<String>), findsNothing);
      // A long press on the circle is still the row's menu.
      await tester.longPress(_circle('E3 '));
      await tester.pumpAndSettle();
      expect(item, findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(watches(), before);
      await tester.tapAt(target.centerRight - const Offset(1, 0));
      await tester.pumpAndSettle();
      expect(watches(), [('s1e2', f.ops.today), ...before]);
    });

    testWidgets('the row and its circle are two actions to a screen reader '
        'and the keyboard', (tester) async {
      final handle = tester.ensureSemantics();
      final f = Shelf();
      final show = f.add('Kelp Street', type: 'Show', auto: tv(1, 2));
      await _pump(
        tester,
        f,
        episodes: GuideFake({
          1: {1: 2},
        }),
      );
      await tester.tap(find.byKey(ValueKey('media-show-fold-$show')));
      await tester.pumpAndSettle();
      expect(
        find.semantics.byLabel('Mark E2 Part 2 of 1 watched today'),
        isSemantics(isButton: true, hasTapAction: true),
      );
      expect(
        find.semantics.byLabel('E2 Part 2 of 1'),
        isSemantics(isButton: true, hasTapAction: true, onTapHint: 'Show menu'),
      );
      handle.dispose();
      void focus(Finder of) => Focus.of(tester.element(of)).requestFocus();
      // A click elsewhere is not where a later Enter opens the menu.
      await tester.tap(_circle('E1 '));
      await tester.pumpAndSettle();
      focus(find.text('E2 Part 2 of 1'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final item = find.byKey(const ValueKey('media-episode-today'));
      expect(item, findsOneWidget);
      expect(
        (tester.getTopLeft(item).dy - tester.getCenter(_line('E2 ')).dy).abs(),
        lessThan(24),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      // Tab goes from the row to its circle; Enter there marks it.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(f.ops.state.entries[show]!.watched, {kim: 2});
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('a shared list: only my column has a circle, at '
          '${scale.round() * 100}% text', (tester) async {
        final f = Shelf(owners: [kim, dana]);
        final show = f.add('Kelp Street', type: 'Show', auto: tv(1, 3));
        f.ops.apply(
          (s) => watchChanges(s, show, person: dana, episodes: ['s1e1']),
        );
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(
          tester,
          f,
          episodes: GuideFake({
            1: {1: 3},
          }),
        );
        await tester.tap(find.byKey(ValueKey('media-show-fold-$show')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final target = tester.getRect(_circle('E1 '));
        expect(target.width, greaterThanOrEqualTo(48));
        final icon = tester.getRect(
          find.descendant(
            of: _line('E1 '),
            matching: find.byIcon(Icons.radio_button_unchecked),
          ),
        );
        expect(target.contains(icon.topLeft), isTrue);
        expect(target.contains(icon.bottomRight), isTrue);
        // The other's ✓ is theirs: a tap there is the row's menu.
        final theirs = tester.getRect(
          find.descendant(of: _line('E1 '), matching: find.byIcon(Icons.check)),
        );
        expect(target.overlaps(theirs), isFalse);
        await tester.tapAt(theirs.center);
        await tester.pumpAndSettle();
        expect(find.text('Watched today'), findsOneWidget);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        await tester.tap(_circle('E1 '));
        await tester.pumpAndSettle();
        expect(f.ops.state.entries[show]!.watched, {dana: 1, kim: 1});
        expect(_circle('E1 '), findsNothing);
      });
    }

    testWidgets('unfolds on a search hit too', (tester) async {
      final f = Shelf();
      final show = f.add('Kelp Street', type: 'Show', auto: tv(1, 4));
      f.add('A Film', type: 'Movie');
      await _pump(
        tester,
        f,
        episodes: GuideFake({
          1: {1: 4},
        }),
      );
      await tester.tap(find.byKey(const ValueKey('media-list-search-toggle')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('media-list-search')),
        'kelp',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('media-show-fold-$show')));
      await tester.pumpAndSettle();
      expect(find.byType(MediaEpisodeLine), findsNWidgets(4));
    });

    testWidgets('a Together run shows its Next on a film only one person has '
        'seen', (tester) async {
      final f = Shelf();
      f.add('A Film', type: 'Movie');
      f.add('B Film', type: 'Movie');
      f.finish('A Film');
      f.ops.apply(
        (s) => createRunChanges(
          s,
          id: uid(0x7f0),
          list: f.list,
          person: kim,
          queue: 'Together',
          household: [kim, dana],
        ),
      );
      await _pump(tester, f);
      expect(find.text('Together · 0 of 2'), findsOneWidget);
      expect(
        find.descendant(of: _row(f, 'A Film'), matching: find.text('Next')),
        findsOneWidget,
      );
    });

    testWidgets('several seasons stay folded; recorded watches mark their '
        'own episodes', (tester) async {
      final f = Shelf();
      final show = f.add(
        'Kelp Street',
        type: 'Show',
        auto: {
          ...tv(1, 5),
          'watches': {
            '$kim/2026-01-02/s1e1': true,
            '$kim/2026-01-03/s1e2': true,
            '$kim/2026-01-04/s2e3': true,
            '$dana/2026-01-04/s2e1': true,
          },
        },
      );
      await _pump(
        tester,
        f,
        episodes: GuideFake({
          1: {1: 2, 2: 3},
        }),
      );
      await tester.tap(find.byKey(ValueKey('media-show-fold-$show')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Season 1'), findsOneWidget);
      expect(find.text('1 of 3'), findsOneWidget);
      expect(_watched(), findsOneWidget);
      await tester.tap(find.textContaining('Season 2'));
      await tester.pumpAndSettle();
      expect(find.byType(MediaEpisodeLine), findsNWidgets(5));
      expect(_watched(), findsNWidgets(2));
    });

    testWidgets('offline it says so and tries again; with no catalogue there '
        'is no chevron', (tester) async {
      final f = Shelf();
      final show = f.add('Kelp Street', type: 'Show', auto: tv(1, 4));
      final guide = GuideFake({
        1: {1: 4},
      }, online: false);
      await _pump(tester, f, episodes: guide);
      await tester.tap(find.byKey(ValueKey('media-show-fold-$show')));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load the episodes"), findsOneWidget);
      guide.online = true;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byType(MediaEpisodeLine), findsNWidgets(4));
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, f);
      expect(find.byType(MediaShowFold), findsNothing);
    });
  });

  group('an episode or a film that is an entry of the list', () {
    Finder mark(Shelf f, String title) => find.descendant(
      of: _row(f, title),
      matching: find.byKey(const ValueKey('media-episode-mark')),
    );
    Finder inRow(Shelf f, String title, String text) =>
        find.descendant(of: _row(f, title), matching: find.text(text));
    Map<String, Object?> episode(int show, int n, {String? released}) => {
      'ids': {'tmdb': 'tv/$show/season/1/episode/$n'},
      'released': ?released,
    };
    void run(Shelf f, String queue, {String? since}) {
      f.ops.apply(
        (s) => createRunChanges(
          s,
          id: uid(0x7f0),
          list: f.list,
          person: kim,
          queue: queue,
          household: [kim, dana],
        ),
      );
      if (since != null) {
        f.ops.apply(
          (s) => [
            runChange(uid(0x7f0), values: {'since': since}),
          ],
        );
      }
    }

    /// Two shows in watch order with a film between; Kelp Street has an entry
    /// of its own (outside the list), Bell Harbor has none.
    (Shelf, String) mixed() {
      final f = Shelf();
      final show = f.ops.add(
        'Kelp Street',
        type: 'Show',
        auto: {
          'ids': {'tmdb': 'tv:1'},
          'episodes': 3,
        },
      );
      f.add(
        'Kelp Street S1E1 “Low Tide”',
        type: 'Episode',
        auto: episode(1, 1),
      );
      f.add('Bell Harbor S1E1 “Fog”', type: 'Episode', auto: episode(2, 1));
      f.add('A Lantern Too Far', type: 'Movie');
      f.add('Kelp Street S1E2 “Ebb”', type: 'Episode', auto: episode(1, 2));
      f.add(
        'Kelp Street S1E3 “Flow”',
        type: 'Episode',
        auto: episode(1, 3, released: '2999-01-01'),
      );
      return (f, show);
    }

    testWidgets('the circle marks it, on its show too; the rest of the row '
        'opens the menu, and Open there its page', (tester) async {
      final (f, show) = mixed();
      final opened = <String>[];
      await _pump(tester, f, openEntry: opened.add);
      const first = 'Kelp Street S1E1 “Low Tide”';
      expect(inRow(f, first, 'Next'), findsOneWidget);
      final row = tester.getRect(_row(f, first)),
          target = tester.getRect(mark(f, first));
      expect(target.right, row.right);
      expect(target.size, const Size(56, 48));
      expect(row.height, 64, reason: 'as every row of the list');
      await tester.tapAt(Offset(target.left - 4, target.center.dy));
      await tester.pumpAndSettle();
      expect(find.text('Watched today'), findsOneWidget);
      expect(find.text('Remove from Shelf'), findsOneWidget);
      expect(find.byType(PopupMenuDivider), findsOneWidget);
      expect(opened, isEmpty);
      await tester.tap(find.byKey(const ValueKey('media-episode-open')));
      await tester.pumpAndSettle();
      expect(opened, [f.ids[first]]);
      await tester.tap(mark(f, first));
      await tester.pumpAndSettle();
      final host = tester.state<_HostState>(find.byType(_Host));
      expect(host.labels, ['Watched Kelp Street S1E1']);
      expect(f.ops.state.entries[show]!.watched, {kim: 1});
      expect(
        f.ops.state.doneFor(f.ops.state.entries[f.ids[first]]!, kim),
        true,
      );
      expect(mark(f, first), findsNothing);
      // One whose show has no entry is marked on itself.
      await tester.tap(mark(f, 'Bell Harbor S1E1 “Fog”'));
      await tester.pumpAndSettle();
      expect(host.labels.last, 'Watched Bell Harbor S1E1');
      expect(f.ops.state.entries[f.ids['Bell Harbor S1E1 “Fog”']]!.watched, {
        kim: 1,
      });
      // Not out yet: no circle, but its menu has the list's choices.
      expect(mark(f, 'Kelp Street S1E3 “Flow”'), findsNothing);
      await tester.tap(_row(f, 'Kelp Street S1E3 “Flow”'));
      await tester.pumpAndSettle();
      expect(find.text('Watched today'), findsNothing);
      expect(find.text('Open'), findsOneWidget);
    });

    testWidgets('a watch marked on the show shows here, and Not watched here '
        'takes it back there', (tester) async {
      final (f, show) = mixed();
      f.ops.apply(
        (s) => watchChanges(s, show, person: kim, episodes: ['s1e2']),
      );
      await _pump(tester, f);
      const second = 'Kelp Street S1E2 “Ebb”';
      expect(mark(f, second), findsNothing);
      await tester.tap(_row(f, second));
      await tester.pumpAndSettle();
      expect(find.text('Watched again today'), findsOneWidget);
      expect(find.text('Watched Kelp Street up to here…'), findsOneWidget);
      await tester.tap(find.text('Not watched'));
      await tester.pumpAndSettle();
      expect(f.ops.state.entries[show]!.watched[kim] ?? 0, 0);
      expect(mark(f, second), findsOneWidget);
    });

    testWidgets('a film has the circle too and its tap still opens its page', (
      tester,
    ) async {
      final (f, _) = mixed();
      final opened = <String>[];
      await _pump(tester, f, openEntry: opened.add);
      const film = 'A Lantern Too Far';
      expect(
        tester.getRect(mark(f, film)).right,
        tester.getRect(mark(f, 'Bell Harbor S1E1 “Fog”')).right,
      );
      await tester.tap(_row(f, film));
      await tester.pumpAndSettle();
      expect(opened, [f.ids[film]]);
      await tester.tap(mark(f, film));
      await tester.pumpAndSettle();
      final p = f.ops.state.entries[f.ids[film]]!.playthroughs.single;
      expect((p.state, p.finished), ('finished', f.ops.today));
      expect(p.who, [kim]);
      expect(mark(f, film), findsNothing);
    });

    testWidgets('in a Together run one tap counts for its people', (
      tester,
    ) async {
      final (f, show) = mixed();
      run(f, 'Together');
      await _pump(tester, f);
      await tester.tap(mark(f, 'Kelp Street S1E1 “Low Tide”'));
      await tester.pumpAndSettle();
      expect(f.ops.state.entries[show]!.watched, {kim: 1, dana: 1});
      expect(find.text('Together · 1 of 5'), findsOneWidget);
      expect(inRow(f, 'Bell Harbor S1E1 “Fog”', 'Next'), findsOneWidget);
    });

    testWidgets('in a Solo run it counts for its person, whoever the show is '
        'being watched with', (tester) async {
      final (f, show) = mixed();
      f.ops.apply(
        (s) => startChanges(
          s,
          show,
          person: kim,
          who: [kim, dana],
          started: '2026-12-01',
        ),
      );
      await _pump(tester, f);
      const first = 'Kelp Street S1E1 “Low Tide”';
      await tester.tap(mark(f, first));
      await tester.pumpAndSettle();
      expect(f.ops.state.entries[show]!.watched, {kim: 1, dana: 1});
      expect(
        tester.state<_HostState>(find.byType(_Host)).labels.last,
        'Watched Kelp Street S1E1 with Dana',
      );
      run(f, 'Solo');
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, f);
      await tester.tap(mark(f, 'Kelp Street S1E2 “Ebb”'));
      await tester.pumpAndSettle();
      expect(f.ops.state.entries[show]!.watched, {kim: 2, dana: 1});
    });

    testWidgets('a Together run waits for each of its people: seen by one, a '
        'title has their ✓ and the circle, on a show\'s rows too', (
      tester,
    ) async {
      final (f, _) = mixed();
      final other = f.add(
        'Harbor Lane',
        type: 'Show',
        auto: {
          'ids': {'tmdb': 'tv:3'},
          'episodes': 2,
        },
      );
      const first = 'Kelp Street S1E1 “Low Tide”', film = 'A Lantern Too Far';
      f.ops.apply(
        (s) => [
          ...watchChanges(s, f.ids[first]!, person: kim, episodes: [null]),
          ...watchChanges(s, other, person: kim, episodes: ['s1e1']),
          ...watchedChanges(s, f.ids[film]!, person: kim, date: '2026-01-02'),
        ],
      );
      run(f, 'Together');
      await _pump(
        tester,
        f,
        episodes: GuideFake({
          3: {1: 2},
        }),
      );
      for (final t in [first, film]) {
        expect(
          find.descendant(
            of: _row(f, t),
            matching: find.byIcon(Icons.check_circle),
          ),
          findsOneWidget,
        );
        await tester.tap(mark(f, t));
        await tester.pumpAndSettle();
        expect(mark(f, t), findsNothing);
        expect(
          f.ops.state.doneBy(f.ops.state.entries[f.ids[t]]!, [kim, dana]),
          isTrue,
        );
      }
      await tester.tap(find.byKey(ValueKey('media-show-fold-$other')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: _line('E1 '), matching: _watched()),
        findsOneWidget,
      );
      await tester.tap(_circle('E1 '));
      await tester.pumpAndSettle();
      expect(f.ops.state.entries[other]!.watched, {kim: 1, dana: 1});
      expect(_circle('E1 '), findsNothing);
    });

    testWidgets(
      'a plan of one\'s own is finished by it: for the run\'s people, '
      'and on another day',
      (tester) async {
        final (f, _) = mixed();
        const film = 'A Lantern Too Far', fog = 'Bell Harbor S1E1 “Fog”';
        f.ops.apply(
          (s) => [
            for (final t in [film, fog])
              planChange(s, f.ids[t]!, person: kim, who: [kim]),
          ],
        );
        run(f, 'Together');
        await _pump(tester, f);
        await tester.tap(mark(f, film));
        await tester.pumpAndSettle();
        final p = f.ops.state.entries[f.ids[film]]!.playthroughs.single;
        expect(p.state, 'finished');
        expect(p.who, unorderedEquals([kim, dana]));
        expect(mark(f, film), findsNothing);
        await tester.tap(_row(f, fog));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Watched another day…'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        final q = f.ops.state.entries[f.ids[fog]]!.playthroughs.single;
        expect((q.state, q.finished), ('finished', '2026-12-09'));
        expect(mark(f, fog), findsNothing);
      },
    );

    testWidgets('a viewing or plan with someone else in it stays open when a '
        'tap counts only for me', (tester) async {
      final (f, show) = mixed();
      const film = 'A Lantern Too Far', first = 'Kelp Street S1E1 “Low Tide”';
      f.ops.apply(
        (s) => [
          for (final t in [film, first])
            planChange(s, f.ids[t]!, person: kim, who: [kim, dana]),
          ...startChanges(
            s,
            show,
            person: kim,
            who: [kim, dana],
            started: '2026-12-01',
          ),
        ],
      );
      f.ops.apply(
        (s) => watchChanges(
          s,
          show,
          person: kim,
          episodes: ['s1e2', 's1e3'],
          day: '2026-12-02',
        ),
      );
      run(f, 'Solo');
      await _pump(tester, f);
      for (final t in [film, first]) {
        await tester.tap(mark(f, t));
        await tester.pumpAndSettle();
        expect(mark(f, t), findsNothing);
        expect(
          f.ops.state.entries[f.ids[t]]!.plannedOf(kim)?.who,
          unorderedEquals([kim, dana]),
          reason: t,
        );
        expect(
          f.ops.state.doneFor(f.ops.state.entries[f.ids[t]]!, dana),
          isFalse,
        );
      }
      // It was my last episode, not Dana's: our viewing goes on.
      final e = f.ops.state.entries[show]!;
      expect(e.watched, {kim: 3});
      expect(e.activeOf(dana), isNotNull);
      expect(f.ops.state.doneFor(e, dana), isFalse);
    });

    testWidgets('a plan of the episode is finished from its show\'s rows too, '
        'and with no run by everyone in it', (tester) async {
      final (f, show) = mixed();
      const first = 'Kelp Street S1E1 “Low Tide”', film = 'A Lantern Too Far';
      f.ops.apply(
        (s) => [
          planChange(s, f.ids[first]!, person: kim, who: [kim]),
          planChange(s, f.ids[film]!, person: kim, who: [kim, dana]),
          listChange(
            f.list,
            members: [
              {'entry': show, 'in': true, 'manualPosition': 90},
            ],
          ),
        ],
      );
      await _pump(
        tester,
        f,
        episodes: GuideFake({
          1: {1: 3},
        }),
      );
      await tester.tap(mark(f, film));
      await tester.pumpAndSettle();
      final p = f.ops.state.entries[f.ids[film]]!.playthroughs.single;
      expect(p.state, 'finished');
      expect(p.who, unorderedEquals([kim, dana]));
      await tester.tap(find.byKey(ValueKey('media-show-fold-$show')));
      await tester.pumpAndSettle();
      await tester.tap(_circle('E1 '));
      await tester.pumpAndSettle();
      expect(mark(f, first), findsNothing);
      expect(
        f.ops.state.entries[f.ids[first]]!.playthroughs.single.state,
        'finished',
      );
    });

    testWidgets('while a show is watched again its episode here waits too', (
      tester,
    ) async {
      final (f, show) = mixed();
      f.ops.apply(
        (s) => watchChanges(
          s,
          show,
          person: kim,
          episodes: ['s1e1', 's1e2', 's1e3'],
          day: '2026-01-02',
        ),
      );
      f.ops.apply(
        (s) => startChanges(s, show, person: kim, started: '2026-12-01'),
      );
      await _pump(tester, f);
      const first = 'Kelp Street S1E1 “Low Tide”';
      expect(
        find.descendant(
          of: _row(f, first),
          matching: find.byIcon(Icons.replay),
        ),
        findsOneWidget,
      );
      await tester.tap(mark(f, first));
      await tester.pumpAndSettle();
      expect(mark(f, first), findsNothing);
      final s = f.ops.state;
      expect(s.shownEpisodes(s.entries[show]!, kim), {'s1e1'});
    });

    testWidgets('a run from a day: ↻ beside the circle, Last too, until it is '
        'watched again', (tester) async {
      final (f, show) = mixed();
      f.ops.apply(
        (s) => watchChanges(
          s,
          show,
          person: kim,
          episodes: ['s1e1'],
          day: '2026-01-02',
        ),
      );
      run(f, 'Solo', since: '2026-12-01');
      f.ops.apply(
        (s) => [
          runChange(
            uid(0x7f0),
            members: [
              {'entry': f.ids['Bell Harbor S1E1 “Fog”'], 'last': true},
            ],
          ),
        ],
      );
      await _pump(tester, f);
      const first = 'Kelp Street S1E1 “Low Tide”';
      Finder replay() => find.descendant(
        of: _row(f, first),
        matching: find.byIcon(Icons.replay),
      );
      expect(replay(), findsOneWidget);
      expect(inRow(f, 'Bell Harbor S1E1 “Fog”', 'Last'), findsOneWidget);
      expect(mark(f, 'Bell Harbor S1E1 “Fog”'), findsOneWidget);
      await tester.tap(mark(f, first));
      await tester.pumpAndSettle();
      expect(replay(), findsNothing);
      expect(mark(f, first), findsNothing);
      expect(find.text('1 of 5'), findsOneWidget);
      // Asked for again the same day, it counts from tomorrow: today's tap
      // would change nothing, so there is no circle.
      await tester.tap(_row(f, first));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rewatch in Solo run'));
      await tester.pumpAndSettle();
      expect(replay(), findsOneWidget);
      expect(mark(f, first), findsNothing);
    });

    testWidgets('rows marked here stay in place when they would join the '
        'folded finished ones', (tester) async {
      final f = Shelf();
      for (var n = 1; n <= 7; n++) {
        f.add(
          'Kelp Street S1E$n “Part $n”',
          type: 'Episode',
          auto: episode(1, n),
        );
      }
      for (var n = 1; n <= 5; n++) {
        f.ops.apply(
          (s) => watchChanges(
            s,
            f.ids['Kelp Street S1E$n “Part $n”']!,
            person: kim,
            episodes: [null],
          ),
        );
      }
      await _pump(tester, f);
      expect(find.text('5 finished'), findsOneWidget);
      const sixth = 'Kelp Street S1E6 “Part 6”';
      final at = tester.getTopLeft(_row(f, sixth));
      await tester.tap(mark(f, sixth));
      await tester.pumpAndSettle();
      expect(find.text('5 finished'), findsOneWidget);
      expect(tester.getTopLeft(_row(f, sixth)), at);
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, f);
      expect(find.text('6 finished'), findsOneWidget);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('a shared list: my column has the circle, and Next stays '
          'readable, at ${scale.round() * 100}% text', (tester) async {
        final f = Shelf(owners: [kim, dana]);
        const title = 'Kelp Street S1E1 “Low Tide”';
        f.add(title, type: 'Episode', auto: episode(1, 1));
        f.ops.apply(
          (s) => watchChanges(s, f.ids[title]!, person: dana, episodes: [null]),
        );
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(tester, f);
        expect(tester.takeException(), isNull);
        expect(inRow(f, title, 'Next'), findsOneWidget);
        final theirs = tester.getRect(
          find.descendant(
            of: _row(f, title),
            matching: find.byIcon(Icons.check),
          ),
        );
        expect(tester.getRect(mark(f, title)).overlaps(theirs), isFalse);
        await tester.tap(mark(f, title));
        await tester.pumpAndSettle();
        expect(f.ops.state.entries[f.ids[title]]!.watched, {kim: 1, dana: 1});
        expect(mark(f, title), findsNothing);
      });
    }

    testWidgets('a long press let go in place opens the menu; the row and its '
        'circle are two actions to a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      final (f, _) = mixed();
      await _pump(tester, f);
      const first = 'Kelp Street S1E1 “Low Tide”';
      expect(
        find.semantics.byLabel('Mark $first watched today'),
        isSemantics(isButton: true, hasTapAction: true),
      );
      handle.dispose();
      final before = f.order;
      final g = await tester.startGesture(tester.getCenter(_row(f, first)));
      await tester.pump(const Duration(milliseconds: 700));
      await g.up();
      await tester.pumpAndSettle();
      expect(find.text('Watched today'), findsOneWidget);
      expect(f.order, before);
    });
  });
}
