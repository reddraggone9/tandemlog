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

/// "Played today": a manual last-played date (the latest of all sources
/// shows, so an older manual date never hides a newer automatic one).
MediaChange? playedTodayChange(MediaState state, String id, String date) {
  final e = requireEntry(state, id);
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
  final p = requireEntry(
    state,
    entry,
  ).playthroughs.where((x) => x.id == fields['id'] && x.watchedOut).firstOrNull;
  return _change('playthrough.edit', entry, {
    'playthrough': {...?_settledFields(p, fields), ...fields},
  });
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
    for (final MapEntry(key: entry, value: ids) in edited.entries)
      for (final p in state.entries[entry]?.playthroughs ?? const [])
        if (p.watchedOut &&
            !ids.contains(p.id) &&
            [...p.who, ...p.watchers].any(people[entry]!.contains))
          playthroughChange(state, entry, {'id': p.id, 'state': 'finished'}),
  ];
  return settled.isEmpty ? changes : [...settled, ...changes];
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
/// matches. With no [platform] given or planned, the only one the game came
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
          'finished': null,
          'level': 'unknown',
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
        if (slots.isNotEmpty) 'slots': [...slots.toSet()]..sort(),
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
        playthroughChange(state, e.id, {'id': x.id, 'deleted': true}),
  ];
}

