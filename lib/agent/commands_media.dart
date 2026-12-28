import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../storage/unified_record.dart' show maximumUnifiedWorkspaceBytes;
import '../media/media_changes.dart';
import '../media/media_import.dart';
import '../media/media_notes.dart';
import '../media/media_platforms.dart';
import '../media/media_record.dart';
import '../media/media_state.dart';
import '../media/media_store.dart';
import '../media/member_titles.dart';
import '../media/search_text.dart';
import 'agent_profile.dart';
import 'command.dart';
import 'commands_more.dart' show readAgentInput;
import 'commands_read.dart' show people, resolvePerson;
import 'commands_write.dart' show newActions, ownHead, newRecords;
import 'render.dart';

/// Agent commands of the Media module (design/agent-interface.md "Media").
/// Reads follow the app's views for one person (default: the person this
/// profile opens as). Writes follow Food's conventions: dry run, optional
/// `--if-rev`, one action per command, its `media undo` command. Outside
/// sources write the automatic layer with `media auto --source` and describe
/// themselves with `media source set`; Tandemlog names none of them.

MediaStore mediaStore(AgentCall call) => call.ws.session.media;
MediaState mediaState(AgentCall call) => call.ws.session.media.state;

String mediaRev(Object? json) => revOf(json);
String entryRev(MediaEntry e) => mediaRev(e.toJson());
String listRev(MediaList l) => mediaRev(l.toJson());

/// A setting's observable form: whether it is set and a digest that changes
/// with the value (the value itself is never rendered).
Map<String, Object?> settingObservation(MediaState state, String name) {
  final v = state.setting(name);
  return {
    'kind': 'media.setting',
    'name': name,
    'set': v != null,
    if (v != null)
      'digest': sha256
          .convert(utf8.encode('$name\n$v'))
          .toString()
          .substring(0, 16),
  };
}

double? _hours(int? minutes) =>
    minutes == null ? null : (minutes / 6).round() / 10;

String _hoursText(int? minutes) {
  final h = _hours(minutes);
  if (h == null) return '?';
  return h == h.roundToDouble() ? '${h.round()}' : '$h';
}

final _hex = RegExp(r'^[0-9a-f-]{8,36}$');

T _pick<T>(
  String input,
  Iterable<T> items,
  String Function(T) id,
  String Function(T) name,
  String noun,
) {
  final named = input.trim().toLowerCase();
  final lower = unpackedIdInput(input).trim().toLowerCase();
  if (_hex.hasMatch(lower)) {
    final byId = items.where((i) => id(i).startsWith(lower)).toList();
    if (byId.length == 1) return byId.single;
  }
  var byName = items.where((i) => name(i).toLowerCase() == named).toList();
  // `pokemon` names Pokémon too, but a name typed exactly always wins.
  if (byName.isEmpty) {
    final folded = searchText(named);
    byName = items.where((i) => searchText(name(i)) == folded).toList();
  }
  if (byName.length == 1) return byName.single;
  if (byName.length > 1) {
    throw AgentFailure(
      'ambiguous_id',
      'Several ${noun}s are named "$input"; use the ID.',
      details: {'candidates': byName.map(id).take(10).toList()},
    );
  }
  if (lower.length >= 8) {
    final id0 = resolveId(lower, items.map(id), noun);
    return items.firstWhere((i) => id(i) == id0);
  }
  throw AgentFailure('not_found', 'No $noun matches "$input".');
}

MediaEntry resolveEntry(AgentCall call, String input) => _pick(
  input,
  mediaState(call).visible,
  (e) => e.id,
  (e) => e.title,
  'entry',
);

const _notesPlaythroughArg = AgentArg(
  'playthrough',
  'string',
  "One playthrough of the entry instead: its ID or prefix (media show --json lists them).",
);

String _notesOwner(String title, String? playthrough) => playthrough == null
    ? title
    : 'playthrough ${shortId(playthrough)} of $title';

/// The entry (positional), one `--playthrough` of it, or `--list` whose notes
/// a command reads or sets: subject, title, text and playthrough.
(String, String, String, String?) _notesTarget(AgentCall call) {
  final list = call.string('list'), play = call.string('playthrough');
  final entry = call.string('entry');
  if ((list == null) == (entry == null)) {
    throw const AgentFailure('validation', 'Give an entry or --list.');
  }
  if (list != null) {
    if (play != null) {
      throw const AgentFailure(
        'validation',
        '--playthrough goes with an entry, not --list.',
      );
    }
    final l = resolveList(call, list);
    return (l.id, l.name, l.notes, null);
  }
  final e = resolveEntry(call, entry!);
  if (play == null) return (e.id, e.title, e.notesText, null);
  final id = resolveId(play, e.playthroughs.map((p) => p.id), 'playthrough');
  return (
    e.id,
    e.title,
    e.playthroughs.firstWhere((p) => p.id == id).notes,
    id,
  );
}

MediaList resolveList(AgentCall call, String input) =>
    _pick(input, mediaState(call).lists, (l) => l.id, (l) => l.name, 'list');

MediaRun resolveRun(AgentCall call, String input) => _pick(
  input,
  mediaState(call).runs,
  (r) => r.id,
  (r) => '${r.list.name} ${r.queue}',
  'run',
);

MediaSlot resolveSlot(AgentCall call, String input) =>
    _pick(input, mediaState(call).slots, (s) => s.id, (s) => s.name, 'slot');

/// The person a Media command is for: `--for`, else the person this profile
/// opens as. There is no built-in default person.
String mediaPerson(AgentCall call, {String arg = 'for'}) {
  final input = call.string(arg) ?? call.ws.settings.user;
  if (input == null) {
    throw AgentFailure(
      'validation',
      'Choose a person with --$arg (this profile opens as no one).',
      details: {'field': arg, 'error': 'required'},
    );
  }
  return resolvePerson(call, input);
}

List<String> _persons(AgentCall call, String arg) => [
  for (final p in call.strings(arg)) resolvePerson(call, p),
];

/// Person ids to names for output.
Map<String, String> _names(AgentCall call) => people(call);

/// The household people (a new Together queue is shared by all of them).
Iterable<String> _household(AgentCall call) => people(call).keys;

/// The subject of the queue [person] means by [queue] (Together: the shared
/// one), after a write.
String _queueId(AgentCall call, String person, String queue) =>
    mediaState(call).queue(person, queue)?.id ?? mediaQueueId(person, queue);

String _name(Map<String, String> names, String id) => names[id] ?? shortId(id);

String? _queueArg(AgentCall call, {String name = 'queue'}) {
  final q = call.string(name);
  if (q == null) return null;
  final match = mediaQueues
      .where((x) => x.toLowerCase() == q.toLowerCase())
      .firstOrNull;
  if (match == null) {
    throw AgentFailure(
      'validation',
      '--$name must be Solo or Together.',
      details: {'field': name, 'error': 'invalid'},
    );
  }
  return match;
}

Map<String, Object?> playthroughJson(
  MediaPlaythrough p,
  Map<String, String> names,
) => {
  ...p.toJson(),
  'whoNames': [for (final w in p.who) _name(names, w)],
  'watcherNames': [for (final w in p.watchers) _name(names, w)],
  'hours': _hours(p.minutes),
};

/// Compact entry facts for picks; [full] adds both layers and history.
Map<String, Object?> entryJson(
  MediaState state,
  MediaEntry e, {
  String? person,
  Map<String, String> names = const {},
  bool full = false,
}) {
  final slotNames = {for (final s in state.slots) s.id: s.name};
  final active = person == null ? null : e.activeOf(person);
  final planned = person == null ? null : e.plannedOf(person);
  final objectives = e.objectives;
  return {
    'id': e.id,
    'rev': entryRev(e),
    'type': e.type,
    'title': e.title,
    'partOf': e.partOf,
    'addonOf': e.addonOf,
    'added': e.added,
    if (person != null) ...{
      'state': active?.state ?? (state.doneFor(e, person) ? 'finished' : null),
      'playthrough': active?.id,
      'goal': active?.goal,
      'slots': [
        for (final s in active?.slots ?? const <String>{}) slotNames[s] ?? s,
      ],
      // A planned playthrough of any kind, and a planned replay: one of
      // something already done (rc.12: a planned first playthrough read as
      // a replay).
      'planned': planned != null,
      'replayPlanned': planned != null && state.doneFor(e, person),
      'activity': e.activity(person),
      if (e.activesOf(person) case final runs when runs.length > 1)
        'runsInProgress': [
          for (final p in runs)
            {
              'playthrough': p.id,
              'company': mediaCompany(p, person)!.name,
              'state': p.state,
              'goal': p.goal,
              'started': p.started,
            },
        ],
    },
    'released': e.released,
    'target': e.target,
    'version': e.versionPick?.label ?? e.versionPick?.name,
    'hltbMainHours': _hours(e.hltbMainMinutes),
    'hltb100Hours': _hours(e.hltb100Minutes),
    'metacritic': e.metacritic,
    // As the app shows it (design/media.md §3 Last played): sources, a
    // person's date and the person's playthroughs (everyone's without one).
    'lastPlayed': e.lastPlayedOf(person)?.date,
    'lastPlayedFrom': e.lastPlayedOf(person)?.from.name,
    if (e.lastPlayedOf(person) case final l?
        when l.from == MediaPlayedFrom.source)
      'lastPlayedSources': l.sources,
    // The person's own hours (everyone's together without one).
    'playHours': _hours(e.playMinutesOf(person)),
    'objectives': objectives == null
        ? null
        : {'open': objectives.open, 'label': objectives.label},
    'episodes': e.episodes,
    'watched': {
      for (final w in e.watched.entries) _name(names, w.key): w.value,
    },
    // Watched again as a list counts it (design/media.md §3).
    if (person == null ? null : state.passOf(e, person) case final pass?)
      'watchingAgain': {
        'watched': pass.watched,
        'episodes': pass.total,
        'from': 's${pass.from.season}e${pass.from.episode}',
        'since': pass.since,
      },
    // What the viewing going counts (design/media.md §3 "What a viewing
    // counts"), where `watched` is everything ever watched.
    if (person == null ? null : state.viewingOf(e, person) case final v?)
      if (state.watchedNow(e, person!) case final now?)
        'watchingNow': {
          'watched': now.watched,
          'episodes': now.total,
          'since': ?v.run.started,
        },
    // The last day each person watched it, where a source records watches.
    if (e.watches.isNotEmpty)
      'lastWatched': {
        for (final p in {for (final w in e.watches) w.person})
          _name(names, p): e.lastWatch(p),
      },
    if (full && e.watches.isNotEmpty)
      'watches': [
        for (final w in e.watches)
          {
            'person': _name(names, w.person),
            'day': w.day,
            'episode': ?w.episode,
          },
      ],
    // People's copies (with whose, when one person's); the sources' copies
    // by source (design/media.md §3).
    'owned': [
      for (final o in e.owned)
        '${o.platform} (${[o.format, if (o.person case final p?) _name(names, p)].join(', ')})',
    ],
    'ownedAuto': {
      for (final o in e.autoOwned)
        o.source!: [
          for (final a in e.autoOwned)
            if (a.source == o.source)
              {
                ...a.toAutoJson(),
                if (a.person case final p?) 'person': _name(names, p),
              },
        ],
    },
    'owns': e.owns,
    'lists': [for (final l in state.listsOf[e.id] ?? const []) l.name],
    'undecidedAddons': [for (final a in state.undecidedAddons(e)) a.name],
    'needsMatch': e.needsMatch,
    if (e.linkGone) 'linkGone': e.ids['tmdb'],
    if (full) ...{
      'deleted': e.deleted,
      'genres': e.list('genres'),
      'developers': e.list('developers'),
      'publishers': e.list('publishers'),
      'platforms': e.list('platforms'),
      'onlyPlatform': ?state.onlyPlatform(e)?.name,
      'ids': e.ids,
      'cover': e.cover,
      'gameType': e.gameType,
      'remakeOf': e.remakeOf,
      'countsFor': e.countsFor,
      'versions': [for (final v in e.versions) v.toJson()],
      'addons': [
        for (final a in e.offeredAddons(state.today))
          {...a.toJson(), 'decision': e.addonDecisions[a.id]},
      ],
      // Every add-on with an entry of its own, offered or not.
      'addonEntries': [
        for (final a in state.addonsOf[e.id] ?? const <MediaEntry>[])
          {'id': a.id, 'title': a.title, 'owned': ?_ownedText(a, names)},
      ],
      'matches': [for (final m in e.matches) m.toJson()],
      'display': e.toJson()['display'],
      'manual': e.toJson()['manual'],
      'auto': e.toJson()['auto'],
      'sources': {
        for (final f in mediaAutoFields)
          if (e.sourcesOf(f).isNotEmpty) f: e.sourcesOf(f),
      },
      'syncedFrom': [
        for (final key in {
          for (final f in mediaAutoFields) ...e.sourcesOf(f),
        }.toList()..sort())
          if (state.sources[key] case final s? when e.concerns(key, person))
            s.toJson(),
      ],
      'playthroughs': [
        for (final p in e.playthroughs) playthroughJson(p, names),
      ],
      'notes': e.notesText,
      'ownedItems': [
        for (final o in e.owned)
          {...o.toJson(), if (o.person case final p?) 'owner': _name(names, p)},
      ],
      'listPositions': [
        for (final l in state.listsOf[e.id] ?? const <MediaList>[])
          {
            'list': l.id,
            'name': l.name,
            'kind': l.kind,
            'position': l.members.indexWhere((m) => m.entry.id == e.id),
            'excluded': l.excluded.any((m) => m.entry.id == e.id),
          },
      ],
    },
  };
}

String _mark(MediaState state, MediaEntry e, String? person) {
  if (person == null) return '·';
  final p = e.activeOf(person);
  if (p != null) return p.state == 'ongoing' ? '∞' : '▶';
  if (state.doneFor(e, person)) {
    return e.plannedOf(person) != null ? '✓↻' : '✓';
  }
  final last = e
      .playthroughsOf(person)
      .where((p) => p.state != 'planned')
      .lastOrNull;
  if (last?.state == 'dropped') return '✗';
  return '·';
}

