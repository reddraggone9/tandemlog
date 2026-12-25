import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_episode_guide.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_rows.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// A viewing counts what was watched in it, and a shared one what both have
// (request 2026-12-24, design/media.md §3 "What a viewing counts"). Invented
// household (Kim, Dana) and titles.

const _start = '2026-11-01', _today = '2026-12-16';

List<String> _eps(int season, int from, int to) => [
  for (var n = from; n <= to; n++) 's${season}e$n',
];

Map<String, Object?> _seen(
  String person,
  Iterable<String> episodes, [
  String? day,
]) => {for (final x in episodes) mediaWatchKey(person, day, x): true};

/// Harbor Lights: three seasons of 4, watched since [_start] by [who].
class _Show {
  _Show({
    Map<String, Object?> before = const {},
    this.who = const [kim, dana],
    String? started = _start,
    this.episodes = 12,
  }) {
    show = ops.add(
      'Harbor Lights',
      type: 'Show',
      auto: {
        'episodes': episodes,
        'released': '2015-10-04',
        'ids': {'tmdb': 'tv:52'},
        if (before.isNotEmpty) 'watches': before,
      },
    );
    if (started != null) start(started);
  }
  final ops = MediaOps(today: _today);
  final List<String> who;
  final int episodes;
  late final String show;

  MediaState get s => ops.state;
  MediaEntry get e => s.entries[show]!;

  void start(String day, [List<String>? people]) => ops.apply(
    (s) => startChanges(
      s,
      show,
      person: (people ?? who).first,
      who: people ?? who,
      started: day,
    ),
  );

  void watch(List<String> episodes, String? day, [List<String>? people]) =>
      ops.apply(
        (s) => watchChanges(
          s,
          show,
          person: (people ?? who).first,
          who: people ?? who,
          episodes: episodes,
          day: day,
        ),
      );

  int count([String person = kim]) => s.watchedNow(e, person)!.watched;
  Set<String> ticks([String person = kim]) => s.shownEpisodes(e, person);
  String? next([String person = kim]) => mediaNextUp(
    ticks(person),
    [for (var n = 1; n <= e.watchTotal! ~/ 4; n++) MediaGuideSeason(n, 4)],
    _today,
    last: s.lastEpisode(e, person),
  );
  List<(String, int)> inProgress([String person = kim]) => [
    for (final g in s.view(person).inProgress)
      for (final r in g.rows)
        (
          g.company.name,
          s.watchedNow(r.entry, person, run: r.playthrough)!.watched,
        ),
  ];
}

class _Guide implements MediaEpisodeSource {
  @override
  bool get canLoad => true;
  @override
  Future<List<MediaGuideSeason>?> seasons(int show) async => const [
    MediaGuideSeason(1, 4),
    MediaGuideSeason(2, 4),
    MediaGuideSeason(3, 4),
  ];
  @override
  Future<List<MediaGuideEpisode>?> episodes(int show, int season) async => [
    for (final (i, name) in const [
      'The Tide Table',
      'Salt and Signal',
      'A Boat for Two',
      'Low Water',
    ].indexed)
      MediaGuideEpisode(i + 1, name: name),
  ];
}

Future<void> _pump(
  WidgetTester tester,
  _Show x,
  Widget Function(MediaApply) page,
) async {
  tester.view.physicalSize = Size(390, uxVariant.contains('200') ? 2400 : 1150);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        theme: tandemlogTheme(uxBrightness),
        debugShowCheckedModeBanner: false,
        builder: uxBuilder,
        home: StatefulBuilder(
          builder: (context, setState) =>
              page((label, plan) async => setState(() => x.ops.apply(plan))),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _page(WidgetTester tester, _Show x, [String person = kim]) =>
    _pump(
      tester,
      x,
      (apply) => MediaEntryPage(
        state: x.s,
        entryId: x.show,
        person: person,
        people: const {kim: 'Kim', dana: 'Dana'},
        onApply: apply,
        onOpenList: (_, {runId}) {},
        episodes: _Guide(),
      ),
    );

Future<void> _inProgress(WidgetTester tester, _Show x) async {
  await _pump(
    tester,
    x,
    (apply) => Scaffold(
      body: MediaPage(
        state: x.s,
        today: () => _today,
        person: kim,
        people: const {kim: 'Kim', dana: 'Dana'},
        userName: 'Kim',
        onApply: apply,
        episodes: _Guide(),
      ),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('media-filter')));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('media-kind-shows')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('media-kind-shows')));
  await tester.pumpAndSettle();
}

