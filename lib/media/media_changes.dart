import 'package:uuid/uuid.dart';

import 'media_record.dart';
import 'member_titles.dart' show mediaSameAddonTitle;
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

MediaChange _change(String family, String subject, Map<String, dynamic> v) {
  try {
    validateMediaValue(family, subject, mediaNamespace, v);
  } on FormatException catch (e) {
    throw MediaInputFailure(
      e.message.replaceFirst('Invalid Media operation: ', ''),
    );
  }
  return MediaChange(family, subject, v);
}

MediaEntry requireEntry(MediaState state, String id) {
  final e = state.entries[id];
  if (e == null || e.deleted) throw const MediaInputFailure('No such entry.');
  return e;
}

// ------------------------------------------------------------------ entries

/// A new entry (app Add and `media add`). The first edit creates it.
MediaChange addEntryChange({
  required String id,
  required String title,
  String type = 'Game',
  String? partOf,
  String? added,
  String? addonOf,
}) => _change('entry.edit', id, {
  'values': {
    'type': type,
    'title': title.trim(),
    'partOf': partOf,
    'added': added,
    'addonOf': addonOf,
  },
});

/// Manual-layer and base edits; only fields that differ are written.
/// [useAuto] removes manual values ("Use automatic"; `ids.<key>` and
/// `watches.<key>` for one key). [addons] maps a catalogue add-on id to
/// included / skipped, or null for undecided.
MediaChange? editEntryChange(
  MediaState state,
  String id, {
  Map<String, Object?> values = const {},
  Map<String, Object?> manual = const {},
  List<String> useAuto = const [],
  Map<String, String?> addons = const {},
}) {
  final e = requireEntry(state, id);
  final current = <String, Object?>{
    'type': e.type,
    'title': e.title,
    'partOf': e.partOf,
    'added': e.added,
    'addonOf': e.addonOf,
    'deleted': e.deleted,
  };
  final v = <String, Object?>{
    for (final x in values.entries)
      if (!_same(current[x.key], x.value)) x.key: x.value,
  };
  final m = <String, Object?>{};
  for (final x in manual.entries) {
    if (mediaKeyedFields.contains(x.key) && x.value is Map) {
      final have = (e.manual[x.key] as Map?) ?? const {};
      final keyed = <String, Object?>{
        for (final i in (x.value as Map).entries)
          if (!(have.containsKey(i.key) && have[i.key] == i.value))
            // Hours nobody typed can't be taken back; written, they would stop
            // an older install for nothing.
            if (x.key != 'personMinutes' ||
                i.value != null ||
                have.containsKey(i.key))
              i.key as String: i.value,
      };
      if (keyed.isNotEmpty) m[x.key] = keyed;
    } else if (!e.manual.containsKey(x.key) ||
        !_same(e.manual[x.key], x.value)) {
      m[x.key] = x.value;
    }
  }
  final restore = <String>{
    for (final f in useAuto)
      if (f.contains('.')
          ? (e.manual[f.split('.').first] as Map?)?.containsKey(
                  f.substring(f.indexOf('.') + 1),
                ) ==
                true
          : e.manual.containsKey(f))
        f,
  }.toList()..sort();
  final a = <String, Object?>{
    for (final x in addons.entries)
      if (e.addonDecisions[x.key] != x.value) x.key: x.value,
  };
  final value = <String, dynamic>{
    if (v.isNotEmpty) 'values': v,
    if (m.isNotEmpty) 'manual': m,
    if (restore.isNotEmpty) 'useAuto': restore,
    if (a.isNotEmpty) 'addons': a,
  };
  if (value.isEmpty) return null;
  return _change('entry.edit', id, value);
}

/// Automatic-layer facts from [source]; written only on a real change and
/// never touching the manual layer. With [replace] the source's earlier
/// values not in [auto] are removed (a relink: "Wrong game?").
MediaChange? autoEntryChange(
  MediaState state,
  String id, {
  required String source,
  Map<String, Object?> auto = const {},
  bool replace = false,
}) {
  final e = requireEntry(state, id);
  Object? have(String field) => e.autoBySource[field]?[source]?.value;
  final a = <String, Object?>{};
  for (final x in auto.entries) {
    final old = have(x.key);
    if (mediaKeyedFields.contains(x.key) && x.value is Map && !replace) {
      final had = (old as Map?) ?? const {};
      final keyed = <String, Object?>{
        for (final i in (x.value as Map).entries)
          if (!(had.containsKey(i.key) && had[i.key] == i.value) &&
              !(i.value == null && !had.containsKey(i.key)))
            i.key as String: i.value,
      };
      if (keyed.isNotEmpty) a[x.key] = keyed;
    } else if (x.value == null ? old != null : !_same(old, x.value)) {
      a[x.key] = x.value;
    }
  }
  if (replace) {
    final kept = {
      for (final f in mediaAutoFields)
        if (have(f) != null) f: have(f),
    };
    final wanted = {
      for (final x in auto.entries)
        if (x.value != null) x.key: x.value,
    };
    if (_same(kept, wanted)) return null;
    return _change('entry.auto', id, {
      'source': source,
      'auto': wanted,
      'replace': true,
    });
  }
  if (a.isEmpty) return null;
  return _change('entry.auto', id, {'source': source, 'auto': a});
}

/// [person]'s own last-played [date] by hand: one day of theirs in `watches`,
/// so nobody else's Last played moves (design/media.md §3 "Whose play").
/// Null takes it back. A date set for everyone that would hide the new one
/// goes, and stays as the own date of the others of [household].
MediaChange? ownPlayedChange(
  MediaState state,
  String id,
  String person,
  String? date, {
  Iterable<String> household = const [],
}) {
  final e = requireEntry(state, id);
  final key = date == null ? null : mediaWatchKey(person, date);
  final shared = e.manual['lastPlayed'] as String?;
  final drop = shared != null && (date == null || shared.compareTo(date) > 0);
  final marks = {
    ?key: true,
    if (drop)
      for (final p in household)
        if (p != person) mediaWatchKey(p, shared): true,
  };
  return editEntryChange(
    state,
    id,
    manual: {if (marks.isNotEmpty) 'watches': marks},
    useAuto: [
      for (final k in e.ownPlayedKeys(person))
        if (k != key) 'watches.$k',
      if (drop) 'lastPlayed',
    ],
  );
}

/// [person]'s own hours by hand. Null goes back to the sources': it takes
/// back their own and hours set for everyone, which the others of [household]
/// keep as their own.
MediaChange? ownMinutesChange(
  MediaState state,
  String id,
  String person,
  int? minutes, {
  Iterable<String> household = const [],
}) {
  final e = requireEntry(state, id);
  final shared = e.manual['playMinutes'] as int?;
  final own = {
    person: ?minutes,
    if (minutes == null && shared != null)
      for (final p in household)
        if (p != person && e.ownMinutes(p) == null) p: shared,
  };
  return editEntryChange(
    state,
    id,
    manual: {if (own.isNotEmpty) 'personMinutes': own},
    useAuto: [
      if (minutes == null) ...['playMinutes', 'personMinutes.$person'],
    ],
  );
}

/// "Played today": a manual last-played date (the latest of all sources
/// shows, so an older manual date never hides a newer automatic one). Of a
/// game it is [person]'s own.
MediaChange? playedTodayChange(
  MediaState state,
  String id,
  String date, {
  String? person,
}) {
  final e = requireEntry(state, id);
  if (person != null && !mediaWatchType(e.type)) {
    // An earlier date changes nothing, as the latest one shows: their own, or
    // the one set for everyone, which the others would lose.
    for (final had in [
      e.ownPlayed(person),
      e.manual['lastPlayed'] as String?,
    ]) {
      if (had != null && had.compareTo(date) >= 0) return null;
    }
    return ownPlayedChange(state, id, person, date);
  }
  if (e.manual['lastPlayed'] == date) return null;
  return _change('entry.edit', id, {
    'manual': {'lastPlayed': date},
  });
}

// ------------------------------------------------------------- playthroughs

MediaChange playthroughChange(
  MediaState state,
  String entry,
  Map<String, Object?> fields,
) {
  final e = requireEntry(state, entry);
  final p = e.playthroughs.where((x) => x.id == fields['id']).firstOrNull;
  return _change('playthrough.edit', entry, {
    'playthrough': {
      if (p?.unwritten == true && fields['deleted'] != true)
        ..._unwrittenFields(p!),
      ...?_settledFields(p?.watchedOut == true ? p : null, fields),
      ...fields,
      ...?_plannedFields(state, e, p, fields),
    },
  });
}

/// Everything of finish [p] that nothing has stored yet
/// ([MediaPlaythrough.unwritten]), as marking its last episode in the app
/// records one.
Map<String, Object?> _unwrittenFields(MediaPlaythrough p) => {
  ..._ended(
    'inProgress',
    who: p.who,
    started: p.started,
    finished: p.finished,
    level: p.level,
    platform: p.platform,
    platformIgdb: p.platformIgdb,
  ),
  'id': p.id,
};

/// What an edit that plans, begins or changes viewing [p] of a show or season
/// has to store with [fields] about its day (design/media.md §3 "The day of
/// planning"): the day of a plan is kept in `started`, so whatever makes it
/// something else says when that started, and any change to one that began by
/// what was watched since stores that it did. Null: nothing.
Map<String, Object?>? _plannedFields(
  MediaState state,
  MediaEntry e,
  MediaPlaythrough? p,
  Map<String, Object?> fields,
) {
  if (!_isShow(e) || fields['deleted'] == true) return null;
  final to = fields['state'], said = fields.containsKey('started');
  if (to == 'planned') {
    if (fields['started'] != null) return null;
    if (p?.state == 'planned') {
      // Said again: the day stays.
      return said || p!.plannedOn == null ? null : {'started': p.plannedOn};
    }
    if (p == null) {
      final people = {
        ...?(fields['who'] as List?)?.cast<String>(),
        ...?(fields['watchers'] as List?)?.cast<String>(),
      };
      return {
        'started': people.isEmpty
            ? state.today
            : state.plannedDay(e, people, people.first),
      };
    }
    // Said to be planned after all: what they watched today was before that.
    return {
      'started': mediaReplayDay(state.today, [
        for (final x in p.everyone) e.lastWatch(x),
      ]),
    };
  }
  if (p == null) return null;
  if (p.begun) {
    return {
      if (to == null) 'state': 'inProgress',
      if (!said) 'started': p.started,
    };
  }
  return p.plannedOn != null && to != null && !said ? {'started': null} : null;
}

/// What an edit of a viewing that only its last episode finished
/// ([MediaPlaythrough.watchedOut]) has to store with [fields]: once a person
/// changes how or when it ended, it is a finish of its own and new episodes
/// don't reopen it. A rating says nothing of that (request 2026-12-23): the
/// viewing keeps it and still goes on with new episodes. Null when [fields]
/// says nothing of the end.
Map<String, Object?>? _settledFields(
  MediaPlaythrough? p,
  Map<String, Object?> fields,
) {
  if (p == null || fields['deleted'] == true) return null;
  final to = fields['state'];
  if (to == 'dropped') return {'finished': p.finished};
  if (to != null && to != 'finished') return null;
  if (to == null && !fields.containsKey('finished')) return null;
  return {'state': 'finished', 'finished': p.finished, 'level': p.level};
}

/// [changes] of one action, with the other viewings that only their last
/// episode finished, of the people whose viewings of an entry it edits,
/// stored as finished first ([MediaStore.apply] passes every action through
/// here). Else new episodes would reopen such a viewing beside a rewatch or a
/// later finish, where it would pass for the same viewing started on two
/// devices ([_twinsOf]) and be deleted. That takes a person in both, so
/// anyone else's viewing stays worked out and new episodes bring it back.
List<MediaChange> settleWatchedOut(
  MediaState state,
  List<MediaChange> changes,
) {
  final edited = <String, Set<Object?>>{}, people = <String, Set<Object?>>{};
  for (final c in changes) {
    if (c.family != 'playthrough.edit') continue;
    final fields = c.value['playthrough'] as Map;
    // A rating, a goal or a platform starts and ends nothing.
    if (!const {
      'state',
      'started',
      'finished',
      'who',
      'watchers',
      'with',
      'deleted',
    }.any(fields.containsKey)) {
      continue;
    }
    (edited[c.subject] ??= {}).add(fields['id']);
    final before = state.entries[c.subject]?.playthroughs
        .where((p) => p.id == fields['id'])
        .firstOrNull;
    (people[c.subject] ??= {}).addAll([
      ...?before?.who,
      ...?before?.watchers,
      ...?fields['who'] as List?,
      ...?fields['watchers'] as List?,
    ]);
  }
  final settled = [
    for (final c in changes) ..._keptDays(state, c, edited[c.subject]),
    for (final MapEntry(key: entry, value: ids) in edited.entries)
      for (final p in state.entries[entry]?.playthroughs ?? const [])
        if (p.watchedOut &&
            !ids.contains(p.id) &&
            [...p.who, ...p.watchers].any(people[entry]!.contains))
          playthroughChange(state, entry, {'id': p.id, 'state': 'finished'}),
  ];
  return settled.isEmpty ? changes : [...settled, ...changes];
}