/// One entry as a text line; [run] (a row of In progress or Ongoing) gives
/// the goal when a game has several runs going.
String entryLine(
  MediaState state,
  MediaEntry e, {
  String? person,
  MediaPlaythrough? run,
}) {
  final goal = run != null
      ? run.goal
      : person == null
      ? null
      : e.activeOf(person)?.goal;
  final o = e.objectives;
  final parts = <String>[
    if (e.released != null) e.released!.substring(0, 4),
    if (e.versionPick != null)
      '[${e.versionPick!.label ?? e.versionPick!.name}]',
    for (final c in e.ownedCopies) c.platformLabel,
    if (o != null && o.open > 0) '${o.label}: ${o.open} objectives open',
    if (e.lastPlayedOf(person, run: run) case final l?) 'played ${l.date}',
    if (e.playMinutesOf(person) case final m?) '${_hoursText(m)} h',
    if (e.hltbMainMinutes != null || e.hltb100Minutes != null)
      'HLTB ${_hoursText(e.hltbMainMinutes)} h / ${_hoursText(e.hltb100Minutes)} h',
    if (e.metacritic != null) 'MC ${e.metacritic}',
    ?goal,
  ];
  return '${shortId(e.id)} ${_mark(state, e, person)} ${e.title}'
      '${parts.isEmpty ? '' : ' · ${parts.join(' · ')}'}';
}

Map<String, Object?> runJson(MediaState state, MediaRun r) {
  final p = state.runProgress(r);
  return {
    'id': r.id,
    'rev': mediaRev(r.toJson()),
    'list': r.list.id,
    'name': r.list.name,
    'people': r.people,
    'queue': r.queue,
    'goal': r.goal,
    'scope': r.scope,
    'done': p.done,
    'total': p.total,
    // Leading members done as the run counts them: the list page folds
    // five or more into `N finished` (rc.12).
    'finishedFirst': state.finishedHead(r.list, r.people.first, run: r).length,
    'nextEntry': p.next == null
        ? null
        : {'id': p.next!.id, 'title': p.next!.title},
    // The show or season its people are inside of, as its row says.
    if (state.runShow(r) case final show?)
      'inShow': {
        'id': show.entry.id,
        'title': show.entry.title,
        'watched': show.watched,
        'episodes': show.total,
      },
    // Saved for last (rc.11), in run order.
    if (r.last.isNotEmpty)
      'last': [
        for (final m in r.members)
          if (r.last.contains(m.entry.id))
            {'id': m.entry.id, 'title': m.entry.title},
      ],
    // Counting dates (rc.12): the run's day, members with a day of their
    // own (`replay`) and members whose earlier plays count (`countEarlier`).
    'since': ?r.since,
    if (r.memberSince.values.any((d) => d != mediaSinceEver))
      'replay': [
        for (final m in r.members)
          if (r.memberSince[m.entry.id] case final d? when d != mediaSinceEver)
            {'id': m.entry.id, 'title': m.entry.title, 'since': d},
      ],
    if (r.memberSince.containsValue(mediaSinceEver))
      'countEarlier': [
        for (final m in r.members)
          if (r.memberSince[m.entry.id] == mediaSinceEver)
            {'id': m.entry.id, 'title': m.entry.title},
      ],
    // Done before and waiting for a playthrough from its day on (↻).
    'toReplay': [
      for (final m in r.members)
        if (state.runReplay(r, m.entry)) m.entry.id,
    ].length,
  };
}

Map<String, Object?> listJson(MediaState state, MediaList l, String? person) {
  final p = person == null ? null : state.listProgress(l, person);
  return {
    'id': l.id,
    'rev': listRev(l),
    'name': l.name,
    'kind': l.kind,
    'owners': l.owners,
    'catalog': l.catalog,
    'done': ?p?.done,
    'total': l.members.length,
    'finishedFirst': ?(person == null
        ? null
        : state.finishedHead(l, person).length),
    'hidden': l.hidden.length,
    // Not `next`: that name is the paging cursor in every agent output.
    'nextEntry': p?.next == null
        ? null
        : {'id': p!.next!.id, 'title': p.next!.title},
    'runs': [for (final r in state.runsOf(l.id)) r.id],
  };
}

String _rev(MediaState state, String id) {
  final e = state.entries[id];
  if (e != null) return entryRev(e);
  final l = state.list(id);
  if (l != null) return listRev(l);
  final r = state.run(id);
  if (r != null) return mediaRev(r.toJson());
  final s = state.slots.where((s) => s.id == id).firstOrNull;
  if (s != null) return mediaRev(s.toJson());
  final src = state.sources.values.where((s) => mediaSourceId(s.key) == id);
  if (src.isNotEmpty) return mediaRev(src.first.toJson());
  for (final name in mediaSettings) {
    if (mediaSettingId(name) == id) {
      return mediaRev(settingObservation(state, name));
    }
  }
  final q = state.queues[id];
  if (q != null) {
    return mediaRev([
      for (final r in q.rows) [r.target, r.kind, r.position, r.saved],
    ]);
  }
  return '';
}

/// Write output: action IDs, affected Media items with revs, and the Undo.
AgentResult mediaWriteResult(
  AgentCall call,
  int before,
  String summary,
  Iterable<String> ids, {
  Map<String, Object?> extra = const {},
}) {
  final actions = newActions(call, before);
  final state = mediaState(call);
  final affected = [
    for (final id in {...ids}) {'id': id, 'rev': _rev(state, id)},
  ];
  final undo = actions.length == 1
      ? 'tandemlog-cli media undo ${actions.single}'
      : null;
  return AgentResult(
    {'actions': actions, 'affected': affected, 'undo': ?undo, ...extra},
    [
      actions.isEmpty ? '$summary (nothing to change)' : summary,
      for (final a in affected) '${shortId(a['id'] as String)} rev ${a['rev']}',
      if (undo != null) 'undo: $undo',
    ].join('\n'),
  );
}

bool Function() _entryGuard(AgentCall call, MediaEntry e) {
  final expected = call.string('if-rev');
  if (expected != null && expected != entryRev(e)) {
    throw AgentFailure(
      'stale',
      'Entry ${shortId(e.id)} changed (rev ${entryRev(e)}, expected $expected). Read it again.',
      details: {'id': e.id, 'rev': entryRev(e), 'expected': expected},
    );
  }
  return call.commitGuard(() {
    if (expected == null) return true;
    final now = mediaState(call).entries[e.id];
    return now != null && entryRev(now) == expected;
  });
}

AgentFailure _invalid(String field, String message) => AgentFailure(
  'validation',
  message,
  details: {'field': field, 'error': 'invalid'},
);

/// `--set field=JSON` for layer fields; hours aliases become minutes.
/// `watches.<person>/<day>[/s1e3]` takes a person name or ID.
/// `--set` values for the automatic layer (`media auto`, `media auto
/// create`).
Map<String, Object?> layerSetsFor(AgentCall call) =>
    _layerSets(call, manual: false);

Map<String, Object?> _layerSets(AgentCall call, {required bool manual}) {
  final out = <String, Object?>{};
  for (final raw in call.strings('set')) {
    final eq = raw.indexOf('=');
    if (eq < 1) {
      throw _invalid(
        'set',
        'Use --set field=value (value as JSON, or plain text).',
      );
    }
    var field = raw.substring(0, eq);
    final text = raw.substring(eq + 1);
    Object? value;
    try {
      value = jsonDecode(text);
    } catch (_) {
      value = text;
    }
    const hours = {
      'hltbMainHours': 'hltbMainMinutes',
      'hltb100Hours': 'hltb100Minutes',
      'playHours': 'playMinutes',
    };
    if (hours.containsKey(field)) {
      field = hours[field]!;
      value = value is num ? (value * 60).round() : value;
    }
    if (manual && field.startsWith('playHours.')) {
      field = 'personMinutes${field.substring(9)}';
      value = value is num ? (value * 60).round() : value;
    }
    final dot = field.indexOf('.');
    if (dot > 0 && mediaKeyedFields.contains(field.substring(0, dot))) {
      final name = field.substring(0, dot);
      var key = field.substring(dot + 1);
      if (name == 'ids') {
        if (key == 'tmdb') {
          // Stored as `movie:603` / `tv:1399`; readable forms are written
          // canonically and a bare number (film or show?) is refused.
          try {
            value = mediaTmdbInput(value);
          } on FormatException catch (e) {
            throw _invalid('ids.tmdb', e.message);
          }
        } else {
          value = value is num ? '$value' : value;
        }
      } else {
        key = _personKey(call, name, key);
      }
      final map = (out[name] as Map<String, Object?>?) ?? {};
      map[key] = value;
      out[name] = map;
      continue;
    }
    if ((field == 'released' || field == 'lastPlayed') && value is num) {
      value = '$value';
    }
    if (field == 'cover') {
      try {
        value = mediaCoverInput(value);
      } on FormatException catch (e) {
        throw _invalid('cover', e.message);
      }
    }
    if (field == 'owned' && !manual && value is List) {
      value = [for (final o in value) _autoOwnedItem(call, o)];
    }
    out[field] = value;
  }
  for (final x in out.entries) {
    try {
      validateMediaLayerField(x.key, x.value, manual: manual);
    } on FormatException catch (e) {
      throw _invalid('set', e.message);
    }
  }
  return out;
}

/// `--episode` values as episode keys: `s1e3`, or a range within a season.
List<String> _episodeArgs(List<String> given) {
  final one = RegExp(r'^s(\d{1,4})e(\d{1,5})(?:-(?:s(\d{1,4}))?e(\d{1,5}))?$');
  final out = <String>{};
  for (final g in given) {
    final m = one.firstMatch(g.trim().toLowerCase());
    final season = m == null ? 0 : int.parse(m[1]!);
    final from = m == null ? 0 : int.parse(m[2]!);
    final to = m?[4] == null ? from : int.parse(m![4]!);
    if (m == null ||
        (m[3] != null && int.parse(m[3]!) != season) ||
        to < from ||
        to - from >= maximumMediaWatches) {
      throw AgentFailure(
        'validation',
        '--episode is s1e3, or s1e3-s1e8 within one season, not "$g".',
      );
    }
    for (var n = from; n <= to; n++) {
      out.add('s${season}e$n');
    }
  }
  return [...out];
}

/// A `watches` key (`person/YYYY-MM-DD[/s1e3]`, or `person/undated…`) with its
/// person name resolved to the ID.
String _personKey(AgentCall call, String field, String key) {
  final slash = key.indexOf('/');
  return slash < 0
      ? resolvePerson(call, key)
      : resolvePerson(call, key.substring(0, slash)) + key.substring(slash);
}

/// One copy of `--set owned=[…]`: the platform resolved like `--platform`
/// when it names exactly one IGDB platform (name + id; a given
/// `platformIgdb` wins), else kept as text; `person` a name or ID;
/// `format` defaults to unknown.
Object? _autoOwnedItem(AgentCall call, Object? raw) {
  if (raw is! Map) return raw;
  final o = Map<String, Object?>.from(raw);
  final given = o['platformIgdb'];
  if (given is num) o['platformIgdb'] = '${given.toInt()}';
  final platform = o['platform'];
  if (o['platformIgdb'] is String) {
    final p = MediaPlatforms.byKey(o['platformIgdb'] as String);
    if (p != null && (platform is! String || platform.trim().isEmpty)) {
      o['platform'] = p.name;
    }
  } else if (platform is String && platform.trim().isNotEmpty) {
    final p = MediaPlatforms.find(platform);
    if (p != null) {
      o['platform'] = p.name;
      o['platformIgdb'] = p.key;
    }
  }
  if (o['platformIgdb'] == null) o.remove('platformIgdb');
  o['format'] ??= 'unknown';
  if (o['via'] == null) o.remove('via');
  final person = o['person'];
  if (person is String) {
    o['person'] = resolvePerson(call, person);
  } else {
    o.remove('person');
  }
  return o;
}

/// A civil date; [partial] also takes YYYY or YYYY-MM (playthrough dates:
/// "beat it in 2015").
String? _date(
  AgentCall call,
  String name, {
  bool todayDefault = false,
  bool partial = false,
}) {
  final v = call.string(name);
  if (v == null) return todayDefault ? mediaStore(call).today() : null;
  if (v == 'unknown') return null;
  if (!(partial ? isMediaPartialDate(v) : isMediaCivilDate(v))) {
    throw _invalid(
      name,
      '--$name must be ${partial ? 'YYYY, YYYY-MM or YYYY-MM-DD' : 'YYYY-MM-DD'} (or "unknown").',
    );
  }
  return v;
}

int? _minutesArg(AgentCall call) {
  final v = call.string('hours');
  if (v == null || v == 'unknown') return null;
  final h = double.tryParse(v);
  if (h == null || h < 0) throw _invalid('hours', '--hours must be a number.');
  return (h * 60).round();
}

List<String> _slotIds(AgentCall call) => [
  for (final s in call.strings('slot')) resolveSlot(call, s).id,
];

Future<List<MediaRecord>> _apply(
  AgentCall call,
  List<MediaChange> Function(MediaState state) plan, {
  bool Function()? guard,
  Map<String, dynamic>? provenance,
}) async {
  try {
    return await mediaStore(call).apply(
      plan,
      canCommit: guard ?? call.commitGuard(() => true),
      provenance: provenance,
    );
  } on MediaInputFailure catch (e) {
    throw AgentFailure('validation', e.message);
  }
}

