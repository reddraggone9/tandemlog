import 'dart:io';

import '../application/workspace_session.dart';
import '../domain/event.dart' show FormatFailure;
import '../domain/schedule.dart' show ScheduleValidationException;
import '../food/food_store.dart';
import '../media/media_store.dart' show StaleMediaState;
import '../storage/history_store.dart' show StoreDecodeMemo;
import '../storage/local_profile_database.dart';
import '../storage/local_settings.dart';
import '../storage/log_folder.dart';
import '../storage/profile_lock.dart';
import '../storage/scratch_database.dart' show ScratchRollbackUnavailable;
import '../storage/task_store.dart' show HeldForSyncFailure, StaleTaskSnapshot;
import '../text/native_text_engine.dart';
import 'agent_profile.dart';

/// Creates the native text engine. The packaged CLI keeps the app's reviewed
/// library in its own `lib/` beside `bin/` (tool/build_agent_cli.py); tests
/// point it at a specific build.
NativeTextEngine Function() agentTextEngine = () =>
    NativeTextEngine(libraryPath: packagedTextLibrary());

String packagedTextLibrary() {
  final bin = File(Platform.resolvedExecutable).parent;
  final name = Platform.isWindows
      ? 'tandemlog_text.dll'
      : 'libtandemlog_text.so';
  return '${bin.parent.path}${Platform.pathSeparator}lib${Platform.pathSeparator}$name';
}

/// Set by a long-lived agent process (the MCP server, around each call): an
/// open then decodes only the history rows stored since its previous one
/// (design/history-store.md "Repeated opens in one process"). A one-shot CLI
/// call leaves it unset. Isolate-local, so a planning worker never sees it.
StoreDecodeMemo? agentStoreMemo;

/// Test hook: observes each opened agent workspace (cache reuse, mode).
void Function(AgentWorkspace workspace)? debugAgentWorkspaceOpened;

/// An open agent workspace for one command (or one MCP call), under the
/// identity lock. Reads open the real profile in scratch mode (nothing it
/// changes is kept) and the workspace through a write-refusing folder; writes
/// use the real profile normally.
class AgentWorkspace {
  AgentWorkspace._(
    this.profile,
    this.settings,
    this.session,
    this._lock,
    this._engine,
    this.readOnly,
    this.disposable,
  );
  final LocalProfileDatabase profile;
  final LocalSettings settings;
  final WorkspaceSession session;
  final ProfileLock? _lock;
  final NativeTextEngine _engine;
  final bool readOnly;

  /// Profile changes are discarded at close (reads and dry runs): the real
  /// profile is opened in scratch mode (see [LocalProfileDatabase.open]), or
  /// a planned commit's plan runs on an in-memory snapshot
  /// ([LocalProfileDatabase.openMemorySnapshot]).
  final bool disposable;

  String get writer => settings.writer;
  NativeTextEngine get textEngine => _engine;