/// Kim saw two of three seasons years ago; with Dana from the start again,
/// season 1 so far.
_Show _together() => _Show(
  before: {
    ..._seen(kim, _eps(1, 1, 4), '2016-06-12'),
    ..._seen(kim, _eps(2, 1, 4), '2021-03-03'),
  },
)..watch(_eps(1, 1, 4), '2026-12-14');

void main() => registerMediaViewingCountTests();

/// Also run in the native window (integration_test/).
void registerMediaViewingCountTests() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  group('from the start again', () {
    test('with someone new: what both have seen in it', () {
      final x = _together();
      for (final p in [kim, dana]) {
        expect(x.inProgress(p), [('together', 4)]);
        expect(x.ticks(p), {..._eps(1, 1, 4)});
        expect(x.next(p), 'Season 2');
      }
      // Nothing recorded is lost.
      expect(x.e.watched[kim], 8);
      expect(x.s.rewatchOf(x.e, kim), isNull, reason: 'never seen whole');
      // Season 3 is new to both; the viewing ends with it.
      x.watch(_eps(2, 1, 4), '2026-12-15');
      x.watch(_eps(3, 1, 3), '2026-12-15');
      expect(x.count(), 11);
      x.watch(['s3e4'], _today);
      expect(x.e.playthroughs.single.state, 'finished');
      expect(x.e.playthroughs.single.finished, _today);
    });

    test('alone, as soon as the first episode is seen again', () {
      final x = _Show(
        who: [kim],
        before: _seen(kim, [..._eps(1, 1, 4), ..._eps(2, 1, 4)], '2016-06-12'),
      );
      expect((x.count(), x.next()), (8, 'Season 3'), reason: 'may go on');
      x.watch(['s1e1'], '2026-12-10');
      expect((x.count(), x.next()), (1, 'S1E2'));
      x.watch(_eps(1, 2, 4), '2026-12-11');
      expect((x.count(), x.next()), (4, 'Season 2'));
      // Season 2 left out: it lies behind now, and the end is the end.
      x.watch(['s3e1'], '2026-12-12');
      expect((x.count(), x.next()), (9, 'S3E2'));
      x.watch(_eps(3, 2, 4), '2026-12-13');
      expect(x.e.playthroughs.single.finished, '2026-12-13');
      x.watch(['s1e2'], _today);
      expect(x.e.playthroughs.single.finished, '2026-12-13');
    });

    test('an episode marked for a day before it is no part of it', () {
      final x = _Show(
        who: [kim],
        episodes: 8,
        before: _seen(kim, [..._eps(1, 1, 4), ..._eps(2, 1, 3)], '2016-06-12'),
      );
      x.watch([..._eps(1, 1, 4), ..._eps(2, 1, 3)], '2026-12-10');
      x.watch(['s2e4'], '2026-10-01');
      expect(x.e.playthroughs.single.state, 'inProgress');
      expect((x.count(), x.next()), (7, 'S2E4'));
    });

    test('a finish on the day it was started again is not of it', () {
      final x = _Show(who: [kim], started: '2026-12-01', episodes: 4);
      x.watch(_eps(1, 1, 3), '2026-12-02');
      x.watch(['s1e4'], '2026-12-05');
      expect(x.e.activeOf(kim), isNull);
      x.start('2026-12-05');
      expect(x.count(), 0);
      expect(x.s.rewatchOf(x.e, kim), isNotNull);
      x.watch(['s1e1'], '2026-12-05');
      expect(x.ticks(), {'s1e1'});
    });
  });

  group('going on keeps what was seen', () {
    final years = [..._eps(1, 1, 4), ..._eps(2, 1, 4)];
    test('alone: a new season after years', () {
      final x = _Show(who: [kim], before: _seen(kim, years, '2016-06-12'));
      x.watch(['s3e1'], '2026-12-10');
      expect((x.count(), x.next()), (9, 'S3E2'));
      // An old favourite in between.
      x.watch(['s1e2'], '2026-12-11');
      expect((x.count(), x.next()), (9, 'S3E2'));
    });

    test('after a finish, with the last one again first', () {
      final x = _Show(
        who: [kim],
        started: null,
        episodes: 8,
        before: _seen(kim, years, '2016-06-12'),
      );
      x.ops.apply(
        (s) => finishChanges(s, x.show, person: kim, date: '2016-06-12'),
      );
      x.ops.apply(
        (s) => [
          ?autoEntryChange(
            s,
            x.show,
            source: 'example',
            auto: {'episodes': 12},
          ),
        ],
      );
      x.start(_start);
      x.watch(['s2e4'], '2026-12-10');
      expect((x.count(), x.next()), (1, 'Season 3'), reason: 'again so far');
      x.watch(['s3e1'], '2026-12-11');
      expect(x.s.rewatchOf(x.e, kim), isNull);
      expect(x.count(), 9);
    });

    test('with an old favourite on the first evening', () {
      final x = _Show(who: [kim], before: _seen(kim, years, '2016-06-12'));
      x.watch(['s1e2'], '2026-12-10');
      x.watch(['s3e1'], '2026-12-11');
      expect((x.count(), x.next()), (9, 'S3E2'));
    });

    test('together, when nothing is recorded for the other from before', () {
      final x = _Show(before: _seen(kim, years));
      expect(x.count(), 0);
      x.watch(['s3e1'], '2026-12-10');
      for (final p in [kim, dana]) {
        expect((x.count(p), x.next(p)), (9, 'S3E2'));
      }
      x.watch(_eps(3, 2, 4), '2026-12-11');
      expect(x.e.playthroughs.single.state, 'finished');
    });

    test('and stays so with more old ones, before and after its end', () {
      final x = _Show(who: [kim], before: _seen(kim, years, '2016-06-12'));
      x.watch(['s1e2'], '2026-12-10');
      x.watch(['s3e1'], '2026-12-11');
      x.watch(['s2e2'], '2026-12-12');
      expect(x.count(), 9);
      x.watch(_eps(3, 2, 4), '2026-12-13');
      expect(x.e.playthroughs.single.finished, '2026-12-13');
      x.watch(['s1e2'], _today);
      expect(x.e.playthroughs.single.finished, '2026-12-13');
    });

    test('together, when only some of it is recorded for the other', () {
      final x = _Show(
        before: {..._seen(kim, years), ..._seen(dana, _eps(1, 1, 2))},
      );
      x.watch(['s3e1'], '2026-12-10');
      expect((x.count(), x.count(dana)), (9, 9));
      // Remembering more of what she saw changes nothing.
      x.watch(['s1e3'], null, [dana]);
      expect((x.count(), x.next()), (9, 'S3E2'));
    });

    test('one that was missing, filled in first', () {
      final gap = [...years]..remove('s1e3');
      final x = _Show(who: [kim], before: _seen(kim, gap, '2016-06-12'));
      expect((x.count(), x.next()), (7, 'S1E3'));
      x.watch(['s1e3'], '2026-12-10');
      expect((x.count(), x.next()), (8, 'Season 3'));
    });

    test('the last gap is its end, whatever is watched again after', () {
      final gap = [...years, ..._eps(3, 1, 4)]..remove('s2e4');
      final x = _Show(who: [kim], before: _seen(kim, gap, '2016-06-12'));
      x.watch(['s2e4'], '2026-12-10');
      expect(x.e.playthroughs.single.finished, '2026-12-10');
      x.watch(['s1e2'], '2026-12-12');
      expect(x.e.playthroughs.single.finished, '2026-12-10');
    });

    test('of unknown days, watched in it as far as anyone knows', () {
      final x = _Show(before: _seen(dana, _eps(1, 2, 4)));
      x.watch(_eps(1, 1, 4), '2026-11-02', [kim]);
      x.watch(['s1e1'], '2026-11-02', [dana]);
      expect((x.count(), x.count(dana)), (4, 4));
    });
  });

  group('showing it to someone', () {
    final all = [..._eps(1, 1, 4), ..._eps(2, 1, 4), ..._eps(3, 1, 4)];
    test('one episode of a show seen whole is one, and no finish', () {
      final x = _Show(before: _seen(kim, all, '2016-06-12'));
      x.watch(['s3e4'], '2026-12-10');
      for (final p in [kim, dana]) {
        expect(x.count(p), 1);
      }
      expect(x.e.playthroughs.single.state, 'inProgress');
    });

    test('from where the other one was', () {
      final x = _Show(
        before: {
          ..._seen(kim, all, '2016-06-12'),
          ..._seen(dana, _eps(1, 1, 4), '2020-01-01'),
        },
      );
      x.watch(['s2e1'], '2026-12-10');
      expect((x.count(), x.count(dana), x.next()), (5, 5, 'S2E2'));
      x.watch([..._eps(2, 2, 4), ..._eps(3, 1, 4)], '2026-12-11');
      expect(x.e.playthroughs.single.state, 'finished');
    });

    test('a new season in the middle of a rewatch is no end of it', () {
      final x = _Show(
        who: [kim],
        started: null,
        episodes: 8,
        before: _seen(kim, [..._eps(1, 1, 4), ..._eps(2, 1, 4)], '2016-06-12'),
      );
      x.ops.apply(
        (s) => finishChanges(s, x.show, person: kim, date: '2016-06-12'),
      );
      x.start(_start);
      x.watch(_eps(1, 1, 2), '2026-12-10');
      x.ops.apply(
        (s) => [
          ?autoEntryChange(
            s,
            x.show,
            source: 'example',
            auto: {'episodes': 12},
          ),
        ],
      );
      x.watch(_eps(3, 1, 4), '2026-12-11');
      expect(x.count(), 6);
      x.watch(['s1e3'], '2026-12-12');
      expect((x.count(), x.next()), (7, 'S1E4'));
      expect(x.e.activeOf(kim)?.started, _start);
    });
  });

  group('of two, one with more behind them', () {
    final years = [..._eps(1, 1, 4), ..._eps(2, 1, 4)];
    test('the other catches up alone, then they go on together', () {
      final x = _Show(before: _seen(kim, years, '2016-06-12'))
        ..watch(['s1e1'], '2026-12-01', [dana]);
      expect((x.count(), x.next()), (1, 'S1E2'));
      x.watch([..._eps(1, 2, 4), ..._eps(2, 1, 4)], '2026-12-02', [dana]);
      for (final p in [kim, dana]) {
        expect((x.count(p), x.next(p)), (8, 'Season 3'));
      }
      x.watch(_eps(3, 1, 4), '2026-12-03');
      expect(x.e.playthroughs.single.finished, '2026-12-03');
    });

    test('one saw it whole, and season 1 again is recorded for them only', () {
      final x = _Show(
        before: _seen(kim, [...years, ..._eps(3, 1, 4)], '2016-06-12'),
      )..watch(_eps(1, 1, 4), '2026-12-01', [kim]);
      expect((x.count(), x.next()), (4, 'Season 2'));
      x.watch(['s2e1'], '2026-12-02');
      for (final p in [kim, dana]) {
        expect((x.count(p), x.next(p)), (5, 'S2E2'));
      }
      x.watch([..._eps(2, 2, 4), ..._eps(3, 1, 4)], '2026-12-03');
      expect(x.e.playthroughs.single.finished, '2026-12-03');
    });

    test('an old favourite after the new one, the same evening', () {
      final x = _Show(before: _seen(kim, years, '2016-06-12'))
        ..watch(['s3e1'], '2026-12-01')
        ..watch(['s1e2'], '2026-12-01');
      expect((x.count(), x.count(dana)), (9, 9));
      expect(x.next(), 'S3E2');
    });

    test('dropped and begun again the same day', () {
      final x = _Show(before: _seen(kim, years, '2016-06-12'))
        ..watch(_eps(3, 1, 2), '2026-12-01');
      x.ops.apply(
        (s) => dropChanges(
          s,
          x.show,
          person: kim,
          date: _today,
          household: [kim, dana],
        ),
      );
      x.start(_today);
      for (final p in [kim, dana]) {
        expect((x.count(p), x.next(p)), (10, 'S3E3'));
      }
    });
  });

  group('of two', () {
    test('one ahead: the row says where they are together', () {
      final x = _Show()
        ..watch(_eps(1, 1, 2), '2026-12-10')
        ..watch([..._eps(1, 3, 4), 's2e1'], '2026-12-11', [dana]);
      for (final p in [kim, dana]) {
        expect(x.inProgress(p), [('together', 2)]);
        expect(x.next(p), 'S1E3');
      }
      expect(x.s.ownEpisodes(x.e, dana), hasLength(5));
    });

    test('a watch missing for one of them: next goes on from the last', () {
      final x = _Show()
        ..watch(['s1e1'], '2026-12-10')
        ..watch(['s1e2'], '2026-12-11', [kim])
        ..watch(_eps(1, 3, 4), '2026-12-12');
      expect((x.count(), x.next(), x.next(dana)), (4, 'Season 2', 'Season 2'));
      expect(x.s.ownEpisodes(x.e, dana), hasLength(3));
      // She says she hasn't seen it: then it waits, and so does the end.
      x.ops.apply(
        (s) => missedChanges(s, x.show, person: dana, episode: 's1e2'),
      );
      expect((x.count(), x.count(dana), x.next()), (3, 3, 'Season 2'));
      x.watch([..._eps(2, 1, 4), ..._eps(3, 1, 4)], '2026-12-13');
      expect(x.e.playthroughs.single.state, 'inProgress');
      expect(x.next(), 'S1E2');
      x.watch(['s1e2'], _today, [dana]);
      expect(x.e.playthroughs.single.finished, _today);
    });

    test('what follows is not out yet: the one that is missing', () {
      final x = _Show()
        ..watch([..._eps(1, 1, 2), 's1e4', ..._eps(2, 1, 4)], '2026-12-10');
      expect(
        mediaNextUp(
          x.ticks(),
          const [
            MediaGuideSeason(1, 4),
            MediaGuideSeason(2, 4),
            MediaGuideSeason(3, 4, released: '2027-02-01'),
          ],
          _today,
          last: x.s.lastEpisode(x.e, kim),
        ),
        'S1E3',
      );
    });

    test('one watching the other: they go on together', () {
      final x = _Show(started: null);
      x.ops.apply(
        (s) => startChanges(
          s,
          x.show,
          person: kim,
          who: [kim],
          watchers: [dana],
          started: _start,
        ),
      );
      x.watch(['s1e1'], '2026-12-10', [kim, dana]);
      expect((x.count(), x.next()), (1, 'S1E2'));
    });

    test('nothing recorded for one since it began: the other says it', () {
      final x = _Show()..watch(_eps(1, 1, 4), '2026-12-10', [kim]);
      expect(x.count(), 4);
      expect(x.count(dana), 0);
      expect(x.e.playthroughs.single.state, 'inProgress');
    });

    test('beside one alone: each row its own', () {
      final x = _together();
      x.start('2026-12-15', [kim]);
      x.watch(['s1e1'], _today, [kim]);
      expect(x.inProgress(), [('solo', 1), ('together', 4)]);
    });

    test('dropped, everything ever seen counts again', () {
      final x = _together();
      x.ops.apply(
        (s) => dropChanges(
          s,
          x.show,
          person: kim,
          date: _today,
          household: [kim, dana],
        ),
      );
      expect((x.count(), x.next()), (8, 'Season 3'));
    });
  });

  testWidgets('the page: where they are, no ticks for what was seen another '
      'time, and that it was', (tester) async {
    final x = _together();
    await _page(tester, x);
    expect(find.text('4 of 12'), findsOneWidget);
    expect(find.text('8 of 12'), findsNothing);
    expect(find.text('8 of 12 episodes'), findsNothing);
    expect(find.text('Watched S2E1'), findsOneWidget);
    expect(
      find.textContaining('4 episodes · seen\u00a02021', findRichText: true),
      findsOneWidget,
    );
    // Season 2 is open: circles, no ticks but season 1's.
    expect(find.byIcon(Icons.radio_button_unchecked), findsNWidgets(4));
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    await captureUx(tester, 'viewing-page');
    // An episode's menu says when it was.
    await tester.tap(find.textContaining('E2 Salt', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('Not watched on Mar 3, 2021'), findsOneWidget);
    await captureUx(tester, 'viewing-menu');
    await tester.tap(find.byKey(const ValueKey('media-episode-up-to')));
    await tester.pumpAndSettle();
    expect(find.text('Day not known'), findsNothing);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((x.count(), x.count(dana)), (6, 6));
    expect(find.text('Watched S2E3'), findsOneWidget);
    // Not watched takes back this time only.
    await tester.tap(find.textContaining('E2 Salt', findRichText: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-episode-not')));
    await tester.pumpAndSettle();
    expect(x.e.hasWatched(kim, 's2e2'), isTrue);
    expect(x.e.hasWatched(kim, 's2e2', since: _start), isFalse);
    expect(x.count(), 5);
  });

  testWidgets('the page of the one ahead: hers beside it, ✓ and the circle', (
    tester,
  ) async {
    final x = _Show()
      ..watch(_eps(1, 1, 4), '2026-12-10')
      ..watch([..._eps(2, 1, 2), ..._eps(3, 1, 4)], '2026-12-11', [dana]);
    await _page(tester, x, dana);
    expect(find.text('4 of 12'), findsOneWidget);
    expect(find.text('10 of 12'), findsOneWidget);
    expect(find.text('Watched S2E1'), findsOneWidget);
    // Season 1's ✓ and those of the two she saw alone, still to be marked.
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNWidgets(2));
    expect(find.text('Together'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked), findsNWidgets(4));
    expect(
      find.textContaining(
        '4 episodes · you\u00a04\u00a0of\u00a04',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        '4 episodes · you\u00a02\u00a0of\u00a04',
        findRichText: true,
      ),
      findsOneWidget,
    );
    await captureUx(tester, 'viewing-page-ahead');
    await _page(tester, x);
    expect(find.text('4 of 12'), findsOneWidget);
    expect(find.text('10 of 12'), findsOneWidget);
  });

  testWidgets('solo: someone who is not in it keeps their line', (
    tester,
  ) async {
    final x = _Show(
      who: [kim],
      before: _seen(dana, _eps(1, 1, 4), '2020-01-01'),
    )..watch(_eps(1, 1, 4), '2026-12-10');
    await _page(tester, x);
    expect(find.text('4 of 12'), findsNWidgets(2));
    expect(find.text('Progress'), findsOneWidget);
    expect(find.text('Dana'), findsOneWidget);
  });

  testWidgets('part of a season seen years ago: how many and when', (
    tester,
  ) async {
    final x = _Show(
      before: {
        ..._seen(kim, ['s1e1', 's2e1'], '2016-06-12'),
        ..._seen(kim, ['s2e3'], '2021-03-03'),
        ..._seen(kim, ['s3e2']),
      },
    )..watch(['s1e1'], '2026-12-10');
    await _page(tester, x);
    for (final line in [
      '2\u00a0seen\u00a02016–2021',
      '1\u00a0seen\u00a0before',
    ]) {
      expect(
        find.textContaining('4 episodes · $line', findRichText: true),
        findsOneWidget,
      );
    }
    await tester.tap(find.textContaining('Season 3', findRichText: true));
    await tester.pumpAndSettle();
    await captureUx(tester, 'viewing-page-part');
    await tester.tap(find.textContaining('E2 Salt', findRichText: true).last);
    await tester.pumpAndSettle();
    expect(find.text('Never watched'), findsOneWidget);
  });

  testWidgets('a rewatch: this one, and all of it apart', (tester) async {
    final x = _Show(
      who: [kim],
      before: _seen(kim, [
        ..._eps(1, 1, 4),
        ..._eps(2, 1, 4),
        ..._eps(3, 1, 4),
      ], '2016-06-12'),
    )..watch(_eps(1, 1, 2), '2026-12-10');
    await _page(tester, x);
    await captureUx(tester, 'viewing-page-rewatch');
    expect(find.text('This rewatch'), findsOneWidget);
    expect(find.text('2 of 12 episodes'), findsOneWidget);
    expect(find.text('Ever seen'), findsNothing, reason: 'all of it');
    expect(find.text('Progress'), findsNothing);
    expect(
      find.textContaining('4 episodes · seen\u00a02016', findRichText: true),
      findsNWidgets(2),
    );
  });

  testWidgets('a list says the same on its row and under it', (tester) async {
    for (final shared in [false, true]) {
      final x = _together();
      final list = newMediaId();
      x.ops.apply(
        (s) => [
          listChange(
            list,
            values: {
              'name': 'Evenings',
              'kind': 'Other',
              if (shared) 'owners': [kim, dana],
            },
          ),
          listChange(
            list,
            members: [
              {'entry': x.show, 'in': true},
            ],
          ),
        ],
      );
      await _pump(
        tester,
        x,
        (apply) => MediaListPage(
          state: x.s,
          listId: list,
          person: kim,
          people: const {kim: 'Kim', dana: 'Dana'},
          onApply: apply,
          onOpenEntry: (_, {section}) {},
          episodes: _Guide(),
        ),
      );
      expect(
        find.text(shared ? '4/12' : '4 of 12'),
        shared ? findsNWidgets(2) : findsOneWidget,
      );
      await tester.tap(find.byIcon(Icons.expand_more).first);
      await tester.pumpAndSettle();
      if (!shared) {
        expect(
          find.textContaining(
            '4 episodes · seen\u00a02021',
            findRichText: true,
          ),
          findsOneWidget,
        );
      }
      await captureUx(tester, 'viewing-list${shared ? '-shared' : ''}');
    }
  });

  testWidgets('up to here today, just begun: its start for both', (
    tester,
  ) async {
    final x = _Show(
      before: _seen(kim, [..._eps(1, 1, 4), ..._eps(2, 1, 4)], '2016-06-12'),
    );
    await _page(tester, x);
    await tester.tap(find.textContaining('E3 A Boat', findRichText: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-episode-up-to')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((x.count(), x.count(dana)), (3, 3));
    expect(find.text('Watched S1E4'), findsOneWidget);
  });

  testWidgets('Not watched on the first episode, of a new show and an old '
      'one', (tester) async {
    for (final old in [false, true]) {
      final x = _Show(
        before: old ? _seen(dana, _eps(1, 1, 4), '2016-06-12') : const {},
      )..watch(_eps(1, 1, 3), '2026-12-10');
      await _page(tester, x, dana);
      await tester.tap(find.textContaining('E1 The Tide', findRichText: true));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-episode-not')));
      await tester.pumpAndSettle();
      expect((x.count(), x.count(dana)), (2, 2));
      expect(x.e.hasWatched(dana, 's1e1'), old);
      expect(find.byIcon(Icons.check_circle), findsNWidgets(2));
      x.watch([..._eps(1, 4, 4), ..._eps(2, 1, 4), ..._eps(3, 1, 4)], _today);
      expect(x.e.playthroughs.single.state, 'inProgress');
      await _page(tester, x, dana);
      await tester.tap(find.text('Watched S1E1'));
      await tester.pumpAndSettle();
      expect(x.e.playthroughs.single.state, 'finished');
    }
  });

  testWidgets('Not watched in a rewatch begun the day after: the watch of the '
      'day before stays', (tester) async {
    final x = _Show(who: [kim], started: '2026-12-01')
      ..watch([..._eps(1, 1, 4), ..._eps(2, 1, 4)], '2026-12-04')
      ..watch(_eps(3, 1, 4), '2026-12-05')
      ..start('2026-12-06')
      ..watch(_eps(1, 1, 4), '2026-12-06')
      ..watch([..._eps(2, 1, 4), ..._eps(3, 1, 3)], '2026-12-07');
    await _page(tester, x);
    await tester.tap(find.textContaining('E3 A Boat', findRichText: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-episode-not')));
    await tester.pumpAndSettle();
    expect(x.count(), 10);
    expect(x.e.watchedAllBy(kim), isTrue);
    expect(
      [
        for (final w in x.e.watches)
          if (w.episode == 's3e3') w.day,
      ],
      ['2026-12-05'],
    );
    expect(x.e.playthroughs.first.finished, '2026-12-05');
  });

  testWidgets('Not watched on an old favourite: as before it', (tester) async {
    final x = _Show(
      who: [kim],
      before: _seen(kim, [..._eps(1, 1, 4), ..._eps(2, 1, 4)], '2016-06-12'),
    )..watch(_eps(3, 1, 4), '2026-12-10');
    expect(x.e.playthroughs.single.state, 'finished');
    x.watch(['s1e2'], _today);
    x.ops.apply(
      (s) => unwatchChanges(
        s,
        x.show,
        people: [kim],
        episodes: ['s1e2'],
        since: _today,
      ),
    );
    expect(x.e.playthroughs.single.finished, '2026-12-10');
  });

  testWidgets('Not watched on one only the other has recorded', (tester) async {
    final x = _Show()
      ..watch(['s1e1'], '2026-12-10')
      ..watch(['s1e2'], '2026-12-11', [kim])
      ..watch(['s1e3'], '2026-12-12');
    await _page(tester, x, dana);
    expect(find.byIcon(Icons.check_circle), findsNWidgets(3));
    await tester.tap(find.textContaining('E2 Salt', findRichText: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-episode-not')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle), findsNWidgets(2));
    expect(x.e.watched, {kim: 3, dana: 2});
    // And watched after all.
    await tester.tap(find.byIcon(Icons.radio_button_unchecked).first);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle), findsNWidgets(3));
  });

  testWidgets('Just me can be chosen', (tester) async {
    final x = _Show()..watch(['s1e1'], '2026-12-10');
    await _page(tester, x);
    await tester.tap(find.textContaining('E2 Salt', findRichText: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-episode-day')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Just me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(x.e.watched, {kim: 2, dana: 1});
  });

  testWidgets('a mark for one watching along counts for them', (tester) async {
    final x = _Show(started: null);
    x.ops.apply(
      (s) => startChanges(
        s,
        x.show,
        person: kim,
        who: [kim],
        watchers: [dana],
        started: _start,
      ),
    );
    await _page(tester, x);
    for (final n in [1, 2]) {
      await tester.tap(find.text('Watched S1E$n'));
      await tester.pumpAndSettle();
      expect((x.count(), x.count(dana)), (n, n));
    }
  });

  testWidgets('a list of one alone: its circles are theirs, and close', (
    tester,
  ) async {
    final x = _Show()..watch(_eps(1, 1, 2), '2026-12-10');
    final list = newMediaId(), run = newMediaId();
    final other = x.ops.add('Reed Street');
    x.ops.apply(
      (s) => [
        listChange(list, values: {'name': 'Mine', 'kind': 'Other'}),
        listChange(
          list,
          members: [
            for (final id in [x.show, other]) {'entry': id, 'in': true},
          ],
        ),
        runChange(
          run,
          values: {
            'list': list,
            'person': kim,
            'queue': 'Solo',
            'scope': 'all',
          },
        ),
      ],
    );
    await _pump(
      tester,
      x,
      (apply) => MediaListPage(
        state: x.s,
        listId: list,
        person: kim,
        people: const {kim: 'Kim', dana: 'Dana'},
        onApply: apply,
        onOpenEntry: (_, {section}) {},
        episodes: _Guide(),
      ),
    );
    await tester.tap(find.byKey(ValueKey('media-show-fold-${x.show}')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Season 1', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('2 of 12'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked), findsNWidgets(2));
    await tester.tap(find.byIcon(Icons.radio_button_unchecked).first);
    await tester.pumpAndSettle();
    expect(find.text('3 of 12'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked), findsOneWidget);
    expect(x.e.watched, {kim: 3, dana: 2});
  });

  testWidgets('again alone: its row and its page', (tester) async {
    final x = _Show(
      who: [kim],
      before: {
        ..._seen(kim, _eps(1, 1, 4), '2016-06-12'),
        ..._seen(kim, _eps(2, 1, 4), '2021-03-03'),
      },
    )..watch(_eps(1, 1, 4), '2026-12-14');
    await _page(tester, x);
    expect(find.text('4 of 12'), findsOneWidget);
    expect(find.text('Watched S2E1'), findsOneWidget);
    await captureUx(tester, 'viewing-page-alone');
    await _inProgress(tester, x);
    expect(find.textContaining('4 of 12', findRichText: true), findsOneWidget);
    await captureUx(tester, 'viewing-in-progress-alone');
  });

  testWidgets('In progress says the same', (tester) async {
    final x = _together();
    await _inProgress(tester, x);
    expect(find.textContaining('4 of 12', findRichText: true), findsOneWidget);
    await captureUx(tester, 'viewing-in-progress');
  });
}
