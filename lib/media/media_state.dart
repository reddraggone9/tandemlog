import 'dart:collection';

import '../domain/event_clock.dart';
import 'media_platforms.dart';
import 'media_record.dart';
import 'member_titles.dart' show mediaSameAddonTitle;
import 'search_text.dart';

/// The Media projection (design/media.md §3): a pure fold of admitted Media
/// operations in canonical order (clock, writer, sequence). Every family is a
/// set of field writes; the last write of a field wins. Undo retracts every
/// write of its operation, so a field falls back to its previous write. The
/// fold writes nothing; it is rebuilt from canonical history.
///
/// People are person IDs (the workspace's users). Everything a person sees
/// (company, queues, Next, counts) is derived per viewing person through
/// [MediaState.view].

/// Released add-ons are offered when rated at least this often, or when
/// released within [mediaRecentDays] (design/media.md §3 "Add-ons").
const mediaAddonMinimumRatings = 10;
const mediaRecentDays = 365;

/// Catalogue-filled list members older than [mediaHiddenAgeDays] with fewer
/// than [mediaHiddenRatings] ratings are hidden by filter.
const mediaHiddenAgeDays = 730;
const mediaHiddenRatings = 20;

/// Catalogue types never shown as list members (unless a person added them).
const mediaNeverShownTypes = {'bundle', 'pack', 'mod', 'update', 'fork'};

/// Entry types that are watched, not played (rc.8, request 2026-12-14:
/// "Does 'Start' make sense for a movie? Or a show…?"): their page offers
/// Watched / Watched up to… instead of Start, "Just me" / "With …" for
/// company, and says watched where games say played.
bool mediaWatchType(String type) =>
    const {'Movie', 'Show', 'Season', 'Episode'}.contains(type);

class MediaPlaythrough {
  MediaPlaythrough._(
    this.id,
    this.state,
    this.who,
    this.watchers,
    this.withText,
    this.goal,
    this.started,
    this.finished,
    this.level,
    this.verdict,
    this.minutes,
    this.platform,
    this.platformReason,
    this.slots,
    this.order, {
    this.platformIgdb,
    this.notes = '',
    this.derived = false,
    this.watchedOut = false,
    this.unwritten = false,
    this.plannedOn,
    this.begun = false,
  });

  /// The day a planned viewing of a show or season was planned: what its
  /// people watch from then on is of it (design/media.md §3 "The day of
  /// planning"). Null: not known. It is stored as the plan's `started`, and
  /// [started] stays null on a plan: nothing has started.
  final String? plannedOn;

  /// Stored as planned, going since the first evening its people watched since
  /// [plannedOn] ([MediaEntry._begunPlans]).
  final bool begun;

  /// The playthrough's own notes field (design/media.md §2 "Notes").
  final String notes;

  /// Not stored: [MediaEntry.watchingOf], a show watched partway with no
  /// run (rc.8). Never edited by id; Finish and Drop write a new one.
  final bool derived;

  /// Written as In progress, finished by its last episode
  /// ([MediaEntry._watchedOut]).
  final bool watchedOut;

  /// A finish nothing has stored ([MediaEntry._afterDrops]): an edit of it
  /// writes the whole viewing first ([playthroughChange]).
  final bool unwritten;
  final String id, state, level;
  final List<String> who, watchers;
  final String? withText, goal, started, finished, verdict, platform;

  /// Why this platform (a planned one: why it's the intended one, e.g. the
  /// PC port lacks the DLC, kept in case that changes). Optional, rc.4.
  final String? platformReason;

  /// The IGDB platform id of [platform] when it was picked from the list
  /// (design/media.md §2): honoured only when the same operation wrote the
  /// winning `platform`, so a typed name never sits beside an old id.
  final String? platformIgdb;

  /// What rows show for the platform: the short label (`PS3`, `GameCube`)
  /// for a picked one, else the text as typed.
  String? get platformLabel =>
      platform == null ? null : MediaPlatforms.label(platform!, platformIgdb);
  final int? minutes;
  final Set<String> slots;

  /// First-write order (canonical), the last tie-break.
  final int order;

  bool involves(String person) =>
      who.contains(person) || watchers.contains(person);
  bool get active => state == 'inProgress' || state == 'ongoing';

  /// Going, but started by nobody: its last episode was marked and it was
  /// recorded whole; new episodes reopened it (design/media.md §3 "Watched
  /// out"). [MediaState.goingOf] says whether it is In progress.
  bool get recorded =>
      state == 'inProgress' && started == null && level != 'unknown';

  /// Of a show or season: going, but once finished by its last episode, on
  /// [finished] (null: a day nobody knows): new episodes brought it back. That
  /// finish is a record: what ends the viewing now leaves it (design/media.md
  /// §3 "Watched out").
  bool get cameBack =>
      active && !derived && (finished != null || level != 'unknown');

  /// Everyone in it: players, then watchers.
  Set<String> get everyone => {...who, ...watchers};

  /// This planned viewing as begun on [day] ([MediaState.nextViewingOf],
  /// [MediaEntry._begunPlans]).
  MediaPlaythrough _startedOn(String day) => MediaPlaythrough._(
    id,
    'inProgress',
    who,
    watchers,
    withText,
    goal,
    day,
    null,
    'unknown',
    null,
    null,
    platform,
    platformReason,
    slots,
    order,
    platformIgdb: platformIgdb,
    notes: notes,
    plannedOn: plannedOn,
    begun: true,
  );

  /// This viewing as finished on [day] ([MediaEntry._watchedOut]).
  MediaPlaythrough _finishedOn(String? day) => MediaPlaythrough._(
    id,
    'finished',
    who,
    watchers,
    withText,
    goal,
    started,
    finished == null || (day != null && compareMediaDates(day, finished!) > 0)
        ? day
        : finished,
    level == 'unknown' ? 'Watched' : level,
    verdict,
    minutes,
    platform,
    platformReason,
    slots,
    order,
    platformIgdb: platformIgdb,
    notes: notes,
    watchedOut: true,
    unwritten: unwritten,
    plannedOn: plannedOn,
    begun: begun,
  );
  bool get hasOutsidePeople => (withText ?? '').trim().isNotEmpty;

  /// Who this playthrough is with, as [person] sees it ([mediaCompanyKey]);
  /// null when it does not involve them.
  String? companyKey(String person) => mediaCompanyKey(
    person: person,
    who: who,
    watchers: watchers,
    withText: withText,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'state': state,
    'who': who,
    'watchers': watchers,
    'with': withText,
    'goal': goal,
    'started': started,
    'plannedOn': ?plannedOn,
    'finished': finished,
    'level': level,
    'verdict': verdict,
    'minutes': minutes,
    'platform': platform,
    // Only when set, so entries without them read (and hash for `rev`) as
    // before.
    'platformIgdb': ?platformIgdb,
    'platformReason': ?platformReason,
    if (notes.isNotEmpty) 'notes': notes,
    'slots': [...slots]..sort(),
  };
}

/// How a viewing person takes part in a playthrough (design/media.md §3).
enum MediaCompany {
  /// The person plays alone, nobody from the household watches.
  solo,

  /// The person plays and someone from the household watches ("X watching").
  watched,

  /// The person watches someone else play ("Watching X").
  watching,

  /// Two or more household people play, or people outside the household.
  together,
}

/// [person]'s company in [p], or null when [p] does not involve them.
MediaCompany? mediaCompany(MediaPlaythrough p, String person) {
  if (p.who.contains(person)) {
    if (p.who.length >= 2 || p.hasOutsidePeople) return MediaCompany.together;
    if (p.watchers.any((w) => w != person)) return MediaCompany.watched;
    return MediaCompany.solo;
  }
  if (p.watchers.contains(person)) return MediaCompany.watching;
  return null;
}

/// Identifies a run by its company as [person] sees it: the company plus the
/// other people in it (household IDs, then the outside `with` text), e.g.
/// `solo`, `watched|dana`, `watching|kim`, `together|dana|`. A person can
/// have one active playthrough per company key of an entry at once (a solo
/// and a together run of the same game; design/media.md §3 "Runs at the same
/// time"). Null when [person] is neither a player nor a watcher.
String? mediaCompanyKey({
  required String person,
  required List<String> who,
  List<String> watchers = const [],
  String? withText,
}) {
  final outside = (withText ?? '').trim().toLowerCase();
  final others = <String>{
    ...who,
    ...watchers,
  }.where((p) => p != person).toList()..sort();
  if (who.contains(person)) {
    if (who.length >= 2 || outside.isNotEmpty) {
      return 'together|${others.join(',')}|$outside';
    }
    if (others.isNotEmpty) return 'watched|${others.join(',')}';
    return 'solo';
  }
  if (watchers.contains(person)) {
    return 'watching|${([...who]..sort()).join(',')}';
  }
  return null;
}

/// An owned copy: a person's (`owned.edit`, [source] null) or one a source
/// reports in the automatic `owned` field ([source] set; design/media.md §3
/// "Ownership from sources"). Either kind can belong to one person
/// ([person]) or to the household (null).
class MediaOwned {
  const MediaOwned(
    this.id,
    this.platform,
    this.format,
    this.via, {
    this.platformIgdb,
    this.source,
    this.person,
    this.alsoFrom = const [],
  });
  final String id, platform, format;
  final String? via;

  /// IGDB platform id (picked from the list), honoured as for playthroughs.
  final String? platformIgdb;

  /// The source key that reports this copy; null for a person's own.
  final String? source;

  /// Whose copy it is (a person ID; for a source copy, whose account);
  /// null = shared by the household.
  final String? person;

  /// The copy counts as [person]'s: theirs or the household's.
  bool ownedBy(String person) => this.person == null || this.person == person;

  /// Source copies this person's copy stands for (the same copy, shown once:
  /// `PC · digital · Steam`).
  final List<MediaOwned> alsoFrom;

  bool get automatic => source != null;

  /// Short platform label for rows.
  String get platformLabel => MediaPlatforms.label(platform, platformIgdb);

  /// Store shown for the copy: its own, else a source's it stands for.
  String? get store => (via ?? '').trim().isNotEmpty
      ? via
      : alsoFrom.map((o) => o.via).nonNulls.firstOrNull;

  /// Same platform: the same IGDB id when both have one, else the same name.
  bool samePlatform(MediaOwned other) {
    if (platformIgdb != null && other.platformIgdb != null) {
      return platformIgdb == other.platformIgdb;
    }
    return platform.trim().toLowerCase() == other.platform.trim().toLowerCase();
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'platform': platform,
    'platformIgdb': ?platformIgdb,
    'format': format,
    'via': via,
    'person': ?person,
  };

  /// A source copy as the CLI shows it.
  Map<String, Object?> toAutoJson() => {
    'platform': platform,
    'platformIgdb': ?platformIgdb,
    'format': format,
    'via': ?via,
    'person': ?person,
  };
}

/// One catalogue item of `versions`, `addons` or `matches`.
class MediaCatalogItem {
  MediaCatalogItem(Map raw)
    : id = raw['id'] as String,
      name = raw['name'] as String,
      label = raw['label'] as String?,
      released = raw['released'] as String?,
      ratings = raw['ratings'] as int?,
      gameType = raw['gameType'] as String?,
      cover = raw['cover'] as Map?,
      overview = raw['overview'] as String?,
      platforms = ((raw['platforms'] as List?) ?? const []).cast<String>();
  final String id, name;
  final String? label, released, gameType;

  /// One line of what it is (matches from TMDB, rc.8).
  final String? overview;

  /// Ratings (add-ons) or votes (TMDB matches): popularity.
  final int? ratings;
  final List<String> platforms;

  /// `{provider, id}` of the item's cover (matches), if the catalogue has one.
  final Map? cover;
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'label': ?label,
    'released': ?released,
    'ratings': ?ratings,
    'gameType': ?gameType,
    if (platforms.isNotEmpty) 'platforms': platforms,
    'cover': ?cover,
    'overview': ?overview,
  };
}

/// An automatic value and where it came from.
class MediaAutoValue {
  const MediaAutoValue(this.source, this.value, this.order);
  final String source;
  final Object? value;

  /// Canonical order of the write, so the newest source write wins.
  final int order;
}

String _releaseKey(String date) => switch (date.length) {
  4 => '$date-00-00',
  7 => '$date-00',
  _ => date,
};

/// Compares dates of differing precision; a year sorts before its months.
int compareMediaDates(String a, String b) =>
    _releaseKey(a).compareTo(_releaseKey(b));

/// Where a shown Last played comes from, in the order a tie names them.
enum MediaPlayedFrom { source, finished, dropped, started, person }

/// A shown Last played: the date, where it comes from and, for
/// [MediaPlayedFrom.source], the source keys reporting it (sorted).
typedef MediaLastPlayed = ({
  String date,
  MediaPlayedFrom from,
  List<String> sources,
});

/// Unknown dates count as released; only a known future date holds an entry.
bool mediaReleased(String? released, String today) {
  if (released == null) return true;
  return released.compareTo(today.substring(0, released.length)) <= 0;
}

/// Whole days from [date] (any precision; a year or month counts from its
/// first day) to [today].
int mediaDaysSince(String date, String today) {
  final key = _releaseKey(date).replaceAll('-00', '-01');
  final d = DateTime.utc(
    int.parse(key.substring(0, 4)),
    int.parse(key.substring(5, 7)),
    int.parse(key.substring(8, 10)),
  );
  final t = DateTime.utc(
    int.parse(today.substring(0, 4)),
    int.parse(today.substring(5, 7)),
    int.parse(today.substring(8, 10)),
  );
  return t.difference(d).inDays;
}

/// One watch of an entry ([MediaEntry.watches]).
typedef MediaWatch = ({String person, String? day, String? episode});

class MediaEntry {
  MediaEntry._(this.id);
  final String id;
  String type = 'Game', title = 'Untitled';
  String? partOf, added, addonOf;
  bool deleted = false;

  /// What a person set; absent keys have no manual value.
  final Map<String, Object?> manual = {};

  /// Automatic values by field, one per source.
  Map<String, Map<String, MediaAutoValue>> autoBySource = const {};

  /// Add-on decisions by catalogue id: included or skipped (absent =
  /// undecided).
  final Map<String, String> addonDecisions = {};

  /// The playthroughs as written, oldest first.
  List<MediaPlaythrough> written = const [];

  /// When each playthrough's state was last written, in canonical order.
  Map<String, int> _saidOrder = const {};

  /// The playthroughs, a planned viewing they have watched of since shown as
  /// going ([_begunPlans]) and one whose last episode was watched as finished
  /// ([_watchedOut]).
  late final List<MediaPlaythrough> playthroughs = _watchedOut();

  /// By the ID of a finish after a drop ([_afterDrops]) that somebody deleted
  /// or wrote notes for: its notes, null when it was deleted.
  Map<String, String?> _afterDropSaid = const {};

  /// The notes field (design/media.md §2 "Notes").
  String notesText = '';
  List<MediaOwned> owned = const [];

  /// The automatic value shown for [name]: the newest write among sources.
  MediaAutoValue? auto(String name) {
    final bySource = autoBySource[name];
    if (bySource == null) return null;
    MediaAutoValue? best;
    for (final v in bySource.values) {
      if (best == null || v.order > best.order) best = v;
    }
    return best;
  }

  /// Display value (design/media.md §3): manual beats automatic, except
  /// lastPlayed (latest of all), playMinutes (sum of sources unless a person
  /// set one) and the keyed maps (per key).
  Object? field(String name) {
    switch (name) {
      case 'ids':
        return ids;
      case 'watches':
        return _keyed('watches');
      case 'lastPlayed':
        return lastPlayed;
      case 'playMinutes':
        if (manual.containsKey(name)) return manual[name];
        final values = (autoBySource[name] ?? const {}).values
            .map((v) => v.value)
            .whereType<int>();
        return values.isEmpty ? null : values.fold<int>(0, (a, b) => a + b);
    }
    return manual.containsKey(name) ? manual[name] : auto(name)?.value;
  }

  bool isManual(String name) => manual.containsKey(name);

  /// The source key behind a displayed automatic value (null when the shown
  /// value is manual or absent). For sums, the sources that add up.
  List<String> sourcesOf(String name) {
    if (mediaUnionFields.contains(name)) {
      return [...?autoBySource[name]?.keys]..sort();
    }
    if (name == 'playMinutes' && !isManual(name)) {
      return [...?autoBySource[name]?.keys]..sort();
    }
    if (name == 'lastPlayed') {
      final shown = lastPlayed;
      return [
        for (final v in (autoBySource[name] ?? const {}).values)
          if (v.value == shown) v.source,
      ]..sort();
    }
    if (name == 'watches') return [...?autoBySource[name]?.keys]..sort();
    if (isManual(name)) return const [];
    final a = auto(name);
    return a == null ? const [] : [a.source];
  }

  Map<String, Object?> _keyed(String name) {
    final out = <String, Object?>{};
    final autos = (autoBySource[name] ?? const {}).values.toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    for (final a in autos) {
      for (final e in (a.value as Map).entries) {
        out[e.key as String] = e.value;
      }
    }
    final m = manual[name] as Map?;
    for (final e in (m ?? const {}).entries) {
      out[e.key as String] = e.value;
    }
    out.removeWhere((_, v) => v == null);
    return out;
  }

  late final Map<String, String> ids = Map.unmodifiable(
    _keyed('ids').cast<String, String>(),
  );

  /// The watches of every entry of this show ([MediaProjection._link]): a
  /// show, its seasons and its episodes can each be an entry, and what was
  /// watched is one fact whichever of them it was recorded on. Null: no
  /// other entry of the show.
  Map<String, bool>? _linked;

  /// This entry's own watches: true, or false where a person said "not this
  /// watch" (it holds against every source).
  Map<String, bool> get _ownWatches => _keyed('watches').cast<String, bool>();

  static final _placePath = RegExp(
    r'^tv[:/]([0-9]+)(?:[:/]season[:/]([0-9]+)(?:[:/]episode[:/]([0-9]+))?)?$',
  );

  /// The TMDB show, season and episode (`s1e3`) this is; null for anything
  /// else, or without the path that says so.
  late final ({String show, int? season, String? episode})? place = () {
    if (type != 'Show' && type != 'Season' && type != 'Episode') return null;
    final m = _placePath.firstMatch(ids['tmdb'] ?? '');
    if (m == null ||
        (type == 'Show') != (m[2] == null) ||
        (type == 'Episode') != (m[3] != null)) {
      return null;
    }
    final season = m[2] == null ? null : int.parse(m[2]!);
    return (
      show: m[1]!,
      season: season,
      episode: m[3] == null ? null : 's${season}e${int.parse(m[3]!)}',
    );
  }();

  /// Every watch (design/media.md §3 "Watches"), newest day first, those of
  /// an unknown day (null) last. [episode] (`s1e3`) names one of a show or
  /// season.
  late final List<MediaWatch> watches = [
    for (final w in (_linked ?? _ownWatches).entries)
      if (w.value)
        if (w.key.split('/') case final p)
          (
            person: p[0],
            day: p[1] == mediaUndated ? null : p[1],
            episode: p.length > 2 ? p[2] : null,
          ),
  ]..sort(_newestFirst);

  static int _newestFirst(MediaWatch a, MediaWatch b) {
    final c = (b.day ?? '').compareTo(a.day ?? '');
    if (c != 0) return c;
    final d = a.person.compareTo(b.person);
    return d != 0 ? d : (a.episode ?? '').compareTo(b.episode ?? '');
  }

  /// Per person, what they watched (an episode, or '' for the title itself)
  /// and the last day they did (null: unknown).
  late final Map<String, Map<String, String?>> _lastWatches = () {
    final out = <String, Map<String, String?>>{};
    for (final w in watches) {
      (out[w.person] ??= {}).putIfAbsent(w.episode ?? '', () => w.day);
    }
    return out;
  }();

  /// Per person, how much of this they watched, always worked out from
  /// [watches]: a show's or season's episodes (specials aside), 1 for a film
  /// or an episode. People who watched none of it aren't in it.
  late final Map<String, int> watched = {
    for (final p in _lastWatches.keys)
      if (type == 'Show' || type == 'Season')
        if (episodesWatched(p).length case final n when n > 0) p: n else ...{}
      else if (mediaWatchType(type))
        p: 1,
  };

  /// The episodes (`s1e3`) [person] watched, with [since] only those watched
  /// on or after that day (never one whose day isn't known). Specials
  /// (season 0) are left out, as they are of the episode total, unless
  /// [specials].
  Set<String> episodesWatched(
    String person, {
    String? since,
    bool specials = false,
  }) => {
    for (final e in (_lastWatches[person] ?? const {}).entries)
      if (e.key.isNotEmpty &&
          (specials || !e.key.startsWith('s0e')) &&
          (since == null || (e.value?.compareTo(since) ?? -1) >= 0))
        e.key,
  };

  /// Whether [person] watched [episode], with [since] on or after that day.
  bool hasWatched(String person, String episode, {String? since}) {
    final mine = _lastWatches[person];
    return mine != null &&
        mine.containsKey(episode) &&
        (since == null || (mine[episode]?.compareTo(since) ?? -1) >= 0);
  }

  /// Whether a watch of [episode] by [person] on or before [until] (or of a day
  /// nobody knows) was once taken back.
  bool tookBack(String person, String episode, {String? until}) =>
      (_linked ?? _ownWatches).entries.any((w) {
        if (w.value) return false;
        final p = w.key.split('/');
        return p[0] == person &&
            p.length > 2 &&
            p[2] == episode &&
            (until == null ||
                p[1] == mediaUndated ||
                p[1].compareTo(until) <= 0);
      });

  /// The last known day [person] watched this (any episode of a show), or
  /// only as [source] recorded it on this entry.
  String? lastWatch(String person, {String? source}) {
    String? best;
    void offer(String? day) {
      if (day != null && (best == null || day.compareTo(best!) > 0)) best = day;
    }

    if (source == null) {
      (_lastWatches[person] ?? const {}).values.forEach(offer);
      return best;
    }
    for (final k in _sourceWatches(source)) {
      final p = k.split('/');
      if (p[0] == person && p[1] != mediaUndated) offer(p[1]);
    }
    return best;
  }

  /// Whether what [source] says of play here (`lastPlayed`, `playMinutes`)
  /// is [person]'s (design/media.md §3 "Whose play"): the people its
  /// `watches` name, or everyone when it names nobody. Of a game someone
  /// plays only with [person] (every run of theirs has both), it is
  /// [person]'s too, unless a source of [person]'s own reports the game.
  bool playIsOf(String source, String? person) {
    if (person == null || mediaWatchType(type)) return true;
    final named = _playersOf(source);
    if (named.isEmpty || named.contains(person)) return true;
    if ((autoBySource['watches'] ?? const {}).keys.any(
      (s) => _playersOf(s).contains(person),
    )) {
      return false;
    }
    return named.any((other) {
      final runs = playthroughs.where(
        (p) => p.state != 'planned' && p.involves(other),
      );
      return runs.isNotEmpty && runs.every((p) => p.involves(person));
    });
  }

  Set<String> _playersOf(String source) => {
    for (final k in _sourceWatches(source)) k.substring(0, k.indexOf('/')),
  };

  /// Whether [source] says something of this entry that isn't only someone
  /// else's play.
  bool concerns(String source, String? person) =>
      playIsOf(source, person) ||
      autoBySource.entries.any(
        (f) =>
            !const {'lastPlayed', 'playMinutes', 'watches'}.contains(f.key) &&
            f.value.containsKey(source),
      );

  /// Hours as [person] sees them: what they set for themselves, else what
  /// was set for everyone, else the sum of the sources whose play is theirs
  /// ([playIsOf]). Null [person]: [playMinutes], everyone's together.
  int? playMinutesOf(String? person) {
    if (person == null) return playMinutes;
    if (ownMinutes(person) case final own?) return own;
    if (manual.containsKey('playMinutes')) return manual['playMinutes'] as int?;
    int? sum;
    for (final v in (autoBySource['playMinutes'] ?? const {}).values) {
      if (playIsOf(v.source, person)) sum = (sum ?? 0) + (v.value as int);
    }
    return sum;
  }

  /// The sources that add up to [playMinutesOf] (none for hours set by hand).
  List<String> playMinutesSources(String? person) =>
      (person != null && ownMinutes(person) != null) || isManual('playMinutes')
      ? const []
      : ([
          for (final s in (autoBySource['playMinutes'] ?? const {}).keys)
            if (playIsOf(s, person)) s,
        ]..sort());

  /// The hours [person] set for themselves.
  int? ownMinutes(String person) =>
      (manual['personMinutes'] as Map?)?[person] as int?;

  /// The day [person] set by hand as their own last played (the latest, when
  /// two devices each set one). Of a film or show a day by hand is a watch.
  String? ownPlayed(String person) {
    if (mediaWatchType(type)) return null;
    String? best;
    for (final k in ownPlayedKeys(person)) {
      final day = k.substring(person.length + 1);
      if (best == null || day.compareTo(best) > 0) best = day;
    }
    return best;
  }

  /// The `watches` keys behind [ownPlayed].
  Iterable<String> ownPlayedKeys(String person) => [
    for (final e in ((manual['watches'] as Map?) ?? const {}).entries)
      if (e.value == true &&
          (e.key as String).startsWith('$person/') &&
          e.key != mediaWatchKey(person, null))
        e.key as String,
  ];

  Iterable<String> _sourceWatches(String source) =>
      ((autoBySource['watches']?[source]?.value as Map?) ?? const {}).keys
          .cast<String>();

  /// Last played as [person] sees it (design/media.md §3 "Last played"):
  /// the latest of the sources' dates, a person's own date, and the end
  /// (finish or drop) or start of each of [person]'s playthroughs (every
  /// playthrough when [person] is null). A start counts: a run started that
  /// day was played that day, which the sources may not have synced yet.
  /// With [run] (one row of In progress or Ongoing) the starts of the
  /// person's other running runs don't count, so a solo and a together run
  /// of one game each keep their own date. On a tie the source is named,
  /// then a finish, a drop, a start, the person's own date. Null when
  /// nothing has a date.
  MediaLastPlayed? lastPlayedOf(String? person, {MediaPlaythrough? run}) =>
      _lastPlayed.putIfAbsent((
        person,
        run?.id,
        true,
      ), () => _latestPlayed(person, run, true));
  late final _lastPlayed = <(String?, String?, bool), MediaLastPlayed?>{};

  /// [lastPlayedOf] without the person's own date: what that date has to be
  /// later than to change Last played.
  MediaLastPlayed? lastPlayedFloor(String? person) => _lastPlayed.putIfAbsent((
    person,
    null,
    false,
  ), () => _latestPlayed(person, null, false));

