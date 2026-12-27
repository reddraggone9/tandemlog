import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_episode_guide.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_rows.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// A show watched partway without a run is In progress while an episode of it
// was seen in the last three months; else it is in the backlog (request
// 2026-12-23, design/media.md §3 "Watching without a run"). And a show the app
// itself finished goes on with new episodes ("Watched out"). Invented
// household (Kim, Dana) and titles.

const _today = '2026-12-16';

Map<String, Object?> _seen(String person, int episodes, String? day) =>
    watchesOf({person: episodes}, day: day);

String _show(
  MediaOps ops,
  String title,
  Map<String, Object?> watches, {
  int episodes = 8,
  int? tmdb,
  int? season,
}) => ops.add(
  title,
  type: season == null ? 'Show' : 'Season',
  auto: {
    'episodes': episodes,
    if (watches.isNotEmpty) 'watches': watches,
    if (tmdb != null)
      'ids': {'tmdb': season == null ? 'tv:$tmdb' : 'tv/$tmdb/season/$season'},
  },
  source: 'jelly',
);

List<String> _solo(MediaOps ops, [String person = kim]) => [
  for (final g in ops.state.view(person).inProgress)
    if (g.company == MediaCompany.solo)
      for (final r in g.rows) r.entry.title,
];

List<String> _backlog(MediaOps ops, [String queue = 'Solo']) => [
  for (final r in ops.state.view(kim).backlog(queue))
    r.entry?.title ?? r.run!.list.name,
];

void _grow(MediaOps ops, String id, int episodes) => ops.apply(
  (s) => [
    ?autoEntryChange(s, id, source: 'jelly', auto: {'episodes': episodes}),
  ],
);

class _Guide implements MediaEpisodeSource {
  @override
  bool get canLoad => true;
  @override
  Future<List<MediaGuideSeason>?> seasons(int show) async => const [
    MediaGuideSeason(1, 4),
    MediaGuideSeason(2, 4, released: '2026-02-01'),
    MediaGuideSeason(0, 1),
  ];
  @override
  Future<List<MediaGuideEpisode>?> episodes(int show, int season) async => null;
}

class _App extends StatefulWidget {
  const _App(this.ops, {this.entry});
  final MediaOps ops;
  final String? entry;
  @override
  State<_App> createState() => _AppState();
}

class _AppState extends State<_App> {
  Future<void> _write(
    String label,
    List<MediaChange> Function(MediaState) plan,
  ) async => setState(() => widget.ops.apply(plan));

  @override
  Widget build(BuildContext context) => widget.entry == null
      ? Scaffold(
          body: MediaPage(
            state: widget.ops.state,
            today: () => _today,
            person: kim,
            people: const {kim: 'Kim', dana: 'Dana'},
            userName: 'Kim',
            onApply: _write,
            episodes: _Guide(),
          ),
        )
      : MediaEntryPage(
          state: widget.ops.state,
          entryId: widget.entry!,
          person: kim,
          people: const {kim: 'Kim', dana: 'Dana'},
          onApply: _write,
          onOpenList: (_, {runId}) {},
          episodes: _Guide(),
        );
}

