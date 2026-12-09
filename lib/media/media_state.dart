import 'media_record.dart';

/// The Media projection (design/media.md §2): a pure fold of admitted Media
/// operations in canonical order (clock, writer, sequence). Every family is a
/// set of field writes; the last write of a field wins. Undo retracts every
/// write of its operation, so a field falls back to its previous write. The
/// fold writes nothing; it is rebuilt from canonical history.

class MediaPlaythrough {
  MediaPlaythrough._(
    this.id,
    this.started,
    this.finished,
    this.level,
    this.verdict,
    this.ended,
    this.minutes,
    this.platform, {
    this.repaired = false,
    this.synthetic = false,
  });

  /// Null only for the repair rule's displayed open playthrough.
  final String? id;
  final String? started, finished, verdict, platform;
  final String level, ended;
  final int? minutes;

  /// Displayed `unfinished` because a concurrent status change left it open.
  final bool repaired;

  /// Displayed for an In progress entry with no open playthrough.
  final bool synthetic;

  Map<String, Object?> toJson() => {
    'id': id,
    'started': started,
    'finished': finished,
    'level': level,
    'verdict': verdict,
    'ended': ended,
    'minutes': minutes,
    'platform': platform,
    if (repaired) 'repaired': true,
    if (synthetic) 'synthetic': true,
  };
}

class MediaNote {
  const MediaNote(this.id, this.date, this.text, this.playthrough);
  final String id;
  final String? date, playthrough;
  final String text;
  Map<String, Object?> toJson() => {
    'id': id,
    'date': date,
    'text': text,
    'playthrough': playthrough,
  };
}

class MediaOwned {
  const MediaOwned(this.id, this.platform, this.format);
  final String id, platform, format;
  Map<String, Object?> toJson() => {
    'id': id,
    'platform': platform,
    'format': format,
  };
}

class MediaEntry {
  MediaEntry._(this.id);
  final String id;
  String type = 'Game', title = 'Untitled', status = 'Backlog';
  String? partOf, parkedReason, added;
  List<String> who = const [];
  bool deleted = false;

  /// What a person set; absent keys have no manual value.
  final Map<String, Object?> manual = {};

  /// What the enrichment job or an import's source facts set.
  final Map<String, Object?> auto = {};

  /// Per-slot overrides: true = on, false = off.
  final Map<String, bool> manualSlots = {};
  Set<String> autoSlots = {};
  List<MediaPlaythrough> playthroughs = const [];
  List<MediaNote> notes = const [];
  List<MediaOwned> owned = const [];

  /// Display value: manual if present, else automatic. `ids` merges per source.
  Object? field(String name) {
    if (name == 'ids') return ids;
    return manual.containsKey(name) ? manual[name] : auto[name];
  }

  bool isManual(String name) => manual.containsKey(name);

  late final Map<String, String?> ids = {
    for (final source in mediaSourceIds)
      if ((manual['ids'] as Map?)?.containsKey(source) == true ||
          (auto['ids'] as Map?)?.containsKey(source) == true)
        source: (manual['ids'] as Map?)?.containsKey(source) == true
            ? (manual['ids'] as Map)[source] as String?
            : (auto['ids'] as Map)[source] as String?,
  };

  String? get target => field('target') as String?;
  String? get released => field('released') as String?;
  int? get hltbMainMinutes => field('hltbMainMinutes') as int?;
  int? get hltb100Minutes => field('hltb100Minutes') as int?;
  int? get opencritic => field('opencritic') as int?;
  List<String> list(String name) =>
      ((field(name) as List?) ?? const []).cast<String>();

  /// Shown slot tags: the manual override where one exists, else automatic.
  late final Set<String> slots = {
    for (final id in autoSlots)
      if (manualSlots[id] != false) id,
    for (final e in manualSlots.entries)
      if (e.value) e.key,
  };

  /// A Backlog entry with an earlier finished playthrough.
  bool get replay =>
      status == 'Backlog' && playthroughs.any((p) => p.ended == 'finished');

  bool get inProgress => status == 'In progress';

  /// Played through: Finished, or a replay waiting in the backlog.
  bool get done => status == 'Finished' || replay;

