import 'dart:async';

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_episode_guide.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';
import 'package:tandemlog/media/ui/media_ui_common.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// One tap says or does what it is there for (invented titles).

class _Host extends StatefulWidget {
  const _Host(this.ops, this.page, {super.key});
  final MediaOps ops;
  final Widget Function(MediaState state, MediaWrite write) page;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final labels = <String>[];
  void refresh() => setState(() {});
  @override
  Widget build(BuildContext context) => widget.page(
    widget.ops.state,
    (label, plan) async => setState(() {
      labels.add(label);
      widget.ops.apply(plan);
    }),
  );
}

const _people = {kim: 'Kim', dana: 'Dana'};

Future<_HostState> _pump(
  WidgetTester tester,
  MediaOps ops,
  Widget Function(MediaState, MediaWrite) page, {
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey<_HostState>();
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: tandemlogTheme(uxBrightness),
        builder: uxBuilder,
        home: Scaffold(body: _Host(ops, key: key, page)),
      ),
    ),
  );
  settle
      ? await tester.pumpAndSettle()
      : await tester.pump(const Duration(milliseconds: 300));
  return key.currentState!;
}

/// A guide that answers when [gate] opens.
class _SlowGuide implements MediaEpisodeSource {
  final gate = Completer<void>();
  final reads = <String>[];
  @override
  bool get canLoad => true;
  @override
  Future<List<MediaGuideSeason>?> seasons(int show) async {
    reads.add('$show');
    await gate.future;
    return const [MediaGuideSeason(1, 3)];
  }