  MediaLastPlayed? _latestPlayed(
    String? person,
    MediaPlaythrough? run,
    bool withManual,
  ) {
    MediaLastPlayed? best;
    void offer(String? date, MediaPlayedFrom from, [String? source]) {
      if (date == null) return;
      final b = best;
      final c = b == null ? 1 : compareMediaDates(date, b.date);
      if (c > 0 || (c == 0 && from.index < b!.from.index)) {
        best = (date: date, from: from, sources: [?source]);
      } else if (c == 0 && from == b!.from && source != null) {
        best = (
          date: date,
          from: from,
          sources: [...b.sources, source]..sort(),
        );
      }
    }

    for (final MapEntry(:key, :value)
        in (autoBySource['lastPlayed'] ?? const {}).entries) {
      if (!playIsOf(key, person)) continue;
      // A source that records each watch says who it was: only [person]'s
      // own count for them.
      // (one that knows no day for any of them has only its date to give).
      // Of a game one shares with the person it names, theirs is the date.
      final own =
          person != null &&
          (mediaWatchType(type) || _playersOf(key).contains(person)) &&
          _sourceWatches(key).any(
            (k) =>
                k.split('/')[1] != mediaUndated &&
                (mediaWatchType(type) || k.startsWith('$person/')),
          );
      offer(
        own ? lastWatch(person, source: key) : value.value as String?,
        MediaPlayedFrom.source,
        key,
      );
    }
    // By hand on a game: the person's own date, as `lastPlayed` was.
    final watched = person == null || (!withManual && !mediaWatchType(type))
        ? null
        : lastWatch(person);
    if (watched case final day?) {
      // Recorded by hand, or on another entry of the show.
      if (best == null || compareMediaDates(day, best!.date) > 0) {
        offer(day, MediaPlayedFrom.person);
      }
    }
    for (final p in playthroughs) {
      if (p.state == 'planned') continue;
      if (person != null && !p.involves(person)) continue;
      offer(
        p.finished,
        p.state == 'dropped'
            ? MediaPlayedFrom.dropped
            : MediaPlayedFrom.finished,
      );
      if (run == null || !p.active || p.id == run.id) {
        offer(p.started, MediaPlayedFrom.started);
      }
    }
    if (withManual) {
      offer(manual['lastPlayed'] as String?, MediaPlayedFrom.person);
    }
    return best;
  }

  /// The `lastPlayed` field's own value: the latest of the sources' dates and
  /// a person's date (the layers, §3). Pages, rows, In progress order and the
  /// CLI show [lastPlayedOf], which also counts playthroughs.
  late final String? lastPlayed = () {
    String? best = manual['lastPlayed'] as String?;
    for (final v in (autoBySource['lastPlayed'] ?? const {}).values) {
      final d = v.value as String?;
      if (d != null && (best == null || d.compareTo(best) > 0)) best = d;
    }
    return best;
  }();

  String? get target => field('target') as String?;
  String? get released => field('released') as String?;
  int? get hltbMainMinutes => field('hltbMainMinutes') as int?;
  int? get hltb100Minutes => field('hltb100Minutes') as int?;
  int? get metacritic => field('metacritic') as int?;
  int? get igdbRatings => field('igdbRatings') as int?;
  int? get playMinutes => field('playMinutes') as int?;
  int? get episodes => field('episodes') as int?;
  String? get gameType => field('gameType') as String?;
  String? get version => manual['version'] as String?;
  bool get countsFor => manual['countsFor'] == true;
  Map? get cover => field('cover') as Map?;
  Map? get remakeOf => field('remakeOf') as Map?;
  List<String> list(String name) =>
      ((field(name) as List?) ?? const []).cast<String>();

  /// Open objectives as a source reports them: `{open, label}`.
  ({int open, String label})? get objectives {
    final o = field('objectives') as Map?;
    return o == null
        ? null
        : (open: o['open'] as int, label: o['label'] as String);
  }

  List<MediaCatalogItem> _items(String name) => [
    for (final raw in (field(name) as List?) ?? const [])
      MediaCatalogItem(raw as Map),
  ];
  late final List<MediaCatalogItem> versions = _items('versions');
  late final List<MediaCatalogItem> addons = _items('addons');

  /// Most-voted first (rc.8); matches without votes keep their order.
  late final List<MediaCatalogItem> matches = () {
    final items = [..._items('matches').indexed]
      ..sort((a, b) {
        final c = (b.$2.ratings ?? 0).compareTo(a.$2.ratings ?? 0);
        return c != 0 ? c : a.$1.compareTo(b.$1);
      });
    return List<MediaCatalogItem>.unmodifiable(items.map((x) => x.$2));
  }();

  /// The picked version, else none (rows then show no chip).
  MediaCatalogItem? get versionPick =>
      versions.where((v) => v.id == version).firstOrNull;

  /// Add-ons this entry offers as of [today]: released, and rated at least
  /// [mediaAddonMinimumRatings] times or released within [mediaRecentDays]
  /// (a decided add-on always stays listed). An unreleased add-on is offered
  /// once it is out.
  List<MediaCatalogItem> offeredAddons(String today) => [
    for (final a in addons)
      if (addonDecisions.containsKey(a.id) ||
          (mediaReleased(a.released, today) &&
              ((a.ratings ?? 0) >= mediaAddonMinimumRatings ||
                  (a.released != null &&
                      mediaDaysSince(a.released!, today) <= mediaRecentDays))))
        a,
  ];

  /// Offered add-ons with no decision. What people see as "not decided"
  /// leaves out the ones somebody already played or planned
  /// ([MediaState.undecidedAddons]).
  List<MediaCatalogItem> undecidedAddons(String today) => [
    for (final a in offeredAddons(today))
      if (!addonDecisions.containsKey(a.id)) a,
  ];

  /// The catalogue link is dead: TMDB answered "no such title" for the id
  /// linked now (rc.8 item 6; a 2026-12-14 sweep found two). Relinking
  /// clears it at once (the gone id no longer matches), a later fill for good.
  bool get linkGone {
    final gone = autoBySource['linkGone']?['tmdb']?.value;
    return gone is String && gone == mediaTmdbKey(ids['tmdb']);
  }

  /// "Choose match": the catalogue offered several and none is linked (by
  /// any catalogue: IGDB for games, TMDB for shows and films).
  bool get needsMatch =>
      matches.isNotEmpty &&
      !ids.containsKey('igdb') &&
      !ids.containsKey('tmdb');

  /// A person added or touched this entry: a playthrough, note, owned copy
  /// a person entered or manual value (a queue row is checked by the
  /// projection). The one definition (the catalogue's snapshot uses it too):
  /// copies a source reports don't count, so a game Steam reports doesn't
  /// unhide old list members or change a run's N of M or Next.
  bool get personal =>
      playthroughs.isNotEmpty ||
      notesText.isNotEmpty ||
      owned.isNotEmpty ||
      manual.isNotEmpty;

  /// Copies the sources report (the automatic `owned` field, every source:
  /// a union, never newest-wins), by source key, then as reported.
  late final List<MediaOwned> autoOwned = () {
    final bySource = autoBySource['owned'] ?? const {};
    final out = <MediaOwned>[];
    for (final source in bySource.keys.toList()..sort()) {
      final list = bySource[source]!.value;
      if (list is! List) continue;
      for (final (i, raw) in list.indexed) {
        final o = raw as Map;
        out.add(
          MediaOwned(
            '$source#$i',
            o['platform'] as String,
            (o['format'] as String?) ?? 'unknown',
            o['via'] as String?,
            platformIgdb: o['platformIgdb'] as String?,
            source: source,
            person: o['person'] as String?,
          ),
        );
      }
    }
    return List<MediaOwned>.unmodifiable(out);
  }();

  /// Every copy as the entry page shows it: people's copies, then the
  /// sources' copies a person's copy doesn't already stand for (same
  /// platform, format the same or unknown, store empty or the same).
  late final List<MediaOwned> ownedCopies = () {
    final absorbed = <String, List<MediaOwned>>{};
    final rest = <MediaOwned>[];
    for (final a in autoOwned) {
      final mine = owned.where((o) {
        if (!o.samePlatform(a)) return false;
        // One person's copy doesn't stand for another person's account.
        if (o.person != null && a.person != null && o.person != a.person) {
          return false;
        }
        final formatOk =
            o.format == a.format ||
            o.format == 'unknown' ||
            a.format == 'unknown';
        final ov = (o.via ?? '').trim().toLowerCase();
        final av = (a.via ?? '').trim().toLowerCase();
        return formatOk && (ov.isEmpty || av.isEmpty || ov == av);
      }).firstOrNull;
      if (mine == null) {
        rest.add(a);
      } else {
        (absorbed[mine.id] ??= []).add(a);
      }
    }
    return List<MediaOwned>.unmodifiable([
      for (final o in owned)
        absorbed[o.id] == null
            ? o
            : MediaOwned(
                o.id,
                o.platform,
                o.format,
                o.via,
                platformIgdb: o.platformIgdb,
                person: o.person,
                alsoFrom: List.unmodifiable(absorbed[o.id]!),
              ),
      ...rest,
    ]);
  }();

  /// Owned by the household: any copy, a person's or a source's (the Not
  /// owned filter).
  bool get owns => owned.isNotEmpty || autoOwned.isNotEmpty;

  /// Owned as far as [person]'s "Owned, unplanned" view is concerned: a
  /// copy (a person's or a source's) that is [person]'s or the household's,
  /// not one that belongs to someone else.
  bool ownsFor(String person) =>
      owned.any((o) => o.ownedBy(person)) ||
      autoOwned.any((o) => o.ownedBy(person));

  /// Playthroughs involving [person], oldest first.
  List<MediaPlaythrough> playthroughsOf(String person) => [
    for (final p in playthroughs)
      if (p.involves(person)) p,
  ];

  /// The most recently started active playthrough of [person] (any
  /// company); see [activesOf] for all of them.
  MediaPlaythrough? activeOf(String person) => activesOf(person).firstOrNull;

  /// [person]'s active runs, one per company key (a solo run and a together
  /// run of the same game can both be going), most recently started first.
  /// When two active playthroughs share a company key (two devices started
  /// the same game, or an import) the most recently started one stands for
  /// it.
  List<MediaPlaythrough> activesOf(String person) {
    final best = <String, MediaPlaythrough>{};
    for (final p in playthroughs) {
      if (!p.active) continue;
      final key = p.companyKey(person);
      if (key == null) continue;
      final b = best[key];
      if (b == null || _byStart(p, b) > 0) best[key] = p;
    }
    return best.values.toList()..sort((a, b) => _byStart(b, a));
  }

  /// [person]'s active run with company [key] ([mediaCompanyKey]), if any.
  MediaPlaythrough? activeWith(String person, String key) =>
      activesOf(person).where((p) => p.companyKey(person) == key).firstOrNull;

  /// Whether [person] watched this on a day after [day], the end of a viewing:
  /// not within it when it is only a year or a month, nor when it is unknown.
  bool watchedOnAfter(String person, String? day) {
    final seen = lastWatch(person);
    return day != null &&
        seen != null &&
        !seen.startsWith(day) &&
        seen.compareTo(day) > 0;
  }

  /// This show or season, watched partway by [person] without a run (rc.8,
  /// request 2026-12-14: "it would be cool if I could start something that's
  /// already had a few episodes synced in"): some but not all episodes
  /// watched (synced or entered), no run of theirs going, and no finished or
  /// dropped playthrough of theirs (Finish and Drop end it; a rewatch is a
  /// run of its own), unless their last such one was dropped and they watched
  /// on after it ([watchedOnAfter]). It is never stored. Whether they are watching it now or
  /// stopped is [MediaState.watchingNow].
  MediaPlaythrough? watchingOf(String person) {
    if (type != 'Show' && type != 'Season') return null;
    final total = watchTotal, seen = watched[person] ?? 0;
    if (total == null || seen <= 0 || seen >= total) return null;
    if (activesOf(person).isNotEmpty) return null;
    final last = playthroughsOf(
      person,
    ).where((p) => p.state != 'planned').lastOrNull;
    if (last != null &&
        (last.state != 'dropped' || !watchedOnAfter(person, last.finished))) {
      return null;
    }
    return MediaPlaythrough._(
      mediaDerivedId('media-playthrough', '$id\nwatching\n$person'),
      'inProgress',
      [person],
      const [],
      null,
      null,
      null,
      null,
      'unknown',
      null,
      null,
      null,
      null,
      const {},
      -1,
      derived: true,
    );
  }

  /// [written], with a viewing of a show or season that is In progress
  /// finished on the day of its last episode once everyone in it has watched
  /// every episode in it (request 2026-12-23, design/media.md §3 "Watched
  /// out"): the app's own marks write that finish, but a source only records
  /// episodes. Worked out, never stored, so more episodes bring it back to
  /// In progress, and so does taking back a watch. Ongoing is a person's
  /// choice and stays.
  List<MediaPlaythrough> _watchedOut() =>
      _afterDrops(_begunPlans(_finished(written)));

  /// The ID of the finish of [people] after they dropped viewing [play].
  static String _afterDropId(
    String entry,
    String play,
    Iterable<String> people,
  ) => mediaDerivedId(
    'media-playthrough',
    '$entry\nwatched out after a drop\n$play\n${([...people]..sort()).join(' ')}',
  );

  /// Whose finishes [_afterDrops] can say after a drop by [people]: everyone's
  /// together, or each one's.
  static Iterable<List<String>> _afterDropGroups(Set<String> people) => [
    if (people.length > 1) [...people]..sort(),
    for (final x in people) [x],
  ];

  /// [plays] with a finish of each person who dropped it last and has watched
  /// on to its last episode since (design/media.md §3 "Watched out"): marking
  /// that episode in the app records one, a source only records the episode.
  /// The drop stays what it was. Worked out, never stored, until somebody
  /// changes it or new episodes come ([settleWatchedOut]).
  List<MediaPlaythrough> _afterDrops(List<MediaPlaythrough> plays) {
    if ((type != 'Show' && type != 'Season') ||
        !plays.any((p) => p.state == 'dropped' && p.finished != null)) {
      return plays;
    }
    plays = _finishedSince(plays);
    final out = <MediaPlaythrough>[];
    for (final p in plays) {
      final dropped = p.finished;
      if (p.state != 'dropped' || dropped == null) continue;
      final ends = <String, (MediaPlaythrough, String)>{};
      for (final x in p.everyone) {
        final last = plays
            .where((q) => q.state != 'planned' && q.involves(x))
            .lastOrNull;
        if (last?.id != p.id || !watchedAllBy(x)) continue;
        // Theirs already, stored or deleted, whatever its dates say now.
        final all = _afterDropId(id, p.id, p.everyone),
            own = _afterDropId(id, p.id, [x]);
        if ([all, own].any(
          (i) =>
              plays.any((q) => q.id == i) ||
              _afterDropSaid.containsKey(i) && _afterDropSaid[i] == null,
        )) {
          continue;
        }
        // From where they were in it; a rewatch counts from its start.
        final again = _viewing(p, plays, watches).rewatch.contains(x);
        final going = _afterDrop(p, [x], started: again ? p.started : null);
        final day = _seenThrough(going, plays, watches)?.day;
        if (day == null ||
            day.startsWith(dropped) ||
            day.compareTo(dropped) <= 0) {
          continue;
        }
        ends[x] = (going, day);
      }
      if (ends.isEmpty) continue;
      final days = [for (final (_, day) in ends.values) day]..sort();
      // Together, a day apart at most: a source can have one past midnight.
      final together =
          ends.length > 1 &&
          ends.length == p.everyone.length &&
          // Notes on one's own stay with it.
          !ends.keys.any(
            (x) => _afterDropSaid[_afterDropId(id, p.id, [x])] != null,
          ) &&
          {for (final (going, _) in ends.values) going.started}.length == 1 &&
          mediaDaysSince(days.first, days.last).abs() <= 1;
      for (final (going, day) in [
        if (together)
          (
            _afterDrop(p, ends.keys, started: ends.values.first.$1.started),
            days.last,
          )
        else
          ...ends.values,
      ]) {
        _begun[going.id] = going;
        out.add(going._finishedOn(day));
      }
    }
    return out.isEmpty
        ? plays
        : List.unmodifiable(
            _finishedSince([...plays, ...out]..sort(_byPlaythroughDate)),
          );
  }

  /// [plays] with each finish that came after a drop behind it, though it began
  /// before (a day somebody gave it): the last one says how it ended.
  List<MediaPlaythrough> _finishedSince(List<MediaPlaythrough> plays) {
    var out = plays;
    for (final p in plays) {
      final dropped = p.finished;
      if (p.state != 'dropped' || dropped == null) continue;
      final ids = {
        for (final people in _afterDropGroups(p.everyone))
          _afterDropId(id, p.id, people),
      };
      final since = [
        for (final q in out.take(out.indexOf(p)))
          if (q.state == 'finished' &&
              q.everyone.any(p.involves) &&
              (ids.contains(q.id) ||
                  (dropped.length == 10 &&
                      q.finished?.length == 10 &&
                      q.finished!.compareTo(dropped) > 0)))
            q,
      ];
      if (since.isEmpty) continue;
      out = [
        for (final q in out)
          if (!since.contains(q)) q,
      ];
      out.insertAll(out.indexOf(p) + 1, since);
    }
    return out;
  }

  /// The viewing [people] went on with after they dropped [p].
  MediaPlaythrough _afterDrop(
    MediaPlaythrough p,
    Iterable<String> people, {
    required String? started,
  }) {
    final id = _afterDropId(this.id, p.id, people);
    return MediaPlaythrough._(
      id,
      'inProgress',
      [...people]..sort(),
      const [],
      null,
      null,
      started,
      null,
      // Nobody started it ([MediaPlaythrough.recorded]).
      'Watched',
      null,
      null,
      p.platform,
      null,
      const {},
      // After the drop, which can be of the same start.
      _afterEverything,
      platformIgdb: p.platformIgdb,
      notes: _afterDropSaid[id] ?? '',
      unwritten: true,
    );
  }

  static const _afterEverything = 0x1fffffffffffff;

  /// [plays] with the planned viewings going whose people have watched of it
  /// together since the day they planned it ([MediaPlaythrough.plannedOn]):
  /// a source only records episodes (design/media.md §3 "The day of
  /// planning"). Worked out, never stored, until somebody changes the viewing
  /// or marks an episode in it ([playthroughChange]).
  List<MediaPlaythrough> _begunPlans(List<MediaPlaythrough> plays) {
    var out = plays;
    for (final p in written) {
      if (p.plannedOn == null) continue;
      final mine = p.everyone;
      // One of them has a viewing going: a mark doesn't begin this one either.
      if (out.any(
        (q) =>
            q.active &&
            (!q.recorded || type == 'Show') &&
            q.everyone.any(mine.contains),
      )) {
        continue;
      }
      if (mine.length < 2 && !_watchedBefore(p, mine.first, out)) continue;
      final day = plannedBeginning(p, plays: out, evenings: true);
      if (day == null) continue;
      final going = _begun[p.id] = p._startedOn(day);
      out = _finished([for (final x in out) x.id == p.id ? going : x]);
    }
    return identical(out, plays) ? plays : List.unmodifiable(out);
  }

  /// The plans that [_begunPlans] says are going, by ID.
  final Map<String, MediaPlaythrough> _begun = {};

  /// Viewing [id] as stored; a plan they have watched of since as going, not
  /// yet finished by its last episode.
  MediaPlaythrough storedViewing(String id) {
    playthroughs; // [_begun] is filled with it.
    return _begun[id] ?? written.firstWhere((x) => x.id == id);
  }

  /// The first day that counts for planned viewing [p] of this show or season
  /// by what was watched since [MediaPlaythrough.plannedOn] ([seen]; default:
  /// every watch), after whatever its people finished or dropped since: of two,
  /// of an episode both have seen. Null: nothing, or nobody knows when it was
  /// planned.
  ///
  /// [evenings]: only what they watched as planned, so that it is their viewing
  /// without anybody saying so: together, within a day of each other (a source
  /// can have one past midnight), or, planned alone, without anyone else.
  String? plannedBeginning(
    MediaPlaythrough p, {
    List<MediaPlaythrough>? plays,
    List<MediaWatch>? seen,
    bool evenings = false,
  }) {
    final planned = p.plannedOn;
    if (planned == null || p.everyone.isEmpty) return null;
    final all = plays ?? playthroughs, watched = seen ?? watches;
    final mine = p.everyone.toList();
    // What one of them finished or dropped is over, as is what a source had
    // recorded whole before the day they planned it (on that day: Plan then
    // stores the next, [plannedDay]).
    final ended = [
      for (final q in all)
        if (q.id != p.id &&
            (q.state == 'finished' || q.state == 'dropped') &&
            q.everyone.any(mine.contains))
          ?q.finished,
      for (final x in mine)
        if (_recordedWhole(x, all, watched) case final day?
            when day.compareTo(planned) < 0)
          day,
    ];
    final days = <String, Map<String, List<String>>>{};
    for (final (:person, :day, :episode) in watched) {
      if (episode == null || day == null || day.compareTo(planned) < 0) {
        continue;
      }
      if (ended.any((end) => compareMediaDates(day, end) <= 0)) continue;
      ((days[episode] ??= {})[person] ??= []).add(day);
    }
    bool near(String a, String b) => mediaDaysSince(a, b).abs() <= 1;
    String? first;
    for (final by in days.values) {
      if (!mine.every(by.containsKey)) continue;
      final others = [
        for (final MapEntry(key: x, value: on) in by.entries)
          if (!mine.contains(x)) ...on,
      ];
      for (final day in [for (final x in mine) ...by[x]!]) {
        if (first != null && day.compareTo(first) >= 0) continue;
        if (evenings &&
            (mine.length > 1
                ? !mine.every((x) => by[x]!.any((d) => near(d, day)))
                : others.any((d) => near(d, day)))) {
          continue;
        }
        first = day;
      }
    }
    return first;
  }

  /// The day [person] had watched all of this by [seen], whatever viewing it
  /// was in. Null: they haven't, or nobody knows the day.
  String? _recordedWhole(
    String person,
    List<MediaPlaythrough> plays,
    List<MediaWatch> seen,
  ) => _seenThrough(
    MediaPlaythrough._(
      '',
      'inProgress',
      [person],
      const [],
      null,
      null,
      null,
      null,
      'Watched',
      null,
      null,
      null,
      null,
      const {},
      -1,
    ),
    plays,
    seen,
  )?.day;

  List<MediaPlaythrough> _finished(List<MediaPlaythrough> written) {
    final total = type == 'Show' || type == 'Season' ? watchTotal : null;
    if (total == null || !written.any((p) => p.state == 'inProgress')) {
      return written;
    }
    var out = written;
    for (final p in written) {
      if (p.state != 'inProgress') continue;
      final end = _seenThrough(p, [
        // One that this rule finished after [p] started is the same viewing,
        // started on two devices.
        for (final x in out)
          if (!x.watchedOut ||
              (p.started != null &&
                  x.finished != null &&
                  compareMediaDates(x.finished!, p.started!) <= 0))
            x,
      ], watches);
      if (end == null) continue;
      out = [
        for (final x in out)
          if (x.id == p.id) p._finishedOn(end.day) else x,
      ]..sort(_byPlaythroughDate);
    }
    return identical(out, written) ? out : List.unmodifiable(out);
  }

  /// What viewing [p] of this show or season counts, by [seen] (default: every
  /// watch).
  MediaViewing viewing(MediaPlaythrough p, {List<MediaWatch>? seen}) =>
      _viewing(p, playthroughs, seen ?? watches);

  /// [viewing]. [plays] are the viewings that tell whether someone had seen it
  /// whole before, [before] the watches that do, else [seen]. With [until] only
  /// what was watched by that day.
  MediaViewing _viewing(
    MediaPlaythrough p,
    List<MediaPlaythrough> plays,
    List<MediaWatch> seen, {
    List<MediaWatch>? before,
    String? until,
  }) {
    final start = p.recorded ? null : p.started;
    final people = <String, _InViewing>{};
    // By person, once: a viewing's people are few, a show's watches many.
    final mine = {for (final x in p.everyone) x: <MediaWatch>[]};
    for (final w in seen) {
      if (w.episode != null &&
          (until == null || (w.day ?? '').compareTo(until) <= 0)) {
        mine[w.person]?.add(w);
      }
    }
    for (final MapEntry(key: x, value: watches) in mine.entries) {
      final old = <String>{}, since = <String, String>{};
      for (final w in watches) {
        if (start == null || w.day == null || w.day!.compareTo(start) < 0) {
          old.add(w.episode!);
        }
      }
      // Started again on the day they finished it: what they saw for the first
      // time that day is that finish's.
      final ended =
          start != null &&
          plays.any(
            (q) =>
                q.id != p.id &&
                q.state == 'finished' &&
                q.finished == start &&
                q.involves(x),
          );
      for (final w in watches) {
        if (start == null || w.day == null || w.day!.compareTo(start) < 0) {
          continue;
        }
        if (ended && w.day == start && !old.contains(w.episode)) continue;
        // Newest first: the earliest stays.
        since[w.episode!] = w.day!;
      }
      if (ended) {
        for (final w in watches) {
          if (w.day == start && !since.containsKey(w.episode)) {
            old.add(w.episode!);
          }
        }
      }
      people[x] = _InViewing(
        old,
        since,
        whole:
            !p.recorded &&
            _watchedBefore(p, x, plays, before ?? seen) &&
            !_wentOn(old, since),
        started: start != null,
        // Said not to be watched in it ([missedDay]); or
        // taken back, or about to be, with no earlier watch to go back to.
        missed: {
          if (start != null) ...{
            for (final w in (_linked ?? _ownWatches).entries)
              if (!w.value)
                if (w.key.split('/') case [final who, final day, final episode]
                    when who == x &&
                        day != mediaUndated &&
                        (day.compareTo(start) < 0 &&
                                day == missedDay(x, episode, start) ||
                            day.compareTo(start) >= 0 &&
                                !old.contains(episode)))
                  episode,
            if (!identical(seen, this.watches))
              for (final w in this.watches)
                if (w.person == x &&
                    w.episode != null &&
                    w.day != null &&
                    w.day!.compareTo(start) >= 0 &&
                    !old.contains(w.episode) &&
                    !seen.contains(w))
                  w.episode!,
          },
        }..removeAll(since.keys),
      );
    }
    return MediaViewing._(p, people);
  }

  /// The day a "not watched in it" of [person]'s [episode] is kept on for a
  /// viewing since [start]: the last one before it on which they haven't
  /// watched the episode, so it takes back no watch. Null: no such day.
  String? missedDay(String person, String episode, String? start) {
    if (start == null || !isMediaCivilDate(start)) return null;
    final d = DateTime.parse(start);
    for (var n = 1; ; n++) {
      final day = DateTime.utc(
        d.year,
        d.month,
        d.day - n,
      ).toIso8601String().substring(0, 10);
      if (!watches.any(
        (w) => w.person == person && w.episode == episode && w.day == day,
      )) {
        return day;
      }
    }
  }

  /// Whether someone who had finished this, and seen [old] of it, has gone on
  /// with a new season: one watched [since] is later than all of that, and they
  /// hadn't begun again at the first episode on a day before.
  bool _wentOn(Set<String> old, Map<String, String> since) {
    final seen = old.where((x) => !x.startsWith('s0e'));
    if (seen.isEmpty) return false;
    final again = since['s${place?.season ?? 1}e1'];
    return since.entries.any(
      (n) =>
          !n.key.startsWith('s0e') &&
          (again == null || again.compareTo(n.value) >= 0) &&
          seen.every((y) => MediaPass._before(y, MediaPass._at(n.key))),
    );
  }

  /// The day (null: unknown) everyone in viewing [p] had watched every episode
  /// in it by [seen], as it counts them ([_viewing]); null while someone
  /// hasn't, or nobody can say.
  ({String? day})? _seenThrough(
    MediaPlaythrough p,
    List<MediaPlaythrough> plays,
    List<MediaWatch> seen, {
    List<MediaWatch>? before,
  }) {
    final total = watchTotal;
    if (total == null || p.everyone.isEmpty) return null;
    final v = _viewing(p, plays, seen, before: before);
    // A rewatch since an unknown day: no telling which watches are its.
    if (v.rewatch.isNotEmpty && p.started == null) return null;
    if (!v._whole(total)) return null;
    // The first day it was. Watching more never undoes it.
    final days = {for (final x in v._people.values) ...x.since.values}.toList()
      ..sort();
    if (days.isNotEmpty) {
      var low = 0, high = days.length - 1;
      while (low < high) {
        final mid = (low + high) ~/ 2;
        _viewing(p, plays, seen, before: before, until: days[mid])._whole(total)
            ? high = mid
            : low = mid + 1;
      }
      return (day: days[low]);
    }
    String? last;
    for (final person in p.everyone) {
      final first = <String, String?>{};
      for (final w in seen) {
        final x = w.episode;
        if (w.person != person || x == null || x.startsWith('s0e')) continue;
        // Newest first, a day nobody knows last: once seen at an unknown day,
        // watching it again doesn't move the end.
        first[x] = w.day;
      }
      for (final day in first.values) {
        if (day != null && (last == null || day.compareTo(last) > 0)) {
          last = day;
        }
      }
    }
    return (day: last);
  }

