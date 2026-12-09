import 'package:uuid/uuid.dart';

import 'media_record.dart';
import 'media_state.dart';

/// One Media effect to append: family, subject and value. A list of changes
/// is one action (one record, one Undo).
class MediaChange {
  const MediaChange(this.family, this.subject, this.value);
  final String family, subject;
  final Map<String, dynamic> value;
  Map<String, Object?> toJson() => {
    'family': family,
    'subject': subject,
    'value': value,
  };
}

/// A person's request refused before anything is written.
class MediaInputFailure extends FormatException {
  const MediaInputFailure(super.message);
}

String newMediaId() => const Uuid().v4();

List<String> sortedPeople(Iterable<String> who) =>
    {for (final w in who) w.trim()}.where((w) => w.isNotEmpty).toList()..sort();

bool _same(Object? a, Object? b) {
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_same(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (!b.containsKey(e.key) || !_same(e.value, b[e.key])) return false;
    }
    return true;
  }
  return a == b;
}

MediaEntry requireEntry(MediaState state, String id) {
  final e = state.entries[id];
  if (e == null || e.deleted) throw const MediaInputFailure('No such entry.');
  return e;
}

/// A new entry (app Add and `media add`). The first edit creates it.
MediaChange addEntryChange({
  required String id,
  required String title,
  String type = 'Game',
  String status = 'Backlog',
  String? partOf,
  String? parkedReason,
  List<String> who = const ['Lee'],
  String? added,
}) {
  final value = {
    'values': {
      'type': type,
      'title': title.trim(),
      'status': status,
      'partOf': partOf,
      'parkedReason': status == 'Parked' ? parkedReason : null,
      'who': sortedPeople(who),
      'added': added,
    },
  };
  validateMediaValue('entry.edit', id, mediaNamespace, value);
  return MediaChange('entry.edit', id, value);
}

/// Manual-layer and base edits; only fields that differ are written. Slot
/// overrides map slot ID to true/false, or null to use the automatic tag.
/// [useAuto] removes manual values ("Use automatic").
MediaChange? editEntryChange(
  MediaState state,
  String id, {
  Map<String, Object?> values = const {},
  Map<String, Object?> manual = const {},
  List<String> useAuto = const [],
  Map<String, bool?> slots = const {},
}) {
  final e = requireEntry(state, id);
  final current = <String, Object?>{
    'type': e.type,
    'title': e.title,
    'partOf': e.partOf,
    'status': e.status,
    'parkedReason': e.parkedReason,
    'who': e.who,
    'added': e.added,
    'deleted': e.deleted,
  };
  final v = <String, Object?>{
    for (final x in values.entries)
      if (!_same(current[x.key], x.value)) x.key: x.value,
  };
  final m = <String, Object?>{};
  for (final x in manual.entries) {
    if (x.key == 'ids') {
      final ids = <String, Object?>{
        for (final i in (x.value as Map).entries)
          if (!((e.manual['ids'] as Map?)?.containsKey(i.key) == true &&
              (e.manual['ids'] as Map)[i.key] == i.value))
            i.key as String: i.value,
      };
      if (ids.isNotEmpty) m['ids'] = ids;
    } else if (!e.manual.containsKey(x.key) ||
        !_same(e.manual[x.key], x.value)) {
      m[x.key] = x.value;
    }
  }
  final restore = <String>{
    for (final f in useAuto)
      if (f.startsWith('ids.')
          ? (e.manual['ids'] as Map?)?.containsKey(f.substring(4)) == true
          : e.manual.containsKey(f))
        f,
  }.toList()..sort();
  final s = <String, Object?>{
    for (final x in slots.entries)
      if (e.manualSlots[x.key] != x.value) x.key: x.value,
  };
  final value = <String, dynamic>{
    if (v.isNotEmpty) 'values': v,
    if (m.isNotEmpty) 'manual': m,
    if (restore.isNotEmpty) 'useAuto': restore,
    if (s.isNotEmpty) 'slots': s,
  };
  if (value.isEmpty) return null;
  validateMediaValue('entry.edit', id, mediaNamespace, value);
  return MediaChange('entry.edit', id, value);
}