  static Future<AgentWorkspace> open(
    AgentProfile agent, {
    required bool readOnly,
    Duration wait = const Duration(seconds: 30),
    NativeTextEngine Function()? engineFactory,
    ProfileLock? held,
    LogFolder Function(String location)? folderFor,
    bool disposable = false,
    void Function()? afterSnapshot,
    bool keepCache = false,
  }) async {
    await agent.requireAgentProfile();
    // A caller already holding the identity lock keeps ownership of it. The
    // lock is held until close: a scratch open holds the profile's exclusive
    // database lease just as a write does. With [afterSnapshot] the profile is
    // an in-memory snapshot, opened on a worker isolate while the calling
    // isolate holds the lock; [afterSnapshot] runs as soon as the profile
    // file is free again (or the snapshot failed).
    final memorySnapshot = afterSnapshot != null;
    final lock = memorySnapshot ? null : held ?? await agent.lock(wait);
    final owned = held == null && !memorySnapshot;
    // [keepCache] (`refresh`): the workspace stays read-only, but the
    // profile opens normally so the refreshed cache is committed and sealed.
    final scratch = (readOnly && !keepCache) || disposable || memorySnapshot;
    LocalProfileDatabase? profile;
    NativeTextEngine? engine;
    try {
      if (afterSnapshot != null) {
        try {
          profile = await LocalProfileDatabase.openMemorySnapshot(agent.root);
        } finally {
          afterSnapshot();
        }
      } else {
        profile = await LocalProfileDatabase.open(agent.root, scratch: scratch);
      }
      final settings = LocalSettings(profile.root, profileDatabase: profile);
      await settings.load();
      final location = settings.folder;
      if (location == null) {
        throw const AgentFailure(
          'validation',
          'This agent profile has no workspace. Run init.',
        );
      }
      final LogFolder base = (folderFor ?? LocalLogFolder.new)(location);
      engine = (engineFactory ?? agentTextEngine)();
      final session = await WorkspaceSession.open(
        readOnly ? ReadOnlyLogFolder(base) : base,
        profile: profile,
        writer: settings.writer,
        textEngine: engine,
        readOnly: readOnly,
        storeMemo: agentStoreMemo,
      );
      final workspace = AgentWorkspace._(
        profile,
        settings,
        session!,
        owned ? lock : null,
        engine,
        readOnly,
        scratch,
      );
      debugAgentWorkspaceOpened?.call(workspace);
      return workspace;
    } catch (e) {
      // Release in nested finally blocks, as close() does: a failing profile
      // close must not leave the identity lock held (a long-running MCP
      // server would then refuse every later call as profile_in_use).
      try {
        await profile?.close();
      } catch (_) {
        // The original failure is the one to report.
      } finally {
        try {
          engine?.dispose();
        } finally {
          if (owned) await lock?.close();
        }
      }
      throw translate(e);
    }
  }

  /// A scratch session (reads, dry runs) does not seal the warm Task cache:
  /// the seal would be rolled back with everything else.
  Future<void> close() async {
    try {
      await session.close(sealCache: !disposable);
    } on ScratchRollbackUnavailable {
      // The failure that stopped this scratch session is already reported;
      // its view is discarded anyway.
    } finally {
      try {
        await profile.close();
      } finally {
        _engine.dispose();
        await _lock?.close();
      }
    }
  }

  /// Map storage failures to the stable error kinds.
  static Object translate(Object e) {
    if (e is AgentFailure) return e;
    if (e is ReadOnlyWorkspaceWrite) {
      return AgentFailure('write_pending', e.message);
    }
    if (e is HeldForSyncFailure) {
      // A peer's action waits for a record it depends on: retry later.
      return AgentFailure('write_pending', e.message);
    }
    if (e is ProfileInUse) return AgentFailure('profile_in_use', e.message);
    if (e is StaleTaskSnapshot || e is StaleFoodState || e is StaleMediaState) {
      return const AgentFailure(
        'stale',
        'The item changed before the write. Read it again.',
      );
    }
    if (e is LocalDatabaseFailure &&
        e.message == LocalProfileDatabase.scratchNeedsWrite) {
      return AgentFailure('write_pending', e.message);
    }
    if (e is LocalDatabaseFailure &&
        e.message.startsWith('Unsupported local database')) {
      return AgentFailure('update_required', e.message);
    }
    final message = e.toString();
    if (message.contains('Update the app') ||
        message.contains('Update TandemLog')) {
      return AgentFailure('update_required', message);
    }
    if (e is FormatFailure &&
        e.message == 'App history changed while preparing this command.') {
      // A peer's write arrived mid-command: retry the same command.
      return AgentFailure('write_pending', e.message);
    }
    if (e is FormatFailure && e.message == 'This operation cannot be undone.') {
      return AgentFailure('undo_unavailable', e.message);
    }
    if (e is FormatFailure || e is FoodHistoryFailure) {
      return AgentFailure('history_damaged', message);
    }
    // A refused schedule names its fields, as `tasks edit` does.
    if (e is ScheduleValidationException) {
      return AgentFailure(
        'validation',
        e.message,
        details: [
          for (final f in e.fields) {'field': f, 'error': e.message},
        ],
      );
    }
    // Store-level input refusals (Food selection, product planning).
    if (e is FormatException) return AgentFailure('validation', e.message);
    return e;
  }
}
