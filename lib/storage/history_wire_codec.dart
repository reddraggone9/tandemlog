import 'dart:convert';

import '../domain/event.dart' show FormatFailure;
import '../domain/event_chain.dart' show canonicalDataJson;

/// Lossless value-level spelling of history v6 lines (design/schema.md
/// "History format v6", "Values on the line"). The in-memory operation is
/// unchanged; only its spelling on the line is shorter:
///
/// * **Defaults.** For the op types and positions in [_rules], keys whose
///   value equals the registered default are left out and restored on read.
///   A value is written this way only when every registered key is present at
///   every registered position and the restored value is identical;
///   otherwise the op stores its value verbatim under `exact`.
/// * **Identifiers.** Anywhere in a value (object keys included) and in op
///   anchors, a 64-character lowercase hex string is written as `#` + 43
///   base64url characters and a lowercase hyphenated UUID as `#` + 22; a
///   string that itself starts with `#` gets one more `#`.
///
/// The rules are part of the format: changing a type's rules changes how its
/// existing lines read, so a new rule needs a new op revision.
final Map<String, Map<String, Map<String, Object?>>> _rules = _buildRules();

Map<String, Map<String, Map<String, Object?>>> _buildRules() {
  final rules = <String, Map<String, Map<String, Object?>>>{};
  void rule(Iterable<String> types, String path, Map<String, Object?> d) {
    for (final type in types) {
      for (final prefix in const ['', 'history.']) {
        (rules['$prefix$type'] ??= {})[path] = d;
      }
    }
  }

  const schedule = <String, Object?>{
    'dueDate': null,
    'dueMaxDays': null,
    'dueMinDays': null,
    'dueTime': null,
    'recurrence': null,
    'scheduledDate': null,
    'scheduledTime': null,
    'startDate': null,
    'startTime': null,
    'timeZone': null,
  };
  const create = ['tasks.task.create/1'];
  const update = ['tasks.task.update/1'];
  const complete = ['tasks.task.complete/3'];
  rule([...create, ...update], '.values.schedule', schedule);
  rule(create, '.values', {'description': ''});
  rule(complete, '.values.successor', {'description': ''});
  rule(complete, '.values.successor.schedule', schedule);

  const food = [
    'food.container.add/1',
    'food.container.add/2',
    'food.container.add/3',
    'food.container.edit/1',
    'food.container.remove/1',
    'food.container.restore/1',
    'food.container.undo/1',
    'food.container.link/1',
    'food.product.edit/1',
    'food.product.edit/2',
    'food.product.edit/3',
    'food.product.merge/1',
    'food.purchase.record/1',
  ];
  const containers = [
    'food.container.add/1',
    'food.container.add/2',
    'food.container.add/3',
    'food.container.edit/1',
    'food.container.remove/1',
    'food.container.restore/1',
  ];
  rule(food, '.', {'creationBasis': <String, Object?>{}});
  rule(containers, '.values', {
    'contents': null,
    'createdAt': null,
    'fields': <Object?>[],
    'observedDeletes': <Object?>[],
    'observedEdits': <Object?>[],
  });
  const details = <String, Object?>{
    'brand': '',
    'estimated': null,
    'expiry': null,
    'location': '',
    'retention': '',
    'size': '',
  };
  rule(containers, '.values.details', details);
  // These revisions write `estimated` as a boolean and always carry contents.
  const boolEstimate = [
    'food.container.add/2',
    'food.container.add/3',
    'food.container.edit/1',
  ];
  rule(boolEstimate, '.values.details', {...details, 'estimated': false});
  rule(
    ['food.container.add/2', 'food.container.add/3'],
    '.values.contents',
    {'denominator': 1, 'numerator': 1, 'unit': null},
  );

  const playthrough = <String, Object?>{
    'finished': null,
    'goal': null,
    'level': null,
    'minutes': null,
    'platform': null,
    'slots': <Object?>[],
    'started': null,
    'verdict': null,
    'watchers': <Object?>[],
    'with': null,
  };
  const import = ['media.entry.import/2'];
  rule(import, '.', {
    'addons': <String, Object?>{},
    'auto': <String, Object?>{},
    'manual': <String, Object?>{},
    'notes': <Object?>[],
    'owned': <Object?>[],
    'playthroughs': <Object?>[],
  });
  rule(import, '.values', {'addonOf': null, 'partOf': null});
  rule(import, '.notes[]', {'date': null, 'playthrough': null});
  rule(import, '.owned[]', {'via': null});
  rule(import, '.playthroughs[]', playthrough);
  rule(['media.entry.edit/2'], '.values', {'addonOf': null, 'partOf': null});
  rule(['media.list.edit/2'], '.', {'values': <String, Object?>{}});
  rule(['media.list.edit/2'], '.members[]', {'excluded': false, 'in': true});
  rule(['media.playthrough.edit/2'], '.playthrough', playthrough);
  rule(['media.run.edit/2'], '.values', {'goal': null});
  return rules;
}

bool _isDefault(Object? value, Object? d) => switch (d) {
  null => value == null,
  final bool b => value == b,
  final int i => value is int && value == i,
  final String s => value == s,
  final List<Object?> _ => value is List && value.isEmpty,
  final Map<String, Object?> _ => value is Map && value.isEmpty,
  _ => false,
};

