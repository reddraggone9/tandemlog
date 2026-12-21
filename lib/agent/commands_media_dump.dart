import 'dart:convert';
import 'dart:io';

import '../media/media_state.dart';
import 'command.dart';
import 'commands_media.dart' show mediaState;
import 'commands_read.dart' show people;

/// Dev-only (vex/media-dump, never released): the whole Media projection as
/// one JSON document, for exporting a workspace's media state to a dataset
/// outside the app. Writes nothing.
List<AgentCommand> mediaDumpCommands() => [
  AgentCommand(
    'media dump',
    'Dev: the whole Media projection as JSON (entries incl. deleted, lists, runs, queues, slots, sources, setting names). Writes nothing.',
    CommandKind.read,
    const [
      AgentArg('out', 'string', 'File to write the JSON to.', required: true),
    ],
    (call) async {
      final s = mediaState(call);
      Map<String, Object?> member(MediaMember m) => {
        'entry': m.entry.id,
        if (m.excluded) 'excluded': true,
        if (m.manualPosition != null) 'manualPosition': m.manualPosition,
        if (m.after != null) 'after': m.after,
        if (m.automatic) 'automatic': true,
        if (m.manual) 'manual': true,
        if (m.addon) 'addon': true,
      };
      final entries = s.entries.values.toList()
        ..sort((a, b) => a.id.compareTo(b.id));
      final lists = s.lists.toList()..sort((a, b) => a.id.compareTo(b.id));
      final runs = s.runs.toList()..sort((a, b) => a.id.compareTo(b.id));
      final queues = s.queues.values.toList()
        ..sort((a, b) => a.id.compareTo(b.id));
      final slots = s.slots.toList()..sort((a, b) => a.id.compareTo(b.id));
      final doc = <String, Object?>{
        'format': 'tandemlog.media-dump',
        'version': 1,
        'today': s.today,
        'people': people(call),
        'entries': [
          for (final e in entries)
            {
              ...e.toJson(),
              'playthroughs': [
                for (final p in e.playthroughs)
                  if (!p.derived) {...p.toJson(), 'order': p.order},
              ],
              'notesText': e.notesText,
              'ownedAuto': [
                for (final o in e.owned)
                  if (o.automatic) {...o.toAutoJson(), 'source': o.source},
              ],
            },
        ],
        'lists': [
          for (final l in lists)
            {
              ...l.toJson(),
              'legacyNotes': l.legacyNotes,
              'automatic': [...l.automatic]..sort(),
              'membersFull': [for (final m in l.members) member(m)],
              'excludedFull': [for (final m in l.excluded) member(m)],
              'hiddenFull': [for (final m in l.hidden) member(m)],
            },
        ],
        'runs': [
          for (final r in runs)
            {
              ...r.toJson(),
              'chosen': Map.fromEntries(
                r.chosen.entries.toList()
                  ..sort((a, b) => a.key.compareTo(b.key)),
              ),
              // Every entry saved for last (rc.11), members or not: toJson()
              // lists only current members, so a hidden list member's mark
              // would not survive a dataset readback.
              if (r.last.isNotEmpty) 'last': (r.last.toList()..sort()),
            },
        ],
        'queues': [
          for (final q in queues)
            {
              'id': q.id,
              'queue': q.queue,
              'people': q.people,
              'rows': [
                for (final r in q.rows)
                  {
                    'target': r.target,
                    'kind': r.kind,
                    'position': r.position,
                    if (r.saved) 'saved': true,
                  },
              ],
            },
        ],
        'slots': [for (final x in slots) x.toJson()],
        'sources': [
          for (final k in (s.sources.keys.toList()..sort()))
            s.sources[k]!.toJson(),
        ],
        'settingsSet': [...s.settingsSet]..sort(),
      };
      final out = call.string('out')!;
      File(
        out,
      ).writeAsStringSync(const JsonEncoder.withIndent(' ').convert(doc));
      final summary = <String, Object?>{
        'out': out,
        'entries': entries.length,
        'lists': lists.length,
        'runs': runs.length,
        'queues': queues.length,
        'slots': slots.length,
      };
      return AgentResult.lazy(summary, () => summary.toString());
    },
  ),
];