/// Finish [person]'s active playthrough (or [playthroughId]); with none
/// active a dated finished playthrough is recorded ("beat it in 2015").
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
  final p = playthroughId == null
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
    final own = state.watchingOf(e, person);
    final watching = playthroughId == own?.id ? own : null;
    return [
      playthroughChange(state, entry, {
        // A show watched partway with no run (MediaState.watchingOf) is
        // never stored: finishing it writes a new playthrough.
        'id': watching != null ? newMediaId() : playthroughId ?? newMediaId(),
        'state': 'finished',
        'who': watching?.who ?? [person],
        'watchers': <String>[],
        'with': null,
        'goal': null,
        'started': null,
        'finished': date,
        'level': level ?? _defaultLevel(e, null),
        'verdict': verdict,
        'minutes': minutes,
        'platform': platform,
        'platformIgdb': ?igdb,
        'slots': <String>[],
      }),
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
/// queue that fits the playthrough's company.
List<MediaChange> dropChanges(
  MediaState state,
  String entry, {
  required String person,
  String? date,
  String? playthroughId,
  Iterable<String> household = const [],
}) {
  final e = requireEntry(state, entry);
  final watching = state.watchingOf(e, person);
  if (watching != null &&
      (playthroughId == null || playthroughId == watching.id) &&
      e.activesOf(person).isEmpty) {
    // Stop watching a show watched partway with no run: a dropped
    // playthrough of theirs (it was never stored), so it leaves In progress
    // and its row comes back. One they stopped before is in the backlog
    // already: Drop takes it out of there (request 2026-12-23).
    final going = state.watchingNow(e, person) != null;
    return [
      playthroughChange(state, entry, {
        'id': newMediaId(),
        'state': 'dropped',
        'who': watching.who,
        'watchers': <String>[],
        'with': null,
        'goal': null,
        'started': null,
        'finished': date,
        'level': 'unknown',
        'verdict': null,
        'minutes': null,
        'platform': null,
        'slots': <String>[],
      }),
      if (!going && state.queue(person, 'Solo')?.positionOf(entry) != null)
        queueRemoveChange(state, person, 'Solo', entry),
      if (going &&
          !mediaQueues.any(
            (q) =>
                state.queue(person, q)?.positionOf(entry) != null ||
                // A list there has it left to watch: that is its place.
                state.waitsIn(e, person, q),
          ))
        queueAddChange(
          state,
          person,
          'Solo',
          entry,
          kind: 'entry',
          household: household,
        ),
    ];
  }
  final p = playthroughId == null
      ? _onlyActive(e, person)
      : e.playthroughs.where((x) => x.id == playthroughId).firstOrNull;
  if (p == null) throw const MediaInputFailure('Nothing to drop.');
  final only = p.active && p.platform == null ? state.onlyPlatform(e) : null;
  final out = [
    playthroughChange(state, entry, {
      'id': p.id,
      'state': 'dropped',
      'finished': date,
      'platform': ?only?.name,
      'platformIgdb': ?only?.igdb,
    }),
    ..._twinsOf(state, e, p, person),
  ];
  if (state.stoppedWatching(e, person)) {
    // In the backlog already, as above: Drop takes it out.
    if (state.queue(person, 'Solo')?.positionOf(entry) != null) {
      out.add(queueRemoveChange(state, person, 'Solo', entry));
    }
    return out;
  }
  final hasRow = mediaQueues.any(
    (q) => state.queue(person, q)?.positionOf(entry) != null,
  );
  if (!hasRow && p.who.contains(person)) {
    final queue = mediaCompany(p, person) == MediaCompany.together
        ? 'Together'
        : 'Solo';
    out.add(
      queueAddChange(
        state,
        person,
        queue,
        entry,
        kind: 'entry',
        household: household,
      ),
    );
  }
  return out;
}

/// A film or episode watched on [date] by [who] (rc.8: "Watched" replaces
/// Start for films and shows): [person]'s planned viewing is finished, else
/// a finished one is recorded (level Watched).
List<MediaChange> watchedChanges(
  MediaState state,
  String entry, {
  required String person,
  List<String>? who,
  String? date,
}) {
  final e = requireEntry(state, entry);
  final planned = e.plannedOf(person);
  if (planned != null) {
    return finishChanges(
      state,
      entry,
      person: person,
      date: date,
      level: 'Watched',
      playthroughId: planned.id,
    );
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
/// the day isn't known, is left as it is, as is one [only] says no to. When that is the last of a show or
/// season, [person]'s viewing of it is finished too (one is recorded when
/// they have none, [_endedChanges]), and a rewatch they planned starts.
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
  final marks = <String, Object?>{
    for (final p in people)
      for (final x in episodes)
        if ((only?.call(p, x) ?? true) &&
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
  if (rewatch != null && rewatch.state == 'planned' && day != null) {
    out.add(
      playthroughChange(state, entry, {
        'id': rewatch.id,
        'state': 'inProgress',
        'started': day,
      }),
    );
  }
  final total = e.watchTotal;
  // Watched again as a list counts it: the whole is what that has left.
  // A rewatch of the show itself, going or planned, comes first.
  final again = rewatch != null
      ? const <String, MediaPass?>{}
      : {for (final p in people) p: state.passOf(e, p)};
  bool all(String p) => switch (again[p]) {
    final pass? =>
      pass.watched +
              {
                for (final x in episodes)
                  if (x != null && pass.counts(x, day)) x,
              }.length >=
          pass.total,
    null =>
      total != null &&
          {
                ...rewatch != null && p == person
                    ? state.runEpisodes(e, p) ?? const <String>{}
                    : e.episodesWatched(p),
                for (final x in episodes)
                  if (x != null && !x.startsWith('s0e')) x,
              }.length >=
              total,
  };
  if (!people.every(all)) return out;
  // The list's part is done, but the show was never watched whole: no viewing
  // of it ends.
  if (again.values.any((x) => x != null) &&
      !people.every(
        (p) =>
            {
              ...e.episodesWatched(p),
              for (final x in episodes)
                if (x != null && !x.startsWith('s0e')) x,
            }.length >=
            total!,
      )) {
    return out;
  }
  final seen = [
    for (final p in people)
      for (final x in episodes) (person: p, day: day, episode: x),
  ];
  final active = e.activesOf(person).where((p) => !p.derived).firstOrNull;
  if (active != null || rewatch != null) {
    final p = active ?? rewatch!;
    // Somebody else in it hasn't seen it all: it goes on.
    if ([...p.who, ...p.watchers].any(
      (x) =>
          !people.contains(x) &&
          (state.runEpisodes(e, x) ?? e.episodesWatched(x)).length < total!,
    )) {
      return out;
    }
    // A planned rewatch started above is finished by the same action.
    out.removeWhere((c) => c.family == 'playthrough.edit');
    return [
      ...out,
      ..._endedChanges(state, e, p, person: person, date: day, marks: seen),
      ..._twinsOf(state, e, p, person),
    ];
  }
  if (again.values.any((x) => x != null) && people.every(e.watchedAllBy)) {
    // All of it once more is a viewing of its own; part of it is only the
    // list's.
    return [
      ...out,
      if (again.values.every((x) => x?.whole ?? false))
        ...watchedChanges(state, entry, person: person, who: people, date: day),
    ];
  }
  final finished = people.every(
    (p) => e.playthroughs.any((x) => x.state == 'finished' && x.involves(p)),
  );
  if (finished) return out;
  return [
    ...out,
    ..._endedChanges(
      state,
      e,
      e.plannedOf(person),
      person: person,
      // Who watched only a part again beside someone's first time ends nothing.
      who: [
        for (final p in people)
          if (again[p] == null || again[p]!.whole || !e.watchedAllBy(p)) p,
      ],
      date: day,
      marks: seen,
    ),
  ];
}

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
  final again = p != null && planned && state.rewatchOf(e, person) == p;
  final started = again ? date : p?.started;
  if (!e.endsByItself(
    who: p?.who ?? who!,
    watchers: p?.watchers ?? const [],
    started: started,
    id: p?.id,
    marks: marks,
  )) {
    return p == null
        ? watchedChanges(state, e.id, person: person, who: who, date: date)
        : [
            playthroughChange(state, e.id, {
              'id': p.id,
              'state': 'finished',
              if (again) 'started': date,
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
        // The day it was said, for episodes of an unknown day.
        'finished': date,
        // Not `unknown`: recorded whole, never started ([_unfinishedBy]).
        'level': 'Watched',
        'verdict': null,
        'minutes': null,
        'platform': null,
        'slots': <String>[],
      }),
    ];
  }
  // The day it was said, for episodes of an unknown day.
  final said = date != null && marks.every((w) => w.day == null);
  return [
    if (p.state != 'inProgress' || said)
      playthroughChange(state, e.id, {
        'id': p.id,
        if (p.state != 'inProgress') 'state': 'inProgress',
        if (again) 'started': date,
        if (said) 'finished': date,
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
  final p = e.plannedOf(person) ?? e.activeOf(person);
  final people = sortedPeople(who);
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
    ..._endedChanges(
      state,
      e,
      p,
      person: person,
      who: people,
      date: date,
      marks: [
        for (final x in people)
          for (final id in episodes) (person: x, day: null, episode: id),
      ],
    ),
    if (p != null) ..._twinsOf(state, e, p, person),
  ];
}

/// [people] did not watch [episodes] (null: the title itself) of [entry]:
/// every watch of them recorded for them, by a person or a source, is taken
/// back. A source that reports the same day again changes nothing; a watch
/// on another day counts. With [since] only what was watched from that day on
/// is, as while it is watched again. A show or season that is no longer watched whole
/// takes back the viewing that said so, as [watchChanges] wrote it with the
/// last episode: a viewing with a start goes on, one that only recorded the
/// finish goes (or stays the others').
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
  // Still watched another time: nothing it ended is undone.
  final kept = {
    for (final w in e.watches)
      if (people.contains(w.person) && gone.contains(w.episode) && !taken(w))
        w.episode,
  };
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
    ..._unfinishedBy(state, e, people, gone.difference(kept)),
    // Watched all of it once more, which this episode ended that day.
    if (since != null && kept.isNotEmpty)
      for (final p in e.playthroughs)
        if (p.state == 'finished' &&
            p.started == null &&
            p.level == 'Watched' &&
            !p.watchedOut &&
            p.notes.isEmpty &&
            p.verdict == null &&
            p.minutes == null &&
            {...p.who, ...p.watchers}.every(people.contains) &&
            e.watches.any((w) => taken(w) && w.day == p.finished))
          playthroughChange(state, e.id, {'id': p.id, 'deleted': true}),
  ];
}

/// The finished viewings of [e] that taking back [gone] for [people] undoes:
/// each one's latest, when they had watched the whole and no longer have.
/// One with a verdict or details of its own is a record of its own and stays.
Iterable<MediaChange> _unfinishedBy(
  MediaState state,
  MediaEntry e,
  List<String> people,
  Set<String?> gone,
) {
  final total = e.type == 'Show' || e.type == 'Season' ? e.watchTotal : null;
  if (total == null) return const [];
  final undone = <MediaPlaythrough, Set<String>>{};
  for (final person in people) {
    final had = e.episodesWatched(person);
    if (had.length < total || had.difference(gone).length >= total) continue;
    final p = e.playthroughs
        .where((p) => p.state == 'finished' && p.involves(person))
        .fold<MediaPlaythrough?>(
          null,
          (a, b) =>
              a == null || (b.finished ?? '').compareTo(a.finished ?? '') >= 0
              ? b
              : a,
        );
    if (p == null) continue;
    if (p.verdict != null || p.minutes != null) continue;
    // One the last episode finished by itself goes on without a write, unless
    // nobody started it ([_endedChanges]): it stays the others' who have seen
    // it all, and goes when this episode is all that recorded it.
    if (p.watchedOut) {
      final w = e.written.firstWhere((x) => x.id == p.id);
      final others = {...p.who, ...p.watchers}.any((x) => !people.contains(x));
      if (!w.recorded ||
          !others &&
              !e.watches.any(
                (x) =>
                    x.person == person &&
                    gone.contains(x.episode) &&
                    x.day == w.finished,
              )) {
        continue;
      }
    }
    // A viewing that ended another day wasn't ended by this episode.
    if (p.started != null &&
        !e.watches.any(
          (w) =>
              w.person == person &&
              gone.contains(w.episode) &&
              w.day == p.finished,
        )) {
      continue;
    }
    (undone[p] ??= {}).add(person);
  }
  return [
    for (final MapEntry(key: p, value: out) in undone.entries)
      if (p.started != null)
        playthroughChange(state, e.id, {
          'id': p.id,
          'state': 'inProgress',
          'finished': null,
          'level': 'unknown',
        })
      else if ({...p.who, ...p.watchers}.difference(out).isEmpty) ...[
        // Its own notes make it a record of its own: it stays.
        if (p.notes.isEmpty)
          playthroughChange(state, e.id, {'id': p.id, 'deleted': true}),
      ] else
        playthroughChange(state, e.id, {
          'id': p.id,
          'who': [
            for (final x in {...p.who, ...p.watchers})
              if (!out.contains(x)) x,
          ]..sort(),
          'watchers': <String>[],
        }),
  ];
}

/// Plan a next playthrough (a replay, or a goal for later): its details
/// (company, goal, platform and why, slots). It decides no count: what a
/// run or a row waits for is said there ([runSinceChange],
/// [runMemberSinceChange], a row's date). An entry has at most one planned
/// playthrough per person; planning again edits it.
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

/// Add-on decisions for [entry] as one action. Including an add-on writes its
/// own entry (derived from the catalogue id, so devices converge) when none
/// exists; its row then shows under the game with its own state.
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
    final source = e.sourcesOf('addons').firstOrNull ?? 'igdb';
    final provider = mediaCatalogProviders.contains(source) ? source : 'igdb';
    final id = mediaCatalogEntryId(provider, item.id);
    final existing = state.entries[id];
    if (existing != null && !existing.deleted) continue;
    if (existing != null) {
      out.add(
        _change('entry.edit', id, {
          'values': {'deleted': false, 'addonOf': entry},
        }),
      );
      continue;
    }
    out.add(
      addEntryChange(id: id, title: item.name, type: e.type, addonOf: entry),
    );
    out.add(
      _change('entry.auto', id, {
        'source': source,
        'auto': {
          'ids': {provider: item.id},
          'released': ?item.released,
          'igdbRatings': ?item.ratings,
          'gameType': 'dlc',
        },
      }),
    );
  }
  return out;
}

/// "Leave off": every still-undecided offered add-on is skipped.
MediaChange? leaveAddonsOffChange(MediaState state, String entry) {
  final e = requireEntry(state, entry);
  final undecided = e.undecidedAddons(state.today);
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
/// as one action; a run also moves (its queue and owner change with it).
List<MediaChange> moveToQueueChanges(
  MediaState state,
  String person,
  String from,
  String to,
  String target, {
  Iterable<String> household = const [],
}) {
  final remove = queueRemoveChange(state, person, from, target);
  final kind = state
      .queueRows(person, from)
      .firstWhere((r) => r.target == target)
      .kind;
  return [
    remove,
    queueAddChange(state, person, to, target, kind: kind, household: household),
    if (kind == 'run' && state.run(target) != null)
      runChange(
        target,
        values: runOwnerValues(state, person, to, household: household),
      ),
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
  (day) => queue == 'Together'
      ? people.any((p) => state.doneSince(e, p, day))
      : state.doneSince(e, person, day, company: true),
);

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
