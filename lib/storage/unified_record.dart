import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../domain/current_operation.dart';
import '../domain/event.dart';
import '../food/food_record.dart';
import '../food/inventory.dart' show FoodAction;
import '../media/media_record.dart';
import '../domain/validated_action_cache.dart';
import '../domain/utf8_byte_limit.dart';
import 'history_wire_codec.dart';

/// History format version (design/schema.md "History format v6"). Records carry
/// no per-line version; the manifest and the genesis preimage do.
const unifiedProtocol = 6;

/// Workspace and record bounds. There is no per-file bound: files are read in
/// bounded chunks (v6 removed the 32 MiB per-file cap).
const maximumUnifiedWorkspaceBytes = 256 * 1024 * 1024;

/// Above this the app warns that the workspace is approaching its limit.
const unifiedWorkspaceWarningBytes = 192 * 1024 * 1024;
const maximumUnifiedRecordBytes = 16 * 1024 * 1024;

/// Characters of the chained record hash stored on each line: its first 128
/// bits in unpadded base64url.
const unifiedStoredHashLength = 22;
final _million = BigInt.from(1000000);
final _maximumSafe = BigInt.from(9007199254740991);

/// The virtual header of a writer file: everything that identifies the file.
/// Record 1 chains from its hash ([unifiedGenesis]); it is not stored as a
/// line, because every field is already known from the manifest and file name.
String unifiedHeader(String space, String epoch, String writer) =>
    canonicalDataJson({
      'format': 'tandemlog.history',
      'version': unifiedProtocol,
      'space': space,
      'epoch': epoch,
      'writer': writer,
    });

String unifiedGenesis(String space, String epoch, String writer) => sha256
    .convert(
      utf8.encode(
        'tandemlog:app-genesis:v6\n${unifiedHeader(space, epoch, writer)}',
      ),
    )
    .toString();

/// An immutable semantic event. Historical bytes are evidence, never a second
/// active writer or allocator. Physical positions and semantic IDs are distinct.
class UnifiedEffect {
  UnifiedEffect(this.kind, String raw) : _raw = raw, _stored = null, _at = 0 {
    if (!{
      'history.task',
      'history.food',
      'task',
      'food',
      'media',
      'writer.named',
      'writer.joined',
    }.contains(kind)) {
      throw FormatFailure(
        'Unknown app event $kind. Update the app; history was preserved.',
      );
    }
    if (kind == 'writer.joined') {
      if (raw != '{}') throw FormatFailure('Invalid installation header.');
    } else if (kind == 'writer.named') {
      final j = jsonDecode(raw);
      if (j is! Map<String, dynamic> ||
          j.length != 1 ||
          !j.containsKey('name') ||
          (j['name'] != null && j['name'] is! String) ||
          canonicalDataJson(j) != raw) {
        throw FormatFailure('Invalid device name event.');
      }
      final value = j['name'] as String?;
      if (value != null &&
          (value.isEmpty ||
              value.trim() != value ||
              value.runes.length > 80 ||
              value.runes.any((r) => r < 32 || r == 127))) {
        throw FormatFailure(
          'Device name must be at most 80 characters without controls.',
        );
      }
      _name = value;
    } else if (kind.endsWith('task')) {
      _task = LogEvent.decode(raw);
    } else if (kind == 'media') {
      _media = MediaRecord.decode(raw);
    } else {
      _food = FoodRecord.decode(raw);
    }
  }
  UnifiedEffect._cachedTask(this.kind, this._raw, this._task)
    : _stored = null,
      _at = 0;
  UnifiedEffect._cachedFood(this.kind, this._raw, this._food)
    : _stored = null,
      _at = 0;
  UnifiedEffect._cachedMedia(this.kind, this._raw, this._media)
    : _stored = null,
      _at = 0;

  /// Operation [_at] of a Media action restored from the history store:
  /// identity, order and chain are known, the operation itself is decoded
  /// when something first reads it ([StoredMediaAction]).
  UnifiedEffect._storedMedia(StoredMediaAction this._stored, this._at)
    : kind = 'media',
      _raw = null;
  final String kind;
  final String? _raw;
  final StoredMediaAction? _stored;
  final int _at;
  String get raw => _raw ?? _stored!.records[_at].encode();
  // Exact source identity for pure admission memo keys. Compute once per
  // immutable decoded effect instead of reserializing every prior payload.
  late final String validationDigest = sha256
      .convert(utf8.encode(raw))
      .toString();
  String? _name;
  String? get name => _name;
  bool get isData => _task != null || _food != null || isMedia;

  /// A Media operation, without decoding it.
  bool get isMedia => _stored != null || _media != null;
  factory UnifiedEffect.joined() => UnifiedEffect('writer.joined', '{}');
  factory UnifiedEffect.named(String? value) {
    final name = value?.trim();
    return UnifiedEffect(
      'writer.named',
      canonicalDataJson({'name': name == null || name.isEmpty ? null : name}),
    );
  }
  LogEvent? _task;
  FoodRecord? _food;
  MediaRecord? _media;
  LogEvent? get task => _task;
  FoodRecord? get food => _food;

  /// A Media operation (module `media`, design/media.md). Older installs do
  /// not know the `media` effect kind and stop with the update message.
  MediaRecord? get media => _media ?? _stored?.records[_at];
  bool get historical => kind.startsWith('history.');
  String get space =>
      _stored?.space ?? task?.space ?? media?.space ?? food!.space;
  String get writer =>
      _stored?.writer ?? task?.writer ?? media?.writer ?? food!.writer;
  int get sequence =>
      _stored?.idAt(_at) ?? task?.sequence ?? media?.sequence ?? food!.sequence;
  EventClock get clock =>
      _stored?.clockAt(_at) ?? task?.clock ?? media?.clock ?? food!.clock;
  String get id =>
      _stored == null ? task?.id ?? media?.id ?? food!.id : '$writer:$sequence';
  String get author =>
      _stored?.writer ?? task?.author ?? media?.author ?? food!.author;
  String get integrityHash =>
      _stored?.hashAt(_at) ??
      task?.integrityHash ??
      media?.hash ??
      food!.integrityHash;
  String get semanticHash =>
      _stored?.hashAt(_at) ?? task?.hash ?? media?.hash ?? food!.hash;
  String get previousHash =>
      _stored?.previousHashAt(_at) ??
      task?.previousHash ??
      media?.previousHash ??
      food!.previousHash;
  // This immutable envelope identity carries no readiness or admission proof.
  // Keep its String/hash representation instead of rebuilding it per refresh.
  late final String _key =
      '${task != null
          ? 'task:'
          : isMedia
          ? 'media:'
          : 'food:'}$space:$id';
  String get key => _key;
  Map<String, dynamic> toJson() => {'kind': kind, 'raw': raw};
}

