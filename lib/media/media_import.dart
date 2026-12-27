import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../domain/event.dart';
import '../text/native_text_engine.dart';
import 'media_changes.dart';
import 'media_notes.dart';
import 'media_record.dart';
import 'media_state.dart';

/// Media import plan version 2 (design/media.md §5): a reviewed JSON plan
/// whose every action becomes one Tandemlog action (one Undo). Identities
/// are UUIDv5 of the plan keys, so a retried import finds everything present
/// and writes nothing. People are named in the plan and resolved to the
/// workspace's people at import.
class MediaImportPlan {
  MediaImportPlan._(this.planHash, this.inputSha256, this.inputs, this.actions);
  final String planHash, inputSha256;
  final List<Map<String, Object?>> inputs;
  final List<MediaImportAction> actions;

  static MediaImportPlan decode(List<int> bytes) {
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const MediaInputFailure('The plan is not JSON.');
    }
    if (json is! Map || json['format'] != 'tandemlog.media-import-plan') {
      throw const MediaInputFailure('Not a tandemlog.media-import-plan.');
    }
    if (json['version'] != 2) {
      throw const MediaInputFailure(
        'Only tandemlog.media-import-plan version 2 is read (version 1 wrote '
        'the replaced prerelease format).',
      );
    }
    _only(json, {'format', 'version', 'inputs', 'actions'}, 'plan');
    final inputs = json['inputs'];
    if (inputs is! List || inputs.isEmpty) {
      throw const MediaInputFailure('The plan names no inputs.');
    }
    for (final s in inputs) {
      _only(s, {'kind', 'path', 'sha256'}, 'input');
      if (s['kind'] is! String ||
          s['path'] is! String ||
          !isEventHash(s['sha256'])) {
        throw const MediaInputFailure(
          'Each input has kind, path and a sha256.',
        );
      }
    }
    final actions = json['actions'];
    if (actions is! List || actions.isEmpty || actions.length > 100) {
      throw const MediaInputFailure('The plan needs 1-100 actions.');
    }
    final planHash = sha256.convert(bytes).toString();
    final plan = MediaImportPlan._(
      planHash,
      sha256.convert(utf8.encode(canonicalDataJson(inputs))).toString(),
      [for (final s in inputs) Map<String, Object?>.from(s as Map)],
      [
        for (final (i, a) in actions.indexed)
          MediaImportAction._decode(i, a, planHash),
      ],
    );
    // Each key names one item across the whole plan: a repeat would be
    // reported as written twice while only one survives.
    for (final (what, items) in [
      ('Entry', (MediaImportAction a) => a.entries),
      ('List', (MediaImportAction a) => a.lists),
      ('Run', (MediaImportAction a) => a.runs),
      ('Slot', (MediaImportAction a) => a.slots),
    ]) {
      final keys = <Object?>{};
      for (final a in plan.actions) {
        for (final item in items(a)) {
          final key = item['key'];
          if (key != null && !keys.add(key)) {
            throw MediaInputFailure('$what key $key repeats.');
          }
        }
      }
    }
    return plan;
  }

  /// Provenance of action [index]: kind media.import, its own namespace.
  Map<String, dynamic> provenance(int index) => {
    'kind': 'media.import',
    'namespace': mediaDerivedId('media-import', '$planHash\n$index'),
    'planHash': planHash,
    'sourceSha256': inputSha256,
  };

  /// Every person name the plan uses (to check against the workspace).
  Set<String> get people => {for (final a in actions) ...a.people};
}

void _only(Object? value, Set<String> keys, String what) {
  if (value is! Map) throw MediaInputFailure('$what must be an object.');
  final extra = value.keys.where((k) => !keys.contains(k)).toList();
  if (extra.isNotEmpty) {
    throw MediaInputFailure('Unknown $what field ${extra.first}.');
  }
}

/// Plan key → ID. `id:<uuid>` names an existing item; `catalog:igdb:<id>`
/// derives the same entry ID as an in-app catalogue fill.
String entryIdForKey(String key) => key.startsWith('id:')
    ? key.substring(3)
    : mediaDerivedId('media-entry', key);
