import 'package:uuid/uuid.dart';

import '../domain/current_operation.dart';
import '../domain/event.dart';
import '../domain/utf8_byte_limit.dart';

/// Media operations (design/media.md): module `media` in the existing
/// `tandemlog.operation` v1 envelope. Every family is required revision 1.
/// An install that predates Media stops at the first media effect with
/// "Update the app; history was preserved" and writes nothing.
const mediaModule = 'media';
const maximumMediaRecordBytes = 1024 * 1024;

/// Fixed UUIDv5 namespace for every derived Media identity.
const mediaNamespace = '8f3c2d1e-6a4b-4c7d-9e2f-1b5a7c3d9e40';

const mediaFamilies = {
  'entry.import',
  'entry.edit',
  'entry.auto',
  'entry.status',
  'playthrough.edit',
  'note.edit',
  'owned.edit',
  'list.edit',
  'slot.edit',
  'media.undo',
};

const mediaTypes = [
  'Game',
  'Show',
  'Episode',
  'Movie',
  'Book',
  'Comic',
  'Other',
];
const mediaStatuses = [
  'In progress',
  'Parked',
  'Backlog',
  'Finished',
  'Dropped',
];
const mediaTargets = ['Credits', '100%'];
const mediaLevels = [
  'Credits',
  'Credits + extras',
  '100%',
  'Watched',
  'Read',
  'unknown',
];
const mediaVerdicts = [
  'Loved it',
  'Glad I played it',
  "Wish I'd spent the time elsewhere",
];
const mediaEndings = ['finished', 'dropped', 'unfinished', 'open'];
const mediaListKinds = ['Series', 'Developer', 'Other'];
const mediaOwnedFormats = ['physical', 'digital', 'unknown'];
const mediaSlotCandidates = ['tags', 'series'];
const mediaSourceIds = [
  'igdb',
  'giantbomb',
  'hltb',
  'opencritic',
  'tvdb',
  'tmdb',
];

/// Enrichable fields, present in both the manual and the automatic layer.
const mediaLayerFields = [
  'target',
  'released',
  'genres',
  'developers',
  'publishers',
  'platforms',
  'hltbMainMinutes',
  'hltb100Minutes',
  'opencritic',
  'ids',
];
const mediaBaseFields = [
  'type',
  'title',
  'partOf',
  'status',
  'parkedReason',
  'who',
  'added',
  'deleted',
];

const maximumMediaTitle = 500,
    maximumMediaText = 200,
    maximumMediaNote = 20000,
    maximumMediaEntries = 200000,
    maximumMediaLists = 10000,
    maximumMediaSlots = 100,
    maximumMediaListItems = 10000,
    maximumMediaCollection = 1000;

/// Derived identity of an imported or keyed Media item. [kind] is one of
/// `media-entry`, `media-list`, `media-slot`, `media-note`,
/// `media-playthrough`, `media-owned`, `media-import`.
String mediaDerivedId(String kind, String key) =>
    const Uuid().v5(mediaNamespace, 'tandemlog:$kind:v1\n$key');

Never _invalid(String message) =>
    throw FormatException('Invalid Media operation: $message');

/// One canonical Media effect. Identity and order come from the envelope.
class MediaRecord {
  MediaRecord._(this.operation, {String? hash, String? raw})
    : _cachedHash = hash,
      _cachedRaw = raw;
  final CurrentOperation operation;
  final String? _cachedHash, _cachedRaw;

  /// Typed history-store fields (design/history-store.md). Rows are trusted
  /// through the store's seal, so a warm start neither re-hashes nor
  /// re-encodes; only the shape is checked.
  List<Object?> get cacheFields => [
    space,
    writer,
    sequence,
    operation.clock,
    subject,
    family,
    value,
    previousHash,
    hash,
  ];