  Map<String, Object?> toJson() => {
    'id': id,
    'type': type,
    'title': title,
    'partOf': partOf,
    'status': status,
    'parkedReason': parkedReason,
    'who': who,
    'added': added,
    'deleted': deleted,
    'replay': replay,
    'display': {
      for (final f in mediaLayerFields)
        if (f == 'ids' ? ids.isNotEmpty : field(f) != null) f: field(f),
    },
    'manual': {
      for (final f in mediaLayerFields)
        if (manual.containsKey(f)) f: _sortedKeys(manual[f]),
    },
    'auto': {
      for (final f in mediaLayerFields)
        if (auto.containsKey(f)) f: _sortedKeys(auto[f]),
    },
    'slots': [...slots]..sort(),
    'manualSlots': Map.fromEntries(
      manualSlots.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    ),
    'autoSlots': [...autoSlots]..sort(),
    'playthroughs': [for (final p in playthroughs) p.toJson()],
    'notes': [for (final n in notes) n.toJson()],
    'owned': [for (final o in owned) o.toJson()],
  };
}

class _Keyed {
  _Keyed(this.member, this.release, this.order);
  final MediaMember member;
  final String? release;
  final int order;
}

class MediaMember {
  const MediaMember(this.entry, this.excluded, this.manualPosition);
  final MediaEntry entry;
  final bool excluded;
  final int? manualPosition;
}

class MediaList {
  MediaList._(
    this.id,
    this.name,
    this.kind,
    this.notes,
    this.position,
    this.members,
    this.excluded,
    this.next,
  );
  final String id, name, kind, notes;
  final int position;

  /// Non-excluded members in list order.
  final List<MediaMember> members;

  /// Excluded members, shown as a group at the end.
  final List<MediaMember> excluded;
  final MediaEntry? next;

  /// Members played through: Finished, or a replay (Backlog with a finished
  /// playthrough). "7 of 19" counts these.
  int get done => members.where((m) => m.entry.done).length;
  int get total => members.length;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind,
    'notes': notes,
    'position': position,
    'done': done,
    'total': total,
    'next': next?.id,
    'members': [
      for (final m in members)
        {'entry': m.entry.id, 'manualPosition': m.manualPosition},
    ],
    'excluded': [
      for (final m in excluded)
        {'entry': m.entry.id, 'manualPosition': m.manualPosition},
    ],
  };
}

class MediaSlot {
  MediaSlot._(
    this.id,
    this.name,
    this.position,
    this.candidates,
    this.filling,
    this.candidate,
    this.candidateList,
  );
  final String id, name, candidates;
  final int position;

  /// In progress entries tagged with this slot.
  final List<MediaEntry> filling;

  /// For an empty slot only: the app's model-free suggestion.
  final MediaEntry? candidate;

  /// The list whose Next [candidate] is, if it came from a list.
  final MediaList? candidateList;
  bool get open => filling.isEmpty;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'position': position,
    'candidates': candidates,
    'filling': [for (final e in filling) e.id],
    'candidate': candidate?.id,
    'candidateList': candidateList?.id,
  };
}

/// Compares dates of differing precision (releases, playthroughs); a year
/// sorts before its months, a month before its days.
String _releaseKey(String released) => switch (released.length) {
  4 => '$released-00-00',
  7 => '$released-00',
  _ => released,
};

/// Unknown dates count as released; only a known future date holds an entry.
bool mediaReleased(String? released, String today) {
  if (released == null) return true;
  return released.compareTo(today.substring(0, released.length)) <= 0;
}

class _ListBuilder {
  _ListBuilder(this.id);
  final String id;
  String name = 'Untitled list', kind = 'Other', notes = '';
  int position = 0;
  bool deleted = false;
  final members = <String, Map<String, Object?>>{};

  /// First appearance of each member among this list's own operations.
  final firstSeen = <String, int>{};
}

class _SlotBuilder {
  _SlotBuilder(this.id);
  final String id;
  String name = 'Slot', candidates = 'tags';
  int position = 0;
  bool deleted = false;
}

class _EntryBuilder {
  _EntryBuilder(this.id);
  final String id;
  final base = <String, Object?>{};
  final manual = <String, Object?>{};
  final auto = <String, Object?>{};
  final manualSlots = <String, bool>{};
  List<String> autoSlots = const [];
  final playthroughs = <String, Map<String, Object?>>{};
  final notes = <String, Map<String, Object?>>{};
  final owned = <String, Map<String, Object?>>{};