String listIdForKey(String key) => key.startsWith('id:')
    ? key.substring(3)
    : mediaDerivedId('media-list', key);
String runIdForKey(String key) =>
    key.startsWith('id:') ? key.substring(3) : mediaDerivedId('media-run', key);
String slotIdForKey(String key) => key.startsWith('id:')
    ? key.substring(3)
    : mediaDerivedId('media-slot', key);

/// Child identities are scoped to their entry key.
String childId(String kind, String entryKey, String key) =>
    mediaDerivedId(kind, '$entryKey\n$key');

int? _minutes(Object? hours, String what) {
  if (hours == null) return null;
  if (hours is! num || hours < 0 || hours > 1000000) {
    throw MediaInputFailure('$what must be a number of hours.');
  }
  return (hours * 60).round();
}

/// Resolves plan person names to person IDs.
typedef MediaPeople = String Function(String name);

class MediaImportAction {
  MediaImportAction._(
    this.index,
    this.label,
    this.planHash,
    this.entries,
    this.lists,
    this.runs,
    this.queues,
    this.slots,
    this.sources,
    this.edits,
  );
  final int index;
  final String label, planHash;
  final List<Map<String, Object?>> entries,
      lists,
      runs,
      queues,
      slots,
      sources,
      edits;

  static MediaImportAction _decode(int index, Object? value, String planHash) {
    _only(value, {
      'label',
      'entries',
      'lists',
      'runs',
      'queues',
      'slots',
      'sources',
      'edits',
    }, 'action');
    final a = value as Map;
    List<Map<String, Object?>> items(String name) {
      final v = a[name] ?? const [];
      if (v is! List) throw MediaInputFailure('action.$name is a list.');
      return [
        for (final x in v)
          x is Map
              ? Map<String, Object?>.from(x)
              : throw MediaInputFailure('action.$name items are objects.'),
      ];
    }

    final label = a['label'];
    if (label is! String || label.trim().isEmpty) {
      throw MediaInputFailure('Action ${index + 1} needs a label.');
    }
    final result = MediaImportAction._(
      index,
      label,
      planHash,
      items('entries'),
      items('lists'),
      items('runs'),
      items('queues'),
      items('slots'),
      items('sources'),
      items('edits'),
    );
    final count =
        result.entries.length +
        result.lists.length +
        result.runs.length +
        result.queues.length +
        result.slots.length +
        result.sources.length +
        result.edits.length;
    if (count == 0 || count > 10000) {
      throw MediaInputFailure('Action "$label" needs 1-10,000 items.');
    }
    return result;
  }

  /// Person names this action uses.
  Set<String> get people {
    final out = <String>{};
    void names(Object? v) {
      if (v is List) out.addAll(v.whereType<String>());
    }

    for (final e in entries) {
      for (final p in (e['playthroughs'] as List?) ?? const []) {
        if (p is Map) {
          names(p['who']);
          names(p['watchers']);
        }
      }
      for (final o in (e['owned'] as List?) ?? const []) {
        if (o is Map && o['person'] is String) out.add(o['person'] as String);
      }
      final w = (e['manual'] as Map?)?['watches'];
      if (w is Map) {
        out.addAll([for (final k in w.keys) '$k'.split('/').first]);
      }
    }
    for (final l in lists) {
      names(l['owners']);
    }
    for (final r in runs) {
      if (r['person'] is String) out.add(r['person'] as String);
      names(r['people']);
    }
    for (final q in queues) {
      if (q['person'] is String) out.add(q['person'] as String);
      names(q['people']);
    }
    for (final s in slots) {
      if (s['person'] is String) out.add(s['person'] as String);
    }
    return out;
  }

