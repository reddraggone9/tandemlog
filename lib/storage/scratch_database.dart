import 'package:sqlite3/sqlite3.dart';

import 'diagnostic_database.dart';

/// Thrown when a scratch profile session can no longer be trusted: a store
/// rolled back a transaction that had already changed the profile, which a
/// scratch open cannot undo on its own (see [ScratchDatabase]).
class ScratchRollbackUnavailable extends StateError {
  ScratchRollbackUnavailable()
    : super(
        'A failed step left this read\'s view of the profile half-changed, '
        'so it stopped; nothing was written.',
      );
}

/// The connection of a scratch profile open (agent reads and dry runs): one
/// outer transaction, opened with the profile, holds every change until close
/// rolls it back, so nothing reaches the profile file.
///
/// The stores keep issuing their own `BEGIN`/`COMMIT`/`ROLLBACK`. Inside the
/// outer transaction those are bookkeeping only: SQLite savepoints would make
/// every statement walk an in-memory journal of all pages changed so far, which
/// costs more than copying the profile did. A `ROLLBACK` that has nothing to
/// undo (no row or schema change since `BEGIN`, the usual failure path before
/// any write) is exact. One that would have to undo changes poisons this
/// connection instead: every later statement fails, so a read never continues
/// on a half-rolled-back view. A transaction started with [exact] (one that
/// is always rolled back, such as a validation) is a real savepoint instead,
/// as are the named savepoints the stores use: both are short-lived.
///
/// The connection's commit hook refuses every commit as a backstop, so a
/// statement this mapping misses fails instead of committing.
class ScratchDatabase extends DiagnosticDatabase {
  ScratchDatabase(Database delegate) : super(delegate, _direct);

  static T _direct<T>(String _, T Function() work) => work();
  static final _begin = RegExp(
    r'^BEGIN( (DEFERRED|IMMEDIATE|EXCLUSIVE))?( TRANSACTION)?$',
  );
  static final _commit = RegExp(r'^(COMMIT|END)( TRANSACTION)?$');
  static final _rollback = RegExp(r'^ROLLBACK( TRANSACTION)?$');
  static final _savepoint = RegExp(r'^SAVEPOINT ("?)(\w+)\1$');
  static final _release = RegExp(r'^RELEASE( SAVEPOINT)? ("?)(\w+)\2$');
  static const _controlWords = {
    'BEGIN',
    'COMMIT',
    'END',
    'ROLLBACK',
    'SAVEPOINT',
    'RELEASE',
  };

  static const _exactName = 'tandemlog_exact';

  /// Change counters at the stores' `BEGIN`, or null outside a transaction.
  (int, int)? _begun;

  /// The open transaction is a real savepoint (see [exact]).
  bool _exactOpen = false;
  bool _exactNext = false;

  /// Run [work], whose `BEGIN` .. `ROLLBACK` must undo exactly, with the next
  /// `BEGIN` as a real savepoint.
  T exact<T>(T Function() work) {
    _exactNext = true;
    try {
      return work();
    } finally {
      _exactNext = false;
    }
  }

  /// Named savepoints the stores opened, outermost first.
  final _named = <String>[];
  bool _poisoned = false;

  /// Whether [sql] starts with a transaction-control keyword; ordinary
  /// statements pass after reading at most their first ten characters.
  static bool _isControl(String sql) {
    var i = 0;
    final n = sql.length;
    while (i < n && sql.codeUnitAt(i) <= 32) {
      i++;
    }
    var j = i;
    while (j < n && j - i < 10) {
      final c = sql.codeUnitAt(j) | 32;
      if (c < 97 || c > 122) break;
      j++;
    }
    return j > i && _controlWords.contains(sql.substring(i, j).toUpperCase());
  }

  static String _normalize(String sql) {
    var s = sql.trim();
    if (s.endsWith(';')) s = s.substring(0, s.length - 1).trim();
    return s.replaceAll(RegExp(r'\s+'), ' ').toUpperCase();
  }