/// The day each viewing was finished by its last episode, stored with it when
/// [c] makes its show or season longer, so that it goes on: nothing else would
/// say later that it was finished then ([MediaPlaythrough.cameBack]). [edited]
/// are viewings the same action writes anyway.
Iterable<MediaChange> _keptDays(
  MediaState state,
  MediaChange c,
  Set<Object?>? edited,
) sync* {
  final e = state.entries[c.subject];
  if (e == null || !e.playthroughs.any((p) => p.watchedOut)) return;
  final Object? total;
  final byHand = e.manual.containsKey('episodes');
  final auto = c.value['auto'], manual = c.value['manual'];
  if (c.family == 'entry.auto' && !byHand) {
    if (auto is! Map || !auto.containsKey('episodes')) return;
    total = auto['episodes'];
  } else if (c.family == 'entry.edit' &&
      manual is Map &&
      manual.containsKey('episodes')) {
    total = manual['episodes'];
  } else if (c.family == 'entry.edit' &&
      byHand &&
      (c.value['useAuto'] as List?)?.contains('episodes') == true) {
    total = e.auto('episodes')?.value;
  } else {
    return;
  }
  if (total is int && total <= (e.watchTotal ?? 0)) return;
  for (final p in e.playthroughs) {
    if (!p.watchedOut || edited?.contains(p.id) == true) continue;
    if (e.storedViewing(p.id).finished == p.finished) {
      continue;
    }
    yield playthroughChange(state, e.id, {
      'id': p.id,
      'state': 'inProgress',
      'finished': p.finished,
    });
  }
}

String _defaultLevel(MediaEntry e, String? goal) => switch (goal ?? e.target) {
  '100%' => '100%',
  'Credits' => 'Credits',
  _ => switch (e.type) {
    'Show' || 'Season' || 'Episode' || 'Movie' => 'Watched',
    'Book' => 'Read',
    _ => 'Credits',
  },
};

/// Start (or resume as Ongoing) [person]'s run of [entry] with the company
/// [who] (default: just [person]), [watchers] and [withText]. A person can
/// have one active run per company at once (design/media.md §3 "Runs at the
/// same time"): an active run with the same company is reused (no duplicate),
/// a run with other company is left alone. With no company given, the
/// person's planned playthrough starts (whatever its company) unless a run
/// with that company is already going; otherwise a solo run starts or is
/// reused. With a company given, the planned one starts only when its company
/// matches; it keeps the slots it was planned for and fills [slots] too. With no
/// [platform] given or planned, the only one the game came
/// out on is recorded ([MediaState.onlyPlatform]).
List<MediaChange> startChanges(
  MediaState state,
  String entry, {
  required String person,
  List<String>? who,
  List<String> watchers = const [],
  String? withText,
  String? goal,
  String? started,
  String? platform,
  String? platformIgdb,
  List<String> slots = const [],
  bool ongoing = false,
  String? playthroughId,
}) {
  final e = requireEntry(state, entry);
  final target = ongoing ? 'ongoing' : 'inProgress';
  final given = who != null || watchers.isNotEmpty || withText != null;
  final key = mediaCompanyKey(
    person: person,
    who: sortedPeople(who ?? [person]),
    watchers: sortedPeople(watchers),
    withText: withText,
  );
  if (key == null) {
    throw const MediaInputFailure(
      'The person must play or watch the playthrough.',
    );
  }
  final planned = e.plannedOf(person);
  final plannedKey = planned?.companyKey(person);
  final useKey =
      planned != null &&
          (!given || plannedKey == key) &&
          e.activeWith(person, plannedKey!) == null
      ? plannedKey
      : key;
  final active = e.activeWith(person, useKey);
  if (active != null) {
    if (active.recorded) {
      // One nobody started yet: now somebody does.
      return [
        playthroughChange(state, entry, {
          'id': active.id,
          'state': target,
          'started': ?started,
          // Its earlier finish stays with it ([MediaPlaythrough.cameBack]).
          if (active.finished != null || started == null) 'level': 'unknown',
        }),
      ];
    }
    if (active.state == target) return const [];
    return [
      playthroughChange(state, entry, {'id': active.id, 'state': target}),
    ];
  }
  final starts = planned != null && useKey == plannedKey ? planned : null;
  if (platform == null && starts?.platform == null) {
    final only = state.onlyPlatform(e);
    platform = only?.name;
    platformIgdb = only?.igdb;
  }
  final igdb = platform == null ? null : platformIgdb;
  if (starts != null) {
    return [
      playthroughChange(state, entry, {
        'id': starts.id,
        'state': target,
        'started': ?started,
        'goal': ?goal,
        'platform': ?platform,
        'platformIgdb': ?igdb,
        if (slots.isNotEmpty)
          'slots': {...starts.slots, ...slots}.toList()..sort(),
      }),
    ];
  }
  return [
    playthroughChange(state, entry, {
      'id': playthroughId ?? newMediaId(),
      'state': target,
      'who': sortedPeople(who ?? [person]),
      'watchers': sortedPeople(watchers),
      'with': (withText ?? '').trim().isEmpty ? null : withText!.trim(),
      'goal': goal,
      'started': started,
      'finished': null,
      'level': 'unknown',
      'verdict': null,
      'minutes': null,
      'platform': platform,
      'platformIgdb': ?igdb,
      'slots': [...slots.toSet()]..sort(),
    }),
  ];
}

/// [person]'s one active run of [e]; with several going at once (a solo and
/// a together run) the caller must name one.
MediaPlaythrough? _onlyActive(MediaEntry e, String person) {
  final all = e.activesOf(person);
  if (all.length > 1) {
    throw MediaInputFailure(
      '${e.title} has ${all.length} runs in progress '
      '(${[for (final p in all) '${p.id.substring(0, p.id.length < 8 ? p.id.length : 8)} ${mediaCompany(p, person)!.name}'].join(', ')}); '
      'name one with --playthrough.',
    );
  }
  return all.firstOrNull;
}

/// Active playthroughs that stand for the same run as [p] for [person] (two
/// devices started it offline; [MediaEntry.activesOf] shows one of them):
/// ending the run deletes them, so the hidden twin doesn't come back as a
/// second run in progress (review 12-14).
List<MediaChange> _twinsOf(
  MediaState state,
  MediaEntry e,
  MediaPlaythrough p,
  String person,
) {
  final key = p.companyKey(person);
  if (key == null || !p.active) return const [];
  return [
    for (final x in e.playthroughs)
      if (x.id != p.id && x.active && x.companyKey(person) == key)
        // One that had finished before new episodes came was no twin then.
        playthroughChange(
          state,
          e.id,
          _isShow(e) && x.cameBack && !p.cameBack
              ? _storedFinish(x)
              : {'id': x.id, 'deleted': true},
        ),
  ];
}

/// Whose viewing [watching] ([MediaState.watchingOf]) ends with a tap: of a
/// Together row's people those who are watching it that way. Someone on their
/// own way through the show, or who hasn't begun again, keeps theirs.
List<String> _watchingAs(
  MediaState state,
  MediaEntry e,
  MediaPlaythrough watching,
) => [
  for (final p in watching.who)
    if (state.watchingOf(e, p)?.id == watching.id) p,
];

/// What [person] is watching without having started it, when that is what a tap
/// on [playthroughId] (null: whatever is going) ends: also when the tap was on
/// the earlier viewing that new episodes brought back, while a list has them
/// watch the show again.
MediaPlaythrough? _endingUnstarted(
  MediaState state,
  MediaEntry e,
  String person,
  String? playthroughId,
) {
  final watching = state.watchingOf(e, person);
  return watching != null &&
          (playthroughId == null ||
              playthroughId == watching.id ||
              e
                  .activesOf(person)
                  .any((p) => p.recorded && p.id == playthroughId))
      ? watching
      : null;
}

/// The fields of a viewing that ended, a record of its own.
Map<String, Object?> _ended(
  String state, {
  required Iterable<String> who,
  required String? finished,
  required String? level,
  MediaPlaythrough? like,
  String? started,
  String? verdict,
  int? minutes,
  String? platform,
  String? platformIgdb,
}) => {
  'id': newMediaId(),
  'state': state,
  'who': sortedPeople(who),
  'watchers': sortedPeople([
    for (final p in like?.watchers ?? const <String>[])
      if (!who.contains(p)) p,
  ]),
  'with': like?.withText,
  'goal': like?.goal,
  'started': started,
  'finished': finished,
  'level': level,
  'verdict': verdict,
  'minutes': minutes,
  'platform': platform ?? like?.platform,
  'platformIgdb': ?(platform != null ? platformIgdb : like?.platformIgdb),
  'slots': <String>[],
};

/// The earlier finishes of [people] in viewings of [e] that new episodes
/// brought back ([MediaPlaythrough.cameBack]), stored as finished: a tap ends
/// what they watch now, and that is a viewing of its own. Someone else in such
/// a viewing goes on with it.
bool _isShow(MediaEntry e) => e.type == 'Show' || e.type == 'Season';

List<MediaChange> _keptFinishes(
  MediaState state,
  MediaEntry e,
  Iterable<String> people,
) {
  if (!_isShow(e)) return const [];
  final out = <MediaChange>[], had = <String>{};
  for (final p in e.playthroughs) {
    if (!p.cameBack) continue;
    final mine = p.everyone.where(people.contains).toSet();
    if (mine.isEmpty) continue;
    // One finish that two devices recorded is one.
    final plain = p.verdict == null && p.minutes == null && p.notes.isEmpty;
    if (!had.add('${sortedPeople(p.everyone)}${p.withText}') && plain) {
      out.add(playthroughChange(state, e.id, {'id': p.id, 'deleted': true}));
      continue;
    }
    final others = p.everyone.difference(mine);
    if (others.isEmpty) {
      out.add(playthroughChange(state, e.id, _storedFinish(p)));
      continue;
    }
    out
      ..add(playthroughChange(state, e.id, _without(p, mine)))
      ..add(playthroughChange(state, e.id, _finishOf(p, mine)));
  }
  return out;
}

bool _startedAfter(MediaPlaythrough p) =>
    p.started != null &&
    p.finished != null &&
    compareMediaDates(p.started!, p.finished!) > 0;

/// Viewing [p] stored as finished on the day it had finished before new episodes
/// came. Started again after that: the start is no part of it.
Map<String, Object?> _storedFinish(MediaPlaythrough p) => {
  'id': p.id,
  'state': 'finished',
  'finished': p.finished,
  'level': p.level == 'unknown' ? 'Watched' : p.level,
  if (_startedAfter(p)) 'started': null,
};

/// Viewing [p] without [people], who had others with them in it.
Map<String, Object?> _without(MediaPlaythrough p, Set<String> people) {
  final who = p.who.where((x) => !people.contains(x));
  final watchers = p.watchers.where((x) => !people.contains(x));
  return {
    'id': p.id,
    'who': sortedPeople(who.isEmpty ? watchers : who),
    'watchers': who.isEmpty ? <String>[] : sortedPeople(watchers),
  };
}

/// The finish on [MediaPlaythrough.finished] that [p] had, for [people] of it,
/// as a viewing of its own.
Map<String, Object?> _finishOf(MediaPlaythrough p, Set<String> people) =>
    _ended(
      'finished',
      who: people,
      like: p,
      started: _startedAfter(p) ? null : p.started,
      finished: p.finished,
      level: p.level == 'unknown' ? 'Watched' : p.level,
      verdict: p.verdict,
      minutes: p.minutes,
    );