/// A stored Media row that the open trusted can't be decoded: the local store
/// is damaged. The history is not concerned.
final class UnreadableStoredMedia implements Exception {
  const UnreadableStoredMedia(this.reason);
  final String reason;
  @override
  String toString() => 'The local copy of the history is damaged ($reason).';
}

/// The Media operations of one stored action (design/history-store.md "Media
/// rows"). A start needs only that the action is there, not what it says, so
/// a warm open keeps its line as bytes; the first reader of any of its
/// operations decodes all of them. The store proved the row when it was
/// written, so nothing is hashed or validated again.
final class StoredMediaAction {
  StoredMediaAction._({
    required this.space,
    required this.writer,
    required this.firstId,
    required this.length,
    required BigInt base,
    required this.previousHash,
    required Uint8List hashes,
  }) : _base = base,
       _hashes = hashes;
  final String space, writer, previousHash;

  /// Its operations have ids [firstId], [firstId] + 1, ... of [writer].
  final int firstId, length;
  final BigInt _base;

  /// The operations' content hashes, 64 hex characters each, joined.
  final Uint8List _hashes;
  List<MediaRecord>? _records;

  /// The record's line, without LF. Set once by the open that restored it.
  late final Uint8List line;
  bool get isDecoded => _records != null;

  /// The same action over its own copy of the line: [line] is a view into the
  /// writer's whole file, which a message to another isolate would copy.
  StoredMediaAction detached() => StoredMediaAction._(
    space: space,
    writer: writer,
    firstId: firstId,
    length: length,
    base: _base,
    previousHash: previousHash,
    hashes: _hashes,
  )..line = Uint8List.fromList(line);

  int idAt(int index) => firstId + index;
  EventClock clockAt(int index) => EventClock(_base + BigInt.from(index));
  String hashAt(int index) =>
      ascii.decode(Uint8List.sublistView(_hashes, index * 64, index * 64 + 64));
  String previousHashAt(int index) =>
      index == 0 ? previousHash : hashAt(index - 1);

  List<MediaRecord> get records {
    final known = _records;
    if (known != null) return known;
    return _records = decode();
  }

  /// Takes operations another isolate decoded from this action. They replace
  /// ones decoded here before, so that a projection and the history share one
  /// copy.
  void adopt(List<MediaRecord> records) {
    if (records.length != length ||
        records.first.writer != writer ||
        records.first.sequence != firstId) {
      throw StateError('Decoded Media operations are of another action.');
    }
    _records = records;
  }

  /// Decodes the line without keeping the result here (pure data in and out,
  /// so it may run on another isolate).
  List<MediaRecord> decode() {
    try {
      return _decode();
    } catch (error) {
      throw UnreadableStoredMedia('$error');
    }
  }

  List<MediaRecord> _decode() {
    final j = _jsonBytes.convert(line) as Map<String, dynamic>;
    final built = UnifiedRecord._buildOps(
      j['ops'] as List,
      space: space,
      writer: writer,
      sealed: false,
      base: _base,
      logical: firstId - 1,
      head: previousHash,
      knownHashes: [for (var i = 0; i < length; i++) hashAt(i)],
    );
    if (built.ops.length != length) {
      throw FormatFailure('Stored Media action differs from its line.');
    }
    return List.unmodifiable([
      for (final (_, operation, _, _) in built.ops)
        MediaRecord.stored(operation!),
    ]);
  }

  static final _jsonBytes = utf8.decoder.fuse(json.decoder);
}

/// What a record's writer had seen of another writer: that writer's record
/// count. v6 stores no hash: the chained hashes of the observed writer's own
/// file already fix what those records are.
class UnifiedFrontier {
  const UnifiedFrontier(this.sequence);
  final int sequence;
  @override
  bool operator ==(Object other) =>
      other is UnifiedFrontier && other.sequence == sequence;
  @override
  int get hashCode => sequence.hashCode;
}

const _moduleKinds = {'tasks': 'task', 'food': 'food', 'media': 'media'};
final _opType = RegExp(
  r'^(history\.)?(tasks|food|media)\.([a-z][a-z0-9]*(?:\.[a-z][a-z0-9]*)*)/([1-9][0-9]{0,8})$',
);
const _liveOpKeys = {'type', 'subject', 'value', 'exact'};
const _sealedOpKeys = {
  'type',
  'subject',
  'value',
  'exact',
  'id',
  'author',
  'clock',
  'predecessor',
  'referenceHash',
};

