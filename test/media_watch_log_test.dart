import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';

// rc.12 watches (design/media.md §3 "Watches"), on invented data. A source
// records each watch with its day and its person (request 2026-12-21: "I
// would have thought the … watched sync would record when each episode was
// watched and who watched it, so there wouldn't be any confusion about the
// date for each individual watch of an episode or the person who watched
// it"), and a run that counts from a date ticks from that with no Finish.

const _since = '2026-12-20';

String _title(
  MediaOps ops,
  String title,
  String type, {
  int? episodes,
  String? tmdb,
  Map<String, Object?> auto = const {},
}) => ops.add(
  title,
  type: type,
  auto: {
    'released': '2001-01-01',
    'episodes': ?episodes,
    if (tmdb != null) 'ids': {'tmdb': tmdb},
    ...auto,
  },
);

/// The source reports [keys] watched by [who] on [day] (`s1e2`, or null for
/// a film or an episode).
void _watch(
  MediaOps ops,
  String entry,
  String who,
  String day, [
  List<String?> episodes = const [null],
]) => ops.apply(
  (s) => [
    ?autoEntryChange(
      s,
      entry,
      source: 'example',
      auto: {
        'watches': {for (final e in episodes) mediaWatchKey(who, day, e): true},
      },
    ),
  ],
);

String _run(
  MediaOps ops,
  List<String> entries, {
  required int base,
  String queue = 'Solo',
  String? since = _since,
}) {
  final list = uid(base), run = uid(base + 1);
  ops.apply(
    (s) => [
      createListChange(id: list, name: 'List $base', kind: 'Other'),
      listChange(
        list,
        members: [
          for (final (i, e) in entries.indexed)
            {'entry': e, 'in': true, 'manualPosition': i},
        ],
      ),
    ],
  );
  ops.apply(
    (s) => createRunChanges(
      s,
      id: run,
      list: list,
      person: kim,
      queue: queue,
      household: [kim, dana],
    ),
  );
  if (since != null) ops.apply((s) => [runSinceChange(s, run, since)]);
  return run;
}

int _done(MediaOps ops, String run) =>
    ops.state.runProgress(ops.state.run(run)!).done;

