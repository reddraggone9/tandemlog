import 'dart:convert';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import '../domain/validated_action_cache.dart';
import 'unified_record.dart';

/// One writer's sealed state: [sequence] stored records ending at byte [end]
/// (just after the last record's LF). The last record starts at [lastStart]
/// and has chain hash [hash]. Sequence 0 is an empty stream at the genesis.
final class HistorySeal {
  const HistorySeal(this.sequence, this.end, this.hash, this.lastStart);
  final int sequence, end, lastStart;
  final String hash;
}

/// A complete, chain-validated record and its byte range in the writer file
/// ([length] excludes the LF).
typedef StoredRecord = ({UnifiedRecord record, int start, int length});

/// A stored row before decoding: its line and typed column as UTF-8, so an
/// open copies bytes and converts none of them on its own isolate.
typedef StoredRow = ({int start, int length, Uint8List raw, Uint8List typed});

/// Request 11-05: the profile database holds the whole decoded history as rows,
/// appended in the same transaction that advances `protected_app_heads`, so a
/// warm start never re-parses the logs. Not a size-capped cache: only the log
/// safety limits apply. See design/history-store.md.
///
/// Per-location tables follow the `tasks_<key>_*` projection precedent; the
/// profile schema version is unchanged. A changed [binding] (including
/// [generation]) drops and rebuilds them from a strict open.
final class HistoryStore {
  HistoryStore(this.db, this.key) {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(key)) {
      throw ArgumentError('A history store needs a canonical location key.');
    }
  }

  /// Bump when record decoding, the typed field layout or admission rules
  /// change so that stored rows are no longer equivalent to a strict decode.
  static const generation = 4;

  final Database db;
  final String key;
  String get _records => 'history_${key}_records';
  String get _seals => 'history_${key}_seals';
  String get _bindingKey => 'app5.store.$key';

  /// The binding [newBinding] would have had in generation 3, whose rows
  /// [upgrade] can bring forward.
  static String _previousBinding(String newBinding) {
    final parts = jsonDecode(newBinding) as List;
    return jsonEncode([3, ...parts.skip(1)]);
  }

  /// Brings a generation 3 store to [newBinding] in place, so an app update
  /// doesn't cost a strict open of the whole history: generation 4 differs
  /// only in how Media actions fill the typed column. True when done.
  bool upgrade(String newBinding) {
    if (readBinding() != _previousBinding(newBinding)) return false;
    db.execute('SAVEPOINT history_store_upgrade');
    try {
      final rows = db.select(
        'SELECT writer,seq FROM $_records WHERE instr(typed, ?)',
        [',[["media",['],
      );
      for (final row in rows) {
        final key = [row['writer'], row['seq']];
        final stored = db
            .select(
              'SELECT raw,typed FROM $_records WHERE writer=? AND seq=?',
              key,
            )
            .single;
        final record = UnifiedDecodedCache.restoreStored([
          (stored['raw'] as String, stored['typed'] as String),
        ]).single;
        db.execute('UPDATE $_records SET typed=? WHERE writer=? AND seq=?', [
          UnifiedDecodedCache.typedFields(record),
          ...key,
        ]);
      }
      db.execute('UPDATE profile_metadata SET value=? WHERE key=?', [
        newBinding,
        _bindingKey,
      ]);
      db.execute('RELEASE history_store_upgrade');
      return true;
    } catch (_) {
      db.execute('ROLLBACK TO history_store_upgrade');
      db.execute('RELEASE history_store_upgrade');
      return false; // The open is strict and rebuilds the store.
    }
  }

  static String binding({
    required String space,
    required String epoch,
    required String manifestDigest,
    required String writer,
    required bool nativeText,
  }) => jsonEncode([
    generation,
    ValidatedActionCache.layout,
    space,
    epoch,
    manifestDigest,
    writer,
    nativeText,
  ]);

  /// The stored binding, or null when there is no complete store.
  String? readBinding() {
    final rows = db.select('SELECT value FROM profile_metadata WHERE key=?', [
      _bindingKey,
    ]);
    if (rows.isEmpty || !_tablesExist()) return null;
    return rows.single['value'] as String;
  }

  String get _recordsSql =>
      'CREATE TABLE $_records (writer TEXT NOT NULL, seq INTEGER NOT NULL, start_offset INTEGER NOT NULL, length INTEGER NOT NULL, hash TEXT NOT NULL, raw TEXT NOT NULL, typed TEXT NOT NULL, PRIMARY KEY(writer,seq))';
  String get _sealsSql =>
      'CREATE TABLE $_seals (writer TEXT PRIMARY KEY, sequence INTEGER NOT NULL, end_offset INTEGER NOT NULL, hash TEXT NOT NULL, last_start INTEGER NOT NULL)';

  // Both tables exist with exactly their frozen definitions.
  bool _tablesExist() {
    final rows = db.select(
      "SELECT name,sql FROM sqlite_schema WHERE type='table' AND name IN (?,?)",
      [_records, _seals],
    );
    final sql = {for (final r in rows) r['name']: r['sql']};
    return sql.length == 2 &&
        sql[_records] == _recordsSql &&
        sql[_seals] == _sealsSql;
  }

  Map<String, HistorySeal> readSeals() => {
    for (final row in db.select(
      'SELECT writer,sequence,end_offset,hash,last_start FROM $_seals',
    ))
      row['writer'] as String: HistorySeal(
        row['sequence'] as int,
        row['end_offset'] as int,
        row['hash'] as String,
        row['last_start'] as int,
      ),
  };

  String? rawAt(String writer, int sequence) {
    final rows = db.select(
      'SELECT raw FROM $_records WHERE writer=? AND seq=?',
      [writer, sequence],
    );
    return rows.isEmpty ? null : rows.single['raw'] as String;
  }

  /// The stored rows of [writer] after sequence [after], in sequence order,
  /// or null if they are not exactly sequences [after]+1..[seal].sequence
  /// ending in the sealed hash.
  List<StoredRow>? readWriter(
    String writer,
    HistorySeal seal, {
    int after = 0,
  }) {
    final rows = db.select(
      'SELECT seq,start_offset,length,hash,CAST(raw AS BLOB) AS raw,CAST(typed AS BLOB) AS typed FROM $_records WHERE writer=? AND seq>? ORDER BY seq',
      [writer, after],
    );
    if (after < 0 || rows.length != seal.sequence - after) return null;
    final result = <StoredRow>[];
    for (final row in rows) {
      if (row['seq'] != after + result.length + 1) return null;
      result.add((
        start: row['start_offset'] as int,
        length: row['length'] as int,
        raw: row['raw'] as Uint8List,
        typed: row['typed'] as Uint8List,
      ));
    }
    if (rows.isNotEmpty && rows.last['hash'] != seal.hash) return null;
    return result;
  }

  /// The end offset (just after its LF) of [writer]'s stored row [sequence]
  /// if that row has chain hash [hash], else null.
  int? rowEnd(String writer, int sequence, String hash) {
    final rows = db.select(
      'SELECT start_offset,length FROM $_records WHERE writer=? AND seq=? AND hash=?',
      [writer, sequence, hash],
    );
    if (rows.isEmpty) return null;
    return (rows.single['start_offset'] as int) +
        (rows.single['length'] as int) +
        1;
  }

  /// Restores [rows] without re-hashing: trust comes from the seal and the
  /// open's fast check (request 11-05). Pure, so it may run in another isolate.
  static List<UnifiedRecord> decode(List<StoredRow> rows) =>
      UnifiedDecodedCache.restoreRows([
        for (final row in rows) (row.raw, row.typed),
      ]);

  /// Drops any previous store and starts an empty one for [newBinding].
  /// Call inside the profile transaction that inserts the rebuilt rows.
  void reset(String newBinding) {
    db.execute('DROP TABLE IF EXISTS $_records');
    db.execute('DROP TABLE IF EXISTS $_seals');
    db.execute(_recordsSql);
    db.execute(_sealsSql);
    // The whole-blob decoded cache this store replaces (any location).
    db.execute("DELETE FROM profile_metadata WHERE key LIKE 'app5.decoded.%'");
    db.execute('INSERT OR REPLACE INTO profile_metadata VALUES (?,?)', [
      _bindingKey,
      newBinding,
    ]);
  }

  void deleteWriter(String writer) {
    db.execute('DELETE FROM $_records WHERE writer=?', [writer]);
    db.execute('DELETE FROM $_seals WHERE writer=?', [writer]);
  }

  /// Removes the store; the next open is strict and rebuilds it.
  void drop() {
    db.execute('DELETE FROM profile_metadata WHERE key=?', [_bindingKey]);
    db.execute('DROP TABLE IF EXISTS $_records');
    db.execute('DROP TABLE IF EXISTS $_seals');
  }

  /// Appends [records] (consecutive, after the writer's current seal) and
  /// moves the seal. Call inside the transaction that advances the writer's
  /// `protected_app_heads` row to the same sequence, hash and end.
  void append(String writer, List<StoredRecord> records, HistorySeal seal) {
    if (records.isNotEmpty) {
      final insert = db.prepare('INSERT INTO $_records VALUES (?,?,?,?,?,?,?)');
      try {
        for (final r in records) {
          insert.execute([
            writer,
            r.record.sequence,
            r.start,
            r.length,
            r.record.hash,
            r.record.encode(),
            UnifiedDecodedCache.typedFields(r.record),
          ]);
        }
      } finally {
        insert.close();
      }
    }
    db.execute('INSERT OR REPLACE INTO $_seals VALUES (?,?,?,?,?)', [
      writer,
      seal.sequence,
      seal.end,
      seal.hash,
      seal.lastStart,
    ]);
  }
}

