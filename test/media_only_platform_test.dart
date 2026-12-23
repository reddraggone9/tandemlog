import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_platforms.dart';
import 'package:tandemlog/media/media_rows.dart';
import 'package:tandemlog/media/media_state.dart';

import 'support/media_ops.dart';

/// design/media.md §13 "The only platform" (request 2026-12-23): a game that
/// came out on one platform needs no choice. Invented titles only.
const _ps3 = 'PlayStation 3', _pc = 'PC (Microsoft Windows)', _wii = 'Wii';

String _game(
  MediaOps ops,
  String title,
  List<String> platforms, {
  String id = '1',
  String type = 'main',
  List<Map<String, Object?>> versions = const [],
  String? remakeOf,
}) => ops.add(
  title,
  source: 'igdb',
  auto: {
    'ids': {'igdb': id},
    'platforms': platforms,
    'gameType': type,
    if (versions.isNotEmpty) 'versions': versions,
    if (remakeOf != null) 'remakeOf': {'provider': 'igdb', 'id': remakeOf},
  },
);

Map<String, Object?> _version(String id, String type) => {
  'id': id,
  'name': 'Version $id',
  'gameType': type,
};

String? _only(MediaOps ops, String id) =>
    ops.state.onlyPlatform(ops.state.entries[id]!)?.name;

void _own(
  MediaOps ops,
  String id,
  String platform, {
  String? person,
  int n = 1,
}) => ops.apply(
  (s) => [
    ownedChange(s, id, {
      'id': uid(0x900 + n),
      'platform': platform,
      'format': 'physical',
      'person': ?person,
    }),
  ],
);