/// Finish [person]'s active playthrough (or [playthroughId]); with none
/// active a dated finished playthrough is recorded ("beat it in 2015"). A
/// finish it had before new episodes came stays one ([_keptFinishes]).
List<MediaChange> finishChanges(
  MediaState state,
  String entry, {
  required String person,
  String? date,
  String? level,
  String? verdict,
  int? minutes,
  String? platform,
  String? platformIgdb,
  String? playthroughId,
}) {
  final e = requireEntry(state, entry);
  final watching = _endingUnstarted(state, e, person, playthroughId);
  final p = watching != null
      ? null
      : playthroughId == null
      ? _onlyActive(e, person)
      : e.playthroughs.where((x) => x.id == playthroughId).firstOrNull;
  // What the run showed while it went stays with it when it ends.
  if (platform == null && p != null && p.active && p.platform == null) {
    final only = state.onlyPlatform(e);
    platform = only?.name;
    platformIgdb = only?.igdb;
  }
  final igdb = platform == null ? null : platformIgdb;
  if (p == null) {
    // A show watched partway with no run (MediaState.watchingOf) is never
    // stored: finishing it writes a new playthrough.
    final who = watching == null ? [person] : _watchingAs(state, e, watching);
    return [
      if (watching != null) ..._keptFinishes(state, e, who),
      playthroughChange(state, entry, {
        ..._ended(
          'finished',
          who: who,
          finished: date,
          level: level ?? _defaultLevel(e, null),
          verdict: verdict,
          minutes: minutes,
          platform: platform,
          platformIgdb: igdb,
        ),
        if (watching == null) 'id': ?playthroughId,
      }),
    ];
  }
  if (_isShow(e) && p.cameBack && date != p.finished) {
    return [
      ..._keptFinishes(state, e, p.everyone),
      playthroughChange(
        state,
        entry,
        _ended(
          'finished',
          who: p.who,
          like: p,
          started: _startedAfter(p) ? p.started : null,
          finished: date,
          level: level ?? _defaultLevel(e, p.goal),
          verdict: verdict,
          minutes: minutes,
          platform: platform,
          platformIgdb: igdb,
        ),
      ),
    ];
  }
  return [
    playthroughChange(state, entry, {
      'id': p.id,
      'state': 'finished',
      'finished': date,
      'level': level ?? _defaultLevel(e, p.goal),
      'verdict': ?verdict,
      'minutes': ?minutes,
      'platform': ?platform,
      'platformIgdb': ?igdb,
    }),
    ..._twinsOf(state, e, p, person),
  ];
}

/// Drop [person]'s active playthrough. Its backlog row reappears where it
/// was (it was only hidden); a game with no row goes to the top of the
/// queue that fits the playthrough's company. A finish the viewing had before
/// new episodes came stays one ([_keptFinishes]), and what is dropped is a
/// viewing of its own. A season watched as part of its show
/// ([MediaState.watchedAsPartOf]) drops the show.
List<MediaChange> dropChanges(
  MediaState state,
  String entry, {
  required String person,
  String? date,
  String? playthroughId,
  Iterable<String> household = const [],
}) {
  final e = requireEntry(state, entry);
  if (state.watchedAsPartOf(e, person) case final show?
      when playthroughId == null ||
          _endingUnstarted(state, e, person, playthroughId) != null ||
          e.activesOf(person).any((p) => p.id == playthroughId)) {
    return _dropShowOf(state, e, show, person, date, household);
  }
  // Stop watching a show watched partway with no run: a dropped playthrough
  // of theirs (it was never stored), so it leaves In progress and its row
  // comes back.
  final watching = _endingUnstarted(state, e, person, playthroughId);
  if (watching != null) {
    final who = _watchingAs(state, e, watching);
    return [
      ..._keptFinishes(state, e, who),
      playthroughChange(
        state,
        entry,
        _ended(
          'dropped',
          who: who,
          finished: _dropDay(e, who, date),
          level: 'unknown',
        ),
      ),
      ..._rowAfterDrop(
        state,
        e,
        person,
        who.length > 1 ? 'Together' : 'Solo',
        ending: who,
        household: household,
      ),
    ];
  }
  final p = playthroughId == null
      ? _onlyActive(e, person)
      : e.playthroughs.where((x) => x.id == playthroughId).firstOrNull;
  if (p == null) throw const MediaInputFailure('Nothing to drop.');
  return [
    ..._dropped(
      state,
      e,
      p,
      person: person,
      date: _dropDay(e, p.everyone, date),
    ),
    if (p.who.contains(person))
      ..._rowAfterDrop(
        state,
        e,
        person,
        mediaCompany(p, person) == MediaCompany.together ? 'Together' : 'Solo',
        ending: p.cameBack ? p.everyone : const [],
        household: household,
        alone: _ownViewing(e, p),
      ),
  ];
}

/// The day a Drop on [date] is stored with: never before the last episode
/// [people] watched of show or season [e], which a source in another time zone
/// may have on the next day. Watched after the drop, that would bring it back.
String? _dropDay(MediaEntry e, Iterable<String> people, String? date) {
  if (date == null || !_isShow(e)) return date;
  var day = date;
  for (final p in people) {
    if (e.watchedOnAfter(p, day)) day = e.lastWatch(p)!;
  }
  return day;
}

/// Whether [p] is a viewing of show or season [e] that one person started for
/// themselves: dropped, it says nothing of a row they share.
bool _ownViewing(MediaEntry e, MediaPlaythrough p) =>
    _isShow(e) && !p.cameBack && p.started != null && p.everyone.length == 1;

/// [person] drops [show] on the page of its [season]: as on the show's own
/// page, for everyone in the viewing.
List<MediaChange> _dropShowOf(
  MediaState state,
  MediaEntry season,
  MediaEntry show,
  String person,
  String? date,
  Iterable<String> household,
) {
  // Their own before one they share.
  final going = show.activesOf(person);
  final p = state.watchingOf(show, person) != null
      ? null
      : going.where((p) => p.everyone.length == 1).firstOrNull ?? going.first;
  return [
    // The season's own finish, brought back by new episodes, stays one.
    ..._keptFinishes(state, season, [person]),
    // In the backlog already, by a row of the season's.
    if (state.stoppedWatching(show, person) &&
        state.queue(person, 'Solo')?.positionOf(season.id) != null)
      queueRemoveChange(state, person, 'Solo', season.id),
    ...dropChanges(
      state,
      show.id,
      person: person,
      date: date,
      playthroughId: p?.id,
      household: household,
    ),
  ];
}

/// Who in viewing [p] of show or season [e], other than [person], has seen it to
/// its end, with the day.
Map<String, String?> _seenToEnd(
  MediaEntry e,
  MediaPlaythrough p,
  String? person,
) => {
  if (_isShow(e))
    for (final x in p.everyone)
      if (x != person)
        if (e.endsByItself(
              who: [x],
              started: p.started,
              id: p.id,
              recorded: p.recorded,
            )
            case final ends?)
          x: ends.day,
};

/// The finishes of those who saw viewing [p] to its end ([_seenToEnd]), each a
/// record of their own.
List<MediaChange> _finishesOf(
  MediaState state,
  MediaEntry e,
  MediaPlaythrough p,
  Map<String, String?> done,
) => [
  for (final MapEntry(key: x, value: day) in done.entries)
    if (!p.cameBack || !_notAfter(day, p.finished))
      playthroughChange(state, e.id, {
        ..._ended(
          'inProgress',
          who: [x],
          // Going on from the finish it had, not a rewatch.
          started: p.cameBack ? null : p.started,
          finished: day,
          level: 'Watched',
        ),
      }),
];

/// Viewing [p] of [e] dropped on [date], with [fields] changed too.
List<MediaChange> _dropped(
  MediaState state,
  MediaEntry e,
  MediaPlaythrough p, {
  required String? person,
  required String? date,
  Map<String, Object?> fields = const {},
}) {
  // Someone else in it than [person] who has seen all of it finished it: only
  // the others drop it. (Null: said of the viewing, not by one of them.)
  final done = _seenToEnd(e, p, person);
  // Said of a viewing everyone has seen to its end: it is theirs all the same.
  if (done.length == p.everyone.length) done.clear();
  final theirs = _finishesOf(state, e, p, done);
  final dropping = _without(p, done.keys.toSet())..remove('id');
  if (_isShow(e) && p.cameBack) {
    return [
      ..._keptFinishes(state, e, p.everyone),
      ...theirs,
      playthroughChange(state, e.id, {
        ..._ended(
          'dropped',
          who: p.who,
          like: p,
          // Without who finished it, a start would make it a rewatch of the
          // others' own, which their shared row doesn't wait for.
          started: done.isEmpty && _startedAfter(p) ? p.started : null,
          finished: date,
          level: 'unknown',
        ),
        if (done.isNotEmpty) ...dropping,
        ...fields,
      }),
    ];
  }
  final only = p.active && p.platform == null ? state.onlyPlatform(e) : null;
  return [
    playthroughChange(state, e.id, {
      'id': p.id,
      'state': 'dropped',
      'finished': date,
      'platform': ?only?.name,
      'platformIgdb': ?only?.igdb,
      if (done.isNotEmpty) ...dropping,
      ...fields,
    }),
    ...theirs,
    ..._twinsOf(state, e, p, person ?? p.everyone.first),
  ];
}

/// Where [e] waits once [person] dropped it: the row it has, or a list with it
/// left to watch, else a new row in [queue]. [ending]: whose earlier finishes
/// the same action stores. One they had stopped watching is in the backlog
/// already: Drop takes its Solo row out (request 2026-12-23). What was shared
/// gets no Solo row, for anyone (request 2026-12-26: "Let's not do that"): that
/// is [moveToSoloChanges]. [alone]: what is dropped was a viewing of their own,
/// which a Together row that is done doesn't wait for ([MediaState.rowDone]).
List<MediaChange> _rowAfterDrop(
  MediaState state,
  MediaEntry e,
  String person,
  String queue, {
  Iterable<String> ending = const [],
  Iterable<String> household = const [],
  bool alone = false,
}) {
  bool row(String q) => state.queue(person, q)?.positionOf(e.id) != null;
  bool waits(String q) =>
      row(q) &&
      !(alone &&
          q == 'Together' &&
          state
              .queue(person, q)!
              .rows
              .where((r) => r.target == e.id)
              .every(
                (r) => state.doneBy(
                  e,
                  state.queue(person, q)!.people,
                  since: r.since,
                ),
              ));
  // What [_keptFinishes] stores for them.
  final kept = [
    for (final p in e.playthroughs)
      if (p.cameBack)
        for (final x in ending)
          if (p.involves(x)) (x, p.finished),
  ];
  final stopped = state.stoppedWatching(e, person);
  // A row that counts from a day no longer waits once such a finish is of that
  // day or later: what was dropped does, so the row goes on without the day.
  final undated = [
    for (final q in mediaQueues)
      if (!(alone && q == 'Together'))
        if (state.queue(person, q) case final queue?)
          for (final r in queue.rows)
            if (r.target == e.id && r.since != null)
              if (!(stopped && q == 'Solo') &&
                  queue.people.every(
                    (p) =>
                        state.doneSince(e, p, r.since!, company: q == 'Solo') ||
                        kept.any(
                          (k) =>
                              k.$1 == p &&
                              k.$2?.length == 10 &&
                              k.$2!.compareTo(r.since!) >= 0,
                        ),
                  ))
                queueChange(queue.people, q, [
                  {'target': e.id, 'kind': 'entry', 'since': null},
                ]),
  ];
  if (stopped) {
    return [
      if (row('Solo')) queueRemoveChange(state, person, 'Solo', e.id),
      ...undated,
    ];
  }
  if (undated.isNotEmpty) return undated;
  if (mediaQueues.any(
    (q) => waits(q) || _isShow(e) && state.waitsIn(e, person, q, kept: kept),
  )) {
    return const [];
  }
  return [
    queueAddChange(
      state,
      person,
      queue,
      e.id,
      kind: 'entry',
      household: household,
    ),
  ];
}

