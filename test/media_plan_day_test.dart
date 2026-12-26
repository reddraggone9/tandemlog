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

// What the people of a planned show watch from the day they planned it is of
// that viewing (design/media.md §3 "The day of planning"). Invented household
// (Kim, Dana) and titles.

const _both = [kim, dana];
List<String> _eps(int season, [int from = 1, int to = 4]) => [
  for (var n = from; n <= to; n++) 's${season}e$n',
];
final _all = [..._eps(1), ..._eps(2)];

/// Harbor Lights, two seasons of 4, on 2026-12-01.
class _Show {
  _Show() {
    show = ops.add(
      'Harbor Lights',
      type: 'Show',
      auto: {
        'episodes': 8,
        'released': '2015-10-04',
        'ids': {'tmdb': 'tv:52'},
      },
    );
    season = ops.add(
      'Harbor Lights: Season 1',
      type: 'Season',
      auto: {
        'episodes': 4,
        'ids': {'tmdb': 'tv/52/season/1'},
      },
    );
  }
  final ops = MediaOps(today: '2026-12-01');
  late final String show, season;
  MediaState get s => ops.state;
  MediaEntry get e => s.entries[show]!;
  set today(String day) => ops.today = day;

  void plan([List<String> who = _both]) =>
      ops.apply((s) => [planChange(s, show, person: who.first, who: who)]);

  /// Both finished it on [day], as a viewing of their own.
  void finished(String day) => ops.apply(
    (s) => [
      playthroughChange(s, show, {
        'id': newMediaId(),
        'state': 'finished',
        'who': _both,
        'watchers': <String>[],
        'with': null,
        'goal': null,
        'started': null,
        'finished': day,
        'level': 'Watched',
        'verdict': null,
        'minutes': null,
        'platform': null,
        'slots': <String>[],
      }),
    ],
  );

  /// Recorded by a source.
  void source(List<String> episodes, String? day, [List<String> who = _both]) =>
      ops.apply(
        (s) => [
          ?autoEntryChange(
            s,
            show,
            source: 'jelly',
            auto: {
              'watches': {
                for (final p in who)
                  for (final x in episodes) mediaWatchKey(p, day, x): true,
              },
            },
          ),
        ],
      );

