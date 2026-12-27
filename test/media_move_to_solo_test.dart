import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_episode_guide.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// Dropping what two people share leaves nobody a Solo row; Move to Solo is the
// deliberate way to go on alone (design/media.md §3 "Move to Solo"). Invented
// household (Kim, Dana) and titles.

const _both = [kim, dana];
const _today = '2026-12-16';

List<String> _eps(int to, {int season = 1, int from = 1}) => [
  for (var n = from; n <= to; n++) 's${season}e$n',
];

/// Kelp Street, two seasons of 6, on 2026-12-16.
class _Show {
  _Show() {
    show = ops.add(
      'Kelp Street',
      type: 'Show',
      auto: {
        'episodes': 12,
        'released': '2020-01-01',
        'ids': {'tmdb': 'tv:41'},
      },
    );
    season = ops.add(
      'Kelp Street: Season 1',
      type: 'Season',
      auto: {
        'episodes': 6,
        'released': '2020-01-01',
        'ids': {'tmdb': 'tv/41/season/1'},
      },
    );
  }
  final ops = MediaOps(today: _today);
  late final String show, season;

  MediaState get s => ops.state;
  MediaEntry get e => s.entries[show]!;

  void start([String day = '2026-12-01']) => ops.apply(
    (s) => startChanges(s, show, person: kim, who: _both, started: day),
  );
  void row([String queue = 'Together', String person = kim]) => ops.apply(
    (s) => queueEntryChanges(s, person, queue, show, household: _both),
  );
  void watch(List<String> episodes, String day, [List<String> who = _both]) =>
      ops.apply(
        (s) => watchChanges(
          s,
          show,
          person: who.first,
          who: who,
          episodes: episodes,
          day: day,
        ),
      );

  /// As a source records it: on [person]'s account only.
  void source(List<String> episodes, String day, String person) => ops.apply(
    (s) => [
      ?editEntryChange(
        s,
        show,
        manual: {
          'watches': {
            for (final x in episodes) mediaWatchKey(person, day, x): true,
          },
        },
      ),
    ],
  );
  void drop([String? entry]) => ops.apply(
    (s) => dropChanges(
      s,
      entry ?? show,
      person: kim,
      date: _today,
      household: _both,
    ),
  );
  List<MediaRecord> move([String? entry]) {
    ops.clockOn(_today);
    return ops.apply(
      (s) => moveToSoloChanges(s, entry ?? show, person: kim, household: _both),
    );
  }

  /// All a person's lists show of it.
  List<String> lists([String person = kim]) => [
    for (final g in s.view(person).inProgress)
      for (final r in g.rows) 'In progress ${g.company.name} ${r.entry.title}',
    for (final q in mediaQueues)
      for (final r in s.view(person).backlog(q))
        '$q ${r.run?.list.name ?? r.entry!.title}',
  ];
  int? count([String person = kim]) => s.watchedNow(e, person)?.watched;
}

class _Guide implements MediaEpisodeSource {
  @override
  bool get canLoad => true;
  @override
  Future<List<MediaGuideSeason>?> seasons(int show) async => const [
    MediaGuideSeason(1, 6),
    MediaGuideSeason(2, 6),
  ];
  @override
  Future<List<MediaGuideEpisode>?> episodes(int show, int season) async => [
    for (var n = 1; n <= 6; n++) MediaGuideEpisode(n),
  ];
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  group('dropping what is shared', () {
    test('a Solo row of the one who drops it is no reason for another', () {
      for (final who in _both) {
        for (final edited in [false, true]) {
          final x = _Show()
            ..row('Solo', who)
            ..start()
            ..watch(_eps(2), '2026-12-10');
          if (edited) {
            x.ops.apply(
              (s) => editPlaythroughChanges(s, x.show, {
                'id': x.e.playthroughs.single.id,
                'state': 'dropped',
                'finished': _today,
              }),
            );
          } else {
            x.drop();
          }
          final other = who == kim ? dana : kim;
          expect(x.lists(who), contains('Solo Kelp Street'));
          expect(
            x.lists(other).where((r) => !r.startsWith('Together')),
            isEmpty,
            reason: '$who, edited: $edited',
          );
          for (final p in _both) {
            expect(x.s.view(p).dropped, hasLength(1));
            expect(x.s.view(p).inProgress, isEmpty);
          }
        }
      }
    });

    test('on the page of a season too: dropped for both, Solo for nobody', () {
      for (final row in [false, true]) {
        final x = _Show();
        if (row) x.row();
        x
          ..start()
          ..watch(_eps(2), '2026-12-10')
          ..drop(x.season);
        for (final p in _both) {
          expect(x.lists(p), ['Together Kelp Street']);
          expect(x.s.view(p).dropped, hasLength(1));
        }
      }
    });

    test('a viewing of their own still goes back to their Solo backlog', () {
      final x = _Show();
      x.ops.apply(
        (s) =>
            startChanges(s, x.show, person: kim, who: [kim], started: _today),
      );
      x.drop();
      expect(x.lists(), ['Solo Kelp Street']);
      expect(x.lists(dana), isEmpty);
    });
  });

