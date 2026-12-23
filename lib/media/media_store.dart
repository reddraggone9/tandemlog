import '../storage/unified_history.dart';
import '../text/native_text_engine.dart';
import '../storage/unified_record.dart';
import '../storage/workspace_view.dart';
import 'media_changes.dart';
import 'media_notes.dart';
import 'media_record.dart';
import 'media_state.dart';

/// A caller precondition failed after fresh admission; nothing was appended.
class StaleMediaState implements Exception {
  const StaleMediaState();
  @override
  String toString() => 'The media item changed before the write.';
}

class _EmptyMediaPlan implements Exception {
  const _EmptyMediaPlan();
}

String mediaCivilDate(DateTime local) =>
    '${local.year.toString().padLeft(4, '0')}-'
    '${local.month.toString().padLeft(2, '0')}-'
    '${local.day.toString().padLeft(2, '0')}';

/// The Media module handle on the shared history and profile queue. Its
/// projection is staged with Task and Food admission and published after it
/// commits; nothing Media-specific is stored privately.
class MediaStore {
  MediaStore._(this.unified, this._lease);
  final UnifiedHistory unified;
  final String _lease;
  MediaState _state = MediaState.empty();
  MediaState get state => _state;
  String get space => unified.manifest.space;
  String get writer => unified.writer;
  final _changes = WorkspaceChanges();
  void Function() listen(void Function() listener) => _changes.listen(listener);
  bool _closed = false;
  Future<void> _operations = Future<void>.value();
  Future<void>? _closing;
  int _foldedCount = -1;
  String _foldedDay = '';
  List<MediaRecord> _records = const [];

  /// Admitted Media operations, in admission order.
  List<MediaRecord> get records => _records;

  /// Test/perf counters: projection updates and the last update's duration.
  int folds = 0, lastStageMicroseconds = 0;

  /// The local civil date the projection uses for "released".
  String today() => mediaCivilDate(unified.now().toLocal());

  static Future<MediaStore> openUnified(UnifiedHistory history) async {
    final lease = 'media:app5:${history.folder.location}';
    history.profile.acquireWorkspace(lease);
    final store = MediaStore._(history, lease);
    try {
      await history.profile.serialize(() async {
        history.attachProjectionInProfileQueue(store, store._stage);
      });
      return store;
    } catch (_) {
      history.profile.releaseWorkspace(lease);
      rethrow;
    }
  }

  late final _projection = MediaProjection(
    mergeNotes: mediaNotesMerge(unified.textEngine),
  );

  /// Instrumentation of the incremental projection.
  MediaProjection get projection => _projection;

  void Function() _stage(UnifiedSnapshot snapshot) {
    final records = snapshot.media.toList(growable: false);
    final day = today();
    // History is append-only: an unchanged count is an unchanged set.
    if (records.length == _foldedCount && day == _foldedDay) return () {};
    final watch = Stopwatch()..start();
    final next = _projection.update(records, today: day);
    lastStageMicroseconds = watch.elapsedMicroseconds;
    folds++;
    return () {
      _state = next;
      _records = List.unmodifiable(records);
      _foldedCount = records.length;
      _foldedDay = day;
      _changes.notify();
    };
  }

  /// Recompute day-dependent values (released Nexts) after midnight.
  void refoldForToday() {
    final day = today();
    if (day == _foldedDay) return;
    _state = _projection.update(_records, today: day);
    folds++;
    _foldedDay = day;
    _changes.notify();
  }

  Future<T> _queue<T>(Future<T> Function() work) {
    if (_closed || _closing != null) {
      return Future.error(StateError('Media workspace is closed.'));
    }
    final result = unified.profile.serialize(() async {
      if (_closed) throw StateError('Media workspace is closed.');
      return work();
    });
    _operations = result.then<void>((_) {}, onError: (Object _, _) {});
    return result;
  }

  Future<void> refresh() => _queue(() => unified.refreshInProfileQueue());

  /// Append one action built from the freshly admitted state. [plan] runs
  /// synchronously after admitting peer bytes; an empty plan writes nothing.
  /// [canCommit] is checked inside the append (stale refusal).
  Future<List<MediaRecord>> apply(
    List<MediaChange> Function(MediaState state) plan, {
    Map<String, dynamic>? provenance,
    bool Function()? canCommit,
    bool validateOnly = false,
  }) => _queue(
    () => applyInProfileQueue(
      plan,
      provenance: provenance,
      canCommit: canCommit,
      validateOnly: validateOnly,
    ),
  );