  factory MediaRecord.fromCache(List<Object?> fields, String raw) {
    if (fields.length != 9 ||
        !mediaFamilies.contains(fields[5]) ||
        !isEventHash(fields[8]) ||
        !isEventHash(fields[7])) {
      throw const FormatException('Unsupported cached Media layout.');
    }
    final writer = fields[1] as String;
    return MediaRecord._(
      CurrentOperation(
        module: mediaModule,
        space: fields[0] as String,
        author: writer,
        writer: writer,
        sequence: fields[2] as int,
        clock: fields[3] as String,
        subject: fields[4] as String,
        family: fields[5] as String,
        revision: 1,
        value: Map<String, dynamic>.from(fields[6] as Map),
        predecessor: fields[7] as String,
        referenceHash: fields[8] as String,
      ),
      hash: fields[8] as String,
      raw: raw,
    );
  }

  factory MediaRecord({
    required String space,
    required String writer,
    required int sequence,
    required EventClock clock,
    required String previousHash,
    required String family,
    required String subject,
    required Map<String, dynamic> value,
  }) {
    validateMediaValue(family, subject, space, value);
    final record = MediaRecord._(
      CurrentOperation(
        module: mediaModule,
        space: space,
        author: writer,
        writer: writer,
        sequence: sequence,
        clock: clock.toJson(),
        subject: subject,
        family: family,
        revision: 1,
        value: value,
        predecessor: previousHash,
      ),
    );
    record._checkIdentity();
    return record;
  }

  factory MediaRecord.decode(String raw) {
    if (exceedsUtf8ByteLimit(raw, maximumMediaRecordBytes)) {
      throw const FormatException('Media record is too large.');
    }
    final CurrentOperation operation;
    try {
      operation = CurrentOperation.decode(raw, module: mediaModule);
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Malformed current Media operation.');
    }
    if (!mediaFamilies.contains(operation.family) || operation.revision != 1) {
      throw const FormatException(
        'Unknown Media operation. Update the app; history was preserved.',
      );
    }
    final record = MediaRecord._(operation);
    record._checkIdentity();
    // The record passed its content hash, so it was written on purpose: a
    // value outside what this app knows (a new choice, a wider bound, a new
    // date shape) comes from a later app, never from damage.
    try {
      validateMediaValue(
        operation.family,
        operation.subject,
        operation.space,
        operation.value,
      );
    } on FormatException catch (e) {
      if (e.message.contains('Update the app')) rethrow;
      throw FormatException(
        'Unsupported Media value (${e.message.replaceFirst('Invalid Media operation: ', '')}). '
        'Update the app; history was preserved.',
      );
    } catch (_) {
      throw const FormatException(
        'Unsupported Media value. Update the app; history was preserved.',
      );
    }
    return record;
  }

  void _checkIdentity() {
    final o = operation;
    if (!isCanonicalId(o.space) ||
        !isCanonicalId(o.writer) ||
        o.author != o.writer ||
        o.referenceHash != o.contentHash ||
        !isEventHash(o.predecessor) ||
        o.sequence < 1 ||
        o.sequence > 9007199254740991) {
      throw const FormatException(
        'Invalid Media record identity, clock or chain.',
      );
    }
    EventClock.fromJson(o.clock);
    if (exceedsUtf8ByteLimit(encode(), maximumMediaRecordBytes)) {
      throw const FormatException('Media record is too large.');
    }
  }

  String get space => operation.space;
  String get writer => operation.writer;
  String get author => operation.author;
  int get sequence => operation.sequence;
  late final EventClock clock = EventClock.fromJson(operation.clock);
  String get previousHash => operation.predecessor;
  String get hash => _cachedHash ?? operation.contentHash;
  String get family => operation.family;
  String get subject => operation.subject;
  Map<String, dynamic> get value => operation.value;
  late final String id = '$writer:$sequence';
  String encode() => _cachedRaw ?? operation.encode();
}

/// Canonical Media order: clock, then writer, then sequence.
int compareMediaRecords(MediaRecord a, MediaRecord b) {
  final c = a.clock.compareTo(b.clock);
  if (c != 0) return c;
  final w = a.writer.compareTo(b.writer);
  return w != 0 ? w : a.sequence.compareTo(b.sequence);
}

// ---------------------------------------------------------------- validation

void _keys(
  Object? value,
  Set<String> allowed, {
  Set<String> required = const {},
  required String what,
}) {
  if (value is! Map) _invalid('$what must be an object.');
  for (final key in value.keys) {
    if (!allowed.contains(key)) {
      throw FormatException(
        'Unknown Media field $what.$key. Update the app; history was preserved.',
      );
    }
  }
  for (final key in required) {
    if (!value.containsKey(key)) _invalid('$what needs $key.');
  }
}

