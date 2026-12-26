import 'dart:io';

import 'package:tandemlog/domain/event.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_notes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/text/native_text_engine.dart';

NativeTextEngine? _engine;

/// The native text engine notes saves need (TANDEMLOG_TEXT_LIBRARY, as the
/// task text tests use); one per test process.
NativeTextEngine get mediaTestEngine => _engine ??= NativeTextEngine(
  libraryPath: Platform.environment['TANDEMLOG_TEXT_LIBRARY'],
);

/// Invented household for Media tests: two people known by ID, names only
/// for output.
const mediaSpace = '5ace0000-0000-4000-8000-000000000001';
const writerA = '00000000-0000-4000-8000-00000000000a';
const writerB = '00000000-0000-4000-8000-00000000000b';
const kim = '00000000-0000-4000-8000-0000000000c1';
const dana = '00000000-0000-4000-8000-0000000000c2';
const testPeople = {'Kim': kim, 'Dana': dana};

String uid(int n) =>
    '00000000-0000-4000-8000-${n.toRadixString(16).padLeft(12, '0')}';

/// Person names of an import plan to the test IDs.
String testPerson(String name) =>
    testPeople[name] ?? (throw MediaInputFailure('Unknown person $name.'));

/// A `watches` value where each person watched the first N episodes of
/// season 1 ([whole]: the title itself, a film or an episode), on [day] or
/// on a day nobody knows.
Map<String, Object?> watchesOf(
  Map<String, int> episodes, {
  String? day,
  bool whole = false,
}) => {
  for (final e in episodes.entries)
    for (var n = 1; n <= e.value; n++)
      mediaWatchKey(e.key, day, whole ? null : 's1e$n'): true,
};

/// Builds chained synthetic Media records per writer with explicit clocks,
/// either raw ([op]) or from the app's change builders ([apply]).
class MediaOps {
  MediaOps({this.today = '2026-12-10'});
  String today;
  final _seq = <String, int>{};
  final _head = <String, String>{};
  final all = <MediaRecord>[];
  var _clock = 1000;

  MediaRecord op(
    String writer,
    int clock,
    String family,
    String subject,
    Map<String, dynamic> value,
  ) {
    final sequence = (_seq[writer] ?? 0) + 1;
    final record = MediaRecord(
      space: mediaSpace,
      writer: writer,
      sequence: sequence,
      clock: EventClock(BigInt.from(clock)),
      previousHash: _head[writer] ?? '0' * 64,
      family: family,
      subject: subject,
      value: value,
    );
    _seq[writer] = sequence;
    _head[writer] = record.hash;
    all.add(record);
    if (clock >= _clock) _clock = clock + 1;
    return record;
  }

  /// What is written from now on is written on [day] ("today"), by its clock.
  void clockOn(String day) =>
      _clock = DateTime.parse('$day 12:00').microsecondsSinceEpoch * 1000;

  MediaState get state => MediaState.fold(
    all,
    today: today,
    mergeNotes: mediaNotesMerge(mediaTestEngine),
  );

  /// Saves [text] as the notes field of entry (or, [list], list) [subject].
  List<MediaRecord> setNotes(
    String subject,
    String text, {
    bool list = false,
    String writer = writerA,
  }) => apply(
    (s) => mediaNotesChanges(
      mediaTestEngine,
      list ? MediaNotesBase.list(s, subject) : MediaNotesBase.entry(s, subject),
      text,
      list: list,
    ),
    writer: writer,
  );

  /// The change that saves [text] as [entry]'s notes, for a plan of several.
  static MediaChange notes(MediaState s, String entry, String text) =>
      mediaNotesChanges(
        mediaTestEngine,
        MediaNotesBase.entry(s, entry),
        text,
        list: false,
      ).single;

  /// The changes that save [text] as the notes of one playthrough.
  static List<MediaChange> runNotes(
    MediaState s,
    String entry,
    String playthrough,
    String text,
  ) => mediaNotesChanges(
    mediaTestEngine,
    MediaNotesBase.ofPlaythrough(s, entry, playthrough),
    text,
    list: false,
  );

  /// Writes the changes [plan] builds against the current state.
  List<MediaRecord> apply(
    List<MediaChange> Function(MediaState state) plan, {
    String writer = writerA,
  }) => [
    // As MediaStore.apply does.
    for (final c in settleWatchedOut(state, plan(state)))
      op(writer, _clock++, c.family, c.subject, c.value),
  ];

  /// A new entry (app Add) with optional automatic facts from [source].
  String add(
    String title, {
    String? id,
    String type = 'Game',
    String added = '2026-01-01',
    Map<String, Object?> auto = const {},
    String source = 'example',
    String writer = writerA,
  }) {
    final entry = id ?? newMediaId();
    apply(
      (s) => [
        addEntryChange(id: entry, title: title, type: type, added: added),
      ],
      writer: writer,
    );
    if (auto.isNotEmpty) {
      apply(
        (s) => [?autoEntryChange(s, entry, source: source, auto: auto)],
        writer: writer,
      );
    }
    return entry;
  }
}
