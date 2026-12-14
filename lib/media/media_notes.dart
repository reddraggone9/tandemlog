import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../text/native_text_engine.dart';
import 'media_changes.dart';
import 'media_record.dart';
import 'media_state.dart';

/// The one undated notes field of a Media entry or list (design/media.md §2
/// "Notes"; request 2026-12-13: "a single, undated notes field"). It is the same
/// collaborative text tasks use (ADR 0010): every save is a Yrs update in an
/// `entry.notes` / `list.notes` operation, so two people editing the same
/// notes at once both keep their words. Each operation also carries the text
/// its author saw after saving and the last notes operation it built on
/// (`after`): while the operations form one chain, the field is simply the
/// newest operation's text and no native call is needed; only concurrent
/// edits are merged in the native engine.

/// Visible bound of a merged field while reading. A merge of two full fields
/// can exceed the 20,000 a save may write; reading still shows it all.
const _readVisibleUtf16 = 200000;

final _seeds = Expando<NativeTextState>();

NativeTextState _emptySeed(NativeTextEngine engine) =>
    _seeds[engine] ??= NativeTextState.parse(engine.seedText('').encoded);

/// The native actor of one save, derived from what it is (subject, the
/// operations it builds on and the text it saves): a dry run and its commit
/// write the same bytes, and the same save made twice from the same base is
/// one edit when merged, never a duplicate. 3..2^53-1 (1 is the seed's, 2
/// the materializer's).
int _actorFor(String key) {
  final d = sha256.convert(utf8.encode('tandemlog:media-notes-actor:v1\n$key'));
  var v = 0;
  for (var i = 0; i < 7; i++) {
    v = v * 256 + d.bytes[i];
  }
  v &= 0x1fffffffffffff;
  return v < 3 ? v + 3 : v;
}

NativeTextLimits get _limits =>
    const NativeTextLimits(visibleUtf16: _readVisibleUtf16);

/// Merge [ops] (one subject's notes operations, canonical order) natively.
String mediaMergeNotes(NativeTextEngine engine, List<MediaRecord> ops) {
  final m = engine.createMaterializer(
    seed: _emptySeed(engine),
    limits: _limits,
  );
  try {
    var text = '';
    for (final op in ops) {
      text = m.apply(NativeTextUpdate.parse(op.value['update'])).text;
    }
    return text;
  } finally {
    m.close();
  }
}

/// A projection merge function backed by [engine] (null: the newest save's
/// text wins, for readers without the native library).
MediaNotesMerge? mediaNotesMerge(NativeTextEngine? engine) =>
    engine == null ? null : (ops) => mediaMergeNotes(engine, ops);

/// The one update that turns the field as [base] (its operations' updates)
/// leaves it into [next].
String _updateFrom(
  NativeTextEngine engine,
  Iterable<String> base,
  String next, {
  required String key,
  String? expect,
}) {
  final doc = engine.createDocument(
    actorClientId: _actorFor('document\n$key'),
    limits: _limits,
    seed: NativeTextUpdate.parse(_emptySeed(engine).encoded),
  );
  try {
    for (final update in base) {
      doc.applyRemote(NativeTextUpdate.parse(update));
    }
    final draft = doc.captureDraft(actorClientId: _actorFor('save\n$key'));
    try {
      if (expect != null && draft.capturedText != expect) {
        throw StateError('Notes base differs from the text being replaced.');
      }
      draft.replaceText(next);
      return draft.prepareSave().update.encoded;
    } finally {
      draft.cancel();
    }
  } finally {
    doc.dispose();
  }
}

void _checkText(String text) {
  if (text.length > maximumMediaNote) {
    throw const MediaInputFailure('Notes are longer than 20,000 characters.');
  }
}

/// What an editor opened: the notes operations of its subject at that
/// moment. A save is a change against exactly these, so edits received while
/// the editor was open merge with it instead of being overwritten.
class MediaNotesBase {
  MediaNotesBase(this.subject, this.ops, this.field, this.legacy, this.text);
  final String subject;
  final List<MediaRecord> ops;

  /// The collaborative field alone (what [ops] merge to).
  final String field;

  /// Older notes still shown after the field (dated entry notes by ID, or a
  /// list's old notes text): a save takes them into the field.
  final List<String> legacy;

  /// What the person sees and edits: the field, then any older notes.
  final String text;

  static MediaNotesBase entry(MediaState state, String id) {
    final e = requireEntry(state, id);
    return MediaNotesBase(id, state.notesOps(id), e.notesField, [
      for (final n in e.legacyNotes) n.id,
    ], e.notesText);
  }