  /// The changes this action writes against [state], with a report. Items
  /// already present are skipped (a retry writes nothing); source records
  /// and edits write only fields that differ. Notes need [textEngine].
  (List<MediaChange>, MediaImportReport) changes(
    MediaState state, {
    required MediaPeople people,
    NativeTextEngine? textEngine,
  }) {
    final report = MediaImportReport(index, label);
    final out = <MediaChange>[];
    final known = {
      for (final e in state.entries.values)
        if (!e.deleted) e.id,
    };
    // A person deleted these: the entry counts as present (below) and every
    // reference to it is skipped, so a retried plan still runs.
    String? deletedKey(String id, String key) {
      if (state.entries[id]?.deleted != true) return null;
      if (!report.entriesDeleted.contains(key)) report.entriesDeleted.add(key);
      return key;
    }

    for (final s in sources) {
      _only(s, {'id', 'name', 'description', 'schedule', 'notes'}, 'source');
      final key = s['id'];
      if (key is! String) {
        throw const MediaInputFailure('A source needs an id.');
      }
      final change = sourceChange(state, key, {
        for (final f in const ['name', 'description', 'schedule', 'notes'])
          if (s.containsKey(f)) f: s[f],
      });
      if (change != null) {
        out.add(change);
        report.sources.add(key);
      }
    }
    for (final e in entries) {
      final key = _key(e['key'], 'entry');
      final id = entryIdForKey(key);
      // Shape is checked even for a present entry: a bad plan fails whole.
      final value = _entryValue(key, e, people);
      final notes = _notes(e['notes'], key);
      final runNotes = [
        for (final p in (e['playthroughs'] as List?) ?? const [])
          (
            childId('media-playthrough', key, _key(p['key'], 'playthrough')),
            _notes((p as Map)['notes'], '$key ${p['key']}'),
          ),
      ];
      if (state.entries.containsKey(id)) {
        report.entriesPresent.add(key);
        continue;
      }
      out.add(_import(id, key, value));
      out.addAll(newMediaNotes(textEngine, id, notes, list: false));
      for (final (run, text) in runNotes) {
        out.addAll(
          newMediaNotes(textEngine, id, text, list: false, playthrough: run),
        );
      }
      known.add(id);
      report.entriesNew.add(key);
    }
    for (final e in edits) {
      _only(e, {'entry', 'manual', 'addons'}, 'edit');
      final key = _key(e['entry'], 'edit.entry');
      final id = entryIdForKey(key);
      final manual = _layer(e['manual'], 'edit.manual', people, manual: true);
      final addons = _addons(e['addons'], 'edit.addons');
      final pending = out
          .where((c) => c.family == 'entry.import' && c.subject == id)
          .firstOrNull;
      if (pending != null) {
        // Same action: the edit becomes part of the entry's one effect.
        final into = pending.value['manual'] as Map<String, dynamic>;
        for (final m in manual.entries) {
          into[m.key] = mediaKeyedFields.contains(m.key) && into[m.key] is Map
              ? {...into[m.key] as Map, ...m.value as Map}
              : m.value;
        }
        (pending.value['addons'] as Map<String, dynamic>).addAll(addons);
        validateMediaValue('entry.import', id, mediaNamespace, pending.value);
        report.edits.add(key);
        continue;
      }
      if (deletedKey(id, key) != null) continue;
      if (!known.contains(id)) {
        throw MediaInputFailure('Edit names unknown entry $key.');
      }
      final edit = editEntryChange(state, id, manual: manual, addons: addons);
      if (edit != null) {
        out.add(edit);
        report.edits.add(key);
      }
    }
    for (final l in lists) {
      _only(l, {
        'key',
        'name',
        'kind',
        'notes',
        'owners',
        'catalog',
        'members',
      }, 'list');
      final key = _key(l['key'], 'list');
      final id = listIdForKey(key);
      if (state.list(id) != null) {
        report.listsPresent.add(key);
        continue;
      }
      final members = l['members'] ?? const [];
      if (members is! List) throw MediaInputFailure('list.members is a list.');
      final seen = <String>{};
      final wire = <Map<String, Object?>>[];
      for (final (i, m) in members.indexed) {
        _only(m, {
          'entry',
          'excluded',
          'manualPosition',
          'after',
          'auto',
        }, 'member');
        final entryKey = _key((m as Map)['entry'], 'member.entry');
        final entry = entryIdForKey(entryKey);
        if (deletedKey(entry, entryKey) != null) continue;
        if (!known.contains(entry)) {
          throw MediaInputFailure('List $key names unknown entry $entryKey.');
        }
        if (!seen.add(entry)) continue;
        final after = m['after'];
        wire.add({
          'entry': entry,
          if (m['auto'] == true) 'auto': true else 'in': true,
          'excluded': m['excluded'] == true,
          'manualPosition': (m['manualPosition'] as int?) ?? i,
          if (after != null)
            'after': after == 'start'
                ? 'start'
                : entryIdForKey(_key(after, 'member.after')),
        });
      }
      try {
        out.add(
          listChange(
            id,
            values: {
              'name': l['name'],
              'kind': l['kind'] ?? 'Other',
              'owners': sortedPeople([
                for (final o in _names(l['owners'], 'list.owners')) people(o),
              ]),
              if (l['catalog'] != null) 'catalog': l['catalog'],
            },
            members: wire,
          ),
        );
      } on FormatException catch (error) {
        throw MediaInputFailure('List $key: ${error.message}');
      }
      out.addAll(
        newMediaNotes(textEngine, id, _notes(l['notes'], key), list: true),
      );
      report.listsNew.add(key);
    }
    final newRuns = <String>{};
    for (final r in runs) {
      _only(r, {
        'key',
        'list',
        'person',
        'people',
        'queue',
        'goal',
        'scope',
        'include',
        'exclude',
        'last',
        'since',
        'replay',
        'countEarlier',
      }, 'run');
      final key = _key(r['key'], 'run');
      final id = runIdForKey(key);
      if (state.run(id) != null) {
        report.runsPresent.add(key);
        continue;
      }
      final include = _names(r['include'], 'run.include');
      final exclude = _names(r['exclude'], 'run.exclude');
      final last = _names(r['last'], 'run.last');
      try {
        // Saved for last in this run (rc.11): one member object per entry.
        final members = <String, Map<String, Object?>>{};
        for (final k in include) {
          members[k] = {'entry': entryIdForKey(k), 'in': true};
        }
        for (final k in exclude) {
          members[k] = {'entry': entryIdForKey(k), 'in': false};
        }
        for (final k in last) {
          (members[k] ??= {'entry': entryIdForKey(k)})['last'] = true;
        }
        // Counting dates (rc.12): `since` the run's day; `replay` members
        // with a day of their own; `countEarlier` members whose earlier
        // plays count whatever the run's day.
        final listId = listIdForKey(_key(r['list'], 'run.list'));
        void member(String what, String k) {
          final e = entryIdForKey(k);
          if (deletedKey(e, k) != null) return;
          final inPlan = out.any(
            (c) =>
                c.family == 'list.edit' &&
                c.subject == listId &&
                ((c.value['members'] as List?) ?? const []).any(
                  (m) => (m as Map)['entry'] == e,
                ),
          );
          if (inPlan || (state.list(listId)?.holds(e) ?? false)) return;
          throw MediaInputFailure(
            'Run $key: $what names $k, which is not in its list.',
          );
        }

        final replay = r['replay'] ?? const <String, Object?>{};
        if (replay is! Map) {
          throw const MediaInputFailure('run.replay maps entries to days.');
        }
        for (final x in replay.entries) {
          final k = _key(x.key, 'run.replay');
          if (x.value is! String || !isMediaCivilDate(x.value)) {
            throw MediaInputFailure('run.replay $k needs a YYYY-MM-DD day.');
          }
          member('replay', k);
          (members[k] ??= {'entry': entryIdForKey(k)})['since'] = x.value;
        }
        for (final k in _names(r['countEarlier'], 'run.countEarlier')) {
          if (replay.containsKey(k)) {
            throw MediaInputFailure(
              'Run $key both replays $k and counts its earlier plays.',
            );
          }
          member('countEarlier', k);
          (members[k] ??= {'entry': entryIdForKey(k)})['since'] =
              mediaSinceEver;
        }
        out.add(
          runChange(
            id,
            values: {
              'list': listId,
              ..._owner(r, 'run', people),
              'goal': r['goal'],
              'scope': r['scope'] ?? (include.isEmpty ? 'all' : 'chosen'),
              if (r['since'] != null) 'since': r['since'],
            },
            members: [...members.values],
          ),
        );
      } on FormatException catch (error) {
        throw MediaInputFailure('Run $key: ${error.message}');
      }
      newRuns.add(id);
      report.runsNew.add(key);
    }
    for (final q in queues) {
      _only(q, {'person', 'people', 'queue', 'rows'}, 'queue');
      final owner = _owner(q, 'queue', people);
      final queue = owner['queue'] as String;
      final owners = queue == 'Together'
          ? owner['people'] as List<String>
          : [owner['person'] as String];
      final existing =
          state.queues[queue == 'Together'
              ? mediaTogetherQueueId(owners)
              : mediaQueueId(owners.single, queue)];
      final rows = q['rows'];
      if (rows is! List) throw const MediaInputFailure('queue.rows is a list.');
      // New rows keep the plan's order below the rows already there.
      var next = existing == null || existing.rows.isEmpty
          ? 0
          : existing.rows
                    .map((r) => r.position)
                    .reduce((a, b) => a > b ? a : b) +
                1024;
      final wire = <Map<String, Object?>>[];
      final seen = <String>{};
      for (final row in rows) {
        _only(row, {'entry', 'run', 'saved', 'since'}, 'queue row');
        final r = row as Map;
        if ((r['entry'] == null) == (r['run'] == null)) {
          throw const MediaInputFailure('A queue row names an entry or a run.');
        }
        final kind = r['entry'] != null ? 'entry' : 'run';
        final target = kind == 'entry'
            ? entryIdForKey(_key(r['entry'], 'row.entry'))
            : runIdForKey(_key(r['run'], 'row.run'));
        if (kind == 'entry' &&
            deletedKey(target, r['entry'] as String) != null) {
          continue;
        }
        if (kind == 'entry' && !known.contains(target)) {
          throw MediaInputFailure('Queue names unknown entry ${r['entry']}.');
        }
        if (kind == 'run' &&
            !newRuns.contains(target) &&
            state.run(target) == null) {
          throw MediaInputFailure('Queue names unknown run ${r['run']}.');
        }
        // A row already there, or one a person removed, is left as it is.
        if (!seen.add(target) || existing?.hasRow(target) == true) continue;
        wire.add({
          'target': target,
          'kind': kind,
          'position': next,
          if (r['saved'] == true) 'saved': true,
          // The day an entry's row counts from (rc.12).
          if (r['since'] != null) 'since': r['since'],
        });
        next += 1024;
      }
      if (wire.isEmpty) continue;
      out.add(queueChange(owners, queue, wire));
      report.queueRows += wire.length;
    }
    for (final s in slots) {
      _only(s, {
        'key',
        'name',
        'person',
        'position',
        'candidates',
        'list',
      }, 'slot');
      final key = _key(s['key'], 'slot');
      final id = slotIdForKey(key);
      if (state.slots.any((x) => x.id == id)) {
        report.slotsPresent.add(key);
        continue;
      }
      try {
        out.add(
          slotChange(id, {
            'name': s['name'],
            'person': people(_name(s['person'], 'slot.person')),
            'position': s['position'] ?? 0,
            'candidates': s['candidates'] ?? 'tags',
            // The Series list a series slot follows (rc.11), by list key. A
            // plan may leave it out: older plans did, and rebuild as written.
            if (s['list'] != null)
              'list': listIdForKey(_key(s['list'], 'slot.list')),
          }),
        );
      } on FormatException catch (error) {
        throw MediaInputFailure('Slot $key: ${error.message}');
      }
      report.slotsNew.add(key);
    }
    report.effects = out.length;
    return (out, report);
  }