  group('Move to Solo', () {
    test('in progress: theirs from the episode they are at, alone from now '
        'on; the other keeps what she watched and gets nothing', () {
      for (final row in [false, true]) {
        final x = _Show();
        if (row) x.row();
        x
          ..start()
          ..watch(_eps(3), '2026-12-10');
        expect(x.lists(), ['In progress together Kelp Street']);
        x.move();
        expect(x.lists(), ['In progress solo Kelp Street']);
        expect(x.count(), 3);
        expect(x.s.marksFor(x.e, kim), [kim]);
        expect(x.lists(dana), isEmpty, reason: 'row: $row');
        expect(x.s.view(dana).dropped, isEmpty);
        expect(x.count(dana), 3);
        expect(x.e.playthroughs.single.started, '2026-12-01');
        // A later evening is Kim's.
        x.watch(['s1e4'], _today, x.s.marksFor(x.e, kim));
        expect(x.e.episodesWatched(dana), _eps(3).toSet());
        expect(x.lists(dana), isEmpty);
        // An episode she watches without Kim brings it back for her alone.
        x.watch(['s1e4', 's1e5'], _today, [dana]);
        expect(x.lists(dana), ['In progress solo Kelp Street']);
        expect(x.lists(), ['In progress solo Kelp Street']);
      }
    });

    test('three months on, the other still has it nowhere', () {
      final x = _Show()
        ..start()
        ..watch(_eps(3), '2026-12-10')
        ..move();
      x.ops.today = '2027-06-01';
      expect(x.lists(dana), isEmpty);
      expect(x.lists(), ['In progress solo Kelp Street']);
      // Of her own watching it is a row, as ever.
      final own = _Show()
        ..start()
        ..watch(_eps(3), '2026-12-10')
        ..move()
        ..watch(['s1e4'], _today, [dana]);
      own.ops.today = '2027-06-01';
      expect(own.lists(dana), ['Solo Kelp Street']);
    });

    test('an evening two sources have on different days was shared too', () {
      final x = _Show()
        ..start()
        ..watch(_eps(2), '2026-12-10')
        ..source(['s1e3'], '2026-12-12', kim)
        ..source(['s1e3'], '2026-12-13', dana)
        ..move();
      expect(x.lists(), ['In progress solo Kelp Street']);
      expect(x.lists(dana), isEmpty);
    });

    test('what the other had seen on her own years ago: hers again when only '
        'the row was shared, else in none of her lists', () {
      for (final together in [false, true]) {
        final x = _Show()..source(_eps(2), '2024-05-01', dana);
        expect(x.lists(dana), ['Solo Kelp Street']);
        x.row();
        if (together) x.watch(['s1e3'], '2026-12-10');
        expect(x.lists(), hasLength(1));
        x.move();
        expect(x.lists(), hasLength(1));
        final hers = together ? isEmpty : ['Solo Kelp Street'];
        expect(x.lists(dana), hers);
        // What Kim watches of it from now on changes nothing for her.
        x.ops.today = '2026-12-20';
        x.watch(['s1e1', 's1e2', 's1e3', 's1e4'], '2026-12-20', [kim]);
        expect(x.lists(), ['In progress solo Kelp Street']);
        expect(x.lists(dana), hers);
      }
    });

    test('only the row was shared: hers stays when he starts it that evening, '
        'and with episodes of an unknown day', () {
      for (final day in ['2024-05-01', null]) {
        for (final start in [false, true]) {
          final x = _Show()..source(_eps(3), day ?? '2024-05-01', dana);
          if (day == null) {
            x.ops.apply(
              (s) => [
                ?editEntryChange(
                  s,
                  x.show,
                  useAuto: [
                    for (final e in _eps(3))
                      'watches.${mediaWatchKey(dana, '2024-05-01', e)}',
                  ],
                ),
              ],
            );
            x.ops.apply(
              (s) => watchChanges(s, x.show, person: dana, episodes: _eps(3)),
            );
          }
          x
            ..row()
            ..move();
          expect(x.lists(dana), ['Solo Kelp Street'], reason: '$day');
          if (start) {
            x.ops.apply(
              (s) => startChanges(s, x.show, person: kim, started: _today),
            );
          }
          x.watch(['s1e1'], _today, [kim]);
          expect(x.lists(), ['In progress solo Kelp Street']);
          expect(x.lists(dana), ['Solo Kelp Street'], reason: '$day $start');
        }
      }
    });

    test('begun together, with only hers recorded: no row for her', () {
      final x = _Show()
        ..start('2026-06-01')
        ..source(['s1e3'], '2026-07-01', dana)
        ..move();
      expect(x.lists(), ['In progress solo Kelp Street']);
      expect(x.lists(dana), isEmpty);
    });

    test('the season that was held is dropped or deleted meanwhile: its show '
        'stays where it is', () {
      for (final gone in [
        {'state': 'dropped'},
        {'deleted': true},
      ]) {
        final x = _Show()
          ..start()
          ..watch(_eps(2), '2026-12-10');
        x.ops.apply(
          (s) => startChanges(
            s,
            x.season,
            person: kim,
            who: _both,
            started: '2026-12-05',
          ),
        );
        final held = x.s.entries[x.season]!.playthroughs.single;
        expect(
          sharedToMove(x.s, x.season, kim, held: held)!.going!.id,
          held.id,
        );
        x.ops.apply(
          (s) => [
            playthroughChange(s, x.season, {'id': held.id, ...gone}),
          ],
        );
        expect(sharedToMove(x.s, x.season, kim, held: held), isNull);
        expect(sharedToMove(x.s, x.season, kim)!.entry.id, x.show);
      }
    });

    test('who was watching it on their own keeps it, whoever moves or '
        'removes it', () {
      for (final who in _both) {
        for (final remove in [false, true]) {
          final x = _Show()
            ..row()
            ..source(_eps(3), '2026-12-14', who);
          expect(x.lists(who), contains('In progress solo Kelp Street'));
          if (remove) {
            x.ops.clockOn(_today);
            x.ops.apply((s) => [queueRemoveChange(s, kim, 'Together', x.show)]);
          } else {
            x.move();
          }
          expect(x.lists(who), ['In progress solo Kelp Street']);
          x.ops.today = '2027-06-01';
          expect(x.lists(who), ['Solo Kelp Street']);
        }
      }
    });

    test('Remove from Together works as before for what they had begun', () {
      final x = _Show()
        ..row()
        ..source(_eps(3), '2026-12-10', kim)
        ..source(_eps(3), '2026-12-10', dana);
      x.ops.clockOn(_today);
      x.ops.apply((s) => [queueRemoveChange(s, kim, 'Together', x.show)]);
      for (final p in _both) {
        expect(x.lists(p), ['In progress solo Kelp Street']);
      }
    });

    test(
      'put back in Together and removed there, it is not a move any more',
      () {
        final x = _Show()
          ..start()
          ..watch(_eps(3), '2026-12-10')
          ..move();
        expect(x.lists(dana), isEmpty);
        x
          ..row()
          ..ops.apply((s) => [queueRemoveChange(s, kim, 'Together', x.show)]);
        expect(x.lists(dana), ['In progress solo Kelp Street']);
      },
    );

    test('a viewing with someone outside says nothing of the other here', () {
      final x = _Show()..source(_eps(3), '2026-12-14', dana);
      x.ops.apply(
        (s) => startChanges(
          s,
          x.show,
          person: kim,
          who: [kim],
          withText: 'Lou',
          started: '2026-12-01',
        ),
      );
      x.move();
      expect(x.lists(), ['In progress solo Kelp Street']);
      expect(x.e.playthroughs.single.withText, isNull);
      expect(x.lists(dana), ['In progress solo Kelp Street']);
    });

    test('an evening a source has on the day after the move was shared', () {
      final x = _Show()
        ..start()
        ..watch(_eps(3), '2026-12-17')
        ..move();
      expect(x.lists(dana), isEmpty);
    });

    test('the other has seen it to its end: that is her finish', () {
      final x = _Show()
        ..start()
        ..watch(_eps(3), '2026-12-10')
        ..source(
          [..._eps(6, from: 4), ..._eps(6, season: 2)],
          '2026-12-11',
          dana,
        )
        ..move();
      expect(x.lists(), ['In progress solo Kelp Street']);
      expect(x.lists(dana), isEmpty);
      expect(x.s.view(dana).finished.single.playthrough.finished, '2026-12-11');
      expect(x.s.view(kim).finished, isEmpty);
    });

    test('seen to its end by the one who taps: nothing to go on with', () {
      final x = _Show()
        ..start()
        ..watch(_eps(3), '2026-12-10')
        ..source(
          [..._eps(6, from: 4), ..._eps(6, season: 2)],
          '2026-12-11',
          kim,
        );
      expect(x.lists(), ['In progress together Kelp Street']);
      expect(sharedToMove(x.s, x.show, kim), isNull);
      expect(sharedToMove(x.s, x.show, dana), isNotNull);
    });

    test('evenings a source has for the other only are theirs too', () {
      final x = _Show()
        ..start()
        ..watch(_eps(1), '2026-12-02')
        ..source(['s1e2', 's1e3'], '2026-12-05', dana)
        ..watch(['s1e4'], '2026-12-10');
      expect(x.count(), 4);
      x.move();
      expect(x.count(), 4);
      expect(x.lists(dana), isEmpty);
    });

    test('from the Together backlog to the Solo one, and what they planned '
        'with it', () {
      for (final planned in [false, true]) {
        final x = _Show()..row();
        if (planned) {
          x.ops.apply((s) => [planChange(s, x.show, person: kim, who: _both)]);
        }
        expect(x.lists(), ['Together Kelp Street']);
        x.move();
        expect(x.lists(), ['Solo Kelp Street']);
        expect(x.lists(dana), isEmpty);
        expect(x.s.marksFor(x.e, kim), [kim]);
        expect(x.s.marksFor(x.e, dana), [dana]);
        x.watch(['s1e1'], _today, x.s.marksFor(x.e, kim));
        expect(x.lists(), ['In progress solo Kelp Street']);
        expect(x.lists(dana), isEmpty);
      }
    });

    test('from the Together backlog, seen partway together: it waits in Solo, '
        'and for the other nowhere', () {
      final x = _Show()
        ..row()
        ..source(_eps(3), '2026-12-10', kim)
        ..source(_eps(3), '2026-12-10', dana);
      expect(x.lists(), ['Together Kelp Street']);
      x.move();
      expect(x.lists(), ['Solo Kelp Street']);
      expect(x.lists(dana), isEmpty);
      x.watch(['s1e4'], _today, x.s.marksFor(x.e, kim));
      expect(x.lists(), ['In progress solo Kelp Street']);
      expect(x.count(), 4);
      expect(x.lists(dana), isEmpty);
    });

    test('a row that counts from a day still does, either way', () {
      final x = _Show();
      for (final day in ['2024-01-01']) {
        x.watch([..._eps(6), ..._eps(6, season: 2)], day);
      }
      x.row();
      expect(x.lists(), ['Together Kelp Street']);
      x.move();
      expect(x.lists(), ['Solo Kelp Street']);
      x.ops.apply(
        (s) => moveToQueueChanges(
          s,
          kim,
          'Solo',
          'Together',
          x.show,
          household: _both,
        ),
      );
      expect(x.lists(), ['Together Kelp Street']);
    });

    test(
      'waiting there for the other only: it waits for them to do it again',
      () {
        final ops = MediaOps(today: _today);
        final id = ops.add('Copper Isles');
        ops.apply((s) => finishChanges(s, id, person: kim, date: '2020-05-01'));
        ops.apply(
          (s) => queueEntryChanges(s, kim, 'Together', id, household: _both),
        );
        List<String> solo(String person) => [
          for (final r in ops.state.view(person).backlog('Solo'))
            r.entry!.title,
        ];
        ops.apply(
          (s) => moveToQueueChanges(
            s,
            kim,
            'Together',
            'Solo',
            id,
            household: _both,
          ),
        );
        expect(solo(kim), ['Copper Isles']);
        expect(solo(dana), isEmpty);
        expect(ops.state.view(kim).backlog('Together'), isEmpty);
      },
    );

    test('a rewatch by a dated row, in progress: from its day on, alone', () {
      final x = _Show()
        ..watch([..._eps(6), ..._eps(6, season: 2)], '2024-01-01');
      x.ops.today = '2026-12-10';
      x
        ..row()
        ..watch(_eps(2), '2026-12-11');
      x.ops.today = _today;
      final before = x.lists();
      expect(before, ['In progress together Kelp Street']);
      final count = x.count();
      x.move();
      expect(x.lists(), ['In progress solo Kelp Street']);
      expect(x.count(), count);
      expect(x.lists(dana), isEmpty);
    });

    test('one that new episodes brought back: both keep the finish', () {
      for (final row in [false, true]) {
        final x = _Show()
          ..watch(_eps(6), '2026-11-01')
          ..watch(_eps(6, season: 2), '2026-11-20');
        if (row) x.row();
        x.ops.apply(
          (s) => [
            ?autoEntryChange(
              s,
              x.show,
              source: 'example',
              auto: {'episodes': 18},
            ),
          ],
        );
        x.watch(['s3e1'], '2026-12-10');
        expect(x.lists(), ['In progress together Kelp Street']);
        x.move();
        expect(x.lists(), ['In progress solo Kelp Street']);
        expect(x.count(), 13);
        expect(x.lists(dana), isEmpty);
        // Its next finish is Kim's; the one they had stays theirs.
        x.ops.apply((s) => finishChanges(s, x.show, person: kim, date: _today));
        expect(x.s.view(kim).finished.map((r) => r.playthrough.finished), [
          _today,
          '2026-11-20',
        ]);
        expect(x.s.view(dana).finished, hasLength(1));
        for (final p in _both) {
          expect(x.s.view(p).finished.last.playthrough.finished, '2026-11-20');
        }
      }
    });

    test('from the page of a season of it', () {
      final x = _Show()
        ..start()
        ..watch(_eps(3), '2026-12-10');
      expect(sharedToMove(x.s, x.season, kim)!.entry.id, x.show);
      x.move(x.season);
      expect(x.lists(), ['In progress solo Kelp Street']);
      expect(x.lists(dana), isEmpty);
    });

    test('a season that waits there: neither it nor its show is left to the '
        'other', () {
      final x = _Show();
      x.ops.apply(
        (s) =>
            queueEntryChanges(s, kim, 'Together', x.season, household: _both),
      );
      x
        ..source(_eps(3), '2026-12-10', kim)
        ..source(_eps(3), '2026-12-10', dana);
      expect(x.lists(dana), ['Together Kelp Street: Season 1']);
      x.move(x.season);
      expect(x.lists(), ['Solo Kelp Street: Season 1']);
      expect(x.lists(dana), isEmpty);
      x.ops.today = '2027-06-01';
      expect(x.lists(dana), isEmpty);
    });

    test('a game they play together; the platform and goal go along', () {
      final ops = MediaOps(today: _today);
      final id = ops.add('Copper Isles');
      ops.apply(
        (s) => startChanges(
          s,
          id,
          person: kim,
          who: _both,
          started: '2026-12-01',
          goal: 'Credits',
          platform: 'Switch',
        ),
      );
      ops.apply((s) => moveToSoloChanges(s, id, person: kim, household: _both));
      final p = ops.state.entries[id]!.playthroughs.single;
      expect(p.who, [kim]);
      expect((p.goal, p.platform), ('Credits', 'Switch'));
      expect(ops.state.view(dana).inProgress, isEmpty);
      expect(ops.state.queue(kim, 'Together'), isNull);
    });

    test('offered only for what is shared and has no run of their own', () {
      final x = _Show();
      bool offered() => sharedToMove(x.s, x.show, kim) != null;
      expect(offered(), isFalse);
      x.row('Solo');
      expect(offered(), isFalse);
      x.start();
      expect(offered(), isTrue);
      x.ops.apply(
        (s) =>
            startChanges(s, x.show, person: kim, who: [kim], started: _today),
      );
      expect(offered(), isFalse);
      expect(x.move, throwsA(isA<MediaInputFailure>()));
    });

    test('one Undo takes all of it back', () {
      for (final row in [false, true]) {
        final x = _Show();
        if (row) x.row();
        x
          ..start()
          ..source(['s1e1'], '2026-12-02', dana)
          ..watch(['s1e2'], '2026-12-10');
        List<Object?> all() => [
          for (final p in _both) ...[x.lists(p), x.count(p)],
          x.s.marksFor(x.e, kim),
          x.e.watches.length,
        ];
        final before = all();
        expect(x.s.queue(kim, 'Together')?.rows.length ?? 0, row ? 1 : 0);
        final done = x.move();
        expect(all(), isNot(before));
        x.ops.apply((s) => undoChanges(mediaSpace, done));
        expect(all(), before);
        expect(x.s.queue(kim, 'Together')?.rows.length ?? 0, row ? 1 : 0);
      }
    });
  });