/// Automatic-layer facts from enrichment; written only on a real change.
/// It never touches the manual layer.
MediaChange? autoEntryChange(
  MediaState state,
  String id, {
  Map<String, Object?> auto = const {},
  List<String>? autoSlots,
}) {
  final e = requireEntry(state, id);
  final a = <String, Object?>{};
  for (final x in auto.entries) {
    if (x.key == 'ids') {
      final ids = <String, Object?>{
        for (final i in (x.value as Map).entries)
          if (!((e.auto['ids'] as Map?)?.containsKey(i.key) == true &&
              (e.auto['ids'] as Map)[i.key] == i.value))
            i.key as String: i.value,
      };
      if (ids.isNotEmpty) a['ids'] = ids;
    } else if (!e.auto.containsKey(x.key) || !_same(e.auto[x.key], x.value)) {
      a[x.key] = x.value;
    }
  }
  final slots = autoSlots == null ? null : ([...autoSlots.toSet()]..sort());
  final changedSlots = slots != null && !_same(slots, [...e.autoSlots]..sort());
  final value = <String, dynamic>{
    if (a.isNotEmpty) 'auto': a,
    if (changedSlots) 'autoSlots': slots,
  };
  if (value.isEmpty) return null;
  validateMediaValue('entry.auto', id, mediaNamespace, value);
  return MediaChange('entry.auto', id, value);
}

enum MediaStatusAction { start, park, finish, drop, backlog }

String _defaultLevel(MediaEntry e) => switch (e.target) {
  '100%' => '100%',
  'Credits' => 'Credits',
  _ => switch (e.type) {
    'Show' || 'Episode' || 'Movie' => 'Watched',
    'Book' || 'Comic' => 'Read',
    _ => 'Credits',
  },
};

/// Status and the playthrough change in one effect (design §2): Start opens
/// one (unless one is already open, as after Park), Finish and Drop close the
/// open one (creating a dated record when none is open), Back to backlog
/// closes an open one as unfinished.
MediaChange statusChange(
  MediaState state,
  String id,
  MediaStatusAction action, {
  String? date,
  String? reason,
  String? level,
  String? verdict,
  int? minutes,
  String? platform,
  String? playthroughId,
}) {
  final e = requireEntry(state, id);
  final open = e.playthroughs
      .where((p) => p.ended == 'open' && p.id != null)
      .toList();
  final current = open.isEmpty ? null : open.last;
  Map<String, Object?>? play;
  String status;
  switch (action) {
    case MediaStatusAction.start:
      status = 'In progress';
      if (current == null) {
        play = {
          'id': playthroughId ?? newMediaId(),
          'started': date,
          'finished': null,
          'level': 'unknown',
          'verdict': null,
          'ended': 'open',
          'minutes': minutes,
          'platform': platform,
        };
      } else if (minutes != null || platform != null) {
        play = {'id': current.id, 'minutes': ?minutes, 'platform': ?platform};
      }
    case MediaStatusAction.park:
      status = 'Parked';
    case MediaStatusAction.finish || MediaStatusAction.drop:
      final finish = action == MediaStatusAction.finish;
      status = finish ? 'Finished' : 'Dropped';
      play = {
        'id': current?.id ?? playthroughId ?? newMediaId(),
        if (current == null) 'started': null,
        'finished': date,
        'ended': finish ? 'finished' : 'dropped',
        if (finish || level != null) 'level': level ?? _defaultLevel(e),
        if (current == null && !finish && level == null) 'level': 'unknown',
        if (verdict != null || current == null) 'verdict': verdict,
        if (minutes != null || current == null) 'minutes': minutes,
        if (platform != null || current == null) 'platform': platform,
      };
    case MediaStatusAction.backlog:
      status = 'Backlog';
      if (current != null) {
        play = {'id': current.id, 'ended': 'unfinished', 'finished': null};
      }
  }
  final value = <String, dynamic>{
    'status': status,
    'parkedReason': action == MediaStatusAction.park ? reason : null,
    'playthrough': play,
  };
  validateMediaValue('entry.status', id, mediaNamespace, value);
  return MediaChange('entry.status', id, value);
}