  MediaChange _import(String id, String key, Map<String, dynamic> value) {
    try {
      validateMediaValue('entry.import', id, mediaNamespace, value);
    } on FormatException catch (error) {
      throw MediaInputFailure('Entry $key: ${error.message}');
    }
    return MediaChange('entry.import', id, value);
  }

  String _key(Object? value, String what) {
    if (value is! String || value.isEmpty || value.length > 1000) {
      throw MediaInputFailure('$what needs a key.');
    }
    // Keys are joined with newlines into child identities.
    if (value.runes.any((r) => r < 32 || r == 127)) {
      throw MediaInputFailure('$what key has control characters.');
    }
    if (value.startsWith('id:') && !isCanonicalId(value.substring(3))) {
      throw MediaInputFailure('$what id: must be a canonical UUID.');
    }
    return value;
  }

  String _name(Object? v, String what) {
    if (v is! String || v.trim().isEmpty) {
      throw MediaInputFailure('$what is a person name.');
    }
    return v;
  }

  /// A plan run's or queue's owner: `{queue: Solo, person}` or `{queue:
  /// Together, people[]}` (the shared Together queue; names sorted to IDs).
  Map<String, Object?> _owner(Map q, String what, MediaPeople people) {
    final queue = q['queue'];
    if (!mediaQueues.contains(queue)) {
      throw MediaInputFailure('$what.queue is Solo or Together.');
    }
    if (queue == 'Together') {
      if (q.containsKey('person')) {
        throw MediaInputFailure(
          'A Together $what names its shared people[], not a person.',
        );
      }
      final names = _names(q['people'], '$what.people');
      if (names.isEmpty) {
        throw MediaInputFailure('A Together $what names its people[].');
      }
      return {
        'queue': queue,
        'people': sortedPeople([for (final n in names) people(n)]),
      };
    }
    if (q.containsKey('people')) {
      throw MediaInputFailure('A Solo $what names one person, not people[].');
    }
    return {
      'queue': queue,
      'person': people(_name(q['person'], '$what.person')),
    };
  }

