import 'dart:convert';

import '../domain/event.dart';
import '../text/native_text_engine.dart';
import 'media_changes.dart';
import 'media_notes.dart';
import 'media_record.dart';
import 'media_state.dart';

/// Moving older notes into the one notes field (design/media.md §2 "Notes",
/// request 2026-12-13: "I was imagining more of a single, undated notes field";
/// dates belong on playthroughs). Dated entry notes and a list's whole-value
/// notes are joined into the field in the order the app showed them, without
/// their dates. A decisions file can instead turn a note that describes a
/// playthrough into that playthrough's facts, replace a note's text, or drop
/// it. Nothing is lost: the earlier records stay in history.

/// What to do with one older note, by note ID.
class MediaNoteDecision {
  const MediaNoteDecision({this.playthrough, this.text, this.drop = false});

  /// Fields of a `playthrough.edit` (an existing playthrough's `id`, or none
  /// for a new one, whose ID is derived from the note's).
  final Map<String, Object?>? playthrough;

  /// The note's text in the field instead of its own (e.g. keeping a date).
  final String? text;

  /// Leave the note out of the field.
  final bool drop;

  /// The note leaves the field (dropped, or became playthrough facts).
  bool get keepsNothing => drop || (playthrough != null && text == null);
}

/// Format: `{"version": 1, "notes": {"NOTE-ID": {"playthrough": {...}} |
/// {"text": "..."} | {"drop": true}}}`; a playthrough decision may also give
/// `text` to keep a line in the field.
Map<String, MediaNoteDecision> decodeMediaNoteDecisions(List<int> bytes) {
  final Object? json;
  try {
    json = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw const MediaInputFailure('The decisions file is not JSON.');
  }
  if (json is! Map ||
      json['version'] != 1 ||
      json['notes'] is! Map ||
      json.keys.any((k) => k != 'version' && k != 'notes')) {
    throw const MediaInputFailure(
      'Decisions need {"version": 1, "notes": {...}}.',
    );
  }
  final out = <String, MediaNoteDecision>{};
  for (final e in (json['notes'] as Map).entries) {
    final v = e.value;
    if (e.key is! String ||
        !isCanonicalId(e.key) ||
        v is! Map ||
        v.isEmpty ||
        v.keys.any((k) => !{'playthrough', 'text', 'drop'}.contains(k)) ||
        (v.containsKey('playthrough') && v['playthrough'] is! Map) ||
        (v.containsKey('text') && v['text'] is! String) ||
        (v.containsKey('drop') && v['drop'] != true) ||
        (v['drop'] == true && v.length != 1)) {
      throw MediaInputFailure('Decision for note ${e.key} is not valid.');
    }
    out[e.key as String] = MediaNoteDecision(
      playthrough: v['playthrough'] == null
          ? null
          : Map<String, Object?>.from(v['playthrough'] as Map),
      text: v['text'] as String?,
      drop: v['drop'] == true,
    );
  }
  return out;
}

/// One entry or list that still has older notes.
class MediaNotesMigrationItem {
  MediaNotesMigrationItem(this.subject, this.list, this.title, this.notes);
  final String subject, title;
  final bool list;

  /// Entry notes as shown (newest first, undated last); a list has one.
  final List<MediaNote> notes;

  Map<String, Object?> toJson(Map<String, MediaNoteDecision> decisions) => {
    'subject': subject,
    'kind': list ? 'list' : 'entry',
    'title': title,
    'notes': [
      for (final n in notes)
        {
          if (!list) 'id': n.id,
          'date': ?n.date,
          'playthrough': ?n.playthrough,
          'decision': switch (decisions[n.id]) {
            null => 'join',
            final d when d.drop => 'drop',
            final d when d.playthrough != null => 'playthrough',
            _ => 'replace',
          },
          'chars': n.text.length,
          'firstLine': n.text.split('\n').first,
        },
    ],
  };
}

/// Every entry and list (not deleted) whose notes still include older ones.
List<MediaNotesMigrationItem> mediaNotesToMigrate(MediaState state) => [
  for (final e in state.entries.values)
    if (!e.deleted && e.legacyNotes.isNotEmpty)
      MediaNotesMigrationItem(e.id, false, e.title, e.legacyNotes),
  for (final l in state.lists)
    if (l.legacyNotes.isNotEmpty)
      MediaNotesMigrationItem(l.id, true, l.name, [
        MediaNote(l.id, null, l.legacyNotes, null),
      ]),
]..sort((a, b) => a.subject.compareTo(b.subject));

/// The changes that move [item]'s older notes into its field, from [state].
List<MediaChange> mediaNotesMigrationChanges(
  NativeTextEngine engine,
  MediaState state,
  MediaNotesMigrationItem item,
  Map<String, MediaNoteDecision> decisions,
) {
  if (item.list) {
    final base = MediaNotesBase.list(state, item.subject);
    return mediaNotesChanges(engine, base, base.text, list: true);
  }
  final e = requireEntry(state, item.subject);
  final base = MediaNotesBase.entry(state, e.id);
  final plays = <MediaChange>[];
  final kept = <String>[];
  for (final n in e.legacyNotes) {
    final d = decisions[n.id];
    if (d?.playthrough != null) {
      final fields = {...d!.playthrough!};
      fields['id'] ??= mediaDerivedId(
        'media-playthrough',
        'notes-migration:${n.id}',
      );
      plays.add(playthroughChange(state, e.id, fields));
    }
    if (d == null) {
      kept.add(n.text);
    } else if (!d.keepsNothing) {
      kept.add(d.text ?? n.text);
    }
  }
  final text = mediaJoinNotes(base.field, kept);
  return [...plays, ...mediaNotesChanges(engine, base, text, list: false)];
}