  /// Written by an import or an edit that sets the title. Without one the
  /// entry does not exist (its creation was undone), whatever else names it.
  bool created = false;

  /// First-write order of each note (canonical order of application).
  final noteOrder = <String, int>{};

  void layer(Map<String, Object?> target, Map values) {
    for (final e in values.entries) {
      if (e.key == 'ids') {
        final ids = Map<String, Object?>.from(
          (target['ids'] as Map?) ?? const {},
        )..addAll(Map<String, Object?>.from(e.value as Map));
        target['ids'] = ids;
      } else {
        target[e.key as String] = e.value;
      }
    }
  }
}

void _note(_EntryBuilder e, Object? item) {
  final id = (item as Map)['id'] as String;
  e.noteOrder.putIfAbsent(id, () => e.noteOrder.length);
  _merge(e.notes, item);
}

void _merge(Map<String, Map<String, Object?>> into, Object? item) {
  final map = item as Map;
  final id = map['id'] as String;
  (into[id] ??= {}).addAll({
    for (final e in map.entries)
      if (e.key != 'id') e.key as String: e.value,
  });
}

class MediaState {
  MediaState._(
    this.entries,
    this.lists,
    this.slots,
    this.listsOf,
    this.operationCount,
  );

  factory MediaState.empty() =>
      MediaState._(const {}, const [], const [], const {}, 0);

  /// Every entry ever written, including deleted ones.
  final Map<String, MediaEntry> entries;

  /// Lists by priority (position, then name, then id); deleted lists omitted.
  final List<MediaList> lists;

  /// Slots by position; deleted slots omitted.
  final List<MediaSlot> slots;

  /// Lists (by priority) containing each entry, excluded memberships included.
  final Map<String, List<MediaList>> listsOf;
  final int operationCount;

  Iterable<MediaEntry> get visible => entries.values.where((e) => !e.deleted);

  /// In progress entries no slot claims.
  List<MediaEntry> get otherInProgress => [
    for (final e in visible)
      if (e.inProgress && !slots.any((s) => e.slots.contains(s.id))) e,
  ]..sort(_byTitle);

  int get listCount => lists.length;

  /// Search across title, part-of, notes and developer.
  List<MediaEntry> search(
    String query, {
    String? status,
    String? type,
    String? who,
  }) {
    final q = query.trim().toLowerCase();
    return [
      for (final e in visible)
        if ((status == null || e.status == status) &&
            (type == null || e.type == type) &&
            (who == null || e.who.contains(who)) &&
            (q.isEmpty ||
                e.title.toLowerCase().contains(q) ||
                (e.partOf ?? '').toLowerCase().contains(q) ||
                e.notes.any((n) => n.text.toLowerCase().contains(q)) ||
                e.list('developers').any((d) => d.toLowerCase().contains(q))))
          e,
    ]..sort(_byTitle);
  }

  /// Fold [records] (any order) into the projection as of [today] (local
  /// civil date, YYYY-MM-DD; it decides which entries are released).
  factory MediaState.fold(
    Iterable<MediaRecord> records, {
    required String today,
  }) => MediaProjection().update(records, today: today);
}

/// The incremental Media projection. Every operation changes exactly one
/// subject (an entry, list or slot; an Undo changes its target's subject), and
/// a subject's state is a fold of its own non-retracted operations in
/// canonical order. New operations are therefore applied in place when they
/// are the newest of their subject, and otherwise (an earlier peer clock, or
/// an Undo) only that subject is replayed. Entries and lists depending on a
/// changed subject are rebuilt; slots and the list index are derived anew.
/// The result always equals a fold of the whole set.
class MediaProjection {
  final _bySubject = <String, List<MediaRecord>>{};
  final _known = <String, MediaRecord>{};
  final _retracted = <String>{};
  final _entries = <String, _EntryBuilder>{};
  final _lists = <String, _ListBuilder>{};
  final _slots = <String, _SlotBuilder>{};

  /// Lists whose builders name each entry (any membership state).
  final _memberOf = <String, Set<String>>{};
  final _builtEntries = <String, MediaEntry>{};
  final _builtLists = <String, MediaList>{};
  String _today = '';
  MediaState _state = MediaState.empty();
  MediaState get state => _state;

  /// Instrumentation: subjects replayed and derived rebuilds.
  int replays = 0, rebuiltEntries = 0, rebuiltLists = 0;