  /// The regular episodes that count for [person] in going viewing [run] once
  /// [marks] are watched too: theirs, and what they have together.
  Set<String> seenWith(
    MediaPlaythrough run,
    String person,
    Iterable<MediaWatch> marks,
  ) {
    final v = _viewing(
      storedViewing(run.id),
      playthroughs,
      [...watches, ...marks]..sort(_newestFirst),
      before: watches,
    );
    return {
      for (final x in v.of(person).followedBy(v.seenBy(person)))
        if (!x.startsWith('s0e')) x,
    };
  }

  /// The day (null: unknown) viewing [p] of this was complete by [seen]
  /// (default: every watch); null while it isn't.
  ({String? day})? completedOn(MediaPlaythrough p, {List<MediaWatch>? seen}) =>
      _seenThrough(
        // As stored: one its last episode finished is still nobody's start.
        storedViewing(p.id),
        playthroughs,
        seen == null ? watches : ([...seen]..sort(_newestFirst)),
      );

  /// [viewing] of [p] as stored: one its last episode finished is still
  /// nobody's start.
  MediaViewing writtenViewing(MediaPlaythrough p) =>
      viewing(storedViewing(p.id));

  /// The day (null: unknown) a viewing by [who] and [watchers], In progress
  /// since [started], is finished by its last episode ([_watchedOut]) once
  /// [marks] are watched too, so that nothing has to store the finish. Null:
  /// it isn't. [id]: the viewing, when it is one of these; [recorded]: nobody
  /// started it.
  ({String? day})? endsByItself({
    required Iterable<String> who,
    Iterable<String> watchers = const [],
    String? started,
    String? id,
    bool recorded = false,
    Iterable<MediaWatch> marks = const [],
  }) => type != 'Show' && type != 'Season'
      ? null
      : _seenThrough(
          MediaPlaythrough._(
            id ?? '',
            'inProgress',
            [...who],
            [...watchers],
            null,
            null,
            started,
            null,
            recorded ? 'Watched' : 'unknown',
            null,
            null,
            null,
            null,
            const {},
            -1,
          ),
          playthroughs,
          [...watches, ...marks]..sort(_newestFirst),
          before: watches,
        );

  /// Whether [person] had watched this show or season through before viewing
  /// [run] (one of [plays]): a finished viewing, or every episode on a day
  /// before it started (or a day nobody knows). A viewing going since an
  /// unknown day that has reached the end is still that viewing.
  bool _watchedBefore(
    MediaPlaythrough run,
    String person,
    List<MediaPlaythrough> plays, [
    List<MediaWatch>? seen,
  ]) {
    if (plays.any(
      (p) => p.id != run.id && p.state == 'finished' && p.involves(person),
    )) {
      return true;
    }
    if (run.state == 'planned') return watchedAllBy(person);
    final start = run.started, total = watchTotal;
    return start != null &&
        total != null &&
        {
              for (final w in seen ?? watches)
                if (w.person == person &&
                    w.episode != null &&
                    !w.episode!.startsWith('s0e') &&
                    (w.day == null || w.day!.compareTo(start) < 0))
                  w.episode,
            }.length >=
            total;
  }

  MediaPlaythrough? plannedOf(String person) => playthroughs
      .where((p) => p.state == 'planned' && p.involves(person))
      .lastOrNull;

  /// Finished by [person] at least once (watching counts: they saw it).
  bool finishedBy(String person) =>
      playthroughs.any((p) => p.state == 'finished' && p.involves(person)) ||
      watchedAllBy(person);

  /// Done by [person] for their Solo queue: their last playthrough (not
  /// counting a plan) is finished, or they have none and have watched
  /// every episode (rc.8: a synced watch of a film, show or
  /// episode takes it out of the backlog; a drop still brings the row
  /// back).
  bool doneLast(String person) {
    final last = lastPlay(person);
    return last == null ? watchedAllBy(person) : last.state == 'finished';
  }

  /// The last playthrough of [person], not counting a plan: the one begun last
  /// (its end, when nobody knows the start). A finish with only a year, a month
  /// or no date at all says nothing about whether it was before a drop that falls
  /// into it: then the one said later was later. When it was begun does say.
  MediaPlaythrough? lastPlay(String person) {
    final all = playthroughsOf(person).where((p) => p.state != 'planned');
    final last = all.lastOrNull;
    if (last == null || last.state != 'dropped') return last;
    bool holds(String? day) =>
        day == null ||
        day.length < 10 && (last.finished?.startsWith(day) ?? false);
    int said(MediaPlaythrough p) => _saidOrder[p.id] ?? p.order;
    return all.lastWhere(
      (p) =>
          p.state == 'finished' &&
          holds(p.started) &&
          holds(p.finished) &&
          said(p) > said(last),
      orElse: () => last,
    );
  }

  /// The episodes a watched count covers: a show's or season's episode
  /// total, 1 for a film or an episode (a source reports those as watched
  /// 0/1; rc.8: a Jellyfin-watched film never counted, design/media.md §3
  /// "Done"), else null (nothing to count against).
  int? get watchTotal => switch (type) {
    'Movie' || 'Episode' => 1,
    _ => (episodes ?? 0) > 0 ? episodes : null,
  };

  /// [person] has watched every episode (a film or an episode: it).
  bool watchedAllBy(String person) {
    final total = watchTotal;
    return total != null && (watched[person] ?? 0) >= total;
  }

  /// Latest activity of [person] on this entry: [activityOf] their newest
  /// running run. Notes never count: adding or importing a note doesn't move
  /// a game.
  String? activity(String person) => activityOf(activeOf(person), person);

  /// Latest activity of [person]'s run [p]: their Last played for that run
  /// ([lastPlayedOf] with `run`): the sources' dates (per game, not per
  /// run), their own date, their runs' ends and [p]'s start (play no source
  /// has reported yet).
  String? activityOf(MediaPlaythrough? p, String person) =>
      lastPlayedOf(person, run: p)?.date;

  Map<String, Object?> toJson() => {
    'id': id,
    'type': type,
    'title': title,
    'partOf': partOf,
    'added': added,
    'addonOf': addonOf,
    'deleted': deleted,
    'display': {
      for (final f in {...mediaAutoFields, ...mediaManualFields})
        if (!mediaUnionFields.contains(f) && _present(field(f)))
          f: _sortedKeys(field(f)),
    },
    'manual': {
      for (final f in mediaManualFields)
        if (manual.containsKey(f)) f: _sortedKeys(manual[f]),
    },
    'auto': {
      for (final f in mediaAutoFields)
        if (autoBySource[f]?.isNotEmpty == true)
          f: {
            for (final s in (autoBySource[f]!.keys.toList()..sort()))
              s: _sortedKeys(autoBySource[f]![s]!.value),
          },
    },
    'addons': Map.fromEntries(
      addonDecisions.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    ),
    'playthroughs': [for (final p in playthroughs) p.toJson()],
    'notes': notesText,
    'owned': [for (final o in owned) o.toJson()],
  };
}

bool _present(Object? v) =>
    v != null && !(v is Map && v.isEmpty) && !(v is List && v.isEmpty);

int _byStart(MediaPlaythrough a, MediaPlaythrough b) {
  final sa = a.started, sb = b.started;
  if ((sa == null) != (sb == null)) return sa == null ? -1 : 1;
  if (sa != null) {
    final c = compareMediaDates(sa, sb!);
    if (c != 0) return c;
  }
  return a.order.compareTo(b.order);
}

class MediaMember {
  const MediaMember(
    this.entry, {
    this.excluded = false,
    this.manualPosition,
    this.after,
    this.automatic = false,
    this.manual = false,
    this.addon = false,
  });
  final MediaEntry entry;
  final bool excluded;
  final int? manualPosition;
  final String? after;

  /// Filled from the catalogue.
  final bool automatic;

  /// Added by a person (never hidden by filter).
  final bool manual;

  /// An included add-on shown indented under its game.
  final bool addon;
}

class MediaList {
  MediaList._(
    this.id,
    this.name,
    this.kind,
    this.notes,
    this.owners,
    this.catalog,
    this.members,
    this.excluded,
    this.hidden, {
    this.automatic = const {},
    this.refused = const {},
    List<MediaMember> placed = const [],
  }) : _placed = placed;
  final String id, name, kind;

  /// The shown members before manual placement (`after`) moves them.
  final List<MediaMember> _placed;

  /// The shown entries' order (add-ons left out) if the entries in [after]
  /// were placed after those rows (`start`: at the top), as the projection
  /// would order them.
  List<String> orderWith(Map<String, String> after) => [
    for (final m in _anchored(_placed, after: after)) m.entry.id,
  ];

  /// Entries the catalogue flagged as members, shown or not: also those a
  /// person removed or that are never shown. The catalogue's own view of
  /// the list, so a refresh doesn't flag them again (review 12-14).
  final Set<String> automatic;

  /// Entries a person removed from the list or doesn't count in it, whether
  /// or not the catalogue still flags them: its editions stay out too.
  final Set<String> refused;

  /// The notes field (design/media.md §2 "Notes").
  final String notes;

  /// People who share the list (progress per person on each row).
  final List<String> owners;

  /// The catalogue series, franchise or company it follows, if any.
  final Map<String, Object?>? catalog;

  /// Shown members in list order, included add-ons right after their game.
  final List<MediaMember> members;

  /// Excluded members, shown as a group at the end.
  final List<MediaMember> excluded;

  /// [entry] is in this list: shown, excluded or hidden.
  bool holds(String entry) =>
      [members, excluded, hidden].any((g) => g.any((m) => m.entry.id == entry));

  /// Catalogue-filled members hidden by the age/ratings filter.
  final List<MediaMember> hidden;

  bool get shared => owners.length >= 2;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind,
    'notes': notes,
    'owners': owners,
    'catalog': catalog,
    'members': [
      for (final m in members)
        {
          'entry': m.entry.id,
          if (m.addon) 'addon': true,
          if (m.manualPosition != null) 'manualPosition': m.manualPosition,
          if (m.after != null) 'after': m.after,
        },
    ],
    'excluded': [for (final m in excluded) m.entry.id],
    'hidden': [for (final m in hidden) m.entry.id],
  };
}

/// The day a replay chosen on [today] counts from: today, or the day after the
/// last day in [done] (when each of the people it waits for was last done with
/// it, [MediaState.lastDone]) if that isn't over yet. Finishes are stored as
/// days, so counting from that day would count that finish; a source in another
/// time zone may have it on tomorrow.
String mediaReplayDay(String today, Iterable<String?> done) {
  var last = '';
  for (final day in done) {
    if (day != null && day.length == 10 && day.compareTo(last) > 0) last = day;
  }
  if (last.compareTo(today) < 0) return today;
  final d = DateTime.parse(last);
  return DateTime.utc(
    d.year,
    d.month,
    d.day + 1,
  ).toIso8601String().substring(0, 10);
}

/// A list's row in one queue (design/media.md §3 "Runs"): a person's Solo
/// queue, or the Together queue shared by [people].
class MediaRun {
  MediaRun._(
    this.id,
    this.list,
    this.people,
    this.queue,
    this.goal,
    this.scope,
    this.members,
    this.chosen,
    this.last, {
    this.since,
    this.memberSince = const {},
  });
  final String id, queue, scope;
  final String? goal;
  final MediaList list;

  /// The day this pass through the list started (rc.12, request
  /// 2026-12-21: "count only plays after <time>", a per-run thing): the run
  /// counts only plays on or after it. Null: every play counts.
  final String? since;

  /// Members with a date of their own in this run: a day (replay this one
  /// here, counting from it) or [mediaSinceEver] (earlier plays count
  /// whatever [since] says). A member not named follows [since].
  final Map<String, String> memberSince;

  /// The day [entry] counts from in this run ([memberSince], else
  /// [since]); null: every play of it counts.
  String? sinceOf(String entry) => switch (memberSince[entry]) {
    mediaSinceEver => null,
    final String d => since != null && since!.compareTo(d) > 0 ? since : d,
    null => since,
  };

  /// Whose run it is: the Solo run's person, or the Together queue's people
  /// (sorted).
  final List<String> people;

  /// The run's members in list order.
  final List<MediaMember> members;

  /// Per-member include (true) / exclude (false) of this run.
  final Map<String, bool> chosen;

  /// Members saved for last (rc.11): they stay in the run and its count,
  /// and Next passes over them while another member can be Next.
  final Set<String> last;

  Map<String, Object?> toJson() => {
    'id': id,
    'list': list.id,
    'people': people,
    'queue': queue,
    'goal': goal,
    'scope': scope,
    'members': [for (final m in members) m.entry.id],
    if (last.isNotEmpty)
      'last': [
        for (final m in members)
          if (last.contains(m.entry.id)) m.entry.id,
      ],
    'since': ?since,
    if (memberSince.isNotEmpty)
      'memberSince': {
        for (final m in members) m.entry.id: ?memberSince[m.entry.id],
      },
  };
}

/// Parts of one show that a row of [queue] counts from a day of their own
/// ([MediaState.passOf]).
class _CountedAgain {
  _CountedAgain(this.queue, this.run, this.since, this.parts);
  final MediaQueue queue;

  /// The list's run the row is; null: the show's or season's own row.
  final MediaRun? run;

  /// The day the row counts from as a whole.
  final String? since;

  /// The show, its seasons and episodes in it, by entry ID, each with the day
  /// it counts from (null: whenever it was watched).
  final Map<String, String?> parts;
}

/// An episode's place in its show.
typedef MediaEpisodeAt = ({int season, int episode});

extension MediaEpisodeAtId on MediaEpisodeAt {
  /// As watches name it: `s1e3`.
  String get id => 's${season}e$episode';

  bool isAfter(MediaEpisodeAt other) =>
      season > other.season ||
      season == other.season && episode > other.episode;
}

/// A show or season being watched again as a list's run or a backlog row
/// counts it (design/media.md §3 "Watching again in a list").
class MediaPass {
  MediaPass._(
    this.people,
    this.since,
    this.from,
    this.episodes,
    this._day, {
    required this.counted,
    required this.total,
    required this.whole,
    required this.dropped,
  });

  /// Whose row it is (sorted): each of them watches it again.
  final List<String> people;

  /// The first day it counts from.
  final String since;

  /// Where it starts: the first episode that counts from a day.
  final ({int season, int episode}) from;

  /// It is all of the show or season, not from somewhere on or a part.
  final bool whole;

  /// They dropped it and watched nothing of it since: not what they are
  /// watching, but the row waits for the rest as it counts it.
  final bool dropped;

  /// The episodes watched as the row counts them, specials too; those before
  /// [from] whenever they were watched.
  final Set<String> episodes;

  /// Those of [episodes] that are part of it, and how many it has.
  final Set<String> counted;
  final int total;
  int get watched => counted.length;

  /// Those of [episodes] that each of [people] has watched so, as far as
  /// anything of [e] is recorded for them since it began.
  Set<String> seenBy(MediaEntry e) {
    final others = [
      for (final p in people)
        if (e.watches.any(
          (w) =>
              w.person == p &&
              w.episode != null &&
              w.day != null &&
              w.day!.compareTo(since) >= 0,
        ))
          p,
    ];
    return {
      for (final x in episodes)
        if (others.every((p) => !lacks(e, p, x))) x,
    };
  }

  final String? Function(String episode) _day;

  /// The day [episode] counts from; null: whenever it was watched.
  String? dayOf(String episode) => _day(episode);

  /// Whether [person] hasn't watched [episode] of [e] as the row counts it.
  /// Theirs too who isn't on it, sees the show for the first time, or has a
  /// row of their own: what is said here for them is about this one. With
  /// [on], only what watching it that day brings on.
  bool lacks(MediaEntry e, String person, String episode, {String? on}) {
    if (!reaches(episode)) return false;
    final since = _day(episode);
    return !e.hasWatched(person, episode, since: since) &&
        (on == null || since == null || on.compareTo(since) >= 0);
  }

  /// Whether [episode] comes from where it starts on.
  bool reaches(String episode) =>
      !episode.startsWith('s0e') && !_before(episode, from);

  static MediaEpisodeAt _at(String episode) {
    final e = episode.indexOf('e');
    return (
      season: int.parse(episode.substring(1, e)),
      episode: int.parse(episode.substring(e + 1)),
    );
  }

  static bool _before(String episode, MediaEpisodeAt from) {
    final at = _at(episode);
    return at.season != from.season
        ? at.season < from.season
        : at.episode < from.episode;
  }
}

/// What one person of a viewing has watched ([MediaViewing]).
class _InViewing {
  _InViewing(
    this.old,
    this.since, {
    required this.whole,
    required this.started,
    required this.missed,
  });

  /// The episodes they had seen before it, and the first day of those since.
  final Set<String> old;
  final Map<String, String> since;

  /// They had seen all of it before: a rewatch.
  final bool whole;

  /// The viewing has a start day.
  final bool started;

  /// Those they said they hadn't watched in it.
  final Set<String> missed;

  late final bool begun = since.keys.any((x) => !x.startsWith('s0e'));

  /// They are watching it again: it began with something they had seen, or on
  /// the same day. What they watch again after something new changes nothing.
  late final bool again =
      whole ||
      () {
        String? repeat, fresh;
        for (final MapEntry(key: x, value: day) in since.entries) {
          if (x.startsWith('s0e')) continue;
          if (old.contains(x)) {
            if (repeat == null || day.compareTo(repeat) < 0) repeat = day;
          } else if (fresh == null || day.compareTo(fresh) < 0) {
            fresh = day;
          }
        }
        return repeat != null &&
            (fresh == null || repeat.compareTo(fresh) <= 0);
      }();

  /// Those of [old] that can count: none in a rewatch.
  late final Set<String> earlier = whole ? const {} : old.difference(missed);

  /// Those of [earlier] that do: all of it, unless they are watching it again;
  /// then what comes before the furthest they got since it began.
  late final Set<String> behind = () {
    if (!again) return earlier;
    final to = MediaViewing._last(since.keys);
    return {
      for (final x in earlier)
        if (to != null && !x.startsWith('s0e') && MediaPass._before(x, to)) x,
    };
  }();

  /// The episodes that count for them.
  late final Set<String> own = {...since.keys, ...behind};
}

/// What a viewing of a show or season counts (design/media.md §3 "What a
/// viewing counts"): the episodes watched in it, for each person and for all of
/// them.
class MediaViewing {
  MediaViewing._(this.run, this._people, {this.season});

  /// Season [season] of viewing [show] of its show: whose it is and where they
  /// are is the show's, only the episodes are the season's.
  MediaViewing._part(MediaViewing show, int season)
    : this._(show.run, show._people, season: season);

  final MediaPlaythrough run;
  final Map<String, _InViewing> _people;

  /// The one season of the show [run] is of that this tells of; null: all that
  /// [run] is of.
  final int? season;

  Set<String> _inSeason(Set<String> episodes) => season == null
      ? episodes
      : {
          for (final x in episodes)
            if (x.startsWith('s${season}e')) x,
        };

  /// The furthest of [episodes], specials aside.
  static MediaEpisodeAt? _last(Iterable<String> episodes) {
    MediaEpisodeAt? last;
    for (final x in episodes) {
      if (x.startsWith('s0e')) continue;
      final at = MediaPass._at(x);
      if (last == null || at.isAfter(last)) last = at;
    }
    return last;
  }

  /// Who had seen all of it before: a rewatch for them.
  late final Set<String> rewatch = {
    for (final x in _people.entries)
      if (x.value.whole) x.key,
  };

  /// Something of it was watched since its start day.
  late final bool begun = _people.values.any((x) => x.begun);

  /// The episodes [person] has watched in it, specials too.
  Set<String> of(String person) => _inSeason(_people[person]?.own ?? const {});

  /// Who takes part as far as watches tell: once another has begun, not someone
  /// nothing at all is recorded for, or who had seen all of it and hasn't.
  late final Map<String, _InViewing> _counted = {
    for (final x in _people.entries)
      if (!begun || x.value.begun || x.value.earlier.isNotEmpty) x.key: x.value,
  };

  /// The episodes of it they have watched together, specials too: what each has,
  /// and what lies before the furthest of those and one of them has, whose watch
  /// may be the only one recorded; unless another says they haven't.
  late final Set<String> together = () {
    final counted = _counted.values;
    if (counted.isEmpty) return const <String>{};
    final all = counted.map((x) => x.own).reduce((a, b) => a.intersection(b));
    final to = _last(all);
    if (to == null || counted.length < 2 || !counted.first.started) return all;
    return {
      ...all,
      for (final x in counted)
        for (final id in x.earlier.followedBy(x.since.keys))
          if (!id.startsWith('s0e') &&
              MediaPass._before(id, to) &&
              !counted.any((q) => q.missed.contains(id)))
            id,
    };
  }();

  /// [together], as [person] sees it: someone left out of it, only their own.
  Set<String> seenBy(String person) =>
      _counted.containsKey(person) ? _inSeason(together) : of(person);

  /// The episodes that count for [person] by someone else's watch since its
  /// start, whose may be the only one recorded, with the day of that.
  Map<String, String> lentTo(String person) {
    final own = of(person);
    return {
      for (final x in seenBy(person))
        if (!own.contains(x))
          for (final MapEntry(key: p, value: q) in _people.entries)
            if (p != person) x: ?q.since[x],
    };
  }

  /// Everyone has watched all [total] episodes.
  bool _whole(int total) {
    bool full(Set<String> x) =>
        x.where((id) => !id.startsWith('s0e')).length >= total;
    return _counted.length == _people.length &&
        (full(together) || _people.values.every((x) => full(x.own)));
  }

  /// Whether [person]'s watch of [episode] on [day] (null: not known) is in it.
  bool counts(String person, String episode, String? day) {
    final x = _people[person];
    if (x == null || !x.started) return !(x?.whole ?? false);
    return day != null && day.compareTo(run.started!) >= 0 ||
        x.behind.contains(episode);
  }

  /// Someone in it watches something again: a mark of an unknown day adds
  /// nothing for them.
  bool get again => _people.values.any((x) => x.again);

  /// The day from which taking back [person]'s watch of [episode] takes it back,
  /// so that earlier ones stay; null: they haven't watched it since its start.
  String? sinceOf(String person, String episode) =>
      _people[person]?.since.containsKey(episode) ?? false ? run.started : null;

  /// [person] is watching it again from the start, not just [episode]: without
  /// their watch of that since it began, it is still to come for them.
  bool restarts(String person, String episode) {
    final x = _people[person];
    return x != null &&
        x.old.contains(episode) &&
        x.since.keys.any((y) => y != episode && x.old.contains(y));
  }

  /// [episode] counts in it for [person] with no watch of theirs since it
  /// began: an earlier one, or someone else's.
  bool assumes(String person, String episode) =>
      begun &&
      (_people[person]?.started ?? false) &&
      !_people[person]!.since.containsKey(episode) &&
      seenBy(person).contains(episode);
}

/// The room between the positions of neighbouring queue rows.
const mediaQueueGap = 1024;

class MediaQueueRow {
  const MediaQueueRow(
    this.target,
    this.kind,
    this.position,
    this.saved, {
    this.since,
  });
  final String target, kind;
  final int position;

  /// The day an entry's row counts from (rc.12): set when a game already
  /// finished is added, so the row waits for a playthrough from that day
  /// on. Null: any finish hides the row.
  final String? since;

  /// "Saved for watching" (Solo rows).
  final bool saved;
}

/// A person's Solo queue, or the one Together queue shared by [people]
/// (design/media.md §3 "Queues").
class MediaQueue {
  MediaQueue._(
    this.id,
    this.people,
    this.queue,
    this.rows,
    this._removed,
    this._movedOut,
    this._removedOn,
  );
  final String id, queue;

  /// Who the queue belongs to, sorted: the Solo queue's person, or everyone
  /// sharing the Together queue.
  final List<String> people;

  /// Every row in order, hidden ones included (see [MediaPersonView]).
  final List<MediaQueueRow> rows;

  int? positionOf(String target) =>
      rows.where((r) => r.target == target).firstOrNull?.position;

  /// Targets a person removed from this queue (not in [rows]).
  final Set<String> _removed;

  /// Those of [_removed] that one of [people] took out of Together to go on with
  /// alone (Move to Solo), with the day.
  final Map<String, String> _movedOut;

  /// The day each of [_removed] was taken out.
  final Map<String, String> _removedOn;

  /// Whether [e]'s row was taken out of [person]'s queue and they have watched
  /// nothing of it on a later day: what they went on with since is no longer
  /// what they took out.
  bool _outFor(MediaEntry e, String person) =>
      _removed.contains(e.id) && !e.watchedOnAfter(person, _removedOn[e.id]);

  /// Whether [target] has a row here, shown or removed: an import retry
  /// leaves either as it is.
  bool hasRow(String target) =>
      _removed.contains(target) || positionOf(target) != null;
}

class MediaSlot {
  MediaSlot._(
    this.id,
    this.name,
    this.person,
    this.position,
    this.candidates,
    this.list,
  );
  final String id, name, candidates;
  final String? person;
  final int position;

  /// The Series list a `series` slot follows (rc.11, request 2026-12-20:
  /// "a dedicated FF series slot"). Null only in a slot written before the
  /// app and CLI required a series (request 2026-12-22): it goes on
  /// suggesting from the top Series run of the Solo queue until it is
  /// edited. Ignored for a `tags` slot.
  final String? list;
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'person': person,
    'position': position,
    'candidates': candidates,
    if (list != null) 'list': list,
  };
}

/// An outside source's own description of itself, shown verbatim.
class MediaSource {
  MediaSource._(this.key, Map<String, Object?> v)
    : name = (v['name'] as String?) ?? key,
      description = v['description'] as String?,
      schedule = v['schedule'] as String?,
      notes = v['notes'] as String?,
      lastRun = v['lastRun'] as String?,
      lastChange = v['lastChange'] as String?,
      status = v['status'] as String?;
  final String key, name;
  final String? description, schedule, notes, lastRun, lastChange, status;
  Map<String, Object?> toJson() => {
    'key': key,
    'name': name,
    'description': description,
    'schedule': schedule,
    'notes': notes,
    'lastRun': lastRun,
    'lastChange': lastChange,
    'status': status,
  };
}

// ------------------------------------------------------------- builders

class _ListBuilder {
  _ListBuilder(this.id);
  final String id;
  String name = 'Untitled list', kind = 'Other', notes = '';
  List<String> owners = const [];
  Map<String, Object?>? catalog;
  bool deleted = false;
  final members = <String, Map<String, Object?>>{};

  /// First appearance of each member among this list's own operations.
  final firstSeen = <String, int>{};
}

class _RunBuilder {
  _RunBuilder(this.id);
  final String id;
  String? list, person, queue, goal;
  List<String>? people;
  String scope = 'all';
  bool deleted = false;
  String? since;
  final chosen = <String, bool>{};
  final last = <String>{};
  final memberSince = <String, String>{};
}

/// The day of [clock] (nanoseconds) here.
String _dayOf(EventClock clock) => DateTime.fromMicrosecondsSinceEpoch(
  (clock.value ~/ BigInt.from(1000)).toInt(),
).toIso8601String().substring(0, 10);