  for (final seen in [false, true]) {
    test(
      'a season moved: what the other left of another season stays, Kim had seen some of the show: $seen',
      () {
        final x = _Show()..source(_eps(3), '2024-05-01', dana);
        if (seen) x.source(['s1e1'], '2024-06-01', kim);
        final second = x.ops.add(
          'Kelp Street: Season 2',
          type: 'Season',
          auto: {
            'episodes': 6,
            'released': '2021-01-01',
            'ids': {'tmdb': 'tv/41/season/2'},
          },
        );
        final before = x.lists(dana);
        expect(before, hasLength(1));
        x.ops.apply(
          (s) =>
              queueEntryChanges(s, kim, 'Together', second, household: _both),
        );
        x.ops.clockOn(_today);
        x.ops.apply(
          (s) => moveToSoloChanges(s, second, person: kim, household: _both),
        );
        expect(x.lists(dana), seen ? ['Solo Kelp Street: Season 1'] : before);
      },
    );
  }

  for (final day in ['2025-05-02', '2026-11-20']) {
    test(
      'a season moved: one half seen together on $day is nobody else\'s',
      () {
        final x = _Show()..watch(_eps(2), day);
        final second = x.ops.add(
          'Kelp Street: Season 2',
          type: 'Season',
          auto: {
            'episodes': 6,
            'released': '2021-01-01',
            'ids': {'tmdb': 'tv/41/season/2'},
          },
        );
        x.ops.apply(
          (s) =>
              queueEntryChanges(s, kim, 'Together', second, household: _both),
        );
        x.ops.clockOn(_today);
        x.ops.apply(
          (s) => moveToSoloChanges(s, second, person: kim, household: _both),
        );
        expect(x.lists(dana), isEmpty);
      },
    );
  }

