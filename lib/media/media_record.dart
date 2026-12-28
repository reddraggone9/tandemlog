import 'package:uuid/data.dart' show V5Options;
import 'package:uuid/uuid.dart';

import '../domain/current_operation.dart';
import '../domain/event.dart';
import '../domain/utf8_byte_limit.dart';

/// Media operations (design/media.md §2): module `media` in the existing
/// `tandemlog.operation` v1 envelope. Every family is required revision 2
/// (revision 1 was a test build's format; no stable release wrote Media). An
/// install that predates Media stops at the first media effect with "Update
/// the app; history was preserved".
const mediaModule = 'media';
const mediaRevision = 2;
const maximumMediaRecordBytes = 1024 * 1024;

/// Fixed UUIDv5 namespace for every derived Media identity.
const mediaNamespace = '8f3c2d1e-6a4b-4c7d-9e2f-1b5a7c3d9e40';

const mediaFamilies = {
  'entry.import',
  'entry.edit',
  'entry.auto',
  'playthrough.edit',
  'owned.edit',
  'list.edit',
  'run.edit',
  'queue.edit',
  'slot.edit',
  'source.edit',
  'setting.edit',
  'media.undo',
  'entry.notes',
  'list.notes',
  'playthrough.notes',
};

/// The collaborative notes families (design/media.md §2 "Notes"): one
/// undated Markdown field per entry, per list and per playthrough whose
/// concurrent edits merge character by character in the shared text engine
/// (ADR 0010). A playthrough's saves are its entry's operations and name it
/// in `playthrough`; an install without them stops with the update message.
const mediaNotesFamilies = {'entry.notes', 'list.notes', 'playthrough.notes'};

/// The notes field a save writes: its subject, or `entry/playthrough`.
String mediaNotesField(MediaRecord save) => save.family == 'playthrough.notes'
    ? mediaPlaythroughNotesField(
        save.subject,
        save.value['playthrough'] as String,
      )
    : save.subject;
String mediaPlaythroughNotesField(String entry, String playthrough) =>
    '$entry/$playthrough';

const mediaTypes = [
  'Game',
  'Show',
  'Season',
  'Movie',
  'Episode',
  'Book',
  'Other',
];

/// Playthrough states. `ongoing` has no finish line; `planned` is a go that
/// has not started (a replay or a goal for later).
const mediaStates = ['planned', 'inProgress', 'ongoing', 'finished', 'dropped'];
const mediaLevels = [
  'Credits',
  'Credits + extras',
  '100%',
  'Watched',
  'Read',
  'unknown',
];
const mediaTargets = ['Credits', '100%'];
const mediaVerdicts = [
  'Loved it',
  'Glad I played it',
  "Wish I'd spent the time elsewhere",
];
const mediaListKinds = ['Series', 'Developer', 'Other'];
const mediaOwnedFormats = ['physical', 'digital', 'unknown'];
const mediaSlotCandidates = ['tags', 'series'];
const mediaQueues = ['Solo', 'Together'];
const mediaRunScopes = ['all', 'chosen'];
const mediaAddonDecisions = ['included', 'skipped'];

/// Cover image sources. `bulbagarden` (rc.12, request 2026-12-20: Pokémon
/// manga chapters had no picture): a Bulbagarden Archives file name. An
/// install before it refuses a cover from it with the update message
/// ([MediaRecord.decode]); nothing it accepted changes meaning.
const mediaImageProviders = ['igdb', 'tmdb', 'bulbagarden'];

/// Catalogues a list can follow.
const mediaCatalogProviders = ['igdb', 'tmdb'];

/// IGDB's game types (game_type), camel-cased, plus `other`.
const mediaGameTypes = [
  'main',
  'dlc',
  'expansion',
  'bundle',
  'standaloneExpansion',
  'mod',
  'episode',
  'season',
  'remake',
  'remaster',
  'expandedGame',
  'port',
  'fork',
  'pack',
  'update',
  'other',
];

/// Synced settings. Values are secrets: never shown, logged or copied
/// (design/media.md §2 "Settings").
const mediaSettings = ['igdb.clientId', 'igdb.clientSecret', 'tmdb.apiKey'];

/// Source keys the app itself writes and labels; outside sources register a
/// source record under any other key.
const mediaAppSources = ['igdb', 'tmdb', 'import'];

/// Fields of the automatic layer (each value carries its source).
const mediaAutoFields = [
  'target',
  'released',
  'genres',
  'developers',
  'publishers',
  'platforms',
  'hltbMainMinutes',
  'hltb100Minutes',
  'metacritic',
  'igdbRatings',
  'ids',
  'cover',
  'gameType',
  'remakeOf',
  'versions',
  'addons',
  'lastPlayed',
  'playMinutes',
  'objectives',
  'episodes',
  // Each watch a source saw, with its person and day (rc.12). The only
  // record of what was watched: every count is worked out from it (rc.13).
  'watches',
  'matches',
  'owned',
  // The catalogue id a source found gone (TMDB 404).
  'linkGone',
];

/// Automatic-only fields whose sources' values add up instead of the newest
/// winning (design/media.md §3 "Layers"): `owned` copies a source reports.
const mediaUnionFields = {'owned'};

/// Most copies one source reports for one entry.
const maximumMediaAutoOwned = 20;