class _QueueBuilder {
  _QueueBuilder(this.id);
  final String id;
  String queue = 'Solo';
  List<String> people = const [];
  final rows = <String, Map<String, Object?>>{};

  /// The rows of Together that Move to Solo took out, with the day by the
  /// change's own clock. Its removal names a position, which Remove's never
  /// does (moveToSoloChanges): the same fields, so every version reads it.
  final movedOut = <String, String>{}, removedOn = <String, String>{};
}

class _SlotBuilder {
  _SlotBuilder(this.id);
  final String id;
  String name = 'Slot', candidates = 'tags';
  String? person, list;
  int position = 0;
  bool deleted = false;
}

/// One field's automatic values by source, in the order the sources first
/// wrote. Nearly every field of every entry has exactly one, so a hash map
/// each, copied for the built entry, was most of what a whole fold allocated.
class _AutoSources extends UnmodifiableMapBase<String, MediaAutoValue> {
  _AutoSources(this.values);
  @override
  final List<MediaAutoValue> values;
  @override
  MediaAutoValue? operator [](Object? source) {
    for (final v in values) {
      if (v.source == source) return v;
    }
    return null;
  }

  @override
  bool containsKey(Object? key) => this[key] != null;
  @override
  int get length => values.length;
  @override
  Iterable<String> get keys => values.map((v) => v.source);
}

class _EntryBuilder {
  _EntryBuilder(this.id);
  final String id;
  final base = <String, Object?>{};
  final manual = <String, Object?>{};

  /// field → source → (value, order). The built entry has this same map, so
  /// a write after [shareAuto] goes into a copy.
  Map<String, Map<String, MediaAutoValue>> _auto = {};
  bool _autoShared = false;
  Map<String, Map<String, MediaAutoValue>> shareAuto() {
    _autoShared = true;
    return _auto;
  }

  final addons = <String, String>{};
  final playthroughs = <String, Map<String, Object?>>{};
  final playOrder = <String, int>{};

  /// The last write of each playthrough's state.
  final saidOrder = <String, int>{};
  final owned = <String, Map<String, Object?>>{};

  /// Written by an import or an edit that sets the title. Without one the
  /// entry does not exist (its creation was undone), whatever else names it.
  bool created = false;

  void manualLayer(Map values) {
    for (final e in values.entries) {
      final key = e.key as String;
      if (mediaKeyedFields.contains(key) && e.value is Map) {
        final merged = Map<String, Object?>.from(
          (manual[key] as Map?) ?? const {},
        )..addAll(Map<String, Object?>.from(e.value as Map));
        merged.removeWhere((_, v) => v == null);
        if (merged.isEmpty) {
          manual.remove(key);
        } else {
          manual[key] = merged;
        }
      } else {
        manual[key] = e.value;
      }
    }
  }

  void autoLayer(String source, Map values, int order) {
    values.forEach((name, written) {
      final key = name as String;
      var value = written as Object?;
      if (value != null && mediaKeyedFields.contains(key)) {
        final merged = <String, Object?>{
          ...?(_auto[key]?[source]?.value as Map?)?.cast<String, Object?>(),
        };
        (value as Map).forEach((k, v) {
          if (v == null) {
            merged.remove(k);
          } else {
            merged[k as String] = v;
          }
        });
        value = merged.isEmpty ? null : merged;
      }
      _setAuto(
        key,
        source,
        value == null ? null : MediaAutoValue(source, value, order),
      );
    });
  }

  void _setAuto(String key, String source, MediaAutoValue? value) {
    final had = _auto[key];
    if (value == null && !(had?.containsKey(source) ?? false)) return;
    if (_autoShared) {
      _auto = Map.of(_auto);
      _autoShared = false;
    }
    final now = had == null
        ? [value!]
        : [
            for (final v in had.values)
              if (v.source != source) v else ?value,
            if (value != null && !had.containsKey(source)) value,
          ];
    if (now.isEmpty) {
      _auto.remove(key);
    } else {
      _auto[key] = _AutoSources(now);
    }
  }

  void dropSource(String source) {
    for (final key in _auto.keys.toList()) {
      _setAuto(key, source, null);
    }
  }
}

void _play(_EntryBuilder e, Object? item, int order, String op) {
  final id = (item as Map)['id'] as String;
  e.playOrder.putIfAbsent(id, () => order);
  if (item.containsKey('state')) e.saidOrder[id] = order;
  _merge(e.playthroughs, item, op);
  final fields = e.playthroughs[id]!;
  if (item.containsKey('state')) {
    fields[_startSaid] = item.containsKey('started');
  } else if (item.containsKey('started')) {
    fields[_startSaid] = true;
  }
}

/// Every field of [values] into [into], with no copy in between.
void _put(Map<String, Object?> into, Map values, {String? except}) =>
    values.forEach((key, value) {
      if (key != except) into[key as String] = value;
    });

/// Which operation wrote an item's winning `platform` / `platformIgdb`
/// (kept beside the fields; never read as a field).
const _platformBy = '\u0000platformBy', _platformIgdbBy = '\u0000igdbBy';

/// Whether `started` was written with the winning `state` or after it: said of
/// that state, not left from one before (kept beside the fields; never read as
/// a field).
const _startSaid = '\u0000startSaid';

/// The day a planned viewing was planned: its `started`. One that was going and
/// was only said to be planned after all still has the day it had started.
String? _plannedOn(Map<String, Object?> f) =>
    f[_startSaid] == true && isMediaCivilDate(f['started'])
    ? f['started'] as String
    : null;

void _merge(
  Map<String, Map<String, Object?>> into,
  Object? item, [
  String? op,
]) {
  final map = item as Map;
  final id = map['id'] as String;
  final fields = into[id] ??= {};
  _put(fields, map, except: 'id');
  if (op != null) {
    if (map.containsKey('platform')) fields[_platformBy] = op;
    if (map.containsKey('platformIgdb')) fields[_platformIgdbBy] = op;
  }
}

/// The pair rule (design/media.md §2): `platformIgdb` counts only when the
/// operation that wrote the winning `platform` also wrote it.
String? _pairedIgdb(Map<String, Object?> f) {
  final id = f['platformIgdb'];
  if (id is! String || f['platform'] is! String) return null;
  final by = f[_platformBy];
  return by != null && by == f[_platformIgdbBy] ? id : null;
}

// --------------------------------------------------------------- state

/// [folded] (a query through [searchText]) is in [e]'s title, part-of, notes,
/// playthrough notes or developers: what Media search and Add look through.
/// With a [person], only the notes of playthroughs they are in: a hit in
/// another's would have nothing on their screen to show for it.
bool mediaTextMatch(MediaEntry e, String folded, {String? person}) =>
    searchText(e.title).contains(folded) ||
    searchText(e.partOf ?? '').contains(folded) ||
    searchText(e.notesText).contains(folded) ||
    e.playthroughs.any(
      (p) =>
          p.notes.isNotEmpty &&
          (person == null || p.involves(person)) &&
          searchText(p.notes).contains(folded),
    ) ||
    e.list('developers').any((d) => searchText(d).contains(folded));

class MediaState {
  MediaState._(
    this.entries,
    this.lists,
    this.runs,
    this.queues,
    this.slots,
    this.sources,
    this._settings,
    this.listsOf,
    this.addonsOf,
    this.operationCount,
    this.today, [
    this._notesOps = const {},
  ]);

  final Map<String, List<MediaRecord>> _notesOps;

  /// The notes operations of an entry, a list or ([mediaPlaythroughNotesField])
  /// a playthrough, canonical order (an editor's base: design/media.md §2
  /// "Notes").
  List<MediaRecord> notesOps(String field) => _notesOps[field] ?? const [];

  factory MediaState.empty() => MediaState._(
    const {},
    const [],
    const [],
    const {},
    const [],
    const {},
    const {},
    const {},
    const {},
    0,
    '0000-01-01',
  );

  /// Every entry ever written, including deleted ones.
  final Map<String, MediaEntry> entries;

  /// Lists by name; deleted lists omitted.
  final List<MediaList> lists;

  /// Runs (a list's row in one queue); deleted runs and runs of deleted lists
  /// omitted.
  final List<MediaRun> runs;

  /// Queues by subject ID ([mediaQueueId]).
  final Map<String, MediaQueue> queues;

  /// Slots by person, then position; deleted slots omitted.
  final List<MediaSlot> slots;

  /// Outside source records by key; deleted ones omitted.
  final Map<String, MediaSource> sources;
  final Map<String, String> _settings;

  /// Lists containing each entry, excluded and hidden memberships included.
  final Map<String, List<MediaList>> listsOf;

  /// Add-on entries of each game (any decision).
  final Map<String, List<MediaEntry>> addonsOf;
  final int operationCount;

  /// The local civil date this state was folded for.
  final String today;

  /// A synced setting's value (a secret: never render or log it).
  String? setting(String name) => _settings[name];

  /// Which settings are set, without their values.
  Set<String> get settingsSet => {..._settings.keys};

  Iterable<MediaEntry> get visible => entries.values.where((e) => !e.deleted);

  MediaList? list(String id) => lists.where((l) => l.id == id).firstOrNull;
  MediaRun? run(String id) => runs.where((r) => r.id == id).firstOrNull;

  /// The queue [person] sees as [queue]: their Solo queue, or the Together
  /// queue they share ([togetherQueueOf]).
  MediaQueue? queue(String person, String queue) => queue == 'Together'
      ? togetherQueueOf(person)
      : queues[mediaQueueId(person, queue)];

  /// The queue [run] is in: its person's Solo queue, or the Together queue
  /// of its people.
  MediaQueue? queueOfRun(MediaRun run) =>
      queues[run.queue == 'Together'
          ? mediaTogetherQueueId(run.people)
          : mediaQueueId(run.people.single, run.queue)];

  /// The Together queue that includes [person]. A household writes one; if
  /// several include them, the one shared by the most people (then by ID).
  MediaQueue? togetherQueueOf(String person) => _together[person];

  late final Map<String, MediaQueue> _together = () {
    final out = <String, MediaQueue>{};
    for (final q in queues.values) {
      if (q.queue != 'Together') continue;
      for (final p in q.people) {
        final had = out[p];
        if (had == null ||
            q.people.length > had.people.length ||
            (q.people.length == had.people.length &&
                q.id.compareTo(had.id) < 0)) {
          out[p] = q;
        }
      }
    }
    return out;
  }();
  List<MediaRun> runsOf(String listId) => [
    for (final r in runs)
      if (r.list.id == listId) r,
  ];

  /// The entries [mediaTextMatch] finds, by title.
  List<MediaEntry> search(String query, {String? type, String? person}) {
    final q = searchText(query.trim());
    return [
      for (final e in visible)
        if ((type == null || e.type == type) &&
            (q.isEmpty || mediaTextMatch(e, q, person: person)))
          e,
    ]..sort(_byTitle);
  }

  final _views = <String, MediaPersonView>{};

  /// What [person] sees: company groups, queues, Next and counts.
  MediaPersonView view(String person) =>
      _views.putIfAbsent(person, () => MediaPersonView._(this, person));

  // --------------------------------------------------- progress rules

  /// [entry] counts as done for [person] (design/media.md §3): finished by
  /// them, or a remake marked "Counts for" it is.
  bool doneFor(MediaEntry entry, String person) {
    if (entry.finishedBy(person)) return true;
    final key = entry.ids['igdb'];
    if (key == null) return false;
    for (final r in _remakesOf[key] ?? const <MediaEntry>[]) {
      if (r.countsFor && r.finishedBy(person)) return true;
    }
    return false;
  }

  /// [entry] done by [person] counting from [since] (rc.12, design/media.md
  /// §3 "Counting from a date"): a finish of theirs on or after that day,
  /// or a remake marked "Counts for" it finished so. A finish with no full
  /// date never counts (nobody can say it was after). [company]: only a
  /// game they played without another household player (solo, or with
  /// someone watching), the company a Solo run and a Solo row count; a
  /// film, show or episode counts whoever it was watched with, as a
  /// source's count does. Watches a source recorded ([MediaEntry.watches])
  /// count for their own person: a film or an episode watched on or after
  /// the day, a show or season once every episode was.
  bool doneSince(
    MediaEntry entry,
    String person,
    String since, {
    bool company = false,
  }) {
    bool finished(MediaEntry e) {
      final watch = mediaWatchType(e.type);
      for (final p in e.playthroughs) {
        if (p.state != 'finished' || !p.involves(person)) continue;
        final f = p.finished;
        if (f == null || f.length != 10 || f.compareTo(since) < 0) continue;
        if (company && !watch) {
          final c = mediaCompany(p, person);
          if (c != MediaCompany.solo && c != MediaCompany.watched) continue;
        }
        return true;
      }
      if (e.type == 'Show' || e.type == 'Season') {
        final total = e.watchTotal;
        return total != null && episodesSince(e, person, since).length >= total;
      }
      if (e.type == 'Movie' || e.type == 'Episode') {
        return (e.lastWatch(person) ?? '').compareTo(since) >= 0;
      }
      return false;
    }

    if (finished(entry)) return true;
    final key = entry.ids['igdb'];
    if (key == null) return false;
    for (final r in _remakesOf[key] ?? const <MediaEntry>[]) {
      if (r.countsFor && finished(r)) return true;
    }
    return false;
  }

  /// The last day [person] was done with [entry] as [doneSince] counts it, or,
  /// of a show or season, had seen the last of it: the day they had first
  /// watched all of it, or last watched its last episode. An earlier episode
  /// watched after that is the beginning of the next time. Null: never, or
  /// nobody knows the day.
  String? lastDone(MediaEntry entry, String person, {bool company = false}) {
    String? last;
    void at(String? day) {
      if (day == null || day.length != 10) return;
      if (last == null || day.compareTo(last!) > 0) last = day;
    }

    void of(MediaEntry e) {
      final watch = mediaWatchType(e.type);
      for (final p in e.playthroughs) {
        if (p.state != 'finished' || !p.involves(person)) continue;
        if (company && !watch) {
          final c = mediaCompany(p, person);
          if (c != MediaCompany.solo && c != MediaCompany.watched) continue;
        }
        at(p.finished);
      }
      if (e.type == 'Movie' || e.type == 'Episode') at(e.lastWatch(person));
      if ((e.type == 'Show' || e.type == 'Season') && e.watchedAllBy(person)) {
        at(e.endsByItself(who: [person], recorded: true)?.day);
        final end = e
            .episodesWatched(person)
            .where((x) => !x.startsWith('s0e'))
            .reduce((a, b) => MediaPass._before(a, MediaPass._at(b)) ? b : a);
        for (final w in e.watches) {
          if (w.person == person && w.episode == end) at(w.day);
        }
      }
    }

    of(entry);
    final key = entry.ids['igdb'];
    if (key != null) {
      for (final r in _remakesOf[key] ?? const <MediaEntry>[]) {
        if (r.countsFor) of(r);
      }
    }
    return last;
  }

  late final Map<String, List<MediaEntry>> _remakesOf = () {
    final out = <String, List<MediaEntry>>{};
    for (final e in visible) {
      final r = e.remakeOf;
      if (r != null && r['provider'] == 'igdb' && e.countsFor) {
        (out[r['id'] as String] ??= []).add(e);
      }
    }
    return out;
  }();

  /// The IGDB ids some entry remakes.
  late final Set<String> _remade = {
    for (final e in visible)
      if (e.remakeOf case {'provider': 'igdb', 'id': final String id}) id,
  };

  /// The entries whose catalogue `versions` hold an IGDB id: the games that
  /// entry is a version or edition of.
  late final Map<String, List<MediaEntry>> _versionOf = () {
    final out = <String, List<MediaEntry>>{};
    for (final e in visible) {
      for (final v in e.versions) {
        (out[v.id] ??= []).add(e);
      }
    }
    return out;
  }();

  /// Whether game [e] is, or has, another version: a port, remaster, remake
  /// or expanded edition, also one the catalogue files as a game of its own.
  /// Editions of the same game are not versions.
  bool _hasVersions(MediaEntry e) =>
      const {
        'port',
        'remaster',
        'remake',
        'expandedGame',
      }.contains(e.gameType) ||
      e.remakeOf != null ||
      _remade.contains(e.ids['igdb']) ||
      e.versions.any((v) => v.gameType != 'main' && v.gameType != 'bundle');

  /// The one platform game [e] came out on, so nobody has to pick it
  /// (design/media.md §13 "The only platform"); null when there is a choice,
  /// or when someone has or played it elsewhere (the catalogue missed a
  /// release). Worked out, never stored: a later port makes it a choice.
  MediaOnlyPlatform? onlyPlatform(MediaEntry e) {
    if (e.type != 'Game') return null;
    final names = e.list('platforms');
    if (names.length != 1 || _hasVersions(e)) return null;
    final only = _platform(names.single, null);
    bool elsewhere(String? name, [String? igdb]) =>
        name != null && _platform(name, igdb) != only;
    // An edition can be out where the game's own entry isn't.
    final editions = [
      ...e.versions.expand((v) => v.platforms),
      for (final o in _versionOf[e.ids['igdb']] ?? const <MediaEntry>[])
        if (o.id != e.id) ...[
          ...o.list('platforms'),
          ...o.versions.expand((v) => v.platforms),
        ],
    ];
    return editions.any(elsewhere) ||
            e.ownedCopies.any((o) => elsewhere(o.platform, o.platformIgdb)) ||
            e.playthroughs.any((p) => elsewhere(p.platform, p.platformIgdb))
        ? null
        : only;
  }

  /// The platform all of [person]'s copies of [e] are for, when it is a
  /// choice and there is no other version: a suggestion, never recorded by
  /// itself (people do plan games on another platform than their copy).
  MediaOnlyPlatform? copyPlatform(MediaEntry e, String person) {
    if (e.type != 'Game' || _hasVersions(e)) return null;
    final have = {
      for (final o in e.ownedCopies)
        if (o.person == null || o.person == person)
          _platform(o.platform, o.platformIgdb),
    };
    return have.length == 1 ? have.single : null;
  }

  /// A platform by its IGDB row when the list knows it, so a typed name and a
  /// picked one are the same.
  static MediaOnlyPlatform _platform(String name, String? igdb) {
    final row =
        MediaPlatforms.byKey(igdb) ??
        MediaPlatforms.byName(name) ??
        MediaPlatforms.find(name);
    return row == null
        ? (name: name, igdb: igdb)
        : (name: row.name, igdb: row.key);
  }

  /// The entry [remake] remakes, when it is in the workspace.
  MediaEntry? remakeTarget(MediaEntry remake) {
    final r = remake.remakeOf;
    if (r == null) return null;
    return byCatalog('${r['provider']}', '${r['id']}');
  }

  late final Map<String, MediaEntry> _byCatalog = {
    for (final e in visible)
      for (final i in e.ids.entries)
        if (i.key != 'tmdb')
          '${i.key}:${i.value}': e
        // A TMDB id names a show or film in either stored form; a season or
        // episode that carries its show's id is not that show.
        else if ((e.type == 'Show' || e.type == 'Movie') &&
            mediaTmdbKey(i.value) != null)
          'tmdb:${mediaTmdbKey(i.value)}': e,
  };

  /// The entry linked to a catalogue item, if any (a TMDB id in either
  /// form: `movie:603` or `movie/603`).
  MediaEntry? byCatalog(String provider, String id) =>
      _byCatalog[provider == 'tmdb'
          ? 'tmdb:${mediaTmdbKey(id) ?? id}'
          : '$provider:$id'];

  /// The entry of the add-on [item] that [game] offers, when there is one:
  /// under the game with the same catalogue id, or without one and with the
  /// same name (typed before the catalogue offered it); else the entry
  /// Include or Add made for that id, on its own or under another game that
  /// offers it too.
  MediaEntry? addonEntry(MediaEntry game, MediaCatalogItem item) {
    final under = addonsOf[game.id] ?? const <MediaEntry>[];
    for (final a in under) {
      if (a.ids['igdb'] == item.id) return a;
    }
    for (final a in under) {
      if (a.ids['igdb'] == null &&
          mediaSameAddonTitle(game.title, a.title, item.name)) {
        return a;
      }
    }
    final made = entries[mediaCatalogEntryId('igdb', item.id)];
    return made == null ||
            made.deleted ||
            made.id == game.id ||
            made.ids['igdb'] != item.id
        ? null
        : made;
  }

  /// "N add-ons not decided" of [game]: offered, no decision, and nobody has
  /// played or planned them (a run of it is the decision). Owning one decides
  /// nothing: it still counts.
  List<MediaCatalogItem> undecidedAddons(MediaEntry game) => [
    for (final a in game.undecidedAddons(today))
      if (addonEntry(game, a)?.playthroughs.isNotEmpty != true) a,
  ];

  /// The game [addon] is an add-on of; null when it is none or the game was
  /// deleted.
  MediaEntry? gameOfAddon(MediaEntry addon) {
    final game = entries[addon.addonOf];
    return game == null || game.deleted ? null : game;
  }

  /// Done by all of [people] (design/media.md §3 "Done"; decided
  /// 2026-12-21: one rule for shared lists, Together runs and Together
  /// rows): each of them has finished it, together or separately. With
  /// [since], each on or after that day ([doneSince]); [company] then holds
  /// a single person to plays in a Solo run's or row's company.
  bool doneBy(
    MediaEntry e,
    List<String> people, {
    String? since,
    bool company = false,
  }) => since == null
      ? people.every((p) => doneFor(e, p))
      : people.every((p) => doneSince(e, p, since, company: company));

  /// Whether the row of [e] in the queue [people] share is done: [doneBy],
  /// unless one of them dropped it after that: a show with episodes left, or a
  /// game or book they played together. A drop brings the row back, as a Solo
  /// one ([MediaEntry.doneLast]).
  bool rowDone(MediaEntry e, List<String> people, {String? since}) {
    if (!doneBy(e, people, since: since)) return false;
    final show = e.type == 'Show' || e.type == 'Season';
    if (since != null || !show && mediaWatchType(e.type)) return true;
    return !people.any((x) {
      if (show && e.watchedAllBy(x)) return false;
      final last = e.lastPlay(x);
      // A replay of one alone says nothing of the shared row.
      return last?.state == 'dropped' &&
          (show && last!.started == null || people.every(last!.involves)) &&
          !_remakeDoneAfter(e, x, last.finished);
    });
  }

  /// Whether [person] finished a remake that counts for [e] after dropping [e]
  /// on [day], or nobody can say that it was before.
  bool _remakeDoneAfter(MediaEntry e, String person, String? day) =>
      (_remakesOf[e.ids['igdb']] ?? const <MediaEntry>[]).any(
        (r) =>
            r.countsFor &&
            r.playthroughs.any(
              (p) =>
                  p.state == 'finished' &&
                  p.involves(person) &&
                  (day == null ||
                      p.finished == null ||
                      compareMediaDates(p.finished!, day) >= 0),
            ),
      );

  /// Who film or episode [e] waits for with [person]: the people of the Together
  /// backlog it stands in, by a row of its own or a list's run, as the circle in
  /// that list marks it. Null: it waits for none, or one of them has it as
  /// their own, planned or in their Solo backlog.
  List<String>? waitsWith(MediaEntry e, String person) {
    if (e.type != 'Movie' && e.type != 'Episode') return null;
    final q = queue(person, 'Together');
    if (q == null || q.people.length < 2) return null;
    if (q.people.any(
      (p) =>
          e.plannedOf(p)?.everyone.length == 1 ||
          (queue(p, 'Solo')?.rows.any((r) => r.target == e.id) ?? false) &&
              !e.doneLast(p),
    )) {
      return null;
    }
    // Who has seen it since the day it counts from isn't waited for.
    bool waits(String? since, bool done) =>
        !done &&
        (since == null || !q.people.any((p) => doneSince(e, p, since)));
    final targets = {for (final r in q.rows) r.target};
    return q.rows.any(
              (r) =>
                  r.target == e.id &&
                  waits(r.since, rowDone(e, q.people, since: r.since)),
            ) ||
            (_runsWith[e.id] ?? const <MediaRun>[]).any(
              (r) =>
                  targets.contains(r.id) &&
                  waits(r.sinceOf(e.id), runDone(r, e)),
            )
        ? q.people
        : null;
  }

  /// Whether [run] counts member [e] done: by the run's people, from the
  /// day the member counts from there ([MediaRun.sinceOf]), in the run's
  /// company when it is a Solo run counting from a day (decided 2026-12-21:
  /// a co-op finish doesn't tick a solo replay run).
  bool runDone(MediaRun run, MediaEntry e) => doneBy(
    e,
    run.people,
    since: run.sinceOf(e.id),
    company: run.queue != 'Together',
  );

  /// Done count and Next of [members] as [done] counts them. Next is the
  /// first member that is released, played now by none of [people] (for a
  /// run, as its queue counts it, [playingFor]: a Together run
  /// of a game doesn't stop it being a Solo run's Next) and not done, and
  /// not in [last]; when every candidate is saved for last, the first of
  /// those (rc.11: "a member that stays in a run but is skipped for
  /// Next"). [games] limits Next to games (a Series slot's suggestion,
  /// rc.11: it picked the Sonic films; rc.18: it picked a manga).
  ({int done, int total, MediaEntry? next}) _progress(
    List<MediaMember> members,
    List<String> people,
    bool Function(MediaEntry) done, {
    String? queue,
    Set<String> last = const {},
    bool games = false,
  }) {
    var count = 0;
    MediaEntry? next, nextLast;
    for (final m in members) {
      final e = m.entry;
      final d = done(e);
      if (d) count++;
      if (d ||
          !(next == null || (nextLast == null && last.isNotEmpty)) ||
          (games && e.type != 'Game') ||
          !mediaReleased(e.released, today) ||
          people.any(
            (p) =>
                queue == null ? e.activeOf(p) != null : playingFor(e, p, queue),
          )) {
        continue;
      }
      if (!last.contains(e.id)) {
        next ??= e;
      } else {
        nextLast ??= e;
      }
    }
    return (done: count, total: members.length, next: next ?? nextLast);
  }

  /// The rewatch of show or season [e] that [person] has going or planned
  /// (rc.8, approved proposal 2026-12-14: "rewatch counts episodes since its
  /// start"): their running run, else their planned viewing, when they have
  /// watched it through before (a finished viewing or a full count). Null:
  /// a first viewing, which counts with the lifetime watched count.
  MediaPlaythrough? rewatchOf(MediaEntry e, String person) {
    if (e.type != 'Show' && e.type != 'Season') return null;
    final run =
        e.activesOf(person).where((p) => !p.derived).firstOrNull ??
        e.plannedOf(person);
    if (run == null) return null;
    return run.active
        ? (_viewing(e, run).rewatch.contains(person) ? run : null)
        : (e._watchedBefore(run, person, e.playthroughs) ? run : null);
  }

  /// What viewing [run] of show or season [e] counts.
  MediaViewing _viewing(MediaEntry e, MediaPlaythrough run) =>
      _viewings.putIfAbsent((e.id, run.id), () => e.viewing(run));
  final _viewings = <(String, String), MediaViewing>{};

  /// The viewing of show or season [e] that [person] has going, with what it
  /// counts: the one last started, unless [run] says which. Null: none, or one
  /// that new episodes brought back while a list has them watch it again
  /// ([passOf]). A season watched as part of its show has the show's
  /// ([showViewingOf]), unless [itself].
  MediaViewing? viewingOf(
    MediaEntry e,
    String person, {
    MediaPlaythrough? run,
    bool itself = false,
  }) {
    if (e.type != 'Show' && e.type != 'Season') return null;
    if (!itself) {
      if (showViewingOf(e, person) case final part?) return part;
    }
    final p = run != null && !run.derived && run.active
        ? run
        : e.activesOf(person).where((p) => !p.derived).firstOrNull;
    return p == null || p.recorded && passOf(e, person) != null
        ? null
        : _viewing(e, p);
  }