  List<String> _names(Object? v, String what) {
    if (v == null) return const [];
    if (v is! List || v.any((w) => w is! String)) {
      throw MediaInputFailure('$what is a list of names.');
    }
    return v.cast<String>();
  }

  Map<String, String?> _addons(Object? v, String what) {
    if (v == null) return const {};
    if (v is! Map) throw MediaInputFailure('$what is an object.');
    return {
      for (final e in v.entries)
        '${e.key}': e.value == 'undecided' ? null : e.value as String?,
    };
  }

  /// Plan layer fields → wire layer fields: hours become whole minutes,
  /// numeric IDs text, `watched` person names person IDs.
  Map<String, Object?> _layer(
    Object? value,
    String what,
    MediaPeople people, {
    required bool manual,
  }) {
    if (value == null) return <String, Object?>{};
    if (value is! Map) throw MediaInputFailure('$what is an object.');
    final out = <String, Object?>{};
    for (final e in value.entries) {
      final key = e.key as String;
      switch (key) {
        case 'hltbMainHours':
          out['hltbMainMinutes'] = _minutes(e.value, '$what.$key');
        case 'hltb100Hours':
          out['hltb100Minutes'] = _minutes(e.value, '$what.$key');
        case 'playHours':
          out['playMinutes'] = _minutes(e.value, '$what.$key');
        case 'personHours':
          if (e.value is! Map) {
            throw MediaInputFailure('$what.personHours maps names to hours.');
          }
          out['personMinutes'] = {
            for (final h in (e.value as Map).entries)
              people(h.key as String): _minutes(h.value, '$what.$key'),
          };
        case 'ids':
          if (e.value is! Map) {
            throw MediaInputFailure('$what.ids is an object.');
          }
          final ids = <String, Object?>{
            for (final i in (e.value as Map).entries)
              i.key as String: i.value is num ? '${i.value}' : i.value,
          };
          if ((e.value as Map).containsKey('tmdb')) {
            try {
              ids['tmdb'] = mediaTmdbInput((e.value as Map)['tmdb']);
            } on FormatException catch (error) {
              throw MediaInputFailure('$what.${error.message}');
            }
          }
          if (ids.isNotEmpty) out['ids'] = ids;
        case 'watches':
          if (e.value is! Map) {
            throw MediaInputFailure('$what.watches maps watches to true.');
          }
          out['watches'] = {
            for (final w in (e.value as Map).entries)
              if ((w.key as String).split('/') case final p)
                [people(p.first), ...p.skip(1)].join('/'): w.value,
          };
        case 'metacritic' || 'igdbRatings' || 'episodes':
          out[key] = e.value is num ? (e.value as num).round() : e.value;
        case 'released':
          out[key] = e.value is num ? '${e.value}' : e.value;
        case 'cover':
          try {
            out[key] = mediaCoverInput(e.value);
          } on FormatException catch (error) {
            throw MediaInputFailure('$what.${error.message}');
          }
        default:
          out[key] = e.value;
      }
    }
    try {
      for (final e in out.entries) {
        validateMediaLayerField(e.key, e.value, manual: manual);
      }
    } on FormatException catch (error) {
      throw MediaInputFailure('$what: ${error.message}');
    }
    return out;
  }