  static Never _refuse(String message, String sql) => throw SqliteException(
    extendedResultCode: 1,
    message: message,
    causingStatement: sql,
  );

  /// Row changes (all statements, including triggers) and schema version.
  (int, int) _counters() {
    final row =
        delegate.select('SELECT total_changes() AS c').single['c'] as int;
    final schema =
        delegate.select('PRAGMA schema_version').single.values.single as int;
    return (row, schema);
  }

  void _usable() {
    if (_poisoned) throw ScratchRollbackUnavailable();
    if (delegate.autocommit) {
      throw StateError('The scratch profile transaction ended unexpectedly.');
    }
  }

  @override
  bool get autocommit => _begun == null && !_exactOpen && _named.isEmpty;

  @override
  void execute(String sql, [List<Object?> parameters = const []]) {
    // The empty liveness check reads no profile state.
    if (sql.isEmpty) return delegate.execute(sql, parameters);
    if (!_isControl(sql)) {
      _usable();
      return delegate.execute(sql, parameters);
    }
    final s = _normalize(sql);
    if (_rollback.hasMatch(s)) {
      // Rollback is the failure path: record, never throw over the failure
      // being reported.
      final begun = _begun;
      if (autocommit) {
        _refuse('cannot rollback - no transaction is active', sql);
      }
      final savepoint = _exactOpen
          ? _exactName
          : _named.isNotEmpty
          ? '"${_named.first}"'
          : null;
      if (savepoint != null) {
        delegate.execute('ROLLBACK TO $savepoint');
        delegate.execute('RELEASE $savepoint');
      }
      if (begun != null && !_poisoned && _counters() != begun) {
        _poisoned = true;
      }
      _begun = null;
      _exactOpen = false;
      _named.clear();
      return;
    }
    _usable();
    if (_begin.hasMatch(s)) {
      if (!autocommit) {
        _refuse('cannot start a transaction within a transaction', sql);
      }
      if (_exactNext) {
        _exactNext = false;
        delegate.execute('SAVEPOINT $_exactName');
        _exactOpen = true;
      } else {
        _begun = _counters();
      }
    } else if (_commit.hasMatch(s)) {
      if (autocommit) _refuse('cannot commit - no transaction is active', sql);
      if (_exactOpen) {
        delegate.execute('RELEASE $_exactName');
      } else if (_named.isNotEmpty) {
        delegate.execute('RELEASE "${_named.first}"');
      }
      _begun = null;
      _exactOpen = false;
      _named.clear();
    } else if (_savepoint.firstMatch(s) case final m?) {
      delegate.execute(sql, parameters);
      _named.add(m.group(2)!);
    } else if (_release.firstMatch(s) case final m?) {
      delegate.execute(sql, parameters);
      final at = _named.lastIndexOf(m.group(3)!);
      if (at >= 0) _named.removeRange(at, _named.length);
    } else if (s.startsWith('ROLLBACK TO ') ||
        s.startsWith('ROLLBACK TRANSACTION TO ')) {
      delegate.execute(sql, parameters);
    } else {
      _refuse('Unsupported transaction control on a scratch profile.', sql);
    }
  }

  void _noControl(String sql) {
    _usable();
    if (_isControl(sql)) {
      _refuse('Use execute for transaction control on a scratch profile.', sql);
    }
  }

  @override
  ResultSet select(String sql, [List<Object?> parameters = const []]) {
    _noControl(sql);
    return delegate.select(sql, parameters);
  }

  @override
  PreparedStatement prepare(
    String sql, {
    bool persistent = false,
    bool vtab = true,
    bool checkNoTail = false,
  }) {
    _noControl(sql);
    return delegate.prepare(
      sql,
      persistent: persistent,
      vtab: vtab,
      checkNoTail: checkNoTail,
    );
  }

  @override
  List<PreparedStatement> prepareMultiple(
    String sql, {
    bool persistent = false,
    bool vtab = true,
  }) {
    _noControl(sql);
    return delegate.prepareMultiple(sql, persistent: persistent, vtab: vtab);
  }
}
