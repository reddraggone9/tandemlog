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

// A show watched again as a list's run counts it, from a season or from the
// start, says so on its own page and rows (request 2026-12-24, design/media.md
// §3 "Watching again in a list"). Invented household (Kim, Dana) and titles.

const _day = '2026-12-10', _today = '2026-12-16';

Map<String, Object?> _seen(
  String person,
  int season,
  int from,
  int to,
  String? day,
) => {
  for (var n = from; n <= to; n++)
    mediaWatchKey(person, day, 's${season}e$n'): true,
};

/// Kelp Street: three seasons of 4, a list of them with a film, and its run.
class _Show {
  _Show({
    Map<String, Object?> watches = const {},
    String? since,
    Map<int, String> seasonSince = const {},
    bool together = false,
    bool seasons = true,
    int first = 1,
    String today = _today,
  }) : ops = MediaOps(today: today) {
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
      if (seasons)
        for (var n = first; n <= 3; n++)
          ops.add(
            'Kelp Street: Season $n',
            type: 'Season',
            auto: {
              'episodes': 4,
              'ids': {'tmdb': 'tv/41/season/$n'},
            },
          ),
    ];
    final film = ops.add('Kelp Street: The Film', type: 'Movie');
    list = newMediaId();
    run = newMediaId();
    ops.apply(
      (s) => [
        listChange(list, values: {'name': 'Kelp Street', 'kind': 'Other'}),
        listChange(
          list,
          members: [
            for (final id in [if (seasons) ...season else show, film])
              {'entry': id, 'in': true},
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
            'queue': together ? 'Together' : 'Solo',
            'scope': 'all',
            'since': ?since,
          },
          members: [
            for (final MapEntry(:key, :value) in seasonSince.entries)
              {'entry': season[key - first], 'since': value},
          ],
        ),
        queueAddChange(
          s,
          kim,
          together ? 'Together' : 'Solo',
          run,
          kind: 'run',
          household: [kim, dana],
        ),
      ],
    );
  }
  final MediaOps ops;
  late final String show, list, run;
  late final List<String> season;

  MediaState get s => ops.state;
  MediaEntry get e => s.entries[show]!;
  MediaPass? pass([String person = kim]) => s.passOf(e, person);

  void watch(
    List<String> episodes, {
    String? day = _today,
    List<String> who = const [kim],
  }) => ops.apply(
    (s) => watchChanges(
      s,
      show,
      person: kim,
      who: who,
      episodes: episodes,
      day: day,
    ),
  );

  List<(String, int, int)> inProgress([String person = kim]) => [
    for (final g in s.view(person).inProgress)
      for (final r in g.rows)
        if (s.watchedNow(r.entry, person) case final n?)
          ('${g.company.name} ${r.entry.title}', n.watched, n.total),
  ];

  String line() {
    final r = s.runs.single;
    return mediaRunLine(
      s.runProgress(r),
      show: s.runShow(r),
      list: r.list.name,
    );
  }
}