  /// The part that season [e] is of the viewing of its show that [person] has
  /// going, when somebody started that: its page says the same as the show's
  /// (design/media.md §3 "What a viewing counts"). Null: none, or the season
  /// has one of its own, started or planned.
  MediaViewing? showViewingOf(MediaEntry e, String person) {
    if (e.type != 'Season' ||
        e.activesOf(person).any((p) => !p.recorded) ||
        e.plannedOf(person) != null) {
      return null;
    }
    final show = _showOf(e);
    final v = show == null ? null : viewingOf(show, person);
    return v == null || v.run.recorded
        ? null
        : _viewings.putIfAbsent((
            e.id,
            v.run.id,
          ), () => MediaViewing._part(v, e.place!.season!));
  }

  /// The planned viewing that the first episode [person] marks of show or
  /// season [e] begins, with the entry it is of (a season's page begins its
  /// show's): a rewatch for someone in it, or any of theirs with someone else.
  /// Null: none, or they have one going.
  ({MediaEntry entry, MediaPlaythrough plan})? plannedViewingOf(
    MediaEntry e,
    String person,
  ) {
    if (e.type != 'Show' && e.type != 'Season') return null;
    for (final x in [e, if (e.type == 'Season') ?_showOf(e)]) {
      final going = x.activesOf(person).where((p) => !p.derived);
      if (going.any((p) => !p.recorded || x.type == 'Show')) return null;
      final plan = going.isEmpty ? x.plannedOf(person) : null;
      if (plan == null) continue;
      return plan.everyone.length > 1 ||
              x._watchedBefore(plan, person, x.playthroughs)
          ? (entry: x, plan: plan)
          : null;
    }
    return null;
  }

  /// Who a mark of show or season [e] by [person] counts for, one rule for the
  /// page and the record (design/media.md §3 "Who a mark counts for"): the
  /// people of the viewing they have going (a season's: its show's), of the one
  /// planned that it begins, of the row that counts it again from a day, or of
  /// the Together row it waits in; else them. [episode]: which one, for a row of
  /// one season or episode.
  List<String> marksFor(MediaEntry e, String person, {String? episode}) {
    if (showViewingOf(e, person) case final part?) {
      return part.run.everyone.toList();
    }
    final run = e.activesOf(person).where((p) => !p.derived).firstOrNull;
    final pass = passOf(e, person);
    // One nobody started, reopened by new episodes, is not what a list has them
    // watch again; and one of theirs alone says nothing of a row they share.
    if (run != null &&
        (!run.recorded || pass == null && run.everyone.length > 1)) {
      return run.everyone.toList();
    }
    if (_ownPlan(e, person) case final plan?
        when !_waitsForShared(plan.entry, person)) {
      return [person];
    }
    if (plannedWith(e, person) case final people?) return people;
    // On the show's page, a season they started as a viewing of its own.
    if (e.type == 'Show' && episode != null) {
      final season = MediaPass._at(episode).season;
      for (final x in showEntriesOf(e)) {
        if (x.type != 'Season' || x.place!.season != season) continue;
        final own = x.activesOf(person).where((p) => !p.recorded && !p.derived);
        if (own.isNotEmpty) return own.first.everyone.toList();
      }
    }
    return pass?.people ??
        sharedRow(e, person, episode: episode)?.people ??
        [person];
  }

  /// The viewing of [e], or of its show, that [person] planned for themselves
  /// alone. Null: none, or one is going.
  ({MediaEntry entry, MediaPlaythrough plan})? _ownPlan(
    MediaEntry e,
    String person,
  ) {
    if (e.type != 'Show' && e.type != 'Season') return null;
    for (final x in [e, if (e.type == 'Season') ?_showOf(e)]) {
      if (x.activesOf(person).any((p) => !p.derived)) return null;
      final plan = x.plannedOf(person);
      if (plan != null) {
        return plan.everyone.length == 1 ? (entry: x, plan: plan) : null;
      }
    }
    return null;
  }

  /// Whether what [person] planned alone of [e] waits: they are in the middle
  /// of watching it again with others, as a row has them.
  bool _waitsForShared(MediaEntry e, String person) =>
      (watchingNow(e, person)?.everyone.length ?? 0) > 1;

  /// The Together row that show or season [e] waits in for [person], with its
  /// people: its own row (of a season, also its show's), else a row of the
  /// season or [episode] marked, or a list's with it in it. [entry]: whose own
  /// row it is, of [e] or its show, that a mark begins; null: another. Null: none, it is done or
  /// counts from a later day, or one of them has it as their own: a viewing
  /// going, a plan or a Solo row of it, or watching it alone now.
  ({MediaEntry? entry, List<String> people})? sharedRow(
    MediaEntry e,
    String person, {
    String? episode,
  }) {
    if (e.type != 'Show' && e.type != 'Season') return null;
    final q = queue(person, 'Together');
    if (q == null || q.people.length < 2) return null;
    final people = q.people;
    final whole = [e, if (e.type == 'Season') ?_showOf(e)];
    bool begun(String? since) => since == null || since.compareTo(today) <= 0;
    bool over(MediaEntry x, String? since) =>
        since != null && people.any((p) => doneSince(x, p, since));
    MediaEntry? own;
    var found = false;
    final season = episode == null ? null : MediaPass._at(episode).season;
    final parts = [
      ...whole,
      for (final x in showEntriesOf(e))
        if (!whole.contains(x) &&
            (x.type == 'Season' && x.place!.season == season ||
                x.type == 'Episode' && x.place!.episode == episode))
          x,
    ];
    // One of them has it as their own: going, planned, or in their backlog.
    if (parts.any(
      (x) => people.any(
        (p) =>
            _apart(x, p) ||
            x.plannedOf(p)?.everyone.length == 1 ||
            (queue(p, 'Solo')?.rows.any((r) => r.target == x.id) ?? false) &&
                !x.doneLast(p),
      ),
    )) {
      return null;
    }
    for (final x in parts) {
      final row = q.rows.where((r) => r.target == x.id).firstOrNull;
      if (row == null ||
          !begun(row.since) ||
          rowDone(x, people, since: row.since)) {
        continue;
      }
      if (row.since != null && _firstAlone(e, person, people, row.since!)) {
        return null;
      }
      // One of them is through it since: what is left is the other's.
      if (over(x, row.since)) return null;
      found = true;
      if (whole.contains(x) &&
          !(row.since != null && _begunAgain(x, people, row.since!))) {
        own = x;
      }
      break;
    }
    if (!found) {
      final targets = {for (final r in q.rows) r.target};
      found = parts.any(
        (x) => (_runsWith[x.id] ?? const <MediaRun>[]).any(
          (r) =>
              targets.contains(r.id) &&
              begun(r.sinceOf(x.id)) &&
              !runDone(r, x) &&
              !over(x, r.sinceOf(x.id)),
        ),
      );
    }
    return !found || people.any((p) => _aloneNow(e, p, people))
        ? null
        : (entry: own, people: people);
  }

  /// Whether [people] are in the middle of watching [e] again by a row that
  /// counts it from [since]: seen by one of them before that day, and since.
  bool _begunAgain(MediaEntry e, List<String> people, String since) {
    bool from(String? day) => day != null && day.compareTo(since) >= 0;
    final seen = e.watches.where(
      (w) => w.episode != null && people.contains(w.person),
    );
    return seen.any((w) => from(w.day)) &&
        (seen.any((w) => !from(w.day)) ||
            e.playthroughs.any(
              (p) =>
                  p.state == 'finished' &&
                  p.everyone.any(people.contains) &&
                  !from(p.finished),
            ));
  }

  /// Whether [person] has a viewing of [e] going that hides a Together row of
  /// it ([playingFor]): one somebody started, or a shared one new episodes
  /// reopened.
  bool _apart(MediaEntry e, String person) => e
      .activesOf(person)
      .any(
        (p) =>
            !p.derived &&
            !(p.recorded && mediaCompany(p, person) == MediaCompany.solo),
      );

  /// Whether [person] is watching [e] on their own now: of the episodes they
  /// saw last, in the last three months, one of the others of [people] hasn't
  /// seen one in that time. On which day doesn't matter: a source can have
  /// recorded the evening for each apart.
  bool _aloneNow(MediaEntry e, String person, List<String> people) {
    final lately = <(String, String)>{};
    String? last;
    for (final w in e.watches) {
      final x = w.episode, day = w.day;
      if (x == null || day == null || day.compareTo(latelySince) < 0) continue;
      lately.add((w.person, x));
      if (w.person == person && (last == null || day.compareTo(last) > 0)) {
        last = day;
      }
    }
    return last != null &&
        e.watches.any(
          (w) =>
              w.person == person &&
              w.day == last &&
              w.episode != null &&
              people.any((p) => !lately.contains((p, w.episode!))),
        );
  }

  /// Who a mark of show or season [e] by [person] counts for by what they
  /// planned: the people of a viewing with someone else that it begins
  /// ([plannedViewingOf]). Null: no such plan, or they are watching it another
  /// way now: as a list has them, or on their own.
  List<String>? plannedWith(MediaEntry e, String person) {
    final next = plannedViewingOf(e, person);
    if (next == null) return null;
    final (:entry, :plan) = next;
    final others = plan.everyone.where((p) => p != person);
    if (others.isEmpty) return null;
    // Not one they stopped, or saw part of years ago.
    if (watchingNow(entry, person) != null) {
      if (passOf(entry, person) != null) return null;
      // What they saw of it last they saw with them, as a source records it.
      final seen = {
        for (final w in entry.watches) (w.person, w.day, w.episode),
      };
      final last = entry.lastWatch(person);
      if (entry.watches.any(
        (w) =>
            w.person == person &&
            w.day == last &&
            others.any((p) => !seen.contains((p, w.day, w.episode))),
      )) {
        return null;
      }
    }
    return plan.everyone.toList();
  }

  /// What the viewing that a mark of show or season [e] by [person] begins
  /// ([plannedViewingOf]) counts before it, as if it began today: its first
  /// episode is the one to offer. Null: none, a mark goes on with what they are
  /// watching ([plannedWith]), or a list says where they watch it again from.
  ({MediaEntry entry, MediaViewing viewing})? nextViewingOf(
    MediaEntry e,
    String person,
  ) {
    final next = plannedViewingOf(e, person);
    if (next == null) return null;
    final (:entry, :plan) = next;
    if (passOf(entry, person) != null ||
        plan.everyone.length > 1 && plannedWith(e, person) == null) {
      return null;
    }
    final day = plannedSince(entry, plan, person, today);
    return (entry: entry, viewing: entry.viewing(plan._startedOn(day)));
  }

  /// The episodes of show or season [e] that everyone has seen whom a mark by
  /// [person] counts for because it waits in a row they share ([sharedRow]),
  /// whenever that was: the one to offer is the first without. Null: a mark
  /// doesn't count by such a row.
  Set<String>? seenByRow(MediaEntry e, String person) {
    if (passOf(e, person) != null ||
        plannedViewingOf(e, person) != null ||
        marksFor(e, person).length < 2) {
      return null;
    }
    final row = sharedRow(e, person);
    return row == null
        ? null
        : [
            for (final p in row.people) e.episodesWatched(p),
          ].reduce((a, b) => a.intersection(b));
  }

  /// The day planned viewing [plan] of show or season [e] began when [person]
  /// marks an episode of it on [day]: the first evening that a source recorded
  /// for its people, when a backlog row of theirs counts all of it from a day
  /// ([passOf]), or the first since the day they planned it that counts for all
  /// of them ([MediaEntry.plannedBeginning]); else [day].
  String plannedSince(
    MediaEntry e,
    MediaPlaythrough plan,
    String person,
    String day,
  ) {
    final planned = e.plannedBeginning(plan);
    final by = _plannedRow(e, plan.everyone, person, day);
    return planned != null && planned.compareTo(by) < 0 ? planned : by;
  }

  /// The day a viewing of show or season [e] that [person] plans now for
  /// [people] is planned on: today, or the day after one of them has seen the
  /// last of it when that is today or later ([mediaReplayDay]). Evenings that a row of theirs
  /// counts already stay counted: then the first of those.
  String plannedDay(MediaEntry e, Set<String> people, String person) {
    final by = _plannedRow(e, people, person, today);
    return by.compareTo(today) < 0
        ? by
        : mediaReplayDay(today, [for (final x in people) lastDone(e, x)]);
  }

  /// [plannedSince] by the backlog row of [people].
  String _plannedRow(
    MediaEntry e,
    Set<String> people,
    String person,
    String day,
  ) {
    final pass = passOf(e, person);
    if (pass == null ||
        pass.dropped ||
        !pass.whole ||
        pass.people.length != people.length ||
        !pass.people.every(people.contains)) {
      return day;
    }
    // What one of them finished or dropped since is over.
    final ended = [
      for (final p in e.playthroughs)
        if ((p.state == 'finished' || p.state == 'dropped') &&
            p.everyone.any(people.contains))
          ?p.finished,
      for (final p in people) ?e.endsByItself(who: [p], recorded: true)?.day,
    ];
    final seen = pass.seenBy(e);
    var first = day;
    for (final w in e.watches) {
      final x = w.episode, on = w.day;
      if (x == null || on == null || !people.contains(w.person)) continue;
      if (ended.any((end) => compareMediaDates(on, end) <= 0)) continue;
      final since = seen.contains(x) ? pass.dayOf(x) : null;
      if (since != null &&
          on.compareTo(since) >= 0 &&
          on.compareTo(first) < 0) {
        first = on;
      }
    }
    return first;
  }

  /// Whether the planned viewing [plan] of [e] waits while [person] goes on
  /// with it without the others in the plan, or, planned alone, with others: a
  /// mark is not of the plan.
  bool goesOnWithout(MediaEntry e, String person, MediaPlaythrough plan) =>
      plan.everyone.length == 1 &&
          _ownPlan(e, person)?.plan.id == plan.id &&
          _waitsForShared(_ownPlan(e, person)!.entry, person) ||
      plannedViewingOf(e, person)?.plan.id == plan.id &&
          plan.everyone.length > 1 &&
          plannedWith(e, person) == null &&
          !plan.everyone.every(
            (passOf(e, person)?.people ?? const <String>[]).contains,
          );

  /// The episodes (`s1e3`) of show or season [e] that [person] watched on or
  /// after [since].
  Set<String> episodesSince(MediaEntry e, String person, String since) =>
      e.episodesWatched(person, since: since);

  /// The entries of each TMDB show: it, its seasons and its episodes.
  late final Map<String, List<MediaEntry>> _byShow = () {
    final out = <String, List<MediaEntry>>{};
    for (final x in visible) {
      if (x.place case final at?) (out[at.show] ??= []).add(x);
    }
    return out;
  }();

  // ------------------------------------------------- watching again

  static String _showKey(MediaEntry e) => e.place?.show ?? e.id;

  /// By show ([_showKey]), what counts parts of it from a day: Solo rows, then
  /// Together ones, each in backlog order.
  late final Map<String, List<_CountedAgain>> _countedAgain = () {
    final out = <String, List<_CountedAgain>>{};
    final byId = {for (final r in runs) r.id: r};
    for (final name in mediaQueues) {
      for (final q in queues.values) {
        if (q.queue != name) continue;
        for (final row in q.rows) {
          if (row.kind != 'run') {
            final e = entries[row.target];
            if (row.since == null || e == null || e.deleted) continue;
            if (e.type != 'Show' && e.type != 'Season') continue;
            (out[_showKey(e)] ??= []).add(
              _CountedAgain(q, null, row.since, {e.id: row.since}),
            );
            continue;
          }
          final run = byId[row.target];
          if (run == null || (run.since == null && run.memberSince.isEmpty)) {
            continue;
          }
          final shows = <String, Map<String, String?>>{};
          for (final m in run.members) {
            final e = m.entry;
            if (e.type != 'Show' && e.type != 'Season' && e.place == null) {
              continue;
            }
            (shows[_showKey(e)] ??= {})[e.id] = run.sinceOf(e.id);
          }
          for (final MapEntry(:key, value: parts) in shows.entries) {
            if (parts.values.every((day) => day == null)) continue;
            (out[key] ??= []).add(_CountedAgain(q, run, run.since, parts));
          }
        }
      }
    }
    return out;
  }();

  final _passes = <(String, String), MediaPass?>{};

  /// [person]'s way through show or season [e] again, as the first row of
  /// theirs that counts it, a season of it or some of its episodes from a day
  /// counts it, one they began before others, while that has something of it
  /// left (design/media.md §3 "Watching again in a list"). Dropped, it is still
  /// what the row waits for ([MediaPass.dropped]). Null: none, or they finished
  /// it.
  MediaPass? passOf(MediaEntry e, String person) {
    if (e.type != 'Show' && e.type != 'Season') return null;
    final rows = _countedAgain[_showKey(e)];
    if (rows == null) return null;
    return _passes.putIfAbsent((e.id, person), () {
      // One they dropped comes last: another was asked for since.
      MediaPass? first, dropped;
      for (final a in rows) {
        if (!a.queue.people.contains(person)) continue;
        final pass = _passIn(a, e, person);
        if (pass == null) continue;
        if (pass.dropped) {
          if (dropped == null || dropped.watched == 0 && pass.watched > 0) {
            dropped = pass;
          }
          continue;
        }
        if (pass.watched > 0) return pass;
        first ??= pass;
      }
      return first ?? dropped;
    });
  }

  /// The way through [e] again of somebody [person] shares its row with, when
  /// it is [person]'s first and they have watched an episode of it with them
  /// since: they are watching it together, though only the other one watches it
  /// again. Null: none, or [person] is on their own way through it.
  MediaPass? _besideOf(MediaEntry e, String person) {
    if (_countedAgain[_showKey(e)] == null) return null;
    for (final x in queue(person, 'Together')?.people ?? const <String>[]) {
      if (x == person) continue;
      final pass = passOf(e, x);
      if (pass == null || pass.dropped || !pass.people.contains(person)) {
        continue;
      }
      if (_watchedWith(e, person, x, pass) &&
          !_aloneNow(e, person, pass.people)) {
        return pass;
      }
    }
    return null;
  }

  /// Whether [person] watched an episode [pass] counts with [other], whose way
  /// it is, at most a day apart as sources have it, and has seen nothing on
  /// their last evening since that [other] hasn't by now.
  bool _watchedWith(MediaEntry e, String person, String other, MediaPass pass) {
    final theirs = <String, List<String>>{}, mine = <(String, String)>[];
    for (final w in e.watches) {
      final x = w.episode, day = w.day;
      if (x == null || day == null || day.length != 10) continue;
      if (day.compareTo(pass.since) < 0) continue;
      if (w.person == other) (theirs[x] ??= []).add(day);
      if (w.person == person) mine.add((day, x));
    }
    if (mine.isEmpty) return false;
    final last = mine
        .map((w) => w.$1)
        .reduce((a, b) => a.compareTo(b) > 0 ? a : b);
    return mine.every((w) => w.$1 != last || theirs.containsKey(w.$2)) &&
        mine.any(
          (w) =>
              pass.counted.contains(w.$2) &&
              (theirs[w.$2]?.any(
                    (day) =>
                        day.compareTo(_nextDay(w.$1)) <= 0 &&
                        w.$1.compareTo(_nextDay(day)) <= 0,
                  ) ??
                  false),
        );
  }

  /// Whether a row of one of [people]'s counts part of show or season [e] from
  /// a day, also when all of that is watched.
  bool countedAgainFor(MediaEntry e, Iterable<String> people) =>
      _countedAgain[_showKey(e)]?.any(
        (a) => people.any(a.queue.people.contains),
      ) ??
      false;

  /// What taking back [person]'s watch of [episode] of show or season [e] goes
  /// back to, so that earlier times stay: the latest day a row of theirs counts
  /// it from, else the last day they watched it. Null: that has no day.
  String? countedFrom(MediaEntry e, String person, String episode) {
    bool since(String day) => e.watches.any(
      (w) =>
          w.person == person &&
          w.episode == episode &&
          w.day != null &&
          w.day!.compareTo(day) >= 0,
    );
    final season = MediaPass._at(episode).season;
    String? latest;
    for (final a in _countedAgain[_showKey(e)] ?? const <_CountedAgain>[]) {
      if (!a.queue.people.contains(person)) continue;
      // The part that names it closest, as its way through it does.
      MapEntry<String, String?>? part;
      var close = 0, after = false;
      for (final p in a.parts.entries) {
        final at = entries[p.key]!.place;
        final near = at?.episode != null
            ? (at!.episode == episode ? 3 : 0)
            : at?.season != null
            ? (at!.season == season ? 2 : 0)
            : 1;
        if (near > close) (part, close) = (p, near);
        if (p.value != null &&
            (at?.season == null || at!.season! > 0) &&
            !MediaPass._before(
              episode,
              at?.episode != null
                  ? MediaPass._at(at!.episode!)
                  : (season: at?.season ?? 1, episode: 1),
            )) {
          after = true;
        }
      }
      final day = part != null ? part.value : (after ? a.since : null);
      if (day != null &&
          since(day) &&
          (latest == null || day.compareTo(latest) > 0)) {
        latest = day;
      }
    }
    // No row counts it from a day (any more): the last time.
    return latest ??
        e.watches
            .where((w) => w.person == person && w.episode == episode)
            .firstOrNull
            ?.day;
  }

  /// Whether [person] is on their own first way through [e]: an episode of it
  /// seen in the last three months, for the first time and without the others
  /// of [people], none of whom watched it with them since [day]. The row they
  /// share is not what they are watching then. Nor when they have seen it all.
  bool _firstAlone(
    MediaEntry e,
    String person,
    List<String> people,
    String day,
  ) {
    if (e.watchedAllBy(person)) return false;
    final mine = <String, List<String?>>{};
    final others = <(String?, String)>{};
    for (final w in e.watches) {
      final x = w.episode;
      if (x == null) continue;
      if (w.person == person) {
        (mine[x] ??= []).add(w.day);
      } else if (people.contains(w.person)) {
        others.add((w.day, x));
      }
    }
    var alone = false;
    for (final MapEntry(key: x, value: days) in mine.entries) {
      final together = days.any((d) => others.contains((d, x)));
      if (together && days.any((d) => d != null && d.compareTo(day) >= 0)) {
        return false;
      }
      if (!together &&
          days.every((d) => d != null && d.compareTo(latelySince) >= 0)) {
        alone = true;
      }
    }
    return alone;
  }

  /// Whether [person] planned [e] for themselves alone and has watched nothing
  /// of it since row [a] counts it: that is what they watch next, not the row.
  bool _plansAlone(MediaEntry e, String person, _CountedAgain a) =>
      e.plannedOf(person)?.everyone.length == 1 &&
      a.parts.values.every(
        (day) => day == null || (e.lastWatch(person) ?? '').compareTo(day) < 0,
      );

  /// Whether [person] has watched every episode row [a] holds, since the day it
  /// counts each from.
  bool _through(_CountedAgain a, String person) =>
      a.parts.entries.every((part) {
        final x = entries[part.key]!, day = part.value;
        if (x.type != 'Show' && x.type != 'Season') {
          return day == null ? doneFor(x, person) : doneSince(x, person, day);
        }
        final total = x.watchTotal;
        return total != null &&
            x
                    .episodesWatched(person, since: day)
                    .where((y) => !y.startsWith('s0e'))
                    .length >=
                total;
      });

  MediaPass? _passIn(_CountedAgain a, MediaEntry e, String person) {
    final own = e.place?.season;
    final whole = [e, if (own != null) ?_showOf(e)];
    // While one of the others has a viewing of their own, going or planned, the
    // row is not what they watch it by, nor once they are through all it has:
    // what [person] watches again by it is theirs alone.
    final people =
        a.queue.people.any(
          (p) =>
              p != person &&
              (whole.any((x) => _apart(x, p) || _plansAlone(x, p, a)) ||
                  _through(a, p)),
        )
        ? [person]
        : a.queue.people;
    // One they started is what they are watching.
    if ([
      e,
      if (own != null)
        for (final x in showEntriesOf(e))
          if (x.type == 'Show') x,
    ].any((x) => x.activesOf(person).any((p) => !p.recorded))) {
      return null;
    }
    // What of [e] the row has, and from which day.
    final seasons = <int, String?>{}, episodes = <String, String?>{};
    String? showDay;
    var show = false, left = false;
    ({int season, int episode})? from;
    String? since;
    for (final MapEntry(:key, value: day) in a.parts.entries) {
      final x = entries[key]!;
      final season = x.place?.season, episode = x.place?.episode;
      if (own != null && season != null && season != own) continue;
      if (episode != null) {
        episodes[episode] = day;
      } else if (season != null) {
        seasons[season] = day;
      } else {
        show = true;
        showDay = day;
      }
      if (!left &&
          !(a.run != null
              ? runDone(a.run!, x)
              : doneBy(
                  x,
                  people,
                  since: day,
                  company: a.queue.queue != 'Together',
                ))) {
        left = true;
      }
      if (day == null) continue;
      if (since == null || day.compareTo(since) < 0) since = day;
      final at = episode != null
          ? MediaPass._at(episode)
          : (season: season ?? own ?? 1, episode: 1);
      if (at.season > 0 &&
          (from == null ||
              at.season < from.season ||
              (at.season == from.season && at.episode < from.episode))) {
        from = at;
      }
    }
    // From tomorrow (asked for on the day it was watched) it hasn't begun.
    if (!left ||
        since == null ||
        from == null ||
        since.compareTo(today) > 0 ||
        e.watchTotal == null) {
      return null;
    }
    final start = from, began = since;
    // Of the whole show, so a season's page says the same.
    final all = own == null
        ? e
        : showEntriesOf(e).where((x) => x.type == 'Show').firstOrNull ?? e;
    if (people.length > 1 && _firstAlone(all, person, people, began)) {
      return null;
    }
    String? dayOf(String episode) => episodes.containsKey(episode)
        ? episodes[episode]
        : seasons.containsKey(MediaPass._at(episode).season)
        ? seasons[MediaPass._at(episode).season]
        : show
        ? showDay
        : MediaPass._before(episode, start)
        ? null
        : a.since;
    final seen = <String>{}, before = <String>{};
    String? last;
    for (final w in e.watches) {
      final x = w.episode;
      if (w.person != person || x == null) continue;
      final day = dayOf(x);
      if (day == null || (w.day != null && w.day!.compareTo(day) >= 0)) {
        seen.add(x);
      }
      if (w.day == null || w.day!.compareTo(began) < 0) {
        before.add(x);
      } else {
        last ??= w.day;
      }
    }
    bool inIt(String x) => !x.startsWith('s0e') && !MediaPass._before(x, start);
    // Watched before it began, else it is the first time.
    if (!before.any((x) => inIt(x) && dayOf(x) != null) &&
        !e.playthroughs.any(
          (p) =>
              p.state == 'finished' &&
              p.involves(person) &&
              (p.finished == null || p.finished!.compareTo(began) < 0),
        )) {
      return null;
    }
    // Finished or dropped by hand since, itself or the show it is a season of,
    // and nothing watched after that.
    final ended = {
      for (final p in [
        ...e.playthroughs,
        if (own != null)
          for (final x in showEntriesOf(e))
            if (x.type == 'Show') ...x.playthroughs,
      ])
        if ((p.state == 'finished' || p.state == 'dropped') &&
            p.involves(person) &&
            p.finished != null &&
            p.finished!.length == 10 &&
            p.finished!.compareTo(began) >= 0 &&
            (last == null || last.compareTo(p.finished!) <= 0))
          p.state,
    };
    if (ended.contains('finished')) return null;
    // How many episodes come before where it starts.
    int? skipped = start.episode - 1;
    if (own == null) {
      for (var n = 1; n < start.season && skipped != null; n++) {
        final total = _byShow[_showKey(e)]
            ?.where((x) => x.type == 'Season' && x.place!.season == n)
            .firstOrNull
            ?.watchTotal;
        skipped = total == null ? null : skipped + total;
      }
    }
    // Not known: the show's own count, with what was seen before the start.
    final counted = skipped == null ? {...seen} : {...seen.where(inIt)}
      ..removeWhere((x) => x.startsWith('s0e'));
    final old = skipped == null
        ? const <String>{}
        : {
            for (final x in before)
              if (inIt(x) && dayOf(x) == null) x,
          };
    counted.removeAll(old);
    final total = e.watchTotal! - (skipped ?? 0) - old.length;
    // What else the row holds of the show is no part of this.
    if (counted.length >= total) return null;
    return MediaPass._(
      people,
      began,
      start,
      seen,
      dayOf,
      counted: counted,
      total: total,
      whole: skipped == 0 && old.isEmpty,
      dropped: ended.isNotEmpty,
    );
  }