const _entryArg = AgentArg(
  'entry',
  'string',
  'Entry ID, unique 8+ character prefix or exact title.',
  required: true,
  positional: true,
);
const _listArg = AgentArg(
  'list',
  'string',
  'List ID, unique prefix or exact name.',
  required: true,
  positional: true,
);
const _forArg = AgentArg(
  'for',
  'string',
  'Person name or ID (default: the person this profile opens as).',
);
const _ifRev = AgentArg(
  'if-rev',
  'string',
  'Write only if the entry still has this rev.',
);
const _setArg = AgentArg(
  'set',
  'string',
  'Layer field as field=JSON: target, released (YYYY[-MM[-DD]]), '
      'genres/developers/publishers/platforms (JSON lists), hltbMainHours, '
      'hltb100Hours, metacritic, lastPlayed, playHours, objectives '
      '({"open":N,"label":"…"}), episodes, cover ({"provider","id"}), '
      'gameType, ids.<catalogue>, watches.<person>/<YYYY-MM-DD or undated>'
      '[/s1e3]=true (one watch; from a person also false: not that watch). '
      'Of a game, a source that sets a watch says whose play its lastPlayed '
      'and playHours are; by hand, playHours.<person> sets one person\'s.',
  repeated: true,
);
const _whoArgs = [
  AgentArg(
    'who',
    'string',
    'People who play (default: the person); repeat.',
    repeated: true,
  ),
  AgentArg(
    'watcher',
    'string',
    'Household people who watch; repeat.',
    repeated: true,
  ),
  AgentArg('with', 'string', 'People outside the household (free text).'),
];
const _platformArg = AgentArg(
  'platform',
  'string',
  'Platform: igdb:<id>, or an IGDB platform name, short label, abbreviation '
      'or alias that matches one platform (`media platforms` lists them); '
      'empty clears.',
);

/// A platform IGDB lacks, stored as text (no IGDB id).
const _platformTextArg = AgentArg(
  'platform-text',
  'string',
  'A platform IGDB lacks, stored as typed (no IGDB id).',
);

const _platformArgs = [_platformArg, _platformTextArg];

/// `--platform` / `--platform-text` (design/media.md §2): null when neither
/// is given; name null = clear. `--platform` resolves to exactly one IGDB
/// platform or is refused with the nearest ones.
({String? name, String? igdb})? platformArg(AgentCall call) {
  final picked = call.string('platform');
  final typed = call.string('platform-text');
  if (picked != null && typed != null) {
    throw _invalid('platform', 'Give --platform or --platform-text, not both.');
  }
  if (typed != null) {
    final t = typed.trim();
    return (name: t.isEmpty ? null : t, igdb: null);
  }
  if (picked == null) return null;
  if (picked.trim().isEmpty) return (name: null, igdb: null);
  switch (MediaPlatforms.resolve(picked)) {
    case MediaPlatformFound(:final platform):
      return (name: platform.name, igdb: platform.key);
    case MediaPlatformAmbiguous(:final candidates):
      throw AgentFailure(
        'validation',
        '"$picked" matches several platforms: '
            '${[for (final c in candidates.take(5)) '${c.name} (igdb:${c.id})'].join(', ')}.',
        details: {
          'field': 'platform',
          'error': 'ambiguous',
          'candidates': [for (final c in candidates.take(5)) _platformJson(c)],
        },
      );
    case MediaPlatformUnknown(:final nearest):
      throw AgentFailure(
        'validation',
        'No IGDB platform is "$picked"'
            '${nearest.isEmpty ? '' : '; nearest: ${[for (final c in nearest) '${c.name} (igdb:${c.id})'].join(', ')}'}. '
            'Use --platform-text for one IGDB lacks.',
        details: {
          'field': 'platform',
          'error': 'unknown',
          'candidates': [for (final c in nearest) _platformJson(c)],
        },
      );
  }
}

Map<String, Object?> _platformJson(MediaPlatform p) => {
  'id': 'igdb:${p.id}',
  'name': p.name,
  'short': p.short,
  'abbreviation': ?p.abbreviation,
};

/// Why that platform (design/media.md §2 playthrough `platformReason`).
const _platformReasonArg = AgentArg(
  'platform-reason',
  'string',
  'Why this platform, e.g. "the PC port lacks the DLC" (empty clears).',
);

const _slotArg = AgentArg(
  'slot',
  'string',
  'Slot tag (name or ID); repeat.',
  repeated: true,
);
const _queueArg0 = AgentArg(
  'queue',
  'string',
  'Solo or Together.',
  choices: mediaQueues,
);

List<AgentCommand> mediaCommands() => [
  ..._readCommands(),
  ..._entryCommands(),
  ..._playCommands(),
  ..._queueCommands(),
  ..._listCommands(),
  ..._sourceCommands(),
];

List<String> _rowsText(
  MediaState state,
  Iterable<MediaProgressRow> rows,
  String person,
) => [
  for (final r in rows)
    '  ${entryLine(state, r.entry, person: person, run: r.playthrough)}'
        '${r.playthrough.slots.isEmpty ? '' : ' · ${[for (final s in state.slots)
                if (r.playthrough.slots.contains(s.id)) state.view(person).slotLabel(s, entry: r.entry)].join(', ')}'}',
];

Map<String, Object?> _progressRowJson(
  MediaState state,
  MediaProgressRow r,
  String person,
  Map<String, String> names,
) => {
  ...entryJson(state, r.entry, person: person, names: names),
  // The row's own run (a game with a solo and a together run has a row for
  // each).
  'state': r.playthrough.state,
  'goal': r.playthrough.goal,
  'slots': [
    for (final s in state.slots)
      if (r.playthrough.slots.contains(s.id)) s.name,
  ],
  'playthrough': playthroughJson(r.playthrough, names),
  'activity': r.activity,
};

String _groupTitle(
  MediaProgressGroup g,
  String person,
  Map<String, String> names,
) => g.title(person, (o) => _name(names, o));

Map<String, Object?> _backlogRowJson(
  MediaState state,
  MediaBacklogRow r,
  String person,
  Map<String, String> names,
) => {
  'target': r.row.target,
  'kind': r.row.kind,
  'position': r.row.position,
  'saved': r.row.saved,
  'since': ?r.row.since,
  if (r.entry != null)
    'entry': entryJson(state, r.entry!, person: person, names: names),
  if (r.run != null) 'run': runJson(state, r.run!),
};

String _backlogLine(MediaState state, MediaBacklogRow r, String person) {
  if (r.run != null) {
    final p = state.runProgress(r.run!);
    return '${shortId(r.run!.id)} ≡ ${r.run!.list.name}'
        '${r.run!.goal == null ? '' : ' · ${r.run!.goal}'}'
        ' · ${mediaRunLine(p, show: state.runShow(r.run!), list: r.run!.list.name)}';
  }
  final e = r.entry;
  if (e == null) return '${shortId(r.row.target)} (missing)';
  return '${entryLine(state, e, person: person)}${r.row.saved ? ' · saved for watching' : ''}';
}

List<AgentCommand> _readCommands() => [
  AgentCommand(
    'media inprogress',
    'In progress for one person: company groups (Ongoing games with open objectives included), open slots with a suggestion.',
    CommandKind.read,
    const [_forArg],
    (call) async {
      final state = mediaState(call);
      final person = mediaPerson(call);
      final names = _names(call);
      final view = state.view(person);
      return AgentResult.lazy(
        {
          'person': person,
          'groups': [
            for (final g in view.inProgress)
              {
                'company': g.company.name,
                'title': _groupTitle(g, person, names),
                'others': g.others,
                'rows': [
                  for (final r in g.rows)
                    _progressRowJson(state, r, person, names),
                ],
              },
          ],
          'openSlots': [
            for (final s in view.openSlots)
              {
                'slot': s.slot.id,
                'name': s.slot.name,
                'series': view.slotSeries(s.slot)?.name,
                if (s.slot.list != null) 'follows': s.slot.list,
                'candidate': s.candidate == null
                    ? null
                    : entryJson(
                        state,
                        s.candidate!,
                        person: person,
                        names: names,
                      ),
                'run': s.run?.id,
              },
          ],
        },
        () => [
          if (view.inProgress.isEmpty && view.openSlots.isEmpty)
            'Nothing in progress.',
          // Empty slots end the Solo group, as in the app.
          for (final g in [
            if (view.openSlots.isNotEmpty &&
                view.inProgress.firstOrNull?.company != MediaCompany.solo)
              const MediaProgressGroup(MediaCompany.solo, [], []),
            ...view.inProgress,
          ]) ...[
            _groupTitle(g, person, names),
            ..._rowsText(state, g.rows, person),
            // Slots hold games: under films alone (`Just me`) they get the
            // app's own Solo heading.
            if (g.company == MediaCompany.solo &&
                g.watchOnly &&
                view.openSlots.isNotEmpty)
              mediaCompanyLabel(MediaCompany.solo, const []),
            if (g.company == MediaCompany.solo)
              for (final s in view.openSlots)
                '${mediaOpenSlotTitle(view.slotLabel(s.slot))} · next: '
                    '${s.candidate?.title ?? 'none'}'
                    '${s.run == null || view.slotSeries(s.slot) != null ? '' : ' (${s.run!.list.name})'}',
          ],
        ].join('\n'),
      );
    },
  ),
  AgentCommand(
    'media ongoing',
    'Ongoing games (no finish line) with no open objectives.',
    CommandKind.read,
    const [_forArg],
    (call) async {
      final state = mediaState(call);
      final person = mediaPerson(call);
      final names = _names(call);
      final rows = state.view(person).ongoing;
      return AgentResult.lazy(
        {
          'person': person,
          'rows': [
            for (final r in rows) _progressRowJson(state, r, person, names),
          ],
        },
        () => rows.isEmpty
            ? 'Nothing ongoing.'
            : _rowsText(state, rows, person).join('\n'),
      );
    },
  ),
  AgentCommand(
    'media backlog',
    'One queue of one person, top first: entries and runs (hidden rows omitted).',
    CommandKind.read,
    const [_forArg, _queueArg0],
    (call) async {
      final state = mediaState(call);
      final person = mediaPerson(call);
      final names = _names(call);
      final queue = _queueArg(call) ?? 'Solo';
      final page = Page.of(
        state.view(person).backlog(queue),
        limit: call.integer('limit'),
        cursor: call.string('cursor'),
        query: 'media backlog $person $queue',
      );
      return AgentResult.lazy(
        {
          'person': person,
          'queue': queue,
          'total': page.total,
          'rows': [
            for (final r in page.rows) _backlogRowJson(state, r, person, names),
          ],
          'next': page.next,
        },
        () => capText(
          [for (final r in page.rows) _backlogLine(state, r, person)],
          header: '$queue · ${page.total}',
          page: page,
        ),
        nextAfter: page.after,
      );
    },
    paged: true,
  ),
  AgentCommand(
    'media finished',
    'Finished playthroughs of one person, newest first; --dropped for the dropped ones.',
    CommandKind.read,
    const [
      _forArg,
      AgentArg('dropped', 'boolean', 'Dropped playthroughs instead.'),
    ],
    (call) async {
      final state = mediaState(call);
      final person = mediaPerson(call);
      final names = _names(call);
      final view = state.view(person);
      final rows = call.flag('dropped') ? view.dropped : view.finished;
      final page = Page.of(
        rows,
        limit: call.integer('limit'),
        cursor: call.string('cursor'),
        query: 'media finished $person ${call.flag('dropped')}',
      );
      return AgentResult.lazy(
        {
          'person': person,
          'total': page.total,
          'rows': [
            for (final r in page.rows)
              {
                'entry': r.entry.id,
                'title': r.entry.title,
                'playthrough': playthroughJson(r.playthrough, names),
              },
          ],
          'next': page.next,
        },
        () => capText(
          [
            for (final r in page.rows)
              '${shortId(r.entry.id)} ${r.playthrough.finished ?? '?'} ${r.entry.title}'
                  '${r.playthrough.verdict == null ? '' : ' · ${r.playthrough.verdict}'}',
          ],
          header:
              '${call.flag('dropped') ? 'Dropped' : 'Finished'} · ${page.total}',
          page: page,
        ),
        nextAfter: page.after,
      );
    },
    paged: true,
  ),
  AgentCommand(
    'media show',
    'One entry: both layers by source, playthroughs, add-ons, lists, notes, ownership, source records.',
    CommandKind.read,
    const [_entryArg, _forArg],
    (call) async {
      final state = mediaState(call);
      final e = resolveEntry(call, call.require('entry'));
      final person = call.string('for') != null || call.ws.settings.user != null
          ? mediaPerson(call)
          : null;
      final names = _names(call);
      return AgentResult.lazy(
        entryJson(state, e, person: person, names: names, full: true),
        () => [
          entryLine(state, e, person: person),
          'id ${e.id} · rev ${entryRev(e)} · ${e.type}',
          for (final p in e.playthroughs) ...[
            '  ${p.state} · ${[for (final w in p.who) _name(names, w)].join(' + ')}'
                '${p.watchers.isEmpty ? '' : ' (watching: ${[for (final w in p.watchers) _name(names, w)].join(', ')})'}'
                '${p.withText == null ? '' : ' with ${p.withText}'}'
                '${p.state == 'planned' && p.plannedOn != null ? ' · since ${p.plannedOn}' : ' · ${p.started ?? '?'} → ${p.finished ?? '…'}'}'
                '${p.goal == null ? '' : ' · goal ${p.goal}'}'
                '${p.platformLabel == null ? '' : ' · on ${p.platformLabel}'}'
                '${p.minutes == null ? '' : ' · ${_hoursText(p.minutes)} h'}'
                '${p.verdict == null ? '' : ' · ${p.verdict}'}',
            if (p.notes.isNotEmpty)
              '    notes: ${p.notes.replaceAll('\n', '\n    ')}',
          ],
          if (state.gameOfAddon(e) case final game?)
            '  add-on of ${game.title}',
          for (final a in e.offeredAddons(state.today))
            '  add-on ${a.name}: ${[e.addonDecisions[a.id] ?? 'not decided', ?_ownedText(state.addonEntry(e, a), names)].join(' · ')}',
          for (final a in state.addonsOf[e.id] ?? const <MediaEntry>[])
            if (!e
                .offeredAddons(state.today)
                .any((o) => state.addonEntry(e, o)?.id == a.id))
              '  add-on ${[a.title, ?_ownedText(a, names)].join(' · ')}',
          if (e.notesText.isNotEmpty) 'Notes:\n${e.notesText}',
        ].join('\n'),
      );
    },
  ),
  AgentCommand(
    'media search',
    'Entries matching title, part-of, notes (their playthroughs\' too) or developer.',
    CommandKind.read,
    [
      const AgentArg(
        'query',
        'string',
        'Search text (empty: all).',
        positional: true,
      ),
      const AgentArg('type', 'string', 'Only this type.', choices: mediaTypes),
      const AgentArg('max', 'integer', 'Maximum rows (default 50).'),
      _forArg,
    ],
    (call) async {
      final state = mediaState(call);
      final person = call.string('for') != null || call.ws.settings.user != null
          ? mediaPerson(call)
          : null;
      final all = state.search(
        call.string('query') ?? '',
        type: call.string('type'),
      );
      final shown = all.take(call.integer('max') ?? 50).toList();
      final names = _names(call);
      return AgentResult.lazy(
        {
          'total': all.length,
          'entries': [
            for (final e in shown)
              entryJson(state, e, person: person, names: names),
          ],
        },
        () => [
          for (final e in shown) entryLine(state, e, person: person),
          if (all.length > shown.length) '… ${all.length - shown.length} more',
        ].join('\n'),
      );
    },
  ),
  AgentCommand(
    'media lists',
    'Lists with progress for one person and Next.',
    CommandKind.read,
    const [_forArg],
    (call) async {
      final state = mediaState(call);
      final person = call.string('for') != null || call.ws.settings.user != null
          ? mediaPerson(call)
          : null;
      final page = Page.of(
        state.lists,
        limit: call.integer('limit'),
        cursor: call.string('cursor'),
        query: 'media lists',
      );
      return AgentResult.lazy(
        {
          'total': page.total,
          'lists': [for (final l in page.rows) listJson(state, l, person)],
          'next': page.next,
        },
        () => capText(
          [
            for (final l in page.rows)
              () {
                final j = listJson(state, l, person);
                final next = j['nextEntry'] as Map?;
                return '${shortId(l.id)} ${l.name} (${l.kind})'
                    '${j['done'] == null ? ' · ${l.members.length}' : ' · ${j['done']} of ${l.members.length} done'}'
                    '${next == null ? '' : ' · Next: ${next['title']}'}';
              }(),
          ],
          header: 'Lists · ${page.total}',
          page: page,
        ),
        nextAfter: page.after,
      );
    },
    paged: true,
  ),
  AgentCommand(
    'media list',
    'One list in order: members, Next, excluded, hidden by filter, runs.',
    CommandKind.read,
    const [
      _listArg,
      _forArg,
      AgentArg(
        'full',
        'boolean',
        'Each member in full, as `media show` gives it (ids, both layers, notes, playthroughs): one read for an export.',
      ),
    ],
    (call) async {
      final state = mediaState(call);
      final l = resolveList(call, call.require('list'));
      final person = call.string('for') != null || call.ws.settings.user != null
          ? mediaPerson(call)
          : null;
      final names = _names(call);
      final next = person == null ? null : state.listProgress(l, person).next;
      // Members page like any agent list; the excluded group is small and
      // comes on every page.
      final page = Page.of(
        l.members,
        limit: call.integer('limit'),
        cursor: call.string('cursor'),
        query: 'media list ${l.id}',
      );
      final full = call.flag('full');
      Map<String, Object?> member(MediaMember m) => {
        ...entryJson(state, m.entry, person: person, names: names, full: full),
        'isNext': next?.id == m.entry.id,
        'manualPosition': m.manualPosition,
        'automatic': m.automatic,
        'addon': m.addon,
        if (l.shared)
          'progress': {
            for (final o in l.owners)
              _name(names, o): state.doneFor(m.entry, o)
                  ? 'done'
                  : m.entry.watched[o],
          },
      };
      return AgentResult.lazy(
        {
          ...listJson(state, l, person),
          'notes': l.notes,
          'members': [for (final m in page.rows) member(m)],
          'excluded': [for (final m in l.excluded) member(m)],
          'hiddenByFilter': [
            for (final m in l.hidden)
              {'id': m.entry.id, 'title': m.entry.title},
          ],
          'runDetails': [for (final r in state.runsOf(l.id)) runJson(state, r)],
          'next': page.next,
        },
        () {
          final leading = [
            if (l.notes.isNotEmpty) l.notes,
            if (l.excluded.isNotEmpty)
              'Excluded (listed last): ${l.excluded.map((m) => m.entry.title).join('; ')}',
          ];
          return capText(
            [
              ...leading,
              for (final m in page.rows)
                '${next?.id == m.entry.id ? '→' : ' '}${m.addon ? '  ' : ''} ${entryLine(state, m.entry, person: person)}',
            ],
            header: '${l.name} (${l.kind}) · ${l.members.length}',
            page: page,
            leading: leading.length,
          );
        },
        nextAfter: page.after,
        rowsField: 'members',
      );
    },
    paged: true,
  ),
  AgentCommand(
    'media sources',
    'Source records (outside sources that write the automatic layer) and which settings are set (never their values).',
    CommandKind.read,
    const [],
    (call) async {
      final state = mediaState(call);
      final sources = state.sources.values.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      return AgentResult.lazy(
        {
          'sources': [for (final s in sources) s.toJson()],
          'settings': {
            for (final n in mediaSettings) n: state.setting(n) != null,
          },
        },
        () => [
          for (final s in sources)
            '${s.key} · ${s.name}${s.status == null ? '' : ' · ${s.status}'}'
                '${s.lastRun == null ? '' : ' · last run ${s.lastRun}'}',
          for (final n in mediaSettings)
            '$n: ${state.setting(n) == null ? 'not set' : 'set'}',
        ].join('\n'),
      );
    },
  ),
];