void _id(Object? value, String what) {
  if (!isCanonicalId(value)) _invalid('$what must be a canonical UUID.');
}

void _text(
  Object? value,
  String what, {
  int max = maximumMediaText,
  bool nullable = true,
  bool nonEmpty = false,
}) {
  if (value == null && nullable) return;
  if (value is! String) _invalid('$what must be text.');
  if (value.runes.length > max) _invalid('$what is longer than $max.');
  if (nonEmpty && value.trim().isEmpty) _invalid('$what is empty.');
  if (value.runes.any((r) => r < 32 && r != 9 && r != 10 && r != 13)) {
    _invalid('$what has control characters.');
  }
}

void _choice(
  Object? value,
  List<String> choices,
  String what, {
  bool nullable = false,
}) {
  if (value == null && nullable) return;
  if (!choices.contains(value)) _invalid('$what must be one of $choices.');
}

final _civil = RegExp(r'^([0-9]{4})-([0-9]{2})-([0-9]{2})$');
final _partial = RegExp(r'^([0-9]{4})(?:-([0-9]{2})(?:-([0-9]{2}))?)?$');

bool isMediaCivilDate(Object? value) {
  if (value is! String) return false;
  final m = _civil.firstMatch(value);
  if (m == null) return false;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  if (y < 1 || mo < 1 || mo > 12 || d < 1) return false;
  final date = DateTime.utc(y, mo, d);
  return date.year == y && date.month == mo && date.day == d;
}

/// YYYY, YYYY-MM or YYYY-MM-DD.
bool isMediaPartialDate(Object? value) {
  if (value is! String) return false;
  final m = _partial.firstMatch(value);
  if (m == null) return false;
  if (m[3] != null) return isMediaCivilDate(value);
  final y = int.parse(m[1]!);
  if (y < 1) return false;
  if (m[2] != null) {
    final mo = int.parse(m[2]!);
    return mo >= 1 && mo <= 12;
  }
  return true;
}

void _date(Object? value, String what, {bool partial = false}) {
  if (value == null) return;
  if (!(partial ? isMediaPartialDate(value) : isMediaCivilDate(value))) {
    _invalid(
      '$what must be a ${partial ? 'YYYY[-MM[-DD]]' : 'YYYY-MM-DD'} date.',
    );
  }
}

void _int(Object? value, String what, int min, int max) {
  if (value == null) return;
  if (value is! int || value < min || value > max) {
    _invalid('$what must be a whole number from $min to $max.');
  }
}

void _position(Object? value, String what) {
  if (value is! int || value < -9007199254740991 || value > 9007199254740991) {
    _invalid('$what must be a whole number.');
  }
}

void _strings(Object? value, String what, {int maxItems = 100}) {
  if (value is! List) _invalid('$what must be a list.');
  if (value.length > maxItems) _invalid('$what has too many items.');
  final seen = <String>{};
  for (final item in value) {
    _text(item, what, nullable: false, nonEmpty: true);
    if (!seen.add(item as String)) _invalid('$what repeats "$item".');
  }
}

void _people(Object? value, String what) {
  _strings(value, what, maxItems: 20);
  final list = (value as List).cast<String>();
  final sorted = [...list]..sort();
  if (canonicalDataJson(sorted) != canonicalDataJson(list)) {
    _invalid('$what must be sorted.');
  }
}

void _bool(Object? value, String what) {
  if (value is! bool) _invalid('$what must be true or false.');
}

void validateMediaBaseField(String field, Object? value) {
  switch (field) {
    case 'type':
      _choice(value, mediaTypes, 'type');
    case 'title':
      _text(
        value,
        'title',
        max: maximumMediaTitle,
        nullable: false,
        nonEmpty: true,
      );
    case 'partOf':
      _text(value, 'partOf');
    case 'status':
      _choice(value, mediaStatuses, 'status');
    case 'parkedReason':
      _text(value, 'parkedReason');
    case 'who':
      _people(value, 'who');
    case 'added':
      _date(value, 'added');
    case 'deleted':
      _bool(value, 'deleted');
    default:
      _invalid('unknown entry field $field.');
  }
}