  group('a game played with someone outside and with Dana', () {
    late MediaOps ops;
    late String game;
    MediaPlaythrough going(String? with_) => ops
        .state
        .entries[game]!
        .playthroughs
        .firstWhere((p) => p.withText == with_);
    setUp(() {
      ops = MediaOps(today: _today);
      game = ops.add('Copper Isles');
      ops.apply(
        (s) => startChanges(
          s,
          game,
          person: kim,
          who: [kim],
          withText: 'Lou',
          started: '2026-12-02',
        ),
      );
    });

    test('it waits in Together: moving the one with Lou leaves that row', () {
      ops.apply(
        (s) => queueEntryChanges(s, kim, 'Together', game, household: _both),
      );
      final lou = going('Lou');
      ops.apply(
        (s) => moveToSoloChanges(
          s,
          game,
          person: kim,
          held: lou,
          household: _both,
        ),
      );
      expect(ops.state.queue(dana, 'Together')!.positionOf(game), isNotNull);
      expect(ops.state.view(kim).inProgress.single.company, MediaCompany.solo);
    });

    test('its row there moved by name: the row goes, the one with Lou stays '
        'with Lou', () {
      ops.apply(
        (s) => queueEntryChanges(s, kim, 'Together', game, household: _both),
      );
      ops.apply(
        (s) => moveToQueueChanges(
          s,
          kim,
          'Together',
          'Solo',
          game,
          household: _both,
        ),
      );
      expect(ops.state.queue(kim, 'Together')!.positionOf(game), isNull);
      expect(ops.state.queue(kim, 'Solo')!.positionOf(game), isNotNull);
      expect(going('Lou').state, 'inProgress');
      expect(ops.state.view(dana).backlog('Solo'), isEmpty);
    });

    test(
      'one with each going: without a held row, the one with Dana moves',
      () {
        ops.apply(
          (s) => startChanges(
            s,
            game,
            person: kim,
            who: _both,
            started: '2026-12-01',
          ),
        );
        ops.apply(
          (s) => moveToSoloChanges(s, game, person: kim, household: _both),
        );
        expect(ops.state.view(dana).inProgress, isEmpty);
        expect(going('Lou').state, 'inProgress');
      },
    );

    test('the one that was held is dropped or deleted meanwhile: nothing '
        'moves', () {
      for (final gone in [
        {'state': 'dropped'},
        {'deleted': true},
      ]) {
        ops.apply(
          (s) => startChanges(
            s,
            game,
            person: kim,
            who: _both,
            started: '2026-12-01',
          ),
        );
        final both = ops.state.entries[game]!.playthroughs.firstWhere(
          (p) => p.withText == null && p.active,
        );
        ops.apply(
          (s) => [
            playthroughChange(s, game, {'id': both.id, ...gone}),
          ],
        );
        expect(sharedToMove(ops.state, game, kim), isNotNull);
        expect(sharedToMove(ops.state, game, kim, held: both), isNull);
      }
    });
  });