/// Fields of the manual layer: the automatic ones a person can override, plus
/// choices only a person makes.
const mediaManualFields = [
  'target',
  'released',
  'genres',
  'developers',
  'publishers',
  'platforms',
  'hltbMainMinutes',
  'hltb100Minutes',
  'metacritic',
  'ids',
  'cover',
  'gameType',
  'remakeOf',
  'lastPlayed',
  'playMinutes',
  'objectives',
  'episodes',
  'watches',
  // Hours a person set for themselves: person -> minutes.
  'personMinutes',
  'version',
  'countsFor',
];

/// Fields whose layer value is a map merged per key (ids per catalogue,
/// watches per [mediaWatchKey], own hours per person).
const mediaKeyedFields = {'ids', 'watches', 'personMinutes'};

/// One watch in the `watches` field: [person] watched the title on [day]
/// (YYYY-MM-DD; null: the day isn't known, [mediaUndated]); [episode]
/// (`s1e3`) says which one of a show or season (design/media.md §3
/// "Watches"). A source writes true; a person true, or false for "not this
/// watch", which holds against every source.
String mediaWatchKey(String person, String? day, [String? episode]) =>
    [person, day ?? mediaUndated, ?episode].join('/');

/// The day of a watch nobody knows the day of.
const mediaUndated = 'undated';

final _watchEpisode = RegExp(r'^s(0|[1-9][0-9]{0,3})e(0|[1-9][0-9]{0,4})$');

/// Most watches one write carries (a source's first run writes a show's).
const maximumMediaWatches = 10000;

const mediaBaseFields = [
  'type',
  'title',
  'partOf',
  'added',
  'addonOf',
  'deleted',
];

const maximumMediaTitle = 500,
    maximumMediaText = 200,
    maximumMediaNote = 20000,
    maximumMediaPlatformReason = 1000,
    maximumMatchOverview = 200,
    maximumMediaSecret = 500,
    maximumMediaEntries = 200000,
    maximumMediaLists = 10000,
    maximumMediaSlots = 100,
    maximumMediaListItems = 10000,
    maximumMediaQueueRows = 10000,
    maximumMediaCollection = 1000,
    maximumMediaSources = 50;

/// Derived identity of an imported or keyed Media item. [kind] is one of
/// `media-entry`, `media-list`, `media-run`, `media-queue`, `media-slot`,
/// `media-source`, `media-setting`, `media-note`, `media-playthrough`,
/// `media-owned`, `media-import`.
String mediaDerivedId(String kind, String key) => const Uuid().v5(
  mediaNamespace,
  'tandemlog:$kind:v1\n$key',
  // Without this the package also makes a random ID for a namespace it
  // then doesn't use, which costs more than the hash.
  config: const V5Options(false, null),
);

/// The queue subject of [person]'s Solo queue, or of the shared Together
/// queue of [people] (sorted person IDs; design/media.md §3 "Queues").
String mediaQueueId(String person, String queue) =>
    mediaDerivedId('media-queue', '$person\n$queue');

/// The subject of the one Together queue shared by [people] (sorted, unique).
String mediaTogetherQueueId(List<String> people) =>
    mediaDerivedId('media-queue', '${people.join('\n')}\nTogether');

/// The subject of the source record with [key].
String mediaSourceId(String key) => mediaDerivedId('media-source', key);

/// The subject of the synced setting [name].
String mediaSettingId(String name) => mediaDerivedId('media-setting', name);

/// The entry a catalogue item fills: devices that fill the same item from the
/// catalogue derive the same ID and converge (design/media.md §2).
String mediaCatalogEntryId(String provider, String id) =>
    mediaDerivedId('media-entry', 'catalog:$provider:$id');

final _tmdbTitle = RegExp(r'^(tv|movie)[:/]([0-9]{1,12})$');

/// The canonical TMDB title id (`movie:603`, `tv:1399`) of an `ids.tmdb`
/// value, which may also be the path form (`movie/603`, `tv/1399`) earlier
/// import plans wrote (design/media.md §10 "TMDB"). A season or episode path
/// (`tv/1399/season/2`) names no title: null.
String? mediaTmdbKey(Object? value) {
  if (value is! String) return null;
  final m = _tmdbTitle.firstMatch(value.trim());
  return m == null ? null : '${m[1]}:${int.parse(m[2]!)}';
}

final _tmdbSeason = RegExp(
  r'^tv/[0-9]{1,12}/season/[0-9]{1,4}(?:/episode/[0-9]{1,5})?$',
);
final _tmdbLink = RegExp(
  r'^(?:https?://)?(?:www\.)?themoviedb\.org/(tv|movie)/([0-9]{1,12})'
  r'(?:-[^/?#]*)?((?:/season/[0-9]{1,4}(?:/episode/[0-9]{1,5})?)?)/?'
  r'(?:[?#].*)?$',
  caseSensitive: false,
);

/// An `ids.tmdb` value given by the agent or an import plan, in the form the
/// app reads (design/media.md §10 "TMDB"): `movie:ID` / `tv:ID`, any case,
/// the path form, or a themoviedb.org link (its slug and query dropped). A
/// season or episode path or link stays a season path (it names no title).
/// A bare number could be a film or a show, so it and any other text are
/// refused with the accepted forms. Null and `""` pass through.
String? mediaTmdbInput(Object? value) {
  if (value == null || value == '') return value as String?;
  if (value is String) {
    final text = value.trim().toLowerCase();
    final title = mediaTmdbKey(text);
    if (title != null) return title;
    if (_tmdbSeason.hasMatch(text)) return text;
    final link = _tmdbLink.firstMatch(text);
    if (link != null) {
      final id = int.parse(link[2]!);
      return link[3]!.isEmpty ? '${link[1]}:$id' : '${link[1]}/$id${link[3]}';
    }
  }
  throw FormatException(
    'ids.tmdb is a TMDB title: movie:ID or tv:ID (movie/ID and a '
    'themoviedb.org link are read too); a bare number could be a film or '
    'a show. Got $value.',
  );
}