void validateMediaLayerField(String field, Object? value) {
  switch (field) {
    case 'target':
      _choice(value, mediaTargets, 'target', nullable: true);
    case 'released':
      _date(value, 'released', partial: true);
    case 'genres' || 'developers' || 'publishers' || 'platforms':
      _strings(value, field);
    case 'hltbMainMinutes' || 'hltb100Minutes':
      _int(value, field, 0, 1000000);
    case 'opencritic':
      _int(value, field, 0, 100);
    case 'ids':
      _keys(value, mediaSourceIds.toSet(), what: 'ids');
      for (final e in (value as Map).entries) {
        _text(e.value, 'ids.${e.key}');
      }
      if (value.isEmpty) _invalid('ids is empty.');
    default:
      _invalid('unknown layer field $field.');
  }
}

void _layer(Object? value, String what) {
  _keys(value, mediaLayerFields.toSet(), what: what);
  for (final e in (value as Map).entries) {
    validateMediaLayerField(e.key as String, e.value);
  }
}

void _slotOverrides(Object? value, String what) {
  if (value is! Map) _invalid('$what must be an object.');
  if (value.length > maximumMediaSlots) _invalid('$what has too many slots.');
  for (final e in value.entries) {
    _id(e.key, '$what key');
    if (e.value != null && e.value is! bool) {
      _invalid('$what values must be true, false or null.');
    }
  }
}

void _slotSet(Object? value, String what) {
  if (value is! List) _invalid('$what must be a list.');
  if (value.length > maximumMediaSlots) _invalid('$what has too many slots.');
  for (final id in value) {
    _id(id, what);
  }
  final sorted = [...value.cast<String>()]..sort();
  if (sorted.toSet().length != sorted.length ||
      canonicalDataJson(sorted) != canonicalDataJson(value)) {
    _invalid('$what must be sorted and unique.');
  }
}

void _playthrough(Object? value, {required bool complete}) {
  const fields = {
    'id',
    'started',
    'finished',
    'level',
    'verdict',
    'ended',
    'minutes',
    'platform',
    'deleted',
  };
  _keys(
    value,
    fields,
    required: complete ? fields.difference({'deleted'}) : {'id'},
    what: 'playthrough',
  );
  final p = value as Map;
  if (p.length < 2) _invalid('playthrough changes nothing.');
  _id(p['id'], 'playthrough.id');
  for (final e in p.entries) {
    switch (e.key) {
      case 'started' || 'finished':
        _date(e.value, 'playthrough.${e.key}', partial: true);
      case 'level':
        _choice(e.value, mediaLevels, 'playthrough.level');
      case 'verdict':
        _choice(e.value, mediaVerdicts, 'playthrough.verdict', nullable: true);
      case 'ended':
        _choice(e.value, mediaEndings, 'playthrough.ended');
      case 'minutes':
        _int(e.value, 'playthrough.minutes', 0, 10000000);
      case 'platform':
        _text(e.value, 'playthrough.platform');
      case 'deleted':
        _bool(e.value, 'playthrough.deleted');
    }
  }
}

void _note(Object? value, {required bool complete}) {
  const fields = {'id', 'date', 'text', 'playthrough', 'deleted'};
  _keys(
    value,
    fields,
    required: complete ? {'id', 'date', 'text', 'playthrough'} : {'id'},
    what: 'note',
  );
  final n = value as Map;
  if (n.length < 2) _invalid('note changes nothing.');
  _id(n['id'], 'note.id');
  if (n.containsKey('date')) _date(n['date'], 'note.date');
  if (n.containsKey('text')) {
    _text(
      n['text'],
      'note.text',
      max: maximumMediaNote,
      nullable: false,
      nonEmpty: true,
    );
  }
  if (n['playthrough'] != null) _id(n['playthrough'], 'note.playthrough');
  if (n.containsKey('deleted')) _bool(n['deleted'], 'note.deleted');
}