  /// How far [person] is in what they watch of show or season [e] now, as many
  /// as are ticked ([shownEpisodes]): in the viewing they have going ([run]
  /// says which of several), or their way through it again ([passOf]); else
  /// every episode they watched. Null: nobody knows how many it has.
  ({int watched, int total})? watchedNow(
    MediaEntry e,
    String person, {
    MediaPlaythrough? run,
  }) {
    final total = e.type == 'Show' || e.type == 'Season' ? e.watchTotal : null;
    if (total == null) return null;
    final v = viewingOf(e, person, run: run);
    if (v == null) {
      if (passOf(e, person) case final pass?) {
        final seen = pass.seenBy(e);
        return (
          watched: pass.counted.where(seen.contains).length,
          total: pass.total,
        );
      }
      if (rewatchOf(e, person) != null) return (watched: 0, total: total);
    }
    final seen = v?.seenBy(person) ?? e.episodesWatched(person);
    return (
      watched: seen.where((x) => !x.startsWith('s0e')).length,
      total: total,
    );
  }

  /// The show or season of [run] its people are inside of: the one they are
  /// watching, else its Next once they began it, with the episodes each of
  /// them has watched as the run counts them. Null: none.
  ({MediaEntry entry, int watched, int total})? runShow(MediaRun run) =>
      _runShows.putIfAbsent(run.id, () {
        final next = runProgress(run).next;
        ({MediaEntry entry, int watched, int total})? found;
        for (final m in run.members) {
          final e = m.entry;
          if (e.type != 'Show' && e.type != 'Season') continue;
          final going = run.people.any((p) => goingOf(e, p).isNotEmpty);
          if (!going && !identical(e, next)) continue;
          final total = e.watchTotal;
          if (total == null || runDone(run, e)) continue;
          final seen = [
            for (final p in run.people)
              switch (run.sinceOf(e.id)) {
                final day? => e.episodesWatched(p, since: day),
                null => {
                  for (final x in ownEpisodes(e, p))
                    if (!x.startsWith('s0e')) x,
                },
              },
          ].reduce((a, b) => a.intersection(b));
          if (seen.isEmpty || seen.length >= total) continue;
          found = (entry: e, watched: seen.length, total: total);
          if (going) return found;
        }
        return found;
      });
  final _runShows = <String, ({MediaEntry entry, int watched, int total})?>{};

  // ------------------------------------------------ watching without a run

  /// [person]'s viewing of show or season [e] that nobody started, going or
  /// not: a first one watched partway ([MediaEntry.watchingOf]), or one of
  /// [passOf] with an episode watched, also beside an earlier viewing that new
  /// episodes brought back ([MediaPlaythrough.recorded]). Never stored.
  MediaPlaythrough? watchingOf(MediaEntry e, String person) {
    var pass = passOf(e, person);
    if (pass == null) {
      final p = e.watchingOf(person);
      if (p == null || _showOver(e, person)) return null;
      pass = _besideOf(e, person);
      if (pass == null) return p;
    }
    if (pass.watched == 0 ||
        pass.dropped ||
        e.activesOf(person).any((p) => !p.recorded)) {
      return null;
    }
    return MediaPlaythrough._(
      mediaDerivedId(
        'media-playthrough',
        '${e.id}\nagain\n${pass.people.join('\n')}',
      ),
      'inProgress',
      pass.people,
      const [],
      null,
      null,
      null,
      null,
      'unknown',
      null,
      null,
      null,
      null,
      const {},
      -1,
      derived: true,
    );
  }

  /// The show that season [e] belongs to, when [person]'s viewing of the season
  /// is a part of theirs of the show: they have that going or stopped it, and
  /// didn't start the season as a viewing of its own. In progress shows the
  /// show then, and Drop on the season ends that.
  MediaEntry? watchedAsPartOf(MediaEntry e, String person) {
    if (e.type != 'Season' || e.activesOf(person).any((p) => !p.recorded)) {
      return null;
    }
    final show = _showOf(e);
    return show != null &&
            (watchingOf(show, person) != null ||
                show.activesOf(person).isNotEmpty)
        ? show
        : null;
  }

  MediaEntry? _showOf(MediaEntry season) => _shows[season.place?.show];

  /// By TMDB show, its Show entry.
  late final Map<String, MediaEntry> _shows = () {
    final out = <String, MediaEntry>{};
    for (final e in visible) {
      if (e.type != 'Show') continue;
      if (e.place case final at?) out.putIfAbsent(at.show, () => e);
    }
    return out;
  }();

  /// [person] finished or dropped the show of [season], and watched nothing of
  /// the season after that: what they haven't seen of it is over too, also for
  /// someone whose older watches nobody recorded.
  bool _showOver(MediaEntry season, String person) {
    if (season.type != 'Season') return false;
    final show = _showOf(season);
    final last = show
        ?.playthroughsOf(person)
        .where((p) => p.state != 'planned')
        .lastOrNull;
    final dropped = last?.state == 'dropped';
    if (!dropped && last?.state != 'finished') return false;
    if (dropped) return !season.watchedOnAfter(person, last!.finished);
    final day = last!.finished, seen = season.lastWatch(person);
    // Finished nobody knows when, it may be what they are watching again.
    if (day == null) return false;
    final order = seen?.compareTo(day) ?? -1;
    if (order != 0) return order < 0;
    // On the day of the finish: a season seen to its last episode that day, or
    // the one they got furthest in, ended with it; another one they may have
    // begun again after it.
    ({int season, int episode})? furthest;
    for (final w in show!.watches) {
      final x = w.episode;
      if (w.person != person || w.day != day || x == null) continue;
      if (x == 's${season.place?.season}e${season.watchTotal}') return true;
      if (furthest == null || !MediaPass._before(x, furthest)) {
        furthest = MediaPass._at(x);
      }
    }
    return furthest == null || furthest.season == season.place?.season;
  }

  /// The day three months before today: a show watched partway is being
  /// watched while an episode of it was seen since (request 2026-12-23,
  /// design/media.md §3 "Watching without a run").
  late final String latelySince = _threeMonthsBefore(today);

  static String _threeMonthsBefore(String day) {
    final y = int.parse(day.substring(0, 4));
    final m = int.parse(day.substring(5, 7));
    final d = int.parse(day.substring(8, 10));
    final last = DateTime.utc(y, m - 2, 0).day;
    return DateTime.utc(
      y,
      m - 3,
      d < last ? d : last,
    ).toIso8601String().substring(0, 10);
  }

  /// [person]'s viewing of show or season [e] without a run
  /// ([watchingOf]) while it is going ([_lately]). Null: none, or
  /// they stopped ([MediaPersonView.stopped]).
  MediaPlaythrough? watchingNow(MediaEntry e, String person) {
    final p = watchingOf(e, person);
    return p != null && _lately(e, person, solo: p.who.length == 1) ? p : null;
  }

  /// [person]'s viewings of [e] that are going: their active runs, and a show
  /// they watch without one ([watchingNow]). A viewing nobody started
  /// ([MediaPlaythrough.recorded]) that new episodes reopened goes on as one
  /// without a run does, unless a list has them watch it again: that is what
  /// they are watching then.
  List<MediaPlaythrough> goingOf(MediaEntry e, String person) {
    final again = watchingOf(e, person);
    return [
      for (final p in e.activesOf(person))
        if (!p.recorded ||
            (again == null &&
                _lately(
                  e,
                  person,
                  solo: mediaCompany(p, person) == MediaCompany.solo,
                )))
          p,
      if (again != null && _lately(e, person, solo: again.who.length == 1))
        again,
    ];
  }

  /// Whether [person] watched part of show or season [e], started by nobody,
  /// and stopped.
  bool stoppedWatching(MediaEntry e, String person) =>
      (e.type == 'Show' || e.type == 'Season') &&
      (watchingOf(e, person) != null || e.activesOf(person).isNotEmpty) &&
      goingOf(e, person).isEmpty;

  /// Whether [person] watched an episode of [e] in the last three months.
  /// Alone ([solo]), what waits in the Together backlog, itself or in a list's
  /// run there, only counts by an episode they watched without the others; nor
  /// does what one of the others went on with alone ([leftToOther]).
  bool _lately(MediaEntry e, String person, {required bool solo}) =>
      _latelySeen.putIfAbsent((e.id, person, solo), () {
        final lately = [
          // Newest day first, those of an unknown day last.
          for (final w in e.watches.takeWhile(
            (w) => w.day != null && w.day!.compareTo(latelySince) >= 0,
          ))
            if (w.episode != null) w,
        ];
        final mine = lately.where((w) => w.person == person);
        if (mine.isEmpty) return false;
        final others = {
          for (final x in queue(person, 'Together')?.people ?? const <String>[])
            if (x != person) x,
        };
        if (!solo || others.isEmpty) return true;
        if (!waitsIn(e, person, 'Together')) {
          return e.activesOf(person).isNotEmpty || !leftToOther(e, person);
        }
        final together = {
          for (final w in lately)
            if (others.contains(w.person)) (w.day, w.episode),
        };
        return !mine.every((w) => together.contains((w.day, w.episode)));
      });
  final _latelySeen = <(String, String, bool), bool>{};

  /// Whether show or season [e] is in [person]'s lists only by what they shared
  /// until one of them went on with it alone (Move to Solo, of it, its show or a
  /// season of it):
  /// that is no viewing of their own. It is theirs by an episode watched on their
  /// own in the three months before that, or by any after it; and by any at all
  /// when none of the others had begun the show by then: only the row was
  /// shared. Two sources can have one evening a day apart, so that is
  /// still one evening.
  bool leftToOther(
    MediaEntry e,
    String person,
  ) => _left.putIfAbsent((e.id, person), () {
    final q = queue(person, 'Together');
    String? moved(Iterable<MediaEntry> of) => q == null
        ? null
        : [for (final x in of) q._movedOut[x.id]].nonNulls.fold<String?>(
            null,
            (a, b) => a == null || b.compareTo(a) > 0 ? b : a,
          );
    // A season moved leaves nothing of its show either.
    final itself = moved(
      e.type == 'Show'
          ? showEntriesOf(e)
          : [e, if (e.type == 'Season') ?_showOf(e)],
    );
    // Nor of its other seasons, but what they ever watched of one alone.
    final day = itself ?? (e.type == 'Season' ? moved(showEntriesOf(e)) : null);
    if (day == null) return false;
    final next = _nextDay(day);
    // By then, one of the others: an episode seen, or a viewing they were in.
    bool other(String x) => x != person && q!.people.contains(x);
    bool byThen(String? on) => on == null || on.compareTo(day) < 0;
    // On the day of the move itself only what they saw together: the one who
    // moved it may have begun it alone that evening.
    bool tonight(MediaEntry x, MediaWatch w) =>
        w.day != null &&
        w.day!.compareTo(next) <= 0 &&
        x.watches.any(
          (o) =>
              o.person == person &&
              o.episode == w.episode &&
              o.day?.length == 10 &&
              o.day!.compareTo(_nextDay(w.day!)) <= 0 &&
              w.day!.compareTo(_nextDay(o.day!)) <= 0,
        );
    final begun = showEntriesOf(e).any(
      (x) =>
          x.watches.any(
            (w) => other(w.person) && (byThen(w.day) || tonight(x, w)),
          ) ||
          x.playthroughs.any(
            (p) =>
                p.state != 'planned' &&
                p.everyone.any(other) &&
                byThen(p.started ?? p.finished),
          ),
    );
    final from = itself == null || !begun ? '' : _threeMonthsBefore(day);
    return !e.watches.any((w) {
      final on = w.day;
      return w.person == person &&
          w.episode != null &&
          !w.episode!.startsWith('s0e') &&
          (on == null
              ? itself != null && !begun
              : on.length == 10 &&
                    on.compareTo(from) >= 0 &&
                    (on.compareTo(next) > 0 ||
                        !e.watches.any(
                          (o) =>
                              o.episode == w.episode &&
                              o.person != person &&
                              q!.people.contains(o.person) &&
                              o.day?.length == 10 &&
                              o.day!.compareTo(_nextDay(on)) <= 0 &&
                              on.compareTo(_nextDay(o.day!)) <= 0,
                        )));
    });
  });
  final _left = <(String, String), bool>{};

  static String _nextDay(String day) => DateTime.utc(
    int.parse(day.substring(0, 4)),
    int.parse(day.substring(5, 7)),
    int.parse(day.substring(8, 10)) + 1,
  ).toIso8601String().substring(0, 10);

  /// Whether show or season [e] waits in [person]'s [queue]: a row of it, or a
  /// run there with it left to watch; a season or an episode counts for its
  /// show, and the other way round. [kept]: finishes of [e] about to be stored,
  /// whose and on which day, so a list that counts them no longer waits.
  bool waitsIn(
    MediaEntry e,
    String person,
    String queue, {
    List<(String, String?)> kept = const [],
  }) {
    final q = this.queue(person, queue);
    if (q == null) return false;
    final targets = _targets.putIfAbsent(
      q.id,
      () => {for (final r in q.rows) r.target: r},
    );
    return showEntriesOf(e).any((x) {
      final row = targets[x.id];
      if (row != null && !rowDone(x, q.people, since: row.since)) return true;
      return (_runsWith[x.id] ?? const <MediaRun>[]).any(
        (r) =>
            targets.containsKey(r.id) &&
            !runDone(r, x) &&
            !(x.id == e.id && _doneWith(r, e, kept)),
      );
    });
  }

  /// Whether [run] counts its member [e] done once [kept] are finishes of it.
  bool _doneWith(MediaRun run, MediaEntry e, List<(String, String?)> kept) {
    if (kept.isEmpty) return false;
    final since = run.sinceOf(e.id);
    bool counts(String? day) =>
        since == null ||
        (day != null && day.length == 10 && day.compareTo(since) >= 0);
    return run.people.every(
      (p) =>
          kept.any((k) => k.$1 == p && counts(k.$2)) ||
          doneBy(e, [p], since: since, company: run.queue != 'Together'),
    );
  }

  final _targets = <String, Map<String, MediaQueueRow>>{};

  /// Whether [person] is playing [e] as far as queue [queue] is concerned
  /// (the queue hides the row and its runs skip it for Next). Together: any
  /// run of theirs ("a Together row hides while either of you is playing
  /// that game"). Solo: a run they play without another household player
  /// (solo or watched), so a Together run or watching someone else's doesn't
  /// hide their own Solo row, and the solo run can start beside it.
  /// A show they are watching without a run ([watchingNow]) counts for their
  /// Solo queue; for the Together queue only when every one of its people
  /// does ([MediaPersonView.hidden]).
  bool playingFor(MediaEntry e, String person, String queue) =>
      goingOf(e, person).any((p) {
        final c = mediaCompany(p, person);
        // One nobody started, watched alone, leaves the shared row there.
        if (queue == 'Together') {
          return !p.derived && !(p.recorded && c == MediaCompany.solo);
        }
        return c == MediaCompany.solo || c == MediaCompany.watched;
      });

  /// Every row of [person]'s [queue], hidden ones too, as the backlog and its
  /// moves see them: the written ones, then in Solo the shows they stopped
  /// ([MediaPersonView.stopped]).
  List<MediaQueueRow> queueRows(String person, String queue) => [
    ...?this.queue(person, queue)?.rows,
    if (queue == 'Solo') ...view(person).stopped,
  ];

  /// Whether [entry] has a row (shown or hidden) in [person]'s [queue].
  bool inQueue(String person, String queue, String entry) =>
      queueRows(person, queue).any((r) => r.target == entry);

  /// Every entry of the show [e] is or is part of, [e] too.
  List<MediaEntry> showEntriesOf(MediaEntry e) => _byShow[e.place?.show] ?? [e];

  /// The Episode entries of show or season [e], by their TMDB episode path
  /// (`tv/N/season/S/episode/E`; sources mark them by that, rc.8 item 10).
  List<MediaEntry> episodeEntriesOf(MediaEntry e) => [
    if (e.place case final at?)
      for (final x in _byShow[at.show] ?? const <MediaEntry>[])
        if (x.type == 'Episode' &&
            (at.season == null || x.place!.season == at.season))
          x,
  ];

  /// The regular episodes [person] themselves has watched in the viewing of [e]
  /// they have going, none of a rewatch still planned; null: neither. [itself]:
  /// a season's own, not its show's.
  Set<String>? runEpisodes(MediaEntry e, String person, {bool itself = false}) {
    final own = viewingOf(e, person, itself: itself)?.of(person);
    if (own != null) {
      return {
        for (final x in own)
          if (!x.startsWith('s0e')) x,
      };
    }
    return rewatchOf(e, person) == null ? null : const {};
  }

  /// The episodes of [e] to show as watched by [person], specials too: those
  /// of the viewing they have going ([MediaViewing.seenBy]), or as the list
  /// that has them watch it again counts them ([passOf]), else every one they
  /// watched; with [since] (the day a run counts from) only from that day.
  Set<String> shownEpisodes(MediaEntry e, String person, {String? since}) =>
      since != null
      ? e.episodesWatched(person, since: since, specials: true)
      : viewingOf(e, person)?.seenBy(person) ??
            passOf(e, person)?.seenBy(e) ??
            e.episodesWatched(person, specials: true);

  /// Those [person] watched themselves in what [shownEpisodes] shows, also when
  /// someone else in it hasn't.
  Set<String> ownEpisodes(MediaEntry e, String person, {String? since}) =>
      since == null
      ? viewingOf(e, person)?.of(person) ??
            passOf(e, person)?.episodes ??
            e.episodesWatched(person, specials: true)
      : shownEpisodes(e, person, since: since);

  /// The episodes of [e] each of [people] has watched themselves in what they
  /// are watching: what a list's run of theirs with no day shows.
  Set<String> episodesOf(MediaEntry e, Iterable<String> people) =>
      people.map((p) => ownEpisodes(e, p)).reduce((a, b) => a.intersection(b));

  /// The episode of [e] last watched of those [shownEpisodes] shows for what
  /// [person] is watching, the highest of its day: what comes next follows it.
  /// Null: none yet, or no day is known.
  MediaEpisodeAt? lastEpisode(MediaEntry e, String person) {
    final shown = shownEpisodes(e, person);
    final v = viewingOf(e, person);
    final pass = v == null ? passOf(e, person) : null;
    final since = v?.run.started ?? pass?.since;
    final who = v?.run.everyone ?? {...?pass?.people, person};
    String? day;
    MediaEpisodeAt? last;
    for (final w in e.watches) {
      final x = w.episode;
      if (x == null || x.startsWith('s0e')) continue;
      if (!who.contains(w.person) || !shown.contains(x)) continue;
      // Newest first, those of an unknown day last.
      if (w.day == null ||
          (since != null && w.day!.compareTo(since) < 0) ||
          (day != null && w.day != day)) {
        break;
      }
      day = w.day;
      final at = MediaPass._at(x);
      if (last == null || at.isAfter(last)) last = at;
    }
    return last;
  }

  /// Runs holding each entry as a member.
  late final Map<String, List<MediaRun>> _runsWith = () {
    final out = <String, List<MediaRun>>{};
    for (final r in runs) {
      for (final m in r.members) {
        (out[m.entry.id] ??= []).add(r);
      }
    }
    return out;
  }();

  /// Whether run [runId] exists and holds [entryId] as a member.
  bool holdsMember(String runId, String entryId) =>
      _runsWith[entryId]?.any((r) => r.id == runId) ?? false;

  /// Whether member [e] would be done in [run] with no choice of its own
  /// (the run's day alone).
  bool runDoneAsRun(MediaRun run, MediaEntry e) =>
      doneBy(e, run.people, since: run.since, company: run.queue != 'Together');

  /// The day a replay of member [e] in [run] chosen today counts from
  /// ([mediaReplayDay]).
  String runReplayDay(MediaRun run, MediaEntry e) => mediaReplayDay(today, [
    for (final p in run.people)
      lastDone(e, p, company: run.queue != 'Together'),
  ]);

  /// Whether member [e] is to be played again in [run] (↻): its people
  /// have done it before, and the run counts from a day it hasn't been
  /// finished since ([runDone]).
  bool runReplay(MediaRun run, MediaEntry e) =>
      run.sinceOf(e.id) != null && doneBy(e, run.people) && !runDone(run, e);

  final _runProgress = <String, ({int done, int total, MediaEntry? next})>{};

  /// "N of M" and Next of [run] for its people, as the run counts each
  /// member ([runDone]).
  ({int done, int total, MediaEntry? next}) runProgress(MediaRun run) =>
      _runProgress.putIfAbsent(
        run.id,
        () => _progress(
          run.members,
          run.people,
          (e) => runDone(run, e),
          queue: run.queue,
          last: run.last,
        ),
      );

  final _runNextGame = <String, MediaEntry?>{};

  /// The game a Series slot suggests from [run]: its Next among games only
  /// (rc.11: a slot holds a game, so a run of films offers nothing and a
  /// mixed list's films are passed over).
  MediaEntry? runNextGame(MediaRun run) => _runNextGame.putIfAbsent(
    run.id,
    () => _progress(
      run.members,
      run.people,
      (e) => runDone(run, e),
      queue: run.queue,
      last: run.last,
      games: true,
    ).next,
  );

  final _listProgress = <String, ({int done, int total, MediaEntry? next})>{};

  /// "N of M" and Next of [list] as [person] sees it (shared lists count a
  /// row done when watched together or by each owner).
  ({int done, int total, MediaEntry? next}) listProgress(
    MediaList list,
    String person,
  ) => _listProgress.putIfAbsent('${list.id}\n$person', () {
    final people = list.shared ? list.owners : [person];
    return _progress(list.members, [person], (e) => doneBy(e, people));
  });

  /// The count a page shows for [list] to [person]: their first run of it
  /// (Solo before Together, as the list page opens) when they have one, so
  /// the entry page, the lists chooser and the list page agree and Next
  /// skips games that run leaves out; else [listProgress].
  ({int done, int total, MediaEntry? next}) progressFor(
    MediaList list,
    String person,
  ) {
    final runs = [
      for (final r in runsOf(list.id))
        if (r.people.contains(person)) r,
    ]..sort((a, b) => a.queue.compareTo(b.queue));
    return runs.isEmpty ? listProgress(list, person) : runProgress(runs.first);
  }

  /// The members a list page collapses into `N finished` (rc.12, request
  /// 2026-12-20: "the sheer number of completed entries in the list also
  /// makes it hard to find the next item"): its leading members done as
  /// the view counts them, [run]'s count when a run is shown ([runDone]),
  /// else [listProgress]'s for [person]. It stops at the first member that
  /// is not done.
  List<MediaMember> finishedHead(
    MediaList list,
    String person, {
    MediaRun? run,
  }) {
    final people = list.shared ? list.owners : [person];
    final out = <MediaMember>[];
    for (final m in run?.members ?? list.members) {
      final e = m.entry;
      if (!(run == null ? doneBy(e, people) : runDone(run, e))) break;
      out.add(m);
    }
    return out;
  }

  /// Fold [records] (any order) into the projection as of [today] (local
  /// civil date, YYYY-MM-DD; it decides what is released).
  factory MediaState.fold(
    Iterable<MediaRecord> records, {
    required String today,
    MediaNotesMerge? mergeNotes,
  }) => MediaProjection(mergeNotes: mergeNotes).update(records, today: today);
}

/// One row of In progress or Ongoing.
class MediaProgressRow {
  const MediaProgressRow(this.entry, this.playthrough, this.activity);
  final MediaEntry entry;
  final MediaPlaythrough playthrough;

  /// Latest activity (last played or start), if any.
  final String? activity;
}

class MediaProgressGroup {
  const MediaProgressGroup(this.company, this.others, this.rows);
  final MediaCompany company;

  /// The household people on the other side: watchers ([MediaCompany.watched])
  /// or players ([MediaCompany.watching]); empty for solo and together.
  final List<String> others;
  final List<MediaProgressRow> rows;

  /// Every row is a film, show, season or episode: the group reads in watch
  /// words (rc.8: "With Dana", not "Together with Dana").
  /// A group with no rows (Solo holding only empty slots) keeps game words.
  bool get watchOnly =>
      rows.isNotEmpty && rows.every((r) => mediaWatchType(r.entry.type));

  /// The group's heading for [person], people named by [name]. Films and shows watched
  /// together name who with ("With Dana"); games keep "Together".
  String title(String person, String Function(String) name) {
    if (watchOnly && company == MediaCompany.together) {
      final others = <String>{
        for (final r in rows)
          for (final w in r.playthrough.who)
            if (w != person) w,
      }.toList()..sort();
      return mediaCompanyLabel(company, [...others.map(name)], watch: true);
    }
    return mediaCompanyLabel(company, [...others.map(name)], watch: watchOnly);
  }
}

/// An empty slot of the viewing person and the app's model-free suggestion.
class MediaOpenSlot {
  const MediaOpenSlot(this.slot, this.candidate, this.run);
  final MediaSlot slot;
  final MediaEntry? candidate;

  /// The run whose Next [candidate] is, when it came from one.
  final MediaRun? run;
}

/// Line 1 of an empty slot's row, in the app and the CLI: the slot's name can
/// be a game's too ("Final Fantasy"), so the words around it say it's a slot.
String mediaOpenSlotTitle(String label) => 'Empty $label slot';

/// One visible backlog row: an entry or a run.
class MediaBacklogRow {
  const MediaBacklogRow(this.row, {this.entry, this.run});
  final MediaQueueRow row;
  final MediaEntry? entry;
  final MediaRun? run;
}

/// A backlog row a slot picks from, and the game it stands for there.
typedef MediaSlotRow = ({MediaBacklogRow row, MediaEntry next});

/// A finished or dropped playthrough of the viewing person.
class MediaFinishedRow {
  const MediaFinishedRow(this.entry, this.playthrough);
  final MediaEntry entry;
  final MediaPlaythrough playthrough;
}

/// Everything one person sees, derived lazily from a [MediaState].
class MediaPersonView {
  MediaPersonView._(this.state, this.person);
  final MediaState state;
  final String person;