/// The entry ID `--addon-of` names; null when not given or empty (none).
String? _addonOfArg(AgentCall call) {
  final game = call.string('addon-of')?.trim() ?? '';
  return game.isEmpty ? null : resolveEntry(call, game).id;
}

/// `owned on Xbox 360 (Dana)`; null without a copy.
String? _ownedText(MediaEntry? e, Map<String, String> names) {
  if (e == null || e.ownedCopies.isEmpty) return null;
  final copies = {
    for (final o in e.ownedCopies)
      [
        o.platformLabel,
        if (o.person case final p?) '(${_name(names, p)})',
      ].join(' '),
  };
  return 'owned on ${copies.join(', ')}';
}

List<AgentCommand> _entryCommands() => [
  AgentCommand(
    'media add',
    'Add an entry; by default it goes to the top of the person\'s Solo queue.',
    CommandKind.write,
    [
      const AgentArg(
        'title',
        'string',
        'Title.',
        required: true,
        positional: true,
      ),
      const AgentArg(
        'type',
        'string',
        'Type (default Game).',
        choices: mediaTypes,
      ),
      const AgentArg('part-of', 'string', 'Groups consecutive list rows.'),
      const AgentArg(
        'addon-of',
        'string',
        'The game this is DLC or an add-on of (ID, prefix or exact title); it then gets no queue row unless --queue says so.',
      ),
      const AgentArg('added', 'string', 'Date added (default today).'),
      _forArg,
      const AgentArg(
        'queue',
        'string',
        'Queue to add it to (default Solo, for an add-on none; none: no queue row).',
        choices: ['Solo', 'Together', 'none'],
      ),
      const AgentArg('bottom', 'boolean', 'Add at the bottom of the queue.'),
      const AgentArg('list', 'string', 'Add to this list.', repeated: true),
      _setArg,
      const AgentArg(
        'request-id',
        'string',
        'UUID making a retried add a no-op.',
      ),
    ],
    (call) async {
      final request = call.string('request-id');
      if (request != null && !Uuid.isValidUUID(fromString: request)) {
        throw _invalid('request-id', '--request-id must be a UUID.');
      }
      final manual = _layerSets(call, manual: true);
      final game = _addonOfArg(call);
      // An add-on with a catalogue id gets the entry the app's Include
      // would make, so the two are one.
      final link = game == null
          ? null
          : (manual['ids'] as Map?)?['igdb'] as String?;
      if (link != null) {
        final have = mediaState(call).byCatalog('igdb', link);
        if (have != null) {
          throw AgentFailure(
            'validation',
            '${have.title} (${have.id}) already has that IGDB id; use `media edit --addon-of`.',
          );
        }
      }
      final id = link != null
          ? mediaCatalogEntryId('igdb', link)
          : request == null
          ? newMediaId()
          : const Uuid().v5(request, 'media-entry');
      final lists = [
        for (final l in call.strings('list')) resolveList(call, l),
      ];
      final added = _date(call, 'added', todayDefault: true);
      final queueName = call.string('queue');
      final queue = queueName == 'none' || queueName == null && game != null
          ? null
          : (_queueArg(call) ?? 'Solo');
      final person = queue == null ? null : mediaPerson(call);
      final before = ownHead(call);
      await _apply(call, (state) {
        if (state.entries[id] case final have?
            when link == null || !have.deleted) {
          return const [];
        }
        if (game != null) checkAddonOf(state, id, game);
        return [
          if (state.entries.containsKey(id))
            MediaChange('entry.edit', id, {
              'values': {'deleted': false},
            }),
          addEntryChange(
            id: id,
            title: call.require('title'),
            type: call.string('type') ?? 'Game',
            partOf: call.string('part-of'),
            added: added,
            addonOf: game,
          ),
          if (manual.isNotEmpty)
            MediaChange('entry.edit', id, {'manual': manual}),
          for (final l in lists)
            listChange(
              l.id,
              members: [
                {'entry': id, 'in': true},
              ],
            ),
          if (queue != null)
            queueAddChange(
              state,
              person!,
              queue,
              id,
              kind: 'entry',
              bottom: call.flag('bottom'),
              household: _household(call),
            ),
        ];
      });
      return mediaWriteResult(call, before, 'Added ${call.require('title')}.', [
        id,
        for (final l in lists) l.id,
        if (queue != null) _queueId(call, person!, queue),
      ]);
    },
  ),
  AgentCommand(
    'media edit',
    'Edit an entry: base fields, manual layer (--set / --use-auto), version pick, "Counts for".',
    CommandKind.write,
    [
      _entryArg,
      const AgentArg('title', 'string', 'New title.'),
      const AgentArg('type', 'string', 'Type.', choices: mediaTypes),
      const AgentArg('part-of', 'string', 'Part of (empty clears).'),
      const AgentArg(
        'addon-of',
        'string',
        'The game this is DLC or an add-on of (ID, prefix or exact title; empty: none).',
      ),
      const AgentArg('added', 'string', 'Date added, YYYY-MM-DD or unknown.'),
      _setArg,
      const AgentArg(
        'use-auto',
        'string',
        'Remove the manual value of this field (ids.<key> / watches.<person>/<day>[/s1e3] / playHours.<person> for one key).',
        repeated: true,
      ),
      const AgentArg(
        'version',
        'string',
        'Version pick: a catalogue id from `versions`, or "none".',
      ),
      const AgentArg(
        'counts-for',
        'boolean',
        'A remake counts as done for the game it remakes.',
      ),
      const AgentArg('delete', 'boolean', 'Delete the entry.'),
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final manual = _layerSets(call, manual: true);
      final version = call.string('version');
      if (version != null) {
        if (version != 'none' && !e.versions.any((v) => v.id == version)) {
          throw _invalid('version', 'No version $version of ${e.title}.');
        }
        manual['version'] = version == 'none' ? null : version;
      }
      if (call.args['counts-for'] != null) {
        manual['countsFor'] = call.flag('counts-for') ? true : null;
      }
      final useAuto = [
        for (final f in call.strings('use-auto'))
          f.startsWith('watches.')
              ? 'watches.${_personKey(call, 'watches', f.substring(8))}'
              : f.startsWith('playHours.')
              ? 'personMinutes.${resolvePerson(call, f.substring(10))}'
              : f,
      ];
      // Clearing a choice-only field (version, countsFor) is a use-auto.
      for (final f in ['version', 'countsFor']) {
        if (manual.containsKey(f) && manual[f] == null) {
          manual.remove(f);
          useAuto.add(f);
        }
      }
      final partOf = call.string('part-of');
      final values = <String, Object?>{
        if (call.string('title') != null) 'title': call.string('title')!.trim(),
        if (call.string('type') != null) 'type': call.string('type'),
        if (partOf != null) 'partOf': partOf.isEmpty ? null : partOf,
        if (call.string('addon-of') != null) 'addonOf': _addonOfArg(call),
        if (call.string('added') != null) 'added': _date(call, 'added'),
        if (call.flag('delete')) 'deleted': true,
      };
      for (final x in values.entries) {
        try {
          validateMediaBaseField(x.key, x.value);
        } on FormatException catch (error) {
          throw AgentFailure('validation', error.message);
        }
      }
      final before = ownHead(call);
      await _apply(call, (state) {
        if (values['addonOf'] case final String game) {
          checkAddonOf(state, e.id, game);
        }
        final change = editEntryChange(
          state,
          e.id,
          values: values,
          manual: manual,
          useAuto: useAuto,
        );
        return [?change];
      }, guard: guard);
      return mediaWriteResult(call, before, 'Edited ${e.title}.', [e.id]);
    },
    destructive: true,
  ),
  AgentCommand(
    'media addon',
    'Decide add-ons of a game: include, skip or undecide (one action); --leave-off skips every undecided one.',
    CommandKind.write,
    [
      _entryArg,
      const AgentArg(
        'decide',
        'string',
        'Add-on catalogue id or exact name = included|skipped|undecided; repeat.',
        repeated: true,
      ),
      const AgentArg(
        'leave-off',
        'boolean',
        'Skip every add-on not decided yet.',
      ),
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final today = mediaState(call).today;
      final decisions = <String, String?>{};
      for (final raw in call.strings('decide')) {
        final eq = raw.lastIndexOf('=');
        final what = eq < 0 ? '' : raw.substring(eq + 1);
        if (!const {'included', 'skipped', 'undecided'}.contains(what)) {
          throw _invalid(
            'decide',
            'Use --decide <add-on>=included|skipped|undecided.',
          );
        }
        final key = raw.substring(0, eq);
        final item = e
            .offeredAddons(today)
            .where(
              (a) => a.id == key || a.name.toLowerCase() == key.toLowerCase(),
            );
        if (item.length != 1) {
          throw AgentFailure(
            'not_found',
            'No single add-on "$key" of ${e.title}.',
          );
        }
        decisions[item.single.id] = what == 'undecided' ? null : what;
      }
      if (decisions.isEmpty && !call.flag('leave-off')) {
        throw const AgentFailure('validation', 'Give --decide or --leave-off.');
      }
      final before = ownHead(call);
      await _apply(call, (state) {
        final out = addonDecisionChanges(state, e.id, decisions);
        if (call.flag('leave-off')) {
          final rest = state
              .undecidedAddons(e)
              .where((a) => !decisions.containsKey(a.id));
          if (rest.isNotEmpty) {
            final skip = editEntryChange(
              state,
              e.id,
              addons: {...decisions, for (final a in rest) a.id: 'skipped'},
            );
            out.removeWhere(
              (c) => c.family == 'entry.edit' && c.subject == e.id,
            );
            if (skip != null) out.insert(0, skip);
          }
        }
        return out;
      }, guard: guard);
      return mediaWriteResult(call, before, 'Add-ons of ${e.title} decided.', [
        e.id,
        for (final a in mediaState(call).addonsOf[e.id] ?? const <MediaEntry>[])
          a.id,
      ]);
    },
  ),
  AgentCommand(
    'media played',
    'Played today (or --date): a manual last-played date; of a game, the person\'s own.',
    CommandKind.write,
    [
      _entryArg,
      _forArg,
      const AgentArg('date', 'string', 'Date (default today).'),
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final date = _date(call, 'date', todayDefault: true)!;
      final before = ownHead(call);
      final person = call.string('for') != null || call.ws.settings.user != null
          ? mediaPerson(call)
          : null;
      await _apply(
        call,
        (state) => [?playedTodayChange(state, e.id, date, person: person)],
      );
      return mediaWriteResult(call, before, '${e.title} played $date.', [e.id]);
    },
  ),
  AgentCommand(
    'media notes get',
    'The notes of an entry, of one playthrough of it, or of a list: each one undated Markdown field.',
    CommandKind.read,
    [
      const AgentArg(
        'entry',
        'string',
        'Entry ID, unique 8+ character prefix or exact title.',
        positional: true,
      ),
      const AgentArg('list', 'string', 'A list instead (ID, prefix or name).'),
      _notesPlaythroughArg,
    ],
    (call) async {
      final (subject, title, text, playthrough) = _notesTarget(call);
      return AgentResult(
        {
          'subject': subject,
          'playthrough': ?playthrough,
          'title': title,
          'notes': text,
        },
        text.isEmpty
            ? '${_notesOwner(title, playthrough)} has no notes.'
            : text,
      );
    },
  ),
  AgentCommand(
    'media notes set',
    'Set the notes of an entry (a checklist for the game), of one playthrough '
        'of it (where that run stands) or of a list (Markdown, up to 20,000 characters). '
        'Edits made meanwhile elsewhere are merged, as with task notes.',
    CommandKind.write,
    [
      const AgentArg(
        'entry',
        'string',
        'Entry ID, unique 8+ character prefix or exact title.',
        positional: true,
      ),
      const AgentArg('list', 'string', 'A list instead (ID, prefix or name).'),
      _notesPlaythroughArg,
      const AgentArg('text', 'string', 'The whole notes text (replaces).'),
      const AgentArg(
        'append',
        'string',
        'Text added at the end, after a blank line.',
      ),
    ],
    (call) async {
      final text = call.string('text'), append = call.string('append');
      if ((text == null) == (append == null)) {
        throw const AgentFailure('validation', 'Give --text or --append.');
      }
      final (subject, title, _, playthrough) = _notesTarget(call);
      final list = call.string('list') != null;
      final engine = mediaStore(call).textEngine;
      final before = ownHead(call);
      await _apply(call, (state) {
        final base = list
            ? MediaNotesBase.list(state, subject)
            : playthrough != null
            ? MediaNotesBase.ofPlaythrough(state, subject, playthrough)
            : MediaNotesBase.entry(state, subject);
        final next =
            text ??
            [
              base.text.trimRight(),
              append!.trim(),
            ].where((t) => t.isNotEmpty).join('\n\n');
        return mediaNotesChanges(engine, base, next, list: list);
      });
      return mediaWriteResult(
        call,
        before,
        'Notes set on ${_notesOwner(title, playthrough)}.',
        [subject],
        extra: {'playthrough': ?playthrough},
      );
    },
    destructive: true,
  ),
  AgentCommand(
    'media owned',
    'Add, change or delete an owned copy (platform, physical/digital, whose); with --addon a new copy of one of the game\'s add-ons, which gets its own entry when it has none. '
        'A new copy is the --owner\'s, else --shared, else the profile\'s '
        'person\'s (shared when the profile opens as no one).',
    CommandKind.write,
    [
      _entryArg,
      ..._platformArgs,
      // Not --format: that's the global output option (cli.dart).
      const AgentArg(
        'copy-format',
        'string',
        'Physical or digital.',
        choices: mediaOwnedFormats,
      ),
      const AgentArg(
        'via',
        'string',
        'Where it came from (store, subscription).',
      ),
      const AgentArg(
        'id',
        'string',
        'Existing copy ID or prefix (omit to add).',
      ),
      const AgentArg(
        'owner',
        'string',
        'Whose copy it is (a person); see --shared.',
      ),
      const AgentArg(
        'shared',
        'boolean',
        'The copy is the household\'s, no one person\'s.',
      ),
      const AgentArg('delete', 'boolean', 'Delete the copy.'),
      const AgentArg(
        'addon',
        'string',
        'A new copy of this add-on of the game instead: its catalogue id or name, any name for one the catalogue lacks.',
      ),
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final existing = call.string('id');
      if (call.string('owner') != null && call.flag('shared')) {
        throw const AgentFailure(
          'validation',
          'Give --owner or --shared, not both.',
        );
      }
      // Whose copy: given, else (a new copy) the profile's person.
      final profilePerson = call.ws.settings.user;
      final String? owner = call.string('owner') != null
          ? resolvePerson(call, call.string('owner')!)
          : call.flag('shared') || existing != null || profilePerson == null
          ? null
          : resolvePerson(call, profilePerson);
      final setOwner =
          call.string('owner') != null ||
          call.flag('shared') ||
          (existing == null && owner != null);
      final id = existing == null
          ? newMediaId()
          : resolveId(existing, e.owned.map((o) => o.id), 'copy');
      final platform = platformArg(call);
      if (existing == null && platform?.name == null ||
          platform != null && platform.name == null) {
        throw const AgentFailure(
          'validation',
          'A copy needs --platform (or --platform-text).',
        );
      }
      final fields = <String, Object?>{
        'id': id,
        if (platform != null) 'platform': platform.name,
        'platformIgdb': ?platform?.igdb,
        if (call.string('copy-format') != null || existing == null)
          'format': call.string('copy-format') ?? 'unknown',
        // An empty store is no store (null), as the app's Store field saves.
        if (call.string('via') != null || existing == null)
          'via': (call.string('via') ?? '').trim().isEmpty
              ? null
              : call.string('via')!.trim(),
        // Written only when set or changed (an older rc.6-less reader
        // refuses the key; design/media.md §2).
        if (setOwner) 'person': owner,
        if (call.flag('delete')) 'deleted': true,
      };
      final addon = call.string('addon')?.trim();
      if (addon != null && (addon.isEmpty || existing != null)) {
        throw const AgentFailure(
          'validation',
          '--addon names an add-on for a new copy.',
        );
      }
      final before = ownHead(call);
      final newId = newMediaId();
      var changed = e.id;
      await _apply(call, (state) {
        if (addon == null) return [ownedChange(state, e.id, fields)];
        final out = ownedAddonChanges(state, e.id, addon, fields, newId: newId);
        changed = out.last.subject;
        return out;
      }, guard: guard);
      return mediaWriteResult(
        call,
        before,
        'Ownership changed on ${addon ?? e.title}.',
        [e.id, if (changed != e.id) changed],
        extra: {'owned': id},
      );
    },
    destructive: true,
  ),
];