void main() {
  test('one platform and no other version: shown, and recorded by Start', () {
    final ops = MediaOps();
    final id = _game(ops, 'Tin Paladin', [_ps3]);
    expect(ops.state.onlyPlatform(ops.state.entries[id]!), (
      name: _ps3,
      igdb: '9',
    ));
    final e = ops.state.entries[id]!;
    expect(
      mediaBacklogLine(e, person: kim, only: ops.state.onlyPlatform(e)),
      'on PS3',
    );
    // A plan without a platform stores none; Start does.
    ops.apply((s) => [planChange(s, id, person: kim, goal: 'every relic')]);
    expect(ops.state.entries[id]!.plannedOf(kim)!.platform, isNull);
    ops.apply((s) => startChanges(s, id, person: kim, started: '2026-12-10'));
    final p = ops.state.entries[id]!.activeOf(kim)!;
    expect((p.platform, p.platformIgdb, p.goal), (_ps3, '9', 'every relic'));
    // A run with other company starts new, with it too.
    ops.apply((s) => startChanges(s, id, person: kim, who: [kim, dana]));
    expect(
      ops.state.entries[id]!
          .activeWith(
            kim,
            mediaCompanyKey(
              person: kim,
              who: [kim, dana],
              watchers: const [],
              withText: null,
            )!,
          )!
          .platform,
      _ps3,
    );
  });

  test('a planned or given platform wins', () {
    final ops = MediaOps();
    final a = _game(ops, 'Tin Paladin', [_ps3]);
    ops.apply((s) => [planChange(s, a, person: kim, platform: 'Cloud box')]);
    ops.apply((s) => startChanges(s, a, person: kim));
    final p = ops.state.entries[a]!.activeOf(kim)!;
    expect((p.platform, p.platformIgdb), ('Cloud box', null));
    final b = _game(ops, 'Clay Courier', [_ps3], id: '2');
    ops.apply((s) => startChanges(s, b, person: kim, platform: 'Cloud box'));
    expect(ops.state.entries[b]!.activeOf(kim)!.platform, 'Cloud box');
  });

  test('a game with another version is a choice, also when the catalogue '
      'files it as a game of its own; editions are not versions', () {
    final ops = MediaOps();
    // The port lists only its own console.
    final port = _game(ops, 'Dusk Rider', [_wii], type: 'port');
    final ported = _game(
      ops,
      'Dusk Rider',
      ['Nintendo GameCube'],
      id: '2',
      versions: [_version('1', 'port')],
    );
    final remade = _game(ops, 'Moss Keep', [_ps3], id: '3');
    expect(_only(ops, remade), _ps3);
    final remake = _game(
      ops,
      'Moss Keep',
      [_pc],
      id: '4',
      type: 'remake',
      remakeOf: '3',
    );
    for (final id in [port, ported, remade, remake]) {
      expect(_only(ops, id), isNull);
    }
    final deluxe = _game(
      ops,
      'Fern Circuit',
      [_ps3],
      id: '5',
      versions: [_version('6', 'main'), _version('7', 'bundle')],
    );
    expect(_only(ops, deluxe), _ps3);
    // Several platforms, or none known.
    expect(_only(ops, _game(ops, 'Ash Line', [_ps3, _pc], id: '8')), isNull);
    expect(_only(ops, ops.add('Typed Only')), isNull);
    // Only games.
    expect(
      _only(
        ops,
        ops.add(
          'Reel',
          type: 'Movie',
          auto: {
            'platforms': [_ps3],
          },
        ),
      ),
      isNull,
    );
    // A later port makes it a choice again; what Start recorded stays.
    ops.apply((s) => startChanges(s, deluxe, person: kim));
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          deluxe,
          source: 'igdb',
          auto: {
            'platforms': [_ps3, _pc],
          },
        ),
      ],
    );
    expect(_only(ops, deluxe), isNull);
    expect(ops.state.entries[deluxe]!.activeOf(kim)!.platform, _ps3);
  });

  test('a copy or playthrough elsewhere shows the catalogue missed one', () {
    final ops = MediaOps();
    final a = _game(ops, 'Tin Paladin', [_ps3]);
    _own(ops, a, 'PS3', person: kim);
    expect(_only(ops, a), _ps3, reason: 'typed, but the same platform');
    final b = _game(ops, 'Clay Courier', [_ps3], id: '2');
    _own(ops, b, _ps3, person: kim, n: 2);
    expect(_only(ops, b), _ps3);
    final c = _game(ops, 'Ash Line', [_ps3], id: '3');
    ops.apply(
      (s) => finishChanges(s, c, person: dana, date: '2020', platform: _pc),
    );
    expect(_only(ops, c), isNull);
  });

  test('an edition out on another platform makes it a choice, from the game '
      'and from the edition', () {
    final ops = MediaOps();
    Map<String, Object?> edition(String id, List<String> platforms) => {
      ..._version(id, 'main'),
      'platforms': platforms,
    };
    // The catalogue stores a version's platforms by their short names.
    final wide = _game(
      ops,
      'Fern Circuit',
      [_ps3],
      versions: [
        edition('2', ['PS3', 'Switch']),
      ],
    );
    final its = _game(ops, 'Fern Circuit: Gold', [_ps3], id: '2');
    expect(_only(ops, wide), isNull);
    expect(_only(ops, its), isNull);
    final same = _game(
      ops,
      'Moss Keep',
      [_ps3],
      id: '3',
      versions: [
        edition('4', ['PS3']),
      ],
    );
    final gold = _game(ops, 'Moss Keep: Gold', [_ps3], id: '4');
    expect(_only(ops, same), _ps3);
    expect(_only(ops, gold), _ps3);
  });

  test('a run going without one keeps it when it ends; an old finish added '
      'later does not get one', () {
    for (final drop in [false, true]) {
      final ops = MediaOps();
      final id = _game(ops, 'Tin Paladin', [_ps3]);
      ops.apply(
        (s) => [
          playthroughChange(s, id, {
            'id': newMediaId(),
            'state': 'inProgress',
            'who': [kim],
            'watchers': <String>[],
          }),
        ],
      );
      ops.apply(
        (s) => drop
            ? dropChanges(s, id, person: kim, date: '2026-12-10')
            : finishChanges(s, id, person: kim, date: '2026-12-10'),
      );
      final p = ops.state.entries[id]!.playthroughs.single;
      expect((p.platform, p.platformIgdb), (_ps3, '9'));
    }
    final ops = MediaOps();
    final id = _game(ops, 'Tin Paladin', [_ps3]);
    ops.apply((s) => finishChanges(s, id, person: kim, date: '2015'));
    expect(ops.state.entries[id]!.playthroughs.single.platform, isNull);
  });

  test('a choice, but every copy the person has is for one platform: '
      'suggested, not recorded by Start', () {
    final ops = MediaOps();
    final id = _game(ops, 'Ash Line', [_ps3, _pc]);
    MediaOnlyPlatform? copy(String person) =>
        ops.state.copyPlatform(ops.state.entries[id]!, person);
    expect(copy(kim), isNull);
    _own(ops, id, _pc, person: kim);
    expect(copy(kim)?.name, _pc);
    expect(copy(dana), isNull, reason: 'the copy is not hers');
    expect(_only(ops, id), isNull);
    ops.apply((s) => startChanges(s, id, person: kim));
    expect(ops.state.entries[id]!.activeOf(kim)!.platform, isNull);
    _own(ops, id, _ps3, person: kim, n: 2);
    expect(copy(kim), isNull);
    // With another version, the copy may be of either.
    final port = _game(ops, 'Dusk Rider', [_wii, _pc], id: '2', type: 'port');
    _own(ops, port, _wii, person: kim, n: 3);
    expect(ops.state.copyPlatform(ops.state.entries[port]!, kim), isNull);
  });
}
