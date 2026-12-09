import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../media/media_changes.dart';
import '../media/media_import.dart';
import '../media/media_record.dart';
import '../media/media_state.dart';
import '../media/media_store.dart';
import 'agent_profile.dart';
import 'command.dart';
import 'commands_more.dart' show readAgentInput;
import 'commands_write.dart' show newActions, ownHead, newRecords;
import 'render.dart';

/// Agent commands of the Media module (design/agent-interface.md "Media").
/// Reads give what Vex needs for picks: slots, list Nexts, HowLongToBeat,
/// targets, verdicts and notes. Writes follow Food's conventions: dry run,
/// optional `--if-rev`, one action per command, its `media undo` command.

MediaStore mediaStore(AgentCall call) => call.ws.session.media;
MediaState mediaState(AgentCall call) => call.ws.session.media.state;

String mediaRev(Object? json) => revOf(json);
String entryRev(MediaEntry e) => mediaRev(e.toJson());
String listRev(MediaList l) => mediaRev(l.toJson());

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
  final lower = input.trim().toLowerCase();
  if (_hex.hasMatch(lower)) {
    final byId = items.where((i) => id(i).startsWith(lower)).toList();
    if (byId.length == 1) return byId.single;
  }
  final byName = items.where((i) => name(i).toLowerCase() == lower).toList();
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

MediaList resolveList(AgentCall call, String input) =>
    _pick(input, mediaState(call).lists, (l) => l.id, (l) => l.name, 'list');

MediaSlot resolveSlot(AgentCall call, String input) =>
    _pick(input, mediaState(call).slots, (s) => s.id, (s) => s.name, 'slot');

/// Compact entry facts for picks; [full] adds both layers and history.
Map<String, Object?> entryJson(
  MediaState state,
  MediaEntry e, {
  bool full = false,
}) {
  final slotNames = {for (final s in state.slots) s.id: s.name};
  return {
    'id': e.id,
    'rev': entryRev(e),
    'type': e.type,
    'title': e.title,
    'partOf': e.partOf,
    'status': e.status,
    'parkedReason': e.parkedReason,
    'who': e.who,
    'added': e.added,
    'replay': e.replay,
    'released': e.released,
    'target': e.target,
    'hltbMainHours': _hours(e.hltbMainMinutes),
    'hltb100Hours': _hours(e.hltb100Minutes),
    'opencritic': e.opencritic,
    'owned': [for (final o in e.owned) '${o.platform} (${o.format})'],
    'slots': [
      for (final s in state.slots)
        if (e.slots.contains(s.id)) s.name,
    ],
    'lists': [for (final l in state.listsOf[e.id] ?? const []) l.name],
    'lastVerdict': e.playthroughs
        .where((p) => p.verdict != null)
        .lastOrNull
        ?.verdict,
    if (full) ...{
      'deleted': e.deleted,
      'genres': e.list('genres'),
      'developers': e.list('developers'),
      'publishers': e.list('publishers'),
      'platforms': e.list('platforms'),
      'ids': e.ids,
      'manual': e.toJson()['manual'],
      'auto': e.toJson()['auto'],
      'slotOverrides': {
        for (final x in e.manualSlots.entries)
          slotNames[x.key] ?? x.key: x.value ? 'on' : 'off',
      },
      'autoSlots': [for (final s in e.autoSlots) slotNames[s] ?? s],
      'playthroughs': [
        for (final p in e.playthroughs)
          {...p.toJson(), 'hours': _hours(p.minutes)},
      ],
      'notes': [for (final n in e.notes) n.toJson()],
      'ownedItems': [for (final o in e.owned) o.toJson()],
      'listPositions': [
        for (final l in state.listsOf[e.id] ?? const <MediaList>[])
          {
            'list': l.id,
            'name': l.name,
            'kind': l.kind,
            'position': l.members.indexWhere((m) => m.entry.id == e.id),
            'excluded': l.excluded.any((m) => m.entry.id == e.id),
            'isNext': l.next?.id == e.id,
          },
      ],
    },
  };
}

