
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
/// * Every string is written as it is: hashes stay lowercase hex and UUIDs
///   stay hyphenated, so the line reads like the data (owner decision 12-18:
///   keep it readable; byte packing would mean moving away from JSON).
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