List<AgentCommand> _playCommands() => [
  AgentCommand(
    'media start',
    'Start a run (or resume a planned one); one run per company can be going at once (a solo and a together run), the same company reuses the running one; no --who/--watcher/--with = solo (or the planned one); --ongoing for a game with no finish line.',
    CommandKind.write,
    [
      _entryArg,
      _forArg,
      ..._whoArgs,
      const AgentArg('goal', 'string', 'Goal: Credits, 100% or short text.'),
      const AgentArg(
        'date',
        'string',
        'Start date (default today; YYYY[-MM[-DD]] or unknown).',
      ),
      ..._platformArgs,
      _slotArg,
      const AgentArg('ongoing', 'boolean', 'No finish line (Ongoing).'),
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final person = mediaPerson(call);
      final who = _persons(call, 'who');
      final watchers = _persons(call, 'watcher');
      final slots = _slotIds(call);
      final date = _date(call, 'date', todayDefault: true, partial: true);
      final platform = platformArg(call);
      final before = ownHead(call);
      await _apply(
        call,
        (state) => startChanges(
          state,
          e.id,
          person: person,
          who: who.isEmpty ? null : who,
          watchers: watchers,
          withText: call.string('with'),
          goal: call.string('goal'),
          started: date,
          platform: platform?.name,
          platformIgdb: platform?.igdb,
          slots: slots,
          ongoing: call.flag('ongoing'),
        ),
        guard: guard,
      );
      return mediaWriteResult(call, before, 'Started ${e.title}.', [e.id]);
    },
  ),
  AgentCommand(
    'media finish',
    'Finish the person\'s playthrough; with none active, records a dated finished one.',
    CommandKind.write,
    [
      _entryArg,
      _forArg,
      const AgentArg(
        'date',
        'string',
        'Finish date (default today; YYYY[-MM[-DD]] or unknown).',
      ),
      const AgentArg(
        'level',
        'string',
        'Completion level.',
        choices: mediaLevels,
      ),
      const AgentArg('verdict', 'string', 'Verdict.', choices: mediaVerdicts),
      const AgentArg('hours', 'string', 'Hours played.'),
      ..._platformArgs,
      const AgentArg('playthrough', 'string', 'Playthrough ID or prefix.'),
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final person = mediaPerson(call);
      final play = call.string('playthrough');
      final playId = play == null
          ? null
          : resolveId(play, e.playthroughs.map((p) => p.id), 'playthrough');
      final date = _date(call, 'date', todayDefault: true, partial: true);
      final minutes = _minutesArg(call);
      final platform = platformArg(call);
      final before = ownHead(call);
      await _apply(
        call,
        (state) => finishChanges(
          state,
          e.id,
          person: person,
          date: date,
          level: call.string('level'),
          verdict: call.string('verdict'),
          minutes: minutes,
          platform: platform?.name,
          platformIgdb: platform?.igdb,
          playthroughId: playId,
        ),
        guard: guard,
      );
      return mediaWriteResult(call, before, 'Finished ${e.title}.', [e.id]);
    },
  ),
  AgentCommand(
    'media watched',
    'A film or episode watched (a finished viewing; finishes a planned one when everyone in that plan is in --who), '
        'or, with --episode, episodes of a show or season. Totals are worked '
        'out from the episodes; the last one also finishes the viewing. '
        'Films and shows have no Start (rc.8). Default: everyone in --who, '
        'else the person.',
    CommandKind.write,
    [
      _entryArg,
      _forArg,
      const AgentArg(
        'who',
        'string',
        'Who watched (default: the person); repeat.',
        repeated: true,
      ),
      const AgentArg(
        'episode',
        'string',
        'Show or season: s1e3, or s1e3-s1e8 within one season; repeat.',
        repeated: true,
      ),
      const AgentArg(
        'date',
        'string',
        'Date (default today), or "undated" for episodes whose day is not '
            'known.',
      ),
      const AgentArg(
        'not',
        'boolean',
        'With --episode: the person did not watch these (takes back every '
            'watch of them, a source\'s too).',
      ),
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final person = mediaPerson(call);
      final who = _persons(call, 'who');
      final undated = call.string('date') == mediaUndated;
      final date = undated
          ? null
          : _date(call, 'date', todayDefault: true, partial: true);
      final show = e.type == 'Show' || e.type == 'Season';
      final episodes = _episodeArgs(call.strings('episode'));
      final not = call.flag('not');
      void refuse(String message) => throw AgentFailure('validation', message);
      if (!mediaWatchType(e.type)) {
        refuse(
          'media watched is for films and shows; use media start/finish for '
          'a game or book.',
        );
      }
      if (show && episodes.isEmpty) {
        refuse(
          'A show or season needs --episode (s1e3, or s1e1-s1e8); to finish '
          'it whole use media finish.',
        );
      }
      if (!show && (episodes.isNotEmpty || not || undated)) {
        refuse('--episode, --not and undated are for a show or season.');
      }
      if (show && date != null && date.length != 10) {
        refuse('An episode\'s date is a full day, or "undated".');
      }
      final before = ownHead(call);
      await _apply(
        call,
        (state) => !show
            ? watchedChanges(
                state,
                e.id,
                person: person,
                who: who.isEmpty ? null : who,
                date: date,
              )
            : not
            ? unwatchChanges(
                state,
                e.id,
                people: who.isEmpty ? [person] : who,
                episodes: episodes,
              )
            : watchChanges(
                state,
                e.id,
                person: person,
                who: who.isEmpty ? null : who,
                episodes: episodes,
                day: date,
              ),
        guard: guard,
      );
      final what = !show
          ? e.title
          : '${e.title} ${[for (final x in call.strings('episode')) x.toUpperCase()].join(', ')}';
      return mediaWriteResult(
        call,
        before,
        not ? 'Not watched: $what.' : 'Watched $what.',
        [e.id],
      );
    },
  ),
  AgentCommand(
    'media drop',
    'Drop the person\'s active playthrough; its backlog row reappears. A season watched as part of its show drops the show.',
    CommandKind.write,
    [
      _entryArg,
      _forArg,
      const AgentArg('date', 'string', 'Date (default today).'),
      const AgentArg('playthrough', 'string', 'Playthrough ID or prefix.'),
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final person = mediaPerson(call);
      final play = call.string('playthrough');
      final playId = play == null
          ? null
          : resolveId(play, e.playthroughs.map((p) => p.id), 'playthrough');
      final date = _date(call, 'date', todayDefault: true, partial: true);
      final before = ownHead(call);
      var dropped = e;
      await _apply(call, (state) {
        final changes = dropChanges(
          state,
          e.id,
          person: person,
          date: date,
          playthroughId: playId,
          household: _household(call),
        );
        for (final c in changes) {
          if (c.value['playthrough'] case {'state': 'dropped'}) {
            dropped = state.entries[c.subject]!;
          }
        }
        return changes;
      }, guard: guard);
      return mediaWriteResult(call, before, 'Dropped ${dropped.title}.', [
        e.id,
        if (dropped.id != e.id) dropped.id,
        for (final q in mediaQueues) _queueId(call, person, q),
      ]);
    },
  ),
  AgentCommand(
    'media plan',
    'Plan the next playthrough (its company, goal, platform, slots); planning again edits it. Of a show or season it keeps today as the day it was planned: what they watch from then on counts for it. It changes no other count: see media run edit --since/--replay and media queue add.',
    CommandKind.write,
    [
      _entryArg,
      _forArg,
      ..._whoArgs,
      const AgentArg('goal', 'string', 'Goal: Credits, 100% or short text.'),
      _slotArg,
      ..._platformArgs,
      _platformReasonArg,
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final person = mediaPerson(call);
      final who = _persons(call, 'who');
      final watchers = _persons(call, 'watcher');
      final slots = _slotIds(call);
      final platform = platformArg(call);
      final before = ownHead(call);
      await _apply(
        call,
        (state) => [
          planChange(
            state,
            e.id,
            person: person,
            who: who.isEmpty ? null : who,
            watchers: watchers,
            withText: call.string('with'),
            goal: call.string('goal'),
            slots: slots,
            platform: platform == null ? null : (platform.name ?? ''),
            platformIgdb: platform?.igdb,
            platformReason: call.string('platform-reason'),
          ),
        ],
        guard: guard,
      );
      return mediaWriteResult(call, before, 'Planned ${e.title}.', [e.id]);
    },
  ),
  AgentCommand(
    'media goal',
    'Set a goal on an Ongoing game: it gets a finish line and moves to In progress.',
    CommandKind.write,
    [
      _entryArg,
      const AgentArg(
        'goal',
        'string',
        'Credits, 100% or short text.',
        required: true,
        positional: true,
      ),
      _forArg,
      const AgentArg(
        'playthrough',
        'string',
        'Playthrough ID or prefix (when several runs are going).',
      ),
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final person = mediaPerson(call);
      final play = call.string('playthrough');
      final playId = play == null
          ? null
          : resolveId(play, e.playthroughs.map((p) => p.id), 'playthrough');
      final before = ownHead(call);
      await _apply(
        call,
        (state) => [
          setGoalChange(
            state,
            e.id,
            person: person,
            goal: call.require('goal'),
            playthroughId: playId,
          ),
        ],
        guard: guard,
      );
      return mediaWriteResult(call, before, 'Goal set on ${e.title}.', [e.id]);
    },
  ),
  AgentCommand(
    'media playthrough edit',
    'Correct or add a playthrough (state, people, goal, dates, level, verdict, hours, platform, slots).',
    CommandKind.write,
    [
      _entryArg,
      const AgentArg(
        'playthrough',
        'string',
        'Playthrough ID or prefix, or "new".',
        required: true,
        positional: true,
      ),
      const AgentArg('state', 'string', 'State.', choices: mediaStates),
      ..._whoArgs,
      const AgentArg('goal', 'string', 'Goal (empty clears).'),
      const AgentArg(
        'started',
        'string',
        'Start date: YYYY[-MM[-DD]] (or unknown). Of a planned show or season '
            'the day it was planned: what they watch from then on counts.',
      ),
      const AgentArg(
        'finished',
        'string',
        'End date: YYYY[-MM[-DD]] (or unknown).',
      ),
      const AgentArg(
        'level',
        'string',
        'Completion level.',
        choices: mediaLevels,
      ),
      const AgentArg('verdict', 'string', 'Verdict.', choices: mediaVerdicts),
      const AgentArg('hours', 'string', 'Hours played (or unknown).'),
      ..._platformArgs,
      _platformReasonArg,
      _slotArg,
      const AgentArg('no-slots', 'boolean', 'Clear the slot tags.'),
      const AgentArg('delete', 'boolean', 'Delete the playthrough.'),
      _forArg,
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final input = call.require('playthrough');
      final isNew = input == 'new';
      final id = isNew
          ? newMediaId()
          : resolveId(input, e.playthroughs.map((p) => p.id), 'playthrough');
      final minutes = _minutesArg(call);
      final who = _persons(call, 'who');
      final watchers = _persons(call, 'watcher');
      final slots = _slotIds(call);
      final goal = call.string('goal');
      final platform = platformArg(call);
      final old = e.playthroughs.where((p) => p.id == id).firstOrNull;
      final reason = call.string('platform-reason')?.trim();
      // No reason without a platform; clearing the platform clears it.
      final hasPlatform = platform != null
          ? platform.name != null
          : old?.platform != null;
      if (!hasPlatform && reason != null && reason.isNotEmpty) {
        throw _invalid(
          'platform-reason',
          'Why this platform needs a platform: give --platform too.',
        );
      }
      final fields = <String, Object?>{
        'id': id,
        if (isNew) ...{
          'state': 'finished',
          'who': [mediaPerson(call)],
          'watchers': <String>[],
          'with': null,
          'goal': null,
          'started': null,
          'finished': null,
          'level': 'unknown',
          'verdict': null,
          'minutes': null,
          'platform': null,
          'slots': <String>[],
        },
        if (call.string('state') != null) 'state': call.string('state'),
        if (who.isNotEmpty) 'who': sortedPeople(who),
        if (call.strings('watcher').isNotEmpty)
          'watchers': sortedPeople(watchers),
        if (call.string('with') != null)
          'with': call.string('with')!.trim().isEmpty
              ? null
              : call.string('with')!.trim(),
        if (goal != null) 'goal': goal.trim().isEmpty ? null : goal.trim(),
        if (call.string('started') != null)
          'started': _date(call, 'started', partial: true),
        if (call.string('finished') != null)
          'finished': _date(call, 'finished', partial: true),
        if (call.string('level') != null) 'level': call.string('level'),
        if (call.string('verdict') != null) 'verdict': call.string('verdict'),
        if (call.string('hours') == 'unknown')
          'minutes': null
        else
          'minutes': ?minutes,
        if (platform != null) 'platform': platform.name,
        'platformIgdb': ?platform?.igdb,
        if (reason != null)
          'platformReason': reason.isEmpty || !hasPlatform ? null : reason
        else if (!hasPlatform && old?.platformReason != null)
          'platformReason': null,
        if (slots.isNotEmpty) 'slots': [...slots.toSet()]..sort(),
        if (call.flag('no-slots')) 'slots': <String>[],
        if (call.flag('delete')) 'deleted': true,
      };
      if (fields.length == 1) {
        throw const AgentFailure('validation', 'Nothing to change.');
      }
      final before = ownHead(call);
      await _apply(
        call,
        (state) => editPlaythroughChanges(state, e.id, fields),
        guard: guard,
      );
      return mediaWriteResult(
        call,
        before,
        'Playthrough changed on ${e.title}.',
        [e.id],
        extra: {'playthrough': id},
      );
    },
    destructive: true,
  ),
];

