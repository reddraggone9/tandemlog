import 'dart:collection';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/domain/layered_map.dart';

/// Counts how often it is walked, as every copy of it does.
class _Walked extends MapView<int, int> {
  _Walked(super.map);
  int walks = 0;
  @override
  Iterable<int> get keys {
    walks++;
    return super.keys;
  }

  @override
  Iterable<MapEntry<int, int>> get entries {
    walks++;
    return super.entries;
  }

  @override
  void forEach(void Function(int key, int value) action) {
    walks++;
    super.forEach(action);
  }
}

void main() {
  test('additions read like a plain map and leave earlier maps unchanged', () {
    final random = Random(7);
    var plain = {for (var i = 0; i < 20; i++) 'k$i': i};
    var layered = LayeredMap.owning(Map.of(plain));
    final earlier = <(Map<String, int>, LayeredMap<String, int>)>[];
    for (var round = 0; round < 400; round++) {
      earlier.add((plain, layered));
      // New keys, replaced base keys and replaced recent keys.
      final added = {
        for (var i = 0; i < random.nextInt(5); i++)
          'k${random.nextInt(600)}': round * 10 + i,
      };
      plain = {...plain, ...added};
      layered = layered.adding(added);
      // Branch from an older map, as a save after a dry run does.
      if (round % 50 == 49) (plain, layered) = earlier[round - 3];
    }
    earlier.add((plain, layered));
    for (final (expected, actual) in earlier) {
      expect(actual.length, expected.length);
      expect(actual.keys.toList(), expected.keys.toList());
      expect(actual.values.toList(), expected.values.toList());
      expect(actual.containsKey('absent'), isFalse);
      expect(actual['absent'], isNull);
      expect(MapKeySet(actual), expected.keys.toSet());
      expect(MapKeySet(actual).length, expected.length);
    }
  });

  test('an addition copies recent entries only, until it folds them in', () {
    final large = _Walked({for (var i = 0; i < 5000; i++) i: i});
    var map = LayeredMap.owning(large);
    final base = map.keys;
    for (var i = 0; i < LayeredMap.maximumRecent; i++) {
      map = map.adding({5000 + i: i});
    }
    expect(map.length, 5000 + LayeredMap.maximumRecent);
    expect(base.length, 5000);
    expect(large.walks, 1, reason: 'only by reading its keys above');
    final folded = map.adding({-1: -1});
    expect(large.walks, greaterThan(1));
    expect(folded.length, map.length + 1);
    expect(folded.keys.last, -1);
    expect(map.containsKey(-1), isFalse);
  });

  test('neither the map nor its keys can be changed', () {
    final map = LayeredMap.owning({'a': 1}).adding({'b': 2});
    expect(() => map['c'] = 3, throwsUnsupportedError);
    expect(() => map.remove('a'), throwsUnsupportedError);
    final keys = MapKeySet(map);
    expect(() => keys.add('c'), throwsUnsupportedError);
    expect(() => keys.remove('a'), throwsUnsupportedError);
    expect(keys.clear, throwsUnsupportedError);
    expect(keys.lookup('b'), 'b');
    expect(keys.lookup('c'), isNull);
    expect(keys.toSet()..add('c'), {'a', 'b', 'c'});
  });
}