/// [fields] of viewing `id` as a person edits them. One that had finished
/// before new episodes came and is now said to be dropped keeps that finish
/// ([_keptFinishes]).
List<MediaChange> editPlaythroughChanges(
  MediaState state,
  String entry,
  Map<String, Object?> fields,
) {
  final e = requireEntry(state, entry);
  final p = e.playthroughs.where((p) => p.id == fields['id']).firstOrNull;
  final to = fields['state'];
  // Dropped today, as Drop says it.
  if (p != null && to == 'dropped' && fields['finished'] == state.today) {
    fields = {...fields, 'finished': _dropDay(e, p.everyone, state.today)};
  }
  // It waits where Drop would have it wait.
  final waits = <MediaChange>[];
  if (p != null &&
      _isShow(e) &&
      p.active &&
      to == 'dropped' &&
      p.who.isNotEmpty) {
    // From whoever has a row of it already, or that one would have it twice.
    final first = p.who.firstWhere(
      (x) => state.queue(x, 'Solo')?.positionOf(e.id) != null,
      orElse: () => p.who.first,
    );
    waits.addAll(
      _rowAfterDrop(
        state,
        e,
        first,
        mediaCompany(p, first) == MediaCompany.together ? 'Together' : 'Solo',
        ending: p.cameBack ? p.everyone : const [],
        household: p.everyone,
        alone: _ownViewing(e, p),
      ),
    );
  }
  if (p == null || !_isShow(e) || !p.cameBack || to != 'dropped') {
    return [
      playthroughChange(state, entry, {
        ...fields,
        // Said to be going after all: no finish is left in it.
        if (p != null &&
            _isShow(e) &&
            p.state == 'finished' &&
            (to == 'inProgress' || to == 'ongoing') &&
            !fields.containsKey('level'))
          'level': 'unknown',
        if (p != null &&
            _isShow(e) &&
            (p.state == 'finished' || p.state == 'dropped') &&
            (to == 'inProgress' || to == 'ongoing') &&
            !fields.containsKey('finished'))
          'finished': null,
      }),
      ...waits,
    ];
  }
  return [
    ..._dropped(
      state,
      e,
      p,
      person: null,
      date: state.today,
      fields: {...fields}..remove('id'),
    ),
    ...waits,
  ];
}

/// A film or episode watched on [date] by [who] (rc.8: "Watched" replaces
/// Start for films and shows): [person]'s planned viewing is finished, by all of
/// [who], else a finished one is recorded (level Watched). A plan with someone
/// who isn't in [who] stays: they haven't seen it together yet.
List<MediaChange> watchedChanges(
  MediaState state,
  String entry, {
  required String person,
  List<String>? who,
  String? date,
}) {
  final e = requireEntry(state, entry);
  final planned = e.plannedOf(person);
  if (planned != null &&
      (who == null || planned.everyone.every(who.contains))) {
    final all = who == null ? null : sortedPeople(who);
    return [
      if (all != null && planned.everyone.length < all.toSet().length)
        playthroughChange(state, entry, {
          'id': planned.id,
          'who': all,
          'watchers': <String>[],
        }),
      ...finishChanges(
        state,
        entry,
        person: person,
        date: date,
        level: 'Watched',
        playthroughId: planned.id,
      ),
    ];
  }
  return [
    playthroughChange(state, entry, {
      'id': newMediaId(),
      'state': 'finished',
      'who': sortedPeople(who ?? [person]),
      'watchers': <String>[],
      'with': null,
      'goal': null,
      'started': null,
      'finished': date,
      'level': 'Watched',
      'verdict': null,
      'minutes': null,
      'platform': null,
      'slots': <String>[],
    }),
  ];
}

/// [episodes] (`s1e3`; null: the title itself, a film or an episode) watched
/// by each of [who] on [day] (null: the day isn't known). Recorded beside
/// what sources report; one a person already has on that day, or at all when
/// the day isn't known, is left as it is, as is one that [only] says no to for
/// them. When that is the last of a show or season, [person]'s viewing of it is
/// finished too (one is recorded when they have none, [_endedChanges]), and a
/// viewing they planned starts ([MediaState.plannedViewingOf]) when it is marked
/// for everyone in it, on a day since they last finished it.
List<MediaChange> watchChanges(
  MediaState state,
  String entry, {
  required String person,
  required Iterable<String?> episodes,
  List<String>? who,
  String? day,
  bool Function(String person, String? episode)? only,
}) {
  final e = requireEntry(state, entry);
  final people = sortedPeople(who ?? [person]);
  final rewatch = state.rewatchOf(e, person);
  bool marked(String p, String? x) => only?.call(p, x) ?? true;
  final marks = <String, Object?>{
    for (final p in people)
      for (final x in episodes)
        if (marked(p, x) &&
            !e.watches.any(
              (w) =>
                  w.person == p &&
                  w.episode == x &&
                  (day == null || w.day == day),
            ))
          mediaWatchKey(p, day, x): true,
  };
  final out = <MediaChange>[
    if (marks.isNotEmpty) ...[
      // "Not watched" said on another entry of the show would still hold.
      for (final o in state.showEntriesOf(e))
        if (o.id != e.id)
          ?editEntryChange(
            state,
            o.id,
            manual: {
              'watches': {
                for (final p in people)
                  for (final x in episodes)
                    if (mediaWatchKey(
                          p,
                          day,
                          o.type == 'Episode' ? null : x ?? e.place?.episode,
                        )
                        case final k
                        when (o.type != 'Episode' ||
                                o.place?.episode == (x ?? e.place?.episode)) &&
                            (o.manual['watches'] as Map?)?[k] == false)
                      k: null,
              },
            },
          ),
      ?editEntryChange(state, entry, manual: {'watches': marks}),
    ],
  ];
  if (e.type != 'Show' && e.type != 'Season') return out;
  if (state.plannedViewingOf(e, person) case (entry: final x, :final plan)
      when day != null &&
          plan.everyone.every(people.contains) &&
          // Planned alone, it waits while they watch it with others.
          !(plan.everyone.length == 1 &&
              people.length > 1 &&
              state.goesOnWithout(e, person, plan)) &&
          !_beforeLast(state, x, plan.everyone, day)) {
    out.add(
      playthroughChange(state, x.id, {
        'id': plan.id,
        'state': 'inProgress',
        'started': state.plannedSince(x, plan, person, day),
      }),
    );
  }
  // One that began by what a source recorded since they planned it is stored
  // with the first mark in it, from its first evening.
  for (final x in [
    e,
    if (e.type == 'Season')
      for (final x in state.showEntriesOf(e))
        if (x.type == 'Show') x,
  ]) {
    final run = x.activesOf(person).where((p) => !p.derived).firstOrNull;
    if (run == null) continue;
    if (day != null && run.begun && run.everyone.every(people.contains)) {
      out.add(
        playthroughChange(state, x.id, {
          'id': run.id,
          'state': 'inProgress',
          'started':
              x.plannedBeginning(
                run,
                seen: [
                  ...x.watches,
                  for (final p in people)
                    for (final id in episodes)
                      if (marked(p, id)) (person: p, day: day, episode: id),
                ],
              ) ??
              run.started,
        }),
      );
    }
    break;
  }
  final total = e.watchTotal;
  // Out of the Together backlog it begins as one they planned does.
  final row = _rowBegins(state, e, person: person, who: people, day: day);
  // Its show's begins also with the last one of a season.
  if (row != null && row.subject != entry) out.add(row);
  final begins = row?.subject == entry ? row : null;
  if (total == null) return [...out, ?begins];
  final seen = [
    for (final p in people)
      for (final x in episodes)
        if (marked(p, x)) (person: p, day: day, episode: x),
  ];
  // Who has now watched all of it, this time: in a viewing somebody started, as
  // that counts it.
  Set<String> watched(String p) {
    final run = state.viewingOf(e, p, itself: true)?.run;
    if (run?.started != null && day != null) return e.seenWith(run!, p, seen);
    return {
      ...(p == person || run != null
              ? state.runEpisodes(e, p, itself: true)
              : null) ??
          e.episodesWatched(p),
      for (final w in seen)
        if (w.person == p && w.episode != null && !w.episode!.startsWith('s0e'))
          w.episode!,
    };
  }

  final whole = {
    for (final p in people)
      if (watched(p).length >= total) p,
  };
  // Who had seen all of it before begins it again.
  if (whole.every(e.watchedAllBy) && begins != null || whole.isEmpty) {
    return [...out, ?begins];
  }
  // The viewing [person] has going or planned ends when everyone in it has
  // seen it all; else it goes on.
  final going =
      e.activesOf(person).where((p) => !p.derived).firstOrNull ??
      rewatch ??
      e.plannedOf(person);
  final ends =
      going != null &&
      whole.contains(person) &&
      !(going.state == 'planned' &&
          day != null &&
          _beforeLast(state, e, going.everyone, day)) &&
      going.everyone.every(
        (x) =>
            whole.contains(x) ||
            !people.contains(x) &&
                (state.runEpisodes(e, x, itself: true) ?? e.episodesWatched(x))
                        .length >=
                    total,
      );
  if (ends) {
    // A planned rewatch started above is finished by the same action.
    out
      ..removeWhere(
        (c) => switch (c.value['playthrough']) {
          {'id': final id} => id == going.id,
          _ => false,
        },
      )
      ..addAll(
        _endedChanges(state, e, going, person: person, date: day, marks: seen),
      )
      ..addAll(_twinsOf(state, e, going, person));
  }
  // The others, each on their own: a finish is recorded for someone who had
  // not watched all of it. Seen whole before, the episodes' days say it, as
  // for what a source records, and so does a finish said by hand, unless they
  // dropped it after that.
  final first = [
    for (final p in people)
      if (whole.contains(p) &&
          !e.watchedAllBy(p) &&
          !e.doneLast(p) &&
          e.activesOf(p).isEmpty &&
          !(ends && going.involves(p)))
        p,
  ];
  // Someone who had finished it before, with fewer episodes, and dropped it: of
  // episodes of an unknown day the last known one can be that finish's. Then
  // this one is of the day it was said, as Watched all of it is.
  final again = [
    for (final p in first)
      if (e.playthroughs.any(
        (x) =>
            x.state == 'finished' &&
            x.involves(p) &&
            _notAfter(
              e.endsByItself(who: [p], recorded: true, marks: seen)?.day,
              x.finished,
            ),
      ))
        p,
  ];
  final others = [
    for (final p in first)
      if (!again.contains(p)) p,
  ];
  return [
    ...out,
    if (others.isNotEmpty)
      ..._endedChanges(
        state,
        e,
        null,
        person: person,
        who: others,
        date: day,
        marks: seen,
      ),
    if (again.isNotEmpty && day == null)
      ..._endedChanges(
        state,
        e,
        null,
        person: person,
        who: again,
        date: state.today,
        marks: seen,
      ),
  ];
}

/// The viewing of its people that a mark for all of them on [day] begins when
/// show or season [e], or its show, waits in their own Together row
/// ([MediaState.sharedRow]). Null: none, or that day is no beginning.
MediaChange? _rowBegins(
  MediaState state,
  MediaEntry e, {
  required String person,
  required List<String> who,
  required String? day,
}) {
  if (day == null || day.compareTo(state.latelySince) < 0) return null;
  final row = state.sharedRow(e, person);
  final x = row?.entry;
  if (x == null ||
      !row!.people.every(who.contains) ||
      // A row that counts it again from a day has them watching by that.
      row.people.every((p) => state.passOf(x, p) != null) ||
      row.people.any(
        (p) => x.plannedOf(p) != null || x.activesOf(p).any((r) => !r.derived),
      ) ||
      _beforeLast(state, x, row.people, day) ||
      x.playthroughs.any(
        (r) =>
            r.state == 'dropped' &&
            r.finished != null &&
            r.everyone.any(row.people.contains) &&
            compareMediaDates(day, r.finished!) < 0,
      )) {
    return null;
  }
  return startChanges(
    state,
    x.id,
    person: person,
    who: row.people,
    started: day,
  ).single;
}

/// Whether on [day] somebody of [who] had yet to finish show or season [e], or
/// to see all of it, the last time: a watch of that day is an earlier one, not
/// of what they begin. When nobody knows the day of any of that, one longer ago
/// than what they are watching now is.
bool _beforeLast(
  MediaState state,
  MediaEntry e,
  Iterable<String> who,
  String day,
) {
  final finished = [
    for (final p in e.playthroughs)
      if (p.state == 'finished' && p.everyone.any(who.contains)) p.finished,
  ];
  final ends = [
    ...finished.nonNulls,
    for (final p in who) ?e.endsByItself(who: [p], recorded: true)?.day,
  ];
  return ends.isEmpty
      ? (finished.isNotEmpty || who.any(e.watchedAllBy)) &&
            day.compareTo(state.latelySince) < 0
      : ends.any((end) => compareMediaDates(day, end) < 0);
}

bool _notAfter(String? day, String? other) =>
    day == null || other != null && compareMediaDates(day, other) <= 0;