  test('a season moved while they watch the show together: no second row', () {
    final x = _Show()
      ..start('2025-05-01')
      ..watch(_eps(2), '2025-05-02');
    final second = x.ops.add(
      'Kelp Street: Season 2',
      type: 'Season',
      auto: {
        'episodes': 6,
        'released': '2021-01-01',
        'ids': {'tmdb': 'tv/41/season/2'},
      },
    );
    x.ops.apply(
      (s) => queueEntryChanges(s, kim, 'Together', second, household: _both),
    );
    x.ops.clockOn(_today);
    x.ops.apply(
      (s) => moveToSoloChanges(s, second, person: kim, household: _both),
    );
    expect(x.lists(dana), ['In progress together Kelp Street']);
  });

  registerMediaMoveToSoloUiTests();
}

/// The menus, also run on a native window
/// (integration_test/media_move_to_solo_workflow_test.dart).
void registerMediaMoveToSoloUiTests() {
  group('Move to Solo in the app', () {
    setUpAll(() async {
      await loadSdkRoboto();
      await loadUxIcons();
    });

    Future<_Show> open(
      WidgetTester tester, {
      required bool progress,
      String person = kim,
      double scale = 1,
      _Show? of,
      String? queue,
    }) async {
      tester.view.physicalSize = const Size(390, 700);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(() {
        tester.view.reset();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });
      final x = of ?? _Show();
      if (of == null && progress) {
        x
          ..start()
          ..watch(_eps(3), '2026-12-10');
      } else if (of == null) {
        x.row();
      }
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('ux-root'),
          child: MaterialApp(
            key: UniqueKey(),
            debugShowCheckedModeBanner: false,
            theme: tandemlogTheme(uxBrightness),
            builder: uxBuilder,
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: MediaPage(
                  state: x.s,
                  today: () => x.ops.today,
                  person: person,
                  people: const {kim: 'Kim', dana: 'Dana'},
                  userName: person == kim ? 'Kim' : 'Dana',
                  onApply: (label, plan) async {
                    x.ops.apply(plan);
                    setState(() {});
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> pick(String key) async {
        await tester.tap(find.byKey(const ValueKey('media-filter')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }

      await pick('media-kind-shows');
      if (queue != null) await pick('media-view-backlog-$queue');
      return x;
    }

    testWidgets('In progress: the row menu moves it', (tester) async {
      final x = await open(tester, progress: true);
      await captureUx(tester, 'move-1-together');
      await tester.longPress(find.text('Kelp Street'));
      await tester.pumpAndSettle();
      expect(find.text('Move to Solo'), findsOneWidget);
      expect(find.text('You go on without Dana'), findsOneWidget);
      await captureUx(tester, 'move-2-menu');
      x.ops.clockOn(_today);
      await tester.tap(find.text('Move to Solo'));
      await tester.pumpAndSettle();
      expect(x.lists(), ['In progress solo Kelp Street']);
      await captureUx(tester, 'move-3-solo');
      // Solo already: nothing to move.
      await tester.longPress(find.text('Kelp Street'));
      await tester.pumpAndSettle();
      expect(find.text('Move to Solo'), findsNothing);
      await tester.tapAt(const Offset(380, 690));
      await tester.pumpAndSettle();
      await open(tester, progress: true, person: dana, of: x);
      expect(x.lists(dana), isEmpty);
      expect(find.text('Kelp Street'), findsNothing);
      await captureUx(tester, 'move-4-dana');
    });

    testWidgets('one game with two people: the row held is what moves', (
      tester,
    ) async {
      final ops = MediaOps(today: _today);
      final game = ops.add('Copper Isles');
      ops
        ..apply(
          (s) => startChanges(
            s,
            game,
            person: kim,
            who: _both,
            started: '2026-12-01',
          ),
        )
        ..apply(
          (s) => startChanges(
            s,
            game,
            person: kim,
            who: [kim],
            withText: 'Lou',
            started: '2026-12-02',
          ),
        );
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: MediaPage(
                state: ops.state,
                today: () => ops.today,
                person: kim,
                people: const {kim: 'Kim', dana: 'Dana'},
                userName: 'Kim',
                onApply: (label, plan) async {
                  ops.apply(plan);
                  setState(() {});
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final rows = find.text('Copper Isles');
      expect(rows, findsNWidgets(2));
      var moved = false;
      for (var i = 0; i < 2 && !moved; i++) {
        await tester.longPress(rows.at(i));
        await tester.pumpAndSettle();
        moved = find.text('You go on without Dana').evaluate().isNotEmpty;
        if (moved) {
          await tester.tap(find.text('Move to Solo'));
        } else {
          await tester.tapAt(const Offset(790, 590));
        }
        await tester.pumpAndSettle();
      }
      expect(moved, isTrue);
      expect(ops.state.view(dana).inProgress, isEmpty);
      final left = [
        for (final g in ops.state.view(kim).inProgress)
          for (final r in g.rows) (g.company.name, r.playthrough.withText),
      ];
      expect(left, unorderedEquals([('solo', null), ('together', 'Lou')]));
    });

    testWidgets('Backlog: the row menu moves it to the Solo backlog', (
      tester,
    ) async {
      final x = await open(tester, progress: false, queue: 'together');
      await captureUx(tester, 'scene3-1-together');
      await tester.longPress(find.text('Kelp Street'));
      await tester.pumpAndSettle();
      await captureUx(tester, 'scene3-2-menu');
      x.ops.clockOn(_today);
      await tester.tap(find.text('Move to Solo'));
      await tester.pumpAndSettle();
      expect(x.lists(), ['Solo Kelp Street']);
      expect(x.lists(dana), isEmpty);
      await open(tester, progress: false, of: x, queue: 'solo');
      expect(find.text('Kelp Street'), findsOneWidget);
      await captureUx(tester, 'scene3-3-solo');
    });

    testWidgets('dropped by one: in nobody\'s Solo backlog', (tester) async {
      final x = _Show()
        ..row('Solo')
        ..start()
        ..watch(_eps(3), '2026-12-10')
        ..drop();
      await open(tester, progress: false, person: dana, of: x, queue: 'solo');
      expect(find.text('Kelp Street'), findsNothing);
      await captureUx(tester, 'scene1-2-dana-solo');
      final y = _Show()
        ..start()
        ..watch(_eps(3), '2026-12-10')
        ..drop();
      for (final (who, name) in [(kim, 'kim'), (dana, 'dana')]) {
        await open(tester, progress: false, person: who, of: y, queue: 'solo');
        expect(find.text('Kelp Street'), findsNothing);
        await captureUx(tester, 'scene1-1-$name-solo');
      }
      await open(tester, progress: false, of: y, queue: 'together');
      await captureUx(tester, 'scene1-3-together');
    });

    testWidgets('its menu at 200% text, and by keyboard', (tester) async {
      final x = await open(tester, progress: true, scale: 2);
      await tester.longPress(find.text('Kelp Street'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await captureUx(tester, 'move-menu-200');
      final semantics = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel(RegExp('Move to Solo[\\s\\S]*without Dana')),
        findsOneWidget,
      );
      semantics.dispose();
      for (var i = 0; i < 6; i++) {
        final label = FocusManager.instance.primaryFocus?.context;
        if (label != null &&
            find
                .descendant(
                  of: find.byElementPredicate((e) => e == label),
                  matching: find.text('Move to Solo'),
                )
                .evaluate()
                .isNotEmpty &&
            find
                .descendant(
                  of: find.byElementPredicate((e) => e == label),
                  matching: find.text('Open'),
                )
                .evaluate()
                .isEmpty) {
          break;
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(x.lists(), ['In progress solo Kelp Street']);
    });

    testWidgets('its page: the menu moves it, with Undo offered', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final waiting in [false, true]) {
        final x = _Show();
        if (waiting) {
          x.row();
        } else {
          x
            ..start()
            ..watch(_eps(3), '2026-12-10');
        }
        final notices = <String>[];
        await tester.pumpWidget(
          RepaintBoundary(
            key: const ValueKey('ux-root'),
            child: MaterialApp(
              key: UniqueKey(),
              theme: tandemlogTheme(uxBrightness),
              debugShowCheckedModeBanner: false,
              builder: uxBuilder,
              home: StatefulBuilder(
                builder: (context, setState) => MediaEntryPage(
                  state: x.s,
                  entryId: x.show,
                  person: kim,
                  people: const {kim: 'Kim', dana: 'Dana'},
                  onApply: (label, plan) async =>
                      setState(() => x.ops.apply(plan)),
                  onOpenList: (_, {runId}) {},
                  offerUndo: notices.add,
                  episodes: _Guide(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final name = waiting ? 'backlog' : 'progress';
        await tester.tap(find.byKey(const ValueKey('media-entry-menu')));
        await tester.pumpAndSettle();
        await captureUx(tester, 'move-page-$name-menu');
        await tester.tap(find.text('Move to Solo'));
        await tester.pumpAndSettle();
        expect(notices, ['Moved Kelp Street to Solo']);
        expect(x.lists(), [
          waiting ? 'Solo Kelp Street' : 'In progress solo Kelp Street',
        ]);
        await captureUx(tester, 'move-page-$name-after');
        // Where they are: the next episode is the same one.
        expect(find.text(waiting ? 'Watched S1E1' : 'Watched S1E4'), findsOne);
        await tester.tap(find.byKey(const ValueKey('media-entry-menu')));
        await tester.pumpAndSettle();
        expect(find.text('Move to Solo'), findsNothing);
      }
    });
  });
}