String entryLine(MediaState state, MediaEntry e) {
  final parts = <String>[
    if (e.released != null) e.released!.substring(0, 4),
    for (final o in e.owned) o.platform,
    if (e.hltbMainMinutes != null || e.hltb100Minutes != null)
      'HLTB ${_hoursText(e.hltbMainMinutes)} h / ${_hoursText(e.hltb100Minutes)} h',
    if (e.opencritic != null) 'OC ${e.opencritic}',
    if (e.target != null) e.target!,
  ];
  final mark = switch (e.status) {
    'In progress' => '▶',
    'Parked' => '‖${e.parkedReason == null ? '' : ' ${e.parkedReason}'}',
    'Finished' => '✓',
    'Dropped' => '✗',
    _ => e.replay ? '↻' : '·',
  };
  return '${shortId(e.id)} $mark ${e.title}'
      '${parts.isEmpty ? '' : ' · ${parts.join(' · ')}'}';
}

Map<String, Object?> listJson(MediaList l) => {
  'id': l.id,
  'rev': listRev(l),
  'name': l.name,
  'kind': l.kind,
  'position': l.position,
  'done': l.done,
  'total': l.total,
  // Not `next`: that name is the paging cursor in every agent output.
  'nextEntry': l.next == null
      ? null
      : {'id': l.next!.id, 'title': l.next!.title},
};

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
  final affected = <Map<String, Object?>>[];
  for (final id in {...ids}) {
    final e = state.entries[id];
    final l = state.lists.where((l) => l.id == id).firstOrNull;
    final s = state.slots.where((s) => s.id == id).firstOrNull;
    final rev = e != null
        ? entryRev(e)
        : l != null
        ? listRev(l)
        : s != null
        ? mediaRev(s.toJson())
        : null;
    affected.add({'id': id, 'rev': rev});
  }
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