/// One physical record (one line). The in-memory record is the full action:
/// op envelopes (identity, author, clock, predecessor, hashes), the complete
/// observed frontier and the full chained hash. The line holds only what
/// cannot be derived (design/schema.md "History format v6"):
///
/// `{"clock":<ms>,"hash":"<22 base64url>","observed":{...},"ops":[...],"provenance":{...}}`
///
/// * `clock` is milliseconds. Op `i` of a live record has clock
///   `clock * 10^6 + i` ns; the record clock is its last op's.
/// * `hash` is the first 128 bits (unpadded base64url) of SHA-256 over the
///   previous record's full hash and this line without `hash`; record 1
///   chains from [unifiedGenesis].
/// * `observed` lists only the writers whose count changed since this
///   writer's previous record (omitted when none).
/// * Ops are `{"type":"module.family/revision","subject":...,"value":...}`;
///   `subject` is omitted when it is the space. `value` leaves out registered
///   defaults; `exact` holds a value verbatim when that is not lossless
///   (history_wire_codec.dart). Hashes and UUIDs in values, subjects, anchors
///   and `observed` keys are packed to base64url. Live op ids continue the
///   writer's own id sequence. Records of a converted (sealed) prefix keep the
///   anchors their original operation hashes depend on: `clock` always (an
///   integer: nanoseconds after the previous op, the first after the record's
///   millisecond; a decimal string when that is out of range), and `id`,
///   `author`, `predecessor`, `referenceHash` when they differ from what would
///   be derived. A converted record without data ops keeps its exact clock:
///   its first op carries `clock`, the nanoseconds after the record's
///   millisecond (omitted when zero). Live records may not carry anchors.
class UnifiedRecord {
  UnifiedRecord({
    required this.space,
    required this.epoch,
    required this.writer,
    required this.sequence,
    required this.clock,
    required this.previousHash,
    UnifiedEffect? effect,
    List<UnifiedEffect>? effects,
    Map<String, UnifiedFrontier> observed = const {},
    Map<String, UnifiedFrontier> previousObserved = const {},
    int? previousLogical,
    this.sealed = false,
    Map<String, dynamic>? provenance,
    List<(CurrentOperation, bool)?>? decodedOperations,
  }) : storedMedia = null,
       effects = List.unmodifiable(effects ?? [effect!]),
       observed = Map.unmodifiable(observed),
       provenance = provenance == null ? null : Map.unmodifiable(provenance) {
    if ((effect == null) == (effects == null) ||
        this.effects.isEmpty ||
        this.effects.length > 10000) {
      throw FormatFailure('Choose one bounded atomic action.');
    }
    final historical = this.effects.every((e) => e.historical);
    if (this.effects.any((e) => e.historical) && !historical ||
        historical && (this.effects.length != 1 || !sealed) ||
        observed.entries.any(
          (e) =>
              !isCanonicalId(e.key) ||
              e.key == writer ||
              e.value.sequence < 1 ||
              e.value.sequence > 9007199254740991,
        ) ||
        historical && observed.isNotEmpty ||
        !historical &&
            previousObserved.entries.any(
              (e) => (observed[e.key]?.sequence ?? -1) < e.value.sequence,
            )) {
      throw FormatFailure('Invalid action observed history.');
    }
    if (![space, epoch, writer].every(isCanonicalId) ||
        sequence < 1 ||
        sequence > 9007199254740991 ||
        !isEventHash(previousHash) ||
        clock.value.isNegative ||
        clock.value > EventClock.maximum) {
      throw FormatFailure('Invalid action identity, clock or predecessor.');
    }
    if (sealed && previousLogical == null) {
      throw FormatFailure('Converted records need their id context.');
    }
    String? semanticHead = sealed ? null : previousHash;
    EventClock? previousClock;
    int? previousSequence;
    final data = <UnifiedEffect>[];
    for (final e in this.effects) {
      if (!e.isData) {
        if (this.effects.length != 1 || provenance != null) {
          throw FormatFailure('Installation metadata must be its own action.');
        }
        continue;
      }
      data.add(e);
      if (e.space != space ||
          e.author != writer ||
          e.clock > clock ||
          !historical &&
              (e.semanticHash != e.integrityHash ||
                  e.writer != writer ||
                  semanticHead != null && e.previousHash != semanticHead ||
                  previousClock != null && e.clock <= previousClock ||
                  previousSequence != null &&
                      e.sequence != previousSequence + 1)) {
        throw FormatFailure('Effect differs from its atomic action.');
      }
      semanticHead = e.integrityHash;
      previousClock = e.clock;
      previousSequence = e.sequence;
    }
    // Millisecond clocks: a live record's ops are clock*10^6 + index.
    final BigInt base;
    if (sealed) {
      if (data.isNotEmpty && clock != data.last.clock) {
        throw FormatFailure('Converted record clock differs from its ops.');
      }
      base = clock.value - clock.value % _million;
    } else {
      base = clock.value - BigInt.from(math.max(0, data.length - 1));
      if (base % _million != BigInt.zero ||
          [
            for (var i = 0; i < data.length; i++)
              data[i].clock.value != base + BigInt.from(i),
          ].any((differs) => differs) ||
          previousLogical != null &&
              data.isNotEmpty &&
              data.first.sequence != previousLogical + 1) {
        throw FormatFailure('Action clock or operation ids are not derivable.');
      }
    }
    if (provenance != null) {
      _keys(provenance, {'kind', 'namespace', 'planHash', 'sourceSha256'});
      if (historical ||
          !const {
            'food.import',
            'food.purchase-import',
            'media.import',
          }.contains(provenance['kind']) ||
          !isCanonicalId(provenance['namespace']) ||
          !isEventHash(provenance['planHash']) ||
          !isEventHash(provenance['sourceSha256']) ||
          this.effects.any(
            // Every Media family but Undo may arrive by import (later
            // imports: notes, playthroughs, owned copies, enrichment).
            (e) => provenance['kind'] == 'media.import'
                ? !e.isMedia || e.media!.family == 'media.undo'
                : provenance['kind'] == 'food.import'
                ? e.food?.operation.action.name != 'add'
                : e.food == null ||
                      e.food!.operation.action == FoodAction.edit ||
                      e.food!.operation.action == FoodAction.remove ||
                      e.food!.operation.action == FoodAction.restore ||
                      e.food!.operation.action == FoodAction.undo ||
                      e.food!.operation.action == FoodAction.merge ||
                      e.food!.operation.action == FoodAction.purchaseEdit,
          )) {
        throw FormatFailure('Invalid canonical import provenance.');
      }
    }
    // Wire ops: only what cannot be derived.
    var logical = previousLogical ?? 0;
    String? prior;
    var priorClock = base;
    final ops = <Map<String, dynamic>>[];
    // A converted record without data ops keeps its exact clock: the first
    // op carries the nanoseconds after the record's millisecond (nonzero).
    final headerClock = sealed && !this.effects.any((e) => e.isData)
        ? (clock.value % _million).toInt()
        : 0;
    for (var index = 0; index < this.effects.length; index++) {
      final e = this.effects[index];
      if (e.kind == 'writer.joined' || e.kind == 'writer.named') {
        ops.add({
          'type': e.kind,
          if (e.kind == 'writer.named') 'value': jsonDecode(e.raw),
          if (index == 0 && headerClock != 0) 'clock': headerClock,
        });
        continue;
      }
      // From a line: the operation the reader just built (and whether the
      // line stored it `exact`), so it is not parsed again; from a new
      // action: its encoded bytes.
      final decoded = decodedOperations?[index];
      final Map<String, dynamic> j, identity, value;
      final String type;
      if (decoded != null) {
        final o = decoded.$1;
        j = {
          'subject': o.subject,
          'author': o.author,
          'clock': o.clock,
          'predecessor': o.predecessor,
          'referenceHash': o.referenceHash,
          'contentHash': o.contentHash,
        };
        identity = {'writer': o.writer, 'sequence': o.sequence};
        type =
            '${e.historical ? 'history.' : ''}${o.module}.'
            '${o.family}/${o.revision}';
        value = o.value;
      } else {
        j = jsonDecode(e.raw) as Map<String, dynamic>;
        final operation = j['operation'] as Map<String, dynamic>;
        identity = j['identity'] as Map<String, dynamic>;
        type =
            '${e.historical ? 'history.' : ''}${j['module']}.'
            '${operation['family']}/${operation['revision']}';
        value = j['value'] as Map<String, dynamic>;
      }
      final slim = slimOpValue(type, value, verify: decoded?.$2 ?? true);
      final op = <String, dynamic>{
        'type': type,
        if (j['subject'] != space)
          'subject': packWireString(j['subject'] as String),
        if (slim != null) 'value': packWire(slim) else 'exact': packWire(value),
      };
      if (sealed) {
        if (identity['writer'] != writer ||
            identity['sequence'] != logical + 1) {
          op['id'] = {
            'sequence': identity['sequence'],
            'writer': packWireString(identity['writer'] as String),
          };
        }
        if (j['author'] != writer) {
          op['author'] = packWireString(j['author'] as String);
        }
        final opClock = BigInt.parse(j['clock'] as String);
        final step = opClock - priorClock;
        op['clock'] = step.abs() <= _maximumSafe
            ? step.toInt()
            : opClock.toString();
        priorClock = opClock;
        if (j['predecessor'] != (prior ?? previousHash)) {
          op['predecessor'] = packWireString(j['predecessor'] as String);
        }
        if (j['referenceHash'] != j['contentHash']) {
          op['referenceHash'] = packWireString(j['referenceHash'] as String);
        }
      }
      if (identity['writer'] == writer) {
        logical = math.max(logical, identity['sequence'] as int);
      }
      prior = j['contentHash'] as String;
      ops.add(op);
    }
    final delta = <String, int>{
      for (final e in observed.entries)
        if (previousObserved[e.key]?.sequence != e.value.sequence)
          e.key: e.value.sequence,
    };
    _body = {
      'clock': (base ~/ _million).toInt(),
      if (delta.isNotEmpty)
        'observed': {
          for (final e in delta.entries) packWireString(e.key): e.value,
        },
      'ops': ops,
      'provenance': ?provenance,
    };
    hash = sha256
        .convert(
          utf8.encode(
            'tandemlog:app-action:v6\n$previousHash\n${canonicalDataJson(_body)}',
          ),
        )
        .toString();
    _encoded = canonicalDataJson({..._body, 'hash': packStoredHash(hash)});
    if (exceedsUtf8ByteLimit(_encoded, maximumUnifiedRecordBytes)) {
      throw FormatFailure(
        'Action exceeds safe record size; nothing was written.',
      );
    }
  }