/// One writer's decoded store rows 1..[sequence], ending at byte [end] with
/// chain hash [hash]; [bytes] are exactly those [end] bytes and [rowEnds] the
/// end offset of each row.
final class DecodedStorePrefix {
  const DecodedStorePrefix(
    this.sequence,
    this.hash,
    this.end,
    this.records,
    this.bytes,
    this.rowEnds,
  );
  final int sequence, end;
  final String hash;
  final List<UnifiedRecord> records;
  final Uint8List bytes;
  final List<int> rowEnds;
}

/// Decoded store rows kept between opens by a long-lived process (the agent
/// MCP server), so a later open decodes only the rows stored since
/// (design/history-store.md "Repeated opens in one process"). It keeps the
/// last restored store only; a different profile, location or binding
/// replaces it. Never shared across isolates.
final class StoreDecodeMemo {
  String? _key;
  Map<String, DecodedStorePrefix> _writers = const {};

  /// The remembered prefixes for [key], or none.
  Map<String, DecodedStorePrefix> writersFor(String key) =>
      key == _key ? _writers : const {};

  void remember(String key, Map<String, DecodedStorePrefix> writers) {
    _key = key;
    _writers = Map.unmodifiable(writers);
  }

  void forget() {
    _key = null;
    _writers = const {};
  }
}
