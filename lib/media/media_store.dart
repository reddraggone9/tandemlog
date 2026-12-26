import 'dart:async';
import 'dart:io' show Platform;
import 'dart:isolate';
import 'dart:math' as math;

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

  /// The published projection. Before [load] has brought it, the first reader
  /// builds it here and now, so every caller sees complete data; a screen
  /// waits for [loaded] instead of paying that on the UI isolate.
  MediaState get state {
    _loadNow();
    return _state;
  }

  bool _loaded = false;
  Future<void>? _loading;

  /// Whether [state] is there without work.
  bool get loaded => _loaded;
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
  List<MediaRecord> get records {
    _loadNow();
    return _records;
  }

  /// Test/perf counters: projection updates and the last update's duration.
  int folds = 0, lastStageMicroseconds = 0;

  /// The local civil date the projection uses for "released".
  String today() => mediaCivilDate(unified.now().toLocal());

  /// Opens without reading any Media operation: what the workspace holds is
  /// decoded and projected by [load], or by the first use of [state].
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

  late var _projection = MediaProjection(
    mergeNotes: mediaNotesMerge(unified.textEngine),
  );

  /// Instrumentation of the incremental projection.
  MediaProjection get projection => _projection;

  /// Decodes and projects the admitted Media on another isolate and
  /// publishes it. The app calls this once its first list shows; until then,
  /// and for as long as this runs, the open and the UI isolate do no Media
  /// work (design/media.md §3 "Loading").
  /// A failed load can be tried again.
  Future<void> load() => _loaded || _closed
      ? Future<void>.value()
      : _loading ??= _loadAside().whenComplete(() => _loading = null);

  Future<void> _loadAside() async {
    // Also those someone decoded already (Undo, a reopened workspace): the
    // projection is built aside too, and only stored lines cross cheaply.
    final actions = unified.snapshot.storedMedia;
    if (actions.isNotEmpty) {
      try {
        final (records, projection) = await _projectAside(actions, today());
        if (_loaded || _closed) return; // A reader could not wait.
        for (final (i, action) in actions.indexed) {
          action.adopt(records[i]);
        }
        projection.adoptNotesMerge(
          mediaNotesMerge(unified.textEngine),
          today: today(),
        );
        _projection = projection;
      } on IsolateSpawnException {
        // Decoded below, on this isolate.
      } on UnsupportedError {
        // As above.
      } catch (_) {
        // A stored row that can't be read is damage in the local store, never
        // in the history: read the logs again, which rewrites every row
        // (what a strict open would have done).
        if (_loaded || _closed) return;
        await unified.profile.serialize(() async {
          if (_loaded || _closed) return;
          unified.distrustStore();
          await unified.refreshInProfileQueue(forceFullAudit: true);
        });
      }
    }
    _loadNow();
  }

  // Static, so the worker's closure carries the stored actions only.
  static Future<(List<List<MediaRecord>>, MediaProjection)> _projectAside(
    List<StoredMediaAction> actions,
    String today,
  ) => Isolate.run(() async {
    final records = await _decodeInParts(actions);
    final projection = MediaProjection()
      ..update(records.expand((r) => r), today: today);
    return (records, projection);
  }, debugName: 'tandemlog-media-load');

  /// Decoding is most of the work and falls apart into actions: up to
  /// [_loadWorkers] at once, parts of about equal bytes, order kept.
  static Future<List<List<MediaRecord>>> _decodeInParts(
    List<StoredMediaAction> actions,
  ) async {
    final bytes = actions.fold<int>(0, (n, a) => n + a.line.length);
    final share = math.max(256 << 10, bytes / _loadWorkers);
    final parts = <List<StoredMediaAction>>[[]];
    var taken = 0;
    for (final a in actions) {
      if (taken >= share * parts.length) parts.add([]);
      parts.last.add(a.detached());
      taken += a.line.length;
    }
    if (parts.length == 1) return _decodePart(parts.single);
    return [
      for (final part in await Future.wait([
        for (final part in parts) _decodePartAside(part),
      ]))
        ...part,
    ];
  }

  static final _loadWorkers = math.max(
    1,
    math.min(3, Platform.numberOfProcessors - 1),
  );
  static Future<List<List<MediaRecord>>> _decodePartAside(
    List<StoredMediaAction> part,
  ) =>
      Isolate.run(() => _decodePart(part), debugName: 'tandemlog-media-decode');
  static List<List<MediaRecord>> _decodePart(List<StoredMediaAction> part) => [
    for (final a in part) a.decode(),
  ];

  /// Projects the published snapshot unless that is done; what [load] already
  /// projected is recognised, so only newer operations are applied.
  void _loadNow() {
    if (_loaded || _closed) return;
    final void Function() publish;
    try {
      publish = _project(unified.snapshot);
    } on Object {
      // Can't wait for the audit [load] would run; the next open does it.
      unified.distrustStore();
      rethrow;
    }
    _loaded = true;
    publish();
  }

  // Not read yet: whoever reads first starts from the snapshot of then.
  void Function() _stage(UnifiedSnapshot snapshot) =>
      _loaded ? _project(snapshot) : () {};

  void Function() _project(UnifiedSnapshot snapshot) {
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
    if (!_loaded) return;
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
      _loadNow(); // A write right after the open still sees everything.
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