  @override
  Future<List<MediaGuideEpisode>?> episodes(int show, int season) async {
    reads.add('$show/$season');
    await gate.future;
    return [for (var i = 1; i <= 3; i++) MediaGuideEpisode(i, name: 'Part $i')];
  }
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });
  late MediaOps ops;
  setUp(() => ops = MediaOps());

  Widget media(MediaState state, MediaWrite write) => MediaPage(
    state: state,
    today: () => ops.today,
    person: kim,
    people: _people,
    userName: 'Kim',
    onApply: write,
  );
  Widget entry(
    String id,
    MediaState state,
    MediaWrite write, {
    MediaEpisodeSource? guide,
    Map<String, String> people = _people,
  }) => MediaEntryPage(
    state: state,
    entryId: id,
    person: kim,
    people: people,
    episodes: guide,
    onApply: write,
    onOpenList: (_, {runId}) {},
  );

  testWidgets('Add: the title typed comes first, and the rest are counted', (
    tester,
  ) async {
    for (final t in [
      'A Cup of Upland',
      'Buckle Up',
      'Close-Up',
      'Dressed Up',
      'Every Supper',
      'Fed Up Ferret',
      'Growing Up Moss',
      'Hiccup Harbor',
      'Sunup',
      'Upstream Kiln',
      'Up',
    ]) {
      ops.add(t, auto: {'released': '2009-05-29'});
    }
    await _pump(tester, ops, (s, w) => media(s, w));
    await tester.tap(find.byKey(const ValueKey('media-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('media-search')), 'up');
    await tester.pumpAndSettle();
    double y(String t) => tester.getTopLeft(find.text(t)).dy;
    expect(y('Up') < y('Upstream Kiln'), isTrue);
    expect(y('Upstream Kiln') < y('A Cup of Upland'), isTrue);
    expect(find.text('Hiccup Harbor'), findsNothing);
    await captureUx(tester, 'add-closest-first');
    await tester.tap(find.text('3 more in your media'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Sunup'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.textContaining('more in your media'), findsNothing);
    // Another search starts with eight again.
    await tester.enterText(find.byKey(const ValueKey('media-search')), 'u');
    await tester.pumpAndSettle();
    expect(find.text('3 more in your media'), findsOneWidget);
  });

  testWidgets('a film in the Together backlog is offered as watched together', (
    tester,
  ) async {
    final film = ops.add('Kelp Street', type: 'Movie');
    ops.apply(
      (s) => queueEntryChanges(
        s,
        kim,
        'Together',
        film,
        household: const [kim, dana],
      ),
    );
    await _pump(tester, ops, (s, w) => entry(film, s, w));
    await tester.tap(find.text('Watched'));
    await tester.pumpAndSettle();
    await captureUx(tester, 'film-together');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final e = ops.state.entries[film]!;
    expect(e.playthroughs.single.who, [kim, dana]);
    expect(ops.state.view(dana).backlog('Together'), isEmpty);
  });

  testWidgets('a film in no backlog is still offered as watched alone', (
    tester,
  ) async {
    final film = ops.add('Kelp Street', type: 'Movie');
    await _pump(tester, ops, (s, w) => entry(film, s, w));
    await tester.tap(find.text('Watched'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(ops.state.entries[film]!.playthroughs.single.who, [kim]);
  });

  testWidgets('Watched all of it waits for episodes that are still loading', (
    tester,
  ) async {
    final show = ops.add(
      'Kelp Street',
      type: 'Show',
      auto: {
        'ids': {'tmdb': 'tv:77'},
        'episodes': 3,
      },
    );
    final guide = _SlowGuide();
    final host = await _pump(
      tester,
      ops,
      (s, w) => entry(show, s, w, guide: guide, people: const {kim: 'Kim'}),
      settle: false,
    );
    await tester.tap(find.text('Watched all of it'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text("Couldn't load the episodes"), findsNothing);
    expect(host.labels, isEmpty);
    // Tapped again meanwhile: still once.
    await tester.tap(find.text('Watched all of it'));
    await tester.pump(const Duration(milliseconds: 300));
    guide.gate.complete();
    await tester.pumpAndSettle();
    expect(host.labels, ['Watched all of Kelp Street']);
    expect(ops.state.entries[show]!.watchedAllBy(kim), isTrue);
    expect(guide.reads, ['77', '77/1'], reason: 'each read once');
  });

  testWidgets('the menu of an add-on that is in a list with its game', (
    tester,
  ) async {
    final list = uid(0xd1);
    final game = ops.add('Saga 2');
    final addon = ops.add('The Glass Trials');
    ops.apply(
      (s) => [
        editEntryChange(s, addon, values: {'addonOf': game})!,
        editEntryChange(s, game, addons: {addon: 'included'})!,
        listChange(
          list,
          values: {'name': 'Saga', 'kind': 'Series', 'owners': <String>[]},
          members: [
            {'entry': game, 'in': true},
          ],
        ),
      ],
    );
    ops.apply(
      (s) => createRunChanges(
        s,
        id: uid(0xd2),
        list: list,
        person: kim,
        queue: 'Solo',
      ),
    );
    final host = await _pump(
      tester,
      ops,
      (s, w) => MediaListPage(
        state: s,
        listId: list,
        person: kim,
        people: _people,
        onApply: w,
        onOpenEntry: (id, {section}) {},
      ),
    );
    await tester.tap(find.text('The Glass Trials'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await captureUx(tester, 'addon-menu');
    expect(find.byKey(const ValueKey('media-member-exclude')), findsNothing);
    expect(find.byKey(const ValueKey('media-member-remove')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('media-member-addon')));
    await tester.pumpAndSettle();
    expect(host.labels, ['Leave off The Glass Trials']);
    expect(find.text('The Glass Trials'), findsNothing);
    // Left out of the run by itself, it has a row to come back from.
    ops.apply((s) => addonDecisionChanges(s, game, {addon: 'included'}));
    ops.apply(
      (_) => [
        runChange(
          uid(0xd2),
          members: [
            {'entry': addon, 'in': false},
          ],
        ),
      ],
    );
    host.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Left out of Solo run'), findsOneWidget);
    expect(find.text('The Glass Trials'), findsOneWidget);
    // The game itself keeps its own two.
    await tester.tap(find.text('Saga 2'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('media-member-exclude')), findsOneWidget);
    expect(find.byKey(const ValueKey('media-member-remove')), findsOneWidget);
    expect(find.byKey(const ValueKey('media-member-addon')), findsNothing);
  });
}
