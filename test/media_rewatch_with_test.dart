import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_episode_guide.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// A viewing planned with someone begins for both with the first episode marked
// for both, and a season's own page follows its show's viewing (design/media.md
// §3 "A viewing planned with someone", "What a viewing counts"). Invented
// household (Kim, Dana) and titles.

const _today = '2026-12-16';

List<String> _eps(int season, [int from = 1, int to = 4]) => [
  for (var n = from; n <= to; n++) 's${season}e$n',
];
final _all = [..._eps(1), ..._eps(2), ..._eps(3)];

Map<String, Object?> _seen(String person, Iterable<String> x, String? day) => {
  for (final e in x) mediaWatchKey(person, day, e): true,
};

/// Harbor Lights, three seasons of 4, each an entry too.
class _Show {
  _Show({Map<String, Object?> before = const {}}) {
    show = ops.add(
      'Harbor Lights',
      type: 'Show',
      auto: {
        'episodes': 12,
        'released': '2015-10-04',
        'ids': {'tmdb': 'tv:52'},
        if (before.isNotEmpty) 'watches': before,
      },
    );
    season = [
      for (var n = 1; n <= 3; n++)
        ops.add(
          'Harbor Lights: Season $n',
          type: 'Season',
          auto: {
            'episodes': 4,
            'ids': {'tmdb': 'tv/52/season/$n'},
          },
        ),
    ];
  }

  /// Both finished it together in November.
  factory _Show.finished() {
    final x = _Show();
    x.ops.apply(
      (s) => startChanges(
        s,
        x.show,
        person: kim,
        who: [kim, dana],
        started: '2026-11-01',
      ),
    );
    x
      ..watch(_eps(1), '2026-11-01')
      ..watch(_eps(2), '2026-11-03')
      ..watch(_eps(3), '2026-11-05');
    return x;
  }
  final ops = MediaOps(today: _today);
  late final String show;
  late final List<String> season;

  MediaState get s => ops.state;
  MediaEntry get e => s.entries[show]!;
  MediaEntry part(int n) => s.entries[season[n - 1]]!;

  void plan(List<String> who, [String person = kim, String? entry]) => ops
      .apply((s) => [planChange(s, entry ?? show, person: person, who: who)]);

  void start(String day, [List<String> who = const [kim, dana]]) => ops.apply(
    (s) => startChanges(s, show, person: who.first, who: who, started: day),
  );

  void watch(
    List<String> episodes,
    String? day, [
    List<String> who = const [kim, dana],
    String? entry,
  ]) => ops.apply(
    (s) => watchChanges(
      s,
      entry ?? show,
      person: who.first,
      who: who,
      episodes: episodes,
      day: day,
    ),
  );

  int? count([String person = kim, MediaEntry? of]) =>
      s.watchedNow(of ?? e, person)?.watched;
  List<(String, String?, String?, int)> plays([MediaEntry? of]) => [
    for (final p in (of ?? e).playthroughs)
      (p.state, p.started, p.finished, p.everyone.length),
  ];