/// A Bulbagarden Archives file name as MediaWiki writes it in a URL
/// (underscores for spaces): any characters a file title may hold (letters
/// in any script, signs such as ♀/♂, `?`, dashes), never a space, slash,
/// percent sign, colon or MediaWiki's reserved `#<>[]|{}`; an image
/// extension. thumb.php normalises the name itself (NFC).
final _bulbaFile = RegExp(
  r'^[^\s\p{C}/\\%#<>\[\]|{}:]{1,200}\.(png|jpe?g|gif|webp)$',
  unicode: true,
  caseSensitive: false,
);

/// Whether [id] is a Bulbagarden cover id in the URL form.
bool isBulbagardenFileName(String id) =>
    _bulbaFile.hasMatch(id) && !id.contains('..') && !id.startsWith('.');

/// A `cover` value given by the agent or an import plan (review 12-21): a
/// Bulbagarden file name is written in the URL form the cover cache
/// fetches (the wiki title with spaces, a `File:` prefix, the address-bar
/// percent form, a file page link or a thumbnail's address are read too: a
/// thumbnail is named after its file); one that can't name an
/// archived image is refused rather than stored and never shown. Other
/// providers pass through.
Object? mediaCoverInput(Object? value) {
  if (value is! Map || value['provider'] != 'bulbagarden') return value;
  final given = value['id'];
  if (given is! String) return value;
  var id = given.trim();
  if (RegExp(r'^https?://', caseSensitive: false).hasMatch(id)) {
    final url = Uri.tryParse(id);
    final segments = url?.pathSegments ?? const <String>[];
    // thumb.php?f=Name.png, or …/thumb/0/0d/Name.png/300px-Name.png
    id = segments.isEmpty
        ? ''
        : segments.last == 'thumb.php'
        ? url!.queryParameters['f'] ?? ''
        : segments.length > 1 && segments.contains('thumb')
        ? segments[segments.length - 2]
        : segments.last;
  } else if (id.contains('%')) {
    try {
      id = Uri.decodeComponent(id);
    } on ArgumentError {
      // Not percent-encoded after all: refused below.
    }
  }
  id = id
      .replaceFirst(RegExp(r'^(file|image):', caseSensitive: false), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), '_')
      .replaceFirst(RegExp(r'^\d+px-'), '');
  if (!isBulbagardenFileName(id)) {
    throw FormatException(
      'cover.id for bulbagarden is an archive image file name '
      '(Name_with_underscores.png); got "$given".',
    );
  }
  return {...value, 'id': id};
}