  static MediaNotesBase list(MediaState state, String id) {
    final l = requireList(state, id);
    return MediaNotesBase(id, state.notesOps(id), l.notesField, [
      if (l.legacyNotes.isNotEmpty) l.legacyNotes,
    ], l.notes);
  }
}

/// Save [text] as the whole notes field of an entry ([list] false) or a list.
/// Empty when nothing changes. Old dated notes or old list notes still shown
/// are taken into the field: the same action removes them.
///
/// Taking them in is its own operation (`takeIn`), made only from what the
/// view shows (the field's operations and the older notes), so every device
/// that takes the same older notes in from the same view writes the same
/// bytes and the merge keeps one copy (review 12-14: a migration beside a
/// person's edit, or two people's first edits, wrote them twice). The
/// person's own edit is a second operation on top of it.
List<MediaChange> mediaNotesChanges(
  NativeTextEngine engine,
  MediaNotesBase base,
  String text, {
  required bool list,
}) {
  _checkText(text);
  if (text == base.text && base.legacy.isEmpty) return const [];
  final family = list ? 'list.notes' : 'entry.notes';
  final after = base.ops.isEmpty ? null : base.ops.last.id;
  final updates = [for (final o in base.ops) o.value['update'] as String];
  final ids = [for (final o in base.ops) o.id];
  MediaChange op(String update, String saved, {bool takeIn = false}) {
    final value = <String, dynamic>{
      'update': update,
      'text': saved,
      'after': ?after,
      if (takeIn) 'takeIn': true,
    };
    validateMediaValue(family, base.subject, mediaNamespace, value);
    return MediaChange(family, base.subject, value);
  }

  var field = base.field;
  MediaChange? takeIn;
  if (base.legacy.isNotEmpty && base.text != base.field) {
    _checkText(base.text);
    final update = _updateFrom(
      engine,
      updates,
      base.text,
      key: ['take-in', family, base.subject, ...ids, base.text].join('\n'),
      expect: base.field,
    );
    takeIn = op(update, base.text, takeIn: true);
    updates.add(update);
    field = base.text;
  }
  final save = text == field
      ? null
      : op(
          _updateFrom(
            engine,
            updates,
            text,
            key: [
              family,
              base.subject,
              ...ids,
              if (takeIn != null) 'take-in',
              text,
            ].join('\n'),
            expect: field,
          ),
          text,
        );
  return [
    ?takeIn,
    ?save,
    if (list && base.legacy.isNotEmpty)
      listChange(base.subject, values: {'notes': ''}),
    if (!list)
      for (final id in base.legacy)
        MediaChange('note.edit', base.subject, {
          'note': {'id': id, 'deleted': true},
        }),
  ];
}

/// Undo of one notes save: a new save that takes back exactly what it did
/// (its inserted characters deleted, its deletions restored), keeping every
/// other edit, also later ones built on it (the engine's selective Undo of
/// one operation, as task text Undo). [ops] are the subject's current notes
/// operations.
MediaChange mediaNotesUndo(
  NativeTextEngine engine,
  List<MediaRecord> ops,
  MediaRecord target,
) {
  final key = ['undo', target.id, for (final o in ops) o.id].join('\n');
  final doc = engine.createDocument(
    actorClientId: _actorFor('document\n$key'),
    limits: _limits,
    seed: NativeTextUpdate.parse(_emptySeed(engine).encoded),
  );
  try {
    for (final op in ops) {
      final update = NativeTextUpdate.parse(op.value['update']);
      if (op.id == target.id) {
        doc.applyOwnedReceipt(update, operationId: target.id);
      } else {
        doc.applyRemote(update);
      }
    }
    final prepared = doc.prepareOperationUndo(operationId: target.id);
    final text = prepared.commit(receiptUpdate: prepared.update).text;
    _checkText(text);
    final value = <String, dynamic>{
      'update': prepared.update.encoded,
      'text': text,
      if (ops.isNotEmpty) 'after': ops.last.id,
      'undoes': target.id,
    };
    validateMediaValue(target.family, target.subject, mediaNamespace, value);
    return MediaChange(target.family, target.subject, value);
  } finally {
    doc.dispose();
  }
}

/// A new list: its notes go into the notes field (without an engine, a
/// reader-only caller, they are kept as the list's older notes text).
List<MediaChange> createListWithNotes(
  NativeTextEngine? engine, {
  required String id,
  required String name,
  String kind = 'Other',
  List<String> owners = const [],
  String notes = '',
}) => [
  createListChange(
    id: id,
    name: name,
    kind: kind,
    owners: owners,
    notes: engine == null ? notes : '',
  ),
  if (engine != null && notes.isNotEmpty)
    ...mediaNotesChanges(
      engine,
      MediaNotesBase(id, const [], '', const [], ''),
      notes,
      list: true,
    ),
];