  /// Bring the projection up to the admitted set [records] (append-only:
  /// already applied records are recognised by ID).
  MediaState update(Iterable<MediaRecord> records, {required String today}) {
    final fresh = <MediaRecord>[];
    var seen = 0;
    for (final r in records) {
      if (_known.containsKey(r.id)) {
        seen++;
      } else {
        fresh.add(r);
      }
    }
    if (seen != _known.length) {
      // Something applied earlier is not in this admitted set (a staged
      // admission that never published): start over from the set given.
      _reset();
      return update(records, today: today);
    }
    fresh.sort(compareMediaRecords);
    if (fresh.isEmpty && today == _today) return _state;
    final dirtyEntries = <String>{}, dirtyLists = <String>{};
    final replay = <String>{};
    for (final op in fresh) {
      _known[op.id] = op;
      if (op.family == 'media.undo') {
        final target = op.value['retracts'] as String;
        _retracted.add(target);
        final undone = _known[target];
        if (undone != null && undone.family != 'media.undo') {
          replay.add(undone.subject);
        }
        continue;
      }
      final ops = _bySubject[op.subject] ??= [];
      final newest = ops.isEmpty || compareMediaRecords(ops.last, op) < 0;
      if (newest) {
        ops.add(op);
      } else {
        final at = ops.indexWhere((o) => compareMediaRecords(o, op) > 0);
        ops.insert(at, op);
      }
      if (_retracted.contains(op.id)) continue;
      if (newest && !replay.contains(op.subject)) {
        _apply(op);
      } else {
        replay.add(op.subject);
      }
      _mark(op, dirtyEntries, dirtyLists);
    }
    for (final subject in replay) {
      replays++;
      _entries.remove(subject);
      final list = _lists.remove(subject);
      // The replay re-adds the members it still names.
      for (final entry in list?.members.keys ?? const <String>[]) {
        final of = _memberOf[entry];
        if (of != null && of.remove(subject) && of.isEmpty) {
          _memberOf.remove(entry);
        }
      }
      _slots.remove(subject);
      for (final op in _bySubject[subject] ?? const <MediaRecord>[]) {
        if (!_retracted.contains(op.id)) _apply(op);
      }
      for (final op in _bySubject[subject] ?? const <MediaRecord>[]) {
        _mark(op, dirtyEntries, dirtyLists);
      }
    }
    final dayChanged = today != _today;
    _today = today;
    for (final id in dirtyEntries) {
      final b = _entries[id];
      if (b == null || !b.created) {
        _builtEntries.remove(id);
      } else {
        _builtEntries[id] = _buildEntry(b);
        rebuiltEntries++;
      }
      dirtyLists.addAll(_memberOf[id] ?? const {});
    }
    for (final id in dayChanged ? _lists.keys.toSet() : dirtyLists) {
      final b = _lists[id];
      if (b == null || b.deleted) {
        _builtLists.remove(id);
      } else {
        _builtLists[id] = _buildList(b);
        rebuiltLists++;
      }
    }
    _state = _derive();
    return _state;
  }

  void _reset() {
    _bySubject.clear();
    _known.clear();
    _retracted.clear();
    _entries.clear();
    _lists.clear();
    _slots.clear();
    _memberOf.clear();
    _builtEntries.clear();
    _builtLists.clear();
    _today = '';
    _state = MediaState.empty();
  }

  void _mark(MediaRecord op, Set<String> entries, Set<String> lists) {
    switch (op.family) {
      case 'list.edit':
        lists.add(op.subject);
      case 'slot.edit':
        break;
      default:
        entries.add(op.subject);
    }
  }