  UnifiedRecord._cached(
    Map<String, dynamic> value,
    this.effects,
    String? raw, {
    this.storedMedia,
  }) : space = value['space'] as String,
       epoch = value['epoch'] as String,
       writer = value['writer'] as String,
       sequence = value['seq'] as int,
       clock = EventClock.fromJson(value['clock']),
       previousHash = value['previousHash'] as String,
       sealed = value['sealed'] as bool,
       observed = Map.unmodifiable(
         (value['observed'] as Map).map(
           (key, value) =>
               MapEntry(key as String, UnifiedFrontier(value as int)),
         ),
       ),
       provenance = value['provenance'] == null
           ? null
           : Map<String, dynamic>.unmodifiable(value['provenance'] as Map) {
    hash = value['hash'] as String;
    if (raw != null) _encoded = raw;
  }

  final String space, epoch, writer, previousHash;
  final int sequence;
  final EventClock clock;
  final List<UnifiedEffect> effects;

  /// The complete frontier of other writers this writer had seen (its own
  /// predecessor is implicit). The line stores only what changed.
  final Map<String, UnifiedFrontier> observed;
  final Map<String, dynamic>? provenance;

  /// Part of a converted prefix: its ops keep their original anchors.
  final bool sealed;

  /// The full chained hash; the line stores its first 128 bits.
  late final String hash;
  late final Map<String, dynamic> _body;
  late final String _encoded;

  /// Set for a Media action restored from the history store: its line and
  /// operations are decoded on first use.
  final StoredMediaAction? storedMedia;
  // Single-effect convenience; action consumers must iterate effects.
  UnifiedEffect get effect => effects.single;
  bool get historical => effects.every((e) => e.historical);
  // Sealed historical bodies retain original clocks while their consolidated
  // physical chain is monotonic. Live effects must follow every observed head.
  EventClock get firstClock =>
      !historical && effects.first.isData ? effects.first.clock : clock;
  String get recordId => 'app:$epoch:$writer:$sequence';