  /// In progress, grouped by company in the order solo, watched, watching,
  /// together (empty groups omitted); most recent activity first within a
  /// group. Each active run is a row ([MediaEntry.activesOf]), so a game with
  /// a solo and a together run shows in both groups. Ongoing playthroughs
  /// appear here while their open-objectives count is above zero.
  late final List<MediaProgressGroup> inProgress = () {
    final groups =
        <String, (MediaCompany, List<String>, List<MediaProgressRow>)>{};
    for (final e in state.visible) {
      for (final p in state.goingOf(e, person)) {
        if (p.state == 'ongoing' && (e.objectives?.open ?? 0) <= 0) continue;
        // A season nobody started stands under its show's row, and goes
        // with it.
        if (p.derived &&
            e.type == 'Season' &&
            state
                .showEntriesOf(e)
                .any(
                  (x) =>
                      x.type == 'Show' && state.goingOf(x, person).isNotEmpty,
                )) {
          continue;
        }
        final company = mediaCompany(p, person)!;
        final others = switch (company) {
          MediaCompany.watched => [...p.watchers.where((w) => w != person)],
          MediaCompany.watching => [...p.who],
          _ => <String>[],
        }..sort();
        final key = '${company.index}\n${others.join(',')}';
        groups
            .putIfAbsent(key, () => (company, others, <MediaProgressRow>[]))
            .$3
            .add(MediaProgressRow(e, p, e.activityOf(p, person)));
      }
    }
    final keys = groups.keys.toList()..sort();
    return [
      for (final k in keys)
        MediaProgressGroup(
          groups[k]!.$1,
          List.unmodifiable(groups[k]!.$2),
          List.unmodifiable(groups[k]!.$3..sort(_byActivity)),
        ),
    ];
  }();

  /// [inProgress] in household order (design/media.md §8 In progress): the
  /// groups of games the household's first person plays (on their own
  /// screen Solo, then "`<name> watching`"; on another's "`Watching <name>`"),
  /// then Together, then the games the other people play, in [household]
  /// order. So Kim sees Solo, Dana watching, Together; Dana sees Watching
  /// Kim, Together, then her own. With [household] empty the viewer counts
  /// as first. [solo] keeps a Solo group with no rows in its place (it holds
  /// the person's empty slots, which are never drawn under another group).
  List<MediaProgressGroup> inProgressIn(
    List<String> household, {
    bool solo = false,
  }) {
    final order = household.isEmpty ? [person] : household;
    int rank(MediaProgressGroup g) {
      final player = switch (g.company) {
        MediaCompany.together => null,
        MediaCompany.watching => g.others.firstOrNull,
        _ => person,
      };
      if (player == null) return 1;
      final i = order.indexOf(player);
      if (i == 0) return 0;
      return 2 + (i < 0 ? order.length : i);
    }

    final groups = [
      if (solo && !inProgress.any((g) => g.company == MediaCompany.solo))
        const MediaProgressGroup(MediaCompany.solo, [], []),
      ...inProgress,
    ];
    final index = {for (final (i, g) in groups.indexed) g: i};
    groups.sort((a, b) {
      final c = rank(a).compareTo(rank(b));
      return c != 0 ? c : index[a]!.compareTo(index[b]!);
    });
    return groups;
  }

  /// Ongoing playthroughs with no open objectives (the Ongoing view), most
  /// recent activity first.
  late final List<MediaProgressRow> ongoing = () {
    final rows = <MediaProgressRow>[
      for (final e in state.visible)
        for (final p in e.activesOf(person))
          if (p.state == 'ongoing' && (e.objectives?.open ?? 0) <= 0)
            MediaProgressRow(e, p, e.activityOf(p, person)),
    ];
    return List<MediaProgressRow>.unmodifiable(rows..sort(_byActivity));
  }();

  /// Slots of this person with nothing in progress, with a suggestion.
  late final List<MediaOpenSlot> openSlots = () {
    final mine = [
      for (final s in state.slots)
        if (s.person == person) s,
    ];
    if (mine.isEmpty) return const <MediaOpenSlot>[];
    final filled = <String>{};
    for (final e in state.visible) {
      for (final p in e.activesOf(person)) {
        filled.addAll(p.slots);
      }
    }
    final out = <MediaOpenSlot>[];
    for (final s in mine) {
      if (filled.contains(s.id)) continue;
      final first = nextInSlot(s);
      out.add(MediaOpenSlot(s, first?.next, first?.row.run));
    }
    return List<MediaOpenSlot>.unmodifiable(out);
  }();

  /// The visible Solo rows [slot] picks its next game from, in backlog order,
  /// each with the game it stands for (design/media.md §3 "Slots"): for a
  /// `tags` slot those whose planned playthrough carries it (an entry, or a
  /// run's Next); for a `series` slot the Solo run of its series. The same
  /// for an open slot as for one a game fills.
  List<MediaSlotRow> slotRows(MediaSlot slot) =>
      _slotRows.putIfAbsent(slot.id, () => List.unmodifiable(_picks(slot)));
  final _slotRows = <String, List<MediaSlotRow>>{};

  /// The first of [slotRows] that is out: what goes into [slot] next. Looks no
  /// further, so In progress doesn't count every run for its empty slots.
  MediaSlotRow? nextInSlot(MediaSlot slot) => _picks(
    slot,
  ).where((r) => mediaReleased(r.next.released, state.today)).firstOrNull;

  Iterable<MediaSlotRow> _picks(MediaSlot slot) sync* {
    final series = slot.candidates == 'series';
    // Series lists a slot of this person follows by name: the top-Series
    // slot passes over them, so the dedicated slot has them to itself.
    final followed = {
      for (final s in state.slots)
        if (s.person == person && s.candidates == 'series') ?s.list,
    };
    for (final row in backlog('Solo')) {
      final run = row.run;
      if (!series) {
        final e =
            row.entry ?? (run == null ? null : state.runProgress(run).next);
        final planned = e?.plannedOf(person);
        if (planned != null && planned.slots.contains(slot.id)) {
          yield (row: row, next: e!);
        }
        continue;
      }
      if (run == null || run.list.kind != 'Series') continue;
      if (slot.list != null
          ? run.list.id != slot.list
          : followed.contains(run.list.id)) {
        continue;
      }
      if (state.runNextGame(run) case final next?) yield (row: row, next: next);
    }
  }

  /// The Series list a `series` slot follows (design/media.md §3 "Slots"):
  /// with no [entry], the list its open line's suggestion comes from; for a
  /// game that carries (or would carry) the slot, that game's Series list,
  /// the one with a run in this person's Solo queue first (queue order),
  /// else its first. Null for a `tags` slot or a game in no Series list.
  MediaList? slotSeries(MediaSlot slot, {MediaEntry? entry}) {
    if (slot.candidates != 'series') return null;
    if (slot.list != null) return state.list(slot.list!);
    if (entry == null) {
      return openSlots
          .where((o) => o.slot.id == slot.id)
          .firstOrNull
          ?.run
          ?.list;
    }
    final series = [
      for (final l in state.listsOf[entry.id] ?? const <MediaList>[])
        if (l.kind == 'Series' &&
            !l.excluded.any((m) => m.entry.id == entry.id))
          l,
    ];
    if (series.isEmpty) return null;
    for (final row in state.queue(person, 'Solo')?.rows ?? const []) {
      if (row.kind != 'run') continue;
      final list = state.run(row.target)?.list;
      if (list != null && series.any((l) => l.id == list.id)) return list;
    }
    return series.first;
  }

  /// A slot's name as rows, the entry page and pickers show it: a `series`
  /// slot names the series it follows (`Series: Starfall`), so two games in
  /// one Series slot tell apart.
  String slotLabel(MediaSlot slot, {MediaEntry? entry}) {
    final series = slotSeries(slot, entry: entry);
    // A slot named after the series it follows says it once
    // ("Final Fantasy", not "Final Fantasy: Final Fantasy").
    if (series == null ||
        series.name.trim().toLowerCase() == slot.name.trim().toLowerCase()) {
      return slot.name;
    }
    return '${slot.name}: ${series.name}';
  }

  /// Whether row [row] of [queue] is hidden: its entry is being played
  /// (hidden, not removed; [MediaState.playingFor]: Together while any of
  /// the queue's people plays it in any company, Solo while this person
  /// plays it solo or watched, so a Together run leaves the Solo row there
  /// to start the solo run beside it), or done (Solo: their last
  /// playthrough finished; Together: finished by each of the queue's
  /// people, [MediaState.doneBy]; a row with a date, [MediaQueueRow.since]:
  /// finished on or after it, as a run counts from a day); a run whose list
  /// is gone. A planned playthrough decides nothing here (rc.12).
  bool hidden(MediaQueueRow row, MediaQueue queue) {
    if (row.kind == 'run') return state.run(row.target) == null;
    final e = state.entries[row.target];
    if (e == null || e.deleted) return true;
    final since = row.since;
    if (queue.queue == 'Together') {
      final people = queue.people;
      if (people.any((p) => state.playingFor(e, p, 'Together'))) return true;
      if (people.every((p) => state.goingOf(e, p).isNotEmpty)) return true;
      return state.rowDone(e, people, since: since);
    }
    if (state.playingFor(e, person, 'Solo')) return true;
    return since == null
        ? e.doneLast(person)
        : state.doneSince(e, person, since, company: true);
  }

  /// The shows and seasons this person watched partway, without a run, and
  /// stopped ([MediaState.watchingNow]) that nothing keeps a place for: no
  /// row of theirs (shown or taken out), and none of their runs or the
  /// Together backlog waits for them. One they shared that
  /// another went on with alone isn't theirs ([MediaState.leftToOther]). Rows at the end of their Solo backlog,
  /// the last watched first; worked out, never stored, until one is moved. A
  /// season stands under its show while the show itself is somewhere.
  late final List<MediaQueueRow> stopped = () {
    final q = state.queue(person, 'Solo');
    // Watched partway, it is going, stopped or waiting; or they dropped it.
    // Not a show that is nowhere itself: its row was taken out, and they have
    // watched nothing of it on a day after that.
    bool rowDropped(MediaEntry show) =>
        q?._outFor(show, person) == true &&
        show.playthroughsOf(person).any((p) => p.state == 'dropped');
    // Nor one that isn't in their lists because another went on with a season of
    // it alone: what they left of another season is still theirs.
    bool standsForSeasons(MediaEntry show, MediaEntry season) =>
        state.watchingOf(show, person) != null &&
            !rowDropped(show) &&
            !state.leftToOther(show, person) ||
        state.passOf(show, person) != null ||
        show.activesOf(person).isNotEmpty ||
        state._showOver(season, person);
    final found =
        <(MediaEntry, String)>[
          for (final e in state.visible)
            if (state.stoppedWatching(e, person) &&
                q?.positionOf(e.id) == null &&
                q?._outFor(e, person) != true &&
                !state.leftToOther(e, person) &&
                !(e.type == 'Season' &&
                    state
                        .showEntriesOf(e)
                        .any(
                          (x) => x.type == 'Show' && standsForSeasons(x, e),
                        )) &&
                !mediaQueues.any((x) => state.waitsIn(e, person, x)))
              (
                e,
                e.watches.where((w) => w.person == person).firstOrNull?.day ??
                    '',
              ),
        ]..sort((a, b) {
          final c = b.$2.compareTo(a.$2);
          return c != 0 ? c : _byTitle(a.$1, b.$1);
        });
    final last = q?.rows.fold<int?>(
      null,
      (a, r) => a == null || r.position > a ? r.position : a,
    );
    return List<MediaQueueRow>.unmodifiable([
      for (final (i, (e, _)) in found.indexed)
        MediaQueueRow(
          e.id,
          'entry',
          (last ?? -mediaQueueGap) + (i + 1) * mediaQueueGap,
          false,
        ),
    ]);
  }();

  final _backlog = <String, List<MediaBacklogRow>>{};

  /// The visible rows of this person's [queue] (their Solo queue, or the
  /// Together queue they share), top first.
  List<MediaBacklogRow> backlog(String queue) =>
      _backlog.putIfAbsent(queue, () {
        final q = state.queue(person, queue);
        return List.unmodifiable([
          for (final r in q?.rows ?? const <MediaQueueRow>[])
            if (!hidden(r, q!))
              r.kind == 'run'
                  ? MediaBacklogRow(r, run: state.run(r.target))
                  : MediaBacklogRow(r, entry: state.entries[r.target]),
          if (queue == 'Solo')
            for (final r in stopped)
              MediaBacklogRow(r, entry: state.entries[r.target]),
        ]);
      });

  /// Finished playthroughs of this person, newest finish first (unknown
  /// finish dates last).
  late final List<MediaFinishedRow> finished = _ended('finished');

  /// Dropped playthroughs, newest first (collapsed at the end of Finished).
  late final List<MediaFinishedRow> dropped = _ended('dropped');

  List<MediaFinishedRow> _ended(String state0) {
    final rows = <MediaFinishedRow>[
      for (final e in state.visible)
        for (final p in e.playthroughs)
          if (p.state == state0 && p.involves(person)) MediaFinishedRow(e, p),
    ];
    rows.sort((a, b) {
      final fa = a.playthrough.finished, fb = b.playthrough.finished;
      if ((fa == null) != (fb == null)) return fa == null ? 1 : -1;
      if (fa != null) {
        final c = compareMediaDates(fb!, fa);
        if (c != 0) return c;
      }
      return _byTitle(a.entry, b.entry);
    });
    return List.unmodifiable(rows);
  }

  /// Owned, unplanned (design/media.md §3 "Owned, unplanned"): what
  /// this person owns that isn't on any of their plans. Entries with an
  /// owned copy ([MediaEntry.ownsFor]: people's copies, or a source's copy
  /// of this person's account or no one's) that this person hasn't done or
  /// dropped, with no running or planned playthrough involving them, no row
  /// (shown or hidden) in their Solo queue or the Together queue they are
  /// in, not counted by one of their runs, not an add-on and not a type
  /// that is never shown. A–Z by title, ignoring a leading "The".
  late final List<MediaEntry> ownedNotPlanned = () {
    final planned = <String>{};
    for (final queue in mediaQueues) {
      for (final r in state.queueRows(person, queue)) {
        if (r.kind == 'entry') {
          planned.add(r.target);
        } else {
          final run = state.run(r.target);
          if (run != null) planned.addAll(run.members.map((m) => m.entry.id));
        }
      }
    }
    for (final run in state.runs) {
      if (run.people.contains(person)) {
        planned.addAll(run.members.map((m) => m.entry.id));
      }
    }
    final rows = <MediaEntry>[
      for (final e in state.visible)
        if (!planned.contains(e.id) &&
            e.addonOf == null &&
            !mediaNeverShownTypes.contains(e.gameType) &&
            e.ownsFor(person) &&
            // Running, planned or dropped (finished: done, below).
            !e.playthroughs.any(
              (p) => p.involves(person) && p.state != 'finished',
            ) &&
            !state.doneFor(e, person))
          e,
    ];
    return List<MediaEntry>.unmodifiable(rows..sort(mediaCompareTitles));
  }();

  /// Filter-menu counts (design/media.md §3 "Counts").
  late final Map<String, int> counts = () {
    var notOwned = 0, unreleased = 0, chooseMatch = 0, saved = 0;
    final mine = <String>{};
    for (final queue in mediaQueues) {
      for (final row in backlog(queue)) {
        if (row.row.saved) saved++;
        if (row.entry != null) mine.add(row.entry!.id);
        if (row.run != null) {
          for (final m in row.run!.members) {
            mine.add(m.entry.id);
          }
        }
      }
    }
    for (final id in mine) {
      final e = state.entries[id]!;
      if (!e.owns && mediaReleased(e.released, state.today)) notOwned++;
      if (!mediaReleased(e.released, state.today)) unreleased++;
    }
    for (final e in state.visible) {
      if (e.needsMatch || e.linkGone) chooseMatch++;
    }
    return {
      'solo': backlog('Solo').length,
      'together': backlog('Together').length,
      'ongoing': ongoing.length,
      'ownedNotPlanned': ownedNotPlanned.length,
      'notOwned': notOwned,
      'unreleased': unreleased,
      'savedForWatching': saved,
      'chooseMatch': chooseMatch,
      'lists': state.lists.length,
    };
  }();
}

int _byActivity(MediaProgressRow a, MediaProgressRow b) {
  final x = a.activity, y = b.activity;
  if ((x == null) != (y == null)) return x == null ? 1 : -1;
  if (x != null) {
    final c = compareMediaDates(y!, x);
    if (c != 0) return c;
  }
  return _byTitle(a.entry, b.entry);
}

// ---------------------------------------------------------- projection

/// The incremental Media projection. Every operation changes exactly one
/// subject (an entry, list, run, queue, slot, source or setting; an Undo
/// changes its target's subject), and a subject's state is a fold of its own
/// non-retracted operations in canonical order. New operations are applied
/// in place when they are the newest of their subject, and otherwise (an
/// earlier peer clock, or an Undo) only that subject is replayed. Entries and
/// lists depending on a changed subject are rebuilt; runs, queues, slots and
/// indexes are derived anew. The result always equals a fold of the whole set.
/// Merges one subject's notes operations (canonical order) into its text
/// when they are not one chain (design/media.md §2 "Notes").
typedef MediaNotesMerge = String Function(List<MediaRecord> ops);

class MediaProjection {
  MediaProjection({MediaNotesMerge? mergeNotes}) : _mergeNotes = mergeNotes;

  /// Native merge of concurrent notes edits; without it (a reader with no
  /// text library) the newest save's text is shown.
  MediaNotesMerge? _mergeNotes;

  /// Gives a projection built on another isolate (which has no text library)
  /// its native merge: fields whose saves diverged show the merged text from
  /// the next [update] on. [today] as in [update].
  MediaState adoptNotesMerge(MediaNotesMerge? merge, {required String today}) {
    _mergeNotes = merge;
    if (merge == null) return _state;
    final entries = <String>{}, lists = <String>{};
    for (final ops in _notesOps.values) {
      if (!mediaNotesChained(ops)) _mark(ops.last, entries, lists);
    }
    if (entries.isEmpty && lists.isEmpty) return _state;
    _rebuild(entries, lists, today);
    return _state;
  }

  final _bySubject = <String, List<MediaRecord>>{};

  /// Applied notes operations per field ([mediaNotesField]; copy on write:
  /// states keep theirs).
  final _notesOps = <String, List<MediaRecord>>{};
  Map<String, List<MediaRecord>>? _notesSnapshot;
  final _notesMerged = <String, (List<MediaRecord>, String)>{};

  /// Instrumentation: native notes merges.
  int notesMerges = 0;
  final _known = <String, MediaRecord>{};
  final _retracted = <String>{};
  final _entries = <String, _EntryBuilder>{};
  final _lists = <String, _ListBuilder>{};
  final _runs = <String, _RunBuilder>{};
  final _queues = <String, _QueueBuilder>{};
  final _slots = <String, _SlotBuilder>{};
  final _sources = <String, Map<String, Object?>>{};
  final _sourceKeys = <String, String>{};
  final _settings = <String, String?>{};
  final _settingNames = <String, String>{};

  /// Lists whose builders name each entry (any membership state).
  final _memberOf = <String, Set<String>>{};
  final _builtEntries = <String, MediaEntry>{};
  final _builtLists = <String, MediaList>{};

  /// Add-on entries by game, and each add-on's game.
  final _addonChildren = <String, Set<String>>{};
  final _addonParent = <String, String>{};

  /// Canonical position of each applied operation (newest source write wins).
  var _order = 0;
  String _today = '';
  MediaState _state = MediaState.empty();
  MediaState get state => _state;

  /// Instrumentation: subjects replayed and derived rebuilds.
  int replays = 0, rebuiltEntries = 0, rebuiltLists = 0;

  /// Bring the projection up to the admitted set [records] (append-only:
  /// already applied records are recognised by ID).
  MediaState update(Iterable<MediaRecord> records, {required String today}) {
    final fresh = <MediaRecord>[];
    var seen = 0;
    for (final r in records) {
      if (_known.containsKey(r.id)) {
        seen++;
      } else {
        fresh.add(r);
      }
    }
    if (seen != _known.length) {
      // Something applied earlier is not in this admitted set (a staged
      // admission that never published): start over from the set given.
      _reset();
      return update(records, today: today);
    }
    fresh.sort(compareMediaRecords);
    if (fresh.isEmpty && today == _today) return _state;
    final dirtyEntries = <String>{}, dirtyLists = <String>{};
    final replay = <String>{};
    for (final op in fresh) {
      _known[op.id] = op;
      if (op.family == 'media.undo') {
        final target = op.value['retracts'] as String;
        _retracted.add(target);
        final undone = _known[target];
        if (undone != null && undone.family != 'media.undo') {
          replay.add(undone.subject);
        }
        continue;
      }
      final ops = _bySubject[op.subject] ??= [];
      final newest = ops.isEmpty || compareMediaRecords(ops.last, op) < 0;
      if (newest) {
        ops.add(op);
      } else {
        final at = ops.indexWhere((o) => compareMediaRecords(o, op) > 0);
        ops.insert(at, op);
      }
      if (_retracted.contains(op.id)) {
        // It can still say whose a playthrough is that others went on with.
        // Also when a later write has said whose since: replayed, each says its
        // part in order.
        if (!newest && op.family == 'playthrough.edit') replay.add(op.subject);
        continue;
      }
      if (newest && !replay.contains(op.subject) && !_wantsCompany(op)) {
        _apply(op);
      } else {
        replay.add(op.subject);
      }
      _mark(op, dirtyEntries, dirtyLists);
    }
    if (replay.isNotEmpty) {
      // Source-write order must stay canonical across a replay: renumber
      // every applied operation's order by its canonical position.
      _canonicalOrder = null;
    }
    for (final subject in replay) {
      replays++;
      _entries.remove(subject);
      final list = _lists.remove(subject);
      // The replay re-adds the members it still names.
      for (final entry in list?.members.keys ?? const <String>[]) {
        final of = _memberOf[entry];
        if (of != null && of.remove(subject) && of.isEmpty) {
          _memberOf.remove(entry);
        }
      }
      _runs.remove(subject);
      _queues.remove(subject);
      _slots.remove(subject);
      _sources.remove(subject);
      _settings.remove(subject);
      for (final op in _bySubject[subject] ?? const <MediaRecord>[]) {
        if (!mediaNotesFamilies.contains(op.family)) continue;
        if (_notesOps.remove(mediaNotesField(op)) != null) {
          _notesSnapshot = null;
        }
      }
      for (final op in _bySubject[subject] ?? const <MediaRecord>[]) {
        if (!_retracted.contains(op.id)) {
          _apply(op, replaying: true);
        } else if (_wentOn(op) case final company?) {
          _play(
            _entry(op.subject),
            company,
            _orderOf(op, replaying: true),
            op.id,
          );
        }
      }
      for (final op in _bySubject[subject] ?? const <MediaRecord>[]) {
        _mark(op, dirtyEntries, dirtyLists);
      }
    }
    _rebuild(dirtyEntries, dirtyLists, today);
    return _state;
  }

  /// Whose playthrough it was that [op], undone, had begun, when somebody has
  /// gone on with it since (started a plan, finished or dropped it): only the
  /// beginning is taken back, not what they did with it (design/media.md §3
  /// "Undo"). Null: nobody has, or an earlier write says whose it is.
  Map<String, Object?>? _wentOn(MediaRecord op) {
    if (op.family != 'playthrough.edit') return null;
    final made = op.value['playthrough'] as Map;
    if (!made.containsKey('who') || _whoseIs(op.subject, made['id']) != null) {
      return null;
    }
    const company = ['who', 'watchers', 'with'];
    final whose = {
      for (final k in ['id', ...company])
        if (made.containsKey(k)) k: made[k],
    };
    final ops = _bySubject[op.subject]!;
    for (final later in ops.skip(ops.indexOf(op) + 1)) {
      if (later.family != 'playthrough.edit') continue;
      final p = later.value['playthrough'] as Map;
      if (p['id'] != made['id']) continue;
      if (_retracted.contains(later.id)) {
        // Undone too, but whose it was when they went on with it.
        for (final k in company) {
          if (p.containsKey(k)) whose[k] = p[k];
        }
        continue;
      }
      // It says itself whose it is from there on.
      if (p.containsKey('who')) return null;
      if (p['state'] != null) return whose;
    }
    return null;
  }

  Object? _whoseIs(String entry, Object? playthrough) =>
      _entries[entry]?.playthroughs[playthrough]?['who'];

  /// Whether [op] goes on with a playthrough nothing says whose it is: its
  /// beginning was undone before this arrived ([_wentOn]).
  bool _wantsCompany(MediaRecord op) {
    if (op.family != 'playthrough.edit') return false;
    final p = op.value['playthrough'] as Map;
    return !p.containsKey('who') && _whoseIs(op.subject, p['id']) == null;
  }

  /// Builds the marked entries and lists anew, then what derives from them.
  void _rebuild(
    Set<String> dirtyEntries,
    Set<String> dirtyLists,
    String today,
  ) {
    final dayChanged = today != _today;
    _today = today;
    for (final id in dirtyEntries) {
      final b = _entries[id];
      if (b == null || !b.created) {
        _builtEntries.remove(id);
      } else {
        _builtEntries[id] = _buildEntry(b);
        rebuiltEntries++;
      }
      dirtyLists.addAll(_memberOf[id] ?? const {});
      // An add-on shows under its game in the game's lists.
      final parent = b != null && b.created
          ? b.base['addonOf'] as String?
          : null;
      final old = _addonParent[id];
      if (old != parent) {
        if (old != null) {
          _addonChildren[old]?.remove(id);
          dirtyLists.addAll(_memberOf[old] ?? const {});
        }
        if (parent == null) {
          _addonParent.remove(id);
        } else {
          _addonParent[id] = parent;
          (_addonChildren[parent] ??= {}).add(id);
        }
      }
      if (parent != null) dirtyLists.addAll(_memberOf[parent] ?? const {});
    }
    _link(dirtyEntries, dirtyLists);
    // On a new day every list; one whose creation was undone is only in
    // [dirtyLists].
    for (final id in {...dirtyLists, if (dayChanged) ..._lists.keys}) {
      final b = _lists[id];
      if (b == null || b.deleted) {
        _builtLists.remove(id);
      } else {
        _builtLists[id] = _buildList(b);
        rebuiltLists++;
      }
    }
    _state = _derive();
  }

  /// The TMDB show each entry of a show belongs to, and a show's entries.
  final _showOf = <String, String>{};
  final _showEntries = <String, Set<String>>{};

  /// Gives the entries of one show the same watches (the show, its seasons
  /// and its episodes, matched by TMDB path): each keeps what was recorded on
  /// it, and shows what was recorded on any. Only shows an entry of [dirty]
  /// is or was part of are looked at, and only entries whose watches changed
  /// are rebuilt.
  void _link(Set<String> dirty, Set<String> dirtyLists) {
    final shows = <String>{};
    for (final id in dirty) {
      final e = _builtEntries[id];
      final now = e == null || e.deleted ? null : e.place?.show;
      final old = _showOf[id];
      if (old != null) {
        shows.add(old);
        if (old != now) _showEntries[old]!.remove(id);
      }
      if (now == null) {
        _showOf.remove(id);
      } else {
        shows.add(_showOf[id] = now);
        (_showEntries[now] ??= {}).add(id);
      }
    }
    for (final show in shows) {
      final ids = _showEntries[show]!;
      if (ids.isEmpty) {
        _showEntries.remove(show);
        continue;
      }
      final all = <String, bool>{};
      void add(String key, bool value) =>
          all[key] = value && (all[key] ?? true);
      for (final id in ids) {
        final e = _builtEntries[id]!;
        final at = e.place!;
        for (final w in e._ownWatches.entries) {
          add(at.episode == null ? w.key : '${w.key}/${at.episode}', w.value);
        }
        // A finished viewing of an Episode entry is a watch of that episode.
        if (at.episode == null) continue;
        for (final p in e.playthroughs) {
          if (p.state != 'finished') continue;
          final day = isMediaCivilDate(p.finished) ? p.finished : null;
          for (final person in {...p.who, ...p.watchers}) {
            add(mediaWatchKey(person, day, at.episode), true);
          }
        }
      }
      final byEpisode = <String, Map<String, bool>>{};
      for (final w in all.entries) {
        final cut = w.key.lastIndexOf('/');
        (byEpisode[w.key.substring(cut + 1)] ??= {})[w.key.substring(0, cut)] =
            w.value;
      }
      for (final id in ids) {
        final e = _builtEntries[id]!;
        final at = e.place!;
        final Map<String, bool>? linked;
        if (ids.length == 1) {
          linked = null;
        } else if (at.episode != null) {
          linked = byEpisode[at.episode] ?? const {};
        } else if (at.season == null) {
          linked = all;
        } else {
          final prefix = 's${at.season}e';
          linked = {
            for (final w in all.entries)
              if (w.key.startsWith(prefix, w.key.lastIndexOf('/') + 1))
                w.key: w.value,
          };
        }
        if (_sameWatches(linked, e._linked)) continue;
        _builtEntries[id] = _buildEntry(_entries[id]!).._linked = linked;
        if (!dirty.contains(id)) rebuiltEntries++;
        dirtyLists.addAll(_memberOf[id] ?? const {});
      }
    }
  }