  void mark(
    List<String> episodes,
    String? day, [
    List<String> who = _both,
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

  void edit(Map<String, Object?> fields) => ops.apply(
    (s) => editPlaythroughChanges(s, show, {
      'id': s.entries[show]!.playthroughs.last.id,
      ...fields,
    }),
  );

  int? count([String person = kim]) => s.watchedNow(e, person)?.watched;
  (String, String?, String?) get last {
    final p = e.playthroughs.last;
    return (p.state, p.started, p.finished);
  }

  /// What is stored of the last viewing, whatever is worked out of it.
  Map<String, Object?> get stored {
    final id = e.playthroughs.last.id, out = <String, Object?>{};
    for (final r in ops.all) {
      if (r.value['playthrough'] case final Map p when p['id'] == id) {
        out.addAll(p.cast<String, Object?>());
      }
    }
    return out;
  }

  List<String> progress(String person) => [
    for (final g in s.view(person).inProgress)
      for (final r in g.rows) '${g.company.name} ${r.entry.title}',
  ];
}

class _Guide implements MediaEpisodeSource {
  @override
  bool get canLoad => true;
  @override
  Future<List<MediaGuideSeason>?> seasons(int show) async => const [
    MediaGuideSeason(1, 4),
    MediaGuideSeason(2, 4),
  ];
  @override
  Future<List<MediaGuideEpisode>?> episodes(int show, int season) async => [
    for (var n = 1; n <= 4; n++) MediaGuideEpisode(n, name: 'Part $n'),
  ];
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  for (final seen in [false, true]) {
    group(seen ? 'a rewatch planned together' : 'a show planned together', () {
      _Show planned() {
        final x = _Show();
        if (seen) {
          x
            ..source(_all, '2020-05-05')
            ..finished('2020-05-05');
        }
        return x..plan();
      }

      test('two evenings a source records count, and so they do after the '
          'first mark', () {
        final x = planned();
        expect(x.last, ('planned', null, null));
        expect(x.e.playthroughs.last.plannedOn, '2026-12-01');
        x
          ..source(['s1e1', 's1e2'], '2026-12-04')
          ..source(['s1e3'], '2026-12-06')
          ..today = '2026-12-10';
        expect(x.last, ('inProgress', '2026-12-04', null));
        expect(x.stored['state'], 'planned');
        for (final p in _both) {
          expect(x.count(p), 3);
          expect(x.progress(p), ['together Harbor Lights']);
          expect(x.s.marksFor(x.e, p), _both);
        }
        x.mark(['s1e4'], '2026-12-10');
        expect(x.last, ('inProgress', '2026-12-04', null));
        expect(x.stored['state'], 'inProgress');
        expect(x.stored['started'], '2026-12-04');
        expect((x.count(), x.count(dana)), (4, 4));
      });

      test('from the page of a season', () {
        final x = planned()
          ..source(['s1e1', 's1e2'], '2026-12-04')
          ..today = '2026-12-10';
        x.mark(['s1e3'], '2026-12-10', _both, x.season);
        expect(x.stored['started'], '2026-12-04');
        expect((x.count(), x.count(dana)), (3, 3));
      });

      test('an evening the source missed, marked for its day: from there', () {
        final x = planned()
          ..source(['s1e2'], '2026-12-04')
          ..today = '2026-12-10'
          ..mark(['s1e1'], '2026-12-02');
        expect(x.stored['started'], '2026-12-02');
        expect((x.count(), x.count(dana)), (2, 2));
      });

      test('all of it recorded by a source: finished on its last evening', () {
        final x = planned()
          ..source(_eps(1), '2026-12-04')
          ..source(_eps(2), '2026-12-08')
          ..today = '2026-12-10';
        expect(x.last, ('finished', '2026-12-04', '2026-12-08'));
        expect(x.e.plannedOf(kim), null);
        // Planned again, that one stays and the new plan is of today.
        x.plan();
        expect(x.last, ('planned', null, null));
        expect(x.e.playthroughs.last.plannedOn, '2026-12-10');
        expect(
          x.e.playthroughs.where((p) => p.finished == '2026-12-08').length,
          1,
        );
      });

      test('the last episode marked in the app finishes it', () {
        final x = planned()
          ..source(_all.sublist(0, 7), '2026-12-04')
          ..today = '2026-12-10'
          ..mark(['s2e4'], '2026-12-10');
        expect(x.last, ('finished', '2026-12-04', '2026-12-10'));
        expect(x.stored['started'], '2026-12-04');
      });

      test('nothing before the day they planned it', () {
        final x = _Show();
        if (seen) x.finished('2020-05-05');
        x
          ..source(['s1e1'], '2026-11-20')
          ..plan()
          ..today = '2026-12-10';
        expect(x.last, ('planned', null, null));
        x
          ..source(['s1e2'], '2026-12-04')
          ..mark(['s1e3'], '2026-12-10');
        expect(x.stored['started'], '2026-12-04');
      });
    });
  }

  test('one evening past midnight for one of them is one evening', () {
    final x = _Show()
      ..plan()
      ..source(['s1e1'], '2026-12-04', [kim])
      ..source(['s1e1'], '2026-12-05', [dana])
      ..today = '2026-12-10';
    expect(x.last, ('inProgress', '2026-12-04', null));
    expect((x.count(), x.count(dana)), (1, 1));
  });

  test('gone on alone: the plan waits, and begins with what both have', () {
    final x = _Show()
      ..plan()
      ..source(['s1e1', 's1e2'], '2026-12-03', [kim])
      ..today = '2026-12-10';
    expect(x.last, ('planned', null, null));
    x.source(['s1e1'], '2026-12-09', [dana]);
    expect(x.last, ('planned', null, null));
    x.mark(['s1e2'], '2026-12-10');
    expect(x.last, ('inProgress', '2026-12-03', null));
    expect((x.count(), x.count(dana)), (2, 2));
  });

  test(
    'planned alone: what she watches alone, not what they watch together',
    () {
      for (final who in [
        [kim],
        _both,
      ]) {
        final x = _Show()
          ..source(_all, '2020-05-05')
          ..plan([kim])
          ..source(['s1e1'], '2026-12-04', who)
          ..today = '2026-12-10';
        expect(x.last.$1, who.length == 1 ? 'inProgress' : 'planned');
        x.mark(['s1e2'], '2026-12-10', [kim]);
        expect(x.last, ('inProgress', '2026-12-04', null));
        expect(x.count(), 2);
      }
    },
  );

  test('what was finished or dropped since is over', () {
    for (final state in ['finished', 'dropped']) {
      final x = _Show()
        ..plan()
        ..source(['s1e1'], '2026-12-04');
      expect(x.last.$1, 'inProgress');
      x.finished('2026-12-05');
      if (state == 'dropped') {
        final id = x.e.playthroughs
            .firstWhere((p) => p.finished == '2026-12-05')
            .id;
        x.ops.apply(
          (s) => [
            playthroughChange(s, x.show, {'id': id, 'state': 'dropped'}),
          ],
        );
      }
      expect(x.last, ('planned', null, null), reason: state);
      x.source(['s1e1'], '2026-12-07');
      expect(x.last, ('inProgress', '2026-12-07', null), reason: state);
    }
  });

  test('planned on the evening a source recorded the last episode: not of '
      'the new viewing', () {
    final x = _Show()
      ..source(_all.sublist(0, 7), '2026-11-30')
      ..source(['s2e4'], '2026-12-01')
      ..plan();
    expect(x.last, ('planned', null, null));
    x
      ..source(['s1e1'], '2026-12-03')
      ..today = '2026-12-04';
    expect(x.last, ('inProgress', '2026-12-03', null));
    expect(x.count(), 1);
  });

  test('the last episode on the day they planned it finishes it', () {
    for (final before in [0, 7]) {
      final x = _Show()..source(_all.sublist(0, before), '2026-11-28');
      x
        ..plan()
        ..source(_all.sublist(before), '2026-12-01');
      expect(x.last, ('finished', '2026-12-01', '2026-12-01'));
      expect((x.count(), x.count(dana)), (8, 8));
    }
  });

  test('dropped by one with a Solo row of hers: the other gets none', () {
    for (final marked in [false, true]) {
      final x = _Show();
      x.ops.apply(
        (s) => [queueAddChange(s, kim, 'Solo', x.show, kind: 'entry')],
      );
      x
        ..plan()
        ..source(['s1e1'], '2026-12-03')
        ..today = '2026-12-04';
      if (marked) x.mark(['s1e2'], '2026-12-04');
      x.ops.apply(
        (s) => dropChanges(
          s,
          x.show,
          person: kim,
          date: '2026-12-04',
          household: _both,
        ),
      );
      for (final p in _both) {
        expect(x.progress(p), isEmpty);
        expect([
          for (final q in mediaQueues)
            for (final r in x.s.view(p).backlog(q)) '$q ${r.entry?.title}',
        ], p == kim ? ['Solo Harbor Lights'] : isEmpty);
      }
    }
  });

  test('set to Dropped in the editor: only who had a row has it, once', () {
    for (final who in _both) {
      final x = _Show();
      x.ops.apply(
        (s) => [queueAddChange(s, who, 'Solo', x.show, kind: 'entry')],
      );
      x
        ..plan()
        ..mark(['s1e1'], '2026-12-01')
        ..today = '2026-12-04'
        ..edit({'state': 'dropped', 'finished': '2026-12-04'});
      for (final p in _both) {
        expect(x.progress(p), isEmpty);
        expect(
          [
            for (final q in mediaQueues)
              for (final r in x.s.view(p).backlog(q)) r.entry?.title,
          ],
          p == who ? ['Harbor Lights'] : isEmpty,
          reason: '$p, row of $who',
        );
      }
    }
  });

  test('a plan made while a dated row counts them already: from there', () {
    final x = _Show()..source(_all, '2020-05-05');
    x.ops.apply(
      (s) => queueEntryChanges(
        s,
        kim,
        'Together',
        x.show,
        household: _both,
        today: '2026-11-01',
      ),
    );
    x.source(['s1e1'], '2026-11-20');
    expect(x.count(), 1);
    x
      ..plan()
      ..source(['s1e2'], '2026-12-04')
      ..today = '2026-12-06';
    expect(x.count(), 2);
    x.mark(['s1e3'], '2026-12-06');
    expect(x.stored['started'], '2026-11-20');
    expect((x.count(), x.count(dana)), (3, 3));
  });

  test('said to be planned again, the day stays', () {
    final x = _Show()
      ..plan()
      ..today = '2026-12-05'
      ..edit({'state': 'planned', 'goal': 'By New Year'});
    expect(x.e.playthroughs.single.plannedOn, '2026-12-01');
  });

  test('dropped today in the editor, seen on a later day: dropped', () {
    final x = _Show()..plan([kim]);
    x
      ..edit({'state': 'inProgress', 'started': '2026-12-01'})
      ..source(['s1e1'], '2026-12-02', [kim])
      ..edit({'state': 'dropped', 'finished': '2026-12-01'});
    expect(x.last, ('dropped', '2026-12-01', '2026-12-02'));
    expect(x.progress(kim), isEmpty);
  });

  test('one of them has it going alone: the plan waits', () {
    final x = _Show();
    x.ops.apply(
      (s) => startChanges(s, x.show, person: kim, started: '2026-12-01'),
    );
    x
      ..plan()
      ..source(['s1e1'], '2026-12-04');
    expect(x.last.$1, 'planned');
  });

  test('planning again keeps the day; taking the evening back brings the plan '
      'back', () {
    final x = _Show()
      ..plan()
      ..today = '2026-12-05'
      ..plan([dana, kim]);
    expect(x.e.playthroughs.single.plannedOn, '2026-12-01');
    x.source(['s1e1'], '2026-12-04');
    expect(x.last.$1, 'inProgress');
    x.ops.apply(
      (s) => unwatchChanges(s, x.show, people: _both, episodes: ['s1e1']),
    );
    expect(x.last, ('planned', null, null));
  });

  test(
    'started, finished or dropped by hand: the day of planning is no start',
    () {
      _Show plan() => _Show()
        ..plan()
        ..today = '2026-12-10';
      var x = plan()..edit({'state': 'inProgress'});
      expect(x.last, ('inProgress', null, null));
      x = plan()..edit({'state': 'finished', 'finished': '2026-12-09'});
      expect(x.last, ('finished', null, '2026-12-09'));
      x = plan()..edit({'state': 'inProgress', 'started': '2026-12-08'});
      expect(x.last, ('inProgress', '2026-12-08', null));
      // One that began by what they watched keeps its first evening.
      x = plan()
        ..source(['s1e1'], '2026-12-04')
        ..ops.apply(
          (s) => dropChanges(
            s,
            s.visible.firstWhere((e) => e.type == 'Show').id,
            person: kim,
            date: '2026-12-10',
          ),
        );
      expect(x.last, ('dropped', '2026-12-04', '2026-12-10'));
      x = plan()
        ..source(['s1e1'], '2026-12-04')
        ..edit({'verdict': 'Loved it'});
      expect(x.stored['state'], 'inProgress');
      expect(x.stored['started'], '2026-12-04');
    },
  );

  test('said to be planned after all: planned from then, not since it '
      'started', () {
    final x = _Show();
    x.ops.apply(
      (s) => startChanges(
        s,
        x.show,
        person: kim,
        who: _both,
        started: '2026-12-01',
      ),
    );
    x
      ..mark(['s1e1'], '2026-12-05')
      ..today = '2026-12-05'
      ..edit({'state': 'planned'});
    expect(x.last, ('planned', null, null));
    expect(x.e.playthroughs.single.plannedOn, '2026-12-06');
    // An app from before stores only the state: its old start is no day of
    // planning.
    final y = _Show();
    y.ops.apply(
      (s) => startChanges(
        s,
        y.show,
        person: kim,
        who: _both,
        started: '2026-12-01',
      ),
    );
    y.mark(['s1e1'], '2026-12-05');
    y.ops.op(writerB, 5000, 'playthrough.edit', y.show, {
      'playthrough': {'id': y.e.playthroughs.single.id, 'state': 'planned'},
    });
    expect(y.last, ('planned', null, null));
    expect(y.e.playthroughs.single.plannedOn, null);
  });

  test('a plan without a day begins with the mark, as before', () {
    final x = _Show()
      ..plan()
      ..edit({'started': null})
      ..source(['s1e1'], '2026-12-04')
      ..today = '2026-12-10';
    expect(x.e.playthroughs.single.plannedOn, null);
    expect(x.last, ('planned', null, null));
    x.mark(['s1e2'], '2026-12-10');
    expect(x.last, ('inProgress', '2026-12-10', null));
  });

  test('a film or a game keeps no day', () {
    final x = _Show();
    for (final type in ['Movie', 'Game']) {
      final id = x.ops.add('Low Water', type: type);
      x.ops.apply((s) => [planChange(s, id, person: kim)]);
      expect(x.ops.all.last.value['playthrough']['started'], null);
      expect(x.s.entries[id]!.playthroughs.single.plannedOn, null);
    }
  });

  testWidgets('the page: going since the first evening; the editor has the day '
      'of a plan', (tester) async {
    tester.view.physicalSize = const Size(390, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final x = _Show()..plan();
    Future<void> page() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('ux-root'),
          child: MaterialApp(
            theme: tandemlogTheme(uxBrightness),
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
                offerUndo: (_) {},
                episodes: _Guide(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await page();
    final edit = find.byKey(
      ValueKey('media-entry-edit-${x.e.playthroughs.single.id}'),
    );
    await tester.ensureVisible(edit.first);
    await tester.tap(edit.first);
    await tester.pumpAndSettle();
    await captureUx(tester, 'plan-day-editor');
    TextField started() => tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const ValueKey('media-pt-started')),
        matching: find.byType(TextField),
      ),
    );
    expect(find.text('Planned'), findsWidgets);
    expect(started().controller!.text, '2026-12-01');
    Future<void> state(String to) async {
      await tester.tap(find.byKey(const ValueKey('media-pt-state')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(to).last);
      await tester.pumpAndSettle();
    }

    await state('In progress');
    expect(started().controller!.text, '');
    await state('Next');
    expect(started().controller!.text, '2026-12-01');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    x
      ..source(['s1e1', 's1e2'], '2026-12-04')
      ..today = '2026-12-10';
    await page();
    await captureUx(tester, 'plan-day-going');
    expect(find.text('Next viewing'), findsNothing);
    expect(find.text('2 of 8'), findsOneWidget);
    await tester.ensureVisible(find.text('Watched S1E3'));
    await tester.tap(find.text('Watched S1E3'));
    await tester.pumpAndSettle();
    expect(find.text('3 of 8'), findsOneWidget);
    expect(x.stored['started'], '2026-12-04');
  });
}