  /// The record's line, without LF.
  String encode() =>
      storedMedia == null ? _encoded : utf8.decode(storedMedia!.line);

  /// The in-memory record for the local history store (not the file format).
  Map<String, dynamic> expandedJson() => {
    ..._header,
    'effects': effects.map((e) => e.toJson()).toList(),
  };

  /// The record without its operations.
  Map<String, dynamic> get _header => {
    'space': space,
    'epoch': epoch,
    'writer': writer,
    'seq': sequence,
    'clock': clock.toJson(),
    'previousHash': previousHash,
    'observed': observed.map((k, v) => MapEntry(k, v.sequence)),
    'provenance': provenance,
    'sealed': sealed,
    'hash': hash,
  };

  /// Decodes one line given its position in the writer's chain ([context]).
  factory UnifiedRecord.decode(String raw, UnifiedChain context) {
    try {
      if (exceedsUtf8ByteLimit(raw, maximumUnifiedRecordBytes)) {
        throw FormatFailure('Action exceeds safe read limits.');
      }
      final j = jsonDecode(raw);
      if (j is! Map<String, dynamic> || j.containsKey('v')) {
        throw FormatFailure(
          'Unknown app history version. Update the app; history was preserved.',
        );
      }
      if (!j.keys.every(
            {'clock', 'hash', 'observed', 'ops', 'provenance'}.contains,
          ) ||
          !j.containsKey('clock') ||
          !j.containsKey('hash') ||
          !j.containsKey('ops')) {
        throw FormatFailure(
          'Unknown action fields. Update the app; history was preserved.',
        );
      }
      final ms = j['clock'];
      final storedHash = j['hash'];
      final wireOps = j['ops'];
      if (ms is! int ||
          ms < 0 ||
          storedHash is! String ||
          wireOps is! List ||
          wireOps.isEmpty ||
          wireOps.length > 10000) {
        throw FormatFailure('Invalid action clock, hash or operations.');
      }
      final sequence = context.sequence + 1;
      final sealed = sequence <= context.sealedCount;
      final space = context.space, writer = context.writer;
      final base = BigInt.from(ms) * _million;
      final built = _buildOps(
        wireOps,
        space: space,
        writer: writer,
        sealed: sealed,
        base: base,
        logical: context.logical,
        head: context.head,
      );
      final dataIndex = built.dataCount;
      final lastOpClock = built.lastClock == null
          ? null
          : EventClock(BigInt.parse(built.lastClock!));
      final effects = <UnifiedEffect>[];
      final decodedOperations = <(CurrentOperation, bool)?>[];
      for (final (kind, operation, raw, exact) in built.ops) {
        if (operation == null) {
          effects.add(UnifiedEffect(kind, raw!));
          decodedOperations.add(null);
          continue;
        }
        effects.add(
          CurrentOperation.withPrepared(
            operation,
            () => UnifiedEffect(kind, operation.encode()),
          ),
        );
        decodedOperations.add((operation, exact));
      }
      final historical = effects.every((e) => e.historical);
      final delta = j['observed'];
      final observed = <String, UnifiedFrontier>{
        if (!historical) ...context.observed,
      };
      if (delta != null) {
        if (delta is! Map<String, dynamic> || delta.isEmpty) {
          throw FormatFailure('Invalid action observed history.');
        }
        for (final MapEntry(key: packed, :value) in delta.entries) {
          final key = unpackWireString(packed);
          if (value is! int ||
              value <= (context.observed[key]?.sequence ?? 0)) {
            throw FormatFailure('Observed history must only move forward.');
          }
          observed[key] = UnifiedFrontier(value);
        }
      }
      final record = UnifiedRecord(
        space: space,
        epoch: context.epoch,
        writer: writer,
        sequence: sequence,
        clock: sealed
            ? (lastOpClock ?? EventClock(base))
            : EventClock(base + BigInt.from(math.max(0, dataIndex - 1))),
        previousHash: context.head,
        effects: effects,
        observed: observed,
        previousObserved: historical ? const {} : context.observed,
        previousLogical: context.logical,
        sealed: sealed,
        provenance: j['provenance'] as Map<String, dynamic>?,
        decodedOperations: decodedOperations,
      );
      if (packStoredHash(record.hash) != storedHash || record.encode() != raw) {
        throw FormatFailure('Action hash or canonical bytes differ.');
      }
      return record;
    } on FormatFailure {
      rethrow;
    } catch (e) {
      throw FormatFailure('Invalid atomic action: $e');
    }
  }