Object? _fresh(Object? d) => switch (d) {
  final List<Object?> _ => <dynamic>[],
  final Map<String, Object?> _ => <String, dynamic>{},
  _ => d,
};

class _Fallback implements Exception {}

String _child(String path, String key) => path == '.' ? '.$key' : '$path.$key';

/// The value as written under `value`, or null when it must be `exact`.
///
/// [verify] restores the slim value and compares. A reader that rebuilt
/// [value] from a `value` line may skip it: it requires the rebuilt line to
/// equal the read one, so `slim(expand(x)) == x` and restoring gives [value].
Map<String, dynamic>? slimOpValue(
  String type,
  Map<String, dynamic> value, {
  bool verify = true,
}) {
  final rules = _rules[type];
  if (rules == null) return value;
  try {
    final slim = _slim(rules, '.', value) as Map<String, dynamic>;
    if (verify &&
        canonicalDataJson(expandOpValue(type, slim)) !=
            canonicalDataJson(value)) {
      return null;
    }
    return slim;
  } on _Fallback {
    return null;
  }
}

Object? _slim(Map<String, Map<String, Object?>> rules, String path, Object? v) {
  if (v is Map) {
    final d = rules[path];
    if (d != null && d.keys.any((k) => !v.containsKey(k))) throw _Fallback();
    return <String, dynamic>{
      for (final MapEntry(:key, :value) in v.entries)
        if (d == null || !d.containsKey(key) || !_isDefault(value, d[key]))
          key as String: _slim(rules, _child(path, key), value),
    };
  }
  if (v is List) return [for (final x in v) _slim(rules, '$path[]', x)];
  return v;
}

/// Restores the registered defaults left out of a `value`.
Map<String, dynamic> expandOpValue(String type, Map<String, dynamic> value) {
  final rules = _rules[type];
  if (rules == null) return value;
  return _expand(rules, '.', value) as Map<String, dynamic>;
}

Object? _expand(
  Map<String, Map<String, Object?>> rules,
  String path,
  Object? v,
) {
  if (v is Map) {
    final out = <String, dynamic>{
      for (final MapEntry(:key, :value) in v.entries)
        key as String: _expand(rules, _child(path, key), value),
    };
    final d = rules[path];
    if (d != null) {
      for (final MapEntry(:key, :value) in d.entries) {
        if (!out.containsKey(key)) out[key] = _fresh(value);
      }
    }
    return out;
  }
  if (v is List) return [for (final x in v) _expand(rules, '$path[]', x)];
  return v;
}

bool _isHex(String s, int from, int to) {
  for (var i = from; i < to; i++) {
    final c = s.codeUnitAt(i);
    if (!(c >= 0x30 && c <= 0x39 || c >= 0x61 && c <= 0x66)) return false;
  }
  return true;
}

bool _isUuidShape(String s) =>
    s.length == 36 &&
    s.codeUnitAt(8) == 0x2d &&
    s.codeUnitAt(13) == 0x2d &&
    s.codeUnitAt(18) == 0x2d &&
    s.codeUnitAt(23) == 0x2d &&
    _isHex(s, 0, 8) &&
    _isHex(s, 9, 13) &&
    _isHex(s, 14, 18) &&
    _isHex(s, 19, 23) &&
    _isHex(s, 24, 36);

List<int> _hexBytes(String hex) => [
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
];

String _b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

List<int> _unb64(String s, int length) {
  final List<int> bytes;
  try {
    bytes = base64Url.decode(s + '=' * ((4 - s.length % 4) % 4));
  } on FormatException {
    throw FormatFailure('Invalid packed identifier.');
  }
  if (bytes.length != length || _b64(bytes) != s) {
    throw FormatFailure('Invalid packed identifier.');
  }
  return bytes;
}

/// The first 128 bits of a hex record hash, as stored on each line.
String packStoredHash(String hexHash) =>
    _b64(_hexBytes(hexHash.substring(0, 32)));

String packWireString(String s) {
  if (s.isEmpty) return s;
  if (s.codeUnitAt(0) == 0x23) return '#$s';
  if (s.length == 64 && _isHex(s, 0, 64)) return '#${_b64(_hexBytes(s))}';
  if (_isUuidShape(s)) return '#${_b64(_hexBytes(s.replaceAll('-', '')))}';
  return s;
}

String unpackWireString(String s) {
  if (s.isEmpty || s.codeUnitAt(0) != 0x23) return s;
  if (s.startsWith('##')) return s.substring(1);
  if (s.length == 44) return _hex(_unb64(s.substring(1), 32));
  if (s.length == 23) {
    final h = _hex(_unb64(s.substring(1), 16));
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-'
        '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }
  throw FormatFailure('Invalid packed identifier.');
}

Object? packWire(Object? v) => _map(v, packWireString);

Object? unpackWire(Object? v) => _map(v, unpackWireString);

Object? _map(Object? v, String Function(String) f) {
  if (v is String) return f(v);
  if (v is Map) {
    return <String, dynamic>{
      for (final MapEntry(:key, :value) in v.entries)
        f(key as String): _map(value, f),
    };
  }
  if (v is List) return [for (final x in v) _map(x, f)];
  return v;
}