/// A queue row target: an entry or a run (ID, prefix, entry title, or
/// `<list name> <queue>` for a run).
({String id, String kind}) _rowTarget(AgentCall call, String input) {
  final state = mediaState(call);
  final lower = unpackedIdInput(input).trim().toLowerCase();
  final named = input.trim().toLowerCase();
  final runs = [
    for (final r in state.runs)
      if (r.id.startsWith(lower) && lower.length >= 8 ||
          '${r.list.name} ${r.queue}'.toLowerCase() == named)
        r,
  ];
  if (runs.isEmpty &&
      !state.visible.any((e) => e.title.toLowerCase() == named)) {
    // Accents left out, as in [_pick]: a name typed exactly wins.
    final folded = searchText(named);
    runs.addAll(
      state.runs.where(
        (r) => searchText('${r.list.name} ${r.queue}') == folded,
      ),
    );
  }
  if (runs.length == 1) return (id: runs.single.id, kind: 'run');
  return (id: resolveEntry(call, input).id, kind: 'entry');
}

List<AgentCommand> _queueCommands() => [
  AgentCommand(
    'media queue add',
    'Put an entry or run in a person\'s queue (top by default); a game already done there waits for a new playthrough: its row counts from today, or from the day after the last time when that is today or later.',
    CommandKind.write,
    [
      const AgentArg(
        'target',
        'string',
        'Entry (ID, prefix or title) or run ID.',
        required: true,
        positional: true,
      ),
      _queueArg0,
      _forArg,
      const AgentArg('bottom', 'boolean', 'At the bottom instead of the top.'),
      const AgentArg('saved', 'boolean', 'Saved for watching (Solo).'),
    ],
    (call) async {
      final t = _rowTarget(call, call.require('target'));
      final person = mediaPerson(call);
      final queue = _queueArg(call) ?? 'Solo';
      final before = ownHead(call);
      await _apply(
        call,
        (state) => t.kind == 'entry'
            // A done game's row counts from today (it would stay hidden).
            ? queueEntryChanges(
                state,
                person,
                queue,
                t.id,
                today: mediaStore(call).today(),
                bottom: call.flag('bottom'),
                saved: call.flag('saved'),
                household: _household(call),
              )
            : [
                queueAddChange(
                  state,
                  person,
                  queue,
                  t.id,
                  kind: t.kind,
                  bottom: call.flag('bottom'),
                  saved: call.flag('saved'),
                  household: _household(call),
                ),
              ],
      );
      return mediaWriteResult(call, before, 'Added to $queue.', [
        _queueId(call, person, queue),
      ]);
    },
  ),
  AgentCommand(
    'media queue move',
    'Move a queue row: --to top|bottom, --after / --before another row, or '
        '--to-queue the other queue (its top; a run moves with it).',
    CommandKind.write,
    [
      const AgentArg(
        'target',
        'string',
        'Row: entry (ID, prefix or title) or run ID.',
        required: true,
        positional: true,
      ),
      _queueArg0,
      _forArg,
      const AgentArg(
        'to',
        'string',
        'top or bottom.',
        choices: ['top', 'bottom'],
      ),
      const AgentArg('after', 'string', 'Directly after this row.'),
      const AgentArg('before', 'string', 'Directly before this row.'),
      const AgentArg(
        'to-queue',
        'string',
        'Move the row to the top of this queue instead (Solo or Together), '
            'as the row menu\'s Move to Solo / Move to Together: one action. '
            'From Together to Solo also what is shared and in progress.',
        choices: mediaQueues,
      ),
    ],
    (call) async {
      final t = _rowTarget(call, call.require('target'));
      final person = mediaPerson(call);
      final queue = _queueArg(call) ?? 'Solo';
      final given = [
        call.string('to'),
        call.string('after'),
        call.string('before'),
        call.string('to-queue'),
      ].whereType<String>().length;
      if (given != 1) {
        throw const AgentFailure(
          'validation',
          'Give exactly one of --to, --after, --before or --to-queue.',
        );
      }
      final other = _queueArg(call, name: 'to-queue');
      if (other != null) {
        if (other == queue) {
          throw AgentFailure(
            'validation',
            'The row is already in $queue; --to-queue names the other queue.',
            details: const {'field': 'to-queue', 'error': 'same'},
          );
        }
        final before = ownHead(call);
        await _apply(
          call,
          (state) => moveToQueueChanges(
            state,
            person,
            queue,
            other,
            t.id,
            household: _household(call),
          ),
        );
        return mediaWriteResult(call, before, 'Moved to $other.', [
          _queueId(call, person, queue),
          _queueId(call, person, other),
          if (t.kind == 'run') t.id,
        ]);
      }
      final MediaQueuePlace place = switch (call.string('to')) {
        'top' => const MediaQueueTop(),
        'bottom' => const MediaQueueBottom(),
        _ =>
          call.string('after') != null
              ? MediaQueueAfter(_rowTarget(call, call.string('after')!).id)
              : MediaQueueBefore(_rowTarget(call, call.string('before')!).id),
      };
      final before = ownHead(call);
      await _apply(
        call,
        (state) => moveQueueRowChanges(state, person, queue, t.id, place),
      );
      return mediaWriteResult(call, before, 'Moved in $queue.', [
        _queueId(call, person, queue),
      ]);
    },
  ),
  AgentCommand(
    'media queue remove',
    'Remove a row from a person\'s queue (the entry stays).',
    CommandKind.write,
    [
      const AgentArg(
        'target',
        'string',
        'Row: entry (ID, prefix or title) or run ID.',
        required: true,
        positional: true,
      ),
      _queueArg0,
      _forArg,
    ],
    (call) async {
      final t = _rowTarget(call, call.require('target'));
      final person = mediaPerson(call);
      final queue = _queueArg(call) ?? 'Solo';
      final before = ownHead(call);
      await _apply(
        call,
        (state) => [queueRemoveChange(state, person, queue, t.id)],
      );
      return mediaWriteResult(call, before, 'Removed from $queue.', [
        _queueId(call, person, queue),
      ]);
    },
    destructive: true,
  ),
  AgentCommand(
    'media queue saved',
    '"Saved for watching" on a Solo row: on or off.',
    CommandKind.write,
    [
      const AgentArg(
        'target',
        'string',
        'Row: entry (ID, prefix or title) or run ID.',
        required: true,
        positional: true,
      ),
      const AgentArg(
        'saved',
        'string',
        'on or off.',
        required: true,
        positional: true,
        choices: ['on', 'off'],
      ),
      _forArg,
    ],
    (call) async {
      final t = _rowTarget(call, call.require('target'));
      final person = mediaPerson(call);
      final before = ownHead(call);
      await _apply(
        call,
        (state) => [
          ?queueSavedChange(state, person, t.id, call.require('saved') == 'on'),
        ],
      );
      return mediaWriteResult(call, before, 'Saved for watching changed.', [
        mediaQueueId(person, 'Solo'),
      ]);
    },
  ),
  AgentCommand(
    'media run add',
    'A run of a list in a person\'s queue (row at the top), with goal and member choices.',
    CommandKind.write,
    [
      _listArg,
      _queueArg0,
      _forArg,
      const AgentArg(
        'goal',
        'string',
        'Goal text (e.g. campaigns, achievements).',
      ),
      const AgentArg(
        'include',
        'string',
        'Only these members (entry); repeat. Without it the run has every member.',
        repeated: true,
      ),
      const AgentArg(
        'exclude',
        'string',
        'Leave out this member; repeat.',
        repeated: true,
      ),
      const AgentArg(
        'key',
        'string',
        'Stable key: the run ID derives from it (a retry is a no-op).',
      ),
    ],
    (call) async {
      final l = resolveList(call, call.require('list'));
      final person = mediaPerson(call);
      final queue = _queueArg(call) ?? 'Solo';
      final key = call.string('key');
      final id = key == null ? newMediaId() : runIdForKey(key);
      final include = [
        for (final x in call.strings('include')) resolveEntry(call, x).id,
      ];
      final exclude = [
        for (final x in call.strings('exclude')) resolveEntry(call, x).id,
      ];
      final before = ownHead(call);
      await _apply(
        call,
        (state) => state.run(id) != null
            ? const []
            : createRunChanges(
                state,
                id: id,
                list: l.id,
                person: person,
                queue: queue,
                goal: call.string('goal'),
                scope: include.isEmpty ? 'all' : 'chosen',
                members: {
                  for (final x in include) x: true,
                  for (final x in exclude) x: false,
                },
                household: _household(call),
              ),
      );
      return mediaWriteResult(
        call,
        before,
        'Run of ${l.name} added to $queue.',
        [id, _queueId(call, person, queue)],
      );
    },
  ),
  AgentCommand(
    'media run edit',
    'Edit a run: goal, member include/exclude, saved for last, scope, which plays count (--since, --replay, --count-earlier), or delete it.',
    CommandKind.write,
    [
      const AgentArg(
        'run',
        'string',
        'Run ID or prefix, or "<list name> <queue>".',
        required: true,
        positional: true,
      ),
      const AgentArg('goal', 'string', 'Goal (empty clears).'),
      const AgentArg(
        'scope',
        'string',
        'all or chosen.',
        choices: mediaRunScopes,
      ),
      const AgentArg(
        'include',
        'string',
        'Include this member; repeat.',
        repeated: true,
      ),
      const AgentArg(
        'exclude',
        'string',
        'Exclude this member; repeat.',
        repeated: true,
      ),
      const AgentArg(
        'last',
        'string',
        'Save this member for last: it stays in the run and its count, and Next passes over it until nothing else is left; repeat.',
        repeated: true,
      ),
      const AgentArg(
        'in-order',
        'string',
        'Put a member saved for last back in order; repeat.',
        repeated: true,
      ),
      const AgentArg(
        'since',
        'string',
        'Start over: the run counts only plays on or after this day (YYYY-MM-DD or today); none: every play counts again.',
      ),
      const AgentArg(
        'replay',
        'string',
        'Replay this member in this run: it counts from today (tomorrow when it was finished today), or from ENTRY=YYYY-MM-DD; repeat.',
        repeated: true,
      ),
      const AgentArg(
        'count-earlier',
        'string',
        'Count this member\'s earlier plays whatever the run\'s day; repeat.',
        repeated: true,
      ),
      const AgentArg(
        'as-run',
        'string',
        'This member counts as the run does again (clears --replay / --count-earlier); repeat.',
        repeated: true,
      ),
      const AgentArg(
        'delete',
        'boolean',
        'Delete the run (its queue row goes too).',
      ),
    ],
    (call) async {
      final r = resolveRun(call, call.require('run'));
      final goal = call.string('goal');
      final today = mediaStore(call).today();
      String day(String arg, String text) {
        final d = text == 'today' ? today : text;
        if (!isMediaCivilDate(d)) {
          throw _invalid(arg, 'A day is YYYY-MM-DD or today.');
        }
        return d;
      }

      final since = call.string('since');
      final values = <String, Object?>{
        if (since != null)
          'since': since == 'none' ? null : day('since', since),
        if (goal != null) 'goal': goal.trim().isEmpty ? null : goal.trim(),
        if (call.string('scope') != null) 'scope': call.string('scope'),
        if (call.flag('delete')) 'deleted': true,
      };
      // One member object per entry (a record may not repeat one).
      final byEntry = <String, Map<String, Object?>>{};
      Map<String, Object?> member(String x) {
        final id = resolveEntry(call, x).id;
        return byEntry[id] ??= {'entry': id};
      }

      for (final x in call.strings('include')) {
        member(x)['in'] = true;
      }
      for (final x in call.strings('exclude')) {
        member(x)['in'] = false;
      }
      for (final x in call.strings('last')) {
        member(x)['last'] = true;
      }
      for (final x in call.strings('in-order')) {
        final m = member(x);
        if (m['last'] == true) {
          throw _invalid('in-order', 'A member is either last or in order.');
        }
        m['last'] = null;
      }
      void count(String arg, String x, Object? since) {
        final m = member(x);
        if (m.containsKey('since')) {
          throw _invalid(arg, 'A member counts one way.');
        }
        if (!mediaState(call).holdsMember(r.id, m['entry'] as String) &&
            m['in'] != true) {
          throw _invalid(arg, '$x is not in this run.');
        }
        m['since'] = since;
      }

      for (final x in call.strings('replay')) {
        final at = x.lastIndexOf('=');
        final dated = at > 0 && isMediaCivilDate(x.substring(at + 1));
        count(
          'replay',
          dated ? x.substring(0, at) : x,
          dated
              ? x.substring(at + 1)
              : mediaState(call).runReplayDay(r, resolveEntry(call, x)),
        );
      }
      for (final x in call.strings('count-earlier')) {
        count('count-earlier', x, mediaSinceEver);
      }
      for (final x in call.strings('as-run')) {
        count('as-run', x, null);
      }
      final members = [...byEntry.values];
      if (values.isEmpty && members.isEmpty) {
        throw const AgentFailure('validation', 'Nothing to change.');
      }
      final before = ownHead(call);
      await _apply(
        call,
        (state) => [
          runChange(r.id, values: values, members: members),
          if (call.flag('delete')) ...runDeleteChanges(state, r).skip(1),
        ],
      );
      return mediaWriteResult(call, before, 'Run of ${r.list.name} changed.', [
        r.id,
      ]);
    },
    destructive: true,
  ),
  AgentCommand(
    'media slot add',
    'Create a rotation slot of a person: a series slot (--series) suggests the next game of its series.',
    CommandKind.write,
    [
      const AgentArg(
        'name',
        'string',
        'Slot name.',
        required: true,
        positional: true,
      ),
      _forArg,
      const AgentArg('position', 'integer', 'Order (default last).'),
      const AgentArg(
        'candidates',
        'string',
        'How an empty slot suggests: tags (default), or series, which needs --series.',
        choices: mediaSlotCandidates,
      ),
      const AgentArg(
        'series',
        'string',
        'The Series list a series slot follows (ID, prefix or name).',
      ),
      const AgentArg(
        'key',
        'string',
        'Stable key: the slot ID is derived from it, so a retry is a no-op.',
      ),
    ],
    (call) async {
      final name = call.require('name').trim();
      final person = mediaPerson(call);
      final series = _slotSeriesArg(call);
      final candidates =
          call.string('candidates') ?? (series != null ? 'series' : 'tags');
      _slotFollows(candidates, series);
      final key = call.string('key');
      final id = key == null ? newMediaId() : slotIdForKey(key);
      final before = ownHead(call);
      await _apply(
        call,
        (state) => state.slots.any((s) => s.id == id)
            ? const []
            : [
                slotChange(id, {
                  'name': name,
                  'person': person,
                  'position':
                      call.integer('position') ??
                      nextSlotPosition(state, person),
                  'candidates': candidates,
                  'list': ?series,
                }),
              ],
      );
      return mediaWriteResult(call, before, 'Slot $name added.', [id]);
    },
  ),
  AgentCommand(
    'media slot edit',
    'Rename a slot, change how an empty one suggests or its order, or delete it.',
    CommandKind.write,
    [
      const AgentArg(
        'slot',
        'string',
        'Slot ID, prefix or name.',
        required: true,
        positional: true,
      ),
      const AgentArg('name', 'string', 'New name.'),
      const AgentArg('position', 'integer', 'Order.'),
      const AgentArg(
        'candidates',
        'string',
        'How an empty slot suggests: tags or series.',
        choices: mediaSlotCandidates,
      ),
      const AgentArg(
        'series',
        'string',
        'The Series list this series slot follows (ID, prefix or name).',
      ),
      const AgentArg(
        'delete',
        'boolean',
        'Delete the slot (playthroughs that carried it keep their other slots).',
      ),
    ],
    (call) async {
      final slot = resolveSlot(call, call.require('slot'));
      final name = call.string('name')?.trim();
      final named = _slotSeriesArg(call);
      final candidates =
          call.string('candidates') ??
          (named != null ? 'series' : slot.candidates);
      final series = call.string('series') != null
          ? named
          : candidates == 'series'
          ? slot.list
          : null;
      // An old series slot without a series can still be renamed, moved or
      // deleted; what it suggests changes only to a named series.
      if (call.string('candidates') != null || call.string('series') != null) {
        // A series that is gone counts as none.
        _slotFollows(
          candidates,
          series == null || mediaState(call).list(series) != null
              ? series
              : null,
        );
      }
      final values = <String, Object?>{
        if (name != null && name != slot.name) 'name': name,
        if (call.integer('position') case final p? when p != slot.position)
          'position': p,
        if (candidates != slot.candidates) 'candidates': candidates,
        if (series != slot.list) 'list': series,
        if (call.flag('delete')) 'deleted': true,
      };
      if (name != null && name.isEmpty) {
        throw _invalid('name', 'A slot needs a name.');
      }
      final before = ownHead(call);
      await _apply(
        call,
        (state) => values.isEmpty ? const [] : [slotChange(slot.id, values)],
      );
      return mediaWriteResult(
        call,
        before,
        call.flag('delete')
            ? 'Slot ${slot.name} deleted.'
            : 'Slot ${slot.name} changed.',
        [slot.id],
      );
    },
    destructive: true,
  ),
];