  /// The days [person] watched [episode].
  List<String?> days(String episode, [String person = kim]) => [
    for (final w in e.watches)
      if (w.person == person && w.episode == episode) w.day,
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

/// The page of the show, or of season [season]; gives what its notices said.
Future<List<String>> _page(
  WidgetTester tester,
  _Show x, {
  int? season,
  String person = kim,
}) async {
  tester.view.physicalSize = Size(390, uxVariant.contains('200') ? 2800 : 1300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final notices = <String>[];
  await tester.pumpWidget(const SizedBox());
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
            entryId: season == null ? x.show : x.season[season - 1],
            person: person,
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

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

Finder _key(String k) => find.byKey(ValueKey(k));
Finder _text(String t) => find.textContaining(t, findRichText: true);

/// A choice of the menu of episode [name] ([of]: its season, opened first).
Future<void> _menu(
  WidgetTester tester,
  String name,
  String choice, {
  int? of,
}) async {
  if (of != null) {
    await _tap(
      tester,
      find.textContaining(RegExp('^Season $of'), findRichText: true),
    );
  }
  await _tap(tester, _text(name));
  await _tap(tester, _key('media-episode-$choice'));
}

void main() => registerMediaRewatchWithTests();

/// Also run in the native window (integration_test/).
void registerMediaRewatchWithTests() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  testWidgets('a rewatch planned with someone: the first episode marked is '
      'recorded for both and starts it for both', (tester) async {
    final x = _Show.finished()..plan([kim, dana]);
    final notices = await _page(tester, x);
    await captureUx(tester, 'rewatch-with-planned');
    await _menu(tester, 'E1 The Tide', 'today', of: 1);
    await captureUx(tester, 'rewatch-with-started');
    expect(notices, ['Watched Harbor Lights S1E1 with Dana']);
    for (final p in [kim, dana]) {
      expect(x.days('s1e1', p), [_today, '2026-11-01']);
      expect(x.count(p), 1);
    }
    expect(x.plays(), [
      ('finished', '2026-11-01', '2026-11-05', 2),
      ('inProgress', _today, null, 2),
    ]);
    expect(find.text('1 of 12 episodes'), findsOneWidget);
    expect(find.text('Watched S1E2'), findsOneWidget);
    await _page(tester, x, person: dana);
    expect(find.text('1 of 12 episodes'), findsOneWidget);
    expect(find.text('Watched S1E2'), findsOneWidget);
  });

  testWidgets('the season page starts it too, and follows it', (tester) async {
    final x = _Show.finished()..plan([kim, dana]);
    final notices = await _page(tester, x, season: 1);
    await _menu(tester, 'E1 The Tide', 'today', of: 1);
    await captureUx(tester, 'rewatch-with-season');
    expect(notices, ['Watched Harbor Lights S1E1 with Dana']);
    expect(x.plays().last, ('inProgress', _today, null, 2));
    expect((x.count(), x.count(dana)), (1, 1));
    expect(find.text('1 of 4 episodes'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked), findsNWidgets(3));
    await _tap(tester, find.text('Watched S1E2'));
    expect(notices.last, 'Watched Harbor Lights S1E2 with Dana');
    expect((x.count(), x.count(dana)), (2, 2));
    expect(find.text('2 of 4 episodes'), findsOneWidget);
    await _page(tester, x, season: 2);
    await captureUx(tester, 'rewatch-with-season-2');
    expect(find.byIcon(Icons.check_circle), findsNothing);
    expect(find.text('Watched S2E1'), findsOneWidget);
  });

  testWidgets('Just me: recorded for her alone, the plan waits', (
    tester,
  ) async {
    final x = _Show.finished()..plan([kim, dana]);
    await _page(tester, x);
    await _menu(tester, 'E1 The Tide', 'day', of: 1);
    await _tap(tester, find.text('Today'));
    await _tap(tester, find.text('Just me'));
    await _tap(tester, find.text('Save'));
    expect(x.days('s1e1'), [_today, '2026-11-01']);
    expect(x.days('s1e1', dana), ['2026-11-01']);
    expect(x.plays().last.$1, 'planned');
  });

  for (final season in [null, 1]) {
    testWidgets('planned alone: hers only, from ${season ?? 'the show'}', (
      tester,
    ) async {
      final x = _Show.finished()..plan([kim]);
      final notices = await _page(tester, x, season: season);
      await _menu(tester, 'E1 The Tide', 'today', of: 1);
      expect(notices, ['Watched Harbor Lights S1E1']);
      expect(x.days('s1e1', dana), ['2026-11-01']);
      expect(x.plays().last, ('inProgress', _today, null, 1));
      expect((x.count(), x.count(dana)), (1, 12));
      expect(find.text('Watched S1E2'), findsOneWidget);
    });
  }

  testWidgets('it starts whoever of them marks it, also who has not seen it', (
    tester,
  ) async {
    final x = _Show(before: _seen(kim, _all, '2020-01-01'))..plan([kim, dana]);
    await _page(tester, x, person: dana);
    await _tap(tester, find.text('Watched S1E1'));
    expect(x.plays().single, ('inProgress', _today, null, 2));
    expect((x.count(), x.count(dana)), (1, 1));
    expect(x.days('s1e1'), [_today, '2020-01-01']);
  });

  testWidgets('a first viewing planned with someone begins the same', (
    tester,
  ) async {
    final x = _Show()..plan([kim, dana]);
    await _page(tester, x);
    await _tap(tester, find.text('Watched S1E1'));
    expect(x.plays().single, ('inProgress', _today, null, 2));
    expect((x.count(), x.count(dana)), (1, 1));
    expect(find.text('Next viewing'), findsNothing);
  });

  testWidgets('planned with someone and gone on alone: hers', (tester) async {
    final x = _Show()
      ..plan([kim, dana])
      ..watch(_eps(1, 1, 2), '2026-12-10', [kim]);
    final notices = await _page(tester, x);
    await _tap(tester, find.text('Watched S1E3'));
    expect(notices, ['Watched Harbor Lights S1E3']);
    expect(x.days('s1e3', dana), isEmpty);
    expect(x.plays().single.$1, 'planned');
    // Recorded for both by a source: they are watching it together.
    final y = _Show()
      ..plan([kim, dana])
      ..ops.apply(
        (s) => [
          ?autoEntryChange(
            s,
            s.visible.firstWhere((e) => e.type == 'Show').id,
            source: 'jelly',
            auto: {
              'watches': {
                for (final p in [kim, dana])
                  ..._seen(p, ['s1e1'], '2026-12-15'),
              },
            },
          ),
        ],
      );
    expect(await _page(tester, y), isEmpty);
    await _tap(tester, find.text('Watched S1E2'));
    expect(y.days('s1e2', dana), [_today]);
    expect((y.count(), y.count(dana)), (2, 2));
  });

  for (final person in [kim, dana]) {
    testWidgets('a first viewing planned with someone, part of it seen alone '
        'years ago: both, marked by ${person == kim ? 'her' : 'the other'}', (
      tester,
    ) async {
      for (final day in ['2020-01-01', null]) {
        final x = _Show(before: _seen(kim, _eps(1), day))..plan([kim, dana]);
        await _page(tester, x, person: person);
        await _menu(
          tester,
          'E1 The Tide',
          'today',
          of: person == kim ? 1 : null,
        );
        expect(x.plays().single, ('inProgress', _today, null, 2));
        for (final p in [kim, dana]) {
          expect(x.days('s1e1', p), contains(_today));
          expect(x.count(p), 1);
        }
      }
    });
  }

  testWidgets('a source has them on it together, after she saw some alone', (
    tester,
  ) async {
    final x = _Show(
      before: {
        ..._seen(kim, _eps(1), '2020-01-01'),
        for (final p in [kim, dana]) ..._seen(p, ['s2e1'], '2026-12-15'),
      },
    )..plan([kim, dana]);
    await _page(tester, x);
    await _tap(tester, find.text('Watched S2E2'));
    expect(x.days('s2e2', dana), [_today]);
    expect(x.plays().single.$1, 'inProgress');
  });

  testWidgets('of the other in it only what they are ahead is said', (
    tester,
  ) async {
    final x = _Show.finished()
      ..plan([kim, dana])
      ..watch(['s1e1'], _today);
    for (final season in [null, 1]) {
      await _page(tester, x, season: season);
      expect(find.text('Dana'), findsNothing);
    }
    x.watch(['s1e2', 's1e3'], _today, [dana]);
    await _page(tester, x);
    expect(find.text('1 of 12 episodes'), findsOneWidget);
    expect(find.text('Dana'), findsOneWidget);
    expect(find.text('3 of 12 episodes'), findsOneWidget);
    await _page(tester, x, season: 1);
    expect(find.text('3 of 4 episodes'), findsOneWidget);
    // Not in it: what they ever watched.
    final alone = _Show.finished()
      ..plan([kim])
      ..watch(['s1e1'], _today, [kim]);
    await _page(tester, alone);
    expect(find.text('Dana'), findsOneWidget);
    expect(find.text('12 of 12 episodes'), findsOneWidget);
  });

  for (final who in [
    [kim, dana],
    [kim],
  ]) {
    testWidgets('a planned rewatch offers its first episode, '
        '${who.length > 1 ? 'with someone' : 'alone'}', (tester) async {
      for (final season in [null, 1]) {
        final x = _Show.finished()..plan(who);
        final notices = await _page(tester, x, season: season);
        if (season != null && who.length > 1) {
          await captureUx(tester, 'rewatch-with-season-planned');
        }
        expect(
          find.text(who.length > 1 ? 'With Dana' : 'Just me'),
          findsWidgets,
        );
        await _tap(tester, find.text('Watched S1E1'));
        expect(
          notices.single,
          'Watched Harbor Lights S1E1${who.length > 1 ? ' with Dana' : ''}',
        );
        expect(x.plays().last, ('inProgress', _today, null, who.length));
        expect(x.count(), 1);
        expect(find.text('Next viewing'), findsNothing);
        await _tap(tester, find.text('Watched S1E2'));
        expect(x.count(), 2);
      }
      // It doesn't begin there.
      final x = _Show.finished()..plan(who);
      await _page(tester, x, season: 2);
      expect(find.textContaining('Watched S'), findsNothing);
      expect(find.text('Next viewing'), findsNothing);
    });
  }

  for (final who in [
    [kim, dana],
    [kim],
  ]) {
    testWidgets('evenings a source recorded since it was planned are in it, '
        '${who.length > 1 ? 'with someone' : 'alone'}', (tester) async {
      for (final season in [null, 1]) {
        final x = _Show.finished();
        x.ops
          ..apply(
            (s) => queueEntryChanges(
              s,
              kim,
              who.length > 1 ? 'Together' : 'Solo',
              x.show,
              household: [kim, dana],
              today: '2026-12-13',
            ),
          )
          ..apply(
            (s) => [
              planChange(s, x.show, person: kim, who: who),
              ?autoEntryChange(
                s,
                x.show,
                source: 'jelly',
                auto: {
                  'watches': {
                    for (final p in who) ...{
                      ..._seen(p, ['s1e1'], '2026-12-13'),
                      ..._seen(p, ['s1e2'], '2026-12-15'),
                    },
                    // Before it was planned.
                    ..._seen(kim, ['s2e3'], '2026-12-01'),
                  },
                },
              ),
            ],
          );
        await _page(tester, x, season: season);
        expect(
          find.text('2 of ${season == null ? 12 : 4} episodes'),
          findsOneWidget,
        );
        await _tap(tester, find.text('Watched S1E3'));
        expect(x.plays().last, ('inProgress', '2026-12-13', null, who.length));
        expect(x.count(), 3);
        expect(find.text('Watched S1E4'), findsOneWidget);
      }
    });
  }

  testWidgets('planned together, it offers where both are; who goes on alone '
      'has the button there', (tester) async {
    for (final person in [kim, dana]) {
      final x = _Show(before: _seen(kim, _eps(1), '2020-01-01'))
        ..plan([kim, dana]);
      await _page(tester, x, person: person);
      await _tap(tester, find.text('Watched S1E1'));
      expect((x.count(), x.count(dana)), (1, 1));
      expect(find.text('Watched S1E2'), findsOneWidget);
    }
    final both = _Show(
      before: {
        for (final p in [kim, dana]) ..._seen(p, _eps(1), '2020-01-01'),
      },
    )..plan([kim, dana]);
    await _page(tester, both);
    expect(find.text('Watched S2E1'), findsOneWidget);
    final alone = _Show()
      ..plan([kim, dana])
      ..watch(_eps(1, 1, 2), '2026-12-10', [kim]);
    await _page(tester, alone);
    await captureUx(tester, 'rewatch-with-alone');
    expect(find.text('Watched S1E3'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Watched S1E3')).dy,
      lessThan(tester.getTopLeft(find.text('Next viewing')).dy),
    );
  });

  testWidgets('Watched all of a season asks with whom, as planned', (
    tester,
  ) async {
    final x = _Show()..plan([kim, dana]);
    await _page(tester, x, season: 1);
    await _tap(tester, find.text('Watched all of it'));
    await _tap(tester, find.text('Save'));
    expect((x.count(), x.count(dana)), (4, 4));
  });

  test('a season its new episode finishes does not keep the show from '
      'beginning', () {
    final x = _Show()..watch(_eps(1, 1, 2), '2026-11-01');
    void episodes(int n) => x.ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          x.season[0],
          source: 'example',
          auto: {
            'episodes': n,
            'ids': {'tmdb': 'tv/52/season/1'},
          },
        ),
      ],
    );
    episodes(3);
    x.watch(['s1e3'], '2026-11-02', [kim, dana], x.season[0]);
    episodes(4);
    x
      ..plan([kim, dana])
      ..watch(['s1e4'], _today, [kim, dana], x.season[0]);
    expect(x.plays().single, ('inProgress', _today, null, 2));
    expect(x.plays(x.part(1)).single.$1, 'finished');
  });

  test('planned alone, a watch of years ago leaves the plan too', () {
    for (final season in [null, 0]) {
      for (final day in ['2016-06-12', '2026-11-03']) {
        for (final episodes in [
          ['s1e2'],
          if (season == null) _all,
        ]) {
          final x = _Show.finished()..plan([kim]);
          final before = x.plays();
          x.watch(episodes, day, [
            kim,
          ], season == null ? null : x.season[season]);
          expect(x.plays(), before, reason: '$season $day $episodes');
          expect(x.days('s1e2'), contains(day));
        }
      }
    }
  });

  test('a watch of years ago is not its beginning', () {
    final x = _Show.finished()..plan([kim, dana]);
    final before = x.plays();
    x.watch(['s1e2'], '2016-06-12');
    expect(x.plays(), before);
    x.watch(['s1e2'], '2026-11-04');
    expect(x.plays(), before);
    // On the day they finished it: again the same evening.
    x.watch(['s1e1'], '2026-11-05');
    expect(x.plays().last, ('inProgress', '2026-11-05', null, 2));
    expect(x.plays().first, before.first);
    expect((x.count(), x.count(dana)), (1, 1));
    expect(x.days('s1e2'), ['2026-11-04', '2026-11-01', '2016-06-12']);
  });

  test('marked for her alone it does not begin, by a command either', () {
    final x = _Show.finished()..plan([kim, dana]);
    x.watch(['s1e1'], _today, [kim]);
    expect(x.plays().last.$1, 'planned');
  });

  test('to its end over evenings, or in one go: finished for both, the first '
      'finish stays', () {
    for (final parts in [
      [_eps(1), _eps(2), _eps(3)],
      [_all],
    ]) {
      final x = _Show.finished()..plan([kim, dana]);
      for (final (i, part) in parts.indexed) {
        x.watch(part, '2026-12-1${i + 1}');
      }
      expect(
        [for (final p in x.plays()) (p.$1, p.$3, p.$4)],
        [
          ('finished', '2026-11-05', 2),
          ('finished', '2026-12-1${parts.length}', 2),
        ],
      );
      expect((x.count(), x.count(dana)), (12, 12));
    }
  });

  testWidgets('Undo, and Not watched: as before, the older watches stay', (
    tester,
  ) async {
    final x = _Show.finished()..plan([kim, dana]);
    final before = x.plays();
    final done = x.ops.apply(
      (s) => watchChanges(
        s,
        x.season[0],
        person: kim,
        who: [kim, dana],
        episodes: ['s1e1'],
        day: _today,
      ),
    );
    expect(x.plays().last.$1, 'inProgress');
    x.ops.apply((s) => undoChanges(mediaSpace, done));
    expect(x.plays(), before);
    expect(x.days('s1e1'), ['2026-11-01']);
    expect(x.days('s1e1', dana), ['2026-11-01']);
    x.watch(['s1e1', 's1e2'], _today);
    await _page(tester, x, season: 1);
    await _menu(tester, 'E2 Salt', 'not');
    expect(x.days('s1e2'), ['2026-11-01']);
    expect(x.days('s1e2', dana), [_today, '2026-11-01']);
    expect(x.plays().first, before.first);
    expect(find.text('Watched S1E2'), findsOneWidget);
  });

  testWidgets('a season page: going on after years, one ahead, Watched all of '
      'it', (tester) async {
    final x = _Show(before: _seen(kim, [..._eps(1), ..._eps(2)], '2016-06-12'))
      ..start('2026-12-01')
      ..watch(['s3e1'], '2026-12-02')
      ..watch(['s3e2'], '2026-12-03', [kim]);
    // Seen before going on: it lies behind them.
    await _page(tester, x, season: 1);
    expect(find.text('4 of 4'), findsWidgets);
    expect(
      find.byKey(const ValueKey('media-entry-watched-next')),
      findsNothing,
    );
    expect(find.text('Plan a rewatch'), findsNothing);
    await _page(tester, x, season: 3);
    await captureUx(tester, 'rewatch-with-season-ahead');
    expect(find.text('Together'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);
    await _tap(tester, find.text('Watched all of it'));
    expect(x.days('s3e2'), ['2026-12-03']);
    expect(x.days('s3e2', dana), [_today]);
    expect(x.plays().single, ('finished', '2026-12-01', _today, 2));
  });

  test('a season started as a viewing of its own, or planned, is its own', () {
    final x = _Show.finished()
      ..start('2026-12-10')
      ..watch(['s1e1', 's1e2'], '2026-12-10');
    expect(x.count(kim, x.part(1)), 2);
    x.plan([kim], kim, x.season[0]);
    expect(x.s.showViewingOf(x.part(1), kim), isNull);
    expect(x.s.showViewingOf(x.part(1), dana), isNotNull);
    x.ops.apply(
      (s) => startChanges(s, x.season[0], person: kim, started: '2026-12-12'),
    );
    expect(x.count(kim, x.part(1)), 0);
    expect(x.count(dana, x.part(1)), 2);
  });

  testWidgets('a list of the seasons says the same', (tester) async {
    final x = _Show.finished()
      ..start('2026-12-10')
      ..watch(_eps(1), '2026-12-10')
      ..watch(['s2e1'], '2026-12-11');
    final list = newMediaId();
    x.ops.apply(
      (s) => [
        listChange(list, values: {'name': 'Evenings', 'kind': 'Other'}),
        listChange(
          list,
          members: [
            for (final id in x.season) {'entry': id, 'in': true},
          ],
        ),
      ],
    );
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
            builder: (context, setState) => MediaListPage(
              state: x.s,
              listId: list,
              person: kim,
              people: const {kim: 'Kim', dana: 'Dana'},
              onApply: (label, plan) async => setState(() => x.ops.apply(plan)),
              onOpenEntry: (_, {section}) {},
              episodes: _Guide(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await captureUx(tester, 'rewatch-with-list');
    // Season 1 done this time too; 2 and 3 to be seen again.
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.byIcon(Icons.replay), findsNWidgets(2));
  });

  test('random households: a season says what its show says; no mark takes '
      'away a watch or a finish', () {
    final random = Random(1225);
    for (var n = 0; n < 150; n++) {
      final x = random.nextBool()
          ? _Show.finished()
          : _Show(
              before: {
                for (final p in [kim, dana])
                  if (random.nextBool())
                    ..._seen(p, _all.take(random.nextInt(13)), '2020-01-01'),
              },
            );
      switch (random.nextInt(4)) {
        case 0:
          x.plan([kim]);
        case 1:
          x.start('2026-12-01');
        default:
          x.plan([kim, dana]);
      }
      for (var m = 0; m < 5; m++) {
        final watches = x.e.watches.toSet();
        final finishes = {
          for (final p in x.e.playthroughs)
            if (p.state == 'finished') p.id,
        };
        final from = random.nextInt(12), of = from ~/ 4;
        final who = [
          if (random.nextInt(3) > 0) ...[
            kim,
            dana,
          ] else
            random.nextBool() ? kim : dana,
        ];
        final day = random.nextInt(6) == 0 ? '2018-05-05' : '2026-12-1$m';
        x.watch(
          [_all[from]],
          day,
          who,
          random.nextBool() ? x.season[of] : null,
        );
        final why = 'household $n mark $m';
        expect(x.e.watches.toSet().containsAll(watches), isTrue, reason: why);
        expect(
          {
            for (final w in x.e.watches.toSet().difference(watches))
              if (!who.contains(w.person)) w,
          },
          isEmpty,
          reason: why,
        );
        expect(
          {
            for (final p in x.e.playthroughs)
              if (p.state == 'finished') p.id,
          }.containsAll(finishes),
          isTrue,
          reason: why,
        );
        for (final p in [kim, dana]) {
          if (x.e.activesOf(p).every((r) => r.recorded)) continue;
          for (var i = 1; i <= 3; i++) {
            bool mine(String y) => y.startsWith('s${i}e');
            if (x.part(i).activesOf(p).any((r) => !r.recorded)) continue;
            expect(
              x.s.shownEpisodes(x.part(i), p),
              x.s.shownEpisodes(x.e, p).where(mine).toSet(),
              reason: '$why season $i',
            );
          }
        }
      }
    }
  });

  group('a show in the Together backlog', () {
    _Show waiting({
      Map<String, Object?> before = const {},
      List<String> solo = const [],
      String? today,
      int? season,
    }) {
      final x = _Show(before: before);
      final target = season == null ? x.show : x.season[season - 1];
      x.ops.apply(
        (s) => queueEntryChanges(
          s,
          kim,
          'Together',
          target,
          household: [kim, dana],
          today: today ?? _today,
        ),
      );
      for (final p in solo) {
        x.ops.apply(
          (s) => queueEntryChanges(
            s,
            p,
            'Solo',
            target,
            household: [kim, dana],
            today: _today,
          ),
        );
      }
      return x;
    }

    List<String> together(_Show x, String p) => [
      for (final r in x.s.view(p).backlog('Together')) r.entry!.id,
    ];

    for (final person in [kim, dana]) {
      for (final season in [null, 1]) {
        testWidgets('without a plan: the first episode is for both, whoever '
            'taps (${person == kim ? 'Kim' : 'Dana'}, '
            '${season ?? 'the show'})', (tester) async {
          final x = waiting();
          expect(together(x, kim), [x.show]);
          final notices = await _page(
            tester,
            x,
            person: person,
            season: season,
          );
          await _tap(tester, find.text('Watched S1E1'));
          await captureUx(tester, 'together-row-begun');
          expect(
            notices.single,
            endsWith('S1E1 with ${person == kim ? 'Dana' : 'Kim'}'),
          );
          expect((x.count(), x.count(dana)), (1, 1));
          expect(x.plays(), [('inProgress', _today, null, 2)]);
          expect(together(x, kim), isEmpty);
          expect(find.text('Watched S1E2'), findsOneWidget);
          await _tap(tester, find.text('Watched S1E2'));
          expect((x.count(), x.count(dana)), (2, 2));
        });
      }
    }

    test('to its end: one finish for both, and out of the backlog', () {
      final x = waiting();
      for (final id in _all) {
        x.watch([id], _today, x.s.marksFor(x.e, kim, episode: id));
      }
      expect(x.s.doneBy(x.e, [kim, dana]), isTrue);
      expect(x.plays(), [('finished', _today, _today, 2)]);
      expect(together(x, dana), isEmpty);
    });

    test('dropped, it waits there again', () {
      final x = waiting()..watch(['s1e1'], _today);
      x.ops.apply((s) => dropChanges(s, x.show, person: kim, date: _today));
      expect(together(x, kim), [x.show]);
      expect(x.count(), 1);
    });

    testWidgets('watching it alone now: hers, and the show waits', (
      tester,
    ) async {
      final x = waiting()..watch(['s1e1'], '2026-12-14', [kim]);
      final notices = await _page(tester, x);
      await _tap(tester, find.text('Watched S1E2'));
      expect(notices, ['Watched Harbor Lights S1E2']);
      expect((x.count(), x.count(dana)), (2, 0));
      expect(x.plays(), isEmpty);
      expect(together(x, dana), [x.show]);
    });

    test('part of it seen alone years ago: both', () {
      final x = waiting(before: _seen(kim, _eps(1), '2021-03-01'));
      expect(x.s.marksFor(x.e, kim), [kim, dana]);
      x.watch(['s1e1'], _today);
      expect((x.count(), x.count(dana)), (1, 1));
    });

    testWidgets('it offers the first they have not both seen', (tester) async {
      for (final (person, seen) in [(kim, 6), (dana, 6), (kim, 12)]) {
        final x = waiting(before: _seen(kim, _all.take(seen), '2025-01-10'));
        final notices = await _page(tester, x, person: person);
        if (person == kim) await captureUx(tester, 'together-row-seen-$seen');
        expect(
          find.text('With ${person == kim ? 'Dana' : 'Kim'}'),
          findsOneWidget,
        );
        await _tap(tester, find.text('Watched S1E1'));
        expect(notices.single, contains('S1E1 with'));
        expect(x.days('s1e1', dana), [_today]);
        expect((x.count(), x.count(dana)), (1, 1));
        expect(find.text('Watched S1E2'), findsOneWidget);
      }
    });

    for (final list in [true, false]) {
      testWidgets(
        'one has seen all of it before: evening after evening it goes '
        'on (${list ? 'a list' : 'its row, a source first'})',
        (tester) async {
          final before = {
            ..._seen(kim, _all, '2024-05-01'),
            for (final p in [kim, dana])
              ..._seen(p, ['s1e1', 's1e2'], '2026-12-14'),
          };
          final x = list ? _Show(before: before) : waiting(before: before);
          if (list) {
            final id = uid(900);
            x.ops
              ..apply(
                (s) => [
                  listChange(id, values: {'name': 'Coast', 'kind': 'Other'}),
                  listChange(
                    id,
                    members: [
                      {'entry': x.show, 'in': true},
                    ],
                  ),
                ],
              )
              ..apply(
                (s) => createRunChanges(
                  s,
                  id: uid(901),
                  list: id,
                  person: kim,
                  queue: 'Together',
                  household: [kim, dana],
                ),
              );
          }
          for (final (n, person) in [(3, dana), (4, kim)]) {
            final notices = await _page(tester, x, person: person);
            await _tap(tester, find.text('Watched S1E$n'));
            expect(notices.single, contains('S1E$n with'));
            expect(x.days('s1e$n', dana), [_today]);
          }
          await _page(tester, x, person: dana);
          expect(find.text('Watched S2E1'), findsOneWidget);
          if (!list) expect((x.count(), x.count(dana)), (4, 4));
        },
      );
    }

    testWidgets('a season both are through offers nothing on its page', (
      tester,
    ) async {
      final x = waiting(
        before: {
          for (final p in [kim, dana]) ..._seen(p, _all, '2024-05-01'),
        },
      );
      x
        ..watch(['s1e1', 's1e2'], _today, [kim, dana])
        ..watch(['s1e3', 's1e4'], _today, [dana, kim]);
      await _page(tester, x, season: 1);
      expect(find.text('Watched S1E1'), findsNothing);
      expect(find.text('Next viewing'), findsNothing);
      await _page(tester, x);
      expect(find.text('Watched S2E1'), findsOneWidget);
    });

    test('evenings a source recorded for each apart: still both', () {
      final x = waiting(
        before: {
          ..._seen(kim, ['s1e1', 's1e2'], '2026-12-14'),
          ..._seen(dana, ['s1e1', 's1e2'], '2026-12-13'),
        },
      );
      expect(x.s.marksFor(x.e, kim), [kim, dana]);
      x.watch(['s1e3'], _today);
      expect((x.count(), x.count(dana)), (3, 3));
    });

    test('someone who has it in their Solo backlog too: theirs', () {
      final x = waiting(solo: [kim]);
      expect(x.s.marksFor(x.e, kim), [kim]);
      expect(x.s.marksFor(x.e, dana), [dana]);
    });

    test('one of them started it alone: a mark of the other is their own', () {
      final x = waiting()..start('2026-12-10', [dana]);
      expect(x.s.marksFor(x.e, kim), [kim]);
      expect(x.s.marksFor(x.e, dana), [dana]);
    });

    test('planned alone, first viewing: hers', () {
      final x = waiting()..plan([kim]);
      expect(x.s.marksFor(x.e, kim), [kim]);
      expect(x.s.marksFor(x.e, dana), [dana]);
    });

    test('a season there: only its episodes', () {
      final x = waiting(season: 2);
      expect(x.s.marksFor(x.e, kim, episode: 's1e1'), [kim]);
      expect(x.s.marksFor(x.e, kim, episode: 's2e1'), [kim, dana]);
      expect(x.s.marksFor(x.part(1), kim), [kim]);
      expect(x.s.marksFor(x.part(2), kim), [kim, dana]);
    });

    test('a mark for years ago, or of an unknown day, begins nothing', () {
      for (final day in ['2021-03-03', null]) {
        final x = waiting()..watch(['s1e1'], day);
        expect(x.plays(), isEmpty);
        expect(x.days('s1e1', dana), [day]);
      }
    });

    test('marked for one alone it begins nothing', () {
      final x = waiting()..watch(['s1e1'], _today, [kim]);
      expect(x.plays(), isEmpty);
    });

    testWidgets('a new season, each finished it on their own: both', (
      tester,
    ) async {
      final x = _Show();
      for (final p in [kim, dana]) {
        x.watch(_all, p == kim ? '2025-01-01' : '2025-02-01', [p]);
      }
      x.ops.apply(
        (s) => queueEntryChanges(
          s,
          kim,
          'Together',
          x.show,
          household: [kim, dana],
          today: null,
        ),
      );
      x.ops.apply(
        (s) => [
          ?autoEntryChange(s, x.show, source: 'tmdb', auto: {'episodes': 16}),
        ],
      );
      expect(x.s.marksFor(x.e, kim), [kim, dana]);
      expect(x.s.marksFor(x.e, dana), [kim, dana]);
      final notices = await _page(tester, x);
      expect(find.text('With Dana'), findsOneWidget);
      expect(find.text('Just me'), findsNothing);
      await _page(tester, x, season: 3);
      expect(notices, isEmpty);
    });

    testWidgets('one is watching it alone: a tap of the other is their own', (
      tester,
    ) async {
      final x = waiting()..watch(_eps(1), '2026-12-14', [kim]);
      final notices = await _page(tester, x, person: dana);
      await _tap(tester, find.text('Watched S1E1'));
      expect(notices, ['Watched Harbor Lights S1E1']);
      expect((x.count(), x.count(dana)), (4, 1));
      expect(x.plays(), isEmpty);
    });

    test(
      "a season somebody started alone is theirs on the show's page too",
      () {
        final x = waiting(season: 2);
        x.ops.apply(
          (s) => startChanges(
            s,
            x.season[1],
            person: kim,
            who: [kim],
            started: '2026-12-10',
          ),
        );
        expect(x.s.marksFor(x.e, kim, episode: 's2e1'), [kim]);
        expect(x.s.marksFor(x.e, dana, episode: 's2e1'), [dana]);
      },
    );

    testWidgets('a season of it going together, the show planned alone: the '
        'page of the show and its record say Just me', (tester) async {
      final x = waiting(season: 2)..watch(['s2e1'], '2026-12-15');
      x.ops.apply(
        (s) => startChanges(
          s,
          x.season[1],
          person: kim,
          who: [kim, dana],
          started: '2026-12-15',
        ),
      );
      var notices = await _page(tester, x);
      expect(find.text('With Dana'), findsOneWidget);
      await _tap(tester, find.text('Watched S2E2'));
      expect(notices.single, endsWith('with Dana'));
      x.plan([kim]);
      notices = await _page(tester, x);
      expect(find.text('Just me'), findsOneWidget);
      await _tap(tester, find.text('Watched S2E3'));
      expect(notices.single, endsWith('S2E3'));
      expect(x.days('s2e3', dana), isEmpty);
    });

    testWidgets('a season there: the page of the show says whom it is for', (
      tester,
    ) async {
      final x = waiting(season: 1);
      final notices = await _page(tester, x);
      expect(find.text('With Dana'), findsOneWidget);
      await _tap(tester, find.text('Watched S1E1'));
      expect(notices.single, endsWith('with Dana'));
    });

    test('a mark from before a drop begins nothing', () {
      final x = waiting()..watch(['s1e1'], '2026-12-10');
      x.ops.apply(
        (s) => dropChanges(s, x.show, person: kim, date: '2026-12-14'),
      );
      x.watch(['s1e2'], '2026-12-12');
      expect(x.plays().map((p) => p.$1), ['dropped']);
      x.watch(['s1e3'], _today);
      expect(x.plays().last, ('inProgress', _today, null, 2));
    });

    test("a season's last episode, on its page, begins the show's viewing", () {
      final x = waiting(
        before: {
          for (final p in [kim, dana]) ..._seen(p, _eps(1, 1, 3), '2026-12-10'),
        },
      )..watch(['s1e4'], _today, [kim, dana]);
      final y = waiting(
        before: {
          for (final p in [kim, dana]) ..._seen(p, _eps(1, 1, 3), '2026-12-10'),
        },
      );
      y.watch(['s1e4'], _today, [kim, dana], y.season[0]);
      expect(y.plays(), x.plays());
      expect((y.count(), y.count(dana)), (4, 4));
    });
  });

  for (final season in [null, 1]) {
    testWidgets('planned alone beside a dated Together row: hers, as the page '
        'says (${season ?? 'the show'})', (tester) async {
      final x = _Show.finished();
      x.ops.apply(
        (s) => queueEntryChanges(
          s,
          kim,
          'Together',
          x.show,
          household: [kim, dana],
          today: '2026-12-13',
        ),
      );
      x.plan([kim]);
      await _page(tester, x);
      expect(find.text('Just me'), findsOneWidget);
      final notices = await _page(tester, x, season: season);
      await _tap(tester, find.text('Watched S1E1'));
      expect(notices.single, endsWith('S1E1'));
      expect(x.days('s1e1', dana), ['2026-11-01']);
      expect(x.plays().last, ('inProgress', _today, null, 1));
      // So is the other one's, and her way through goes on by itself.
      final hers = await _page(tester, x, person: dana, season: season);
      for (var n = 1; n <= 3; n++) {
        await _tap(tester, find.text('Watched S1E$n'));
        expect(hers.last, endsWith('S1E$n'));
        expect((x.count(), x.count(dana)), (1, n));
      }
    });
  }

  testWidgets('a rewatch a dated row counts goes on by it, also when one of '
      'them is through', (tester) async {
    for (final ahead in [2, 12]) {
      final x = _Show.finished();
      x.ops.apply(
        (s) => queueEntryChanges(
          s,
          kim,
          'Together',
          x.show,
          household: [kim, dana],
          today: '2026-12-13',
        ),
      );
      x
        ..watch(_all.take(ahead - 1).toList(), '2026-12-14')
        ..watch([_all[ahead - 1]], '2026-12-15', [kim]);
      final plays = x.plays();
      await _page(tester, x, person: dana);
      await _tap(tester, find.text('Watched ${_all[ahead - 1].toUpperCase()}'));
      expect(x.count(dana), ahead);
      expect(x.count(), ahead);
      expect(x.plays().where((p) => p.$1 == 'inProgress'), isEmpty);
      if (ahead < 12) expect(x.plays(), plays);
      expect(x.s.marksFor(x.e, kim), ahead < 12 ? [kim, dana] : [kim]);
    }
  });

  testWidgets('planned alone while they watch it again together: that goes on, '
      'the plan waits', (tester) async {
    final x = _Show.finished();
    x.ops.apply(
      (s) => queueEntryChanges(
        s,
        kim,
        'Together',
        x.show,
        household: [kim, dana],
        today: '2026-12-13',
      ),
    );
    x
      ..watch(['s1e1'], '2026-12-14')
      ..plan([kim]);
    final notices = await _page(tester, x);
    expect(find.text('With Dana'), findsOneWidget);
    expect(find.text('Watched S1E2'), findsOneWidget);
    await captureUx(tester, 'planned-alone-shared-going');
    await _tap(tester, find.text('Watched S1E2'));
    expect(notices.single, endsWith('with Dana'));
    expect(x.count(dana), 2);
    expect(x.plays().last.$1, 'planned');
  });

  test('planned again after a drop: it begins with the mark, not before', () {
    final x = _Show.finished();
    x.ops.apply(
      (s) => queueEntryChanges(
        s,
        kim,
        'Together',
        x.show,
        household: [kim, dana],
        today: '2026-12-08',
      ),
    );
    x
      ..watch(['s1e1'], '2026-12-09')
      ..start('2026-12-09');
    x.ops.apply((s) => dropChanges(s, x.show, person: kim, date: '2026-12-10'));
    x
      ..plan([kim, dana])
      ..watch(['s1e1'], _today);
    expect(x.plays().last, ('inProgress', _today, null, 2));
  });

  test('a mark for years ago leaves the plan when no finish has a day', () {
    final x = _Show(
      before: {
        for (final p in [kim, dana]) ..._seen(p, _all, null),
      },
    )..plan([kim, dana]);
    x.watch(['s1e1'], '2021-03-03');
    expect(x.plays().last.$1, 'planned');
    x.watch(['s1e1'], '2026-12-15');
    expect(x.plays().last, ('inProgress', '2026-12-15', null, 2));
  });

  group('what is over, dropped or planned is where they look for it', () {
    void row(_Show x, {String? today}) => x.ops.apply(
      (s) => queueEntryChanges(
        s,
        kim,
        'Together',
        x.show,
        household: [kim, dana],
        today: today,
      ),
    );
    void more(_Show x) => x.ops.apply(
      (s) => [
        ?autoEntryChange(s, x.show, source: 'tmdb', auto: {'episodes': 16}),
      ],
    );
    Set<String> backlog(_Show x, String person) => {
      for (final q in ['Together', 'Solo'])
        for (final r in x.s.view(person).backlog(q))
          if (r.entry?.id == x.show) q,
    };
    List<String> going(_Show x, String person) => [
      for (final g in x.s.view(person).inProgress)
        for (final r in g.rows) r.entry.title,
    ];

    for (final started in [true, false]) {
      test(
        'finished together, no season stays in progress for the one whose '
        'older watches nobody recorded (${started ? 'started' : 'a row'})',
        () {
          final x = _Show(
            before: _seen(kim, [
              ..._eps(1),
              ..._eps(2),
              ..._eps(3, 1, 2),
            ], '2021-03-01'),
          );
          started ? x.start('2026-12-01') : row(x);
          x.watch(['s3e3'], '2026-12-14');
          expect(going(x, dana), ['Harbor Lights']);
          x.watch(['s3e4'], _today);
          expect(x.plays().single.$1, 'finished');
          for (final p in [kim, dana]) {
            expect(going(x, p), isEmpty);
            expect(backlog(x, p), isEmpty);
          }
        },
      );
    }

    test('begun again on the evening it was finished: in progress', () {
      final x =
          _Show(
              before: _seen(kim, [
                ..._eps(1),
                ..._eps(2),
                ..._eps(3, 1, 2),
              ], '2021-03-01'),
            )
            ..start('2026-12-01')
            ..watch(['s3e3', 's3e4'], _today)
            ..watch(['s1e1', 's1e2'], _today, [dana]);
      expect(going(x, dana), ['Harbor Lights: Season 1']);
      expect(going(x, kim), isEmpty);
    });

    test(
      'dropped in the editor with no Together backlog yet: it is for both',
      () {
        final x = _Show.finished();
        more(x);
        x.ops.apply(
          (s) => editPlaythroughChanges(s, x.show, {
            'id': x.e.playthroughs.last.id,
            'state': 'dropped',
            'finished': _today,
          }),
        );
        for (final p in [kim, dana]) {
          expect(backlog(x, p), {'Together'});
          expect(
            x.s.queue(p, 'Together')!.people,
            unorderedEquals([kim, dana]),
          );
        }
      },
    );

    test('a season watched after the finish, or after one of an unknown day, '
        'is in progress', () {
      for (final (finish, seen) in [
        ('2026-12-01', '2026-12-10'),
        (null, _today),
      ]) {
        final x = _Show()
          ..ops.apply(
            (s) => watchedChanges(
              s,
              s.visible.firstWhere((e) => e.type == 'Show').id,
              person: dana,
              date: finish,
            ),
          )
          ..watch(_eps(3, 1, 2), seen, [dana]);
        expect(going(x, dana), ['Harbor Lights: Season 3'], reason: '$finish');
      }
    });

    for (final (dated, editor) in [
      (false, false),
      (true, false),
      (false, true),
      (true, true),
    ]) {
      test('planned alone, a new season of it dropped: in her backlog, though '
          'the row they share is done (dated $dated, editor $editor)', () {
        final x = _Show(
          before: {
            if (dated)
              for (final p in [kim, dana]) ..._seen(p, _all, '2021-01-01'),
          },
        );
        row(x, today: dated ? '2026-11-01' : null);
        x
          ..start('2026-11-01')
          ..watch(_all, '2026-11-05')
          ..plan([kim]);
        more(x);
        x.watch(['s4e1'], _today, [kim]);
        x.ops.apply(
          (s) => editor
              ? editPlaythroughChanges(s, x.show, {
                  'id': x.e.activeOf(kim)!.id,
                  'state': 'dropped',
                  'finished': _today,
                })
              : dropChanges(
                  s,
                  x.show,
                  person: kim,
                  date: _today,
                  household: [kim, dana],
                ),
        );
        expect(backlog(x, kim), {'Solo'});
        expect(backlog(x, dana), isEmpty);
      });
    }

    test('two seasons ended on the evening of the finish: neither stays', () {
      final x =
          _Show(
              before: _seen(kim, [..._eps(1), ..._eps(2, 1, 3)], '2021-03-01'),
            )
            ..start('2026-12-01')
            ..watch(['s2e4', ..._eps(3)], _today);
      expect(x.plays().single.$1, 'finished');
      for (final p in [kim, dana]) {
        expect(going(x, p), isEmpty);
      }
    });

    test('dropped in the editor it waits as after Drop', () {
      for (final editor in [true, false]) {
        final x = _Show(
          before: {
            for (final p in [kim, dana]) ..._seen(p, _all, '2021-01-01'),
          },
        );
        row(x, today: '2026-11-01');
        x
          ..start('2026-11-01')
          ..watch(_all, '2026-11-05');
        more(x);
        x.ops.apply(
          (s) => editor
              ? editPlaythroughChanges(s, x.show, {
                  'id': x.e.playthroughs.last.id,
                  'state': 'dropped',
                  'finished': _today,
                })
              : dropChanges(s, x.show, person: kim, date: _today),
        );
        for (final p in [kim, dana]) {
          expect(backlog(x, p), {'Together'}, reason: 'editor $editor');
        }
      }
    });

    testWidgets('a dated row: one is through it on her own, or planned it '
        'alone: a tap of the other is their own', (tester) async {
      for (final through in [true, false]) {
        final x = _Show.finished();
        row(x, today: '2026-12-10');
        if (through) {
          x
            ..start('2026-12-10', [kim])
            ..watch(_eps(1, 1, 2), '2026-12-11', [dana])
            ..watch(_all, '2026-12-14', [kim]);
        } else {
          x.plan([kim]);
        }
        final next = through ? ['S1E3', 'S1E4', 'S2E1'] : ['S1E1', 'S1E2'];
        final notices = await _page(tester, x, person: dana);
        expect(find.text('With Kim'), findsNothing);
        for (final n in next) {
          await _tap(tester, find.text('Watched $n'));
          expect(x.days(n.toLowerCase()), isNot(contains(_today)));
          expect(x.days(n.toLowerCase(), dana), contains(_today));
        }
        expect(notices.last, 'Watched Harbor Lights ${next.last}');
        expect(x.count(dana), through ? 5 : 2);
        x.watch(
          [
            for (final y in _all)
              if (!x.days(y, dana).any((d) => d!.compareTo('2026-12-10') >= 0))
                y,
          ],
          _today,
          [dana],
        );
        expect(going(x, dana), isEmpty);
        expect(backlog(x, dana), through ? isEmpty : {'Together'});
      }
    });

    testWidgets('partly seen, the rest can be planned with someone', (
      tester,
    ) async {
      for (final day in ['2026-12-10', '2021-01-01']) {
        final x = _Show(before: _seen(kim, _eps(1), day));
        await _page(tester, x);
        expect(find.text('Plan'), findsOneWidget);
        x.plan([kim, dana]);
        await _page(tester, x);
        expect(find.text('Plan'), findsNothing);
        expect(find.text('With Dana'), findsOneWidget);
        x.watch(['s2e1'], _today);
        expect((x.count(), x.count(dana)), (5, 5));
      }
      // They are watching it together by a row they share: nothing to plan.
      final both = _Show();
      row(both);
      both.ops.apply(
        (s) => [
          ?autoEntryChange(
            s,
            both.show,
            source: 'jelly',
            auto: {
              'watches': {
                for (final p in [kim, dana])
                  ..._seen(p, ['s1e1'], '2026-12-15'),
              },
            },
          ),
        ],
      );
      await _page(tester, both);
      expect(find.text('Plan'), findsNothing);
    });
  });
}