  void _apply(MediaRecord op) {
    final v = op.value;
    switch (op.family) {
      case 'entry.import':
        final e = _entries[op.subject] ??= _EntryBuilder(op.subject);
        e.created = true;
        e.base.addAll(Map<String, Object?>.from(v['values'] as Map));
        e.layer(e.manual, v['manual'] as Map);
        e.layer(e.auto, v['auto'] as Map);
        e.manualSlots.addAll(Map<String, bool>.from(v['slots'] as Map));
        e.autoSlots = (v['autoSlots'] as List).cast<String>();
        for (final x in v['owned'] as List) {
          _merge(e.owned, x);
        }
        for (final x in v['notes'] as List) {
          _note(e, x);
        }
        for (final x in v['playthroughs'] as List) {
          _merge(e.playthroughs, x);
        }
      case 'entry.edit':
        final e = _entries[op.subject] ??= _EntryBuilder(op.subject);
        if (v['values'] != null) {
          final values = v['values'] as Map;
          if (values.containsKey('title')) e.created = true;
          e.base.addAll(Map<String, Object?>.from(values));
        }
        if (v['manual'] != null) e.layer(e.manual, v['manual'] as Map);
        for (final f in (v['useAuto'] as List? ?? const []).cast<String>()) {
          final parts = f.split('.');
          if (parts.length == 1) {
            e.manual.remove(f);
          } else {
            final ids = Map<String, Object?>.from(
              (e.manual['ids'] as Map?) ?? const {},
            )..remove(parts[1]);
            if (ids.isEmpty) {
              e.manual.remove('ids');
            } else {
              e.manual['ids'] = ids;
            }
          }
        }
        for (final s in ((v['slots'] as Map?) ?? const {}).entries) {
          if (s.value == null) {
            e.manualSlots.remove(s.key);
          } else {
            e.manualSlots[s.key as String] = s.value as bool;
          }
        }
      case 'entry.auto':
        final e = _entries[op.subject] ??= _EntryBuilder(op.subject);
        if (v['auto'] != null) e.layer(e.auto, v['auto'] as Map);
        if (v['autoSlots'] != null) {
          e.autoSlots = (v['autoSlots'] as List).cast<String>();
        }
      case 'entry.status':
        final e = _entries[op.subject] ??= _EntryBuilder(op.subject);
        e.base['status'] = v['status'];
        e.base['parkedReason'] = v['parkedReason'];
        if (v['playthrough'] != null) {
          _merge(e.playthroughs, v['playthrough']);
        }
      case 'playthrough.edit':
        final e = _entries[op.subject] ??= _EntryBuilder(op.subject);
        _merge(e.playthroughs, v['playthrough']);
      case 'note.edit':
        final e = _entries[op.subject] ??= _EntryBuilder(op.subject);
        _note(e, v['note']);
      case 'owned.edit':
        final e = _entries[op.subject] ??= _EntryBuilder(op.subject);
        _merge(e.owned, v['owned']);
      case 'list.edit':
        final l = _lists[op.subject] ??= _ListBuilder(op.subject);
        final values = v['values'] as Map;
        if (values.containsKey('name')) l.name = values['name'] as String;
        if (values.containsKey('kind')) l.kind = values['kind'] as String;
        if (values.containsKey('notes')) l.notes = values['notes'] as String;
        if (values.containsKey('position')) {
          l.position = values['position'] as int;
        }
        if (values.containsKey('deleted')) {
          l.deleted = values['deleted'] as bool;
        }
        for (final m in v['members'] as List) {
          final member = m as Map;
          final entry = member['entry'] as String;
          l.firstSeen.putIfAbsent(entry, () => l.firstSeen.length);
          (_memberOf[entry] ??= {}).add(l.id);
          (l.members[entry] ??= {'in': true}).addAll({
            for (final e in member.entries)
              if (e.key != 'entry') e.key as String: e.value,
          });
        }
      case 'slot.edit':
        final s = _slots[op.subject] ??= _SlotBuilder(op.subject);
        final values = v['values'] as Map;
        if (values.containsKey('name')) s.name = values['name'] as String;
        if (values.containsKey('position')) {
          s.position = values['position'] as int;
        }
        if (values.containsKey('candidates')) {
          s.candidates = values['candidates'] as String;
        }
        if (values.containsKey('deleted')) {
          s.deleted = values['deleted'] as bool;
        }
    }
  }

