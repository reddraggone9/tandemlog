import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../domain/event.dart';
import 'media_changes.dart';
import 'media_record.dart';
import 'media_state.dart';

/// Media import plan v1 (design/media.md "Import plan"): a reviewed JSON plan
/// whose every action becomes one Tandemlog action (one Undo). Identities
/// are UUIDv5 of the plan keys, so a retried import finds everything present
/// and writes nothing.
class MediaImportPlan {
  MediaImportPlan._(
    this.planHash,
    this.sourceSha256,
    this.sources,
    this.actions,
  );
  final String planHash, sourceSha256;
  final List<Map<String, Object?>> sources;
  final List<MediaImportAction> actions;

  static MediaImportPlan decode(List<int> bytes) {
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const MediaInputFailure('The plan is not JSON.');
    }
    if (json is! Map ||
        json['format'] != 'tandemlog.media-import-plan' ||
        json['version'] != 1) {
      throw const MediaInputFailure(
        'Not a tandemlog.media-import-plan version 1.',
      );
    }
    _only(json, {'format', 'version', 'sources', 'actions'}, 'plan');
    final sources = json['sources'];
    if (sources is! List || sources.isEmpty) {
      throw const MediaInputFailure('The plan names no sources.');
    }
    for (final s in sources) {
      _only(s, {'kind', 'path', 'sha256'}, 'source');
      if (s['kind'] is! String ||
          s['path'] is! String ||
          !isEventHash(s['sha256'])) {
        throw const MediaInputFailure(
          'Each source has kind, path and a sha256.',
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
      sha256.convert(utf8.encode(canonicalDataJson(sources))).toString(),
      [for (final s in sources) Map<String, Object?>.from(s as Map)],
      [
        for (final (i, a) in actions.indexed)
          MediaImportAction._decode(i, a, planHash),
      ],
    );
    final keys = <String>{};
    for (final a in plan.actions) {
      for (final e in a.entries) {
        if (!keys.add(e['key'] as String)) {
          throw MediaInputFailure('Entry key ${e['key']} repeats.');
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
    'sourceSha256': sourceSha256,
  };
}

void _only(Object? value, Set<String> keys, String what) {
  if (value is! Map) throw MediaInputFailure('$what must be an object.');
  final extra = value.keys.where((k) => !keys.contains(k)).toList();
  if (extra.isNotEmpty) {
    throw MediaInputFailure('Unknown $what field ${extra.first}.');
  }
}

String entryIdForKey(String key) => key.startsWith('id:')
    ? key.substring(3)
    : mediaDerivedId('media-entry', key);
String listIdForKey(String key) => key.startsWith('id:')
    ? key.substring(3)
    : mediaDerivedId('media-list', key);
String slotIdForKey(String key) => key.startsWith('id:')
    ? key.substring(3)
    : mediaDerivedId('media-slot', key);

/// Child identities are scoped to their entry key.
String childId(String kind, String entryKey, String key) =>
    mediaDerivedId(kind, '$entryKey\n$key');

int? _minutes(Object? hours, String what) {
  if (hours == null) return null;
  if (hours is! num || hours < 0 || hours > 100000) {
    throw MediaInputFailure('$what must be a number of hours.');
  }
  return (hours * 60).round();
}

/// Plan layer fields → wire layer fields (hours become whole minutes; numeric
/// source IDs become text). Slots are returned separately.
(Map<String, Object?>, Map<String, bool>) _layer(
  Object? value,
  String what, {
  bool slots = false,
}) {
  if (value == null) return (<String, Object?>{}, <String, bool>{});
  _only(value, {
    'target',
    'released',
    'genres',
    'developers',
    'publishers',
    'platforms',
    'hltbMainHours',
    'hltb100Hours',
    'opencritic',
    'ids',
    if (slots) 'slots',
  }, what);
  final out = <String, Object?>{};
  final slotOut = <String, bool>{};
  for (final e in (value as Map).entries) {
    final key = e.key as String;
    switch (key) {
      case 'hltbMainHours':
        out['hltbMainMinutes'] = _minutes(e.value, '$what.$key');
      case 'hltb100Hours':
        out['hltb100Minutes'] = _minutes(e.value, '$what.$key');
      case 'ids':
        if (e.value is! Map) throw MediaInputFailure('$what.ids is an object.');
        final ids = <String, Object?>{
          for (final i in (e.value as Map).entries)
            i.key as String: i.value is num ? '${i.value}' : i.value,
        };
        if (ids.isNotEmpty) out['ids'] = ids;
      case 'slots':
        if (e.value is! Map) {
          throw MediaInputFailure('$what.slots is an object.');
        }
        for (final s in (e.value as Map).entries) {
          if (s.value is! bool) {
            throw MediaInputFailure('$what.slots values are true or false.');
          }
          slotOut[slotIdForKey(s.key as String)] = s.value as bool;
        }
      case 'opencritic':
        out[key] = e.value is num ? (e.value as num).round() : e.value;
      default:
        out[key] = e.value;
    }
  }
  try {
    for (final e in out.entries) {
      validateMediaLayerField(e.key, e.value);
    }
  } on FormatException catch (error) {
    throw MediaInputFailure('$what: ${error.message}');
  }
  return (out, slotOut);
}

class MediaImportAction {
  MediaImportAction._(
    this.index,
    this.label,
    this.entries,
    this.lists,
    this.slots,
    this.edits,
    this.planHash,
  );
  final int index;
  final String label, planHash;
  final List<Map<String, Object?>> entries, lists, slots, edits;

  static MediaImportAction _decode(int index, Object? value, String planHash) {
    _only(value, {'label', 'entries', 'lists', 'slots', 'edits'}, 'action');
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
      items('entries'),
      items('lists'),
      items('slots'),
      items('edits'),
      planHash,
    );
    final count =
        result.entries.length +
        result.lists.length +
        result.slots.length +
        result.edits.length;
    if (count == 0 || count > 10000) {
      throw MediaInputFailure('Action "$label" needs 1-10,000 items.');
    }
    return result;
  }

  /// The changes this action writes against [state], with a report. Items
  /// already present are skipped (retry writes nothing); edits write only
  /// fields that differ. A status edit is dated with its `date`, else
  /// [today] (the import's local date, as an app status tap would be).
  (List<MediaChange>, MediaImportReport) changes(
    MediaState state, {
    String? today,
  }) {
    final report = MediaImportReport(index, label);
    final imports = <String, Map<String, dynamic>>{};
    final out = <MediaChange>[];
    for (final e in entries) {
      final key = _key(e['key'], 'entry');
      final id = entryIdForKey(key);
      // Shape is checked even for a present entry: a bad plan fails whole.
      final value = _entryValue(key, e);
      if (state.entries.containsKey(id)) {
        report.entriesPresent.add(key);
        continue;
      }
      imports[id] = value;
      report.entriesNew.add(key);
    }
    for (final e in edits) {
      _only(e, {
        'entry',
        'manual',
        'status',
        'parkedReason',
        'who',
        'date',
      }, 'edit');
      final date = e.containsKey('date') ? e['date'] : today;
      if (date != null && !isMediaPartialDate(date)) {
        throw const MediaInputFailure(
          'edit.date must be YYYY, YYYY-MM or YYYY-MM-DD.',
        );
      }
      final key = _key(e['entry'], 'edit.entry');
      final id = entryIdForKey(key);
      final (manual, slots) = _layer(e['manual'], 'edit.manual', slots: true);
      final pending = imports[id];
      if (pending != null) {
        // Same action: the edit becomes part of the entry's one effect.
        final values = pending['values'] as Map<String, dynamic>;
        final into = pending['manual'] as Map<String, dynamic>;
        for (final m in manual.entries) {
          // Source IDs merge per source, as an edit's would.
          into[m.key] = m.key == 'ids' && into['ids'] is Map
              ? {...into['ids'] as Map, ...m.value as Map}
              : m.value;
        }
        (pending['slots'] as Map<String, dynamic>).addAll(slots);
        if (e['status'] != null) values['status'] = e['status'];
        if (e.containsKey('parkedReason')) {
          values['parkedReason'] = e['parkedReason'];
        }
        if (e['who'] != null) values['who'] = sortedPeople(_people(e['who']));
        report.edits.add(key);
        continue;
      }
      if (!state.entries.containsKey(id) || state.entries[id]!.deleted) {
        throw MediaInputFailure('Edit names unknown entry $key.');
      }
      final before = out.length;
      final edit = editEntryChange(
        state,
        id,
        manual: manual,
        slots: slots,
        values: {if (e['who'] != null) 'who': sortedPeople(_people(e['who']))},
      );
      if (edit != null) out.add(edit);
      final status = e['status'] as String?;
      final entry = state.entries[id]!;
      final reason = e['parkedReason'] as String?;
      if (status != null &&
          (status != entry.status ||
              status == 'Parked' && reason != entry.parkedReason)) {
        final action = switch (status) {
          'In progress' => MediaStatusAction.start,
          'Parked' => MediaStatusAction.park,
          'Finished' => MediaStatusAction.finish,
          'Dropped' => MediaStatusAction.drop,
          'Backlog' => MediaStatusAction.backlog,
          _ => throw MediaInputFailure('Unknown status $status.'),
        };
        out.addAll(
          statusChanges(
            state,
            id,
            action,
            date: date as String?,
            reason: reason,
            // One playthrough per plan action: a later plan's Finish never
            // writes into an earlier one's.
            playthroughId: childId(
              'media-playthrough',
              key,
              'import-status:$planHash:$index:$status',
            ),
          ),
        );
      }
      if (out.length > before) report.edits.add(key);
    }
    // Entries first, in plan order, then edits, lists and slots.
    out.insertAll(0, [
      for (final MapEntry(key: id, value: value) in imports.entries)
        _import(id, value),
    ]);
    final known = {
      ...state.entries.keys.where((id) => !state.entries[id]!.deleted),
      ...imports.keys,
    };
    for (final l in lists) {
      _only(l, {'key', 'name', 'kind', 'notes', 'position', 'members'}, 'list');
      final key = _key(l['key'], 'list');
      final id = listIdForKey(key);
      if (state.lists.any((x) => x.id == id)) {
        report.listsPresent.add(key);
        continue;
      }
      final members = l['members'] ?? const [];
      if (members is! List) throw MediaInputFailure('list.members is a list.');
      final seen = <String>{};
      final wire = <Map<String, Object?>>[];
      for (final (i, m) in members.indexed) {
        _only(m, {'entry', 'excluded', 'manualPosition'}, 'member');
        final entryKey = _key((m as Map)['entry'], 'member.entry');
        final entry = entryIdForKey(entryKey);
        if (!known.contains(entry)) {
          throw MediaInputFailure('List $key names unknown entry $entryKey.');
        }
        if (!seen.add(entry)) continue;
        wire.add({
          'entry': entry,
          'excluded': m['excluded'] == true,
          'manualPosition': (m['manualPosition'] as int?) ?? i,
        });
      }
      try {
        out.add(
          listChange(
            id,
            values: {
              'name': l['name'],
              'kind': l['kind'] ?? 'Other',
              'notes': l['notes'] ?? '',
              'position': l['position'] ?? 0,
            },
            members: wire,
          ),
        );
      } on FormatException catch (error) {
        throw MediaInputFailure('List $key: ${error.message}');
      }
      report.listsNew.add(key);
    }
    for (final s in slots) {
      _only(s, {'key', 'name', 'position', 'candidates'}, 'slot');
      final key = _key(s['key'], 'slot');
      final id = slotIdForKey(key);
      if (state.slots.any((x) => x.id == id)) {
        report.slotsPresent.add(key);
        continue;
      }
      final name = s['name'];
      try {
        out.add(
          slotChange(id, {
            'name': name,
            'position': s['position'] ?? 0,
            'candidates':
                s['candidates'] ??
                (name is String && name.trim().toLowerCase() == 'series'
                    ? 'series'
                    : 'tags'),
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

  MediaChange _import(String id, Map<String, dynamic> value) {
    try {
      validateMediaValue('entry.import', id, mediaNamespace, value);
    } on FormatException catch (error) {
      throw MediaInputFailure('Entry ${_keyOf(id)}: ${error.message}');
    }
    return MediaChange('entry.import', id, value);
  }

  final _keys = <String, String>{};
  String _keyOf(String id) => _keys[id] ?? id;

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

  List<String> _people(Object? who) {
    if (who is! List || who.any((w) => w is! String)) {
      throw const MediaInputFailure('who is a list of names.');
    }
    return who.cast<String>();
  }

  Map<String, dynamic> _entryValue(String key, Map<String, Object?> e) {
    _only(e, {
      'key',
      'type',
      'title',
      'partOf',
      'status',
      'parkedReason',
      'who',
      'added',
      'manual',
      'auto',
      'autoSlots',
      'owned',
      'notes',
      'playthroughs',
    }, 'entry');
    _keys[entryIdForKey(key)] = key;
    final (manual, slots) = _layer(e['manual'], 'manual', slots: true);
    final (auto, _) = _layer(e['auto'], 'auto');
    final owned = <String, Map<String, Object?>>{};
    for (final o in (e['owned'] as List?) ?? const []) {
      _only(o, {'platform', 'format'}, 'owned');
      final platform = (o as Map)['platform'];
      final format = o['format'] ?? 'unknown';
      final id = childId('media-owned', key, '$platform\n$format');
      owned[id] = {'id': id, 'platform': platform, 'format': format};
    }
    final playIds = <String, String>{};
    final plays = <Map<String, Object?>>[];
    for (final p in (e['playthroughs'] as List?) ?? const []) {
      _only(p, {
        'key',
        'started',
        'finished',
        'level',
        'verdict',
        'ended',
        'hours',
        'platform',
      }, 'playthrough');
      final pk = _key((p as Map)['key'], 'playthrough');
      final id = childId('media-playthrough', key, pk);
      playIds[pk] = id;
      plays.add({
        'id': id,
        'started': p['started'],
        'finished': p['finished'],
        'level': p['level'] ?? 'unknown',
        'verdict': p['verdict'],
        'ended': p['ended'],
        'minutes': _minutes(p['hours'], 'playthrough.hours'),
        'platform': p['platform'],
      });
    }
    final notes = <Map<String, Object?>>[];
    for (final n in (e['notes'] as List?) ?? const []) {
      _only(n, {'key', 'date', 'text', 'playthrough'}, 'note');
      final nk = _key((n as Map)['key'], 'note');
      final play = n['playthrough'];
      notes.add({
        'id': childId('media-note', key, nk),
        'date': n['date'],
        'text': n['text'],
        'playthrough': play == null
            ? null
            : playIds[play] ??
                  (throw MediaInputFailure(
                    'Note $nk names unknown playthrough $play.',
                  )),
      });
    }
    final status = e['status'] ?? 'Backlog';
    return {
      'values': {
        'type': e['type'] ?? 'Game',
        'title': e['title'] is String ? (e['title'] as String).trim() : null,
        'partOf': e['partOf'],
        'status': status,
        'parkedReason': status == 'Parked' ? e['parkedReason'] : null,
        'who': sortedPeople(_people(e['who'] ?? const ['Lee'])),
        'added': e['added'],
      },
      'manual': manual,
      'auto': auto,
      'slots': slots,
      'autoSlots': [
        for (final s in ((e['autoSlots'] as List?) ?? const []))
          slotIdForKey(s as String),
      ]..sort(),
      'owned': owned.values.toList(),
      'notes': notes,
      'playthroughs': plays,
    };
  }
}

class MediaImportReport {
  MediaImportReport(this.index, this.label);
  final int index;
  final String label;
  final entriesNew = <String>[], entriesPresent = <String>[];
  final listsNew = <String>[], listsPresent = <String>[];
  final slotsNew = <String>[], slotsPresent = <String>[];
  final edits = <String>[];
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
    'slots': {'new': slotsNew.length, 'present': slotsPresent.length},
    'edits': edits.length,
    if (entriesPresent.isNotEmpty) 'presentEntryKeys': entriesPresent,
  };
}