  /// The operations of one line at its chain position, built as the app
  /// reads them: (effect kind, operation or null for `writer.*`, raw of a
  /// `writer.*` effect, stored `exact`). [decode] checks them and the line;
  /// the history store restore passes the content hash and id of each
  /// operation it stored ([knownHashes], [knownIds], aligned with the ops;
  /// an id given on the line wins), so nothing is hashed again.
  static ({
    List<(String, CurrentOperation?, String?, bool)> ops,
    int dataCount,
    String? lastClock,
  })
  _buildOps(
    List<Object?> wireOps, {
    required String space,
    required String writer,
    required bool sealed,
    required BigInt base,
    required int logical,
    required String head,
    List<Object?>? knownHashes,
    List<Object?>? knownIds,
  }) {
    String? prior;
    var priorClock = base;
    var dataIndex = 0;
    String? lastClock;
    int? headerClock;
    final ops = <(String, CurrentOperation?, String?, bool)>[];
    for (var index = 0; index < wireOps.length; index++) {
      final item = wireOps[index];
      if (item is! Map<String, dynamic>) {
        throw FormatFailure('Invalid operation.');
      }
      final type = item['type'];
      if (type == 'writer.joined' || type == 'writer.named') {
        // Converted records without data ops: the first op may carry the
        // record's nanoseconds after its millisecond (1..999999).
        final c = item['clock'];
        if (c != null) {
          if (!sealed || index != 0 || c is! int || c < 1 || c >= 1000000) {
            throw FormatFailure('Invalid header event clock.');
          }
          headerClock = c;
        }
      }
      final extra = item.containsKey('clock') ? 1 : 0;
      if (type == 'writer.joined') {
        if (item.length != 1 + extra) {
          throw FormatFailure('Invalid header event.');
        }
        ops.add(('writer.joined', null, '{}', false));
        continue;
      }
      if (type == 'writer.named') {
        if (item.length != 2 + extra || item['value'] is! Map) {
          throw FormatFailure('Invalid device name event.');
        }
        ops.add((
          'writer.named',
          null,
          canonicalDataJson(item['value']),
          false,
        ));
        continue;
      }
      final match = type is String ? _opType.firstMatch(type) : null;
      final slim = item['value'], exact = item['exact'];
      if (match == null ||
          !item.keys.every((sealed ? _sealedOpKeys : _liveOpKeys).contains) ||
          (slim == null) == (exact == null) ||
          (slim ?? exact) is! Map<String, dynamic>) {
        throw FormatFailure(
          'Unknown operation or fields. Update the app; history was preserved.',
        );
      }
      final historical = match.group(1) != null;
      final module = match.group(2)!;
      final kind = '${historical ? 'history.' : ''}${_moduleKinds[module]}';
      final id = item['id'];
      String idWriter = writer;
      int idSequence = knownIds == null ? logical + 1 : knownIds[index] as int;
      if (id != null) {
        if (id is! Map ||
            id.length != 2 ||
            id['writer'] is! String ||
            id['sequence'] is! int) {
          throw FormatFailure('Invalid operation id.');
        }
        idWriter = unpackWireString(id['writer'] as String);
        idSequence = id['sequence'] as int;
      }
      final String opClock;
      if (sealed) {
        final explicit = item['clock'];
        final BigInt value;
        if (explicit is int) {
          value = priorClock + BigInt.from(explicit);
        } else if (explicit is String) {
          value = BigInt.parse(explicit);
        } else {
          throw FormatFailure('Converted operation lacks its clock.');
        }
        priorClock = value;
        opClock = value.toString();
      } else {
        opClock = (base + BigInt.from(dataIndex)).toString();
      }
      Object? unpack(Object? v) => v is String ? unpackWireString(v) : v;
      final author = unpack(item['author']) ?? writer;
      final subject = unpack(item['subject']) ?? space;
      final predecessor = unpack(item['predecessor']) ?? prior ?? head;
      final reference = unpack(item['referenceHash']);
      if (author is! String ||
          subject is! String ||
          predecessor is! String ||
          reference != null && reference is! String) {
        throw FormatFailure('Invalid operation anchors.');
      }
      final operation = CurrentOperation(
        module: module,
        space: space,
        author: author,
        writer: idWriter,
        sequence: idSequence,
        clock: opClock,
        subject: subject,
        family: match.group(3)!,
        revision: int.parse(match.group(4)!),
        value: exact != null
            ? unpackWire(exact) as Map<String, dynamic>
            : expandOpValue(
                type as String,
                unpackWire(slim) as Map<String, dynamic>,
              ),
        predecessor: predecessor,
        referenceHash: reference as String?,
        contentHash: knownHashes?[index] as String?,
      );
      ops.add((kind, operation, null, exact != null));
      prior = operation.contentHash;
      lastClock = opClock;
      if (idWriter == writer) logical = math.max(logical, idSequence);
      dataIndex++;
    }
    if (headerClock != null && dataIndex > 0) {
      throw FormatFailure('Invalid header event clock.');
    }
    return (
      ops: ops,
      dataCount: dataIndex,
      lastClock:
          lastClock ??
          (headerClock == null
              ? null
              : (base + BigInt.from(headerClock)).toString()),
    );
  }

  /// The expanded record (as [expandedJson]) of a stored row: its line [raw]
  /// and the row's [header] ([UnifiedDecodedCache.typedFields]), with every
  /// operation envelope rebuilt from the line and the stored hashes and ids.
  static Map<String, dynamic> restoreExpanded(
    String raw,
    Map<String, dynamic> header,
  ) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final hashes = header['opHashes'] as List;
    final ids = header['opIds'] as List;
    final wireOps = j['ops'] as List;
    if (hashes.length != wireOps.length || ids.length != wireOps.length) {
      throw const FormatException('Invalid stored operation mapping.');
    }
    final built = _buildOps(
      wireOps,
      space: header['space'] as String,
      writer: header['writer'] as String,
      sealed: header['sealed'] as bool,
      base: BigInt.from(j['clock'] as int) * _million,
      logical: 0,
      head: header['previousHash'] as String,
      knownHashes: hashes,
      knownIds: ids,
    );
    return <String, dynamic>{
      for (final MapEntry(:key, :value) in header.entries)
        if (key != 'opHashes' && key != 'opIds') key: value,
      'effects': <dynamic>[
        for (final (kind, operation, effectRaw, _) in built.ops)
          <String, dynamic>{
            'kind': kind,
            'raw': operation?.encode() ?? effectRaw,
          },
      ],
    };
  }

  static void _keys(Map<String, dynamic> value, Set<String> keys) {
    if (value.length != keys.length ||
        value.keys.any((k) => !keys.contains(k))) {
      throw FormatFailure(
        'Unknown action fields. Update the app; history was preserved.',
      );
    }
  }
}

/// Position in one writer's chain: what the next line needs to be decoded.
/// Everything here is a function of the earlier lines (and the manifest's
/// converted count), so it never needs to be stored.
class UnifiedChain {
  UnifiedChain(this.space, this.epoch, this.writer, {this.sealedCount = 0})
    : head = unifiedGenesis(space, epoch, writer);

  /// The chain after [records] (consecutive from record 1).
  factory UnifiedChain.after(
    String space,
    String epoch,
    String writer,
    Iterable<UnifiedRecord> records, {
    int sealedCount = 0,
  }) {
    final chain = UnifiedChain(space, epoch, writer, sealedCount: sealedCount);
    for (final r in records) {
      chain.advance(r);
    }
    return chain;
  }