  MediaEntry _buildEntry(_EntryBuilder b) {
    final e = MediaEntry._(b.id);
    final base = b.base;
    if (base['type'] is String) e.type = base['type'] as String;
    if (base['title'] is String) e.title = base['title'] as String;
    if (base['status'] is String) e.status = base['status'] as String;
    e.partOf = base['partOf'] as String?;
    e.parkedReason = base['parkedReason'] as String?;
    e.added = base['added'] as String?;
    e.who = List.unmodifiable(
      ((base['who'] as List?) ?? const []).cast<String>(),
    );
    e.deleted = base['deleted'] == true;
    e.manual.addAll(b.manual);
    e.auto.addAll(b.auto);
    e.manualSlots.addAll(b.manualSlots);
    e.autoSlots = b.autoSlots.toSet();
    final openStatus = e.status == 'In progress' || e.status == 'Parked';
    final plays = <MediaPlaythrough>[];
    for (final p in b.playthroughs.entries) {
      final f = p.value;
      if (f['deleted'] == true) continue;
      final ended = (f['ended'] as String?) ?? 'open';
      final repaired = ended == 'open' && !openStatus;
      plays.add(
        MediaPlaythrough._(
          p.key,
          f['started'] as String?,
          f['finished'] as String?,
          (f['level'] as String?) ?? 'unknown',
          f['verdict'] as String?,
          repaired ? 'unfinished' : ended,
          f['minutes'] as int?,
          f['platform'] as String?,
          repaired: repaired,
        ),
      );
    }
    if (e.status == 'In progress' && !plays.any((p) => p.ended == 'open')) {
      plays.add(
        MediaPlaythrough._(
          null,
          null,
          null,
          'unknown',
          null,
          'open',
          null,
          null,
          synthetic: true,
        ),
      );
    }
    plays.sort(_byPlaythroughDate);
    e.playthroughs = List.unmodifiable(plays);
    final order = b.noteOrder;
    final notes =
        <MediaNote>[
          for (final n in b.notes.entries)
            if (n.value['deleted'] != true && n.value['text'] is String)
              MediaNote(
                n.key,
                n.value['date'] as String?,
                n.value['text'] as String,
                n.value['playthrough'] as String?,
              ),
        ]..sort((x, y) {
          // Newest first; undated last; the same day by first write, newest
          // first (canonical order, so every install agrees).
          final c = (y.date ?? '').compareTo(x.date ?? '');
          return c != 0 ? c : order[y.id]!.compareTo(order[x.id]!);
        });
    e.notes = List.unmodifiable(notes);
    e.owned = List.unmodifiable(
      [
        for (final o in b.owned.entries)
          if (o.value['deleted'] != true && o.value['platform'] is String)
            MediaOwned(
              o.key,
              o.value['platform'] as String,
              (o.value['format'] as String?) ?? 'unknown',
            ),
      ]..sort((a, b) {
        final c = a.platform.compareTo(b.platform);
        return c != 0 ? c : a.id.compareTo(b.id);
      }),
    );
    return e;
  }

  MediaList _buildList(_ListBuilder l) {
    // Sort keys are computed once per member, not per comparison.
    final byRelease = l.kind != 'Other';
    final included = <_Keyed>[], excluded = <_Keyed>[];
    for (final m in l.members.entries) {
      final entry = _builtEntries[m.key];
      if (entry == null || entry.deleted || m.value['in'] == false) continue;
      final released = byRelease ? entry.released : null;
      final keyed = _Keyed(
        MediaMember(
          entry,
          m.value['excluded'] == true,
          m.value['manualPosition'] as int?,
        ),
        released == null ? null : _releaseKey(released),
        l.firstSeen[m.key] ?? 0,
      );
      (keyed.member.excluded ? excluded : included).add(keyed);
    }
    int compare(_Keyed a, _Keyed b) {
      if (byRelease) {
        final ra = a.release, rb = b.release;
        if ((ra == null) != (rb == null)) return ra == null ? 1 : -1;
        if (ra != null) {
          final c = ra.compareTo(rb!);
          if (c != 0) return c;
        }
      }
      final pa = a.member.manualPosition, pb = b.member.manualPosition;
      if ((pa == null) != (pb == null)) return pa == null ? 1 : -1;
      if (pa != null && pa != pb) return pa.compareTo(pb!);
      final c = a.order.compareTo(b.order);
      return c != 0 ? c : a.member.entry.id.compareTo(b.member.entry.id);
    }

    included.sort(compare);
    excluded.sort(compare);
    MediaEntry? next;
    for (final k in included) {
      final e = k.member.entry;
      // The next unplayed entry: a replay has been played.
      if (e.status == 'Backlog' &&
          !e.replay &&
          mediaReleased(e.released, _today)) {
        next = e;
        break;
      }
    }
    return MediaList._(
      l.id,
      l.name,
      l.kind,
      l.notes,
      l.position,
      List.unmodifiable([for (final k in included) k.member]),
      List.unmodifiable([for (final k in excluded) k.member]),
      next,
    );
  }

