import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';

// Runs of one game at the same time (design/media.md §3 "Runs at the same
// time"): a person can have one active run per company, e.g. a solo run
// beside a together one. Invented data: people Kim and Dana.

const _household = [kim, dana];

List<String> _titles(MediaState s, String person, String queue) => [
  for (final r in s.view(person).backlog(queue))
    r.entry?.title ?? r.run!.list.name,
];

Map<String, List<String>> _groups(MediaState s, String person) => {
  for (final g in s.view(person).inProgress)
    g.company.name: [for (final r in g.rows) r.entry.title],
};

void main() {
  test('a solo and a together run of one game go at once; same company '
      'reuses the running one', () {
    final ops = MediaOps();
    final g = ops.add('Valley Farm', auto: {'released': '2016-02-26'});
    ops.apply(
      (s) => startChanges(
        s,
        g,
        person: kim,
        who: _household,
        started: '2026-12-01',
      ),
    );
    // Kim starts it again on her own: a second run, not the together one.
    ops.apply((s) => startChanges(s, g, person: kim, started: '2026-12-05'));
    var s = ops.state;
    var e = s.entries[g]!;
    final runs = e.activesOf(kim);
    expect(
      [for (final p in runs) mediaCompany(p, kim)],
      [MediaCompany.solo, MediaCompany.together],
      reason: 'most recently started first',
    );
    final solo = runs.first, together = runs.last;
    expect(e.activeOf(kim), same(solo));
    expect(e.activesOf(dana), [same(together)]);

    // Starting with a company already going writes nothing (no duplicate),
    // from either person's side.
    expect(startChanges(s, g, person: kim), isEmpty);
    expect(startChanges(s, g, person: kim, who: _household), isEmpty);
    expect(startChanges(s, g, person: dana, who: [dana, kim]), isEmpty);
    // Dana's own solo run would be a new one.
    expect(startChanges(s, g, person: dana), hasLength(1));

    // In progress: Kim sees it in Solo and Together, each with its own run
    // and activity; Dana only in Together.
    expect(_groups(s, kim), {
      'solo': ['Valley Farm'],
      'together': ['Valley Farm'],
    });
    expect(_groups(s, dana), {
      'together': ['Valley Farm'],
    });
    final rows = [for (final grp in s.view(kim).inProgress) grp.rows.single];
    expect([for (final r in rows) r.playthrough.id], [solo.id, together.id]);
    expect([for (final r in rows) r.activity], ['2026-12-05', '2026-12-01']);

    // Finish/Drop/Goal without saying which run refuse rather than guess.
    expect(
      () => finishChanges(s, g, person: kim, date: '2026-12-09'),
      throwsA(isA<MediaInputFailure>()),
    );
    expect(
      () => dropChanges(s, g, person: kim),
      throwsA(isA<MediaInputFailure>()),
    );
    expect(
      () => setGoalChange(s, g, person: kim, goal: '100%'),
      throwsA(isA<MediaInputFailure>()),
    );

    // Finishing the solo run leaves the together run going.
    ops.apply(
      (s) => finishChanges(
        s,
        g,
        person: kim,
        date: '2026-12-09',
        minutes: 600,
        playthroughId: solo.id,
      ),
    );
    s = ops.state;
    e = s.entries[g]!;
    expect(e.activesOf(kim), [isA<MediaPlaythrough>()]);
    expect(e.activeOf(kim)!.id, together.id);
    final done = e.playthroughs.singleWhere((p) => p.id == solo.id);
    expect(
      (done.state, done.finished, done.minutes),
      ('finished', '2026-12-09', 600),
    );
    expect(_groups(s, kim), {
      'together': ['Valley Farm'],
    });
    // One run left: Finish needs no ID again.
    expect(finishChanges(s, g, person: kim, date: '2026-12-10'), hasLength(1));
  });

  test('two playthroughs with the same company (two devices) show once', () {
    final ops = MediaOps();
    final g = ops.add('Kite Run');
    ops.apply(
      (s) => [
        playthroughChange(s, g, {
          'id': uid(0x501),
          'state': 'inProgress',
          'who': [kim],
          'watchers': <String>[],
          'started': '2026-11-01',
          'level': 'unknown',
        }),
      ],
    );
    ops.apply(
      (s) => [
        playthroughChange(s, g, {
          'id': uid(0x502),
          'state': 'inProgress',
          'who': [kim],
          'watchers': <String>[],
          'started': '2026-11-20',
          'level': 'unknown',
        }),
      ],
      writer: writerB,
    );
    final s = ops.state;
    expect([for (final p in s.entries[g]!.activesOf(kim)) p.id], [uid(0x502)]);
    expect(_groups(s, kim), {
      'solo': ['Kite Run'],
    });
  });

  // Review 12-14: two offline Starts of one run, then Finish (or Drop): the
  // hidden twin must not come back as a second run in progress.
  for (final together in [false, true]) {
    for (final drop in [false, true]) {
      test('two offline Starts, then ${drop ? 'Drop' : 'Finish'} ends the run '
          '(together: $together)', () {
        final ops = MediaOps();
        final g = ops.add('Twin Peaks Co-op');
        final view = ops.state;
        final who = together ? [kim, dana] : [kim];
        ops.apply(
          (_) => startChanges(
            view,
            g,
            person: kim,
            who: who,
            started: '2026-12-09',
          ),
        );
        ops.apply(
          (_) => startChanges(
            view,
            g,
            person: together ? dana : kim,
            who: who,
            started: '2026-12-09',
          ),
          writer: writerB,
        );
        expect(ops.state.entries[g]!.activesOf(kim), hasLength(1));
        ops.apply(
          (s) => drop
              ? dropChanges(s, g, person: kim, date: '2026-12-12')
              : finishChanges(s, g, person: kim, date: '2026-12-12'),
        );
        final e = ops.state.entries[g]!;
        expect(e.activesOf(kim), isEmpty);
        if (together) expect(e.activesOf(dana), isEmpty);
        expect(
          e.playthroughs.where((p) => p.state != 'planned'),
          hasLength(1),
          reason: 'one run, not a second finished or dropped copy',
        );
      });
    }
  }

  test('queues: a Together run leaves the Solo row to start the solo run; '
      'the Together row hides while either plays', () {
    final ops = MediaOps();
    final g = ops.add('Valley Farm', auto: {'released': '2016-02-26'});
    final other = ops.add('Moss Garden', auto: {'released': '2020-01-01'});
    for (final (person, queue, e) in [
      (kim, 'Solo', g),
      (kim, 'Solo', other),
      (kim, 'Together', g),
    ]) {
      ops.apply(
        (s) => [
          queueAddChange(
            s,
            person,
            queue,
            e,
            kind: 'entry',
            household: _household,
          ),
        ],
      );
    }
    expect(_titles(ops.state, kim, 'Solo'), ['Moss Garden', 'Valley Farm']);
    expect(_titles(ops.state, dana, 'Together'), ['Valley Farm']);

    // Together run: hidden from Together, still in Kim's Solo queue.
    ops.apply(
      (s) => startChanges(
        s,
        g,
        person: kim,
        who: _household,
        started: '2026-12-01',
      ),
    );
    expect(_titles(ops.state, kim, 'Together'), isEmpty);
    expect(_titles(ops.state, kim, 'Solo'), ['Moss Garden', 'Valley Farm']);

    // The solo run starts beside it: now hidden from Solo too.
    ops.apply((s) => startChanges(s, g, person: kim, started: '2026-12-05'));
    expect(_titles(ops.state, kim, 'Solo'), ['Moss Garden']);
    // Dropping the solo run brings the Solo row back; Together stays hidden.
    final soloId = ops.state.entries[g]!.activeOf(kim)!.id;
    ops.apply(
      (s) => dropChanges(
        s,
        g,
        person: kim,
        playthroughId: soloId,
        household: _household,
      ),
    );
    expect(_titles(ops.state, kim, 'Solo'), ['Moss Garden', 'Valley Farm']);
    expect(_titles(ops.state, kim, 'Together'), isEmpty);

    // Watching Dana play a game doesn't hide Kim's own Solo row of it.
    ops.apply(
      (s) => startChanges(
        s,
        other,
        person: dana,
        watchers: [kim],
        started: '2026-12-06',
      ),
      writer: writerB,
    );
    expect(_titles(ops.state, kim, 'Solo'), ['Moss Garden', 'Valley Farm']);
    expect(_groups(ops.state, kim)['watching'], ['Moss Garden']);
  });

  test('a planned run starts when its company matches or none is given', () {
    final ops = MediaOps();
    final g = ops.add('Rift One');
    ops.apply(
      (s) => [planChange(s, g, person: kim, who: _household, goal: '100%')],
    );
    final planned = ops.state.entries[g]!.plannedOf(kim)!;

    // An explicit solo start leaves the planned together go alone.
    ops.apply(
      (s) => startChanges(s, g, person: kim, who: [kim], started: '2026-12-01'),
    );
    var e = ops.state.entries[g]!;
    expect(e.plannedOf(kim)?.id, planned.id);
    expect(e.activesOf(kim), hasLength(1));

    // Start with no company given (the entry page's Next playthrough, an
    // open slot) starts the planned one beside the solo run.
    ops.apply((s) => startChanges(s, g, person: kim, started: '2026-12-02'));
    e = ops.state.entries[g]!;
    expect(e.plannedOf(kim), isNull);
    final together = e.activesOf(kim).first;
    expect(
      (together.id, together.goal, together.started),
      (planned.id, '100%', '2026-12-02'),
    );
    expect(e.activesOf(kim), hasLength(2));
  });

  test('run Next: a Together run skips a game either plays; a Solo run '
      'skips only solo play', () {
    final ops = MediaOps();
    final a = ops.add('Orbit One', auto: {'released': '2001-01-01'});
    final b = ops.add('Orbit Two', auto: {'released': '2002-01-01'});
    final list = uid(0x610), together = uid(0x611), solo = uid(0x612);
    ops.apply(
      (s) => [
        createListChange(id: list, name: 'Orbit', kind: 'Series'),
        listChange(
          list,
          members: [
            for (final e in [a, b]) {'entry': e, 'in': true},
          ],
        ),
      ],
    );
    ops.apply(
      (s) => createRunChanges(
        s,
        id: together,
        list: list,
        person: kim,
        queue: 'Together',
        household: _household,
      ),
    );
    ops.apply(
      (s) =>
          createRunChanges(s, id: solo, list: list, person: kim, queue: 'Solo'),
    );
    String? next(String run) {
      final s = ops.state;
      return s.runProgress(s.run(run)!).next?.title;
    }

    expect((next(together), next(solo)), ('Orbit One', 'Orbit One'));
    ops.apply(
      (s) => startChanges(
        s,
        a,
        person: kim,
        who: _household,
        started: '2026-12-01',
      ),
    );
    expect(
      (next(together), next(solo)),
      ('Orbit Two', 'Orbit One'),
      reason: 'the solo run of Orbit One can start beside the together one',
    );
    ops.apply((s) => startChanges(s, a, person: kim, started: '2026-12-02'));
    expect((next(together), next(solo)), ('Orbit Two', 'Orbit Two'));
  });
}