Map<String, Object?> _twoSeasons() => {
  ..._seen(kim, 1, 1, 4, '2020-01-01'),
  ..._seen(kim, 2, 1, 4, '2020-02-01'),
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

Future<void> _pump(
  WidgetTester tester,
  Widget Function(MediaApply) page,
  MediaOps ops,
) async {
  tester.view.physicalSize = const Size(390, 900);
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
              page((label, plan) async => setState(() => ops.apply(plan))),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() => registerMediaAgainTests();

/// Also run in the native window (integration_test/).
void registerMediaAgainTests() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  test('from a season: only what comes from there on counts', () {
    final x = _Show(watches: _twoSeasons(), seasonSince: {2: _day});
    var p = x.pass()!;
    expect((p.watched, p.total, p.whole), (0, 8, false));
    expect(p.from, (season: 2, episode: 1));
    // Season 1 stays ticked, season 2 waits again.
    expect(x.s.shownEpisodes(x.e, kim), {'s1e1', 's1e2', 's1e3', 's1e4'});
    expect(x.e.watched[kim], 8);
    expect(x.inProgress(), isEmpty, reason: 'nothing watched again yet');
    expect(x.s.view(kim).backlog('Solo'), hasLength(1), reason: 'its list');
    expect(x.line(), '1 of 4 · next: Kelp Street: Season 2');
    x.watch(['s2e1']);
    p = x.pass()!;
    expect((p.watched, p.total), (1, 8));
    // One row, for the show: not one for its season too.
    expect(x.inProgress(), [('solo Kelp Street', 1, 8)]);
    expect(x.line(), '1 of 4 in Season 2 · 1 of 4 titles');
    x.watch(['s2e2', 's2e3', 's2e4', 's3e1']);
    expect(x.inProgress(), [('solo Kelp Street', 5, 8)]);
    expect(x.line(), '1 of 4 in Season 3 · 2 of 4 titles');
    // The last episode ends it, and the show.
    x.watch(['s3e2', 's3e3', 's3e4']);
    expect(x.pass(), isNull);
    expect(x.inProgress(), isEmpty);
    expect(x.e.playthroughs.single.state, 'finished');
    expect(x.line(), '3 of 4 · next: Kelp Street: The Film');
  });

  test('from the start, a show watched through before', () {
    final all = {..._twoSeasons(), ..._seen(kim, 3, 1, 4, '2020-03-01')};
    final x = _Show(watches: all, since: _day);
    var p = x.pass()!;
    expect((p.watched, p.total, p.whole), (0, 12, true));
    expect(x.s.shownEpisodes(x.e, kim), isEmpty);
    // One episode again is no finish of all of it.
    x.watch(['s1e1']);
    expect(x.e.playthroughs, isEmpty);
    expect(x.inProgress(), [('solo Kelp Street', 1, 12)]);
    x.watch([
      for (var s = 1; s <= 3; s++)
        for (var n = 1; n <= 4; n++) 's${s}e$n',
    ]);
    expect(x.pass(), isNull);
    expect(x.inProgress(), isEmpty);
    // The days say so, as for what a source records.
    expect(x.e.playthroughs, isEmpty);
  });

  test('from an episode, and as a member of its own', () {
    final x = _Show(watches: _twoSeasons(), since: _day, seasons: false);
    expect((x.pass()!.watched, x.pass()!.total), (0, 12));
    x.watch(['s1e1', 's1e2']);
    expect(x.line(), '2 of 12 episodes · 0 of 2 titles');
  });

  test('nobody watched it before: a first time, counted as one', () {
    final x = _Show(since: _day);
    expect(x.pass(), isNull);
    x.watch(['s1e1']);
    expect(x.pass(), isNull);
    expect(x.inProgress(), [('solo Kelp Street', 1, 12)]);
    // Seen in part, the list counting every watch.
    final y = _Show(watches: _seen(kim, 1, 1, 4, '2020-01-01'));
    expect(y.pass(), isNull);
  });

  test('a season ahead of where it starts that was seen before is left out; '
      'one watched for the first time counts', () {
    final x = _Show(
      watches: {
        ..._seen(kim, 1, 1, 4, '2020-01-01'),
        ..._seen(kim, 2, 1, 4, null),
      },
      seasonSince: {1: _day},
    );
    expect((x.pass()!.watched, x.pass()!.total), (0, 8));
    expect(x.pass()!.lacks(x.e, kim, 's2e1', on: _today), isFalse);
    expect(
      x.pass()!.lacks(x.e, kim, 's1e1', on: '2026-12-09'),
      isFalse,
      reason: 'too early',
    );
    x.watch(['s3e1']);
    expect((x.pass()!.watched, x.pass()!.total), (1, 8));
  });

  test('a day still to come: it has not begun', () {
    final x = _Show(watches: _twoSeasons(), seasonSince: {2: '2026-12-17'});
    expect(x.pass(), isNull);
    expect(x.s.shownEpisodes(x.e, kim), hasLength(8));
  });

  test('together: it counts what both have seen', () {
    final x = _Show(
      watches: {..._twoSeasons(), ..._seen(dana, 1, 1, 4, '2020-01-01')},
      since: _day,
      together: true,
    );
    expect(x.pass()!.people, [kim, dana]);
    x.watch(['s1e1', 's1e2'], who: [kim, dana]);
    x.watch(['s1e3']);
    // Kim is one ahead: hers, and no tick on the page yet.
    expect(x.inProgress(), [('together Kelp Street', 2, 12)]);
    expect(x.inProgress(dana), [('together Kelp Street', 2, 12)]);
    expect(x.s.shownEpisodes(x.e, kim), {'s1e1', 's1e2'});
    expect(x.s.ownEpisodes(x.e, kim), {'s1e1', 's1e2', 's1e3'});
    expect(x.line(), '2 of 4 in Season 1 · 0 of 4 titles');
  });

  test('Drop ends it without a second row; watching on brings it back', () {
    final x = _Show(watches: _twoSeasons(), seasonSince: {2: _day});
    x.watch(['s2e1'], day: '2026-12-12');
    x.ops.apply(
      (s) => dropChanges(
        s,
        x.show,
        person: kim,
        date: '2026-12-13',
        household: [kim, dana],
      ),
    );
    expect(x.e.playthroughs.single.state, 'dropped');
    // What the list still waits for, and its page goes on from.
    expect((x.pass()!.dropped, x.pass()!.watched), (true, 1));
    expect(x.inProgress(), isEmpty);
    expect(x.s.view(kim).backlog('Solo'), hasLength(1), reason: 'its list');
    x.watch(['s2e2']);
    expect(x.pass()!.watched, 2);
    expect(x.inProgress(), [('solo Kelp Street', 2, 8)]);
  });

  test('a rewatch planned on the show itself keeps its own count', () {
    final all = {..._twoSeasons(), ..._seen(kim, 3, 1, 4, '2020-03-01')};
    final x = _Show(watches: all, since: _day);
    x.watch(['s1e1'], day: '2026-12-11');
    x.ops.apply((s) => [planChange(s, x.show, person: kim)]);
    x.watch(['s1e2']);
    // With what its row counted when it began (2026-12-25).
    expect(x.e.activeOf(kim)!.started, '2026-12-11');
    expect(x.s.watchedNow(x.e, kim), (watched: 2, total: 12));
  });

  group('what is no way through it again, or not only', () {
    test('a season never watched before it: the list is done, the show is '
        'not', () {
      final x = _Show(
        watches: _seen(kim, 2, 1, 4, '2020-02-01'),
        seasonSince: {2: _day},
      );
      x.watch([
        for (var s = 2; s <= 3; s++)
          for (var n = 1; n <= 4; n++) 's${s}e$n',
      ]);
      expect(x.e.playthroughs, isEmpty);
      expect(x.pass(), isNull, reason: 'over, though season 1 is left');
      expect(x.inProgress(), [('solo Kelp Street', 8, 12)]);
    });

    test('one season again, or two, finishes nothing', () {
      final all = {..._twoSeasons(), ..._seen(kim, 3, 1, 4, '2020-03-01')};
      final x = _Show(watches: all, seasonSince: {1: _day});
      expect((x.pass()!.total, x.pass()!.whole), (4, false));
      x.watch(['s1e1', 's1e2', 's1e3', 's1e4']);
      expect(x.pass(), isNull);
      expect(x.e.playthroughs, isEmpty);
      final y = _Show(watches: all, seasonSince: {1: _day, 3: _day});
      y.watch([
        for (final s in [1, 3])
          for (var n = 1; n <= 4; n++) 's${s}e$n',
      ]);
      expect(y.pass(), isNull);
      expect(y.e.playthroughs, isEmpty);
    });

    test('seen whole alone lately, then again together', () {
      final x = _Show(
        watches: {
          for (var s = 1; s <= 3; s++) ..._seen(kim, s, 1, 4, '2026-11-20'),
        },
        since: _day,
        together: true,
      );
      expect((x.pass()!.watched, x.pass()!.total), (0, 12));
    });

    test('a part of it finishes no rewatch planned for all of it', () {
      final x = _Show(
        watches: {
          ..._twoSeasons(),
          ..._seen(kim, 3, 1, 4, '2020-03-01'),
          ..._seen(kim, 2, 1, 4, '2026-12-12'),
          ..._seen(kim, 3, 1, 3, '2026-12-13'),
        },
        seasonSince: {2: _day, 3: _day},
      );
      x.ops.apply((s) => [planChange(s, x.show, person: kim)]);
      x.watch(['s3e4']);
      final p = x.e.playthroughs.single;
      expect((p.state, p.started), ('inProgress', _today));
      expect(x.s.watchedNow(x.e, kim), (watched: 1, total: 12));
    });

    test('a first viewing started by hand counts as before', () {
      final x = _Show(since: _day);
      x.ops.apply(
        (s) => startChanges(s, x.show, person: kim, started: '2026-12-01'),
      );
      x.watch(['s1e1', 's1e2', 's1e3', 's1e4'], day: '2026-12-02');
      x.watch(['s2e1'], day: '2026-12-15');
      expect(x.pass(), isNull);
      expect(x.inProgress(), [('solo Kelp Street', 5, 12)]);
    });

    test('a Together list leaves a first viewing alone until both watch', () {
      final x = _Show(
        watches: {
          ..._seen(kim, 1, 1, 4, '2026-12-01'),
          ..._seen(kim, 2, 1, 1, '2026-12-05'),
        },
        since: _day,
        together: true,
      );
      expect(x.pass(), isNull);
      expect(x.inProgress(), [('solo Kelp Street', 5, 12)]);
      x.watch(['s2e2']);
      expect(x.inProgress(), [('solo Kelp Street', 6, 12)]);
      x.watch(['s1e1'], who: [kim, dana]);
      expect(x.pass()!.watched, 2, reason: 'S1E1 and S2E2, since the day');
      expect(x.inProgress().single.$1, 'together Kelp Street');
    });

    test('episodes before it that the list does not have keep their mark', () {
      final x = _Show(watches: _twoSeasons(), since: _day);
      x.ops.apply(
        (s) => [
          listChange(
            x.list,
            members: [
              {'entry': x.season[0], 'in': false},
            ],
          ),
        ],
      );
      expect(x.pass()!.from.season, 2);
      expect(x.s.shownEpisodes(x.e, kim), {'s1e1', 's1e2', 's1e3', 's1e4'});
    });

    test('a dropped show whose next season is watched is in progress', () {
      final x = _Show(watches: _seen(kim, 1, 1, 4, '2025-01-01'));
      x.ops.apply(
        (s) => dropChanges(
          s,
          x.show,
          person: kim,
          date: '2025-02-01',
          household: [kim, dana],
        ),
      );
      expect(x.inProgress(), isEmpty);
      x.watch(['s2e1']);
      expect(x.inProgress(), [('solo Kelp Street', 5, 12)]);
    });

    test('the list one began comes before another that waits', () {
      final x = _Show(watches: _twoSeasons(), since: _day, together: true);
      x.watch(['s1e1', 's1e2'], who: [kim, dana], day: '2026-12-11');
      final other = newMediaId();
      x.ops.apply(
        (s) => [
          runChange(
            other,
            values: {
              'list': x.list,
              'person': kim,
              'queue': 'Solo',
              'scope': 'all',
              'since': '2026-12-15',
            },
          ),
          queueAddChange(s, kim, 'Solo', other, kind: 'run'),
        ],
      );
      expect(x.inProgress(), [('together Kelp Street', 2, 12)]);
    });
  });

  test('Not watched takes back this time only', () {
    final all = {..._twoSeasons(), ..._seen(kim, 3, 1, 4, '2020-03-01')};
    final x = _Show(watches: all, since: _day);
    x.ops.apply(
      (s) => finishChanges(s, x.show, person: kim, date: '2020-03-01'),
    );
    x.watch(['s1e1']);
    x.ops.apply(
      (s) => unwatchChanges(
        s,
        x.show,
        people: [kim],
        episodes: ['s1e1'],
        since: x.pass()!.dayOf('s1e1'),
      ),
    );
    expect(x.pass()!.watched, 0);
    expect(x.e.watched[kim], 12);
    expect(x.e.playthroughs.single.finished, '2020-03-01');
  });

  test('Not watched on the last episode opens it again', () {
    final all = {..._twoSeasons(), ..._seen(kim, 3, 1, 4, '2020-03-01')};
    final x = _Show(watches: all, since: _day);
    x.ops.apply(
      (s) => finishChanges(s, x.show, person: kim, date: '2020-03-01'),
    );
    x.watch([
      for (var s = 1; s <= 3; s++)
        for (var n = 1; n <= 4; n++) 's${s}e$n',
    ]);
    expect(x.e.playthroughs, hasLength(1));
    final since = x.s.countedFrom(x.e, kim, 's3e4');
    expect(since, _day, reason: 'over, but still counted from the day');
    x.ops.apply(
      (s) => unwatchChanges(
        s,
        x.show,
        people: [kim],
        episodes: ['s3e4'],
        since: since,
      ),
    );
    expect(x.pass()!.watched, 11);
    expect(x.e.watched[kim], 12);
    expect(x.e.playthroughs.single.finished, '2020-03-01');
  });

  test('what is taken back is from the way through it now', () {
    // Season 3 isn't in the list, which counts from a day as a whole.
    final all = {..._twoSeasons(), ..._seen(kim, 3, 1, 4, '2020-03-01')};
    final x = _Show(watches: all, since: _day);
    x.ops.apply(
      (s) => [
        listChange(
          x.list,
          members: [
            {'entry': x.season[2], 'in': false},
          ],
        ),
      ],
    );
    x.watch(['s3e1']);
    expect(x.s.countedFrom(x.e, kim, 's3e1'), _day);
    expect(x.s.countedFrom(x.e, kim, 's3e2'), '2020-03-01');
    // An older run of the same list keeps what was watched in it.
    final y = _Show(watches: all, since: '2026-02-01');
    y.watch(['s1e1'], day: '2026-03-01');
    final both = newMediaId();
    y.ops.apply(
      (s) => [
        runChange(
          both,
          values: {
            'list': y.list,
            'people': [kim, dana],
            'queue': 'Together',
            'scope': 'all',
            'since': _day,
          },
        ),
        queueAddChange(
          s,
          kim,
          'Together',
          both,
          kind: 'run',
          household: [kim, dana],
        ),
      ],
    );
    y.watch([
      for (var s = 1; s <= 3; s++)
        for (var n = 1; n <= 4; n++) 's${s}e$n',
    ]);
    expect(y.s.countedFrom(y.e, kim, 's1e1'), _day);
  });

  test('its size is not known without the seasons before: still a part', () {
    final x = _Show(
      watches: {..._twoSeasons(), ..._seen(kim, 3, 1, 4, '2020-03-01')},
      seasonSince: {2: _day, 3: _day},
      first: 2,
    );
    expect(x.pass()!.whole, isFalse);
    x.watch([
      for (var s = 2; s <= 3; s++)
        for (var n = 1; n <= 4; n++) 's${s}e$n',
    ]);
    expect(x.pass(), isNull);
    expect(x.e.playthroughs, isEmpty);
  });

  testWidgets('all of it leaves out what comes before it, for a first time '
      'too', (tester) async {
    final x = _Show(
      watches: {..._twoSeasons(), ..._seen(kim, 3, 1, 4, '2020-03-01')},
      seasonSince: {2: _day, 3: _day},
      together: true,
    );
    x.watch(['s2e1'], who: [kim, dana]);
    await _pump(
      tester,
      (apply) => MediaEntryPage(
        state: x.s,
        entryId: x.show,
        person: kim,
        people: const {kim: 'Kim', dana: 'Dana'},
        onApply: apply,
        onOpenList: (_, {runId}) {},
        episodes: _Guide(),
      ),
      x.ops,
    );
    await tester.tap(find.text('Watched all of it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(x.e.watched[dana], 8, reason: 'not season 1');
    expect(x.e.playthroughs, isEmpty);
  });

  test('a season again beside the list, taken back: the last time', () {
    final x = _Show(
      watches: {..._twoSeasons(), ..._seen(kim, 3, 1, 4, '2020-03-01')},
      seasonSince: {2: _day},
    );
    x.ops.apply(
      (s) => finishChanges(s, x.show, person: kim, date: '2020-03-01'),
    );
    x.watch(['s3e1']);
    x.ops.apply(
      (s) => unwatchChanges(
        s,
        x.show,
        people: [kim],
        episodes: ['s3e1'],
        since: x.s.countedFrom(x.e, kim, 's3e1'),
      ),
    );
    expect(x.e.watched[kim], 12);
    expect(x.e.playthroughs, hasLength(1));
  });

  test('a finish from before, with no episodes, stays and stays the only '
      'one', () {
    final x = _Show(since: _day, together: true);
    x.ops.apply(
      (s) => finishChanges(s, x.show, person: kim, date: '2020-03-01'),
    );
    final all = [
      for (var s = 1; s <= 3; s++)
        for (var n = 1; n <= 4; n++) 's${s}e$n',
    ];
    x.watch(all, who: [kim, dana]);
    expect([
      for (final p in x.e.playthroughs) (p.who.single, p.finished),
    ], unorderedEquals([(kim, '2020-03-01'), (dana, _today)]));
    x.ops.apply(
      (s) => unwatchChanges(
        s,
        x.show,
        people: [kim],
        episodes: ['s3e4'],
        since: x.s.countedFrom(x.e, kim, 's3e4'),
      ),
    );
    expect(x.e.watched[kim], 11);
    expect(x.e.playthroughs, hasLength(2));
  });

  testWidgets('Watched up to here goes from where it starts, for each what is '
      'left', (tester) async {
    final x = _Show(
      watches: {..._twoSeasons(), ..._seen(kim, 3, 1, 4, '2020-03-01')},
      seasonSince: {2: _day},
      together: true,
    );
    x.watch(['s2e1'], day: '2026-12-12');
    await _pump(
      tester,
      (apply) => MediaEntryPage(
        state: x.s,
        entryId: x.show,
        person: kim,
        people: const {kim: 'Kim', dana: 'Dana'},
        onApply: apply,
        onOpenList: (_, {runId}) {},
        episodes: _Guide(),
      ),
      x.ops,
    );
    await tester.ensureVisible(find.text('E4').first);
    await tester.tap(find.text('E4').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-episode-up-to')));
    await tester.pumpAndSettle();
    // On the page and chosen in the dialog.
    expect(find.text('With Dana'), findsNWidgets(2));
    await captureUx(tester, 'again-up-to');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    List<String> seen(String person) => [
      for (final w in x.e.watches)
        if (w.person == person && w.day!.compareTo('2026-12-01') > 0)
          '${w.day} ${w.episode}',
    ]..sort();
    expect(seen(kim), [
      '2026-12-12 s2e1',
      for (var n = 2; n <= 4; n++) '$_today s2e$n',
    ]);
    expect(seen(dana), [for (var n = 1; n <= 4; n++) '$_today s2e$n']);
  });

  group('together, a first time for one of them', () {
    // Kim saw it all years ago; the shared list counts from December.
    _Show shared() => _Show(
      watches: {..._twoSeasons(), ..._seen(kim, 3, 1, 4, '2020-03-01')},
      together: true,
      since: '2026-12-01',
    );

    test('is In progress for both, with their evenings', () {
      final x = shared()..watch(['s1e1'], who: [kim, dana], day: '2026-12-05');
      for (final p in [kim, dana]) {
        expect(x.inProgress(p), [('together Kelp Street', 1, 12)], reason: p);
        expect(x.s.view(p).backlog('Solo'), isEmpty, reason: p);
      }
      x.watch(['s1e2'], who: [kim, dana], day: '2026-12-12');
      expect(x.inProgress(dana), [('together Kelp Street', 2, 12)]);
    });

    test('is their own once they go on alone, or were never in it', () {
      final x = shared()..watch(['s1e1'], who: [kim], day: '2026-12-05');
      expect(x.inProgress(dana), isEmpty);
      x.watch(['s1e1'], who: [dana], day: '2026-12-05');
      x.watch(['s1e2', 's1e3'], who: [dana], day: '2026-12-12');
      expect(x.inProgress(dana), [('solo Kelp Street', 3, 12)]);
      expect(x.inProgress(), [('together Kelp Street', 1, 12)]);
    });

    test('is their own when they follow on other evenings', () {
      final x = shared()
        ..watch(['s1e1', 's1e2', 's1e3'], who: [kim], day: '2026-12-05')
        ..watch(['s1e1', 's1e2'], who: [dana], day: '2026-12-12');
      expect(x.inProgress(dana), [('solo Kelp Street', 2, 12)]);
      x.ops.apply((s) => finishChanges(s, x.show, person: kim, date: _today));
      expect(x.e.playthroughsOf(dana), isEmpty);
      // One evening a day apart between two sources is one evening.
      final y = shared()
        ..watch(['s1e1'], who: [kim], day: '2026-12-05')
        ..watch(['s1e1'], who: [dana], day: '2026-12-06');
      expect(y.inProgress(dana), [('together Kelp Street', 1, 12)]);
    });

    test('stays their own once they stopped', () {
      final x = shared()
        ..watch(['s1e1'], who: [kim, dana], day: '2026-12-05')
        ..watch(['s1e2', 's1e3'], who: [dana], day: '2026-12-07');
      x.ops.today = '2027-03-20';
      x.watch(['s1e2'], who: [kim], day: '2027-03-20');
      x.ops.apply(
        (s) => finishChanges(s, x.show, person: kim, date: '2027-03-20'),
      );
      expect(x.e.playthroughsOf(dana), isEmpty);
    });

    test('Drop, by either, is for both', () {
      for (final p in [kim, dana]) {
        final x = shared()
          ..watch(['s1e1'], who: [kim, dana], day: '2026-12-05');
        x.ops.apply(
          (s) => dropChanges(
            s,
            x.show,
            person: p,
            date: _today,
            household: [kim, dana],
          ),
        );
        for (final q in [kim, dana]) {
          expect(x.inProgress(q), isEmpty, reason: '$p $q');
          expect(x.s.view(q).backlog('Solo'), isEmpty, reason: '$p $q');
          expect(
            x.s.view(q).backlog('Together'),
            hasLength(1),
            reason: '$p $q',
          );
        }
      }
    });
  });

  test('beside a first time only that one is a finish', () {
    final x = _Show(
      watches: {..._twoSeasons(), ..._seen(kim, 3, 1, 4, '2020-03-01')},
      since: _day,
      together: true,
    );
    final all = [
      for (var s = 1; s <= 3; s++)
        for (var n = 1; n <= 4; n++) 's${s}e$n',
    ];
    x.watch(all, day: '2026-12-13');
    x.watch(all, who: [kim, dana]);
    expect(x.e.playthroughs.single.who, [dana]);
  });

  testWidgets('all of it for each what is left: one ahead, one for the first '
      'time', (tester) async {
    final x = _Show(
      watches: {..._twoSeasons(), ..._seen(kim, 3, 1, 4, '2020-03-01')},
      since: _day,
      together: true,
    );
    x.watch(['s1e1', 's1e2'], who: [kim, dana], day: '2026-12-12');
    x.watch(['s1e3'], day: '2026-12-13');
    await _pump(
      tester,
      (apply) => MediaEntryPage(
        state: x.s,
        entryId: x.show,
        person: kim,
        people: const {kim: 'Kim', dana: 'Dana'},
        onApply: apply,
        onOpenList: (_, {runId}) {},
        episodes: _Guide(),
      ),
      x.ops,
    );
    await tester.tap(find.text('Watched all of it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(x.e.watched[dana], 12);
    expect(x.pass(), isNull);
    expect(x.line(), '3 of 4 · next: Kelp Street: The Film');
    expect(
      [
        for (final w in x.e.watches)
          if (w.person == kim && w.episode == 's1e3') w.day,
      ],
      ['2026-12-13', '2020-01-01'],
    );
  });

  testWidgets('together: all of it, also for the one who is behind; Not '
      'watched in the menu', (tester) async {
    final all = {
      ..._twoSeasons(),
      ..._seen(kim, 3, 1, 4, '2020-03-01'),
      ..._seen(dana, 1, 1, 4, '2020-01-01'),
    };
    final x = _Show(watches: all, since: _day, together: true);
    x.watch(['s1e1', 's1e2'], who: [kim, dana]);
    x.watch(['s1e3']);
    await _pump(
      tester,
      (apply) => MediaEntryPage(
        state: x.s,
        entryId: x.show,
        person: kim,
        people: const {kim: 'Kim', dana: 'Dana'},
        onApply: apply,
        onOpenList: (_, {runId}) {},
        episodes: _Guide(),
      ),
      x.ops,
    );
    await tester.ensureVisible(find.text('E3'));
    await tester.tap(find.text('E3'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-episode-not')));
    await tester.pumpAndSettle();
    expect(x.pass()!.watched, 2);
    expect(x.e.watched[kim], 12);
    x.watch(['s1e3']);
    await tester.ensureVisible(find.text('Watched all of it'));
    await tester.tap(find.text('Watched all of it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(x.pass(), isNull);
    expect(x.e.watched[dana], 12);
    expect(x.inProgress(dana), isEmpty);
  });

  // What one person's tap stores, and for whom (review of rc.20).
  group('a tap leaves alone', () {
    final whole = {..._twoSeasons(), ..._seen(kim, 3, 1, 4, '2020-03-01')};
    Future<List<String>> open(
      WidgetTester tester,
      _Show x, {
      bool list = false,
    }) async {
      final labels = <String>[];
      await _pump(tester, (apply) {
        Future<void> onApply(
          String label,
          List<MediaChange> Function(MediaState) plan,
        ) {
          labels.add(label);
          return apply(label, plan);
        }

        return list
            ? MediaListPage(
                state: x.s,
                listId: x.list,
                person: kim,
                people: const {kim: 'Kim', dana: 'Dana'},
                onApply: onApply,
                onOpenEntry: (_, {section}) {},
                episodes: _Guide(),
              )
            : MediaEntryPage(
                state: x.s,
                entryId: x.show,
                person: kim,
                people: const {kim: 'Kim', dana: 'Dana'},
                onApply: onApply,
                onOpenList: (_, {runId}) {},
                episodes: _Guide(),
              );
      }, x.ops);
      return labels;
    }

    Future<void> tap(WidgetTester tester, Finder what) async {
      await tester.ensureVisible(what);
      await tester.pumpAndSettle();
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    List<String> lately(_Show x, String person) => [
      for (final w in x.e.watches)
        if (w.person == person && (w.day ?? '').compareTo('2026-12-01') >= 0)
          '${w.day!.substring(5)} ${w.episode}',
    ]..sort();

    testWidgets('the earlier viewing, once the list is gone', (tester) async {
      final x = _Show(watches: whole, since: _day);
      x.ops.apply(
        (s) => finishChanges(s, x.show, person: kim, date: '2020-03-01'),
      );
      x.watch(['s1e1', 's1e2']);
      x.ops.apply((s) => runDeleteChanges(s, s.runs.single));
      await open(tester, x);
      await tap(tester, find.textContaining('Season 1').last);
      await tap(tester, find.text('E2').first);
      await tap(tester, find.byKey(const ValueKey('media-episode-not')));
      expect(lately(x, kim), ['12-16 s1e1']);
      expect(x.e.watched[kim], 12);
      expect(x.e.playthroughs.single.finished, '2020-03-01');
    });

    testWidgets('the earlier times of an episode that stands alone', (
      tester,
    ) async {
      final ops = MediaOps(today: _today);
      final id = ops.add(
        'Tidewater S1E1',
        type: 'Episode',
        auto: {
          'ids': {'tmdb': 'tv/77/season/1/episode/1'},
          'watches': {
            mediaWatchKey(kim, '2015-01-01', null): true,
            mediaWatchKey(kim, '2020-01-01', null): true,
          },
        },
      );
      final list = newMediaId(), run = newMediaId();
      ops.apply(
        (s) => [
          listChange(
            list,
            values: {'name': 'Picks', 'kind': 'Other'},
            members: [
              {'entry': id, 'in': true},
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
              'person': kim,
              'queue': 'Solo',
              'scope': 'all',
              'since': _day,
            },
          ),
          queueAddChange(s, kim, 'Solo', run, kind: 'run'),
        ],
      );
      await _pump(
        tester,
        (apply) => MediaListPage(
          state: ops.state,
          listId: list,
          person: kim,
          people: const {kim: 'Kim', dana: 'Dana'},
          onApply: apply,
          onOpenEntry: (_, {section}) {},
          episodes: _Guide(),
        ),
        ops,
      );
      List<String?> days() => [
        for (final w in ops.state.entries[id]!.watches) w.day,
      ];
      Future<void> choose(String key) async {
        await tap(tester, find.text('Tidewater S1E1'));
        await tap(tester, find.byKey(ValueKey(key)));
      }

      await choose('media-episode-today');
      expect(days(), [_today, '2020-01-01', '2015-01-01']);
      await choose('media-episode-not');
      expect(days(), ['2020-01-01', '2015-01-01']);
      // Not seen this time: the menu says 2020, so that one goes.
      await choose('media-episode-not');
      expect(days(), ['2015-01-01']);
    });

    for (final drop in [true, false]) {
      test('the other one on their own way through: '
          '${drop ? 'Drop' : 'Finish'}', () {
        final x = _Show(
          watches: {
            ...whole,
            ..._seen(dana, 1, 1, 4, '2026-12-01'),
            ..._seen(dana, 2, 1, 1, '2026-12-05'),
          },
          since: _day,
          together: true,
        );
        x.watch(['s1e1']);
        final own = x.inProgress(dana);
        expect(own, [('solo Kelp Street', 5, 12)]);
        x.ops.apply(
          (s) => drop
              ? dropChanges(
                  s,
                  x.show,
                  person: kim,
                  date: _today,
                  household: [kim, dana],
                )
              : finishChanges(
                  s,
                  x.show,
                  person: kim,
                  date: _today,
                  playthroughId: s.watchingOf(s.entries[x.show]!, kim)!.id,
                ),
        );
        expect(x.e.playthroughs.single.who, [kim]);
        expect(x.inProgress(dana), own);
        expect(x.inProgress(), isEmpty);
      });
    }

    test('nobody who is in it: Drop is for both', () {
      final x = _Show(
        watches: {
          ...whole,
          for (final s in [1, 2, 3]) ..._seen(dana, s, 1, 4, '2020-03-01'),
        },
        since: _day,
        together: true,
      );
      x.watch(['s1e1'], who: [kim, dana]);
      x.ops.apply(
        (s) => dropChanges(
          s,
          x.show,
          person: kim,
          date: _today,
          household: [kim, dana],
        ),
      );
      expect(x.e.playthroughs.single.who, [kim, dana]);
      expect(x.inProgress(dana), isEmpty);
    });

    testWidgets('the other person, unless Watched all of it is with them', (
      tester,
    ) async {
      final x = _Show(
        watches: {...whole, ..._seen(dana, 1, 1, 4, '2020-01-01')},
        since: _day,
        together: true,
      );
      final labels = await open(tester, x);
      final all = find.text('Watched all of it');
      await tap(tester, all);
      await tap(tester, find.text('Cancel'));
      expect(lately(x, kim) + lately(x, dana), isEmpty);
      await tap(tester, all);
      await tap(tester, find.text('Just me'));
      await tap(tester, find.text('Save'));
      expect(labels, ['Watched all of Kelp Street']);
      expect(lately(x, kim), hasLength(12));
      expect(lately(x, dana), isEmpty);
    });

    // Saved as it opens: With Dana is chosen.
    testWidgets('nobody unnamed: Watched all of it with Dana', (tester) async {
      final x = _Show(watches: whole, since: _day, together: true);
      final labels = await open(tester, x);
      await tap(tester, find.text('Watched all of it'));
      await tap(tester, find.text('Save'));
      expect(labels, ['Watched all of Kelp Street with Dana']);
      expect(lately(x, dana), hasLength(12));
    });

    for (final all in [false, true]) {
      testWidgets('nobody it is said for, who saw it alone lately: '
          '${all ? 'all of it' : 'up to here'}', (tester) async {
        final x = _Show(
          watches: {...whole, ..._seen(dana, 1, 1, 4, '2026-12-01')},
          since: _day,
          together: true,
        );
        await open(tester, x);
        if (all) {
          await tap(tester, find.text('Watched all of it'));
        } else {
          await tap(tester, find.text('E4').first);
          await tap(tester, find.byKey(const ValueKey('media-episode-up-to')));
        }
        await tap(tester, find.text('Save'));
        expect(
          lately(x, dana),
          containsAll([for (var n = 1; n <= 4; n++) '12-16 s1e$n']),
        );
        expect(x.line(), startsWith(all ? '3 of 4' : '1 of 4'));
      });
    }

    for (final all in [false, true]) {
      testWidgets('nobody it is said for, whose own list counts them: '
          '${all ? 'all of it' : 'up to here'}', (tester) async {
        final x = _Show(
          watches: {
            ...whole,
            for (final s in [1, 2, 3]) ..._seen(dana, s, 1, 4, '2020-03-01'),
          },
          since: _day,
          together: true,
        );
        final solo = newMediaId();
        x.ops.apply(
          (s) => [
            runChange(
              solo,
              values: {
                'list': x.list,
                'person': dana,
                'queue': 'Solo',
                'scope': 'all',
                'since': '2026-11-20',
              },
            ),
            queueAddChange(
              s,
              dana,
              'Solo',
              solo,
              kind: 'run',
              household: [kim, dana],
            ),
          ],
        );
        x.ops.apply(
          (s) => watchChanges(
            s,
            x.show,
            person: dana,
            episodes: [for (var n = 1; n <= 4; n++) 's1e$n'],
            day: '2026-12-01',
          ),
        );
        expect(x.pass(dana)!.people, [dana]);
        await open(tester, x);
        if (all) {
          await tap(tester, find.text('Watched all of it'));
        } else {
          await tap(tester, find.text('E4').first);
          await tap(tester, find.byKey(const ValueKey('media-episode-up-to')));
        }
        await tap(tester, find.text('Save'));
        expect(
          lately(x, dana),
          containsAll([for (var n = 1; n <= 4; n++) '12-16 s1e$n']),
        );
        expect(lately(x, dana), hasLength(all ? 16 : 8));
      });
    }

    testWidgets('what the one ahead has seen: up to here on the list', (
      tester,
    ) async {
      final x = _Show(watches: whole, since: _day, together: true);
      x.watch(['s2e1'], day: '2026-12-12');
      await open(tester, x, list: true);
      await tap(tester, find.byIcon(Icons.expand_more).at(1));
      await tap(tester, find.text('E3').first);
      await tap(tester, find.byKey(const ValueKey('media-episode-up-to')));
      await tap(tester, find.text('Save'));
      expect(lately(x, kim), ['12-12 s2e1', '12-16 s2e2', '12-16 s2e3']);
      expect(lately(x, dana), ['12-16 s2e1', '12-16 s2e2', '12-16 s2e3']);
    });

    testWidgets('nobody: a finished show with a new season, again together', (
      tester,
    ) async {
      final x = _Show(
        watches: {..._twoSeasons(), ..._seen(kim, 3, 1, 3, '2020-03-01')},
        together: true,
      );
      x.watch(['s3e4'], day: '2026-06-01');
      expect(x.e.playthroughs.single.who, [kim]);
      x.ops.apply(
        (s) => [
          runChange(x.run, values: {'since': _day}),
        ],
      );
      x.ops.apply(
        (s) => [
          ?autoEntryChange(
            s,
            x.show,
            source: 'example',
            auto: {'episodes': 16},
          ),
        ],
      );
      final labels = await open(tester, x);
      expect(find.text('With Dana'), findsOneWidget);
      await tap(tester, find.text('Watched S1E1'));
      expect(labels.last, 'Watched Kelp Street S1E1 with Dana');
      expect(lately(x, kim), ['12-16 s1e1']);
      expect(lately(x, dana), ['12-16 s1e1']);
      expect(x.e.playthroughs.first.finished, '2026-06-01');
    });

    testWidgets('a finished show with a new season, again alone: just me', (
      tester,
    ) async {
      final x = _Show(
        watches: {
          for (final p in [kim, dana]) ...{
            ..._seen(p, 1, 1, 4, '2020-01-01'),
            ..._seen(p, 2, 1, 4, '2020-02-01'),
            ..._seen(p, 3, 1, 3, '2020-03-01'),
          },
        },
      );
      x.watch(['s3e4'], day: '2026-06-01', who: [kim, dana]);
      expect(x.e.playthroughs.single.who, [kim, dana]);
      x.ops.apply(
        (s) => [
          runChange(x.run, values: {'since': _day}),
        ],
      );
      x.ops.apply(
        (s) => [
          ?autoEntryChange(
            s,
            x.show,
            source: 'example',
            auto: {'episodes': 16},
          ),
        ],
      );
      final labels = await open(tester, x);
      expect(find.text('Just me'), findsOneWidget);
      expect(find.text('With Dana'), findsNothing);
      await tap(tester, find.text('Watched S1E1'));
      expect(labels.last, 'Watched Kelp Street S1E1');
      expect(lately(x, kim), ['12-16 s1e1']);
      expect(lately(x, dana), isEmpty);
    });

    /// Finished by its last episode in June, then a new season; the list has it
    /// watched again since.
    _Show cameBack({
      required bool together,
      List<String> who = const [kim],
      bool danaSaw = false,
    }) {
      final x = _Show(
        watches: {
          for (final p in [kim, if (danaSaw) dana]) ...{
            ..._seen(p, 1, 1, 4, '2020-01-01'),
            ..._seen(p, 2, 1, 4, '2020-02-01'),
            ..._seen(p, 3, 1, 3, '2020-03-01'),
          },
        },
        together: together,
      );
      x.watch(['s3e4'], day: '2026-06-01', who: who);
      x.ops.apply(
        (s) => [
          runChange(x.run, values: {'since': _day}),
        ],
      );
      x.ops.apply(
        (s) => [
          ?autoEntryChange(
            s,
            x.show,
            source: 'example',
            auto: {'episodes': 16},
          ),
        ],
      );
      return x;
    }

    List<(String, String?, int)> plays(_Show x) => [
      for (final p in x.e.playthroughs) (p.state, p.finished, p.who.length),
    ];

    for (final together in [false, true]) {
      for (final finish in [false, true]) {
        testWidgets('an earlier finish, ${finish ? 'Finish' : 'Drop'} after a '
            'new season, ${together ? 'together' : 'alone'}', (tester) async {
          final x = cameBack(together: together, danaSaw: true);
          await open(tester, x);
          await tap(tester, find.text('Watched S1E1'));
          final now = x.s.view(kim).inProgress.single;
          expect(now.rows, hasLength(1));
          expect(
            now.company,
            together ? MediaCompany.together : MediaCompany.solo,
          );
          if (finish) {
            await tap(tester, find.byKey(const ValueKey('media-entry-finish')));
            await tap(tester, find.byKey(const ValueKey('media-verdict-none')));
          } else {
            await tap(tester, find.byKey(const ValueKey('media-entry-drop')));
          }
          expect(plays(x), [
            ('finished', '2026-06-01', 1),
            (finish ? 'finished' : 'dropped', _today, together ? 2 : 1),
          ]);
          expect(
            [for (final r in x.s.view(kim).finished) r.playthrough.finished],
            [if (finish) _today, '2026-06-01'],
          );
          expect(x.s.view(kim).inProgress, isEmpty);
          expect([
            for (final q in mediaQueues) ...x.s.view(kim).backlog(q),
          ], hasLength(1));
          // One more season says nothing new about either.
          x.ops.apply(
            (s) => [
              ?autoEntryChange(
                s,
                x.show,
                source: 'example',
                auto: {'episodes': 20},
              ),
            ],
          );
          expect(plays(x).first, ('finished', '2026-06-01', 1));
        });
      }
    }

    testWidgets("the other one's: finished together, dropped again alone", (
      tester,
    ) async {
      final x = cameBack(together: false, who: [kim, dana], danaSaw: true);
      await open(tester, x);
      await tap(tester, find.text('Watched S1E1'));
      await tap(tester, find.byKey(const ValueKey('media-entry-drop')));
      expect(x.s.view(kim).finished.single.playthrough.finished, '2026-06-01');
      expect(x.s.view(kim).dropped, hasLength(1));
      expect(x.s.view(dana).dropped, isEmpty);
      // She goes on with the new season, and it finishes for her.
      final hers = x.e.activeOf(dana)!;
      expect(hers.who, [dana]);
      expect(hers.finished, '2026-06-01');
      x.ops.apply(
        (s) => watchChanges(
          s,
          x.show,
          person: dana,
          episodes: [for (var n = 1; n <= 4; n++) 's4e$n'],
          day: _today,
        ),
      );
      expect(x.s.view(dana).finished.single.playthrough.finished, _today);
    });

    testWidgets('no finish of its own: again today, of a show only a source '
        'recorded, and Not watched', (tester) async {
      final x = _Show(watches: whole);
      x.ops.apply((s) => runDeleteChanges(s, s.runs.single));
      await open(tester, x);
      await tap(tester, find.textContaining('Season 1').last);
      await tap(tester, find.text('E2'));
      await tap(tester, find.byKey(const ValueKey('media-episode-today')));
      expect(lately(x, kim), ['12-16 s1e2']);
      expect(x.e.playthroughs, isEmpty, reason: 'seen whole before');
      await tap(tester, find.text('E2'));
      await tap(tester, find.byKey(const ValueKey('media-episode-not')));
      expect(lately(x, kim), isEmpty);
      expect(x.e.playthroughs, isEmpty);
      expect(x.e.watched[kim], 12);
    });

    testWidgets('no finish on a day taken back: the last one was yesterday', (
      tester,
    ) async {
      final x = _Show(
        watches: {..._twoSeasons(), ..._seen(kim, 3, 1, 3, '2020-03-01')},
      );
      x.ops.apply((s) => runDeleteChanges(s, s.runs.single));
      await open(tester, x);
      await tap(tester, find.text('Watched S3E4'));
      expect(plays(x), [('finished', _today, 1)]);
      if (find.text('E4').evaluate().isEmpty) {
        await tap(tester, find.textContaining('Season 3').last);
      }
      await tap(tester, find.text('E4'));
      await tap(tester, find.byKey(const ValueKey('media-episode-day')));
      await tap(tester, find.text('Save'));
      await tap(tester, find.text('E4'));
      await tap(tester, find.byKey(const ValueKey('media-episode-not')));
      expect(lately(x, kim), ['12-15 s3e4']);
      expect(plays(x), [('finished', '2026-12-15', 1)]);
    });

    test('nobody who sees it whole for the first time beside a finish that '
        'came back', () {
      final x = cameBack(together: true);
      for (var s = 1; s <= 4; s++) {
        for (var n = 1; n <= 4; n++) {
          x.watch(['s${s}e$n'], who: [kim, dana]);
        }
      }
      for (final p in [kim, dana]) {
        expect(x.s.view(p).finished.single.playthrough.finished, _today);
      }
    });

    testWidgets("nobody's part: all of it with Dana, a season only Kim had "
        'seen before', (tester) async {
      final x = _Show(
        watches: {
          ...whole,
          ..._seen(dana, 1, 1, 4, '2020-03-01'),
          ..._seen(dana, 2, 1, 4, '2020-03-01'),
        },
        together: true,
        // Season 3 counts whenever it was watched.
        seasonSince: {1: _day, 2: _day},
      );
      await open(tester, x);
      await tap(tester, find.text('Watched all of it'));
      await tap(tester, find.text('Save'));
      expect(lately(x, kim), hasLength(8));
      expect(lately(x, dana), hasLength(12));
    });

    testWidgets('a part that counts from tomorrow: all of it today', (
      tester,
    ) async {
      final x = _Show(
        watches: whole,
        together: true,
        seasonSince: {1: _day, 2: '2026-12-17', 3: _day},
      );
      await open(tester, x);
      await tap(tester, find.text('Watched all of it'));
      await tap(tester, find.text('Save'));
      for (final p in [kim, dana]) {
        expect(
          lately(x, p).where((w) => w.contains('s2')),
          isEmpty,
          reason: 'season 2 is for tomorrow',
        );
        expect(lately(x, p), hasLength(8));
      }
    });

    testWidgets('nobody: up to here with Dana, from a list of Kim alone', (
      tester,
    ) async {
      final x = _Show(
        watches: {
          ...whole,
          for (final s in [1, 2, 3]) ..._seen(dana, s, 1, 4, '2020-03-01'),
        },
        since: _day,
      );
      // Hers counts from later: nothing before that says it for this one.
      final hers = newMediaId();
      x.ops.apply(
        (s) => [
          runChange(
            hers,
            values: {
              'list': x.list,
              'person': dana,
              'queue': 'Solo',
              'scope': 'all',
              'since': '2026-11-20',
            },
          ),
          queueAddChange(s, dana, 'Solo', hers, kind: 'run'),
        ],
      );
      x.ops.apply(
        (s) => watchChanges(
          s,
          x.show,
          person: dana,
          episodes: [for (var n = 1; n <= 4; n++) 's1e$n'],
          day: '2026-12-01',
        ),
      );
      await open(tester, x);
      await tap(tester, find.text('E4').first);
      await tap(tester, find.byKey(const ValueKey('media-episode-up-to')));
      await tap(tester, find.text('With Dana').last);
      await tap(tester, find.text('Save'));
      for (final p in [kim, dana]) {
        expect(
          lately(x, p),
          containsAll([for (var n = 1; n <= 4; n++) '12-16 s1e$n']),
        );
      }
    });

    testWidgets('what the one ahead has seen: up to here without a list', (
      tester,
    ) async {
      final x = _Show(watches: _seen(kim, 1, 1, 2, '2026-12-14'));
      await open(tester, x);
      await tap(tester, find.text('E4').first);
      await tap(tester, find.byKey(const ValueKey('media-episode-up-to')));
      await tap(tester, find.text('With Dana').last);
      await tap(tester, find.text('Today'));
      await tap(tester, find.text('Save'));
      expect(lately(x, kim), [
        '12-14 s1e1',
        '12-14 s1e2',
        '12-16 s1e3',
        '12-16 s1e4',
      ]);
      expect(lately(x, dana), [for (var n = 1; n <= 4; n++) '12-16 s1e$n']);
    });
  });

  testWidgets('its page goes on from there and counts it', (tester) async {
    final x = _Show(watches: _twoSeasons(), seasonSince: {2: _day});
    await _pump(
      tester,
      (apply) => MediaEntryPage(
        state: x.s,
        entryId: x.show,
        person: kim,
        people: const {kim: 'Kim', dana: 'Dana'},
        onApply: apply,
        onOpenList: (_, {runId}) {},
        episodes: _Guide(),
      ),
      x.ops,
    );
    expect(find.text('Watched S2E1'), findsOneWidget);
    expect(find.text('0 of 8 episodes'), findsOneWidget);
    expect(find.text('from Season 2, since Dec 10'), findsOneWidget);
    expect(find.text('8 of 12'), findsOneWidget);
    expect(find.byKey(const ValueKey('media-entry-plan-replay')), findsNothing);
    await captureUx(tester, 'again-page-start');
    await tester.tap(find.text('Watched S2E1'));
    await tester.pumpAndSettle();
    expect(find.text('Watching now'), findsOneWidget);
    expect(find.text('1 of 8 episodes'), findsOneWidget);
    expect(find.text('Watched S2E2'), findsOneWidget);
    await captureUx(tester, 'again-page');
    // All of it: what is left of this time, today.
    await tester.tap(find.text('Watched all of it'));
    await tester.pumpAndSettle();
    expect(x.pass(), isNull);
    expect(x.e.watchedAllBy(kim), isTrue);
    expect(x.s.runDone(x.s.runs.single, x.s.entries[x.season[1]]!), isTrue);
  });

  testWidgets('In progress and its list in the backlog', (tester) async {
    final x = _Show(watches: _twoSeasons(), seasonSince: {2: _day});
    x.watch(['s2e1']);
    final state = GlobalKey<MediaPageState>();
    await _pump(
      tester,
      (apply) => Scaffold(
        body: MediaPage(
          key: state,
          state: x.s,
          today: () => _today,
          person: kim,
          people: const {kim: 'Kim', dana: 'Dana'},
          userName: 'Kim',
          onApply: apply,
          episodes: _Guide(),
        ),
      ),
      x.ops,
    );
    Future<void> choose(String key) async {
      await tester.tap(find.byKey(const ValueKey('media-filter')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    await choose('media-kind-shows');
    expect(find.text('1 of 8 · watched Dec 16'), findsOneWidget);
    await captureUx(tester, 'again-in-progress');
    await choose('media-view-backlog-solo');
    expect(find.text('1 of 4 in Season 2 · 1 of 4 titles'), findsOneWidget);
    await captureUx(tester, 'again-backlog');
  });

  testWidgets('a new search, filter or view starts at the top; selecting does '
      'not', (tester) async {
    final ops = MediaOps(today: _today);
    for (var n = 1; n <= 40; n++) {
      final id = ops.add('Lantern Road $n', auto: {'metacritic': 50 + n});
      ops.apply((s) => queueEntryChanges(s, kim, 'Solo', id));
    }
    final state = GlobalKey<MediaPageState>();
    await _pump(
      tester,
      (apply) => Scaffold(
        body: MediaPage(
          key: state,
          state: ops.state,
          today: () => _today,
          person: kim,
          people: const {kim: 'Kim', dana: 'Dana'},
          userName: 'Kim',
          onApply: apply,
        ),
      ),
      ops,
    );
    double offset() => tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byKey(const ValueKey('media-rows')),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position
        .pixels;
    Future<void> down() async {
      await tester.drag(
        find.byKey(const ValueKey('media-rows')),
        const Offset(0, -900),
      );
      await tester.pumpAndSettle();
      expect(offset(), greaterThan(500));
    }

    Future<void> choose(String key) async {
      await tester.tap(find.byKey(const ValueKey('media-filter')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    await choose('media-view-backlog-solo');
    await down();
    await tester.enterText(find.byKey(const ValueKey('media-search')), 'road');
    await tester.pumpAndSettle();
    expect(offset(), 0);
    await down();
    await tester.tap(find.byKey(const ValueKey('media-search-close')));
    await tester.pumpAndSettle();
    expect(offset(), 0);
    await down();
    await choose('media-filter-notOwned');
    expect(offset(), 0);
    await down();
    final at = offset();
    await tester.longPress(
      find.textContaining('Lantern Road').hitTestable().at(2),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(offset(), at);
  });
}