  Future<List<MediaRecord>> applyInProfileQueue(
    List<MediaChange> Function(MediaState state) plan, {
    Map<String, dynamic>? provenance,
    bool Function()? canCommit,
    bool validateOnly = false,
  }) async {
    List<UnifiedEffectBuilder> build() {
      if (canCommit != null && !canCommit()) throw const StaleMediaState();
      final changes = settleWatchedOut(_state, plan(_state));
      if (changes.isEmpty) throw const _EmptyMediaPlan();
      _checkBounds(changes);
      return [
        for (final c in changes)
          (int seq, clock, String head) => UnifiedEffect(
            'media',
            MediaRecord(
              space: space,
              writer: writer,
              sequence: seq,
              clock: clock,
              previousHash: head,
              family: c.family,
              subject: c.family == 'media.undo' ? space : c.subject,
              value: c.value,
            ).encode(),
          ),
      ];
    }

    try {
      final reservation = validateOnly
          ? await unified.validateFromFreshInputsInProfileQueue(build)
          : await unified.prepareFromFreshInputsInProfileQueue(
              build,
              provenance: provenance,
            );
      final batch = List<MediaRecord>.unmodifiable(
        reservation.records.expand((r) => r.effects).map((e) => e.media!),
      );
      if (validateOnly) return batch;
      await unified.commitInProfileQueue();
      return batch;
    } on _EmptyMediaPlan {
      return const [];
    }
  }

  void _checkBounds(List<MediaChange> changes) {
    final entries = <String>{}, lists = <String>{}, slots = <String>{};
    for (final c in changes) {
      switch (c.family) {
        case 'list.edit':
          if (_state.list(c.subject) == null) lists.add(c.subject);
        case 'slot.edit':
          if (!_state.slots.any((s) => s.id == c.subject)) slots.add(c.subject);
        case 'media.undo' ||
            'list.notes' ||
            'run.edit' ||
            'queue.edit' ||
            'source.edit' ||
            'setting.edit':
          break;
        default:
          if (!_state.entries.containsKey(c.subject)) entries.add(c.subject);
      }
    }
    if (_state.entries.length + entries.length > maximumMediaEntries) {
      throw const MediaInputFailure('A space holds at most 200,000 entries.');
    }
    if (_state.lists.length + lists.length > maximumMediaLists) {
      throw const MediaInputFailure('A space holds at most 10,000 lists.');
    }
    if (_state.slots.length + slots.length > maximumMediaSlots) {
      throw const MediaInputFailure('A space holds at most 100 slots.');
    }
  }

  /// Undo one whole earlier action's Media operations (one Undo).
  Future<List<MediaRecord>> undo(
    List<MediaRecord> action, {
    bool Function()? canCommit,
  }) => apply((state) {
    final undone = {
      for (final r in _records)
        if (r.family == 'media.undo')
          r.value['retracts'] as String
        else if (r.value['undoes'] is String)
          r.value['undoes'] as String,
    };
    final todo = action.where((r) => !undone.contains(r.id));
    return [
      ...undoChanges(
        space,
        todo.where((r) => !mediaNotesFamilies.contains(r.family)),
      ),
      // A notes save is taken back by a compensating save, so later edits
      // built on it stay (design/media.md §2 "Notes").
      for (final r in todo)
        if (mediaNotesFamilies.contains(r.family))
          mediaNotesUndo(
            unified.textEngine ??
                (throw StateError('Notes need the native text engine.')),
            state.notesOps(mediaNotesField(r)),
            r,
          ),
    ];
  }, canCommit: canCommit);

  /// The native text engine notes saves need.
  NativeTextEngine get textEngine =>
      unified.textEngine ??
      (throw StateError('Notes need the native text engine.'));

  Future<void> close() {
    if (_closed) return Future<void>.value();
    return _closing ??= _operations.then((_) {
      _closed = true;
      _changes.clear();
      unified.detachProjectionInProfileQueue(this);
      unified.profile.releaseWorkspace(_lease);
    });
  }
}