  /// Canonical position of each operation, rebuilt lazily after a replay.
  /// Orders are compared only within one subject. A replay renumbers its
  /// subject by canonical position; an operation applied in place is the
  /// newest of its subject, so it gets a number above every one handed out
  /// so far, never its canonical index: that can be below what the subject's
  /// earlier in-place operations got (an offline device's late records),
  /// and the running app would then pick another source than a restart
  /// (review 12-14).
  Map<String, int>? _canonicalOrder;
  int _orderOf(MediaRecord op, {bool replaying = false}) {
    if (_canonicalOrder == null) {
      final all = _known.values.toList()..sort(compareMediaRecords);
      _canonicalOrder = {for (final (i, r) in all.indexed) r.id: i};
      if (_order < all.length) _order = all.length;
    }
    if (!replaying) return _canonicalOrder![op.id] = ++_order;
    return _canonicalOrder![op.id] ??= ++_order;
  }

  void _reset() {
    _bySubject.clear();
    _notesOps.clear();
    _notesSnapshot = null;
    _notesMerged.clear();
    _known.clear();
    _retracted.clear();
    _entries.clear();
    _lists.clear();
    _runs.clear();
    _queues.clear();
    _slots.clear();
    _sources.clear();
    _sourceKeys.clear();
    _settings.clear();
    _settingNames.clear();
    _showOf.clear();
    _showEntries.clear();
    _memberOf.clear();
    _builtEntries.clear();
    _builtLists.clear();
    _addonChildren.clear();
    _addonParent.clear();
    _canonicalOrder = null;
    _order = 0;
    _today = '';
    _state = MediaState.empty();
  }

  void _mark(MediaRecord op, Set<String> entries, Set<String> lists) {
    switch (op.family) {
      case 'list.edit' || 'list.notes':
        lists.add(op.subject);
      case 'queue.edit':
        // A queued entry is never hidden by filter: its lists rebuild.
        for (final r in (op.value['rows'] as List?) ?? const []) {
          final target = (r as Map)['target'];
          if (target is String && _entries.containsKey(target)) {
            entries.add(target);
          }
        }
      case 'run.edit' || 'slot.edit' || 'source.edit' || 'setting.edit':
        break;
      default:
        entries.add(op.subject);
    }
  }

  _EntryBuilder _entry(String id) => _entries[id] ??= _EntryBuilder(id);

  /// The notes field [field]: the newest save's text while the saves form one
  /// chain, else their native merge (cached per operation set).
  String _notesField(String field) {
    final ops = _notesOps[field];
    if (ops == null || ops.isEmpty) return '';
    final last = ops.last.value['text'] as String;
    final merge = _mergeNotes;
    if (merge == null || mediaNotesChained(ops)) return last;
    final cached = _notesMerged[field];
    if (cached != null && identical(cached.$1, ops)) return cached.$2;
    final text = merge(ops);
    notesMerges++;
    _notesMerged[field] = (ops, text);
    return text;
  }

  /// [entry] has a row in some queue (never hidden by filter).
  bool _queued(String entry) => _queues.values.any((q) {
    final r = q.rows[entry];
    return r != null && r['removed'] != true;
  });

  void _apply(MediaRecord op, {bool replaying = false}) {
    final v = op.value;
    switch (op.family) {
      case 'entry.import':
        final e = _entry(op.subject);
        final order = _orderOf(op, replaying: replaying);
        e.created = true;
        _put(e.base, v['values'] as Map);
        e.manualLayer(v['manual'] as Map);
        for (final s in (v['auto'] as Map).entries) {
          e.autoLayer(s.key as String, s.value as Map, order);
        }
        e.addons.addAll(Map<String, String>.from(v['addons'] as Map));
        for (final x in v['owned'] as List) {
          _merge(e.owned, x, op.id);
        }
        for (final x in v['playthroughs'] as List) {
          _play(e, x, order, op.id);
        }
      case 'entry.edit':
        final e = _entry(op.subject);
        if (v['values'] != null) {
          final values = v['values'] as Map;
          if (values.containsKey('title')) e.created = true;
          _put(e.base, values);
        }
        if (v['manual'] != null) e.manualLayer(v['manual'] as Map);
        for (final f in (v['useAuto'] as List? ?? const []).cast<String>()) {
          final parts = f.split('.');
          if (parts.length == 1) {
            e.manual.remove(f);
          } else {
            final keyed = Map<String, Object?>.from(
              (e.manual[parts[0]] as Map?) ?? const {},
            )..remove(parts[1]);
            if (keyed.isEmpty) {
              e.manual.remove(parts[0]);
            } else {
              e.manual[parts[0]] = keyed;
            }
          }
        }
        for (final a in ((v['addons'] as Map?) ?? const {}).entries) {
          if (a.value == null) {
            e.addons.remove(a.key);
          } else {
            e.addons[a.key as String] = a.value as String;
          }
        }
      case 'entry.auto':
        final e = _entry(op.subject);
        final source = v['source'] as String;
        if (v['replace'] == true) e.dropSource(source);
        e.autoLayer(
          source,
          v['auto'] as Map,
          _orderOf(op, replaying: replaying),
        );
      case 'playthrough.edit':
        _play(
          _entry(op.subject),
          v['playthrough'],
          _orderOf(op, replaying: replaying),
          op.id,
        );
      case 'entry.notes' || 'list.notes' || 'playthrough.notes':
        final field = mediaNotesField(op);
        _notesOps[field] = List.unmodifiable([...?_notesOps[field], op]);
        _notesSnapshot = null;
      case 'owned.edit':
        _merge(_entry(op.subject).owned, v['owned'], op.id);
      case 'list.edit':
        final l = _lists[op.subject] ??= _ListBuilder(op.subject);
        final values = v['values'] as Map;
        if (values.containsKey('name')) l.name = values['name'] as String;
        if (values.containsKey('kind')) l.kind = values['kind'] as String;
        if (values.containsKey('owners')) {
          l.owners = List.unmodifiable(values['owners'] as List);
        }
        if (values.containsKey('catalog')) {
          final c = values['catalog'] as Map?;
          l.catalog = c == null ? null : Map<String, Object?>.from(c);
        }
        if (values.containsKey('deleted')) {
          l.deleted = values['deleted'] as bool;
        }
        for (final m in v['members'] as List) {
          final member = m as Map;
          final entry = member['entry'] as String;
          l.firstSeen.putIfAbsent(entry, () => l.firstSeen.length);
          (_memberOf[entry] ??= {}).add(l.id);
          _put(l.members[entry] ??= {}, member, except: 'entry');
        }
      case 'run.edit':
        final r = _runs[op.subject] ??= _RunBuilder(op.subject);
        final values = v['values'] as Map;
        if (values.containsKey('list')) r.list = values['list'] as String;
        if (values.containsKey('person')) r.person = values['person'] as String;
        if (values.containsKey('people')) {
          r.people = (values['people'] as List).cast<String>();
        }
        if (values.containsKey('queue')) r.queue = values['queue'] as String;
        if (values.containsKey('goal')) r.goal = values['goal'] as String?;
        if (values.containsKey('scope')) r.scope = values['scope'] as String;
        if (values.containsKey('since')) r.since = values['since'] as String?;
        if (values.containsKey('deleted')) {
          r.deleted = values['deleted'] as bool;
        }
        for (final m in v['members'] as List) {
          final member = m as Map;
          final entry = member['entry'] as String;
          if (member.containsKey('since')) {
            if (member['since'] case final String d) {
              r.memberSince[entry] = d;
            } else {
              r.memberSince.remove(entry);
            }
          }
          if (member.containsKey('in')) {
            if (member['in'] == null) {
              r.chosen.remove(entry);
            } else {
              r.chosen[entry] = member['in'] as bool;
            }
          }
          if (member.containsKey('last')) {
            if (member['last'] == true) {
              r.last.add(entry);
            } else {
              r.last.remove(entry);
            }
          }
        }
      case 'queue.edit':
        final q = _queues[op.subject] ??= _QueueBuilder(op.subject);
        q.queue = v['queue'] as String;
        q.people = q.queue == 'Together'
            ? (v['people'] as List).cast<String>()
            : [v['person'] as String];
        for (final r in v['rows'] as List) {
          final row = r as Map;
          final target = row['target'] as String;
          _put(q.rows[target] ??= {}, row, except: 'target');
          if (row['removed'] == true) {
            q.removedOn[target] = _dayOf(op.clock);
            if (q.queue == 'Together' && row['position'] != null) {
              q.movedOut[target] = _dayOf(op.clock);
            } else {
              q.movedOut.remove(target);
            }
          }
        }
      case 'slot.edit':
        final s = _slots[op.subject] ??= _SlotBuilder(op.subject);
        final values = v['values'] as Map;
        if (values.containsKey('name')) s.name = values['name'] as String;
        if (values.containsKey('person')) {
          s.person = values['person'] as String?;
        }
        if (values.containsKey('position')) {
          s.position = values['position'] as int;
        }
        if (values.containsKey('candidates')) {
          s.candidates = values['candidates'] as String;
        }
        if (values.containsKey('list')) s.list = values['list'] as String?;
        if (values.containsKey('deleted')) {
          s.deleted = values['deleted'] as bool;
        }
      case 'source.edit':
        _sourceKeys[op.subject] = v['key'] as String;
        (_sources[op.subject] ??= {}).addAll(
          Map<String, Object?>.from(v['values'] as Map),
        );
      case 'setting.edit':
        _settingNames[op.subject] = v['name'] as String;
        _settings[op.subject] = v['value'] as String?;
    }
  }

  MediaEntry _buildEntry(_EntryBuilder b) {
    final e = MediaEntry._(b.id);
    final base = b.base;
    if (base['type'] is String) e.type = base['type'] as String;
    if (base['title'] is String) e.title = base['title'] as String;
    e.partOf = base['partOf'] as String?;
    e.added = base['added'] as String?;
    e.addonOf = base['addonOf'] as String?;
    e.deleted = base['deleted'] == true;
    e.manual.addAll(b.manual);
    e.autoBySource = b.shareAuto();
    e.addonDecisions.addAll(b.addons);
    final plays = <MediaPlaythrough>[];
    for (final p in b.playthroughs.entries) {
      final f = p.value;
      if (f['deleted'] == true || f['state'] is! String) continue;
      final planned = f['state'] == 'planned';
      plays.add(
        MediaPlaythrough._(
          p.key,
          f['state'] as String,
          List.unmodifiable(((f['who'] as List?) ?? const []).cast<String>()),
          List.unmodifiable(
            ((f['watchers'] as List?) ?? const []).cast<String>(),
          ),
          f['with'] as String?,
          f['goal'] as String?,
          planned ? null : f['started'] as String?,
          f['finished'] as String?,
          (f['level'] as String?) ?? 'unknown',
          f['verdict'] as String?,
          f['minutes'] as int?,
          f['platform'] as String?,
          f['platformReason'] as String?,
          Set.unmodifiable(((f['slots'] as List?) ?? const []).cast<String>()),
          b.playOrder[p.key] ?? 0,
          platformIgdb: _pairedIgdb(f),
          notes: _notesField(mediaPlaythroughNotesField(b.id, p.key)),
          plannedOn: planned && (e.type == 'Show' || e.type == 'Season')
              ? _plannedOn(f)
              : null,
        ),
      );
    }
    if (plays.isNotEmpty) {
      plays.sort(_byPlaythroughDate);
      e.written = List.unmodifiable(plays);
      e._saidOrder = Map.unmodifiable(b.saidOrder);
      if (e.type == 'Show' || e.type == 'Season') {
        e._afterDropSaid = {
          for (final p in plays)
            if (p.state == 'dropped')
              for (final people in MediaEntry._afterDropGroups(p.everyone))
                if (MediaEntry._afterDropId(b.id, p.id, people) case final id)
                  if (b.playthroughs[id]?['deleted'] == true)
                    id: null
                  else if (_notesField(mediaPlaythroughNotesField(b.id, id))
                      case final notes when notes.isNotEmpty)
                    id: notes,
        };
      }
    }
    e.notesText = _notesField(b.id);
    if (b.owned.isEmpty) return e;
    e.owned = List.unmodifiable(
      [
        for (final o in b.owned.entries)
          if (o.value['deleted'] != true && o.value['platform'] is String)
            MediaOwned(
              o.key,
              o.value['platform'] as String,
              (o.value['format'] as String?) ?? 'unknown',
              o.value['via'] as String?,
              platformIgdb: _pairedIgdb(o.value),
              person: o.value['person'] as String?,
            ),
      ]..sort((a, b) {
        final c = a.platform.compareTo(b.platform);
        return c != 0 ? c : a.id.compareTo(b.id);
      }),
    );
    return e;
  }

  MediaList _buildList(_ListBuilder l) {
    final byRelease = l.kind != 'Other';
    final shown = <_Keyed>[], excluded = <_Keyed>[], hidden = <_Keyed>[];
    final flagged = <String>{}, refused = <String>{};
    for (final m in l.members.entries) {
      final entry = _builtEntries[m.key];
      if (entry == null || entry.deleted) continue;
      final f = m.value;
      final manualIn = f['in'];
      final automatic = f['auto'] == true;
      if (automatic) flagged.add(m.key);
      if (manualIn == false || f['excluded'] == true) refused.add(m.key);
      if (manualIn == false || (manualIn != true && !automatic)) continue;
      final manual = manualIn == true;
      final released = byRelease ? entry.released : null;
      final keyed = _Keyed(
        MediaMember(
          entry,
          excluded: f['excluded'] == true,
          manualPosition: f['manualPosition'] as int?,
          after: f['after'] as String?,
          automatic: automatic,
          manual: manual,
        ),
        released == null ? null : _releaseKey(released),
        l.firstSeen[m.key] ?? 0,
      );
      if (keyed.member.excluded) {
        excluded.add(keyed);
      } else if (!manual && _filtered(entry)) {
        if (!mediaNeverShownTypes.contains(entry.gameType)) hidden.add(keyed);
      } else {
        shown.add(keyed);
      }
    }
    int compare(_Keyed a, _Keyed b) {
      if (byRelease) {
        final ra = a.release, rb = b.release;
        if ((ra == null) != (rb == null)) return ra == null ? 1 : -1;
        if (ra != null) {
          final c = ra.compareTo(rb!);
          if (c != 0) return c;
        }
      }
      final pa = a.member.manualPosition, pb = b.member.manualPosition;
      if ((pa == null) != (pb == null)) return pa == null ? 1 : -1;
      if (pa != null && pa != pb) return pa.compareTo(pb!);
      final c = a.order.compareTo(b.order);
      return c != 0 ? c : a.member.entry.id.compareTo(b.member.entry.id);
    }

    shown.sort(compare);
    excluded.sort(compare);
    hidden.sort(compare);
    final ordered = _anchored([for (final k in shown) k.member]);
    // Included add-ons follow their game, in release order. One that is a
    // member of its own (an entry older than its game's add-ons) keeps that
    // place and isn't listed twice.
    final placedIds = {
      for (final k in [...shown, ...excluded]) k.member.entry.id,
    };
    final withAddons = <MediaMember>[];
    for (final m in ordered) {
      withAddons.add(m);
      final addons = <MediaEntry>[
        for (final id in _addonChildren[m.entry.id] ?? const <String>{})
          ?_builtEntries[id],
      ];
      final included = [
        for (final a in addons)
          if (!a.deleted &&
              !placedIds.contains(a.id) &&
              m.entry.addonDecisions[a.ids['igdb'] ?? a.id] == 'included')
            a,
      ]..sort(_byRelease);
      for (final a in included) {
        withAddons.add(MediaMember(a, addon: true));
      }
    }
    return MediaList._(
      l.id,
      l.name,
      l.kind,
      _notesField(l.id),
      l.owners,
      l.catalog,
      List.unmodifiable(withAddons),
      List.unmodifiable([for (final k in excluded) k.member]),
      List.unmodifiable([for (final k in hidden) k.member]),
      automatic: Set.unmodifiable(flagged),
      refused: Set.unmodifiable(refused),
      placed: List.unmodifiable([for (final k in shown) k.member]),
    );
  }

  /// Hidden by filter: old and rarely rated, or a type never shown. Only
  /// for catalogue-filled members nobody has played.
  bool _filtered(MediaEntry e) {
    // Never hide what a person added or touched.
    if (e.personal || _queued(e.id)) return false;
    if (mediaNeverShownTypes.contains(e.gameType)) return true;
    final released = e.released;
    if (released == null || !mediaReleased(released, _today)) return false;
    return mediaDaysSince(released, _today) > mediaHiddenAgeDays &&
        (e.igdbRatings ?? 0) < mediaHiddenRatings;
  }

  MediaState _derive() {
    final lists = _builtLists.values.toList()
      ..sort((a, b) {
        final n = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        return n != 0 ? n : a.id.compareTo(b.id);
      });
    final byId = {for (final l in lists) l.id: l};
    final listsOf = <String, List<MediaList>>{};
    for (final l in lists) {
      for (final m in [...l.members, ...l.excluded, ...l.hidden]) {
        (listsOf[m.entry.id] ??= []).add(l);
      }
    }
    final runs = <MediaRun>[];
    for (final r in _runs.values) {
      final list = byId[r.list];
      // A Solo run is its person's; a Together run its queue's people.
      final people = r.queue == 'Together'
          ? r.people ?? [?r.person]
          : [?r.person];
      if (r.deleted || list == null || people.isEmpty || r.queue == null) {
        continue;
      }
      final members = [
        for (final m in list.members)
          if (r.scope == 'chosen'
              ? r.chosen[m.entry.id] == true ||
                    (m.addon &&
                        r.chosen[m.entry.addonOf] == true &&
                        r.chosen[m.entry.id] != false)
              : m.addon && r.chosen[m.entry.addonOf] == false
              // Left out with its game, unless it was asked for by itself.
              ? r.chosen[m.entry.id] == true
              : r.chosen[m.entry.id] != false)
            m,
      ];
      runs.add(
        MediaRun._(
          r.id,
          list,
          List.unmodifiable(people),
          r.queue!,
          r.goal,
          r.scope,
          List.unmodifiable(members),
          Map.unmodifiable(r.chosen),
          Set.unmodifiable(r.last),
          since: r.since,
          memberSince: Map.unmodifiable(r.memberSince),
        ),
      );
    }
    runs.sort((a, b) => a.id.compareTo(b.id));
    final queues = <String, MediaQueue>{};
    for (final q in _queues.values) {
      final rows =
          <MediaQueueRow>[
            for (final r in q.rows.entries)
              if (r.value['removed'] != true && r.value['kind'] is String)
                MediaQueueRow(
                  r.key,
                  r.value['kind'] as String,
                  (r.value['position'] as int?) ?? 0,
                  r.value['saved'] == true,
                  since: r.value['since'] as String?,
                ),
          ]..sort((a, b) {
            final c = a.position.compareTo(b.position);
            return c != 0 ? c : a.target.compareTo(b.target);
          });
      queues[q.id] = MediaQueue._(
        q.id,
        List.unmodifiable(q.people),
        q.queue,
        List.unmodifiable(rows),
        {
          for (final r in q.rows.entries)
            if (r.value['removed'] == true) r.key,
        },
        {
          for (final m in q.movedOut.entries)
            if (q.rows[m.key]?['removed'] == true) m.key: m.value,
        },
        {
          for (final m in q.removedOn.entries)
            if (q.rows[m.key]?['removed'] == true) m.key: m.value,
        },
      );
    }
    final slots =
        [
          for (final s in _slots.values)
            if (!s.deleted)
              MediaSlot._(
                s.id,
                s.name,
                s.person,
                s.position,
                s.candidates,
                s.candidates == 'series' ? s.list : null,
              ),
        ]..sort((a, b) {
          final p = (a.person ?? '').compareTo(b.person ?? '');
          if (p != 0) return p;
          final c = a.position.compareTo(b.position);
          if (c != 0) return c;
          final n = a.name.compareTo(b.name);
          return n != 0 ? n : a.id.compareTo(b.id);
        });
    final sources = <String, MediaSource>{};
    for (final s in _sources.entries) {
      if (s.value['deleted'] == true) continue;
      final key = _sourceKeys[s.key]!;
      sources[key] = MediaSource._(key, s.value);
    }
    final settings = <String, String>{
      for (final s in _settings.entries)
        if (s.value != null) _settingNames[s.key]!: s.value!,
    };
    final addonsOf = <String, List<MediaEntry>>{};
    for (final e in _builtEntries.values) {
      if (e.addonOf != null && !e.deleted) {
        (addonsOf[e.addonOf!] ??= []).add(e);
      }
    }
    return MediaState._(
      Map.unmodifiable(_builtEntries),
      List.unmodifiable(lists),
      List.unmodifiable(runs),
      Map.unmodifiable(queues),
      List.unmodifiable(slots),
      Map.unmodifiable(sources),
      Map.unmodifiable(settings),
      Map<String, List<MediaList>>.unmodifiable({
        for (final e in listsOf.entries)
          e.key: List<MediaList>.unmodifiable(e.value),
      }),
      Map<String, List<MediaEntry>>.unmodifiable({
        for (final e in addonsOf.entries)
          e.key: List<MediaEntry>.unmodifiable(e.value..sort(_byRelease)),
      }),
      _known.length,
      _today.isEmpty ? '0000-01-01' : _today,
      _notesSnapshot ??= Map.unmodifiable(_notesOps),
    );
  }
}

class _Keyed {
  _Keyed(this.member, this.release, this.order);
  final MediaMember member;
  final String? release;
  final int order;
}

/// Applies `after` anchors: a member with an anchor among [members] (or
/// `start`) follows it directly, in base order among siblings; members in an
/// anchor cycle keep their base order at the end.
List<MediaMember> _anchored(
  List<MediaMember> members, {
  Map<String, String> after = const {},
}) {
  if (after.isEmpty && !members.any((m) => m.after != null)) return members;
  final ids = {for (final m in members) m.entry.id};
  final children = <String, List<MediaMember>>{};
  final roots = <MediaMember>[];
  for (final m in members) {
    final a = after[m.entry.id] ?? m.after;
    if (a != null && (a == 'start' || ids.contains(a))) {
      (children[a] ??= []).add(m);
    } else {
      roots.add(m);
    }
  }
  final out = <MediaMember>[];
  final placed = <String>{};
  void emit(MediaMember m) {
    if (!placed.add(m.entry.id)) return;
    out.add(m);
    for (final c in children[m.entry.id] ?? const <MediaMember>[]) {
      emit(c);
    }
  }

  for (final c in children['start'] ?? const <MediaMember>[]) {
    emit(c);
  }
  for (final r in roots) {
    emit(r);
  }
  for (final m in members) {
    if (!placed.contains(m.entry.id)) {
      placed.add(m.entry.id);
      out.add(m);
    }
  }
  return out;
}

bool _sameWatches(Map<String, bool>? a, Map<String, bool>? b) {
  if (a == null || b == null) return a == null && b == null;
  return a.length == b.length && a.keys.every((k) => a[k] == b[k]);
}

/// JSON output independent of the order writes arrived in.
Object? _sortedKeys(Object? value) => value is Map
    ? {
        for (final k in (value.keys.cast<String>().toList()..sort()))
          k: _sortedKeys(value[k]),
      }
    : value is List
    ? [for (final v in value) _sortedKeys(v)]
    : value;

/// A–Z by title ignoring a leading "The" (Owned, unplanned).
int mediaCompareTitles(MediaEntry a, MediaEntry b) {
  String key(String t) {
    final l = t.trim().toLowerCase();
    return l.startsWith('the ') ? l.substring(4) : l;
  }

  final c = key(a.title).compareTo(key(b.title));
  return c != 0 ? c : a.id.compareTo(b.id);
}

int _byTitle(MediaEntry a, MediaEntry b) {
  final c = a.title.toLowerCase().compareTo(b.title.toLowerCase());
  return c != 0 ? c : a.id.compareTo(b.id);
}

int _byRelease(MediaEntry a, MediaEntry b) {
  final ra = a.released, rb = b.released;
  if ((ra == null) != (rb == null)) return ra == null ? 1 : -1;
  if (ra != null) {
    final c = compareMediaDates(ra, rb!);
    if (c != 0) return c;
  }
  return _byTitle(a, b);
}

/// Oldest first by start (else finish); unknown dates first; planned and
/// active goes last. A year (or month) sorts before the days in it.
int _byPlaythroughDate(MediaPlaythrough a, MediaPlaythrough b) {
  int rank(MediaPlaythrough p) => switch (p.state) {
    'planned' => 2,
    'inProgress' || 'ongoing' => 1,
    _ => 0,
  };
  final r = rank(a).compareTo(rank(b));
  if (r != 0) return r;
  final sa = a.started ?? a.finished, sb = b.started ?? b.finished;
  final da = sa == null ? '' : _releaseKey(sa),
      db = sb == null ? '' : _releaseKey(sb);
  final c = da.compareTo(db);
  if (c != 0) return c;
  final o = a.order.compareTo(b.order);
  return o != 0 ? o : a.id.compareTo(b.id);
}

/// Who a run is with, one wording everywhere (In progress headings, the
/// entry page, the Start and Plan a replay choosers, the CLI): the verb on
/// each side so two runs with the same person can't read alike.
/// [others] are the other people's names (household, then outside).
///
/// [watch]: for films and shows (rc.8, approved proposal 2026-12-14),
/// where watching together is symmetric: Just me and With X.
String mediaCompanyLabel(
  MediaCompany company,
  List<String> others, {
  bool watch = false,
}) {
  final names = mediaNames(others);
  if (watch && company == MediaCompany.solo) return 'Just me';
  if (watch && company == MediaCompany.together && names.isNotEmpty) {
    return 'With $names';
  }
  return switch (company) {
    MediaCompany.solo => 'Solo',
    MediaCompany.together =>
      names.isEmpty ? 'Together' : 'Together with $names',
    MediaCompany.watched =>
      'I play, $names ${others.length > 1 ? 'watch' : 'watches'}',
    MediaCompany.watching =>
      '$names ${others.length > 1 ? 'play' : 'plays'}, I watch',
  };
}

/// `Dana`, `Dana and Sam`, `Dana, Sam and Lou`.
String mediaNames(List<String> names) => switch (names.length) {
  0 => '',
  1 => names.single,
  _ => '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}',
};

/// Notes saves form one chain from the empty field: each names the previous
/// one (canonical order) as `after`, so each author saw every earlier save
/// and the newest text is the field.
bool mediaNotesChained(List<MediaRecord> ops) {
  for (var i = 0; i < ops.length; i++) {
    final after = ops[i].value['after'];
    if (i == 0) {
      if (after != null) return false;
      continue;
    }
    if (after == ops[i - 1].id) continue;
    return false;
  }
  return true;
}
