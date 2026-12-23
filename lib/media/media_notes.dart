import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../text/native_text_engine.dart';
import 'media_changes.dart';
import 'media_record.dart';
import 'media_state.dart';

/// The one undated notes field of a Media entry, list or playthrough
/// (design/media.md §2 "Notes"; request 2026-12-13: "a single, undated notes
/// field"; 2026-12-23: one per playthrough beside the entry's). It is the same
/// collaborative text tasks use (ADR 0010): every save is a Yrs update in an
/// `entry.notes` / `list.notes` / `playthrough.notes` operation, so two people
/// editing the same notes at once both keep their words. Each operation also carries the text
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
  MediaNotesBase(this.subject, this.ops, this.text, {this.playthrough});
  final String subject;
  final List<MediaRecord> ops;

  /// Whose notes, when they are a playthrough's of the entry [subject].
  final String? playthrough;

  /// The field as opened (what [ops] merge to).
  final String text;

  static MediaNotesBase entry(MediaState state, String id) {
    final e = requireEntry(state, id);
    return MediaNotesBase(id, state.notesOps(id), e.notesText);
  }

  static MediaNotesBase ofPlaythrough(
    MediaState state,
    String entry,
    String id,
  ) {
    final p = requireEntry(
      state,
      entry,
    ).playthroughs.where((p) => p.id == id).firstOrNull;
    if (p == null) {
      throw const MediaInputFailure('No such playthrough on this entry.');
    }
    return MediaNotesBase(
      entry,
      state.notesOps(mediaPlaythroughNotesField(entry, id)),
      p.notes,
      playthrough: id,
    );
  }

  static MediaNotesBase list(MediaState state, String id) {
    final l = requireList(state, id);
    return MediaNotesBase(id, state.notesOps(id), l.notes);
  }
}

/// Save [text] as the whole notes field [base] is of: a playthrough's, an
/// entry's ([list] false) or a list's. Empty when nothing changes.
List<MediaChange> mediaNotesChanges(
  NativeTextEngine engine,
  MediaNotesBase base,
  String text, {
  required bool list,
}) {
  _checkText(text);
  if (text == base.text) return const [];
  final play = base.playthrough;
  final family = play != null
      ? 'playthrough.notes'
      : list
      ? 'list.notes'
      : 'entry.notes';
  final value = <String, dynamic>{
    'playthrough': ?play,
    'update': _updateFrom(
      engine,
      [for (final o in base.ops) o.value['update'] as String],
      text,
      key: [
        family,
        base.subject,
        ?play,
        for (final o in base.ops) o.id,
        text,
      ].join('\n'),
      expect: base.text,
    ),
    'text': text,
    'after': ?base.ops.lastOrNull?.id,
  };
  validateMediaValue(family, base.subject, mediaNamespace, value);
  return [MediaChange(family, base.subject, value)];
}

/// The first save of the notes field of a [subject] (or of its [playthrough])
/// written in the same action (a new list, an import); empty for no text.
List<MediaChange> newMediaNotes(
  NativeTextEngine? engine,
  String subject,
  String text, {
  required bool list,
  String? playthrough,
}) => text.isEmpty
    ? const []
    : mediaNotesChanges(
        engine ??
            (throw const MediaInputFailure(
              'Notes need the native text engine.',
            )),
        MediaNotesBase(subject, const [], '', playthrough: playthrough),
        text,
        list: list,
      );

/// Undo of one notes save: a new save that takes back exactly what it did
/// (its inserted characters deleted, its deletions restored), keeping every
/// other edit, also later ones built on it (the engine's selective Undo of
/// one operation, as task text Undo). [ops] are the field's current notes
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
      'playthrough': ?target.value['playthrough'],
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

/// A new list with its notes.
List<MediaChange> createListWithNotes(
  NativeTextEngine? engine, {
  required String id,
  required String name,
  String kind = 'Other',
  List<String> owners = const [],
  String notes = '',
}) => [
  createListChange(id: id, name: name, kind: kind, owners: owners),
  ...newMediaNotes(engine, id, notes, list: true),
];