  /// The chain after a known last record (its frontier and own id head).
  UnifiedChain.resume(
    this.space,
    this.epoch,
    this.writer, {
    required this.sealedCount,
    required this.sequence,
    required this.head,
    required this.observed,
    required this.logical,
    this.clock,
  });
  final String space, epoch, writer;
  final int sealedCount;
  int sequence = 0;
  String head;
  Map<String, UnifiedFrontier> observed = const {};

  /// Highest operation id in this writer's own namespace so far.
  int logical = 0;
  EventClock? clock;

  UnifiedRecord decode(String raw) => UnifiedRecord.decode(raw, this);

  /// The next live record of this chain, built the way the app appends: op
  /// `i` gets clock `ms * 10^6 + i`, the next own id and the previous op's
  /// hash as predecessor. [observed] defaults to this writer's last frontier.
  /// Does not advance the chain.
  UnifiedRecord nextLive(
    List<UnifiedEffect Function(int sequence, EventClock clock, String head)>
    builders, {
    required int ms,
    Map<String, UnifiedFrontier>? observed,
    Map<String, dynamic>? provenance,
  }) {
    final base = BigInt.from(ms) * _million;
    var id = logical, previous = head;
    final effects = <UnifiedEffect>[];
    for (var i = 0; i < builders.length; i++) {
      final e = builders[i](++id, EventClock(base + BigInt.from(i)), previous);
      if (e.isData) previous = e.integrityHash;
      effects.add(e);
    }
    return UnifiedRecord(
      space: space,
      epoch: epoch,
      writer: writer,
      sequence: sequence + 1,
      clock: EventClock(base + BigInt.from(builders.length - 1)),
      previousHash: head,
      effects: effects,
      observed: observed ?? this.observed,
      previousObserved: this.observed,
      previousLogical: logical,
      provenance: provenance,
    );
  }

  void advance(UnifiedRecord r) {
    if (r.sequence != sequence + 1 || r.previousHash != head) {
      throw FormatFailure('App writer sequence or chain differs.');
    }
    sequence = r.sequence;
    head = r.hash;
    clock = r.clock;
    if (!r.historical) observed = r.observed;
    for (final e in r.effects) {
      if (e.isData && e.writer == writer && e.sequence > logical) {
        logical = e.sequence;
      }
    }
  }

  /// Memo key of the next line: the head commits to everything before it.
  String keyOf(String raw) =>
      '${sequence < sealedCount ? 's' : 'l'}$head\n$raw';
}

/// Codec between records and their history-store rows (design/history-store.md):
/// the canonical text plus pre-decoded Task/Food fields, so a warm start
/// neither re-hashes nor re-parses effect payloads. Only this class can build
/// the private cached records/effects.
class UnifiedDecodedCache {
  // Typed field layout; part of the store binding.
  static const generation = ValidatedActionCache.layout;