/// What finishes viewing [p] of show or season [e] (null: one of [who], not
/// recorded yet) now that [marks] make it complete. Watching all of it is not
/// a finish somebody decided (request 2026-12-23): the viewing is written as
/// going, its last episode finishes it ([MediaPlaythrough.watchedOut]), and
/// new episodes bring it back. Where the episodes can't tell (a rewatch
/// since an unknown day, episodes still to come that count in the total) the
/// finish on [date] is stored.
List<MediaChange> _endedChanges(
  MediaState state,
  MediaEntry e,
  MediaPlaythrough? p, {
  required String person,
  required String? date,
  List<String>? who,
  List<MediaWatch> marks = const [],
}) {
  final planned = p?.state == 'planned';
  // Whoever of them marks it.
  final again =
      p != null &&
      planned &&
      p.everyone.any((x) => state.rewatchOf(e, x)?.id == p.id);
  // From the evenings since they planned it.
  final since = again && date != null && p.plannedOn != null
      ? state.plannedSince(e, p, person, date)
      : date;
  final started = again ? since : p?.started;
  final ends = e.endsByItself(
    who: p?.who ?? who!,
    watchers: p?.watchers ?? const [],
    started: started,
    id: p?.id,
    recorded: p?.recorded ?? true,
    // One of an unknown day adds nothing to an episode seen already.
    marks: [
      for (final w in marks)
        if (w.day != null || !e.hasWatched(w.person, w.episode ?? '')) w,
    ],
  );
  if (ends == null) {
    return p == null
        ? watchedChanges(state, e.id, person: person, who: who, date: date)
        : [
            playthroughChange(state, e.id, {
              'id': p.id,
              'state': 'finished',
              if (again) 'started': since,
              'finished': date,
              'level': 'Watched',
            }),
          ];
  }
  if (p == null) {
    return [
      playthroughChange(state, e.id, {
        'id': newMediaId(),
        'state': 'inProgress',
        'who': sortedPeople(who!),
        'watchers': <String>[],
        'with': null,
        'goal': null,
        'started': null,
        // The day it was complete, or said to be for episodes of an unknown
        // day.
        'finished': date != null && marks.every((w) => w.day == null)
            ? date
            : ends.day,
        // Not `unknown`: recorded whole, never started ([_unfinishedBy]).
        'level': 'Watched',
        'verdict': null,
        'minutes': null,
        'platform': null,
        'slots': <String>[],
      }),
    ];
  }
  // The day it was said, for episodes of an unknown day. Not for ones taken
  // back and marked again: the finish it had is still that one.
  final said =
      date != null &&
      marks.every((w) => w.day == null) &&
      !(p.cameBack &&
          marks.every(
            (w) =>
                w.episode != null &&
                e.tookBack(w.person, w.episode!, until: p.finished),
          ));
  // The day it is complete, for when new episodes bring it back; unless marks
  // for before its start make it a rewatch.
  final day = said
      ? date
      : p.finished == null &&
            (planned ||
                e.completedOn(p, seen: [...e.watches, ...marks]) != null)
      ? ends.day
      : null;
  return [
    // It had finished before, with fewer episodes: that stays a finish too.
    if (said && p.cameBack && p.finished != date)
      playthroughChange(state, e.id, _finishOf(p, p.everyone)),
    if (p.state != 'inProgress' || day != null || p.begun)
      playthroughChange(state, e.id, {
        'id': p.id,
        'state': 'inProgress',
        if (again) 'started': since,
        'finished': ?day,
        if (p.started == null && !again) 'level': 'Watched',
      }),
  ];
}

/// Everything of show or season [entry] that is out was watched by [who] by
/// [date] ("Watched all of it"): [episodes] are those nobody marked yet, their
/// days not known. Ends the viewing [person] has going or planned, or records
/// one.
List<MediaChange> watchedAllChanges(
  MediaState state,
  String entry, {
  required String person,
  required List<String> who,
  required String date,
  required Iterable<String> episodes,
}) {
  final e = requireEntry(state, entry);
  final people = sortedPeople(who);
  // Each in the viewing they have; those with none get one together.
  final p = e.plannedOf(person) ?? e.activeOf(person);
  final own = <String, MediaPlaythrough>{
    ?p?.id: ?p,
    for (final x in people)
      if (x != person && !(p?.involves(x) ?? false))
        if (e.activeOf(x) case final v? when v.everyone.every(people.contains))
          v.id: v,
  };
  final rest = [
    for (final x in people)
      if (!own.values.any((v) => v.involves(x))) x,
  ];
  final marks = [
    for (final x in people)
      for (final id in episodes) (person: x, day: null, episode: id),
  ];
  return [
    if (episodes.isNotEmpty)
      for (final c in watchChanges(
        state,
        entry,
        person: person,
        who: people,
        episodes: episodes,
      ))
        if (c.family == 'entry.edit') c,
    for (final v in own.values)
      ..._endedChanges(
        state,
        e,
        v,
        person: v == p ? person : v.everyone.first,
        date: date,
        marks: marks,
      ),
    if (rest.isNotEmpty)
      ..._endedChanges(
        state,
        e,
        null,
        person: person,
        who: rest,
        date: date,
        marks: marks,
      ),
    if (p != null) ..._twinsOf(state, e, p, person),
  ];
}

/// [people] did not watch [episodes] (null: the title itself) of [entry]:
/// every watch of them recorded for them, by a person or a source, is taken
/// back. A source that reports the same day again changes nothing; a watch
/// on another day counts. With [since] only what was watched from that day on
/// is, as while it is watched again. A finish that such a watch made goes with
/// it, of the show or a season of it ([_unfinishedBy]).
List<MediaChange> unwatchChanges(
  MediaState state,
  String entry, {
  required List<String> people,
  required Iterable<String?> episodes,
  String? since,
}) {
  final gone = episodes.toSet();
  final e = requireEntry(state, entry);
  bool taken(MediaWatch w) =>
      people.contains(w.person) &&
      gone.contains(w.episode) &&
      (since == null || w.day != null && w.day!.compareTo(since) >= 0);
  return [
    ?editEntryChange(
      state,
      entry,
      manual: {
        'watches': {
          for (final w in e.watches)
            if (taken(w)) mediaWatchKey(w.person, w.day, w.episode): false,
        },
      },
    ),
    for (final x in state.showEntriesOf(e))
      if (x.type == 'Show' || x.type == 'Season')
        ..._unfinishedBy(state, x, people, taken),
  ];
}

/// [person] did not watch [episode] of show [entry] in the viewing going, which
/// counts it for them without a watch of theirs since it began
/// ([MediaViewing.assumes]): an earlier one stays. Kept as no watch on
/// [MediaEntry.missedDay].
List<MediaChange> missedChanges(
  MediaState state,
  String entry, {
  required String person,
  required String episode,
}) {
  final e = requireEntry(state, entry);
  final day = e.missedDay(
    person,
    episode,
    state.viewingOf(e, person)?.run.started,
  );
  if (day == null) return const [];
  return [
    ?editEntryChange(
      state,
      entry,
      manual: {
        'watches': {mediaWatchKey(person, day, episode): false},
      },
    ),
  ];
}

/// What taking back the watches [taken] of [people] does to the finishes of
/// show or season [e] that marking episodes recorded. A finish goes when it
/// needs one of those watches: an episode of it isn't watched any more. One it
/// had before new episodes came goes only with the watch that made it, on its
/// day. An episode watched another time too leaves the finish, on the day it
/// is complete by then. One stored as finished stays, and so does the finish
/// of someone else in the viewing.
Iterable<MediaChange> _unfinishedBy(
  MediaState state,
  MediaEntry e,
  List<String> people,
  bool Function(MediaWatch) taken,
) sync* {
  final gone = [
    for (final w in e.watches)
      if (taken(w) && w.episode != null && !w.episode!.startsWith('s0e')) w,
  ];
  if (gone.isEmpty || e.watchTotal == null) return;
  final left = [
    for (final w in e.watches)
      if (!taken(w)) w,
  ];
  for (final p in e.playthroughs) {
    // One stored as finished was said by hand, unless another viewing written
    // after it stored it so ([settleWatchedOut]).
    final settled =
        p.state == 'finished' &&
        !p.watchedOut &&
        p.level == 'Watched' &&
        e.playthroughs.any(
          (x) => x.order > p.order && x.everyone.any(p.involves),
        );
    if (!p.watchedOut && !p.cameBack && !settled) continue;
    // Nothing stored it: it goes with the watch.
    if (p.unwritten) continue;
    final out = p.everyone.where(people.contains).toSet();
    final mine = gone.where((w) => out.contains(w.person));
    if (mine.isEmpty) continue;
    final written = e.storedViewing(p.id);
    final day = written.finished;
    final after = e.completedOn(p, seen: left);
    if (settled) {
      if (after == null &&
          e.completedOn(p) != null &&
          mine.any((w) => w.day != null && w.day == day)) {
        yield* _notFinished(state, e, p, out);
      }
      continue;
    }
    // What was watched before it can be no part of it.
    final viewing = e.writtenViewing(p);
    bool counts(MediaWatch w) =>
        p.started == null || viewing.counts(w.person, w.episode!, w.day);
    // Whether the finish on [day] needs [w]: not watched by then without it.
    // One it had before new episodes came, only when nothing else is of its
    // day: else that may be one of the new.
    bool needs(MediaWatch w) =>
        counts(w) &&
        (p.watchedOut
            ? w.day == null || day == null || w.day!.compareTo(day) <= 0
            : w.day != null &&
                  w.day == day &&
                  !left.any((x) => x.person == w.person && x.day == day)) &&
        !left.any(
          (x) =>
              x.person == w.person &&
              x.episode == w.episode &&
              counts(x) &&
              (x.day == null || day == null || x.day!.compareTo(day) <= 0),
        );
    final stored = p.recorded || p.watchedOut && written.recorded;
    if (after == null && (stored || day != null) && mine.any(needs)) {
      yield* _notFinished(state, e, p, out);
      continue;
    }
    // Its last episode was watched earlier than first said.
    if (day != null &&
        mine.any((w) => w.day == day) &&
        !left.any((w) => w.day == day && p.involves(w.person))) {
      final moved = _lastBy(left, p, day);
      if (moved != null && moved != day) {
        yield playthroughChange(state, e.id, {
          'id': p.id,
          if (p.watchedOut) 'state': 'inProgress',
          'finished': moved,
        });
      }
      continue;
    }
    // It goes on for them, and stays finished for the others.
    if (p.watchedOut &&
        after == null &&
        written.recorded &&
        out.length < p.everyone.length) {
      yield playthroughChange(state, e.id, {
        ..._without(p, out),
        'state': 'inProgress',
        'finished': p.finished,
      });
      // They had finished it before what is taken back now.
      if (day != null &&
          mine.every((w) => w.day != null && w.day!.compareTo(day) > 0)) {
        yield playthroughChange(state, e.id, {
          ..._finishOf(p, out),
          'state': 'inProgress',
          'finished': day,
        });
      }
    }
  }
}

/// The last day by [until] on which someone in [p] first watched an episode,
/// by [seen]; null when the day of one isn't known (then [until] may be the
/// day it was said).
String? _lastBy(List<MediaWatch> seen, MediaPlaythrough p, String until) {
  final first = <(String, String), String?>{};
  for (final w in seen) {
    final x = w.episode;
    if (x == null || x.startsWith('s0e') || !p.involves(w.person)) continue;
    if (p.started != null &&
        (w.day == null || w.day!.compareTo(p.started!) < 0)) {
      continue;
    }
    // Newest first, a day nobody knows last.
    first[(w.person, x)] = w.day;
  }
  String? last;
  for (final day in first.values) {
    if (day == null) return null;
    if (day.compareTo(until) <= 0 &&
        (last == null || day.compareTo(last) > 0)) {
      last = day;
    }
  }
  return last;
}

/// Viewing [p] is no finish for [out] any more: one with a start goes on, one
/// that only recorded the finish goes, unless a rating, details or notes make
/// it a record (then it goes on), and stays the others'.
List<MediaChange> _notFinished(
  MediaState state,
  MediaEntry e,
  MediaPlaythrough p,
  Set<String> out,
) {
  final others = out.length < p.everyone.length;
  return [
    if (p.started == null && others)
      playthroughChange(state, e.id, {
        ..._without(p, out),
        // On the day it had for them.
        if (p.watchedOut) ...{'state': 'inProgress', 'finished': p.finished},
      })
    else if (p.started == null &&
        p.verdict == null &&
        p.minutes == null &&
        p.goal == null &&
        !p.hasOutsidePeople &&
        p.notes.isEmpty)
      playthroughChange(state, e.id, {'id': p.id, 'deleted': true})
    else
      playthroughChange(state, e.id, {
        'id': p.id,
        'state': p.state == 'ongoing' ? 'ongoing' : 'inProgress',
        'finished': null,
        'level': 'unknown',
      }),
  ];
}

