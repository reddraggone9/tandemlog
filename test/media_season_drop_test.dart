import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_episode_guide.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// Drop on a season's page ends the viewing In progress shows, its show's
// (design/media.md §3 "Watching without a run"). Invented household (Kim,
// Dana) and titles.

const _today = '2026-12-16';

/// Where the show waits: a list of its seasons in the backlog, a row of its
/// own, or nowhere yet.
enum _Place { list, row, none }

/// Kelp Street: three seasons of 4, each an entry.
class _Show {
  _Show({
    Map<String, Object?> watches = const {},
    _Place place = _Place.none,
    bool together = false,
    String? since,
  }) : ops = MediaOps(today: _today) {
    final queue = together ? 'Together' : 'Solo';
    show = ops.add(
      'Kelp Street',
      type: 'Show',
      auto: {
        'episodes': 12,
        'ids': {'tmdb': 'tv:41'},
        if (watches.isNotEmpty) 'watches': watches,
      },
    );
    season = [
      for (var n = 1; n <= 3; n++)
        ops.add(
          'Kelp Street: Season $n',
          type: 'Season',
          auto: {
            'episodes': 4,
            'ids': {'tmdb': 'tv/41/season/$n'},
          },
        ),
    ];
    if (place == _Place.row) {
      ops.apply(
        (s) => queueEntryChanges(s, kim, queue, show, household: [kim, dana]),
      );
    }
    if (place != _Place.list) return;
    final list = newMediaId(), run = newMediaId();
    ops.apply(
      (s) => [
        listChange(list, values: {'name': 'Kelp Street', 'kind': 'Other'}),
        listChange(
          list,
          members: [
            for (final id in season) {'entry': id, 'in': true},
          ],
        ),
      ],
    );
    ops.apply(
      (s) => [
        runChange(
          run,
          values: {
            'list': list,
            if (together) 'people': [kim, dana] else 'person': kim,
            'queue': queue,
            'scope': 'all',
            'since': ?since,
          },
        ),
        queueAddChange(s, kim, queue, run, kind: 'run', household: [kim, dana]),
      ],
    );
  }
  final MediaOps ops;
  late final String show;
  late final List<String> season;

  MediaState get s => ops.state;
  MediaEntry get e => s.entries[show]!;
  MediaEntry part(int n) => s.entries[season[n - 1]]!;

  List<String> inProgress([String person = kim]) => [
    for (final g in s.view(person).inProgress)
      for (final r in g.rows) '${g.company.name} ${r.entry.title}',
  ];

  List<String> backlog([String person = kim]) => [
    for (final q in mediaQueues)
      for (final r in s.view(person).backlog(q))
        '$q ${r.run?.list.name ?? r.entry!.title}',
  ];

  List<(String, String?, int)> plays() => [
    for (final e in [e, for (var n = 1; n <= 3; n++) part(n)])
      for (final p in e.playthroughs) (p.state, p.finished, p.everyone.length),
  ];

  void drop(String entry) => ops.apply(
    (s) => dropChanges(
      s,
      entry,
      person: kim,
      date: _today,
      household: [kim, dana],
    ),
  );
}

Map<String, Object?> _whole(String person, String day) => {
  for (var s = 1; s <= 3; s++)
    for (var n = 1; n <= 4; n++) mediaWatchKey(person, day, 's${s}e$n'): true,
};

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
    for (var n = 1; n <= 4; n++) MediaGuideEpisode(n),
  ];
}