  MediaState _derive() {
    final lists = _builtLists.values.toList()
      ..sort((a, b) {
        final c = a.position.compareTo(b.position);
        if (c != 0) return c;
        final n = a.name.compareTo(b.name);
        return n != 0 ? n : a.id.compareTo(b.id);
      });
    final listsOf = <String, List<MediaList>>{};
    for (final l in lists) {
      for (final m in l.members) {
        (listsOf[m.entry.id] ??= []).add(l);
      }
      for (final m in l.excluded) {
        (listsOf[m.entry.id] ??= []).add(l);
      }
    }
    final slotBuilders = _slots.values.where((s) => !s.deleted).toList()
      ..sort((a, b) {
        final c = a.position.compareTo(b.position);
        if (c != 0) return c;
        final n = a.name.compareTo(b.name);
        return n != 0 ? n : a.id.compareTo(b.id);
      });
    final slotIds = {for (final s in slotBuilders) s.id};
    // One pass over entries: in progress and Backlog entries per slot tag.
    final filling = <String, List<MediaEntry>>{};
    final tagged = <String, List<MediaEntry>>{};
    for (final e in _builtEntries.values) {
      if (e.deleted || e.slots.isEmpty) continue;
      if (e.inProgress) {
        for (final s in e.slots) {
          if (slotIds.contains(s)) (filling[s] ??= []).add(e);
        }
      } else if (e.status == 'Backlog') {
        for (final s in e.slots) {
          if (slotIds.contains(s)) (tagged[s] ??= []).add(e);
        }
      }
    }
    final slots = <MediaSlot>[];
    for (final s in slotBuilders) {
      final fill = (filling[s.id] ?? <MediaEntry>[])..sort(_byTitle);
      MediaEntry? candidate;
      MediaList? from;
      if (fill.isEmpty) {
        if (s.candidates == 'series') {
          for (final l in lists) {
            if (l.kind == 'Series' && l.next != null) {
              candidate = l.next;
              from = l;
              break;
            }
          }
        } else {
          for (final l in lists) {
            if (l.next != null && l.next!.slots.contains(s.id)) {
              candidate = l.next;
              from = l;
              break;
            }
          }
          if (candidate == null) {
            final backlog = (tagged[s.id] ?? <MediaEntry>[])..sort(_byAdded);
            candidate = backlog.firstOrNull;
          }
        }
      }
      slots.add(
        MediaSlot._(
          s.id,
          s.name,
          s.position,
          s.candidates,
          List.unmodifiable(fill),
          candidate,
          from,
        ),
      );
    }
    return MediaState._(
      Map.unmodifiable(_builtEntries),
      List.unmodifiable(lists),
      List.unmodifiable(slots),
      Map<String, List<MediaList>>.unmodifiable({
        for (final e in listsOf.entries)
          e.key: List<MediaList>.unmodifiable(e.value),
      }),
      _known.length,
    );
  }
}

/// JSON output independent of the order writes arrived in.
Object? _sortedKeys(Object? value) => value is Map
    ? {
        for (final k in (value.keys.cast<String>().toList()..sort()))
          k: _sortedKeys(value[k]),
      }
    : value;

int _byTitle(MediaEntry a, MediaEntry b) {
  final c = a.title.toLowerCase().compareTo(b.title.toLowerCase());
  return c != 0 ? c : a.id.compareTo(b.id);
}

/// Oldest `added` first; undated last.
int _byAdded(MediaEntry a, MediaEntry b) {
  if ((a.added == null) != (b.added == null)) return a.added == null ? 1 : -1;
  final c = (a.added ?? '').compareTo(b.added ?? '');
  return c != 0 ? c : _byTitle(a, b);
}

/// Oldest first by start (else finish); unknown dates first, open last. A
/// year (or month) sorts before the days in it.
int _byPlaythroughDate(MediaPlaythrough a, MediaPlaythrough b) {
  if ((a.ended == 'open') != (b.ended == 'open')) {
    return a.ended == 'open' ? 1 : -1;
  }
  final sa = a.started ?? a.finished, sb = b.started ?? b.finished;
  final da = sa == null ? '' : _releaseKey(sa),
      db = sb == null ? '' : _releaseKey(sb);
  final c = da.compareTo(db);
  return c != 0 ? c : (a.id ?? '').compareTo(b.id ?? '');
}