/// Plan a next playthrough (a replay, or a goal for later): its details
/// (company, goal, platform and why, slots). It decides no count: what a
/// run or a row waits for is said there ([runSinceChange],
/// [runMemberSinceChange], a row's date). Of a show or season it keeps the day
/// it was planned ([MediaPlaythrough.plannedOn], [playthroughChange]). An entry
/// has at most one planned playthrough per person; planning again edits it, and
/// the day stays.
MediaChange planChange(
  MediaState state,
  String entry, {
  required String person,
  List<String>? who,
  List<String> watchers = const [],
  String? withText,
  String? goal,
  List<String> slots = const [],
  String? playthroughId,
  String? platform,
  String? platformIgdb,
  String? platformReason,
}) {
  final e = requireEntry(state, entry);
  final planned = e.plannedOf(person);
  // Platform and why: given = set (empty clears); not given = kept. A
  // platform's IGDB id goes in the same write as its name (the pair is
  // atomic); clearing the platform clears the reason (no reason without a
  // platform, design/media.md §2).
  String? clean(String v) => v.trim().isEmpty ? null : v.trim();
  final name = platform == null ? null : clean(platform);
  final igdb = name == null ? null : platformIgdb;
  final clears = platform != null && name == null;
  final effective = platform != null ? name : planned?.platform;
  if (effective == null &&
      platformReason != null &&
      clean(platformReason) != null) {
    throw const MediaInputFailure(
      'Why this platform needs a platform: choose one first.',
    );
  }
  if (planned != null) {
    return playthroughChange(state, entry, {
      'id': planned.id,
      if (who != null) 'who': sortedPeople(who),
      'watchers': sortedPeople(watchers),
      'with': (withText ?? '').trim().isEmpty ? null : withText!.trim(),
      'goal': goal,
      'slots': [...slots.toSet()]..sort(),
      if (platform != null) 'platform': name,
      'platformIgdb': ?igdb,
      if (clears && planned.platformReason != null)
        'platformReason': null
      else if (platformReason != null && !clears)
        'platformReason': clean(platformReason),
    });
  }
  return playthroughChange(state, entry, {
    'id': playthroughId ?? newMediaId(),
    'state': 'planned',
    'who': sortedPeople(who ?? [person]),
    'watchers': sortedPeople(watchers),
    'with': (withText ?? '').trim().isEmpty ? null : withText!.trim(),
    'goal': goal,
    'started': null,
    'finished': null,
    'level': 'unknown',
    'verdict': null,
    'minutes': null,
    'platform': name,
    'platformIgdb': ?igdb,
    if (name != null && platformReason != null && clean(platformReason) != null)
      'platformReason': clean(platformReason),
    'slots': [...slots.toSet()]..sort(),
  });
}

/// "Set a goal" on an Ongoing game: its playthrough gets a finish line and
/// moves to In progress.
MediaChange setGoalChange(
  MediaState state,
  String entry, {
  required String person,
  required String goal,
  String? playthroughId,
}) {
  final e = requireEntry(state, entry);
  final p = playthroughId == null
      ? _onlyActive(e, person)
      : e.playthroughs.where((x) => x.id == playthroughId).firstOrNull;
  if (p == null) throw const MediaInputFailure('Nothing in progress.');
  return playthroughChange(state, entry, {
    'id': p.id,
    'state': 'inProgress',
    'goal': goal,
  });
}

MediaChange ownedChange(
  MediaState state,
  String entry,
  Map<String, Object?> fields,
) {
  requireEntry(state, entry);
  return _change('owned.edit', entry, {'owned': fields});
}

// ------------------------------------------------------------------ add-ons

/// The entry of the add-on [item] that [game] offers, and what makes it when
/// there is none: an entry under the game with the ID derived from the
/// catalogue's, so devices converge. An entry that is already this add-on is
/// used as it is: linked when it was typed by hand, and placed under the game
/// when it is under none (one of another game's stays there).
(String, List<MediaChange>) _addonFor(
  MediaState state,
  MediaEntry game,
  MediaCatalogItem item,
) {
  final source = game.sourcesOf('addons').firstOrNull ?? 'igdb';
  final provider = mediaCatalogProviders.contains(source) ? source : 'igdb';
  final id = mediaCatalogEntryId(provider, item.id);
  final existing =
      state.addonEntry(game, item) ??
      state.byCatalog(provider, item.id) ??
      state.entries[id];
  if (existing != null && existing.id != game.id) {
    final place =
        existing.deleted ||
        state.gameOfAddon(existing) == null &&
            !state.addonsOf.containsKey(existing.id);
    final values = {
      if (existing.deleted) 'deleted': false,
      if (place && existing.addonOf != game.id) 'addonOf': game.id,
    };
    return (
      existing.id,
      [
        if (values.isNotEmpty)
          _change('entry.edit', existing.id, {'values': values}),
        if (!existing.deleted && existing.ids['igdb'] == null)
          ?autoEntryChange(
            state,
            existing.id,
            source: source,
            auto: {
              'ids': {provider: item.id},
            },
          ),
      ],
    );
  }
  return (
    id,
    [
      addEntryChange(
        id: id,
        title: item.name,
        type: game.type,
        addonOf: game.id,
      ),
      _change('entry.auto', id, {
        'source': source,
        'auto': {
          'ids': {provider: item.id},
          'released': ?item.released,
          'igdbRatings': ?item.ratings,
          'gameType': 'dlc',
        },
      }),
    ],
  );
}

/// Add-on decisions for [entry] as one action. Including an add-on writes its
/// own entry when none exists ([_addonFor]); its row then shows under the
/// game with its own state.
List<MediaChange> addonDecisionChanges(
  MediaState state,
  String entry,
  Map<String, String?> decisions,
) {
  final e = requireEntry(state, entry);
  final out = <MediaChange>[?editEntryChange(state, entry, addons: decisions)];
  for (final d in decisions.entries) {
    if (d.value != 'included') continue;
    final item = e.addons.where((a) => a.id == d.key).firstOrNull;
    if (item == null) continue;
    out.addAll(_addonFor(state, e, item).$2);
  }
  return out;
}

/// An owned copy of an add-on of [game], as one action (design/media.md §3
/// "Add-ons"). [title] names the add-on: one the catalogue lists for the
/// game (its name or catalogue id), one that is already under it, else a new
/// entry [newId]. [offer]: the catalogue id of the one that was tapped, as a
/// game can offer two of one name. The game's decision for it stays as it was:
/// owning isn't wanting to play.
List<MediaChange> ownedAddonChanges(
  MediaState state,
  String game,
  String title,
  Map<String, Object?> owned, {
  required String newId,
  String? offer,
}) {
  final e = requireEntry(state, game);
  final name = title.trim();
  final item =
      e.addons.where((a) => a.id == offer).firstOrNull ??
      e.addons
          .where(
            (a) => a.id == name || mediaSameAddonTitle(e.title, a.name, name),
          )
          .firstOrNull;
  // What the page offers can be owned as it can be included; a typed name
  // makes nothing two levels deep.
  if (item == null && e.addonOf != null) {
    throw const MediaInputFailure('An add-on has no add-ons of its own.');
  }
  final under = item != null
      ? null
      : state.addonsOf[game]
            ?.where((a) => mediaSameAddonTitle(e.title, a.title, name))
            .firstOrNull;
  final (id, changes) = item != null
      ? _addonFor(state, e, item)
      : under != null
      ? (under.id, const <MediaChange>[])
      : (
          newId,
          [
            addEntryChange(
              id: newId,
              title: name,
              type: e.type,
              added: state.today,
              addonOf: game,
            ),
          ],
        );
  return [
    ...changes,
    _change('owned.edit', id, {'owned': owned}),
  ];
}

/// Checks [game] as the game [entry] is an add-on of: one level deep.
void checkAddonOf(MediaState state, String? entry, String game) {
  if (entry == game) {
    throw const MediaInputFailure('A game is not its own add-on.');
  }
  if (requireEntry(state, game).addonOf != null) {
    throw const MediaInputFailure('An add-on has no add-ons of its own.');
  }
  if (entry != null && (state.addonsOf[entry] ?? const []).isNotEmpty) {
    throw const MediaInputFailure('A game with add-ons is no add-on itself.');
  }
}

/// "Leave off": every still-undecided offered add-on is skipped.
MediaChange? leaveAddonsOffChange(MediaState state, String entry) {
  final e = requireEntry(state, entry);
  final undecided = state.undecidedAddons(e);
  if (undecided.isEmpty) return null;
  return editEntryChange(
    state,
    entry,
    addons: {for (final a in undecided) a.id: 'skipped'},
  );
}

// -------------------------------------------------------------------- lists

/// List values and member changes. Members: {entry, auto?, in?, excluded?,
/// manualPosition?, after?}.
MediaChange listChange(
  String list, {
  Map<String, Object?> values = const {},
  List<Map<String, Object?>> members = const [],
}) => _change('list.edit', list, {
  'values': values,
  'members': [
    // A member added back starts included, not with its old exclusion.
    for (final m in members)
      m['in'] == true && !m.containsKey('excluded')
          ? {...m, 'excluded': false}
          : m,
  ],
});

MediaList requireList(MediaState state, String id) =>
    state.list(id) ?? (throw const MediaInputFailure('No such list.'));

/// A new list. [owners] share it (progress per person on each row).
MediaChange createListChange({
  required String id,
  required String name,
  String kind = 'Other',
  List<String> owners = const [],
}) => listChange(
  id,
  values: {'name': name.trim(), 'kind': kind, 'owners': sortedPeople(owners)},
);

/// Deleting a list removes its runs too (one action).
List<MediaChange> deleteListChanges(MediaState state, String id) {
  requireList(state, id);
  return [
    listChange(id, values: {'deleted': true}),
    for (final r in state.runsOf(id))
      runChange(r.id, values: {'deleted': true}),
  ];
}

/// Member placement by drag: [entry] directly after [after] (an entry id, or
/// null for the top of the list).
MediaChange placeMemberChange(
  MediaState state,
  String list,
  String entry, {
  String? after,
}) => placeMembersChange(state, list, [entry], after: after);

/// Moves [entries] as one block, in the order given, to right after [after]
/// (null: the top of the list). Every other row keeps its place: a row that
/// was placed after a moved one, or that already sits right after [after],
/// is pinned where it shows, so the list ends up exactly as dropped
/// (design/media.md §11 "Groups in a list").
MediaChange placeMembersChange(
  MediaState state,
  String list,
  List<String> entries, {
  String? after,
}) {
  final l = requireList(state, list);
  final moved = entries.toSet();
  final shown = l.orderWith(const {});
  final order = [
    for (final id in shown)
      if (!moved.contains(id)) id,
  ];
  final at = after == null ? 0 : order.indexOf(after) + 1;
  final placed = <String, String>{};
  if ((after != null && at == 0) ||
      order.length + entries.length != shown.length) {
    // Not all shown rows (a hidden or excluded one): as asked.
    placed[entries.first] = after ?? 'start';
    for (var i = 1; i < entries.length; i++) {
      placed[entries[i]] = entries[i - 1];
    }
  } else {
    order.insertAll(at, entries);
    String before(int i) => i == 0 ? 'start' : order[i - 1];
    for (var i = 0; i < entries.length; i++) {
      placed[entries[i]] = before(at + i);
    }
    // Each round pins one more row to the row it must follow, so it ends at
    // the latest with every row pinned.
    final index = {for (final (i, id) in order.indexed) id: i};
    while (true) {
      final now = l.orderWith(placed);
      var i = 0;
      while (i < now.length && now[i] == order[i]) {
        i++;
      }
      if (i == now.length) break;
      final row = placed[order[i]] == before(i) ? now[i] : order[i];
      final pin = before(index[row]!);
      if (placed[row] == pin) {
        // Rows placed after each other in a circle: pin every row.
        for (final (i, id) in order.indexed) {
          placed[id] = before(i);
        }
        break;
      }
      placed[row] = pin;
    }
  }
  return listChange(
    list,
    members: [
      for (final p in placed.entries) {'entry': p.key, 'after': p.value},
    ],
  );
}

// --------------------------------------------------------------------- runs

MediaChange runChange(
  String run, {
  Map<String, Object?> values = const {},
  List<Map<String, Object?>> members = const [],
}) => _change('run.edit', run, {'values': values, 'members': members});

MediaRun requireRun(MediaState state, String id) =>
    state.run(id) ?? (throw const MediaInputFailure('No such run.'));

String? _sinceDay(String? since) {
  if (since != null && !isMediaCivilDate(since)) {
    throw const MediaInputFailure('The date must be a YYYY-MM-DD day.');
  }
  return since;
}