/// A status command as one action: [statusChange] plus, when it closes the
/// entry's open playthrough, every other playthrough still open (left by an
/// Undo or a concurrent edit) closed as `unfinished`.
List<MediaChange> statusChanges(
  MediaState state,
  String id,
  MediaStatusAction action, {
  String? date,
  String? reason,
  String? level,
  String? verdict,
  int? minutes,
  String? platform,
  String? playthroughId,
}) {
  final main = statusChange(
    state,
    id,
    action,
    date: date,
    reason: reason,
    level: level,
    verdict: verdict,
    minutes: minutes,
    platform: platform,
    playthroughId: playthroughId,
  );
  if (action == MediaStatusAction.start || action == MediaStatusAction.park) {
    return [main];
  }
  final closed = (main.value['playthrough'] as Map?)?['id'];
  return [
    main,
    for (final p in state.entries[id]!.playthroughs)
      if (p.ended == 'open' && p.id != null && p.id != closed)
        playthroughChange(state, id, {
          'id': p.id,
          'ended': 'unfinished',
          'finished': null,
        }),
  ];
}

MediaChange playthroughChange(
  MediaState state,
  String entry,
  Map<String, Object?> fields,
) {
  requireEntry(state, entry);
  final value = <String, dynamic>{'playthrough': fields};
  validateMediaValue('playthrough.edit', entry, mediaNamespace, value);
  return MediaChange('playthrough.edit', entry, value);
}

MediaChange noteChange(
  MediaState state,
  String entry,
  Map<String, Object?> fields,
) {
  requireEntry(state, entry);
  final value = <String, dynamic>{'note': fields};
  validateMediaValue('note.edit', entry, mediaNamespace, value);
  return MediaChange('note.edit', entry, value);
}

MediaChange ownedChange(
  MediaState state,
  String entry,
  Map<String, Object?> fields,
) {
  requireEntry(state, entry);
  final value = <String, dynamic>{'owned': fields};
  validateMediaValue('owned.edit', entry, mediaNamespace, value);
  return MediaChange('owned.edit', entry, value);
}

/// List values and member changes. Members: entry ID → {in, excluded,
/// manualPosition}.
MediaChange listChange(
  String list, {
  Map<String, Object?> values = const {},
  List<Map<String, Object?>> members = const [],
}) {
  final value = <String, dynamic>{
    'values': values,
    'members': [
      // A member added back starts included, not with its old exclusion.
      for (final m in members)
        m['in'] == true && !m.containsKey('excluded')
            ? {...m, 'excluded': false}
            : m,
    ],
  };
  validateMediaValue('list.edit', list, mediaNamespace, value);
  return MediaChange('list.edit', list, value);
}

MediaChange slotChange(String slot, Map<String, Object?> values) {
  final value = <String, dynamic>{'values': values};
  validateMediaValue('slot.edit', slot, mediaNamespace, value);
  return MediaChange('slot.edit', slot, value);
}

/// Next position after every existing list (lists are ordered by position).
int nextListPosition(MediaState state) => state.lists.isEmpty
    ? 0
    : state.lists.map((l) => l.position).reduce((a, b) => a > b ? a : b) + 1;

int nextSlotPosition(MediaState state) => state.slots.isEmpty
    ? 0
    : state.slots.map((s) => s.position).reduce((a, b) => a > b ? a : b) + 1;

/// Positions that move list [id] to [index] (0-based) among all lists by
/// rewriting only what must change: one effect when a gap exists, else a
/// renumbering of every list (still one action).
List<MediaChange> moveListChanges(MediaState state, String id, int index) {
  final order = state.lists.map((l) => l.id).toList();
  if (!order.remove(id)) throw const MediaInputFailure('No such list.');
  final at = index.clamp(0, order.length);
  order.insert(at, id);
  final positions = {for (final l in state.lists) l.id: l.position};
  final before = at == 0 ? null : positions[order[at - 1]];
  final after = at == order.length - 1 ? null : positions[order[at + 1]];
  int? single;
  if (before == null && after == null) {
    single = positions[id];
  } else if (before == null) {
    single = after! - 1024;
  } else if (after == null) {
    single = before + 1024;
  } else if (after - before > 1) {
    single = before + (after - before) ~/ 2;
  }
  if (single != null) {
    return single == positions[id]
        ? const []
        : [
            listChange(id, values: {'position': single}),
          ];
  }
  return [
    for (var i = 0; i < order.length; i++)
      if (positions[order[i]] != i * 1024)
        listChange(order[i], values: {'position': i * 1024}),
  ];
}

/// Undo of a whole earlier action: one `media.undo` per non-Undo operation.
List<MediaChange> undoChanges(String space, Iterable<MediaRecord> records) => [
  for (final r in records)
    if (r.family != 'media.undo')
      MediaChange('media.undo', space, {'retracts': r.id}),
];