/// The page of season [n]; gives what its notices said.
Future<List<String>> _open(WidgetTester tester, _Show x, int n) async {
  tester.view.physicalSize = const Size(390, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final notices = <String>[];
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        theme: tandemlogTheme(uxBrightness),
        debugShowCheckedModeBanner: false,
        builder: uxBuilder,
        home: StatefulBuilder(
          builder: (context, setState) => MediaEntryPage(
            state: x.s,
            entryId: x.season[n - 1],
            person: kim,
            people: const {kim: 'Kim', dana: 'Dana'},
            onApply: (label, plan) async => setState(() => x.ops.apply(plan)),
            onOpenList: (_, {runId}) {},
            offerUndo: notices.add,
            episodes: _Guide(),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return notices;
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  for (final place in _Place.values) {
    testWidgets('Drop where the first episode was marked takes the show out of '
        'In progress, once in the backlog: ${place.name}', (tester) async {
      final x = _Show(place: place);
      final notices = await _open(tester, x, 1);
      await _tap(tester, 'Watched S1E1');
      expect(x.inProgress(), ['solo Kelp Street']);
      await captureUx(tester, 'season-drop-marked-${place.name}');
      await _tap(tester, 'Drop show');
      expect(x.inProgress(), isEmpty);
      expect(x.backlog(), ['Solo Kelp Street']);
      expect(x.plays(), [('dropped', _today, 1)]);
      expect(notices, ['Watched Kelp Street S1E1', 'Dropped Kelp Street']);
      // Nothing is left here to drop.
      expect(find.byKey(const ValueKey('media-entry-drop')), findsNothing);
      expect(find.text('Watching now'), findsNothing);
      await captureUx(tester, 'season-drop-dropped-${place.name}');
    });
  }

  testWidgets('a rewatch dropped there leaves the earlier finish its day', (
    tester,
  ) async {
    final x = _Show(
      watches: _whole(kim, '2015-03-01'),
      place: _Place.list,
      since: _today,
    );
    x.ops.apply(
      (s) => finishChanges(s, x.show, person: kim, date: '2015-03-01'),
    );
    await _open(tester, x, 1);
    await _tap(tester, 'Watched S1E1');
    expect(x.inProgress(), ['solo Kelp Street']);
    await _tap(tester, 'Drop show');
    expect(x.inProgress(), isEmpty);
    expect(x.backlog(), ['Solo Kelp Street']);
    expect(x.plays(), [('finished', '2015-03-01', 1), ('dropped', _today, 1)]);
  });

  testWidgets(
    'dropped, its page goes on where the list that waits for it does',
    (tester) async {
      final x = _Show(
        watches: _whole(kim, '2015-03-01'),
        place: _Place.list,
        since: '2026-12-10',
      );
      x.ops.apply(
        (s) => watchChanges(
          s,
          x.show,
          person: kim,
          episodes: ['s1e1'],
          day: '2026-12-15',
        ),
      );
      x.ops.apply(
        (s) => dropChanges(s, x.show, person: kim, date: '2026-12-15'),
      );
      expect(x.inProgress(), isEmpty);
      expect(x.s.runShow(x.s.runs.single)!.watched, 1);
      for (final id in [x.show, x.season.first]) {
        expect(x.s.shownEpisodes(x.s.entries[id]!, kim), {'s1e1'});
        expect(x.s.watchedNow(x.s.entries[id]!, kim)!.watched, 1);
      }
      await _open(tester, x, 1);
      expect(find.byKey(const ValueKey('media-entry-drop')), findsNothing);
      expect(find.text('Watching now'), findsNothing);
      await captureUx(tester, 'season-drop-after');
      await _tap(tester, 'Watched S1E2');
      expect(x.inProgress(), ['solo Kelp Street']);
      expect(find.text('Drop show'), findsOneWidget);
    },
  );

  testWidgets('started with someone: she goes on with it, and finishes it', (
    tester,
  ) async {
    final x = _Show(place: _Place.row, together: true);
    x.ops.apply(
      (s) => startChanges(
        s,
        x.show,
        person: kim,
        who: [kim, dana],
        started: '2026-11-01',
      ),
    );
    void watch(List<String> episodes, List<String> who, String day) =>
        x.ops.apply(
          (s) => watchChanges(
            s,
            x.show,
            person: who.first,
            who: who,
            episodes: episodes,
            day: day,
          ),
        );
    watch(['s1e1', 's1e2'], [kim, dana], '2026-12-01');
    final notices = await _open(tester, x, 1);
    // A mark here counts for both, as on the show's page; Drop for Kim alone.
    await _tap(tester, 'Watched S1E3');
    await _tap(tester, 'Drop show');
    expect(notices, [
      'Watched Kelp Street S1E3 with Dana',
      'Dropped Kelp Street',
    ]);
    expect(x.inProgress(), isEmpty);
    expect(x.s.view(kim).dropped, hasLength(1));
    expect(x.s.view(dana).dropped, isEmpty);
    expect(x.inProgress(dana), ['solo Kelp Street']);
    // The shared row waits for her; Kim's place is one of their own.
    expect(x.backlog(), ['Solo Kelp Street']);
    expect(x.backlog(dana), isEmpty);
    watch(
      [
        for (var s = 1; s <= 3; s++)
          for (var n = 1; n <= 4; n++) 's${s}e$n',
      ],
      [dana],
      _today,
    );
    expect(x.s.view(dana).finished.single.playthrough.finished, _today);
    expect(x.s.view(kim).finished, isEmpty);
    expect(x.backlog(), ['Solo Kelp Street', 'Together Kelp Street']);
  });

  test('shared where the Together backlog still shows it: no second row', () {
    // A list there, and a viewing the two of them started.
    final listed = _Show(place: _Place.list, together: true);
    listed.ops.apply(
      (s) => startChanges(
        s,
        listed.show,
        person: kim,
        who: [kim, dana],
        started: '2026-11-01',
      ),
    );
    // A row there, and one that new episodes brought back.
    final back = _Show(place: _Place.row, together: true);
    void watch(_Show x, List<String> episodes, String day) => x.ops.apply(
      (s) => watchChanges(
        s,
        x.show,
        person: kim,
        who: [kim, dana],
        episodes: episodes,
        day: day,
      ),
    );
    watch(listed, ['s1e1'], '2026-12-10');
    watch(back, [
      for (var s = 1; s <= 3; s++)
        for (var n = 1; n <= 4; n++)
          if (s < 3 || n < 4) 's${s}e$n',
    ], '2026-06-01');
    watch(back, ['s3e4'], '2026-06-02');
    back.ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          back.show,
          source: 'example',
          auto: {'episodes': 16},
        ),
      ],
    );
    back.ops.apply(
      (s) => watchChanges(
        s,
        back.season.first,
        person: kim,
        episodes: ['s4e1'],
        day: '2026-12-10',
        who: [kim, dana],
      ),
    );
    for (final x in [listed, back]) {
      x.ops.apply(
        (s) => dropChanges(
          s,
          x.season.first,
          person: kim,
          date: _today,
          household: [kim, dana],
        ),
      );
      expect(x.inProgress(), isEmpty);
      expect(x.backlog(), ['Together Kelp Street']);
      expect(x.s.view(dana).dropped, isEmpty);
    }
    expect(back.s.view(kim).finished.single.playthrough.finished, '2026-06-02');
  });

  test('started with someone who has seen it all: she finished it, and the '
      'shared row is the place', () {
    final x = _Show(place: _Place.row, together: true);
    x.ops.apply(
      (s) => startChanges(
        s,
        x.show,
        person: kim,
        who: [kim, dana],
        started: '2026-11-01',
      ),
    );
    x.ops.apply(
      (s) => watchChanges(
        s,
        x.show,
        person: kim,
        who: [kim, dana],
        episodes: ['s1e1'],
        day: '2026-12-01',
      ),
    );
    x.ops.apply(
      (s) => [
        editEntryChange(
          s,
          x.show,
          manual: {'watches': _whole(dana, '2026-12-10')},
        )!,
      ],
    );
    x.drop(x.season.first);
    expect(x.s.view(kim).dropped, hasLength(1));
    expect(x.s.view(dana).finished, hasLength(1));
    expect(x.backlog(), ['Together Kelp Street']);
  });

  testWidgets('two lists count it again: dropped, the page stays with the one '
      'they were on', (tester) async {
    final x = _Show(
      watches: {..._whole(kim, '2015-03-01'), ..._whole(dana, '2016-03-01')},
      place: _Place.list,
      together: true,
      since: '2026-12-10',
    );
    final list = newMediaId(), run = newMediaId();
    x.ops.apply(
      (s) => [
        listChange(list, values: {'name': 'Best seasons', 'kind': 'Other'}),
        listChange(
          list,
          members: [
            {'entry': x.season[1], 'in': true},
          ],
        ),
      ],
    );
    x.ops.apply(
      (s) => [
        runChange(
          run,
          values: {
            'list': list,
            'person': kim,
            'queue': 'Solo',
            'scope': 'all',
            'since': '2026-12-11',
          },
        ),
        queueAddChange(s, kim, 'Solo', run, kind: 'run'),
      ],
    );
    for (final (episode, who, day) in [
      ('s1e1', [kim, dana], '2026-12-10'),
      ('s2e1', [kim], '2026-12-12'),
    ]) {
      x.ops.apply(
        (s) => watchChanges(
          s,
          x.show,
          person: kim,
          who: who,
          episodes: [episode],
          day: day,
        ),
      );
    }
    final notices = await _open(tester, x, 2);
    await _tap(tester, 'Drop show');
    await _tap(tester, 'Watched S2E2');
    expect(notices.last, 'Watched Kelp Street S2E2');
  });

  testWidgets('a list has both watch it: Drop is for both, as the mark was, '
      'and says so', (tester) async {
    final x = _Show(
      watches: {..._whole(kim, '2015-03-01'), ..._whole(dana, '2016-03-01')},
      place: _Place.list,
      together: true,
      since: _today,
    );
    final notices = await _open(tester, x, 1);
    await _tap(tester, 'Watched S1E1');
    await _tap(tester, 'Drop show');
    expect(notices, [
      'Watched Kelp Street S1E1 with Dana',
      'Dropped Kelp Street with Dana',
    ]);
    for (final p in [kim, dana]) {
      expect(x.inProgress(p), isEmpty);
      expect(x.backlog(p), ['Together Kelp Street']);
    }
  });

  testWidgets('the notice names someone who only watches', (tester) async {
    final x = _Show();
    x.ops.apply(
      (s) => startChanges(
        s,
        x.season.first,
        person: kim,
        who: [kim],
        watchers: [dana],
        started: '2026-12-10',
      ),
    );
    final notices = await _open(tester, x, 1);
    await _tap(tester, 'Drop');
    expect(notices, ['Dropped Kelp Street: Season 1 with Dana']);
  });

  testWidgets('a season started as a viewing of its own is dropped alone', (
    tester,
  ) async {
    final x = _Show();
    x.ops.apply(
      (s) => watchChanges(
        s,
        x.show,
        person: kim,
        episodes: ['s1e1', 's1e2', 's1e3', 's1e4', 's2e1'],
        day: '2026-12-10',
      ),
    );
    x.ops.apply(
      (s) =>
          startChanges(s, x.season.first, person: kim, started: '2026-12-15'),
    );
    final notices = await _open(tester, x, 1);
    await _tap(tester, 'Drop');
    expect(notices, ['Dropped Kelp Street: Season 1']);
    expect(x.inProgress(), ['solo Kelp Street']);
  });

  test('a season that new episodes brought back keeps its finish', () {
    final x = _Show();
    void watch(String entry, List<String> episodes) => x.ops.apply(
      (s) => watchChanges(
        s,
        entry,
        person: kim,
        episodes: episodes,
        day: '2026-12-10',
      ),
    );
    watch(x.season.first, ['s1e1', 's1e2', 's1e3', 's1e4']);
    x.ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          x.season.first,
          source: 'example',
          auto: {'episodes': 5},
        ),
      ],
    );
    expect(x.inProgress(), ['solo Kelp Street', 'solo Kelp Street: Season 1']);
    x.drop(x.season.first);
    expect(x.inProgress(), isEmpty);
    expect(x.plays(), [('dropped', _today, 1), ('finished', '2026-12-10', 1)]);
    expect(x.backlog(), ['Solo Kelp Street']);
  });

  test('of a show they stopped takes it out of the backlog, by whichever row '
      'it stood there', () {
    for (final part in [true, false]) {
      final x = _Show(watches: watchesOf({kim: 2}, day: '2025-01-01'));
      if (part) {
        x.ops.apply((s) => queueEntryChanges(s, kim, 'Solo', x.season.first));
      }
      expect(x.backlog(), hasLength(1));
      x.drop(x.season.first);
      expect(x.backlog(), isEmpty);
      expect(x.plays(), [('dropped', _today, 1)]);
    }
  });

  for (final started in [true, false]) {
    test('a show watched on after a drop is in progress again, over its '
        'seasons too, and dropped again (started $started)', () {
      final x = _Show(
        watches: started ? const {} : watchesOf({kim: 2}, day: '2026-12-01'),
      );
      void watch(List<String> episodes, String day) => x.ops.apply(
        (s) =>
            watchChanges(s, x.show, person: kim, episodes: episodes, day: day),
      );
      if (started) {
        x.ops.apply(
          (s) => startChanges(s, x.show, person: kim, started: '2026-12-01'),
        );
        watch(['s1e1', 's1e2'], '2026-12-01');
      }
      x.ops.apply(
        (s) => dropChanges(s, x.show, person: kim, date: '2026-12-02'),
      );
      expect(x.inProgress(), isEmpty);
      expect(x.backlog(), ['Solo Kelp Street']);
      final dropped = x.plays();
      watch(['s1e3'], '2026-12-14');
      expect(x.inProgress(), ['solo Kelp Street']);
      expect(x.backlog(), isEmpty);
      expect(x.s.watchedNow(x.e, kim)?.watched, 3);
      watch(['s1e4'], '2026-12-15');
      expect(x.inProgress(), ['solo Kelp Street'], reason: 'a season done');
      expect(x.plays(), dropped, reason: 'the earlier drop stays');
      x.drop(x.show);
      expect(x.inProgress(), isEmpty);
      expect(x.backlog(), ['Solo Kelp Street']);
    });
  }

  test('Drop takes effect though a source has the last episode on the next '
      'day', () {
    final x = _Show(watches: watchesOf({kim: 2}, day: '2026-12-17'));
    expect(x.inProgress(), ['solo Kelp Street']);
    x.drop(x.show);
    expect(x.inProgress(), isEmpty);
    expect(x.backlog(), ['Solo Kelp Street']);
    expect(x.plays(), [('dropped', '2026-12-17', 1)]);
  });

  test(
    'dropped in a month or year: what was watched in it is not after it',
    () {
      for (final day in ['2026-12', '2026']) {
        final x = _Show(watches: watchesOf({kim: 2}, day: '2026-12-01'));
        x.ops.apply((s) => dropChanges(s, x.show, person: kim, date: day));
        expect(x.inProgress(), isEmpty, reason: day);
        expect(x.backlog(), ['Solo Kelp Street'], reason: day);
        expect(x.plays().single.$2, day);
      }
    },
  );

  test('the last viewing decides: an older drop of an unknown day, or a finish '
      'before new episodes, keeps nothing back', () {
    for (final finished in [true, false]) {
      final x = _Show(watches: watchesOf({kim: 2}, day: '2025-01-01'));
      x.ops
        ..apply(
          (s) => finished
              ? finishChanges(s, x.show, person: kim, date: '2025-01-02')
              : dropChanges(s, x.show, person: kim),
        )
        ..apply(
          (s) => startChanges(s, x.show, person: kim, started: '2026-12-01'),
        )
        ..apply((s) => dropChanges(s, x.show, person: kim, date: '2026-12-05'));
      expect(x.inProgress(), isEmpty);
      x.ops.apply(
        (s) => watchChanges(
          s,
          x.show,
          person: kim,
          episodes: ['s1e3'],
          day: '2026-12-10',
        ),
      );
      expect(x.inProgress(), ['solo Kelp Street'], reason: '$finished');
    }
  });

  test('dropped while stopped, watched on, stopped again: still somewhere', () {
    final x = _Show(
      watches: watchesOf({kim: 2}, day: '2026-01-01'),
      place: _Place.row,
    );
    x.ops.apply((s) => dropChanges(s, x.show, person: kim, date: '2026-06-01'));
    expect(x.backlog(), isEmpty, reason: 'Drop of a stopped show');
    x.ops.apply(
      (s) => watchChanges(
        s,
        x.show,
        person: kim,
        episodes: ['s1e3'],
        day: '2026-08-01',
      ),
    );
    expect(x.inProgress(), isEmpty, reason: 'over three months ago');
    expect(x.backlog(), ['Solo Kelp Street: Season 1']);
  });

  test('an old episode entered after a drop leaves it dropped', () {
    final x = _Show(watches: watchesOf({kim: 2}, day: '2026-12-01'));
    x.ops.apply((s) => dropChanges(s, x.show, person: kim, date: '2026-12-10'));
    for (final day in ['2026-12-05', '2026-12-10', null]) {
      x.ops.apply(
        (s) =>
            watchChanges(s, x.show, person: kim, episodes: ['s1e3'], day: day),
      );
      expect(x.inProgress(), isEmpty, reason: '$day');
      expect(x.backlog(), ['Solo Kelp Street'], reason: '$day');
    }
  });

  test('a season watched on after that brings its show back, and Drop there '
      'ends that', () {
    final x = _Show(watches: watchesOf({kim: 1}, day: '2026-12-01'));
    x.ops.apply(
      (s) => dropChanges(s, x.season.first, person: kim, date: '2026-12-02'),
    );
    expect(x.inProgress(), isEmpty);
    x.ops.apply(
      (s) => watchChanges(
        s,
        x.season.first,
        person: kim,
        episodes: ['s1e2'],
        day: _today,
      ),
    );
    expect(x.inProgress(), ['solo Kelp Street']);
    x.drop(x.season.first);
    expect(x.inProgress(), isEmpty);
    expect(x.backlog(), ['Solo Kelp Street']);
  });
}