void _owned(Object? value, {required bool complete}) {
  const fields = {'id', 'platform', 'format', 'deleted'};
  _keys(
    value,
    fields,
    required: complete ? {'id', 'platform', 'format'} : {'id'},
    what: 'owned',
  );
  final o = value as Map;
  if (o.length < 2) _invalid('owned changes nothing.');
  _id(o['id'], 'owned.id');
  if (o.containsKey('platform')) {
    _text(o['platform'], 'owned.platform', nullable: false, nonEmpty: true);
  }
  if (o.containsKey('format')) {
    _choice(o['format'], mediaOwnedFormats, 'owned.format');
  }
  if (o.containsKey('deleted')) _bool(o['deleted'], 'owned.deleted');
}

void _uniqueIds(List items, String what) {
  final ids = <Object?>{};
  for (final item in items) {
    if (!ids.add((item as Map)['id'])) _invalid('$what repeats an id.');
  }
}

bool _empty(Object? x) => x is Map && x.isEmpty || x is List && x.isEmpty;

/// Closed, bounded value shape of each family. Semantics are in media_state.
void validateMediaValue(
  String family,
  String subject,
  String space,
  Map<String, dynamic> v,
) {
  if (!mediaFamilies.contains(family)) {
    throw const FormatException(
      'Unknown Media operation. Update the app; history was preserved.',
    );
  }
  _id(subject, 'subject');
  if (family == 'media.undo' ? subject != space : subject == space) {
    _invalid('$family names the wrong subject.');
  }
  switch (family) {
    case 'entry.import':
      const all = {
        'values',
        'manual',
        'auto',
        'slots',
        'autoSlots',
        'owned',
        'notes',
        'playthroughs',
      };
      _keys(v, all, required: all, what: family);
      final base = mediaBaseFields.toSet().difference({'deleted'});
      _keys(v['values'], base, required: base, what: 'values');
      for (final e in (v['values'] as Map).entries) {
        validateMediaBaseField(e.key as String, e.value);
      }
      _layer(v['manual'], 'manual');
      _layer(v['auto'], 'auto');
      _slotOverrides(v['slots'], 'slots');
      if ((v['slots'] as Map).values.contains(null)) {
        _invalid('imported slot overrides are on or off.');
      }
      _slotSet(v['autoSlots'], 'autoSlots');
      for (final (what, check) in [
        ('owned', _owned),
        ('notes', _note),
        ('playthroughs', _playthrough),
      ]) {
        final items = v[what];
        if (items is! List || items.length > maximumMediaCollection) {
          _invalid('$what must be a bounded list.');
        }
        for (final item in items) {
          check(item, complete: true);
          if ((item as Map).containsKey('deleted')) {
            _invalid('$what of an import are not deleted.');
          }
        }
        _uniqueIds(items, what);
      }
    case 'entry.edit':
      _keys(v, {'values', 'manual', 'useAuto', 'slots'}, what: family);
      if (v.containsKey('values')) {
        _keys(v['values'], mediaBaseFields.toSet(), what: 'values');
        for (final e in (v['values'] as Map).entries) {
          validateMediaBaseField(e.key as String, e.value);
        }
      }
      if (v.containsKey('manual')) _layer(v['manual'], 'manual');
      if (v.containsKey('useAuto')) {
        final fields = v['useAuto'];
        if (fields is! List) _invalid('useAuto must be a list.');
        final allowed = {
          ...mediaLayerFields.where((f) => f != 'ids'),
          for (final s in mediaSourceIds) 'ids.$s',
        };
        final sorted = [...fields.cast<String>()]..sort();
        if (fields.any((f) => !allowed.contains(f)) ||
            sorted.toSet().length != sorted.length ||
            canonicalDataJson(sorted) != canonicalDataJson(fields)) {
          _invalid('useAuto names sorted, unique layer fields.');
        }
        final manual = (v['manual'] as Map?) ?? const {};
        for (final f in fields.cast<String>()) {
          final parts = f.split('.');
          if (parts.length == 1
              ? manual.containsKey(f)
              : (manual['ids'] as Map?)?.containsKey(parts[1]) == true) {
            _invalid('$f is both set and restored.');
          }
        }
      }
      if (v.containsKey('slots')) _slotOverrides(v['slots'], 'slots');
      if (v.isEmpty || v.values.every(_empty)) {
        _invalid('entry.edit changes nothing.');
      }
    case 'entry.auto':
      _keys(v, {'auto', 'autoSlots'}, what: family);
      if (v.containsKey('auto')) _layer(v['auto'], 'auto');
      if (v.containsKey('autoSlots')) _slotSet(v['autoSlots'], 'autoSlots');
      if (v.isEmpty ||
          v.containsKey('auto') &&
              _empty(v['auto']) &&
              !v.containsKey('autoSlots')) {
        _invalid('entry.auto changes nothing.');
      }
    case 'entry.status':
      const fields = {'status', 'parkedReason', 'playthrough'};
      _keys(v, fields, required: fields, what: family);
      validateMediaBaseField('status', v['status']);
      validateMediaBaseField('parkedReason', v['parkedReason']);
      if (v['playthrough'] != null) {
        _playthrough(v['playthrough'], complete: false);
      }
    case 'playthrough.edit':
      _keys(v, {'playthrough'}, required: {'playthrough'}, what: family);
      _playthrough(v['playthrough'], complete: false);
    case 'note.edit':
      _keys(v, {'note'}, required: {'note'}, what: family);
      _note(v['note'], complete: false);
    case 'owned.edit':
      _keys(v, {'owned'}, required: {'owned'}, what: family);
      _owned(v['owned'], complete: false);
    case 'list.edit':
      _keys(
        v,
        {'values', 'members'},
        required: {'values', 'members'},
        what: family,
      );
      _keys(v['values'], {
        'name',
        'kind',
        'notes',
        'position',
        'deleted',
      }, what: 'values');
      final values = v['values'] as Map;
      if (values.containsKey('name')) {
        _text(values['name'], 'name', nullable: false, nonEmpty: true);
      }
      if (values.containsKey('kind')) {
        _choice(values['kind'], mediaListKinds, 'kind');
      }
      if (values.containsKey('notes')) {
        _text(values['notes'], 'notes', max: maximumMediaNote, nullable: false);
      }
      if (values.containsKey('position')) {
        _position(values['position'], 'position');
      }
      if (values.containsKey('deleted')) _bool(values['deleted'], 'deleted');
      final members = v['members'];
      if (members is! List || members.length > maximumMediaListItems) {
        _invalid('members must be a bounded list.');
      }
      final seen = <String>{};
      for (final m in members) {
        _keys(
          m,
          {'entry', 'in', 'excluded', 'manualPosition'},
          required: {'entry'},
          what: 'member',
        );
        final member = m as Map;
        _id(member['entry'], 'member.entry');
        if (!seen.add(member['entry'] as String)) {
          _invalid('members repeat an entry.');
        }
        if (member.length < 2) _invalid('member changes nothing.');
        if (member.containsKey('in')) _bool(member['in'], 'member.in');
        if (member.containsKey('excluded')) {
          _bool(member['excluded'], 'member.excluded');
        }
        if (member.containsKey('manualPosition')) {
          _position(member['manualPosition'], 'member.manualPosition');
        }
      }
      if (values.isEmpty && members.isEmpty) {
        _invalid('list.edit changes nothing.');
      }
    case 'slot.edit':
      _keys(v, {'values'}, required: {'values'}, what: family);
      _keys(v['values'], {
        'name',
        'position',
        'candidates',
        'deleted',
      }, what: 'values');
      final values = v['values'] as Map;
      if (values.isEmpty) _invalid('slot.edit changes nothing.');
      if (values.containsKey('name')) {
        _text(values['name'], 'name', nullable: false, nonEmpty: true);
      }
      if (values.containsKey('position')) {
        _position(values['position'], 'position');
      }
      if (values.containsKey('candidates')) {
        _choice(values['candidates'], mediaSlotCandidates, 'candidates');
      }
      if (values.containsKey('deleted')) _bool(values['deleted'], 'deleted');
    case 'media.undo':
      _keys(v, {'retracts'}, required: {'retracts'}, what: family);
      final parts = (v['retracts'] is String ? v['retracts'] as String : '')
          .split(':');
      if (parts.length != 2 ||
          !isCanonicalId(parts[0]) ||
          !RegExp(r'^[1-9][0-9]{0,15}$').hasMatch(parts[1]) ||
          int.parse(parts[1]) > 9007199254740991) {
        _invalid('retracts names an operation as writer:sequence.');
      }
  }
}