final _sourceKey = RegExp(r'^[a-z0-9][a-z0-9._-]{0,63}$');
final _idKey = RegExp(r'^[a-z0-9][a-z0-9_-]{0,31}$');
bool isMediaSourceKey(Object? value) =>
    value is String && _sourceKey.hasMatch(value);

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
        revision: mediaRevision,
        value: Map<String, dynamic>.from(fields[6] as Map),
        predecessor: fields[7] as String,
        referenceHash: fields[8] as String,
      ),
      hash: fields[8] as String,
      raw: raw,
    );
  }

  /// An operation the history store rebuilt from its proven line, content
  /// hash included. Its text is written only if something asks for it.
  factory MediaRecord.stored(CurrentOperation operation) {
    if (operation.module != mediaModule ||
        !mediaFamilies.contains(operation.family) ||
        operation.revision != mediaRevision) {
      throw const FormatException('Unsupported stored Media operation.');
    }
    return MediaRecord._(operation, hash: operation.contentHash);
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
        revision: mediaRevision,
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
    if (!mediaFamilies.contains(operation.family) ||
        operation.revision != mediaRevision) {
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

void _line(Object? value, String what, {int max = maximumMediaText}) {
  _text(value, what, max: max, nullable: false, nonEmpty: true);
  if ((value as String).contains('\n') || value.contains('\r')) {
    _invalid('$what is one line.');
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
final _instant = RegExp(
  r'^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}(:[0-9]{2})?Z$',
);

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

/// A UTC instant to the minute or second: `2026-12-10T19:45Z`,
/// `2026-12-10T19:45:07Z` (source record run and change times).
bool isMediaInstant(Object? value) {
  if (value is! String || !_instant.hasMatch(value)) return false;
  if (!isMediaCivilDate(value.substring(0, 10))) return false;
  final h = int.parse(value.substring(11, 13));
  final mi = int.parse(value.substring(14, 16));
  final s = value.length == 20 ? int.parse(value.substring(17, 19)) : 0;
  return h < 24 && mi < 60 && s < 60;
}

/// A run member's `since` that counts every play, whatever the run's date.
const mediaSinceEver = 'ever';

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

/// Household people: sorted, unique person IDs (the workspace's users).
void _people(Object? value, String what) {
  if (value is! List) _invalid('$what must be a list.');
  if (value.length > 20) _invalid('$what has too many people.');
  for (final p in value) {
    _id(p, what);
  }
  final sorted = [...value.cast<String>()]..sort();
  if (sorted.toSet().length != sorted.length ||
      canonicalDataJson(sorted) != canonicalDataJson(value)) {
    _invalid('$what must be sorted and unique.');
  }
}

void _sortedIds(Object? value, String what, {int maxItems = 100}) {
  if (value is! List) _invalid('$what must be a list.');
  if (value.length > maxItems) _invalid('$what has too many items.');
  for (final id in value) {
    _id(id, what);
  }
  final sorted = [...value.cast<String>()]..sort();
  if (sorted.toSet().length != sorted.length ||
      canonicalDataJson(sorted) != canonicalDataJson(value)) {
    _invalid('$what must be sorted and unique.');
  }
}

void _bool(Object? value, String what) {
  if (value is! bool) _invalid('$what must be true or false.');
}

void _ref(Object? value, String what, {List<String>? providers}) {
  _keys(value, {'provider', 'id'}, required: {'provider', 'id'}, what: what);
  final m = value as Map;
  if (providers != null) {
    _choice(m['provider'], providers, '$what.provider');
  } else if (m['provider'] is! String || !_idKey.hasMatch(m['provider'])) {
    _invalid('$what.provider must be a short lower-case key.');
  }
  _line(m['id'], '$what.id');
}

void _catalogItems(
  Object? value,
  String what, {
  required Set<String> fields,
  int maxItems = 200,
}) {
  if (value is! List) _invalid('$what must be a list.');
  if (value.length > maxItems) _invalid('$what has too many items.');
  final ids = <Object?>{};
  for (final item in value) {
    _keys(item, fields, required: {'id', 'name'}, what: what);
    final m = item as Map;
    _line(m['id'], '$what.id');
    if (!ids.add(m['id'])) _invalid('$what repeats an id.');
    _line(m['name'], '$what.name', max: maximumMediaTitle);
    for (final e in m.entries) {
      switch (e.key) {
        case 'label':
          _line(e.value, '$what.label', max: 40);
        case 'overview':
          _line(e.value, '$what.overview', max: maximumMatchOverview);
        case 'released':
          _date(e.value, '$what.released', partial: true);
        case 'platforms':
          _strings(e.value, '$what.platforms', maxItems: 50);
        case 'ratings':
          _int(e.value, '$what.ratings', 0, 100000000);
        case 'gameType':
          _choice(e.value, mediaGameTypes, '$what.gameType', nullable: true);
        case 'cover':
          _ref(e.value, '$what.cover', providers: mediaImageProviders);
      }
    }
  }
}

/// `person/YYYY-MM-DD[/s1e3]`, or `undated` for the day ([mediaWatchKey]).
void _watchKey(Object? key) {
  final parts = '$key'.split('/');
  if (parts.length < 2 ||
      parts.length > 3 ||
      (parts.length == 3 && !_watchEpisode.hasMatch(parts[2]))) {
    _invalid('watches keys are person/YYYY-MM-DD[/s1e3], or undated.');
  }
  _id(parts[0], 'watches person');
  if (parts[1] != mediaUndated) _date(parts[1], 'watches day');
}

/// One layer field. [manual] allows person-only choices; the automatic layer
/// allows source-only facts.
void validateMediaLayerField(
  String field,
  Object? value, {
  bool manual = true,
}) {
  final allowed = manual ? mediaManualFields : mediaAutoFields;
  if (!allowed.contains(field)) {
    _invalid('unknown ${manual ? 'manual' : 'automatic'} field $field.');
  }
  // A manual null is "set to empty"; an automatic null removes the source's
  // value. Either way null is valid for every field.
  if (value == null) return;
  switch (field) {
    case 'target':
      _choice(value, mediaTargets, 'target');
    case 'released':
      _date(value, 'released', partial: true);
    case 'genres' || 'developers' || 'publishers' || 'platforms':
      _strings(value, field);
    case 'hltbMainMinutes' ||
        'hltb100Minutes' ||
        'playMinutes' ||
        'episodes' ||
        'igdbRatings':
      _int(value, field, 0, 100000000);
    case 'metacritic':
      _int(value, field, 0, 100);
    case 'ids':
      if (value is! Map || value.isEmpty || value.length > 30) {
        _invalid('ids must be an object with 1-30 keys.');
      }
      for (final e in value.entries) {
        if (e.key is! String || !_idKey.hasMatch(e.key as String)) {
          _invalid('ids keys are short lower-case keys.');
        }
        if (e.value != null) _line(e.value, 'ids.${e.key}');
      }
    case 'watches':
      if (value is! Map ||
          value.isEmpty ||
          value.length > maximumMediaWatches) {
        _invalid('watches must be an object with 1-$maximumMediaWatches keys.');
      }
      for (final e in value.entries) {
        _watchKey(e.key);
        if (e.value != null &&
            e.value != true &&
            !(manual && e.value == false)) {
          _invalid('a watch is true, or null to remove it.');
        }
      }
    case 'personMinutes':
      if (value is! Map || value.isEmpty || value.length > 100) {
        _invalid('personMinutes must be an object with 1-100 keys.');
      }
      for (final e in value.entries) {
        _id(e.key, 'personMinutes person');
        if (e.value != null) {
          _int(e.value, 'personMinutes.${e.key}', 0, 100000000);
        }
      }
    case 'cover':
      _ref(value, 'cover', providers: mediaImageProviders);
    case 'remakeOf':
      _ref(value, 'remakeOf');
    case 'gameType':
      _choice(value, mediaGameTypes, 'gameType');
    case 'versions':
      _catalogItems(
        value,
        'versions',
        fields: {'id', 'name', 'label', 'released', 'platforms', 'gameType'},
        maxItems: 50,
      );
    case 'addons':
      _catalogItems(
        value,
        'addons',
        fields: {'id', 'name', 'released', 'ratings'},
      );
    case 'matches':
      _catalogItems(
        value,
        'matches',
        // overview and ratings: rc.8 (TMDB namesakes); rc.7 refuses them
        // with the update message (closed key set).
        fields: {
          'id',
          'name',
          'released',
          'platforms',
          'gameType',
          'cover',
          'overview',
          'ratings',
        },
        maxItems: 20,
      );
    case 'lastPlayed':
      _date(value, 'lastPlayed');
    case 'linkGone':
      _line(value, 'linkGone', max: 100);
    case 'owned':
      _autoOwned(value);
    case 'objectives':
      _keys(
        value,
        {'open', 'label'},
        required: {'open', 'label'},
        what: 'objectives',
      );
      final o = value as Map;
      _int(o['open'], 'objectives.open', 0, 1000000);
      if (o['open'] == null) _invalid('objectives.open is a number.');
      _line(o['label'], 'objectives.label', max: 80);
    case 'version':
      _line(value, 'version');
    case 'countsFor':
      _bool(value, 'countsFor');
  }
}

void _layer(Object? value, String what, {required bool manual}) {
  _keys(
    value,
    (manual ? mediaManualFields : mediaAutoFields).toSet(),
    what: what,
  );
  for (final e in (value as Map).entries) {
    validateMediaLayerField(e.key as String, e.value, manual: manual);
  }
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
    case 'added':
      _date(value, 'added');
    case 'addonOf':
      if (value != null) _id(value, 'addonOf');
    case 'deleted':
      _bool(value, 'deleted');
    default:
      _invalid('unknown entry field $field.');
  }
}

const _playthroughFields = {
  'id',
  'state',
  'who',
  'watchers',
  'with',
  'goal',
  'started',
  'finished',
  'level',
  'verdict',
  'minutes',
  'platform',
  'platformIgdb',
  'platformReason',
  'slots',
  'deleted',
};

/// Optional in a complete playthrough: added after r2 shipped in test builds
/// (rc.4), so records from those builds, which never carry it, stay complete.
/// An older r2 install refuses a record that carries it with the update
/// message (closed key set, design/media.md §2).
const _playthroughOptional = {'deleted', 'platformReason', 'platformIgdb'};

void _playthrough(Object? value, {required bool complete}) {
  _keys(
    value,
    _playthroughFields,
    required: complete
        ? _playthroughFields.difference(_playthroughOptional)
        : const {'id'},
    what: 'playthrough',
  );
  final p = value as Map;
  if (p.length < 2) _invalid('playthrough changes nothing.');
  _id(p['id'], 'playthrough.id');
  for (final e in p.entries) {
    switch (e.key) {
      case 'state':
        _choice(e.value, mediaStates, 'playthrough.state');
      case 'who' || 'watchers':
        _people(e.value, 'playthrough.${e.key}');
      case 'with' || 'goal' || 'platform':
        _text(e.value, 'playthrough.${e.key}');
      case 'platformReason':
        _text(
          e.value,
          'playthrough.platformReason',
          max: maximumMediaPlatformReason,
        );
      case 'platformIgdb':
        _platformPair(p, 'playthrough');
      case 'started' || 'finished':
        _date(e.value, 'playthrough.${e.key}', partial: true);
      case 'level':
        _choice(e.value, mediaLevels, 'playthrough.level');
      case 'verdict':
        _choice(e.value, mediaVerdicts, 'playthrough.verdict', nullable: true);
      case 'minutes':
        _int(e.value, 'playthrough.minutes', 0, 10000000);
      case 'slots':
        _sortedIds(e.value, 'playthrough.slots', maxItems: maximumMediaSlots);
      case 'deleted':
        _bool(e.value, 'playthrough.deleted');
    }
  }
}

/// A person's copy (`owned.edit`, an import's `owned[]`). `person` (rc.6,
/// optional, written only when set; null = shared by the household) is whose
/// copy it is.
void _owned(Object? value, {required bool complete}) {
  const fields = {
    'id',
    'platform',
    'platformIgdb',
    'format',
    'via',
    'person',
    'deleted',
  };
  _keys(
    value,
    fields,
    required: complete ? {'id', 'platform', 'format', 'via'} : {'id'},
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
  if (o.containsKey('platformIgdb')) _platformPair(o, 'owned');
  if (o.containsKey('via')) _text(o['via'], 'owned.via');
  if (o['person'] != null) _id(o['person'], 'owned.person');
  if (o.containsKey('deleted')) _bool(o['deleted'], 'owned.deleted');
}

final _igdbPlatformId = RegExp(r'^[1-9][0-9]{0,9}$');

/// `platformIgdb` (IGDB platform id as decimal text) is one half of an
/// atomic pair with `platform` (design/media.md §2): it is written only in
/// the same object as a non-empty `platform`, so a reader always has a name
/// to show. Null is allowed (the platform is text only).
void _platformPair(Map o, String what) {
  final id = o['platformIgdb'];
  if (id == null) return;
  if (id is! String || !_igdbPlatformId.hasMatch(id)) {
    _invalid('$what.platformIgdb must be an IGDB platform id (digits).');
  }
  final name = o['platform'];
  if (name is! String || name.trim().isEmpty) {
    _invalid('$what.platformIgdb needs a platform name beside it.');
  }
}

/// The automatic `owned` field: the copies one source reports
/// (design/media.md §3 "Ownership from sources"), e.g. Steam's
/// `[{platform: "PC (Microsoft Windows)", platformIgdb: "6", format:
/// "digital", via: "Steam", person: "…"}]`. `person` (a person ID) is whose account it
/// is (optional).
void _autoOwned(Object? value) {
  if (value is! List || value.isEmpty) {
    _invalid('owned must be a non-empty list (null removes it).');
  }
  if (value.length > maximumMediaAutoOwned) {
    _invalid('owned has more than $maximumMediaAutoOwned copies.');
  }
  for (final item in value) {
    _keys(
      item,
      {'platform', 'platformIgdb', 'format', 'via', 'person'},
      required: {'platform', 'format'},
      what: 'owned',
    );
    final o = item as Map;
    _line(o['platform'], 'owned.platform');
    _platformPair(o, 'owned');
    _choice(o['format'], mediaOwnedFormats, 'owned.format');
    if (o['via'] != null) _line(o['via'], 'owned.via');
    if (o['person'] != null) _id(o['person'], 'owned.person');
  }
}

void _uniqueIds(List items, String what) {
  final ids = <Object?>{};
  for (final item in items) {
    if (!ids.add((item as Map)['id'])) _invalid('$what repeats an id.');
  }
}

void _addonDecisions(Object? value, String what, {required bool edit}) {
  if (value is! Map) _invalid('$what must be an object.');
  if (value.length > 200) _invalid('$what has too many add-ons.');
  for (final e in value.entries) {
    _line(e.key, '$what key');
    if (edit && e.value == null) continue;
    _choice(e.value, mediaAddonDecisions, '$what value');
  }
}

/// Automatic values by source key: `{source: {field: value}}`.
void _autoBySource(Object? value, String what) {
  if (value is! Map) _invalid('$what must be an object.');
  if (value.length > maximumMediaSources) {
    _invalid('$what has too many sources.');
  }
  for (final e in value.entries) {
    if (!isMediaSourceKey(e.key)) _invalid('$what keys are source keys.');
    _layer(e.value, '$what.${e.key}', manual: false);
    if ((e.value as Map).values.contains(null)) {
      _invalid('imported automatic values are not null.');
    }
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
        'addons',
        'owned',
        'playthroughs',
      };
      _keys(v, all, required: all, what: family);
      final base = mediaBaseFields.toSet().difference({'deleted'});
      _keys(v['values'], base, required: base, what: 'values');
      for (final e in (v['values'] as Map).entries) {
        validateMediaBaseField(e.key as String, e.value);
      }
      _layer(v['manual'], 'manual', manual: true);
      _autoBySource(v['auto'], 'auto');
      _addonDecisions(v['addons'], 'addons', edit: false);
      for (final (what, check) in [
        ('owned', _owned),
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
      _keys(v, {'values', 'manual', 'useAuto', 'addons'}, what: family);
      if (v.containsKey('values')) {
        _keys(v['values'], mediaBaseFields.toSet(), what: 'values');
        for (final e in (v['values'] as Map).entries) {
          validateMediaBaseField(e.key as String, e.value);
        }
      }
      if (v.containsKey('manual')) _layer(v['manual'], 'manual', manual: true);
      if (v.containsKey('useAuto')) {
        final fields = v['useAuto'];
        if (fields is! List) _invalid('useAuto must be a list.');
        final sorted = [...fields.cast<Object?>().map((f) => '$f')]..sort();
        for (final f in fields) {
          if (f is! String) _invalid('useAuto names fields.');
          final parts = f.split('.');
          final ok = parts.length == 1
              ? mediaManualFields.contains(f) && !mediaKeyedFields.contains(f)
              : parts.length == 2 && mediaKeyedFields.contains(parts[0]);
          if (!ok ||
              (parts.length == 2 &&
                  parts[0] == 'ids' &&
                  !_idKey.hasMatch(parts[1]))) {
            _invalid('useAuto names layer field $f.');
          }
          if (parts.length == 2 && parts[0] == 'watches') _watchKey(parts[1]);
          if (parts.length == 2 && parts[0] == 'personMinutes') {
            _id(parts[1], 'personMinutes person');
          }
        }
        if (sorted.toSet().length != sorted.length ||
            canonicalDataJson(sorted) != canonicalDataJson(fields)) {
          _invalid('useAuto names sorted, unique layer fields.');
        }
        final manual = (v['manual'] as Map?) ?? const {};
        for (final f in fields.cast<String>()) {
          final parts = f.split('.');
          if (parts.length == 1
              ? manual.containsKey(f)
              : (manual[parts[0]] as Map?)?.containsKey(parts[1]) == true) {
            _invalid('$f is both set and restored.');
          }
        }
      }
      if (v.containsKey('addons')) {
        _addonDecisions(v['addons'], 'addons', edit: true);
      }
      if (v.isEmpty || v.values.every(_empty)) {
        _invalid('entry.edit changes nothing.');
      }
    case 'entry.auto':
      _keys(
        v,
        {'source', 'auto', 'replace'},
        required: {'source', 'auto'},
        what: family,
      );
      if (!isMediaSourceKey(v['source'])) {
        _invalid('source must be a source key.');
      }
      _layer(v['auto'], 'auto', manual: false);
      if (v.containsKey('replace')) {
        if (v['replace'] != true) _invalid('replace is true when present.');
      } else if (_empty(v['auto'])) {
        _invalid('entry.auto changes nothing.');
      }
    case 'playthrough.edit':
      _keys(v, {'playthrough'}, required: {'playthrough'}, what: family);
      _playthrough(v['playthrough'], complete: false);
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
        'owners',
        'catalog',
        'deleted',
      }, what: 'values');
      final values = v['values'] as Map;
      if (values.containsKey('name')) {
        _text(values['name'], 'name', nullable: false, nonEmpty: true);
      }
      if (values.containsKey('kind')) {
        _choice(values['kind'], mediaListKinds, 'kind');
      }
      if (values.containsKey('owners')) _people(values['owners'], 'owners');
      if (values.containsKey('catalog') && values['catalog'] != null) {
        _keys(
          values['catalog'],
          {'provider', 'kind', 'id'},
          required: {'provider', 'kind', 'id'},
          what: 'catalog',
        );
        final c = values['catalog'] as Map;
        _choice(c['provider'], mediaCatalogProviders, 'catalog.provider');
        _choice(c['kind'], const [
          'collection',
          'franchise',
          'company',
        ], 'catalog.kind');
        _line(c['id'], 'catalog.id');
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
          {'entry', 'auto', 'in', 'excluded', 'manualPosition', 'after'},
          required: {'entry'},
          what: 'member',
        );
        final member = m as Map;
        _id(member['entry'], 'member.entry');
        if (!seen.add(member['entry'] as String)) {
          _invalid('members repeat an entry.');
        }
        if (member.length < 2) _invalid('member changes nothing.');
        if (member.containsKey('auto')) _bool(member['auto'], 'member.auto');
        if (member['in'] != null) _bool(member['in'], 'member.in');
        if (member.containsKey('excluded')) {
          _bool(member['excluded'], 'member.excluded');
        }
        if (member['manualPosition'] != null) {
          _position(member['manualPosition'], 'member.manualPosition');
        }
        final after = member['after'];
        if (after != null && after != 'start') {
          _id(after, 'member.after');
          if (after == member['entry']) _invalid('a member follows itself.');
        }
      }
      if (values.isEmpty && members.isEmpty) {
        _invalid('list.edit changes nothing.');
      }
    case 'run.edit':
      _keys(
        v,
        {'values', 'members'},
        required: {'values', 'members'},
        what: family,
      );
      _keys(v['values'], {
        'list',
        'person',
        'people',
        'queue',
        'goal',
        'scope',
        'since',
        'deleted',
      }, what: 'values');
      final values = v['values'] as Map;
      // `since` (rc.12): the day this pass through the list started; the
      // run counts only plays on or after it. Null: every play counts.
      if (values.containsKey('since')) _date(values['since'], 'run.since');
      if (values.containsKey('list')) _id(values['list'], 'run.list');
      if (values.containsKey('person')) _id(values['person'], 'run.person');
      if (values.containsKey('people')) {
        _people(values['people'], 'run.people');
        if ((values['people'] as List).isEmpty) {
          _invalid('run.people names nobody.');
        }
      }
      if (values.containsKey('queue')) {
        _choice(values['queue'], mediaQueues, 'run.queue');
      }
      if (values.containsKey('goal')) _text(values['goal'], 'run.goal');
      if (values.containsKey('scope')) {
        _choice(values['scope'], mediaRunScopes, 'run.scope');
      }
      if (values.containsKey('deleted')) _bool(values['deleted'], 'deleted');
      final members = v['members'];
      if (members is! List || members.length > maximumMediaListItems) {
        _invalid('members must be a bounded list.');
      }
      final seen = <String>{};
      for (final m in members) {
        // `last` (rc.11): saved for last in this run (true) or back in
        // order (null). `since` (rc.12): the day this member counts from in
        // this run, `ever` (earlier plays count whatever the run's date) or
        // null (the run's date). A member changes at least one of them.
        _keys(
          m,
          {'entry', 'in', 'last', 'since'},
          required: {'entry'},
          what: 'member',
        );
        final member = m as Map;
        _id(member['entry'], 'member.entry');
        if (!seen.add(member['entry'] as String)) {
          _invalid('members repeat an entry.');
        }
        if (!member.containsKey('in') &&
            !member.containsKey('last') &&
            !member.containsKey('since')) {
          _invalid('member changes nothing.');
        }
        if (member['since'] != mediaSinceEver) {
          _date(member['since'], 'member.since');
        }
        if (member['in'] != null) _bool(member['in'], 'member.in');
        if (member['last'] != null && member['last'] != true) {
          _invalid('member.last must be true or null.');
        }
      }
      if (values.isEmpty && members.isEmpty) {
        _invalid('run.edit changes nothing.');
      }
    case 'queue.edit':
      // Solo belongs to one `person`; Together is shared by `people`.
      _keys(v, {'person', 'people', 'queue', 'rows'}, what: family);
      _choice(v['queue'], mediaQueues, 'queue.queue');
      final together = v['queue'] == 'Together';
      final owner = together ? 'people' : 'person';
      _keys(
        v,
        {owner, 'queue', 'rows'},
        required: {owner, 'queue', 'rows'},
        what: family,
      );
      if (together) {
        _people(v['people'], 'queue.people');
        if ((v['people'] as List).isEmpty) {
          _invalid('queue.people names nobody.');
        }
      } else {
        _id(v['person'], 'queue.person');
      }
      if (subject !=
          (together
              ? mediaTogetherQueueId((v['people'] as List).cast<String>())
              : mediaQueueId(v['person'] as String, 'Solo'))) {
        _invalid('queue.edit subject is not its owner and queue.');
      }
      final rows = v['rows'];
      if (rows is! List ||
          rows.isEmpty ||
          rows.length > maximumMediaQueueRows) {
        _invalid('rows must be a bounded, non-empty list.');
      }
      final seen = <String>{};
      for (final r in rows) {
        _keys(
          r,
          {'target', 'kind', 'position', 'saved', 'removed', 'since'},
          required: {'target', 'kind'},
          what: 'row',
        );
        final row = r as Map;
        _id(row['target'], 'row.target');
        _choice(row['kind'], const ['entry', 'run'], 'row.kind');
        if (!seen.add(row['target'] as String)) {
          _invalid('rows repeat a target.');
        }
        if (row.length < 3) _invalid('row changes nothing.');
        if (row.containsKey('position')) {
          _position(row['position'], 'row.position');
        }
        if (row.containsKey('saved')) _bool(row['saved'], 'row.saved');
        if (row.containsKey('removed')) _bool(row['removed'], 'row.removed');
        // `since` (rc.12): the day an entry's row counts from (a game added
        // when already finished waits for a playthrough from that day on).
        if (row.containsKey('since')) {
          if (row['kind'] != 'entry') _invalid('row.since is for an entry.');
          _date(row['since'], 'row.since');
        }
      }
    case 'slot.edit':
      _keys(v, {'values'}, required: {'values'}, what: family);
      _keys(v['values'], {
        'name',
        'person',
        'position',
        'candidates',
        'list',
        'deleted',
      }, what: 'values');
      final values = v['values'] as Map;
      if (values.isEmpty) _invalid('slot.edit changes nothing.');
      // `list` (rc.11): the Series list a `series` slot follows; null = the
      // top Series run.
      if (values['list'] != null) _id(values['list'], 'slot.list');
      if (values.containsKey('name')) {
        _text(values['name'], 'name', nullable: false, nonEmpty: true);
      }
      if (values.containsKey('person')) _id(values['person'], 'slot.person');
      if (values.containsKey('position')) {
        _position(values['position'], 'position');
      }
      if (values.containsKey('candidates')) {
        _choice(values['candidates'], mediaSlotCandidates, 'candidates');
      }
      if (values.containsKey('deleted')) _bool(values['deleted'], 'deleted');
    case 'source.edit':
      _keys(v, {'key', 'values'}, required: {'key', 'values'}, what: family);
      if (!isMediaSourceKey(v['key']) || mediaAppSources.contains(v['key'])) {
        _invalid('source.edit key must be an outside source key.');
      }
      if (subject != mediaSourceId(v['key'] as String)) {
        _invalid('source.edit subject is not its key.');
      }
      _keys(v['values'], {
        'name',
        'description',
        'schedule',
        'notes',
        'lastRun',
        'lastChange',
        'status',
        'deleted',
      }, what: 'values');
      final values = v['values'] as Map;
      if (values.isEmpty) _invalid('source.edit changes nothing.');
      for (final e in values.entries) {
        switch (e.key) {
          case 'name':
            _line(e.value, 'source.name', max: 80);
          case 'description' || 'notes':
            _text(e.value, 'source.${e.key}', max: 2000);
          case 'schedule' || 'status':
            _text(e.value, 'source.${e.key}');
          case 'lastRun' || 'lastChange':
            if (e.value != null && !isMediaInstant(e.value)) {
              _invalid('source.${e.key} is a UTC instant (YYYY-MM-DDTHH:MMZ).');
            }
          case 'deleted':
            _bool(e.value, 'source.deleted');
        }
      }
    case 'setting.edit':
      _keys(v, {'name', 'value'}, required: {'name', 'value'}, what: family);
      _choice(v['name'], mediaSettings, 'setting.name');
      if (subject != mediaSettingId(v['name'] as String)) {
        _invalid('setting.edit subject is not its name.');
      }
      if (v['value'] != null) {
        _line(v['value'], 'setting.value', max: maximumMediaSecret);
      }
    case 'media.undo':
      _keys(v, {'retracts'}, required: {'retracts'}, what: family);
      _operationRef(v['retracts'], 'retracts');
    case 'entry.notes' || 'list.notes' || 'playthrough.notes':
      final own = {if (family == 'playthrough.notes') 'playthrough'};
      _keys(
        v,
        {...own, 'update', 'text', 'after', 'undoes'},
        required: {...own, 'update', 'text'},
        what: family,
      );
      if (own.isNotEmpty) _id(v['playthrough'], '$family.playthrough');
      final update = v['update'];
      if (update is! String ||
          update.isEmpty ||
          update.length % 4 != 0 ||
          !RegExp(r'^[A-Za-z0-9+/]*={0,2}$').hasMatch(update)) {
        _invalid('$family.update must be canonical Base64.');
      }
      _text(v['text'], '$family.text', max: maximumMediaNote, nullable: false);
      if ((v['text'] as String).length > maximumMediaNote) {
        _invalid('$family.text is longer than $maximumMediaNote.');
      }
      if (v.containsKey('after')) _operationRef(v['after'], '$family.after');
      if (v.containsKey('undoes')) {
        _operationRef(v['undoes'], '$family.undoes');
      }
  }
}

void _operationRef(Object? value, String what) {
  final parts = (value is String ? value : '').split(':');
  if (parts.length != 2 ||
      !isCanonicalId(parts[0]) ||
      !RegExp(r'^[1-9][0-9]{0,15}$').hasMatch(parts[1]) ||
      int.parse(parts[1]) > 9007199254740991) {
    _invalid('$what names an operation as writer:sequence.');
  }
}