  /// The typed column of [record]'s store row.
  /// The in-memory record (op envelopes, full frontier and hash) plus the
  /// typed effect fields: the line alone needs its chain context to decode.
  ///
  /// A live action of Media operations only is stored as [_mediaMark], the
  /// record header, LF and its operations' content hashes: enough to restore
  /// it as a [StoredMediaAction] without reading what it says.
  static String typedFields(UnifiedRecord record) => _isMediaAction(record)
      ? '$_mediaMark${jsonEncode({
          ...record._header,
          'media': [record.effects.first.sequence, record.effects.length],
        })}\n${[for (final e in record.effects) e.integrityHash].join()}'
      : _typedFields(record);

  static const _mediaMark = 'M';
  static bool _isMediaAction(UnifiedRecord record) =>
      !record.sealed && record.effects.every((e) => e.isMedia);

  static String _typedFields(UnifiedRecord record) => jsonEncode([
    {
      ...record._header,
      // Per operation (null for writer.* effects): its content hash and id,
      // so a restore rebuilds the envelopes from the line without hashing.
      'opHashes': [
        for (final e in record.effects) e.isData ? _contentHashOf(e.raw) : null,
      ],
      'opIds': [for (final e in record.effects) e.isData ? e.sequence : null],
    },
    [
      for (final effect in record.effects)
        if (effect.task != null)
          [effect.kind, _task(effect.task!)]
        else if (effect.food != null)
          [effect.kind, _food(effect.food!)]
        else if (effect.media != null)
          [effect.kind, effect.media!.cacheFields]
        else
          null,
    ],
  ]);

  /// Whether a row's typed column [typed] is a Media action's.
  static bool isMediaRow(Uint8List typed) =>
      typed.isNotEmpty && typed[0] == 0x4d;

  /// Records from store rows of (line, [typedFields]) pairs, both UTF-8. The
  /// line of a Media row isn't read here (it may be empty): the caller sets
  /// [StoredMediaAction.line].
  static List<UnifiedRecord> restoreRows(List<(Uint8List, Uint8List)> rows) {
    final others = restoreVerifiedBatch(
      ValidatedActionCache.fromStoredValues([
        for (final (raw, typed) in rows)
          if (!isMediaRow(typed))
            expandStoredRow(utf8.decode(raw), utf8.decode(typed)),
      ]),
    ).iterator;
    return List.unmodifiable([
      for (final (_, typed) in rows)
        if (isMediaRow(typed))
          _restoreMedia(typed)
        else
          (others..moveNext()).current,
    ]);
  }

  static UnifiedRecord _restoreMedia(Uint8List typed) {
    final end = typed.indexOf(10);
    if (end < 0) throw const FormatException('Invalid stored Media row.');
    final header =
        jsonDecode(utf8.decode(Uint8List.sublistView(typed, 1, end)))
            as Map<String, dynamic>;
    final media = header.remove('media');
    if (media is! List || media.length != 2) {
      throw const FormatException('Invalid stored Media row.');
    }
    final first = media[0] as int, count = media[1] as int;
    // A copy, so a view into the whole row (and its batch) isn't kept.
    final hashes = typed.sublist(end + 1);
    final clock = EventClock.fromJson(header['clock']);
    if (first < 1 ||
        count < 1 ||
        hashes.length != count * 64 ||
        header['sealed'] != false) {
      throw const FormatException('Invalid stored Media row.');
    }
    final action = StoredMediaAction._(
      space: header['space'] as String,
      writer: header['writer'] as String,
      firstId: first,
      length: count,
      base: clock.value - BigInt.from(count - 1),
      previousHash: header['previousHash'] as String,
      hashes: hashes,
    );
    return UnifiedRecord._cached(
      header,
      List.unmodifiable([
        for (var i = 0; i < count; i++) UnifiedEffect._storedMedia(action, i),
      ]),
      null,
      storedMedia: action,
    );
  }

  /// [restoreRows] of text rows, their Media lines set.
  static List<UnifiedRecord> restoreStored(List<(String, String)> rows) {
    final bytes = [
      for (final (raw, typed) in rows) (utf8.encode(raw), utf8.encode(typed)),
    ];
    final records = restoreRows(bytes);
    for (final (i, record) in records.indexed) {
      record.storedMedia?.line = bytes[i].$1;
    }
    return records;
  }

  /// A store row as (line, `[expanded record, typed effect fields]`): the
  /// form [ValidatedActionCache.fromStoredValues] checks.
  static (String, Object?) expandStoredRow(String raw, String typed) {
    final stored = jsonDecode(typed);
    if (stored is! List || stored.length != 2 || stored[0] is! Map) {
      throw const FormatException('Invalid stored record mapping.');
    }
    return (
      raw,
      <dynamic>[
        UnifiedRecord.restoreExpanded(
          raw,
          (stored[0] as Map).cast<String, dynamic>(),
        ),
        stored[1],
      ],
    );
  }

  /// The top-level `contentHash` of a canonical operation envelope: keys are
  /// sorted, so it is the first `"contentHash":"` (strings escape quotes).
  static String _contentHashOf(String raw) {
    const key = '"contentHash":"';
    final at = raw.indexOf(key);
    if (at < 0) throw FormatFailure('Operation without content hash.');
    return raw.substring(at + key.length, at + key.length + 64);
  }

  static List<Object?> _task(LogEvent event) => [
    event.space,
    event.writer,
    event.sequence,
    event.clock.toJson(),
    event.entity,
    event.type,
    event.data,
    event.previousHash,
    event.hash,
    event.attributedWriter,
    event.integrityHash,
    event.operationRevision,
  ];

  static List<Object?> _food(FoodRecord event) => [
    event.space,
    event.writer,
    event.sequence,
    event.clock.toJson(),
    event.operation.toJson(),
    event.previousHash,
    event.unified,
    event.attributedWriter,
    event.retainedReferenceHash,
    event.createdWith,
    event.hash,
    event.integrityHash,
  ];

  /// Reconstruct only from the opaque, deeply immutable decoded rows.
  static List<UnifiedRecord> restoreVerifiedBatch(ValidatedActionCache batch) {
    final records = <UnifiedRecord>[];
    for (final action in batch.records) {
      final value = action.value;
      UnifiedRecord._keys(value, {
        'space',
        'epoch',
        'writer',
        'seq',
        'clock',
        'previousHash',
        'observed',
        'effects',
        'provenance',
        'sealed',
        'hash',
      });
      final effects = <UnifiedEffect>[];
      for (final receipt in action.effects) {
        final kind = receipt.kind, raw = receipt.raw;
        if (kind == 'media') {
          final fields = receipt.fields;
          if (fields == null) {
            throw const FormatException('Missing cached Media fields.');
          }
          effects.add(
            UnifiedEffect._cachedMedia(
              kind,
              raw,
              MediaRecord.fromCache(fields, raw),
            ),
          );
          continue;
        }
        if (kind == 'food' || kind == 'history.food') {
          effects.add(
            UnifiedEffect._cachedFood(
              kind,
              raw,
              FoodRecord.fromDecodedCache(receipt),
            ),
          );
          continue;
        }
        if (kind != 'task' && kind != 'history.task') {
          effects.add(UnifiedEffect(kind, raw));
          continue;
        }
        final fields = receipt.fields;
        if (receipt.layout != 3 || fields == null || fields.length != 12) {
          throw const FormatException('Invalid cached Task field mapping.');
        }
        final event = LogEvent(
          fields[0] as String,
          fields[1] as String,
          fields[2] as int,
          EventClock.fromJson(fields[3]),
          fields[4] as String,
          fields[5] as String,
          fields[6] as Map<String, dynamic>,
          previousHash: fields[7] as String?,
          hash: fields[8] as String?,
          attributedWriter: fields[9] as String?,
          integrityHash: fields[10] as String?,
          operationRevision: fields[11] as int?,
          canonicalRaw: raw,
        );
        effects.add(UnifiedEffect._cachedTask(kind, raw, event));
      }
      records.add(
        UnifiedRecord._cached(value, List.unmodifiable(effects), action.raw),
      );
    }
    return List.unmodifiable(records);
  }
}

String unifiedLogName(String writer) {
  if (!isCanonicalId(writer)) throw FormatFailure('Invalid app writer.');
  return '$writer.applog';
}

/// Syncthing receives an incoming file as `.syncthing.<name>.tmp`
/// (`~syncthing~<name>.tmp` on Windows) and renames it over `<name>` once
/// complete. Such a staging copy of a valid app history is not yet delivered
/// history; admission waits for the rename. Every other unexpected `.applog`
/// name remains a fail-closed conflict.
bool isSyncthingAppLogStagingName(String name) {
  const suffix = '.tmp';
  if (!name.endsWith(suffix)) return false;
  for (final prefix in const ['.syncthing.', '~syncthing~']) {
    if (!name.startsWith(prefix)) continue;
    final staged = name.substring(prefix.length, name.length - suffix.length);
    if (!staged.endsWith('.applog')) return false;
    final writer = staged.substring(0, staged.length - 7);
    return isCanonicalId(writer) && staged == '$writer.applog';
  }
  return false;
}