void main() {
  test("Dana's rewatch doesn't tick Kim's run; Kim's own watch does", () {
    final ops = MediaOps(today: '2026-12-28');
    final film = _title(
      ops,
      'Paper Moon Run',
      'Movie',
      auto: {
        'watched': {kim: 1, dana: 1},
        'lastPlayed': '2024-05-01',
      },
    );
    _watch(ops, film, kim, '2024-05-01');
    final solo = _run(ops, [film], base: 0x100);
    final together = _run(ops, [film], base: 0x200, queue: 'Together');
    _watch(ops, film, dana, '2026-12-22');
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          film,
          source: 'example',
          auto: {'lastPlayed': '2026-12-22'},
        ),
      ],
    );
    expect(_done(ops, solo), 0);
    expect(_done(ops, together), 0);
    _watch(ops, film, kim, '2026-12-24');
    expect(_done(ops, solo), 1);
    expect(_done(ops, together), 1, reason: 'each of them, separately');
  });

  test('a title Dana watched and Kim never dated is not ticked for Kim', () {
    final ops = MediaOps(today: '2026-12-28');
    final film = _title(
      ops,
      'Paper Moon Run',
      'Movie',
      auto: {
        'watched': {kim: 1, dana: 1},
        'lastPlayed': '2026-12-22',
      },
    );
    final run = _run(ops, [film], base: 0x100);
    // Imported, nothing recorded yet: the title's date is all there is.
    expect(_done(ops, run), 1);
    _watch(ops, film, dana, '2026-12-22');
    expect(_done(ops, run), 0);
  });

  test('a show ticks once every episode was watched on or after the day', () {
    final ops = MediaOps(today: '2026-12-28');
    final show = _title(
      ops,
      'Harbor Lights',
      'Show',
      episodes: 3,
      auto: {
        'watched': {kim: 3},
      },
    );
    _watch(ops, show, kim, '2024-05-01', ['s1e1', 's1e2', 's2e1']);
    final dated = _run(ops, [show], base: 0x100);
    final any = _run(ops, [show], base: 0x200, since: null);
    expect(_done(ops, any), 1);
    expect(_done(ops, dated), 0);
    _watch(ops, show, kim, '2026-12-20', ['s1e1']);
    // One episode twice is one episode.
    _watch(ops, show, kim, '2026-12-21', ['s1e1', 's1e2']);
    expect(_done(ops, dated), 0);
    _watch(ops, show, dana, '2026-12-22', ['s2e1']);
    expect(_done(ops, dated), 0, reason: "Dana's watch isn't Kim's");
    _watch(ops, show, kim, '2026-12-22', ['s2e1']);
    expect(_done(ops, dated), 1);
  });

  test("a season's and an episode's watches count the same way", () {
    final ops = MediaOps(today: '2026-12-28');
    final season = _title(
      ops,
      'Harbor Lights: Season 2',
      'Season',
      episodes: 2,
    );
    final episode = _title(
      ops,
      'Harbor Lights S01E03',
      'Episode',
      tmdb: 'tv/501/season/1/episode/3',
    );
    final run = _run(ops, [season, episode], base: 0x100);
    _watch(ops, episode, kim, '2026-12-21');
    expect(_done(ops, run), 1);
    _watch(ops, season, kim, '2026-12-21', ['s2e1', 's2e2']);
    expect(_done(ops, run), 2);
  });

  test("a show counts its Episode entries watched in the app too", () {
    final ops = MediaOps(today: '2026-12-28');
    final show = _title(
      ops,
      'Harbor Lights',
      'Show',
      episodes: 2,
      tmdb: 'tv:501',
    );
    final one = _title(
      ops,
      'Harbor Lights S01E01',
      'Episode',
      tmdb: 'tv/501/season/1/episode/1',
    );
    final run = _run(ops, [show], base: 0x100);
    _watch(ops, show, kim, '2026-12-22', ['s1e2']);
    ops.apply((s) => watchedChanges(s, one, person: kim, date: '2026-12-21'));
    expect(_done(ops, run), 1);
  });

  test('starting a rewatch keeps a title done where no date is set', () {
    // The source drops its count while a rewatch is going.
    final ops = MediaOps(today: '2026-12-28');
    final film = _title(
      ops,
      'Paper Moon Run',
      'Movie',
      auto: {
        'watched': {kim: 1},
      },
    );
    _watch(ops, film, kim, '2024-05-01');
    final run = _run(ops, [film], base: 0x100, since: null);
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          film,
          source: 'example',
          auto: {
            'watched': {kim: 0},
          },
        ),
      ],
    );
    expect(_done(ops, run), 1);
  });

  test('Last watched is the person\'s own', () {
    final ops = MediaOps(today: '2026-12-28');
    final film = _title(
      ops,
      'Paper Moon Run',
      'Movie',
      auto: {'lastPlayed': '2026-12-22'},
    );
    final never = _title(
      ops,
      'Other Film',
      'Movie',
      auto: {'lastPlayed': '2026-12-22'},
    );
    _watch(ops, film, kim, '2024-05-01');
    _watch(ops, film, dana, '2026-12-22');
    _watch(ops, never, dana, '2026-12-22');
    final e = ops.state.entries[film]!;
    expect(e.lastPlayedOf(kim)?.date, '2024-05-01');
    expect(e.lastPlayedOf(kim)?.sources, ['example']);
    expect(e.lastPlayedOf(dana)?.date, '2026-12-22');
    expect(e.lastPlayedOf(null)?.date, '2026-12-22');
    expect(ops.state.entries[never]!.lastPlayedOf(kim), isNull);
    expect(e.watches, [
      (person: dana, day: '2026-12-22', episode: null),
      (person: kim, day: '2024-05-01', episode: null),
    ]);
  });

  test('a watch taken back is gone; Undo of the record too', () {
    final ops = MediaOps(today: '2026-12-28');
    final film = _title(ops, 'Paper Moon Run', 'Movie');
    final run = _run(ops, [film], base: 0x100);
    _watch(ops, film, kim, '2026-12-21');
    expect(_done(ops, run), 1);
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          film,
          source: 'example',
          auto: {
            'watches': {mediaWatchKey(kim, '2026-12-21'): null},
          },
        ),
      ],
    );
    expect(_done(ops, run), 0);
    expect(ops.state.entries[film]!.watches, isEmpty);
  });

  test('a rewatch counts its own person\'s episodes since it started', () {
    final ops = MediaOps(today: '2026-12-28');
    final show = _title(
      ops,
      'Harbor Lights',
      'Show',
      episodes: 3,
      auto: {
        'watched': {kim: 3},
      },
    );
    _watch(ops, show, kim, '2024-05-01', ['s1e1', 's1e2', 's1e3']);
    ops.apply((s) => startChanges(s, show, person: kim, started: _since));
    _watch(ops, show, kim, '2026-12-21', ['s1e1']);
    _watch(ops, show, dana, '2026-12-21', ['s1e1', 's1e2']);
    final MediaState s = ops.state;
    expect(s.runWatched(s.entries[show]!, kim), 1);
  });

  test('the format holds a person, a whole day and an episode', () {
    void check(Object? value, {bool manual = false}) =>
        validateMediaLayerField('watches', value, manual: manual);
    check({'$kim/2026-12-21': true, '$kim/2026-12-21/s0e1': true});
    check({'$kim/2026-12-21': null});
    for (final bad in <Object>[
      <String, Object?>{},
      {'$kim/2026-12-21': 1},
      {'Kim/2026-12-21': true},
      {'$kim/2026-12': true},
      {'$kim/2026-02-31': true},
      {'$kim/2026-12-21/3': true},
      {'$kim/2026-12-21/s01e01': true},
      [1],
    ]) {
      expect(() => check(bad), throwsFormatException, reason: '$bad');
    }
    expect(
      () => check({'$kim/2026-12-21': true}, manual: true),
      throwsFormatException,
      reason: 'a person records a finished viewing instead',
    );
  });
}