Future<void> _pump(WidgetTester tester, MediaOps ops, {String? entry}) async {
  tester.view.physicalSize = const Size(390, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        key: UniqueKey(),
        theme: tandemlogTheme(uxBrightness),
        debugShowCheckedModeBanner: false,
        builder: uxBuilder,
        home: _App(ops, entry: entry),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(const ValueKey('media-filter')));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() => registerMediaWatchingTests();

/// Also run in the native window (integration_test/).
void registerMediaWatchingTests() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  group('a show watched partway', () {
    test('is In progress for three months after an episode, then in the '
        'backlog, last watched first', () {
      final ops = MediaOps(today: _today);
      _show(ops, 'Tin Lantern', _seen(kim, 3, '2026-09-16'));
      _show(ops, 'Glass Harbor', _seen(kim, 3, '2026-09-15'));
      _show(ops, 'Kelp Street', _seen(kim, 3, null));
      _show(ops, 'Salt Radio', _seen(kim, 3, '2026-09-01'));
      _show(ops, 'Quiet Atlas', _seen(kim, 8, '2020-01-01'));
      expect(_solo(ops), ['Tin Lantern']);
      expect(_backlog(ops), ['Glass Harbor', 'Salt Radio', 'Kelp Street']);
      // One more episode, and it is going again.
      ops.apply(
        (s) => watchChanges(
          s,
          s.visible.firstWhere((e) => e.title == 'Kelp Street').id,
          person: kim,
          episodes: ['s1e4'],
          day: _today,
        ),
      );
      expect(_solo(ops), ['Kelp Street', 'Tin Lantern']);
      expect(_backlog(ops), ['Glass Harbor', 'Salt Radio']);
    });

    test('three months from the end of a long month', () {
      for (final (today, first) in [
        ('2026-05-31', '2026-02-28'),
        ('2026-01-15', '2025-10-15'),
        ('2026-12-31', '2026-09-30'),
      ]) {
        final ops = MediaOps(today: today);
        _show(ops, 'Tin Lantern', _seen(kim, 3, first));
        expect(_solo(ops), ['Tin Lantern'], reason: today);
      }
    });

    test('one started by hand stays In progress however long ago', () {
      final ops = MediaOps(today: _today);
      final id = _show(ops, 'Tin Lantern', _seen(kim, 3, '2024-01-01'));
      ops.apply((s) => startChanges(s, id, person: kim, started: '2024-01-01'));
      expect(_solo(ops), ['Tin Lantern']);
      expect(_backlog(ops), isEmpty);
    });

    test('stands where it has a place, once', () {
      final ops = MediaOps(today: _today);
      final row = _show(ops, 'Tin Lantern', _seen(kim, 3, '2025-01-01'));
      final game = ops.add('Lantern Road');
      ops.apply((s) => queueEntryChanges(s, kim, 'Solo', game));
      ops.apply((s) => queueEntryChanges(s, kim, 'Solo', row));
      // A season waiting in a list's run keeps the place of its show.
      _show(ops, 'Glass Harbor', _seen(kim, 4, '2025-01-01'), tmdb: 7);
      final season = _show(
        ops,
        'Glass Harbor S2',
        const {},
        tmdb: 7,
        season: 2,
      );
      // A season under its show in the library.
      _show(ops, 'Salt Radio', _seen(kim, 3, '2025-01-01'), tmdb: 9);
      _show(ops, 'Salt Radio S1', const {}, tmdb: 9, season: 1);
      final list = newMediaId();
      ops.apply(
        (s) => [
          listChange(list, values: {'name': 'Harbor order', 'kind': 'Other'}),
          listChange(
            list,
            members: [
              {'entry': season, 'in': true},
            ],
          ),
        ],
      );
      final run = newMediaId();
      ops.apply(
        (s) => [
          runChange(
            run,
            values: {
              'list': list,
              'person': kim,
              'queue': 'Solo',
              'scope': 'all',
            },
          ),
          queueAddChange(s, kim, 'Solo', run, kind: 'run'),
        ],
      );
      expect(_backlog(ops), [
        'Harbor order',
        'Tin Lantern',
        'Lantern Road',
        'Salt Radio',
      ]);
      expect(
        ops.state.runProgress(ops.state.runs.single).next?.id,
        season,
        reason: 'stopped, so Next again',
      );
      // Taken out by hand, it stays out.
      final salt = ops.state.visible.firstWhere((e) => e.title == 'Salt Radio');
      ops.clockOn(_today);
      ops.apply((s) => [queueRemoveChange(s, kim, 'Solo', salt.id)]);
      expect(_backlog(ops), isNot(contains('Salt Radio')));
    });

    test('in the Together backlog is Solo only by an episode watched alone '
        'lately', () {
      final ops = MediaOps(today: _today);
      final both = {
        ..._seen(kim, 3, '2026-12-01'),
        ..._seen(dana, 3, '2026-12-01'),
      };
      final id = _show(ops, 'Tin Lantern', both, tmdb: 7);
      expect(_solo(ops), ['Tin Lantern'], reason: 'no place in Together');
      ops.apply(
        (s) =>
            queueEntryChanges(s, kim, 'Together', id, household: [kim, dana]),
      );
      expect(_solo(ops), isEmpty);
      expect(_solo(ops, dana), isEmpty);
      expect(_backlog(ops), isEmpty);
      expect(_backlog(ops, 'Together'), ['Tin Lantern']);
      ops.apply(
        (s) => watchChanges(
          s,
          id,
          person: kim,
          episodes: ['s1e4'],
          day: '2026-12-10',
        ),
      );
      expect(_solo(ops), ['Tin Lantern']);
      expect(_solo(ops, dana), isEmpty);
      expect(_backlog(ops, 'Together'), ['Tin Lantern']);
      // Long ago and together: neither.
      final old = MediaOps(today: _today);
      final show = _show(old, 'Salt Radio', _seen(kim, 3, '2024-01-01'));
      old.apply(
        (s) =>
            queueEntryChanges(s, kim, 'Together', show, household: [kim, dana]),
      );
      expect(_solo(old), isEmpty);
      expect(_backlog(old), isEmpty);
      expect(_backlog(old, 'Together'), ['Salt Radio']);
    });

    test('a row nothing stored moves, is saved and goes as any other', () {
      final ops = MediaOps(today: _today);
      final game = ops.add('Lantern Road');
      ops.apply((s) => queueEntryChanges(s, kim, 'Solo', game));
      final [a, b, c] = [
        for (final (t, day) in [
          ('A', '2025-03-01'),
          ('B', '2025-02-01'),
          ('C', '2025-01-01'),
        ])
          _show(ops, t, _seen(kim, 3, day)),
      ];
      expect(_backlog(ops), ['Lantern Road', 'A', 'B', 'C']);
      final records = ops.all.length;
      ops.apply(
        (s) => moveQueueRowChanges(s, kim, 'Solo', c, const MediaQueueTop()),
      );
      expect(ops.all, hasLength(records + 1));
      expect(ops.all.last.value['rows'], hasLength(1));
      expect(_backlog(ops), ['C', 'Lantern Road', 'A', 'B']);
      ops.apply(
        (s) => moveQueueRowChanges(s, kim, 'Solo', game, MediaQueueAfter(a)),
      );
      expect(_backlog(ops), ['C', 'A', 'Lantern Road', 'B']);
      ops.apply(
        (s) => moveQueueRowChanges(s, kim, 'Solo', c, const MediaQueueBottom()),
      );
      expect(_backlog(ops), ['A', 'Lantern Road', 'B', 'C']);
      // From nothing written at all, a block.
      final bare = MediaOps(today: _today);
      final ids = [
        for (final (t, day) in [
          ('A', '2025-03-01'),
          ('B', '2025-02-01'),
          ('C', '2025-01-01'),
        ])
          _show(bare, t, _seen(kim, 3, day)),
      ];
      bare.apply(
        (s) => moveQueueBlockChanges(s, kim, 'Solo', [
          ids[2],
          ids[1],
        ], const MediaQueueTop()),
      );
      expect(_backlog(bare), ['C', 'B', 'A']);
      bare.apply((s) => [?queueSavedChange(s, kim, ids[0], true)]);
      expect(bare.state.view(kim).backlog('Solo').last.row.saved, isTrue);
      expect(_backlog(bare), ['C', 'B', 'A']);
      bare.apply(
        (s) => moveToQueueChanges(
          s,
          kim,
          'Solo',
          'Together',
          ids[0],
          household: [kim, dana],
        ),
      );
      expect(_backlog(bare), ['C', 'B']);
      expect(_backlog(bare, 'Together'), ['A']);
      expect(b, isNotEmpty);
    });

    test('a season whose show is nowhere stands for itself', () {
      // The show has no episode total.
      final ops = MediaOps(today: _today);
      ops.add(
        'Glass Harbor',
        type: 'Show',
        auto: {
          'ids': {'tmdb': 'tv:7'},
        },
        source: 'jelly',
      );
      _show(
        ops,
        'Glass Harbor S2',
        {
          for (var n = 1; n <= 3; n++)
            mediaWatchKey(kim, '2025-01-01', 's2e$n'): true,
        },
        tmdb: 7,
        season: 2,
      );
      expect(_backlog(ops), ['Glass Harbor S2']);
      // The show was finished by hand before the season came.
      final (:done, :show) = () {
        final ops = MediaOps(today: _today);
        final show = _show(
          ops,
          'Salt Radio',
          _seen(kim, 8, '2024-01-01'),
          tmdb: 9,
        );
        ops.apply(
          (s) => finishChanges(s, show, person: kim, date: '2024-01-01'),
        );
        _grow(ops, show, 16);
        _show(
          ops,
          'Salt Radio S2',
          {
            for (var n = 1; n <= 3; n++)
              mediaWatchKey(kim, '2025-01-01', 's2e$n'): true,
          },
          tmdb: 9,
          season: 2,
        );
        return (done: ops, show: show);
      }();
      expect(_backlog(done), ['Salt Radio S2']);
      expect(show, isNotEmpty);
    });

    test('Drop of one they stopped takes it out of the backlog', () {
      final ops = MediaOps(today: _today);
      final id = _show(ops, 'Tin Lantern', _seen(kim, 3, '2025-01-01'));
      final row = _show(ops, 'Salt Radio', _seen(kim, 3, '2025-01-01'));
      ops.apply((s) => queueEntryChanges(s, kim, 'Solo', row));
      for (final x in [id, row]) {
        ops.apply((s) => dropChanges(s, x, person: kim, date: _today));
      }
      expect(_backlog(ops), isEmpty);
      expect(ops.state.view(kim).dropped, hasLength(2));
    });
  });

  group('new episodes bring back a show the app finished', () {
    (MediaOps, String) shelf({int seen = 2}) {
      final ops = MediaOps(today: _today);
      return (
        ops,
        _show(ops, 'Tin Lantern', _seen(kim, seen, '2026-12-01'), episodes: 3),
      );
    }

    void last(MediaOps ops, String id, {String? day = _today}) => ops.apply(
      (s) => watchChanges(s, id, person: kim, episodes: ['s1e3'], day: day),
    );
    MediaPlaythrough one(MediaOps ops, String id) =>
        ops.state.entries[id]!.playthroughs.single;

    test('with or without a viewing going, rated since or not', () {
      for (final started in [true, false]) {
        for (final rated in [true, false]) {
          final (ops, id) = shelf();
          if (started) {
            ops.apply(
              (s) => startChanges(s, id, person: kim, started: '2026-12-01'),
            );
          }
          last(ops, id);
          var p = one(ops, id);
          expect(
            (p.state, p.finished, p.level),
            ('finished', _today, 'Watched'),
          );
          expect(ops.state.view(kim).finished, hasLength(1));
          if (rated) {
            ops.apply(
              (s) => [
                playthroughChange(s, id, {'id': p.id, 'verdict': 'Loved it'}),
              ],
            );
          }
          expect(_solo(ops), isEmpty);
          _grow(ops, id, 4);
          expect(_solo(ops), ['Tin Lantern']);
          expect(ops.state.view(kim).finished, isEmpty);
          ops.apply(
            (s) => watchChanges(
              s,
              id,
              person: kim,
              episodes: ['s1e4'],
              day: '2027-03-01',
            ),
          );
          p = one(ops, id);
          expect((p.state, p.finished), ('finished', '2027-03-01'));
          expect(p.verdict, rated ? 'Loved it' : null);
        }
      }
    });

    test('a planned viewing, an Ongoing one and Watched all of it too', () {
      final (planned, a) = shelf();
      planned.apply((s) => [planChange(s, a, person: kim)]);
      last(planned, a);
      expect(one(planned, a).state, 'finished');
      _grow(planned, a, 4);
      expect(one(planned, a).state, 'inProgress');

      final (ongoing, b) = shelf();
      ongoing.apply((s) => startChanges(s, b, person: kim, ongoing: true));
      last(ongoing, b);
      expect(one(ongoing, b).state, 'finished');
      _grow(ongoing, b, 4);
      expect(one(ongoing, b).state, 'inProgress');

      for (final started in [true, false]) {
        final (all, c) = shelf();
        if (started) {
          all.apply(
            (s) => startChanges(s, c, person: kim, started: '2026-12-01'),
          );
        }
        all.apply(
          (s) => watchedAllChanges(
            s,
            c,
            person: kim,
            who: [kim],
            date: _today,
            episodes: ['s1e3'],
          ),
        );
        expect((one(all, c).state, one(all, c).finished), ('finished', _today));
        _grow(all, c, 4);
        expect(one(all, c).state, 'inProgress');
      }
    });

    test('Watched all of what is out, with more announced, is a finish', () {
      final (ops, id) = shelf();
      _grow(ops, id, 6);
      ops.apply(
        (s) => watchedAllChanges(
          s,
          id,
          person: kim,
          who: [kim],
          date: _today,
          episodes: ['s1e3'],
        ),
      );
      expect((one(ops, id).state, one(ops, id).finished), ('finished', _today));
    });

    test('long after, one nobody started comes back to the backlog, and '
        'waits in Together as any other', () {
      final ops = MediaOps(today: _today);
      final id = _show(ops, 'Tin Lantern', _seen(kim, 7, '2021-01-01'));
      ops.apply(
        (s) => watchChanges(
          s,
          id,
          person: kim,
          episodes: ['s1e8'],
          day: '2021-01-02',
        ),
      );
      expect(_backlog(ops), isEmpty);
      _grow(ops, id, 16);
      expect(_solo(ops), isEmpty);
      expect(_backlog(ops), ['Tin Lantern']);
      ops.apply(
        (s) =>
            queueEntryChanges(s, kim, 'Together', id, household: [kim, dana]),
      );
      expect(_backlog(ops), isEmpty);
      expect(_backlog(ops, 'Together'), ['Tin Lantern']);
      ops.apply((s) => dropChanges(s, id, person: kim, date: _today));
      expect(ops.state.view(kim).dropped, hasLength(1));
      expect(_backlog(ops), isEmpty);
    });

    test('a wrong last episode taken back leaves the viewing as it was', () {
      final ops = MediaOps(today: _today);
      final id = _show(ops, 'Tin Lantern', const {}, episodes: 1);
      void mark(String x, String day) => ops.apply(
        (s) => watchChanges(
          s,
          id,
          person: kim,
          who: [kim, dana],
          episodes: [x],
          day: day,
        ),
      );
      mark('s1e1', '2026-12-01');
      _grow(ops, id, 2);
      mark('s1e2', _today);
      expect(one(ops, id).state, 'finished');
      ops.apply(
        (s) => unwatchChanges(s, id, people: [kim, dana], episodes: ['s1e2']),
      );
      expect((one(ops, id).state, one(ops, id).who.length), ('inProgress', 2));
      // Rated, it goes on too, and new episodes still count.
      final (rated, b) = shelf();
      rated.apply(
        (s) => startChanges(s, b, person: kim, started: '2026-12-01'),
      );
      rated.apply(
        (s) => [
          playthroughChange(s, b, {
            'id': s.entries[b]!.playthroughs.single.id,
            'verdict': 'Loved it',
          }),
        ],
      );
      last(rated, b);
      rated.apply(
        (s) => unwatchChanges(s, b, people: [kim], episodes: ['s1e3']),
      );
      expect(
        (one(rated, b).state, one(rated, b).verdict),
        ('inProgress', 'Loved it'),
      );
    });

    test('one taking an episode back leaves the finish to the other, whatever '
        'its day', () {
      for (final (day, back) in [(null, 's1e2'), ('2026-12-10', 's1e1')]) {
        final ops = MediaOps(today: _today);
        final id = _show(ops, 'Tin Lantern', {
          if (day != null)
            for (final p in [kim, dana]) mediaWatchKey(p, day, 's1e1'): true,
        }, episodes: 2);
        ops.apply(
          (s) => day == null
              ? watchedAllChanges(
                  s,
                  id,
                  person: kim,
                  who: [kim, dana],
                  date: _today,
                  episodes: ['s1e1', 's1e2'],
                )
              : watchChanges(
                  s,
                  id,
                  person: kim,
                  who: [kim, dana],
                  episodes: ['s1e2'],
                  day: _today,
                ),
        );
        expect(ops.state.view(dana).finished, hasLength(1));
        ops.apply(
          (s) => unwatchChanges(s, id, people: [kim], episodes: [back]),
        );
        expect(one(ops, id).who, [dana], reason: back);
        expect(ops.state.view(dana).finished, hasLength(1));
        expect(ops.state.view(kim).finished, isEmpty);
      }
    });

    test('Start of one nobody started puts it In progress', () {
      final ops = MediaOps(today: _today);
      final id = _show(ops, 'Tin Lantern', _seen(kim, 7, '2021-01-01'));
      ops.apply(
        (s) => watchChanges(
          s,
          id,
          person: kim,
          episodes: ['s1e8'],
          day: '2021-01-02',
        ),
      );
      _grow(ops, id, 16);
      expect(_backlog(ops), ['Tin Lantern']);
      ops.apply((s) => startChanges(s, id, person: kim, started: _today));
      expect(_solo(ops), ['Tin Lantern']);
      expect(_backlog(ops), isEmpty);
      expect(one(ops, id).started, _today);
    });

    test('the last episode marked for one leaves a viewing going for the '
        'other who is behind', () {
      final ops = MediaOps(today: _today);
      final id = _show(ops, 'Tin Lantern', const {}, episodes: 1);
      ops.apply((s) => startChanges(s, id, person: kim, watchers: [dana]));
      ops.apply(
        (s) =>
            watchChanges(s, id, person: kim, episodes: ['s1e1'], day: _today),
      );
      expect(one(ops, id).state, 'inProgress');
    });

    test('a finish said by hand stays', () {
      final (ops, id) = shelf();
      ops.apply((s) => startChanges(s, id, person: kim, started: '2026-12-01'));
      ops.apply((s) => finishChanges(s, id, person: kim, date: _today));
      last(ops, id);
      _grow(ops, id, 4);
      expect(one(ops, id).state, 'finished');
      expect(_solo(ops), isEmpty);
    });

    test('together it comes back for both, and taking a watch back leaves '
        "the other's", () {
      final ops = MediaOps(today: _today);
      final id = _show(ops, 'Tin Lantern', const {}, episodes: 1);
      ops.apply(
        (s) => watchChanges(
          s,
          id,
          person: kim,
          who: [kim, dana],
          episodes: ['s1e1'],
          day: _today,
        ),
      );
      _grow(ops, id, 2);
      for (final p in [kim, dana]) {
        expect(
          ops.state.view(p).inProgress.single.company,
          MediaCompany.together,
        );
      }
      _grow(ops, id, 1);
      ops.apply(
        (s) => unwatchChanges(s, id, people: [kim], episodes: ['s1e1']),
      );
      expect(one(ops, id).who, [dana]);
      expect(one(ops, id).state, 'finished');
    });
  });

  test('what comes next: a season before its first episode, else the first '
      'episode not watched', () {
    const seasons = [
      MediaGuideSeason(1, 2),
      MediaGuideSeason(2, 2, released: '2026-02-01'),
      MediaGuideSeason(3, 2, released: '2027-03-05'),
      MediaGuideSeason(0, 5),
    ];
    String? next(Set<String> seen) => mediaNextUp(seen, seasons, _today);
    expect(next({'s1e1'}), 'S1E2');
    expect(next({'s1e1', 's1e2'}), 'Season 2');
    expect(next({'s1e1', 's1e2', 's2e2'}), 'S2E1');
    expect(
      next({'s1e1', 's1e2', 's2e1', 's2e2'}),
      'Season 3 (Mar 5 2027)'.replaceFirst('Mar 5 2027', 'Mar 2027'),
    );
    expect(mediaNextUp({'s1e1'}, const [], _today), isNull);
  });

  testWidgets('the backlog row says how far and what is next; its page offers '
      'Drop', (tester) async {
    final ops = MediaOps(today: _today);
    _show(ops, 'Tin Lantern', _seen(kim, 3, '2026-12-01'), tmdb: 5);
    final id = _show(ops, 'Glass Harbor', _seen(kim, 4, '2024-11-02'), tmdb: 6);
    _show(ops, 'Salt Radio', _seen(kim, 2, '2024-01-01'), tmdb: 7);
    _show(ops, 'Kelp Street', _seen(kim, 3, null));
    await _pump(tester, ops);
    await _choose(tester, 'media-kind-shows');
    expect(find.text('Tin Lantern'), findsOneWidget);
    expect(find.text('Glass Harbor'), findsNothing);
    await captureUx(tester, 'watching-in-progress');
    await _choose(tester, 'media-view-backlog-solo');
    expect(find.text('Tin Lantern'), findsNothing);
    expect(find.text('4 of 8 · next: Season 2'), findsOneWidget);
    expect(find.text('2 of 8 · next: S1E3'), findsOneWidget);
    expect(find.text('3 of 8'), findsOneWidget);
    await captureUx(tester, 'watching-backlog');
    await _pump(tester, ops, entry: id);
    expect(find.text('Watching now'), findsNothing);
    expect(find.text('Drop'), findsOneWidget);
    await captureUx(tester, 'watching-stopped-page');
  });
}
