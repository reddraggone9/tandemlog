import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';

// Projection rules of the r2 model (design/media.md §3) on invented data:
// people Kim and Dana, invented titles.

String _fold(List<MediaRecord> records, String today) {
  final s = MediaState.fold(records, today: today);
  return jsonEncode({
    'entries': [for (final e in s.entries.values) e.toJson()],
    'lists': [for (final l in s.lists) l.toJson()],
    'runs': [for (final r in s.runs) r.toJson()],
    'queues': {
      for (final q in s.queues.values)
        q.id: [for (final r in q.rows) '${r.target}:${r.position}:${r.saved}'],
    },
    'sources': {for (final x in s.sources.values) x.key: x.toJson()},
    'settings': s.settingsSet.toList()..sort(),
  });
}

void main() {
  test('In progress groups by company for each person', () {
    final ops = MediaOps();
    final solo = ops.add('Lantern Road');
    final watched = ops.add('Copper Isles');
    final together = ops.add('Glass Harbor');
    final outside = ops.add('Velvet Signal');
    ops.apply((s) => startChanges(s, solo, person: kim, started: '2026-12-01'));
    ops.apply(
      (s) => startChanges(
        s,
        watched,
        person: kim,
        watchers: [dana],
        started: '2026-12-02',
      ),
    );
    ops.apply(
      (s) => startChanges(
        s,
        together,
        person: kim,
        who: [kim, dana],
        started: '2026-12-03',
      ),
    );
    ops.apply(
      (s) => startChanges(
        s,
        outside,
        person: kim,
        withText: 'a cousin',
        started: '2026-12-04',
      ),
    );
    final state = ops.state;
    String title(MediaProgressGroup g) =>
        '${g.company.name}${g.others.isEmpty ? '' : ':${g.others.join(',')}'}'
        ' ${[for (final r in g.rows) r.entry.title].join('|')}';
    expect(state.view(kim).inProgress.map(title), [
      'solo Lantern Road',
      'watched:$dana Copper Isles',
      'together Velvet Signal|Glass Harbor',
    ]);
    expect(state.view(dana).inProgress.map(title), [
      'watching:$kim Copper Isles',
      'together Glass Harbor',
    ]);
  });

  test('In progress order: last played or start, never a note date', () {
    final ops = MediaOps();
    final played = ops.add('Copper Isles');
    final started = ops.add('Lantern Road');
    final noted = ops.add('Glass Harbor');
    ops.apply(
      (s) => startChanges(s, played, person: kim, started: '2026-01-05'),
    );
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          played,
          source: 'example',
          auto: {'lastPlayed': '2026-12-08'},
        ),
      ],
    );
    ops.apply(
      (s) => startChanges(s, started, person: kim, started: '2026-12-01'),
    );
    ops.apply(
      (s) => startChanges(s, noted, person: kim, started: '2026-03-01'),
    );
    // A note (added today, or imported with any date) doesn't move a game.
    ops.apply((s) => [MediaOps.notes(s, noted, 'Thinking about the ending.')]);
    final rows = ops.state.view(kim).inProgress.single.rows;
    expect(
      [for (final r in rows) '${r.entry.title} ${r.activity}'],
      [
        'Copper Isles 2026-12-08',
        'Lantern Road 2026-12-01',
        'Glass Harbor 2026-03-01',
      ],
    );
  });

  test('Last played: latest of sources, own date and own playthroughs', () {
    final ops = MediaOps();
    final peak = ops.add(
      'Signal Peak',
      auto: {'lastPlayed': '2026-05-03'},
      source: 'example',
    );
    ops.apply((s) => startChanges(s, peak, person: kim, started: '2026-04-20'));
    ops.apply((s) => finishChanges(s, peak, person: kim, date: '2026-05-10'));
    MediaEntry e() => ops.state.entries[peak]!;
    String? show(String? who) => switch (e().lastPlayedOf(who)) {
      null => null,
      final l => '${l.date} ${l.from.name} ${l.sources.join('+')}'.trim(),
    };
    // A finish after the source's date wins and says so.
    expect(show(kim), '2026-05-10 finished');
    expect(show(null), '2026-05-10 finished', reason: 'everyone counts');
    expect(show(dana), '2026-05-03 source example', reason: 'not her run');
    expect(e().lastPlayed, '2026-05-03', reason: 'the field: layers only');
    expect(e().activity(kim), '2026-05-10');

    // A person's date counts only when later than everything else.
    ops.apply(
      (s) => [
        editEntryChange(s, peak, manual: {'lastPlayed': '2026-05-08'})!,
      ],
    );
    expect(show(kim), '2026-05-10 finished');
    ops.apply(
      (s) => [
        editEntryChange(s, peak, manual: {'lastPlayed': '2026-05-20'})!,
      ],
    );
    expect(show(kim), '2026-05-20 person');
    expect(
      e().lastPlayedFloor(kim)?.date,
      '2026-05-10',
      reason: 'what the own date has to beat',
    );

    // A new run's start is play the sources may not have synced yet.
    ops.apply((s) => startChanges(s, peak, person: kim, started: '2026-05-25'));
    expect(show(kim), '2026-05-25 started');

    // A tie names the source; two sources on one day are both named.
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          peak,
          source: 'other',
          auto: {'lastPlayed': '2026-05-25'},
        ),
      ],
    );
    expect(show(kim), '2026-05-25 source other');
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          peak,
          source: 'example',
          auto: {'lastPlayed': '2026-05-25'},
        ),
      ],
    );
    expect(show(kim), '2026-05-25 source example+other');

    // A dropped run ends on its drop date.
    final ford = ops.add('Copper Ford');
    ops.apply((s) => startChanges(s, ford, person: kim, started: '2026-02-01'));
    ops.apply((s) => dropChanges(s, ford, person: kim, date: '2026-03-02'));
    expect(
      ops.state.entries[ford]!.lastPlayedOf(kim)?.from,
      MediaPlayedFrom.dropped,
    );
    expect(ops.state.entries[ford]!.lastPlayedOf(kim)?.date, '2026-03-02');
  });

  test('an Ongoing game is In progress while objectives are open', () {
    final ops = MediaOps();
    final g = ops.add('Endless Meadow');
    ops.apply((s) => startChanges(s, g, person: kim, ongoing: true));
    expect(ops.state.view(kim).ongoing.single.entry.id, g);
    expect(ops.state.view(kim).inProgress, isEmpty);

    ops.apply(
      (s) => [
        autoEntryChange(
          s,
          g,
          source: 'tracker',
          auto: {
            'objectives': {'open': 3, 'label': 'Plan'},
          },
        )!,
      ],
    );
    final row = ops.state.view(kim).inProgress.single.rows.single;
    expect(row.entry.objectives, (open: 3, label: 'Plan'));
    expect(ops.state.view(kim).ongoing, isEmpty);

    ops.apply(
      (s) => [
        autoEntryChange(
          s,
          g,
          source: 'tracker',
          auto: {
            'objectives': {'open': 0, 'label': 'Plan'},
          },
        )!,
      ],
    );
    expect(ops.state.view(kim).ongoing, hasLength(1));

    // Set a goal: a finish line, In progress, then Finished.
    ops.apply((s) => [setGoalChange(s, g, person: kim, goal: 'Credits')]);
    expect(ops.state.view(kim).inProgress.single.rows.single.entry.id, g);
    ops.apply((s) => finishChanges(s, g, person: kim, date: '2026-12-09'));
    expect(ops.state.view(kim).finished.single.entry.id, g);
  });

  test('queues: new rows on top, hidden while played, Drop brings it back', () {
    final ops = MediaOps();
    final a = ops.add('Amber Steps');
    final b = ops.add('Brass Lantern');
    final c = ops.add('Cedar Hollow');
    for (final e in [a, b, c]) {
      ops.apply((s) => [queueAddChange(s, kim, 'Solo', e, kind: 'entry')]);
    }
    List<String> titles() => [
      for (final r in ops.state.view(kim).backlog('Solo')) r.entry!.title,
    ];
    expect(titles(), ['Cedar Hollow', 'Brass Lantern', 'Amber Steps']);

    ops.apply(
      (s) => moveQueueRowChanges(s, kim, 'Solo', a, const MediaQueueTop()),
    );
    ops.apply(
      (s) => moveQueueRowChanges(s, kim, 'Solo', c, MediaQueueAfter(b)),
    );
    expect(titles(), ['Amber Steps', 'Brass Lantern', 'Cedar Hollow']);

    ops.apply((s) => startChanges(s, b, person: kim));
    expect(titles(), ['Amber Steps', 'Cedar Hollow']);
    ops.apply((s) => dropChanges(s, b, person: kim));
    expect(titles(), ['Amber Steps', 'Brass Lantern', 'Cedar Hollow']);

    // Finished: hidden. A plan alone decides nothing (rc.12); planning a
    // replay from the entry page dates the row, so it waits again.
    ops.apply((s) => finishChanges(s, a, person: kim, date: '2026-12-01'));
    expect(titles(), ['Brass Lantern', 'Cedar Hollow']);
    ops.apply((s) => [planChange(s, a, person: kim)]);
    expect(titles(), ['Brass Lantern', 'Cedar Hollow']);
    ops.apply((s) => replayRowChanges(s, a, person: kim, today: '2026-12-10'));
    expect(titles(), ['Amber Steps', 'Brass Lantern', 'Cedar Hollow']);
    expect(ops.state.view(kim).finished.single.entry.id, a);

    // A dropped game with no row goes to the top of the fitting queue.
    final d = ops.add('Dune Relay');
    ops.apply((s) => startChanges(s, d, person: kim, who: [kim, dana]));
    ops.apply((s) => dropChanges(s, d, person: kim));
    expect(ops.state.view(kim).backlog('Together').single.entry!.id, d);
    expect([
      for (final r in ops.state.view(kim).dropped) r.entry.title,
    ], containsAll(['Dune Relay', 'Brass Lantern']));

    // Saved for watching and removal.
    ops.apply((s) => [queueSavedChange(s, kim, c, true)!]);
    expect(ops.state.view(kim).counts['savedForWatching'], 1);
    ops.apply((s) => [queueRemoveChange(s, kim, 'Solo', c)]);
    expect(titles(), ['Amber Steps', 'Brass Lantern']);
  });

  test('runs count their own members; shared lists count together or both', () {
    final ops = MediaOps();
    final one = ops.add('Orbit One', auto: {'released': '2001-01-01'});
    final two = ops.add('Orbit Two', auto: {'released': '2003-01-01'});
    final three = ops.add('Orbit Three', auto: {'released': '2005-01-01'});
    final list = uid(0x100);
    ops.apply(
      (s) => [
        createListChange(
          id: list,
          name: 'Orbit series',
          kind: 'Series',
          owners: [kim, dana],
        ),
        listChange(
          list,
          members: [
            for (final e in [three, one, two]) {'entry': e, 'in': true},
          ],
        ),
      ],
    );
    final run = uid(0x200);
    ops.apply(
      (s) => createRunChanges(
        s,
        id: run,
        list: list,
        person: kim,
        queue: 'Together',
        goal: 'campaigns',
        scope: 'chosen',
        members: {one: true, three: true},
      ),
    );
    var state = ops.state;
    expect(
      [for (final m in state.list(list)!.members) m.entry.title],
      ['Orbit One', 'Orbit Two', 'Orbit Three'],
      reason: 'Series lists sort by release',
    );
    var p = state.runProgress(state.run(run)!);
    expect((p.done, p.total, p.next?.title), (0, 2, 'Orbit One'));
    expect(state.view(kim).backlog('Together').single.run!.id, run);

    // Kim alone: not done on the shared list; together: done.
    ops.apply((s) => finishChanges(s, one, person: kim, date: '2026-01-01'));
    state = ops.state;
    expect(state.listProgress(state.list(list)!, kim).done, 0);
    ops.apply((s) => finishChanges(s, one, person: dana, date: '2026-01-02'));
    ops.apply(
      (s) => [
        playthroughChange(s, two, {
          'id': uid(0x300),
          'state': 'finished',
          'who': sortedPeople([dana, kim]),
          'watchers': <String>[],
          'with': null,
          'goal': null,
          'started': null,
          'finished': '2026-02',
          'level': 'Credits',
          'verdict': null,
          'minutes': null,
          'platform': null,
          'slots': <String>[],
        }),
      ],
    );
    state = ops.state;
    expect(state.listProgress(state.list(list)!, kim).done, 2);
    p = state.runProgress(state.run(run)!);
    expect((p.done, p.total, p.next?.title), (1, 2, 'Orbit Three'));

    // The run starts over from a day (rc.12; a planned replay decides
    // nothing): it no longer counts the earlier finish and the member is
    // Next; the list itself (no run) still counts what was finished.
    ops.apply((s) => [runSinceChange(s, run, '2026-06-01')]);
    ops.apply(
      (s) => [
        playthroughChange(s, one, {
          'id': uid(0x301),
          'state': 'planned',
          'who': sortedPeople([dana, kim]),
          'watchers': <String>[],
          'with': null,
          'goal': null,
          'started': null,
          'finished': null,
          'level': 'unknown',
          'verdict': null,
          'minutes': null,
          'platform': null,
          'slots': <String>[],
        }),
      ],
    );
    state = ops.state;
    p = state.runProgress(state.run(run)!);
    expect((p.done, p.total, p.next?.title), (0, 2, 'Orbit One'));
    expect(state.listProgress(state.list(list)!, kim).done, 2);
  });

  test('layers: manual beats automatic; sums, latest dates, max watched', () {
    final ops = MediaOps();
    final e = ops.add(
      'Harbor Lights',
      type: 'Show',
      auto: {
        'metacritic': 81,
        'lastPlayed': '2026-11-01',
        'playMinutes': 60,
        'episodes': 10,
        'watches': watchesOf({kim: 4}),
      },
      source: 'alpha',
    );
    ops.apply(
      (s) => [
        autoEntryChange(
          s,
          e,
          source: 'beta',
          auto: {
            'lastPlayed': '2026-11-20',
            'playMinutes': 30,
            'watches': watchesOf({dana: 10}),
          },
        )!,
      ],
    );
    ops.apply(
      (s) => [
        editEntryChange(
          s,
          e,
          manual: {
            'metacritic': 90,
            'lastPlayed': '2026-11-10',
            'watches': {
              mediaWatchKey(kim, null, 's1e5'): true,
              mediaWatchKey(kim, null, 's1e6'): true,
            },
          },
        )!,
      ],
    );
    var x = ops.state.entries[e]!;
    expect(x.metacritic, 90);
    expect(x.lastPlayed, '2026-11-20', reason: 'latest across layers');
    expect(x.sourcesOf('lastPlayed'), ['beta']);
    expect(x.playMinutes, 90, reason: 'sum of sources');
    expect(x.sourcesOf('playMinutes'), ['alpha', 'beta']);
    expect(x.watched, {kim: 6, dana: 10});
    expect(ops.state.doneFor(x, dana), isTrue, reason: 'all episodes');
    expect(ops.state.doneFor(x, kim), isFalse);

    // An automatic write of an unchanged value writes nothing.
    expect(
      autoEntryChange(ops.state, e, source: 'alpha', auto: {'metacritic': 81}),
      isNull,
    );
    ops.apply(
      (s) => [
        editEntryChange(
          s,
          e,
          useAuto: [
            'metacritic',
            'watches.${mediaWatchKey(kim, null, 's1e5')}',
          ],
        )!,
      ],
    );
    x = ops.state.entries[e]!;
    expect(x.metacritic, 81);
    expect(x.watched[kim], 5);
  });

  test('synced watches: a watched film or episode is done and leaves the '
      'backlog (rc.8 item 10)', () {
    final ops = MediaOps();
    final film = ops.add(
      'Paper Comet',
      type: 'Movie',
      auto: {
        'watches': watchesOf({kim: 1}, whole: true),
      },
      source: 'jelly',
    );
    final ep = ops.add(
      'Harbor Lights S1E2',
      type: 'Episode',
      auto: {
        'watches': watchesOf({kim: 1}, whole: true),
      },
      source: 'jelly',
    );
    final show = ops.add(
      'Tin Lantern',
      type: 'Show',
      auto: {
        'episodes': 3,
        'watches': watchesOf({kim: 3, dana: 3}),
      },
      source: 'jelly',
    );
    final unseen = ops.add('Quiet Atlas', type: 'Movie');
    for (final e in [film, ep, show, unseen]) {
      ops.apply((s) => queueEntryChanges(s, kim, 'Solo', e));
      ops.apply(
        (s) => queueEntryChanges(s, kim, 'Together', e, household: [kim, dana]),
      );
    }
    var s = ops.state;
    final f = s.entries[film]!, sh = s.entries[show]!;
    expect(s.doneFor(f, kim), isTrue, reason: 'Jellyfin watched {kim: 1}');
    expect(s.doneFor(f, dana), isFalse);
    expect(s.doneFor(s.entries[ep]!, kim), isTrue);
    expect(s.doneFor(s.entries[unseen]!, kim), isFalse);
    expect(s.doneBy(sh, [kim, dana]), isTrue, reason: 'both watched all');
    expect(s.doneBy(f, [kim, dana]), isFalse);
    // Adding a done entry dates its row so it shows; the rows of the ones
    // done before they were queued are therefore visible...
    expect(s.entries[film]!.plannedOf(kim), isNull);
    expect(
      s.queue(kim, 'Solo')!.rows.firstWhere((r) => r.target == film).since,
      s.today,
    );
    // ...and a watch synced after queueing takes the row out.
    final later = ops.add('Brass Meadow', type: 'Movie');
    ops.apply((s) => queueEntryChanges(s, kim, 'Solo', later));
    expect(
      ops.state.view(kim).backlog('Solo').map((r) => r.entry?.title),
      contains('Brass Meadow'),
    );
    ops.apply(
      (s) => [
        autoEntryChange(
          s,
          later,
          source: 'jelly',
          auto: {
            'watches': watchesOf({kim: 1}, whole: true),
          },
        )!,
      ],
    );
    s = ops.state;
    expect(
      s.view(kim).backlog('Solo').map((r) => r.entry?.title),
      isNot(contains('Brass Meadow')),
    );
    expect(
      s.view(kim).backlog('Solo').map((r) => r.entry?.title),
      contains('Quiet Atlas'),
    );
  });

  test('a show watched partway is In progress by itself; Drop stops it, '
      'Finish records it (rc.8 item 9)', () {
    final ops = MediaOps();
    final show = ops.add(
      'Tin Lantern',
      type: 'Show',
      auto: {
        'episodes': 8,
        'watches': watchesOf({kim: 3}, day: '2026-12-01'),
      },
      source: 'jelly',
    );
    final film = ops.add('Paper Comet', type: 'Movie');
    ops.apply((s) => queueEntryChanges(s, kim, 'Solo', show));
    ops.apply(
      (s) =>
          queueEntryChanges(s, kim, 'Together', show, household: [kim, dana]),
    );
    var s = ops.state;
    final row = s.view(kim).inProgress.single.rows.single;
    expect(s.view(kim).inProgress.single.company, MediaCompany.solo);
    expect(row.entry.id, show);
    expect(row.playthrough.derived, isTrue);
    expect(s.entries[show]!.playthroughs, isEmpty, reason: 'never stored');
    expect(s.view(dana).inProgress, isEmpty);
    expect(s.view(kim).backlog('Solo'), isEmpty, reason: 'it is going');
    expect(
      s.view(kim).backlog('Together'),
      hasLength(1),
      reason: 'Dana has not started it',
    );
    expect(s.entries[film]!.watchingOf(kim), isNull);
    // Drop: a dropped playthrough, out of In progress, row back.
    ops.apply((s) => dropChanges(s, show, person: kim, date: '2026-12-15'));
    s = ops.state;
    expect(s.view(kim).inProgress, isEmpty);
    expect(s.entries[show]!.playthroughs.single.state, 'dropped');
    expect(s.entries[show]!.playthroughs.single.who, [kim]);
    expect(s.view(kim).backlog('Solo'), hasLength(1));
    // More episodes synced after a drop don't restart it by themselves.
    ops.apply(
      (s) => [
        autoEntryChange(
          s,
          show,
          source: 'jelly',
          auto: {
            'watches': watchesOf({kim: 5}),
          },
        )!,
      ],
    );
    expect(ops.state.view(kim).inProgress, isEmpty);
    // Finish of a partway show with no run records a new playthrough.
    final other = ops.add(
      'Glass Harbor',
      type: 'Season',
      auto: {
        'episodes': 4,
        'watches': watchesOf({kim: 2}),
      },
      source: 'jelly',
    );
    final derived = ops.state.entries[other]!.watchingOf(kim)!;
    ops.apply(
      (s) => finishChanges(
        s,
        other,
        person: kim,
        date: '2026-12-15',
        playthroughId: derived.id,
      ),
    );
    final done = ops.state.entries[other]!;
    expect(done.playthroughs.single.state, 'finished');
    expect(done.playthroughs.single.id, isNot(derived.id));
    expect(ops.state.doneFor(done, kim), isTrue);
    expect(done.watchingOf(kim), isNull, reason: 'Finish ends it');
    expect(ops.state.view(kim).inProgress, isEmpty);
  });

  test('add-ons: offered, undecided, Leave off, included as own entry', () {
    final ops = MediaOps(today: '2026-12-10');
    final g = ops.add(
      'Sky Forge',
      auto: {
        'ids': {'igdb': '500'},
        'addons': [
          {'id': '501', 'name': 'Sky Forge: Ember', 'ratings': 40},
          {'id': '502', 'name': 'Sky Forge: Frost', 'released': '2026-06-01'},
          {'id': '503', 'name': 'Sky Forge: Skins', 'ratings': 2},
        ],
      },
      source: 'igdb',
    );
    var e = ops.state.entries[g]!;
    expect(e.offeredAddons(ops.today).map((a) => a.id), ['501', '502']);
    expect(e.undecidedAddons(ops.today), hasLength(2));

    ops.apply((s) => addonDecisionChanges(s, g, {'501': 'included'}));
    final ember = mediaCatalogEntryId('igdb', '501');
    final state = ops.state;
    expect(state.entries[ember]!.addonOf, g);
    expect(state.addonsOf[g]!.single.id, ember);
    ops.apply((s) => [leaveAddonsOffChange(s, g)!]);
    e = ops.state.entries[g]!;
    expect(e.addonDecisions, {'501': 'included', '502': 'skipped'});
    expect(e.undecidedAddons(ops.today), isEmpty);
  });

  test('hidden by filter: old, rarely rated catalogue members only', () {
    final ops = MediaOps(today: '2026-12-10');
    final rare = ops.add(
      'Old Rare',
      auto: {'released': '2010-01-01', 'igdbRatings': 3},
    );
    final rated = ops.add(
      'Old Rated',
      auto: {'released': '2010-01-01', 'igdbRatings': 80},
    );
    final mine = ops.add(
      'Old Mine',
      auto: {'released': '2010-01-01', 'igdbRatings': 1},
    );
    final pack = ops.add('A Pack', auto: {'gameType': 'pack'});
    final list = uid(0x400);
    ops.apply(
      (s) => [
        createListChange(id: list, name: 'Studio', kind: 'Developer'),
        listChange(
          list,
          members: [
            {'entry': rare, 'auto': true},
            {'entry': rated, 'auto': true},
            {'entry': pack, 'auto': true},
            {'entry': mine, 'in': true},
          ],
        ),
      ],
    );
    final l = ops.state.list(list)!;
    expect([for (final m in l.members) m.entry.title]..sort(), [
      'Old Mine',
      'Old Rated',
    ]);
    expect([for (final m in l.hidden) m.entry.title], ['Old Rare']);
  });

  test('a Together run counts a member each person finished', () {
    final ops = MediaOps();
    final a = ops.add('Rift One', auto: {'released': '2001-01-01'});
    final b = ops.add('Rift Two', auto: {'released': '2002-01-01'});
    final c = ops.add('Rift Three', auto: {'released': '2003-01-01'});
    final list = uid(0x110);
    ops.apply(
      (s) => [
        createListChange(id: list, name: 'Rift series', kind: 'Series'),
        listChange(
          list,
          members: [
            for (final e in [a, b, c]) {'entry': e, 'in': true},
          ],
        ),
      ],
    );
    final together = uid(0x210), solo = uid(0x211);
    ops.apply(
      (s) => createRunChanges(
        s,
        id: together,
        list: list,
        person: kim,
        queue: 'Together',
        household: [kim, dana],
      ),
    );
    ops.apply(
      (s) =>
          createRunChanges(s, id: solo, list: list, person: kim, queue: 'Solo'),
    );
    // Kim finished all three alone: done solo, not by both.
    for (final e in [a, b, c]) {
      ops.apply((s) => finishChanges(s, e, person: kim, date: '2025-01-01'));
    }
    var state = ops.state;
    var t = state.runProgress(state.run(together)!);
    expect((t.done, t.total, t.next?.title), (0, 3, 'Rift One'));
    final s0 = state.runProgress(state.run(solo)!);
    expect((s0.done, s0.next), (3, null));

    // Finished with Dana, and one with someone from outside.
    ops.apply(
      (s) =>
          startChanges(s, a, person: kim, who: [kim, dana], started: '2026-01'),
    );
    ops.apply((s) => finishChanges(s, a, person: kim, date: '2026-02'));
    ops.apply(
      (s) => startChanges(
        s,
        b,
        person: kim,
        withText: 'a friend',
        started: '2026-03',
      ),
    );
    ops.apply((s) => finishChanges(s, b, person: kim, date: '2026-04'));
    state = ops.state;
    t = state.runProgress(state.run(together)!);
    expect(
      (t.done, t.next?.title),
      (1, 'Rift Two'),
      reason: 'Dana has not finished Rift Two',
    );
    // Each of them, separately, counts too (decided 2026-12-21).
    ops.apply((s) => finishChanges(s, b, person: dana, date: '2026-05-01'));
    state = ops.state;
    t = state.runProgress(state.run(together)!);
    expect((t.done, t.next?.title), (2, 'Rift Three'));
  });

  test('hidden by filter never hides what a person added or touched', () {
    final ops = MediaOps(today: '2026-12-10');
    Map<String, Object?> old() => {'released': '2010-01-01', 'igdbRatings': 2};
    final plain = ops.add('Dust Plain', auto: old());
    final noted = ops.add('Dust Noted', auto: old());
    final owned = ops.add('Dust Owned', auto: old());
    final manual = ops.add('Dust Manual', auto: old());
    final queued = ops.add('Dust Queued', auto: old());
    final list = uid(0x410);
    ops.apply(
      (s) => [
        createListChange(id: list, name: 'Dust studio', kind: 'Developer'),
        listChange(
          list,
          members: [
            for (final e in [plain, noted, owned, manual, queued])
              {'entry': e, 'auto': true},
          ],
        ),
      ],
    );
    List<String> hidden() =>
        [for (final m in ops.state.list(list)!.hidden) m.entry.title]..sort();
    expect(hidden(), hasLength(5));
    ops.apply(
      (s) => [
        MediaOps.notes(s, noted, 'try co-op'),
        ownedChange(s, owned, {
          'id': uid(0x502),
          'platform': 'PC',
          'format': 'digital',
        }),
        editEntryChange(s, manual, manual: {'metacritic': 70})!,
        queueAddChange(s, kim, 'Solo', queued, kind: 'entry'),
      ],
    );
    expect(hidden(), ['Dust Plain']);
    // Removing the queue row hides it again.
    ops.apply((s) => [queueRemoveChange(s, kim, 'Solo', queued)]);
    expect(hidden(), ['Dust Plain', 'Dust Queued']);
  });

  test('Choose match: any catalogue link settles it; matches carry covers', () {
    final ops = MediaOps();
    final show = ops.add(
      'Quiet Harbor',
      type: 'Show',
      auto: {
        'matches': [
          {
            'id': 'tv:11',
            'name': 'Quiet Harbor',
            'released': '2019-04-01',
            'cover': {'provider': 'tmdb', 'id': 'abc123'},
          },
          {'id': 'tv:12', 'name': 'Quiet Harbor (2024)'},
        ],
      },
      source: 'tmdb',
    );
    var e = ops.state.entries[show]!;
    expect(e.needsMatch, isTrue);
    expect(e.matches.first.cover, {'provider': 'tmdb', 'id': 'abc123'});
    expect(ops.state.view(kim).counts['chooseMatch'], 1);
    ops.apply(
      (s) => [
        editEntryChange(
          s,
          show,
          manual: {
            'ids': {'tmdb': 'tv:11'},
          },
        )!,
      ],
    );
    e = ops.state.entries[show]!;
    expect(e.needsMatch, isFalse);
    expect(ops.state.view(kim).counts['chooseMatch'], 0);
  });

  test('unreleased add-ons are not offered until they are out', () {
    final ops = MediaOps(today: '2026-12-10');
    final g = ops.add(
      'Ash Crown',
      auto: {
        'addons': [
          {'id': '601', 'name': 'Ash Crown: Soon', 'released': '2027-03-01'},
          {'id': '602', 'name': 'Ash Crown: Rated', 'ratings': 50},
          {
            'id': '603',
            'name': 'Ash Crown: Rated Soon',
            'released': '2027-01-01',
            'ratings': 50,
          },
        ],
      },
      source: 'igdb',
    );
    final e = ops.state.entries[g]!;
    expect(e.offeredAddons('2026-12-10').map((a) => a.id), ['602']);
    expect(e.offeredAddons('2027-03-02').map((a) => a.id), [
      '601',
      '602',
      '603',
    ]);
  });

  test('sources and settings: own records, real changes only', () {
    final ops = MediaOps();
    expect(
      () => sourceChange(ops.state, 'igdb', {'name': 'x'}),
      throwsA(isA<MediaInputFailure>()),
    );
    ops.apply(
      (s) => [
        sourceChange(s, 'tracker', {'name': 'Tracker', 'schedule': 'hourly'})!,
      ],
    );
    expect(ops.state.sources['tracker']!.schedule, 'hourly');
    expect(sourceChange(ops.state, 'tracker', {'schedule': 'hourly'}), isNull);
    ops.apply((s) => [settingChange(s, 'igdb.clientId', 'invented-id')!]);
    expect(ops.state.setting('igdb.clientId'), 'invented-id');
    expect(settingChange(ops.state, 'igdb.clientId', 'invented-id'), isNull);
    ops.apply((s) => [settingChange(s, 'igdb.clientId', null)!]);
    expect(ops.state.settingsSet, isEmpty);
  });

  test('the projection is the same in any record order', () {
    final ops = MediaOps();
    final a = ops.add('Order One', writer: writerA);
    final b = ops.add('Order Two', writer: writerB);
    ops.apply((s) => [queueAddChange(s, kim, 'Solo', a, kind: 'entry')]);
    ops.apply(
      (s) => [queueAddChange(s, kim, 'Solo', b, kind: 'entry')],
      writer: writerB,
    );
    ops.apply((s) => startChanges(s, a, person: kim, started: '2026-03'));
    ops.apply((s) => [MediaOps.notes(s, b, 'Second chapter')], writer: writerB);
    ops.apply(
      (s) => [
        sourceChange(s, 'tracker', {'name': 'Tracker'})!,
      ],
    );
    ops.apply((s) => [settingChange(s, 'tmdb.apiKey', 'invented')!]);
    final expected = _fold(ops.all, ops.today);
    expect(_fold(ops.all.reversed.toList(), ops.today), expected);
    for (var seed = 0; seed < 5; seed++) {
      expect(_fold([...ops.all]..shuffle(Random(seed)), ops.today), expected);
    }
  });
}