/// A series slot always follows one series; a tags slot none.
void _slotFollows(String candidates, String? series) {
  if (candidates == 'series' && series == null) {
    throw _invalid('series', 'A series slot needs a series: --series <list>.');
  }
  if (candidates != 'series' && series != null) {
    throw _invalid('series', 'Only a series slot follows a series.');
  }
}

/// The Series list `--series` names (null when absent or empty).
String? _slotSeriesArg(AgentCall call) {
  final input = call.string('series')?.trim();
  if (input == null || input.isEmpty) return null;
  final list = resolveList(call, input);
  if (list.kind != 'Series') {
    throw _invalid('series', '${list.name} is not a Series list.');
  }
  return list.id;
}

List<AgentCommand> _listCommands() => [
  AgentCommand(
    'media list add',
    'Create a list (Series and Developer lists sort by release date); --owner for a shared list.',
    CommandKind.write,
    [
      const AgentArg(
        'name',
        'string',
        'List name.',
        required: true,
        positional: true,
      ),
      const AgentArg(
        'kind',
        'string',
        'Kind (default Other).',
        choices: mediaListKinds,
      ),
      const AgentArg('notes', 'string', 'List notes.'),
      const AgentArg(
        'owner',
        'string',
        'Person sharing the list; repeat.',
        repeated: true,
      ),
      const AgentArg(
        'key',
        'string',
        'Stable key: the list ID derives from it.',
      ),
    ],
    (call) async {
      final key = call.string('key');
      final id = key == null ? newMediaId() : listIdForKey(key);
      final owners = _persons(call, 'owner');
      final before = ownHead(call);
      await _apply(
        call,
        (state) => state.list(id) != null
            ? const []
            : createListWithNotes(
                (call.string('notes') ?? '').isEmpty
                    ? null
                    : mediaStore(call).textEngine,
                id: id,
                name: call.require('name'),
                kind: call.string('kind') ?? 'Other',
                owners: owners,
                notes: call.string('notes') ?? '',
              ),
      );
      return mediaWriteResult(
        call,
        before,
        'List ${call.require('name')} added.',
        [id],
      );
    },
  ),
  AgentCommand(
    'media list edit',
    'Rename, re-kind, annotate, change owners or delete a list (deleting removes its runs).',
    CommandKind.write,
    [
      _listArg,
      const AgentArg('name', 'string', 'New name.'),
      const AgentArg('kind', 'string', 'Kind.', choices: mediaListKinds),
      const AgentArg(
        'notes',
        'string',
        'Notes, the whole text (replaces; merged with edits made elsewhere '
            'meanwhile). media notes set --list --append adds to them.',
      ),
      const AgentArg(
        'owner',
        'string',
        'Owners (replaces the set); repeat.',
        repeated: true,
      ),
      const AgentArg('no-owners', 'boolean', 'Not shared.'),
      const AgentArg(
        'delete',
        'boolean',
        'Delete the list and its runs (entries stay).',
      ),
    ],
    (call) async {
      final l = resolveList(call, call.require('list'));
      final owners = _persons(call, 'owner');
      final values = <String, Object?>{
        if (call.string('name') != null) 'name': call.string('name')!.trim(),
        if (call.string('kind') != null) 'kind': call.string('kind'),
        if (owners.isNotEmpty) 'owners': sortedPeople(owners),
        if (call.flag('no-owners')) 'owners': <String>[],
      };
      final notes = call.string('notes');
      if (values.isEmpty && notes == null && !call.flag('delete')) {
        throw const AgentFailure('validation', 'Nothing to change.');
      }
      final engine = notes == null ? null : mediaStore(call).textEngine;
      final before = ownHead(call);
      await _apply(
        call,
        (state) => [
          if (values.isNotEmpty) listChange(l.id, values: values),
          // List notes merge concurrent edits, as task notes do.
          if (notes != null)
            ...mediaNotesChanges(
              engine!,
              MediaNotesBase.list(state, l.id),
              notes,
              list: true,
            ),
          if (call.flag('delete')) ...deleteListChanges(state, l.id),
        ],
      );
      return mediaWriteResult(call, before, 'List ${l.name} changed.', [l.id]);
    },
    destructive: true,
  ),
  AgentCommand(
    'media list member',
    'Add, remove, exclude/include or place an entry in a list.',
    CommandKind.write,
    [
      _listArg,
      _entryArg,
      const AgentArg(
        'remove',
        'boolean',
        'Remove it from the list (a manual addition).',
      ),
      const AgentArg(
        'excluded',
        'boolean',
        'Exclude (true) or include (false).',
      ),
      const AgentArg(
        'after',
        'string',
        'Place it directly after this member (entry).',
      ),
      const AgentArg('top', 'boolean', 'Place it at the top of the list.'),
    ],
    (call) async {
      final l = resolveList(call, call.require('list'));
      final e = resolveEntry(call, call.require('entry'));
      final present = [
        ...l.members,
        ...l.excluded,
        ...l.hidden,
      ].any((m) => m.entry.id == e.id);
      final after = call.string('after');
      final member = <String, Object?>{
        'entry': e.id,
        if (call.flag('remove')) 'in': false else if (!present) 'in': true,
        if (call.args['excluded'] != null) 'excluded': call.args['excluded'],
        if (after != null) 'after': resolveEntry(call, after).id,
        if (call.flag('top')) 'after': 'start',
      };
      final before = ownHead(call);
      await _apply(
        call,
        (state) => member.length < 2
            ? const []
            : [
                listChange(l.id, members: [member]),
              ],
      );
      return mediaWriteResult(call, before, '${l.name}: ${e.title} updated.', [
        l.id,
      ]);
    },
    destructive: true,
  ),
];