/// `--set field=JSON` for layer fields; hours aliases become minutes.
Map<String, Object?> _layerSets(AgentCall call) {
  final out = <String, Object?>{};
  for (final raw in call.strings('set')) {
    final eq = raw.indexOf('=');
    if (eq < 1) {
      throw AgentFailure(
        'validation',
        'Use --set field=value (value as JSON, or plain text).',
        details: {'field': 'set', 'error': 'invalid'},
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
    if (field == 'hltbMainHours' || field == 'hltb100Hours') {
      field = field == 'hltbMainHours' ? 'hltbMainMinutes' : 'hltb100Minutes';
      value = value is num ? (value * 60).round() : value;
    }
    if (field.startsWith('ids.')) {
      final ids = (out['ids'] as Map<String, Object?>?) ?? {};
      ids[field.substring(4)] = value is num ? '$value' : value;
      out['ids'] = ids;
      continue;
    }
    if (field == 'released' && value is num) value = '$value';
    try {
      validateMediaLayerField(field, value);
    } on FormatException catch (e) {
      throw AgentFailure(
        'validation',
        e.message,
        details: {'field': 'set', 'error': 'invalid'},
      );
    }
    out[field] = value;
  }
  return out;
}

Map<String, bool?> _slotSets(AgentCall call) => {
  for (final raw in call.strings('slot'))
    () {
      final eq = raw.lastIndexOf('=');
      final mode = eq < 0 ? '' : raw.substring(eq + 1).toLowerCase();
      if (!const {'on', 'off', 'auto'}.contains(mode)) {
        throw AgentFailure(
          'validation',
          'Use --slot <name>=on|off|auto.',
          details: {'field': 'slot', 'error': 'invalid'},
        );
      }
      return resolveSlot(call, raw.substring(0, eq)).id;
    }(): switch (raw.substring(raw.lastIndexOf('=') + 1).toLowerCase()) {
      'on' => true,
      'off' => false,
      _ => null,
    },
};

/// A civil date; [partial] also takes YYYY or YYYY-MM (playthrough dates:
/// "beat it in 2015").
String? _date(
  AgentCall call,
  String name, {
  bool todayDefault = false,
  bool partial = false,
}) {
  final v = call.string(name);
  if (v == null) {
    return todayDefault ? mediaCivilDate(DateTime.now()) : null;
  }
  if (v == 'unknown') return null;
  if (!(partial ? isMediaPartialDate(v) : isMediaCivilDate(v))) {
    throw AgentFailure(
      'validation',
      '--$name must be ${partial ? 'YYYY, YYYY-MM or YYYY-MM-DD' : 'YYYY-MM-DD'} (or "unknown").',
      details: {'field': name, 'error': 'invalid'},
    );
  }
  return v;
}

int? _minutesArg(AgentCall call) {
  final v = call.string('hours');
  if (v == null) return null;
  final h = double.tryParse(v);
  if (h == null || h < 0) {
    throw AgentFailure(
      'validation',
      '--hours must be a number.',
      details: {'field': 'hours', 'error': 'invalid'},
    );
  }
  return (h * 60).round();
}

Future<List<MediaRecord>> _apply(
  AgentCall call,
  List<MediaChange> Function(MediaState state) plan, {
  bool Function()? guard,
  Map<String, dynamic>? provenance,
}) => mediaStore(call).apply(
  plan,
  canCommit: guard ?? call.commitGuard(() => true),
  provenance: provenance,
);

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
const _ifRev = AgentArg(
  'if-rev',
  'string',
  'Write only if the entry still has this rev.',
);
const _setArg = AgentArg(
  'set',
  'string',
  'Layer field as field=JSON: target ("Credits"|"100%"|null), released '
      '(YYYY[-MM[-DD]]), genres/developers/publishers/platforms (JSON '
      'lists), hltbMainHours, hltb100Hours, opencritic, ids.<source>.',
  repeated: true,
);

List<AgentCommand> mediaCommands() => [
  AgentCommand(
    'media slots',
    'Rotation slots: what is in progress in each, and the next pick for an empty one.',
    CommandKind.read,
    const [],
    (call) async {
      final state = mediaState(call);
      final slots = [
        for (final s in state.slots)
          {
            'id': s.id,
            'name': s.name,
            'open': s.open,
            'filling': [for (final e in s.filling) entryJson(state, e)],
            'candidate': s.candidate == null
                ? null
                : entryJson(state, s.candidate!),
            'candidateList': s.candidateList?.name,
          },
      ];
      final other = state.otherInProgress;
      return AgentResult.lazy(
        {
          'slots': slots,
          'otherInProgress': [for (final e in other) entryJson(state, e)],
        },
        () => [
          if (state.slots.isEmpty) 'No slots yet (media slot add).',
          for (final s in state.slots) ...[
            '${s.name}${s.open ? ' · open' : ''}',
            for (final e in s.filling) '  ${entryLine(state, e)}',
            if (s.open)
              s.candidate == null
                  ? '  next: none'
                  : '  next: ${entryLine(state, s.candidate!)}'
                        '${s.candidateList == null ? '' : ' (from ${s.candidateList!.name})'}',
          ],
          if (other.isNotEmpty) ...[
            'Other in progress',
            for (final e in other) '  ${entryLine(state, e)}',
          ],
        ].join('\n'),
      );
    },
  ),
  AgentCommand(
    'media lists',
    'Lists by priority with progress and Next.',
    CommandKind.read,
    const [],
    (call) async {
      final page = Page.of(
        mediaState(call).lists,
        limit: call.integer('limit'),
        cursor: call.string('cursor'),
        query: 'media lists',
      );
      return AgentResult.lazy(
        {
          'total': page.total,
          'lists': page.rows.map(listJson).toList(),
          'next': page.next,
        },
        () => capText(
          [
            for (final l in page.rows)
              '${shortId(l.id)} ${l.name} (${l.kind}) · ${l.done} of ${l.total} done'
                  '${l.next == null ? '' : ' · Next: ${l.next!.title}'}',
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
    'One list in order: members, Next, excluded, notes.',
    CommandKind.read,
    const [_listArg],
    (call) async {
      final state = mediaState(call);
      final l = resolveList(call, call.require('list'));
      // Members page like any agent list (a long Other list passes the
      // 32 KB cap); the excluded group is small and comes on every page.
      final page = Page.of(
        l.members,
        limit: call.integer('limit'),
        cursor: call.string('cursor'),
        query: 'media list ${l.id}',
      );
      final excludedLine = l.excluded.isEmpty
          ? null
          : 'Excluded (listed last): '
                '${l.excluded.map((m) => m.entry.title).join('; ')}';
      return AgentResult.lazy(
        {
          ...listJson(l),
          'notes': l.notes,
          'members': [
            for (final m in page.rows)
              {
                ...entryJson(state, m.entry),
                'isNext': l.next?.id == m.entry.id,
                'manualPosition': m.manualPosition,
              },
          ],
          'excluded': [
            for (final m in l.excluded)
              {
                ...entryJson(state, m.entry),
                'manualPosition': m.manualPosition,
              },
          ],
          'next': page.next,
        },
        () {
          final leading = [?(l.notes.isEmpty ? null : l.notes), ?excludedLine];
          return capText(
            [
              ...leading,
              for (final m in page.rows)
                '${l.next?.id == m.entry.id ? '→' : ' '} ${entryLine(state, m.entry)}',
            ],
            header: '${l.name} (${l.kind}) · ${l.done} of ${l.total} done',
            page: page,
            leading: leading.length,
          );
        },
        nextAfter: page.after,
      );
    },
    paged: true,
  ),
  AgentCommand(
    'media show',
    'One entry: both layers, slots, lists, playthroughs, notes, ownership.',
    CommandKind.read,
    const [_entryArg],
    (call) async {
      final state = mediaState(call);
      final e = resolveEntry(call, call.require('entry'));
      return AgentResult.lazy(
        entryJson(state, e, full: true),
        () => [
          entryLine(state, e),
          'id ${e.id} · rev ${entryRev(e)} · ${e.type} · ${e.status}'
              '${e.who.isEmpty ? '' : ' · ${e.who.join(' + ')}'}',
          for (final p in e.playthroughs)
            '  ${p.started ?? '?'} → ${p.finished ?? (p.ended == 'open' ? 'now' : '?')} · ${p.level} · ${p.ended}'
                '${p.minutes == null ? '' : ' · ${_hoursText(p.minutes)} h'}'
                '${p.verdict == null ? '' : ' · ${p.verdict}'}',
          for (final n in e.notes) '  note ${n.date ?? ''}: ${n.text}',
        ].join('\n'),
      );
    },
  ),
  AgentCommand(
    'media search',
    'Entries matching title, part-of, notes or developer.',
    CommandKind.read,
    [
      const AgentArg(
        'query',
        'string',
        'Search text (empty: all).',
        positional: true,
      ),
      const AgentArg(
        'status',
        'string',
        'Only this status.',
        choices: mediaStatuses,
      ),
      const AgentArg('type', 'string', 'Only this type.', choices: mediaTypes),
      const AgentArg('who', 'string', 'Only entries with this person.'),
      const AgentArg('max', 'integer', 'Maximum rows (default 50).'),
    ],
    (call) async {
      final state = mediaState(call);
      final all = state.search(
        call.string('query') ?? '',
        status: call.string('status'),
        type: call.string('type'),
        who: call.string('who'),
      );
      final shown = all.take(call.integer('max') ?? 50).toList();
      return AgentResult.lazy(
        {
          'total': all.length,
          'entries': [for (final e in shown) entryJson(state, e)],
        },
        () => [
          for (final e in shown) entryLine(state, e),
          if (all.length > shown.length) '… ${all.length - shown.length} more',
        ].join('\n'),
      );
    },
  ),
  AgentCommand(
    'media add',
    'Add an entry (Backlog game by default), optionally to lists.',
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
      const AgentArg(
        'status',
        'string',
        'Status (default Backlog).',
        choices: mediaStatuses,
      ),
      const AgentArg('who', 'string', 'Person (default Lee).', repeated: true),
      const AgentArg('part-of', 'string', 'Groups consecutive list rows.'),
      const AgentArg('added', 'string', 'Date added (default today).'),
      const AgentArg('list', 'string', 'Append to this list.', repeated: true),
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
        throw const AgentFailure(
          'validation',
          '--request-id must be a UUID.',
          details: {'field': 'request-id', 'error': 'invalid'},
        );
      }
      final id = request == null
          ? newMediaId()
          : const Uuid().v5(request, 'media-entry');
      final manual = _layerSets(call);
      final lists = [
        for (final l in call.strings('list')) resolveList(call, l),
      ];
      final added = _date(call, 'added', todayDefault: true);
      final before = ownHead(call);
      await _apply(call, (state) {
        if (state.entries.containsKey(id)) return const [];
        final status = call.string('status') ?? 'Backlog';
        return [
          addEntryChange(
            id: id,
            title: call.require('title'),
            type: call.string('type') ?? 'Game',
            status: status,
            partOf: call.string('part-of'),
            who: call.strings('who').isEmpty
                ? const ['Lee']
                : call.strings('who'),
            added: added,
          ),
          if (manual.isNotEmpty)
            MediaChange('entry.edit', id, {'manual': manual}),
          for (final l in lists)
            listChange(
              l.id,
              members: [
                {
                  'entry': id,
                  'in': true,
                  'excluded': false,
                  'manualPosition':
                      [
                        for (final m in [...l.members, ...l.excluded])
                          m.manualPosition ?? 0,
                      ].fold<int>(-1, (a, b) => a > b ? a : b) +
                      1,
                },
              ],
            ),
        ];
      });
      return mediaWriteResult(call, before, 'Added ${call.require('title')}.', [
        id,
        for (final l in lists) l.id,
      ]);
    },
  ),
  AgentCommand(
    'media edit',
    'Edit an entry: base fields, manual layer (--set / --use-auto) and slot overrides.',
    CommandKind.write,
    [
      _entryArg,
      const AgentArg('title', 'string', 'New title.'),
      const AgentArg('type', 'string', 'Type.', choices: mediaTypes),
      const AgentArg('part-of', 'string', 'Part of (empty clears).'),
      const AgentArg(
        'who',
        'string',
        'People (replaces the set).',
        repeated: true,
      ),
      const AgentArg('added', 'string', 'Date added, YYYY-MM-DD or unknown.'),
      const AgentArg('parked-reason', 'string', 'Why it is parked.'),
      _setArg,
      const AgentArg(
        'use-auto',
        'string',
        'Remove the manual value of this field (ids.<source> for one ID).',
        repeated: true,
      ),
      const AgentArg(
        'slot',
        'string',
        'Slot override: <slot>=on|off|auto (auto removes the override).',
        repeated: true,
      ),
      const AgentArg('delete', 'boolean', 'Delete the entry.'),
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final manual = _layerSets(call);
      final slots = _slotSets(call);
      final partOf = call.string('part-of');
      final values = <String, Object?>{
        if (call.string('title') != null) 'title': call.string('title')!.trim(),
        if (call.string('type') != null) 'type': call.string('type'),
        if (partOf != null) 'partOf': partOf.isEmpty ? null : partOf,
        if (call.strings('who').isNotEmpty)
          'who': sortedPeople(call.strings('who')),
        if (call.string('added') != null) 'added': _date(call, 'added'),
        if (call.string('parked-reason') != null)
          'parkedReason': call.string('parked-reason'),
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
        final change = editEntryChange(
          state,
          e.id,
          values: values,
          manual: manual,
          useAuto: call.strings('use-auto'),
          slots: slots,
        );
        return [?change];
      }, guard: guard);
      return mediaWriteResult(call, before, 'Edited ${e.title}.', [e.id]);
    },
    destructive: true,
  ),
  AgentCommand(
    'media status',
    'Start, park, finish, drop or move back to backlog (with the playthrough).',
    CommandKind.write,
    [
      _entryArg,
      const AgentArg(
        'action',
        'string',
        'What happened.',
        required: true,
        positional: true,
        choices: ['start', 'park', 'finish', 'drop', 'backlog'],
      ),
      const AgentArg(
        'date',
        'string',
        'Date: YYYY-MM-DD, YYYY-MM or YYYY (default today; "unknown" allowed).',
      ),
      const AgentArg('reason', 'string', 'Why it is parked.'),
      const AgentArg(
        'level',
        'string',
        'Completion level (finish).',
        choices: mediaLevels,
      ),
      const AgentArg(
        'verdict',
        'string',
        'Optional verdict (finish).',
        choices: mediaVerdicts,
      ),
      const AgentArg('hours', 'string', 'Hours played.'),
      const AgentArg('platform', 'string', 'Platform played on.'),
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final action = MediaStatusAction.values.byName(call.require('action'));
      final date = _date(call, 'date', todayDefault: true, partial: true);
      final minutes = _minutesArg(call);
      final before = ownHead(call);
      await _apply(
        call,
        (state) => statusChanges(
          state,
          e.id,
          action,
          date: date,
          reason: call.string('reason'),
          level: call.string('level'),
          verdict: call.string('verdict'),
          minutes: minutes,
          platform: call.string('platform'),
        ),
        guard: guard,
      );
      final now = mediaState(call).entries[e.id]!;
      return mediaWriteResult(call, before, '${e.title}: ${now.status}.', [
        e.id,
      ]);
    },
  ),
  AgentCommand(
    'media note add',
    'Add a dated note to an entry (markdown links allowed).',
    CommandKind.write,
    [
      _entryArg,
      const AgentArg(
        'text',
        'string',
        'Note text (up to 20,000 characters).',
        required: true,
      ),
      const AgentArg('date', 'string', 'Date (default today).'),
      const AgentArg(
        'playthrough',
        'string',
        'Playthrough ID this note is about.',
      ),
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final id = newMediaId();
      final date = _date(call, 'date', todayDefault: true);
      final before = ownHead(call);
      await _apply(
        call,
        (state) => [
          noteChange(state, e.id, {
            'id': id,
            'date': date,
            'text': call.require('text'),
            'playthrough': call.string('playthrough'),
          }),
        ],
      );
      return mediaWriteResult(
        call,
        before,
        'Note added to ${e.title}.',
        [e.id],
        extra: {'note': id},
      );
    },
  ),
  AgentCommand(
    'media note edit',
    'Edit or delete one note of an entry.',
    CommandKind.write,
    [
      _entryArg,
      const AgentArg(
        'note',
        'string',
        'Note ID or 8+ character prefix.',
        required: true,
        positional: true,
      ),
      const AgentArg('text', 'string', 'New text.'),
      const AgentArg('date', 'string', 'New date (or unknown).'),
      const AgentArg('delete', 'boolean', 'Delete the note.'),
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final note = resolveId(
        call.require('note'),
        e.notes.map((n) => n.id),
        'note',
      );
      final fields = <String, Object?>{
        'id': note,
        if (call.string('text') != null) 'text': call.string('text'),
        if (call.string('date') != null) 'date': _date(call, 'date'),
        if (call.flag('delete')) 'deleted': true,
      };
      if (fields.length == 1) {
        throw const AgentFailure(
          'validation',
          'Give --text, --date or --delete.',
        );
      }
      final before = ownHead(call);
      await _apply(
        call,
        (state) => [noteChange(state, e.id, fields)],
        guard: guard,
      );
      return mediaWriteResult(call, before, 'Note changed on ${e.title}.', [
        e.id,
      ]);
    },
    destructive: true,
  ),
  AgentCommand(
    'media playthrough edit',
    'Correct or add a playthrough (dates, level, verdict, hours, platform).',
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
      const AgentArg(
        'started',
        'string',
        'Start date: YYYY-MM-DD, YYYY-MM or YYYY (or unknown).',
      ),
      const AgentArg(
        'finished',
        'string',
        'End date: YYYY-MM-DD, YYYY-MM or YYYY (or unknown).',
      ),
      const AgentArg(
        'level',
        'string',
        'Completion level.',
        choices: mediaLevels,
      ),
      const AgentArg('verdict', 'string', 'Verdict.', choices: mediaVerdicts),
      const AgentArg('ended', 'string', 'How it ended.', choices: mediaEndings),
      const AgentArg('hours', 'string', 'Hours played.'),
      const AgentArg('platform', 'string', 'Platform.'),
      const AgentArg('delete', 'boolean', 'Delete the playthrough.'),
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final input = call.require('playthrough');
      final isNew = input == 'new';
      final id = isNew
          ? newMediaId()
          : resolveId(
              input,
              e.playthroughs.map((p) => p.id).whereType<String>(),
              'playthrough',
            );
      final minutes = _minutesArg(call);
      final fields = <String, Object?>{
        'id': id,
        if (isNew) ...{
          'started': null,
          'finished': null,
          'level': 'unknown',
          'verdict': null,
          'ended': 'finished',
          'minutes': null,
          'platform': null,
        },
        if (call.string('started') != null)
          'started': _date(call, 'started', partial: true),
        if (call.string('finished') != null)
          'finished': _date(call, 'finished', partial: true),
        if (call.string('level') != null) 'level': call.string('level'),
        if (call.string('verdict') != null) 'verdict': call.string('verdict'),
        if (call.string('ended') != null) 'ended': call.string('ended'),
        'minutes': ?minutes,
        if (call.string('platform') != null)
          'platform': call.string('platform'),
        if (call.flag('delete')) 'deleted': true,
      };
      if (fields.length == 1) {
        throw const AgentFailure('validation', 'Nothing to change.');
      }
      final before = ownHead(call);
      await _apply(
        call,
        (state) => [playthroughChange(state, e.id, fields)],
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
  AgentCommand(
    'media owned',
    'Add, change or delete an owned copy (platform, physical/digital).',
    CommandKind.write,
    [
      _entryArg,
      const AgentArg('platform', 'string', 'Platform.'),
      const AgentArg('format', 'string', 'Format.', choices: mediaOwnedFormats),
      const AgentArg(
        'id',
        'string',
        'Existing copy ID or prefix (omit to add).',
      ),
      const AgentArg('delete', 'boolean', 'Delete the copy.'),
      _ifRev,
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final guard = _entryGuard(call, e);
      final existing = call.string('id');
      final id = existing == null
          ? newMediaId()
          : resolveId(existing, e.owned.map((o) => o.id), 'copy');
      if (existing == null && call.string('platform') == null) {
        throw const AgentFailure('validation', 'A new copy needs --platform.');
      }
      final fields = <String, Object?>{
        'id': id,
        if (call.string('platform') != null)
          'platform': call.string('platform'),
        if (call.string('format') != null || existing == null)
          'format': call.string('format') ?? 'unknown',
        if (call.flag('delete')) 'deleted': true,
      };
      final before = ownHead(call);
      await _apply(
        call,
        (state) => [ownedChange(state, e.id, fields)],
        guard: guard,
      );
      return mediaWriteResult(
        call,
        before,
        'Ownership changed on ${e.title}.',
        [e.id],
        extra: {'owned': id},
      );
    },
    destructive: true,
  ),
  AgentCommand(
    'media list add',
    'Create a list (Series and Developer lists sort by release date).',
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
        'position',
        'integer',
        'Priority position (default last).',
      ),
    ],
    (call) async {
      final id = newMediaId();
      final before = ownHead(call);
      await _apply(
        call,
        (state) => [
          listChange(
            id,
            values: {
              'name': call.require('name').trim(),
              'kind': call.string('kind') ?? 'Other',
              'notes': call.string('notes') ?? '',
              'position':
                  call.integer('position') ?? nextListPosition(state) * 1024,
            },
          ),
        ],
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
    'Rename, re-kind, annotate, move (priority) or delete a list.',
    CommandKind.write,
    [
      _listArg,
      const AgentArg('name', 'string', 'New name.'),
      const AgentArg('kind', 'string', 'Kind.', choices: mediaListKinds),
      const AgentArg('notes', 'string', 'Notes (replaces).'),
      const AgentArg('position', 'integer', 'Raw priority position.'),
      const AgentArg(
        'move-to',
        'integer',
        'Move to this 1-based place among lists.',
      ),
      const AgentArg('delete', 'boolean', 'Delete the list (entries stay).'),
    ],
    (call) async {
      final l = resolveList(call, call.require('list'));
      final values = <String, Object?>{
        if (call.string('name') != null) 'name': call.string('name')!.trim(),
        if (call.string('kind') != null) 'kind': call.string('kind'),
        if (call.string('notes') != null) 'notes': call.string('notes'),
        if (call.integer('position') != null)
          'position': call.integer('position'),
        if (call.flag('delete')) 'deleted': true,
      };
      final moveTo = call.integer('move-to');
      if (values.isEmpty && moveTo == null) {
        throw const AgentFailure('validation', 'Nothing to change.');
      }
      final before = ownHead(call);
      await _apply(
        call,
        (state) => [
          if (values.isNotEmpty) listChange(l.id, values: values),
          if (moveTo != null) ...moveListChanges(state, l.id, moveTo - 1),
        ],
      );
      return mediaWriteResult(call, before, 'List ${l.name} changed.', [l.id]);
    },
    destructive: true,
  ),
  AgentCommand(
    'media list member',
    'Add, remove, exclude/include or reposition an entry in a list.',
    CommandKind.write,
    [
      _listArg,
      _entryArg,
      const AgentArg('remove', 'boolean', 'Remove it from the list.'),
      const AgentArg(
        'excluded',
        'boolean',
        'Exclude (true) or include (false).',
      ),
      const AgentArg(
        'position',
        'integer',
        'Manual position (Other lists order; release-date ties in Series/Developer).',
      ),
    ],
    (call) async {
      final l = resolveList(call, call.require('list'));
      final e = resolveEntry(call, call.require('entry'));
      final present = [
        ...l.members,
        ...l.excluded,
      ].any((m) => m.entry.id == e.id);
      final member = <String, Object?>{
        'entry': e.id,
        if (call.flag('remove')) 'in': false else if (!present) 'in': true,
        if (call.args['excluded'] != null) 'excluded': call.args['excluded'],
        if (!present && call.args['excluded'] == null && !call.flag('remove'))
          'excluded': false,
        if (call.integer('position') != null)
          'manualPosition': call.integer('position')
        else if (!present && !call.flag('remove'))
          'manualPosition':
              [
                for (final m in [...l.members, ...l.excluded])
                  m.manualPosition ?? 0,
              ].fold<int>(-1, (a, b) => a > b ? a : b) +
              1,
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
  ),
  AgentCommand(
    'media slot add',
    'Create a rotation slot (Series takes the top Series list Next).',
    CommandKind.write,
    [
      const AgentArg(
        'name',
        'string',
        'Slot name.',
        required: true,
        positional: true,
      ),
      const AgentArg('position', 'integer', 'Order (default last).'),
      const AgentArg(
        'candidates',
        'string',
        'How an empty slot suggests: tags (default) or series.',
        choices: mediaSlotCandidates,
      ),
      const AgentArg(
        'key',
        'string',
        'Stable key: the slot ID is derived from it, so a retry is a no-op.',
      ),
    ],
    (call) async {
      final name = call.require('name').trim();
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
                  'position':
                      call.integer('position') ?? nextSlotPosition(state),
                  'candidates':
                      call.string('candidates') ??
                      (name.toLowerCase() == 'series' ? 'series' : 'tags'),
                }),
              ],
      );
      return mediaWriteResult(call, before, 'Slot $name added.', [id]);
    },
  ),
  AgentCommand(
    'media auto',
    'Enrichment: set automatic-layer facts; never changes manual values; writes only real changes.',
    CommandKind.write,
    [
      _entryArg,
      _setArg,
      const AgentArg(
        'auto-slot',
        'string',
        'Automatic slot tag (repeat for each; replaces the automatic set).',
        repeated: true,
      ),
      const AgentArg(
        'no-auto-slots',
        'boolean',
        'Clear the automatic slot set.',
      ),
    ],
    (call) async {
      final e = resolveEntry(call, call.require('entry'));
      final auto = _layerSets(call);
      final names = call.strings('auto-slot');
      final slots = call.flag('no-auto-slots')
          ? <String>[]
          : names.isEmpty
          ? null
          : [for (final n in names) resolveSlot(call, n).id];
      final before = ownHead(call);
      await _apply(call, (state) {
        final change = autoEntryChange(
          state,
          e.id,
          auto: auto,
          autoSlots: slots,
        );
        return [?change];
      });
      return mediaWriteResult(call, before, 'Automatic facts for ${e.title}.', [
        e.id,
      ]);
    },
  ),
  AgentCommand(
    'media import',
    'Import a tandemlog.media-import-plan: each plan action is one action and one Undo (dry run first).',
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
      try {
        plan = MediaImportPlan.decode(
          call.options.purchasePlanBytes ??
              await readAgentInput(call.require('plan'), 'plan'),
        );
      } on FormatException catch (e) {
        throw AgentFailure(
          'validation',
          'Invalid media import plan: ${e.message}',
          details: {'field': 'plan', 'error': 'invalid'},
        );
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
              today: mediaCivilDate(DateTime.now()),
            );
            report = r;
            return changes;
          },
          guard: first ? call.commitGuard(() => true) : () => true,
          provenance: plan.provenance(action.index),
        );
        if (written.isNotEmpty) {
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
          'sourceSha256': plan.sourceSha256,
          'steps': [for (final r in reports) r.toJson()],
          'undo': [for (final a in actions) 'tandemlog-cli media undo $a'],
        },
        [
          'Media import ${plan.planHash.substring(0, 12)} · ${actions.length} action(s) written',
          for (final r in reports)
            '${r.index + 1}. ${r.label}: ${r.toJson()['status']} · entries +${r.entriesNew.length} (${r.entriesPresent.length} present) · lists +${r.listsNew.length} · slots +${r.slotsNew.length} · edits ${r.edits.length}',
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
