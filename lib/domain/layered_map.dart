import 'dart:collection';

/// An unmodifiable map for state that grows by small additions, such as an
/// index over a whole history. [adding] shares the large part with this map
/// and copies only the recent additions, so its cost follows the additions
/// and not the history. Every earlier map stays valid and unchanged: a dry run
/// or an abandoned save can be followed by another addition to the same map.
///
/// Keys iterate as in a plain map that got the same assignments.
final class LayeredMap<K, V> extends UnmodifiableMapBase<K, V> {
  /// Takes ownership of [entries]; the caller must not change it afterwards.
  LayeredMap.owning(Map<K, V> entries) : this._(entries, const {}, 0);
  LayeredMap._(this._base, this._recent, this._newKeys);

  /// Recent additions are folded into a new base beyond this many. That one
  /// addition copies everything, as every addition would without layers.
  static const maximumRecent = 256;

  final Map<K, V> _base, _recent;

  /// Keys of [_recent] that [_base] lacks; the others replace a base value.
  final int _newKeys;

  LayeredMap<K, V> adding(Map<K, V> entries) {
    if (entries.isEmpty) return this;
    if (_recent.length + entries.length > maximumRecent) {
      return LayeredMap.owning({..._base, ..._recent, ...entries});
    }
    var newKeys = _newKeys;
    for (final key in entries.keys) {
      if (!_recent.containsKey(key) && !_base.containsKey(key)) newKeys++;
    }
    return LayeredMap._(_base, {..._recent, ...entries}, newKeys);
  }

  @override
  V? operator [](Object? key) =>
      _recent.containsKey(key) ? _recent[key] : _base[key];

  @override
  bool containsKey(Object? key) =>
      _recent.containsKey(key) || _base.containsKey(key);

  @override
  int get length => _base.length + _newKeys;

  @override
  late final Iterable<K> keys = _newKeys == 0
      ? _base.keys
      : _base.keys.followedBy(
          _recent.keys.where((key) => !_base.containsKey(key)),
        );
}

/// The keys of a map as an unmodifiable set, without copying them.
final class MapKeySet<K> extends UnmodifiableSetBase<K> {
  MapKeySet(this._map);
  final Map<K, Object?> _map;

  @override
  bool contains(Object? element) => _map.containsKey(element);

  @override
  K? lookup(Object? element) {
    if (!contains(element)) return null;
    for (final key in _map.keys) {
      if (key == element) return key;
    }
    return null;
  }

  @override
  Iterator<K> get iterator => _map.keys.iterator;

  @override
  int get length => _map.length;

  @override
  Set<K> toSet() => {..._map.keys};
}

/// [SetBase] whose modifying members all fail, like [UnmodifiableMapBase].
abstract base class UnmodifiableSetBase<K> extends SetBase<K> {
  Never _fail() => throw UnsupportedError('Cannot change an unmodifiable set.');

  @override
  bool add(K value) => _fail();

  @override
  bool remove(Object? value) => _fail();

  @override
  void clear() => _fail();
}