  /// An item's `notes`: the Markdown of its one notes field (an entry's, a
  /// list's or a playthrough's).
  String _notes(Object? value, String key) => switch (value) {
    null => '',
    final String text => text,
    _ => throw MediaInputFailure('$key: notes is one Markdown text.'),
  };

  Map<String, dynamic> _entryValue(
    String key,
    Map<String, Object?> e,
    MediaPeople people,
  ) {
    _only(e, {
      'key',
      'type',
      'title',
      'partOf',
      'added',
      'addonOf',
      'manual',
      'auto',
      'source',
      'addons',
      'owned',
      'notes',
      'playthroughs',
    }, 'entry');
    final manual = _layer(e['manual'], 'manual', people, manual: true);
    // `auto` is one layer from `source` (default `import`), or several
    // layers keyed by source when `source` is "*".
    final auto = <String, Object?>{};
    final source = e['source'] ?? 'import';
    if (source == '*') {
      for (final s in ((e['auto'] as Map?) ?? const {}).entries) {
        final layer = _layer(s.value, 'auto.${s.key}', people, manual: false);
        if (layer.isNotEmpty) auto[s.key as String] = layer;
      }
    } else {
      if (!isMediaSourceKey(source)) {
        throw MediaInputFailure('Entry $key: source must be a source key.');
      }
      final layer = _layer(e['auto'], 'auto', people, manual: false);
      if (layer.isNotEmpty) auto[source as String] = layer;
    }
    final owned = <String, Map<String, Object?>>{};
    for (final o in (e['owned'] as List?) ?? const []) {
      _only(o, {
        'platform',
        'platformIgdb',
        'format',
        'via',
        'person',
      }, 'owned');
      final platform = (o as Map)['platform'];
      final format = o['format'] ?? 'unknown';
      final via = o['via'];
      // Two copies on one platform and format from different stores (GOG
      // and Epic) are two copies; without `via` the id stays as before.
      final id = childId(
        'media-owned',
        key,
        via == null ? '$platform\n$format' : '$platform\n$format\n$via',
      );
      owned[id] = {
        'id': id,
        'platform': platform,
        // Optional (rc.5): the IGDB platform id beside its name.
        if (o['platformIgdb'] != null) 'platformIgdb': o['platformIgdb'],
        'format': format,
        'via': via,
        // Optional (rc.6): whose copy it is (a name); written only when the
        // plan gives one, so plans without it import exactly as before.
        if (o['person'] != null)
          'person': people(_name(o['person'], 'owned.person')),
      };
    }
    final plays = <Map<String, Object?>>[];
    for (final p in (e['playthroughs'] as List?) ?? const []) {
      _only(p, {
        'key',
        'state',
        'who',
        'watchers',
        'with',
        'goal',
        'started',
        'finished',
        'level',
        'verdict',
        'minutes',
        'hours',
        'platform',
        'platformIgdb',
        'platformReason',
        'slots',
        'notes',
      }, 'playthrough');
      if ((p as Map)['platformReason'] != null && p['platform'] == null) {
        throw MediaInputFailure(
          'Playthrough ${p['key']} of $key has a platform reason but no '
          'platform.',
        );
      }
      final pk = _key(p['key'], 'playthrough');
      final id = childId('media-playthrough', key, pk);
      final who = _names(p['who'], 'playthrough.who');
      if (who.isEmpty) {
        throw MediaInputFailure('Playthrough $pk of $key names who plays.');
      }
      plays.add({
        'id': id,
        'state': p['state'],
        'who': sortedPeople([for (final w in who) people(w)]),
        'watchers': sortedPeople([
          for (final w in _names(p['watchers'], 'playthrough.watchers'))
            people(w),
        ]),
        'with': p['with'],
        'goal': p['goal'],
        'started': p['started'],
        'finished': p['finished'],
        'level': p['level'] ?? 'unknown',
        'verdict': p['verdict'],
        'minutes': p['minutes'] ?? _minutes(p['hours'], 'playthrough.hours'),
        'platform': p['platform'],
        // Optional (rc.5): written only when the plan gives one.
        if (p['platformIgdb'] != null) 'platformIgdb': p['platformIgdb'],
        // Optional (rc.4): only written when the plan gives one, so plans
        // without it import exactly as before.
        if (p['platformReason'] != null) 'platformReason': p['platformReason'],
        'slots': [
          for (final s in _names(p['slots'], 'playthrough.slots'))
            slotIdForKey(s),
        ]..sort(),
      });
    }
    final addonOf = e['addonOf'];
    return {
      'values': {
        'type': e['type'] ?? 'Game',
        'title': e['title'] is String ? (e['title'] as String).trim() : null,
        'partOf': e['partOf'],
        'added': e['added'],
        'addonOf': addonOf == null
            ? null
            : entryIdForKey(_key(addonOf, 'entry.addonOf')),
      },
      'manual': manual,
      'auto': auto,
      'addons': <String, dynamic>{
        for (final a in _addons(e['addons'], 'entry.addons').entries)
          if (a.value != null) a.key: a.value,
      },
      'owned': owned.values.toList(),
      'playthroughs': plays,
    };
  }
}