/// The day [run] counts from ("Start over, counting from…"): only plays on
/// or after [since] count in it. Null: every play counts again.
MediaChange runSinceChange(MediaState state, String run, String? since) {
  requireRun(state, run);
  return runChange(run, values: {'since': _sinceDay(since)});
}

/// How member [entry] counts in [run]: from the day [since] ("Replay in
/// this run"), [mediaSinceEver] ("Count earlier play": whatever the run's
/// date says), or null (as the run counts).
MediaChange runMemberSinceChange(
  MediaState state,
  String run,
  String entry,
  String? since,
) {
  final r = requireRun(state, run);
  if (!state.holdsMember(run, entry)) {
    throw MediaInputFailure(
      '${state.entries[entry]?.title ?? 'That'} is not in the '
      '${r.list.name} ${r.queue} run.',
    );
  }
  return runChange(
    run,
    members: [
      {
        'entry': entry,
        'since': since == mediaSinceEver ? since : _sinceDay(since),
      },
    ],
  );
}

/// A run of [list] in [person]'s [queue] and its row at the top of that
/// queue, as one action.
List<MediaChange> createRunChanges(
  MediaState state, {
  required String id,
  required String list,
  required String person,
  required String queue,
  String? goal,
  String scope = 'all',
  Map<String, bool> members = const {},
  Iterable<String> household = const [],
}) {
  requireList(state, list);
  return [
    runChange(
      id,
      values: {
        'list': list,
        ...runOwnerValues(state, person, queue, household: household),
        'goal': goal,
        'scope': scope,
      },
      members: [
        for (final m in members.entries) {'entry': m.key, 'in': m.value},
      ],
    ),
    queueAddChange(state, person, queue, id, kind: 'run', household: household),
  ];
}

/// Ending a run: the run and its queue row go, as one action (the CLI's
/// `media run edit --delete`, the app's run Delete and the Backlog row's
/// Remove).
List<MediaChange> runDeleteChanges(MediaState state, MediaRun run) {
  final queue = state.queueOfRun(run);
  return [
    runChange(run.id, values: {'deleted': true}),
    if (queue?.positionOf(run.id) != null)
      queueChange(queue!.people, run.queue, [
        {'target': run.id, 'kind': 'run', 'removed': true},
      ]),
  ];
}

/// The run values naming whose queue a run is in: `person` for Solo, the
/// shared queue's `people` for Together ([queuePeople]).
Map<String, Object?> runOwnerValues(
  MediaState state,
  String person,
  String queue, {
  Iterable<String> household = const [],
}) => queue == 'Together'
    ? {
        'queue': queue,
        'people': queuePeople(state, person, queue, household: household),
      }
    : {'queue': queue, 'person': person};

// ------------------------------------------------------------------- queues

/// Who owns the queue [person] means by [queue], sorted: [person] for Solo;
/// for Together the people of the Together queue that includes them, or,
/// when there is none yet, the [household] (with [person]) so that the
/// first row starts the one queue everyone in it shares.
List<String> queuePeople(
  MediaState state,
  String person,
  String queue, {
  Iterable<String> household = const [],
}) {
  if (queue != 'Together') return [person];
  return state.togetherQueueOf(person)?.people ??
      ({...household, person}.toList()..sort());
}

/// A queue.edit of the queue owned by [people] (one person for Solo, the
/// sorted people of a shared Together queue).
MediaChange queueChange(
  List<String> people,
  String queue,
  List<Map<String, Object?>> rows,
) => queue == 'Together'
    ? _change('queue.edit', mediaTogetherQueueId(people), {
        'people': people,
        'queue': queue,
        'rows': rows,
      })
    : _change('queue.edit', mediaQueueId(people.single, queue), {
        'person': people.single,
        'queue': queue,
        'rows': rows,
      });

/// A row at the top (default) or bottom of [person]'s [queue] (Together:
/// the shared queue, see [queuePeople]). New rows go to the top
/// (design/media.md §3 "Queues").
MediaChange queueAddChange(
  MediaState state,
  String person,
  String queue,
  String target, {
  required String kind,
  bool bottom = false,
  bool saved = false,
  String? since,
  Iterable<String> household = const [],
}) {
  final rows = state.queue(person, queue)?.rows ?? const <MediaQueueRow>[];
  final others = rows.where((r) => r.target != target);
  final position = others.isEmpty
      ? 0
      : bottom
      ? others.map((r) => r.position).reduce((a, b) => a > b ? a : b) +
            mediaQueueGap
      : others.map((r) => r.position).reduce((a, b) => a < b ? a : b) -
            mediaQueueGap;
  return queueChange(
    queuePeople(state, person, queue, household: household),
    queue,
    [
      {
        'target': target,
        'kind': kind,
        'position': position,
        'removed': false,
        if (saved) 'saved': true,
        // A row put back starts without its old date.
        if (kind == 'entry' &&
            (since != null ||
                rows.any((r) => r.target == target && r.since != null)))
          'since': since,
      },
    ],
  );
}

/// Move a row from [person]'s [from] queue to the top of their [to] queue
/// as one action; a run also moves (its queue and owner change with it). A row
/// that counts from a day still does there, and one of a title that is done
/// there waits for it to be played again ([_movedSince]). Out of Together a title takes along
/// what they share of it ([moveToSoloChanges]).
List<MediaChange> moveToQueueChanges(
  MediaState state,
  String person,
  String from,
  String to,
  String target, {
  Iterable<String> household = const [],
}) {
  if (to == 'Solo') {
    if (sharedToMove(state, target, person) case final shared?) {
      return _soloChanges(
        state,
        // The row was named: one played with someone outside stays theirs.
        _apartFrom(state, shared.going, person)
            ? (entry: shared.entry, going: null)
            : shared,
        person,
        household,
      );
    }
  }
  final remove = queueRemoveChange(state, person, from, target);
  final row = state
      .queueRows(person, from)
      .firstWhere((r) => r.target == target);
  return [
    remove,
    queueAddChange(
      state,
      person,
      to,
      target,
      kind: row.kind,
      since: row.kind == 'run'
          ? row.since
          : _movedSince(
              state,
              requireEntry(state, target),
              queuePeople(state, person, to, household: household),
              person,
              to,
              row.since,
            ),
      household: household,
    ),
    if (row.kind == 'run' && state.run(target) != null)
      runChange(
        target,
        values: runOwnerValues(state, person, to, household: household),
      ),
  ];
}

/// What [person] can move to Solo from the row or page of [entry]
/// ([moveToSoloChanges]): the viewing or playthrough they share, going, or the
/// row it has in the Together backlog. On a season's page that can be its
/// show's. Null: nothing shared, or they have one of their own going already or
/// have seen all of it. [held]: the one of the row that was held, of [entry]
/// itself: only that one, so null too once it was dropped, deleted or is no
/// longer shared. One nobody started may have been stored since; then it is the
/// one with the same people.
({MediaEntry entry, MediaPlaythrough? going})? sharedToMove(
  MediaState state,
  String entry,
  String person, {
  MediaPlaythrough? held,
}) {
  final e = state.entries[entry];
  if (e == null || e.deleted) return null;
  for (final x in [
    e,
    if (held == null && e.type == 'Season') ?state.watchedAsPartOf(e, person),
  ]) {
    if (x
        .activesOf(person)
        .any(
          (p) => !p.recorded && mediaCompany(p, person) == MediaCompany.solo,
        )) {
      continue;
    }
    final all = [
      ...x.activesOf(person),
      for (final p in state.goingOf(x, person))
        if (p.derived) p,
    ];
    final shared = [
      for (final p in all)
        if (mediaCompany(p, person) == MediaCompany.together) p,
    ];
    // Of several, what those here share comes before one with someone outside.
    final going = held == null
        ? shared.where((p) => p.everyone.length > 1).firstOrNull ??
              shared.firstOrNull
        : shared.where((p) => p.id == held.id).firstOrNull ??
              shared
                  .where(
                    (p) =>
                        held.derived &&
                        p.companyKey(person) == held.companyKey(person),
                  )
                  .firstOrNull;
    if (held != null && going == null) return null;
    // They have seen all of it: nothing of it is left to go on with.
    if (going != null &&
        !going.derived &&
        _isShow(x) &&
        x.endsByItself(
              who: [person],
              started: going.started,
              id: going.id,
              recorded: going.recorded,
            ) !=
            null) {
      continue;
    }
    if (going != null ||
        state
            .view(person)
            .backlog('Together')
            .any((r) => r.row.target == x.id)) {
      return (entry: x, going: going);
    }
  }
  return null;
}

/// [person] goes on with [entry] alone (request 2026-12-26; design/media.md §3
/// "Move to Solo"): the viewing or playthrough they share, going or planned,
/// becomes theirs, and what waits in the Together backlog waits in their Solo
/// backlog. Nothing is said for the others: what they watched stays theirs, and
/// they get no row and no end they didn't choose.
List<MediaChange> moveToSoloChanges(
  MediaState state,
  String entry, {
  required String person,
  MediaPlaythrough? held,
  Iterable<String> household = const [],
}) {
  final shared = sharedToMove(state, entry, person, held: held);
  if (shared == null) {
    throw const MediaInputFailure('Nothing shared to move to Solo.');
  }
  return _soloChanges(state, shared, person, household);
}

/// Whether [going] is one [person] has with someone outside only: it takes
/// nothing from those here, the row and the plan are what they share with them.
bool _apartFrom(MediaState state, MediaPlaythrough? going, String person) {
  final here = {...?state.queue(person, 'Together')?.people}..remove(person);
  return going != null &&
      !going.derived &&
      here.isNotEmpty &&
      going.everyone.intersection(here).isEmpty;
}

List<MediaChange> _soloChanges(
  MediaState state,
  ({MediaEntry entry, MediaPlaythrough? going}) shared,
  String person,
  Iterable<String> household,
) {
  final e = shared.entry, going = shared.going;
  // In progress, not one that new episodes brought back and they left there.
  final now =
      going != null && state.goingOf(e, person).any((p) => p.id == going.id);
  final queue = state.queue(person, 'Together');
  final apart = _apartFrom(state, going, person);
  final row = apart
      ? null
      : queue?.rows.where((r) => r.target == e.id).firstOrNull;
  final alone = {
    'who': [person],
    'watchers': <String>[],
    'with': null,
  };
  final plan = apart ? null : e.plannedOf(person);
  final lent = going == null
      ? const <String, String>{}
      : state.viewingOf(e, person, run: going, itself: true)?.lentTo(person) ??
            const <String, String>{};
  return [
    // Where they are, it is by the others' watches too: theirs from now on.
    if (lent.isNotEmpty)
      ?editEntryChange(
        state,
        e.id,
        manual: {
          'watches': {
            for (final MapEntry(key: x, value: day) in lent.entries)
              mediaWatchKey(person, day, x): true,
          },
        },
      ),
    if (going != null && going.derived)
      // A row or a list had them watch it again: from its day on, alone.
      playthroughChange(
        state,
        e.id,
        _ended(
          'inProgress',
          who: [person],
          started: state.passOf(e, person)?.since,
          finished: null,
          level: 'unknown',
        ),
      )
    else if (going != null) ...[
      // Finished together before new episodes came: that stays, for each.
      if (_isShow(e) && going.cameBack)
        if (going.everyone.difference({person}) case final others
            when others.isNotEmpty)
          playthroughChange(state, e.id, _finishOf(going, others)),
      playthroughChange(state, e.id, {'id': going.id, ...alone}),
      // Seen to its end by another: their finish.
      ..._finishesOf(state, e, going, _seenToEnd(e, going, person)),
      ..._twinsOf(state, e, going, person),
    ],
    if (plan != null && mediaCompany(plan, person) == MediaCompany.together)
      playthroughChange(state, e.id, {'id': plan.id, ...alone}),
    // The removal names a position: with that it says that one of them goes on
    // alone ([MediaState.leftToOther]); Remove's never does.
    if (row != null || _isShow(e) && (going?.everyone.length ?? 0) > 1)
      queueChange(
        queuePeople(state, person, 'Together', household: household),
        'Together',
        [
          {
            'target': e.id,
            'kind': 'entry',
            'position': row?.position ?? 0,
            'removed': true,
          },
        ],
      ),
    // Finished by them already, it waits for them to do it again.
    if (!now)
      if (row?.since case final since?)
        queueAddChange(
          state,
          person,
          'Solo',
          e.id,
          kind: 'entry',
          since: _movedSince(state, e, [person], person, 'Solo', since),
        )
      else
        ...queueEntryChanges(state, person, 'Solo', e.id),
  ];
}