List<AgentCommand> _sourceCommands() => [
  AgentCommand(
    'media source set',
    'Register or update an outside source\'s record (shown verbatim under "Synced from"); writes only fields that differ.',
    CommandKind.write,
    [
      const AgentArg(
        'key',
        'string',
        'Source key: lower-case letters, digits, dot, dash, underscore.',
        required: true,
        positional: true,
      ),
      const AgentArg('name', 'string', 'Display name.'),
      const AgentArg('description', 'string', 'What it reads and writes.'),
      const AgentArg('schedule', 'string', 'When it runs (free text).'),
      const AgentArg('notes', 'string', 'Notes (free text).'),
      const AgentArg('last-run', 'string', 'Last run (ISO instant).'),
      const AgentArg(
        'last-change',
        'string',
        'Last real change (ISO instant).',
      ),
      const AgentArg(
        'status',
        'string',
        'Status (free text, e.g. ok or the failure).',
      ),
    ],
    (call) async {
      final key = call.require('key');
      const fields = {
        'name': 'name',
        'description': 'description',
        'schedule': 'schedule',
        'notes': 'notes',
        'last-run': 'lastRun',
        'last-change': 'lastChange',
        'status': 'status',
      };
      final values = <String, Object?>{
        for (final f in fields.entries)
          if (call.string(f.key) != null)
            f.value: call.string(f.key)!.isEmpty ? null : call.string(f.key),
      };
      for (final f in ['last-run', 'last-change']) {
        final v = call.string(f);
        if (v != null && v.isNotEmpty && !isMediaInstant(v)) {
          throw _invalid(
            f,
            '--$f must be an ISO instant (e.g. 2026-01-02T03:04:05Z).',
          );
        }
      }
      if (values.isEmpty && mediaState(call).sources.containsKey(key)) {
        throw const AgentFailure('validation', 'Nothing to change.');
      }
      final before = ownHead(call);
      await _apply(call, (state) => [?sourceChange(state, key, values)]);
      return mediaWriteResult(call, before, 'Source $key recorded.', [
        mediaSourceId(key),
      ]);
    },
  ),
  AgentCommand(
    'media auto',
    'Automatic-layer facts from one source; never changes manual values; writes only real changes.',
    CommandKind.write,
    [
      _entryArg,
      const AgentArg(
        'source',
        'string',
        'Source key (an outside source registers it with `media source set`).',
        required: true,
      ),
      _setArg,
      const AgentArg(
        'clear',
        'string',
        'Remove this source\'s value of a field (ids.<key> / watches.<person>/<day>[/s1e3] for one key); repeat.',
        repeated: true,
      ),
      const AgentArg(
        'replace',
        'boolean',
        'Replace every value of this source with the --set values (a relink).',
      ),
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final source = call.require('source');
      if (!isMediaSourceKey(source)) {
        throw _invalid(
          'source',
          'A source key is lower-case letters, digits, dot, dash or underscore.',
        );
      }
      final auto = _layerSets(call, manual: false);
      for (final f in call.strings('clear')) {
        final dot = f.indexOf('.');
        if (dot > 0 && mediaKeyedFields.contains(f.substring(0, dot))) {
          final name = f.substring(0, dot);
          var key = f.substring(dot + 1);
          if (name != 'ids') key = _personKey(call, name, key);
          ((auto[name] ??= <String, Object?>{}) as Map)[key] = null;
        } else if (mediaAutoFields.contains(f)) {
          auto[f] = null;
        } else {
          throw _invalid('clear', 'No automatic field "$f".');
        }
      }
      if (auto.isEmpty && !call.flag('replace')) {
        throw const AgentFailure('validation', 'Give --set or --clear.');
      }
      final before = ownHead(call);
      await _apply(call, (state) {
        final change = autoEntryChange(
          state,
          e.id,
          source: source,
          auto: auto,
          replace: call.flag('replace'),
        );
        return [?change];
      });
      return mediaWriteResult(
        call,
        before,
        'Automatic facts for ${e.title} from $source.',
        [e.id],
      );
    },
    destructive: true,
  ),
  AgentCommand(
    'media setting set',
    'Set or remove a synced Media setting (catalogue keys). The value is read from a file or stdin and never shown.',
    CommandKind.write,
    [
      const AgentArg(
        'name',
        'string',
        'Setting.',
        required: true,
        positional: true,
        choices: mediaSettings,
      ),
      const AgentArg(
        'value-file',
        'string',
        'File holding the value ("-" for stdin); trailing newline ignored.',
      ),
      const AgentArg('remove', 'boolean', 'Remove the setting.'),
    ],
    (call) async {
      final name = call.require('name');
      final file = call.string('value-file');
      if ((file == null) == !call.flag('remove')) {
        throw const AgentFailure(
          'validation',
          'Give exactly one of --value-file or --remove.',
        );
      }
      String? value;
      if (file != null) {
        value = utf8.decode(await readAgentInput(file, 'value-file')).trim();
        if (value.isEmpty || value.contains('\n')) {
          throw _invalid('value-file', 'The value must be one non-empty line.');
        }
      }
      final before = ownHead(call);
      await _apply(call, (state) => [?settingChange(state, name, value)]);
      final set = mediaState(call).setting(name) != null;
      return mediaWriteResult(
        call,
        before,
        '$name ${set ? 'set' : 'removed'}.',
        [mediaSettingId(name)],
        extra: {'setting': name, 'set': set},
      );
    },
    destructive: true,
  ),
  AgentCommand(
    'media import',
    'Import a tandemlog.media-import-plan (version 2): each plan action is one action and one Undo (dry run first).',
    CommandKind.write,
    const [
      AgentArg(
        'plan',
        'string',
        'Plan file.',
        required: true,
        positional: true,
      ),
    ],
    (call) async {
      final MediaImportPlan plan;
      final planInput =
          call.options.purchasePlanBytes ??
          await readAgentInput(call.require('plan'), 'plan');
      // Up-front space check: written records carry the plan's values about
      // as they are, so a plan larger than the room left cannot fit. Refuse
      // before the first action instead of stopping part-way.
      final history = call.ws.session.history;
      final room = maximumUnifiedWorkspaceBytes - history.workspaceBytes;
      if (planInput.length > room) {
        const mib = 1024 * 1024;
        throw AgentFailure(
          'validation',
          'This import needs about ${planInput.length ~/ mib + 1} MiB but the '
              'workspace has ${room ~/ mib} MiB left of its '
              '${maximumUnifiedWorkspaceBytes ~/ mib} MiB limit. Nothing was written.',
          details: {'field': 'plan', 'error': 'too_large'},
        );
      }
      try {
        plan = MediaImportPlan.decode(planInput);
      } on FormatException catch (e) {
        throw AgentFailure(
          'validation',
          'Invalid media import plan: ${e.message}',
          details: {'field': 'plan', 'error': 'invalid'},
        );
      }
      // People are named in the plan and stored by ID; every name must match
      // exactly one person of the workspace.
      final names = people(call);
      String person(String name) {
        final ids = [
          for (final p in names.entries)
            if (p.value.toLowerCase() == name.toLowerCase()) p.key,
        ];
        if (ids.length != 1) {
          throw MediaInputFailure(
            ids.isEmpty
                ? 'The plan names "$name", who is not a person here (people add).'
                : 'Several people are named "$name".',
          );
        }
        return ids.single;
      }

      for (final n in plan.people) {
        try {
          person(n);
        } on MediaInputFailure catch (e) {
          throw AgentFailure(
            'validation',
            e.message,
            details: {'field': 'plan', 'error': 'unknown_person'},
          );
        }
      }
      final before = ownHead(call);
      final reports = <MediaImportReport>[];
      for (final action in plan.actions) {
        late MediaImportReport report;
        // The plan check binds the state the dry run started from; later
        // actions of the same import follow from the earlier ones.
        final first = newActions(call, before).isEmpty;
        final written = await _apply(
          call,
          (state) {
            final (changes, r) = action.changes(
              state,
              people: person,
              textEngine: call.ws.session.history.textEngine,
            );
            report = r;
            return changes;
          },
          guard: first ? call.commitGuard(() => true) : () => true,
          provenance: plan.provenance(action.index),
        );
        if (written.isNotEmpty && !call.dryRun) {
          report.action =
              '${written.first.writer}:${newRecords(call, before).last.sequence}';
        }
        reports.add(report);
      }
      final actions = newActions(call, before);
      return AgentResult(
        {
          'actions': actions,
          'importPlanHash': plan.planHash,
          'inputSha256': plan.inputSha256,
          'steps': [for (final r in reports) r.toJson()],
          'undo': [for (final a in actions) 'tandemlog-cli media undo $a'],
        },
        [
          'Media import ${plan.planHash.substring(0, 12)} · '
              '${actions.length} action(s) ${call.dryRun ? 'to write' : 'written'}',
          for (final r in reports)
            '${r.index + 1}. ${r.label}: ${r.toJson()['status']} · entries +${r.entriesNew.length} (${r.entriesPresent.length} present) · lists +${r.listsNew.length} · runs +${r.runsNew.length} · queue rows ${r.queueRows} · slots +${r.slotsNew.length} · sources ${r.sources.length} · edits ${r.edits.length}',
        ].join('\n'),
      );
    },
    requiresPlan: true,
  ),
  AgentCommand(
    'media undo',
    'Undo one whole earlier Media action of this agent.',
    CommandKind.write,
    const [
      AgentArg(
        'action',
        'string',
        'Action ID from a write result (writer:sequence).',
        required: true,
        positional: true,
      ),
    ],
    (call) => mediaUndo(call),
    destructive: true,
  ),
];

/// Whole-action Undo of this installation's own Media action.
Future<AgentResult> mediaUndo(AgentCall call) async {
  final input = call.require('action');
  final parts = input.split(':');
  final seq = parts.length == 2 ? int.tryParse(parts[1]) : null;
  final writer = call.ws.writer;
  if (seq == null ||
      parts[0].isEmpty ||
      !writer.startsWith(parts[0].toLowerCase())) {
    throw const AgentFailure(
      'validation',
      'Use an action ID of this agent from a write result (writer:sequence).',
      details: {'field': 'action', 'error': 'invalid'},
    );
  }
  final record =
      (call.ws.session.history.snapshot.recordsByWriter[writer] ?? const [])
          .where((r) => r.sequence == seq)
          .firstOrNull;
  if (record == null) throw AgentFailure('not_found', 'No action $input.');
  final ops = [
    for (final e in record.effects)
      if (e.media != null) e.media!,
  ];
  if (ops.isEmpty || ops.length != record.effects.length) {
    throw const AgentFailure('undo_unavailable', 'This is not a Media action.');
  }
  if (ops.any((o) => o.family == 'media.undo')) {
    throw const AgentFailure(
      'undo_unavailable',
      'This action is itself an Undo and is not undone again; redo the change instead. Nothing was changed.',
    );
  }
  final before = ownHead(call);
  await mediaStore(call).undo(ops, canCommit: call.commitGuard(() => true));
  final subjects = {for (final o in ops) o.subject};
  if (newActions(call, before).isEmpty) {
    return mediaWriteResult(
      call,
      before,
      'Already undone.',
      subjects,
      extra: {'alreadyUndone': true},
    );
  }
  return mediaWriteResult(call, before, 'Undid $input.', subjects);
}