class MediaImportReport {
  MediaImportReport(this.index, this.label);
  final int index;
  final String label;
  final entriesNew = <String>[], entriesPresent = <String>[];

  /// Entry keys a person deleted: references to them were skipped.
  final entriesDeleted = <String>[];
  final listsNew = <String>[], listsPresent = <String>[];
  final runsNew = <String>[], runsPresent = <String>[];
  final slotsNew = <String>[], slotsPresent = <String>[];
  final sources = <String>[];
  final edits = <String>[];
  int queueRows = 0;
  int effects = 0;

  /// Action ID once written; null when nothing needed writing.
  String? action;

  Map<String, Object?> toJson() => {
    'index': index,
    'label': label,
    'status': effects == 0 ? 'present' : (action == null ? 'ready' : 'written'),
    'action': action,
    'effects': effects,
    'entries': {'new': entriesNew.length, 'present': entriesPresent.length},
    'lists': {'new': listsNew.length, 'present': listsPresent.length},
    'runs': {'new': runsNew.length, 'present': runsPresent.length},
    'slots': {'new': slotsNew.length, 'present': slotsPresent.length},
    'queueRows': queueRows,
    'sources': sources.length,
    'edits': edits.length,
    if (entriesPresent.isNotEmpty) 'presentEntryKeys': entriesPresent,
    if (entriesDeleted.isNotEmpty) 'deletedEntryKeys': entriesDeleted,
  };
}