/// Where a moved row goes.
sealed class MediaQueuePlace {
  const MediaQueuePlace();
}

class MediaQueueTop extends MediaQueuePlace {
  const MediaQueueTop();
}

class MediaQueueBottom extends MediaQueuePlace {
  const MediaQueueBottom();
}

/// Directly after another row (Move after…, or a drag).
class MediaQueueAfter extends MediaQueuePlace {
  const MediaQueueAfter(this.target);
  final String target;
}

/// Directly before another row (a drag upward).
class MediaQueueBefore extends MediaQueuePlace {
  const MediaQueueBefore(this.target);
  final String target;
}

/// Move a row of [person]'s [queue] as one action (one Undo): a single row
/// write when a gap exists, else a renumbering of the queue. Hidden rows
/// keep their places (positions are over all rows).
List<MediaChange> moveQueueRowChanges(
  MediaState state,
  String person,
  String queue,
  String target,
  MediaQueuePlace place,
) {
  final q = state.queue(person, queue);
  final rows = state.queueRows(person, queue);
  final row = rows.where((r) => r.target == target).firstOrNull;
  if (row == null) throw const MediaInputFailure('Not in that queue.');
  final people = q?.people ?? [person];
  final order = [for (final r in rows) r.target]..remove(target);
  final int at;
  switch (place) {
    case MediaQueueTop():
      at = 0;
    case MediaQueueBottom():
      at = order.length;
    case MediaQueueAfter(:final target):
      final i = order.indexOf(target);
      if (i < 0) throw const MediaInputFailure('No such row to move after.');
      at = i + 1;
    case MediaQueueBefore(:final target):
      final i = order.indexOf(target);
      if (i < 0) throw const MediaInputFailure('No such row to move before.');
      at = i;
  }
  order.insert(at, target);
  final positions = {for (final r in rows) r.target: r.position};
  final before = at == 0 ? null : positions[order[at - 1]];
  final after = at == order.length - 1 ? null : positions[order[at + 1]];
  int? single;
  if (before == null && after == null) {
    single = positions[target];
  } else if (before == null) {
    single = after! - mediaQueueGap;
  } else if (after == null) {
    single = before + mediaQueueGap;
  } else if (after - before > 1) {
    single = before + (after - before) ~/ 2;
  }
  if (single != null) {
    if (single == positions[target]) return const [];
    return [
      queueChange(
        people,
        queue,
        _placed(state, person, queue, {target: single}),
      ),
    ];
  }
  return [
    queueChange(
      people,
      queue,
      _placed(state, person, queue, {
        for (final (i, t) in order.indexed)
          if (positions[t] != i * mediaQueueGap) t: i * mediaQueueGap,
      }),
    ),
  ];
}

/// Move several rows of [person]'s [queue] together as one action (a
/// multi-row drag, rc.8): [block] lands at [place], relative to the rows not
/// in it, in the given order. Rows between the block's neighbours get spaced
/// positions when there is room; otherwise the queue is renumbered.
List<MediaChange> moveQueueBlockChanges(
  MediaState state,
  String person,
  String queue,
  List<String> block,
  MediaQueuePlace place,
) {
  if (block.length == 1) {
    return moveQueueRowChanges(state, person, queue, block.single, place);
  }
  final q = state.queue(person, queue);
  final rows = state.queueRows(person, queue);
  final people = q?.people ?? [person];
  final present = {for (final r in rows) r.target};
  if (block.isEmpty ||
      block.toSet().length != block.length ||
      !block.every(present.contains)) {
    throw const MediaInputFailure('Not in that queue.');
  }
  final moving = block.toSet();
  final order = [
    for (final r in rows)
      if (!moving.contains(r.target)) r.target,
  ];
  final int at;
  switch (place) {
    case MediaQueueTop():
      at = 0;
    case MediaQueueBottom():
      at = order.length;
    case MediaQueueAfter(:final target):
      final i = order.indexOf(target);
      if (i < 0) throw const MediaInputFailure('No such row to move after.');
      at = i + 1;
    case MediaQueueBefore(:final target):
      final i = order.indexOf(target);
      if (i < 0) throw const MediaInputFailure('No such row to move before.');
      at = i;
  }
  order.insertAll(at, block);
  final positions = {for (final r in rows) r.target: r.position};
  final n = block.length;
  final before = at == 0 ? null : positions[order[at - 1]];
  final after = at + n == order.length ? null : positions[order[at + n]];
  List<int>? slots;
  if (before == null && after != null) {
    slots = [for (var i = 0; i < n; i++) after - (n - i) * mediaQueueGap];
  } else if (after == null && before != null) {
    slots = [for (var i = 0; i < n; i++) before + (i + 1) * mediaQueueGap];
  } else if (before != null && after != null && after - before > n) {
    final step = (after - before) ~/ (n + 1);
    slots = [for (var i = 0; i < n; i++) before + step * (i + 1)];
  }
  final to = slots != null
      ? {
          for (final (i, t) in block.indexed)
            if (positions[t] != slots[i]) t: slots[i],
        }
      : {
          for (final (i, t) in order.indexed)
            if (positions[t] != i * mediaQueueGap) t: i * mediaQueueGap,
        };
  return to.isEmpty
      ? const []
      : [queueChange(people, queue, _placed(state, person, queue, to))];
}

/// The writes that put rows of [person]'s [queue] at the positions [to]. The
/// shows they stopped ([MediaPersonView.stopped]) follow every written row, so
/// those that end up before a row placed among them are written with it.
List<Map<String, Object?>> _placed(
  MediaState state,
  String person,
  String queue,
  Map<String, int> to,
) {
  final last = to.values.reduce((a, b) => a > b ? a : b);
  final written = state.queue(person, queue);
  return [
    for (final r in state.queueRows(person, queue))
      if (written?.positionOf(r.target) == null
          ? to.containsKey(r.target) || r.position < last
          : to.containsKey(r.target))
        {
          'target': r.target,
          'kind': r.kind,
          'position': to[r.target] ?? r.position,
          if (written?.positionOf(r.target) == null) 'removed': false,
        },
  ];
}

/// The day a backlog row that waits for [e] again counts from
/// ([mediaReplayDay]), as the row counts finishes.
String _rowReplayDay(
  MediaState state,
  MediaEntry e,
  List<String> people,
  String person,
  String queue,
  String today,
) => mediaReplayDay(
  today,
  queue == 'Together'
      ? [for (final p in people) state.lastDone(e, p)]
      : [state.lastDone(e, person, company: true)],
);

/// The day a row of [e] that is moved to [queue] counts from there: the
/// one it has ([since]), or, done there by that, the day of a replay, or it
/// would be hidden.
String? _movedSince(
  MediaState state,
  MediaEntry e,
  List<String> people,
  String person,
  String queue,
  String? since,
) {
  final done = queue == 'Together'
      ? state.rowDone(e, people, since: since)
      : since == null
      ? e.doneLast(person)
      : state.doneSince(e, person, since, company: true);
  return done
      ? _rowReplayDay(state, e, people, person, queue, state.today)
      : since;
}

/// Put [entry] in [person]'s [queue] (the entry page's "Add to Solo" /
/// "Add to Together", `media queue add`). A row of a game already done
/// there would stay hidden (design/media.md §3 "Queues"), so its row counts
/// from [today] (the state's day when not given; the next day when it was
/// finished that day): it waits for a playthrough from then on (rc.12; no
/// planned playthrough is written).
List<MediaChange> queueEntryChanges(
  MediaState state,
  String person,
  String queue,
  String entry, {
  String? today,
  bool bottom = false,
  bool saved = false,
  Iterable<String> household = const [],
}) {
  final e = requireEntry(state, entry);
  final people = queuePeople(state, person, queue, household: household);
  final done = queue == 'Together'
      ? state.doneBy(e, people)
      : e.doneLast(person);
  final day = _sinceDay(today ?? state.today)!;
  return [
    queueAddChange(
      state,
      person,
      queue,
      entry,
      kind: 'entry',
      bottom: bottom,
      saved: saved,
      since: done ? _rowReplayDay(state, e, people, person, queue, day) : null,
      household: household,
    ),
  ];
}

/// Planning a replay of [entry] played by [who] makes its
/// backlog row wait again: the row [person] has for it in the queue that
/// fits that company (Solo without another household player, else
/// Together), when it is hidden as done, counts from [today]. No row, a
/// row still showing, or a first playthrough: nothing.
List<MediaChange> replayRowChanges(
  MediaState state,
  String entry, {
  required String person,
  List<String>? who,
  required String today,
}) {
  final e = requireEntry(state, entry);
  final players = who ?? [person];
  final queue = players.length == 1 && players.single == person
      ? 'Solo'
      : 'Together';
  final q = state.queue(person, queue);
  final row = q?.rows
      .where((r) => r.kind == 'entry' && r.target == entry)
      .firstOrNull;
  if (q == null || row == null) return const [];
  final done = queue == 'Together'
      ? state.doneBy(e, q.people, since: row.since)
      : row.since == null
      ? e.doneLast(person)
      : state.doneSince(e, person, row.since!, company: true);
  if (!done) return const [];
  return [
    queueChange(q.people, queue, [
      {
        'target': entry,
        'kind': 'entry',
        'since': _rowReplayDay(
          state,
          e,
          q.people,
          person,
          queue,
          _sinceDay(today)!,
        ),
      },
    ]),
  ];
}

MediaChange queueRemoveChange(
  MediaState state,
  String person,
  String queue,
  String target,
) {
  final q = state.queue(person, queue);
  final row = state
      .queueRows(person, queue)
      .where((r) => r.target == target)
      .firstOrNull;
  if (row == null) throw const MediaInputFailure('Not in that queue.');
  return queueChange(q?.people ?? [person], queue, [
    {
      'target': target,
      'kind': row.kind,
      'removed': true,
      // A show they stopped has no written row yet: this writes that it goes.
      if (q?.positionOf(target) == null) 'position': row.position,
    },
  ]);
}

/// "Saved for watching" on a Solo row.
MediaChange? queueSavedChange(
  MediaState state,
  String person,
  String target,
  bool saved,
) {
  final row = state
      .queueRows(person, 'Solo')
      .where((r) => r.target == target)
      .firstOrNull;
  if (row == null) throw const MediaInputFailure('Not in the Solo queue.');
  if (row.saved == saved) return null;
  return queueChange(
    [person],
    'Solo',
    [
      {
        'target': target,
        'kind': row.kind,
        'saved': saved,
        if (state.queue(person, 'Solo')?.positionOf(target) == null) ...{
          'position': row.position,
          'removed': false,
        },
      },
    ],
  );
}

// ------------------------------------------------------- slots and sources

MediaChange slotChange(String slot, Map<String, Object?> values) =>
    _change('slot.edit', slot, {'values': values});

int nextSlotPosition(MediaState state, String person) {
  final mine = [
    for (final s in state.slots)
      if (s.person == person) s.position,
  ];
  return mine.isEmpty ? 0 : mine.reduce((a, b) => a > b ? a : b) + 1;
}

/// A source record's fields; only fields that differ are written.
MediaChange? sourceChange(
  MediaState state,
  String key,
  Map<String, Object?> values,
) {
  if (mediaAppSources.contains(key)) {
    throw MediaInputFailure('"$key" is the app\'s own source.');
  }
  if (!isMediaSourceKey(key)) {
    throw const MediaInputFailure(
      'A source key is lower-case letters, digits, dot, dash or underscore.',
    );
  }
  final have = state.sources[key]?.toJson() ?? const <String, Object?>{};
  final known = state.sources.containsKey(key);
  final v = <String, Object?>{
    for (final x in values.entries)
      if (!known || have[x.key] != x.value) x.key: x.value,
  };
  if (v.isEmpty) return null;
  return _change('source.edit', mediaSourceId(key), {'key': key, 'values': v});
}

/// A synced setting ([mediaSettings]); null removes it.
MediaChange? settingChange(MediaState state, String name, String? value) {
  final v = value?.trim();
  final next = v == null || v.isEmpty ? null : v;
  if (state.setting(name) == next) return null;
  return _change('setting.edit', mediaSettingId(name), {
    'name': name,
    'value': next,
  });
}

/// Undo of a whole earlier action: one `media.undo` per non-Undo operation.
List<MediaChange> undoChanges(String space, Iterable<MediaRecord> records) => [
  for (final r in records)
    if (r.family != 'media.undo')
      MediaChange('media.undo', space, {'retracts': r.id}),
];
