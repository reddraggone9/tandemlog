/// When the catalogue fetches and what it writes (design/media.md "In-app
/// catalogue"). The store gives a [CatalogSnapshot]; [CatalogRefresh] finds
/// what is due, fetches in batches and hands real changes to a
/// [CatalogWriter], which appends them as automatic, non-undoable actions
/// with source `igdb`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../media_record.dart' show mediaCatalogEntryId;
import 'catalog_facts.dart';
import 'catalog_game.dart';
import 'catalog_http.dart';
import 'catalog_rules.dart';
import 'catalog_service.dart';
import 'catalog_slices.dart';

/// Unreleased and recent games, and followed lists, are checked this often.
const catalogRecheck = Duration(days: 7);

/// A game counts as recent this long after release.
const catalogRecentDays = 365;

/// Entry id of a game a fill creates: derived from its IGDB id, so two
/// devices filling the same series create the same entry.
String catalogEntryId(int igdbId) => mediaCatalogEntryId('igdb', '$igdbId');

/// What the catalogue needs to know about one entry.
class CatalogEntryView {
  const CatalogEntryView({
    required this.id,
    required this.title,
    this.type = 'Game',
    this.addonOf,
    this.deleted = false,
    this.link,
    this.year,
    this.auto = const {},
    this.personal = false,
    this.queued = false,
    this.tmdbLink,
    this.tmdbAuto = const {},
  });
  final String id, title;

  /// Entry type (Game, Show, Movie…).
  final String type;

  /// The entry this one is an add-on of.
  final String? addonOf;
  final bool deleted;
  bool get isGame => type == 'Game';

  /// Displayed TMDB link (`tv:ID` / `movie:ID`) and the `tmdb` source's
  /// automatic values (shows and films).
  final String? tmdbLink;
  final Map<String, Object?> tmdbAuto;

  /// Displayed IGDB link (manual beats automatic).
  final int? link;

  /// Displayed release year, a matching hint.
  final int? year;

  /// The automatic layer (only catalogue-owned fields are read).
  final Map<String, Object?> auto;

  /// The person has done something with it (playthrough, note, owned copy,
  /// manual value): never hidden by filter.
  final bool personal;

  /// It has a row in a backlog: a phone game that is gone stays for it.
  /// Nothing else follows from it, so a crossover or a remaster in a backlog
  /// doesn't enter lists it has no place in.
  final bool queued;

  bool get fillCreated => link != null && id == catalogEntryId(link!);
  bool get choosingMatch => auto['matches'] is List;
}

/// What the catalogue needs to know about one list.
class CatalogListView {
  const CatalogListView({
    required this.id,
    required this.name,
    required this.kind,
    this.deleted = false,
    this.source,
    this.autoMembers = const {},
    this.manualMembers = const {},
    this.refused = const {},
  });
  final String id, name;

  /// Null for an Other list (never filled).
  final CatalogListKind? kind;
  final bool deleted;

  /// Automatic catalogue source (null until resolved).
  final CatalogListSource? source;

  /// Entries the catalogue filled in (the store orders them by release
  /// and files old, rarely rated ones under "Hidden by filter").
  final Set<String> autoMembers;

  /// Entries the person added (never hidden).
  final Set<String> manualMembers;

  /// Entries the person removed from the list or doesn't count in it.
  final Set<String> refused;
}

class CatalogSnapshot {
  CatalogSnapshot({required this.entries, this.lists = const []});
  final List<CatalogEntryView> entries;
  final List<CatalogListView> lists;
  Map<String, CatalogEntryView>? _byId;
  Map<String, CatalogEntryView> get byId =>
      _byId ??= {for (final e in entries) e.id: e};

  /// Makes [byId] in short pieces, for a pass that runs beside the UI.
  Future<void> index() async {
    if (_byId != null) return;
    final slice = CatalogSlices();
    final out = <String, CatalogEntryView>{};
    for (final e in entries) {
      out[e.id] = e;
      if (slice.over) await slice.rest();
    }
    _byId ??= out;
  }
}

/// One write the catalogue wants. All of a pass's changes go to
/// [CatalogWriter.apply] together.
sealed class CatalogChange {
  const CatalogChange();
  String get subject;
}

/// Set and clear catalogue-owned automatic fields of an entry.
class CatalogEntryAuto extends CatalogChange {
  const CatalogEntryAuto(
    this.entryId,
    this.set,
    this.remove, {
    this.source = catalogSourceId,
  });
  final String entryId;

  /// `igdb` or `tmdb`.
  final String source;
  final Map<String, Object?> set;
  final Set<String> remove;
  @override
  String get subject => entryId;
}

/// A game a list fill adds that has no entry yet (id from
/// [catalogEntryId]; type Game; title from IGDB).
class CatalogEntryCreate extends CatalogChange {
  const CatalogEntryCreate(this.entryId, this.title, this.auto);
  final String entryId, title;
  final Map<String, Object?> auto;
  @override
  String get subject => entryId;
}

/// A list's automatic part: its catalogue [source] (when newly resolved)
/// and the entries the catalogue [add]s to or [drop]s from its automatic
/// members. The person's own additions and exclusions are untouched.
class CatalogListAuto extends CatalogChange {
  const CatalogListAuto(
    this.listId, {
    this.source,
    this.add = const [],
    this.drop = const [],
  });
  final String listId;
  final CatalogListSource? source;
  final List<String> add, drop;
  @override
  String get subject => listId;
}

/// Appends catalogue changes as automatic actions (source `igdb`, not on
/// the Undo stack, collapsed in Activity). Implemented by the store.
abstract interface class CatalogWriter {
  Future<void> apply(List<CatalogChange> changes);
}

/// Per-device memory of what was checked when. Private profile, never
/// synced: checking without a change writes nothing to the history.
abstract interface class CatalogLedger {
  DateTime? checked(String key);
  void mark(String key, DateTime at);
  Future<void> save();
}

class MemoryCatalogLedger implements CatalogLedger {
  final Map<String, DateTime> times = {};
  @override
  DateTime? checked(String key) => times[key];
  @override
  void mark(String key, DateTime at) => times[key] = at;
  @override
  Future<void> save() async {}
}

/// JSON file in the device's private profile.
class FileCatalogLedger implements CatalogLedger {
  FileCatalogLedger(this.file);
  final File file;
  Map<String, DateTime>? _times;

  Map<String, DateTime> get _map {
    if (_times != null) return _times!;
    final out = <String, DateTime>{};
    try {
      final j = jsonDecode(file.readAsStringSync());
      if (j is Map) {
        j.forEach((k, v) {
          final t = v is String ? DateTime.tryParse(v) : null;
          if (k is String && t != null) out[k] = t;
        });
      }
    } on Object {
      // Missing or damaged: everything is simply due again.
    }
    return _times = out;
  }

  @override
  DateTime? checked(String key) => _map[key];
  @override
  void mark(String key, DateTime at) => _map[key] = at.toUtc();
  @override
  Future<void> save() async {
    final tmp = File('${file.path}.tmp');
    await file.parent.create(recursive: true);
    await tmp.writeAsString(
      jsonEncode({
        for (final e in _map.entries) e.key: e.value.toIso8601String(),
      }),
      flush: true,
    );
    await tmp.rename(file.path);
  }
}

class CatalogRefreshResult {
  int requests = 0;
  int matched = 0, chooseMatch = 0, unmatched = 0;

  /// Links the catalogue says no longer exist (flagged, rc.8).
  int gone = 0;
  int filled = 0, created = 0, listsChanged = 0;
  bool offline = false, keyRejected = false, stopped = false;

  /// Entries linked to the same catalogue game (merge candidates).
  final List<List<String>> duplicates = [];
  final List<CatalogChange> changes = [];
  bool get wroteSomething => changes.isNotEmpty;

  Map<String, Object?> toJson() => {
    'requests': requests,
    'matched': matched,
    'chooseMatch': chooseMatch,
    'unmatched': unmatched,
    if (gone > 0) 'gone': gone,
    'filled': filled,
    'created': created,
    'listsChanged': listsChanged,
    'changes': changes.length,
    if (duplicates.isNotEmpty) 'duplicates': duplicates,
    if (offline) 'offline': true,
    if (keyRejected) 'keyRejected': true,
    if (stopped) 'stopped': true,
  };
}

/// What a refresh may do.
class CatalogScope {
  const CatalogScope({
    this.match = true,
    this.fill = true,
    this.lists = true,
    this.force = false,
    this.entries,
    this.listIds,
  });

  /// Due work only, everything (the scheduler's pass).
  static const due = CatalogScope();
  final bool match, fill, lists;

  /// Ignore the ledger (CLI `--force`, a relink).
  final bool force;

  /// Limit to these entries / lists (null = all).
  final Set<String>? entries, listIds;
}

/// One catalogue pass over a snapshot (IGDB games, TMDB shows and films).
abstract interface class CatalogPass {
  Future<CatalogRefreshResult> run(
    CatalogSnapshot snap, {
    CatalogScope scope,
    bool Function()? keepGoing,
  });
}

/// Runs several passes in turn on fresh snapshots (each pass sees what the
/// previous one wrote); stops after one goes offline or is stopped.
class CatalogPasses implements CatalogPass {
  CatalogPasses(this.passes, this.snapshot);
  final List<CatalogPass> passes;
  final CatalogSnapshot Function() snapshot;

  @override
  Future<CatalogRefreshResult> run(
    CatalogSnapshot snap, {
    CatalogScope scope = CatalogScope.due,
    bool Function()? keepGoing,
  }) async {
    final total = CatalogRefreshResult();
    for (var i = 0; i < passes.length; i++) {
      final r = await passes[i].run(
        i == 0 ? snap : snapshot(),
        scope: scope,
        keepGoing: keepGoing,
      );
      total
        ..requests += r.requests
        ..matched += r.matched
        ..chooseMatch += r.chooseMatch
        ..unmatched += r.unmatched
        ..gone += r.gone
        ..filled += r.filled
        ..created += r.created
        ..listsChanged += r.listsChanged
        ..offline = total.offline || r.offline
        ..keyRejected = total.keyRejected || r.keyRejected
        ..stopped = total.stopped || r.stopped;
      total.duplicates.addAll(r.duplicates);
      total.changes.addAll(r.changes);
      if (r.offline || r.stopped) break;
    }
    return total;
  }
}

/// One pass: match unlinked games, fill due linked ones, update followed
/// lists. Writes after each phase so an interrupted pass keeps its work.
class CatalogRefresh implements CatalogPass {
  CatalogRefresh(
    this.service,
    this.ledger,
    this.writer, {
    DateTime Function()? now,
    this.maxRequests = 600,
    this.dryRun = false,
  }) : _now = now ?? DateTime.now;

  final CatalogService service;
  final CatalogLedger ledger;
  final CatalogWriter writer;
  final DateTime Function() _now;

  /// Stop starting new work past this many requests (a pass is ~6 for a
  /// whole library fill once linked; matching is ~1 per unknown title).
  final int maxRequests;

  /// Compute and report the changes; write nothing, mark nothing.
  final bool dryRun;

  bool _due(String key, Duration every, {bool force = false}) {
    if (force) return true;
    final t = ledger.checked(key);
    return t == null || _now().difference(t) >= every;
  }

  void _mark(String key) {
    if (!dryRun) ledger.mark(key, _now());
  }

  @override
  Future<CatalogRefreshResult> run(
    CatalogSnapshot snap, {
    CatalogScope scope = CatalogScope.due,
    bool Function()? keepGoing,
  }) async {
    final result = CatalogRefreshResult();
    _newLinks.clear();
    final start = service.igdb.requests;
    bool go() {
      // Stopped stays stopped: Media reopening halfway must not make a
      // list that was only partly read count as the whole one.
      if (result.stopped) return false;
      final ok =
          (keepGoing == null || keepGoing()) &&
          service.igdb.requests - start < maxRequests;
      if (!ok) result.stopped = true;
      return ok;
    }

    try {
      await snap.index();
      if (scope.match) await _matchPhase(snap, scope, result, go);
      if (scope.fill && go()) await _fillPhase(snap, scope, result, go);
      if (scope.lists && go()) await _listPhase(snap, scope, result, go);
    } on CatalogOffline {
      result.offline = true;
    } on CatalogKeyRejected {
      result.keyRejected = true;
    } on CatalogNoKey {
      result.keyRejected = true;
    } finally {
      result.requests = service.igdb.requests - start;
      if (!dryRun) await ledger.save();
    }
    return result;
  }

  Iterable<CatalogEntryView> _games(CatalogSnapshot snap, CatalogScope scope) =>
      snap.entries.where(
        (e) =>
            e.isGame &&
            !e.deleted &&
            (scope.entries == null || scope.entries!.contains(e.id)),
      );

  Future<void> _emit(
    List<CatalogChange> changes,
    CatalogRefreshResult r,
  ) async {
    if (changes.isEmpty) return;
    r.changes.addAll(changes);
    if (!dryRun) await writer.apply(changes);
  }

  // Unlinked games: exact single match links itself; ambiguous → Choose
  // match; none → retried weekly.
  Future<void> _matchPhase(
    CatalogSnapshot snap,
    CatalogScope scope,
    CatalogRefreshResult r,
    bool Function() go,
  ) async {
    final due = <CatalogEntryView>[], addons = <CatalogEntryView>[];
    for (final e in _games(snap, scope)) {
      if (e.link == null &&
          !e.choosingMatch &&
          _due('match:${e.id}', catalogRecheck, force: scope.force)) {
        (e.addonOf == null ? due : addons).add(e);
      }
    }
    if (due.isEmpty && addons.isEmpty) return;
    final matches = due.isEmpty
        ? const <String, CatalogMatch>{}
        : await service.matchMany([
            for (final e in due) (title: e.title, year: e.year),
          ], keepGoing: go);
    final changes = <CatalogChange>[];
    // An add-on's bare name ("Cold Storage") is a game's too: it links only
    // to what the catalogue files under its own game. An add-on of a game
    // without a link waits for that.
    final asked = [
      for (final e in addons)
        if (snap.byId[e.addonOf] case final game? when game.link != null)
          (id: e.id, title: e.title, game: game.title, parent: game.link!),
    ];
    if (asked.isNotEmpty && go()) {
      final found = await service.matchAddons(asked, keepGoing: go);
      for (final a in asked) {
        if (!found.containsKey(a.id)) continue;
        _mark('match:${a.id}');
        if (found[a.id] case final link?) {
          r.matched++;
          changes.add(
            CatalogEntryAuto(a.id, {
              'ids': {'igdb': '$link'},
            }, {}),
          );
        } else {
          r.unmatched++;
        }
      }
    }
    for (final e in due) {
      final m = matches[e.title];
      if (m == null) continue;
      _mark('match:${e.id}');
      if (m.isConfident) {
        r.matched++;
        changes.add(
          CatalogEntryAuto(e.id, {
            'ids': {'igdb': '${m.game!.id}'},
          }, {}),
        );
      } else if (m.isAmbiguous) {
        r.chooseMatch++;
        changes.add(
          CatalogEntryAuto(e.id, {
            'matches': [
              for (final g in m.candidates.take(8)) CatalogRef(g).match(),
            ],
          }, {}),
        );
      } else {
        r.unmatched++;
      }
    }
    await _emit(changes, r);
    // Newly linked entries are filled in this same pass.
    for (final c in changes) {
      if (c is CatalogEntryAuto && c.set['ids'] is Map) {
        final id = int.parse((c.set['ids'] as Map)['igdb'] as String);
        _newLinks[c.entryId] = id;
      }
    }
  }

  final Map<String, int> _newLinks = {};

  bool _recent(Map<String, Object?> auto) {
    final released = auto['released'];
    if (released is! String) return true; // unknown date: keep checking
    final y = int.tryParse(released.split('-').first);
    if (y == null) return true;
    final parts = released.split('-');
    final m = parts.length > 1 ? int.tryParse(parts[1]) : null;
    final d = parts.length > 2 ? int.tryParse(parts[2]) : null;
    final date = CatalogDate(y, m, d);
    return _now().difference(date.earliest).inDays <= catalogRecentDays;
  }

  // Linked games: first fill (or relink) now; unreleased/recent weekly.
  Future<void> _fillPhase(
    CatalogSnapshot snap,
    CatalogScope scope,
    CatalogRefreshResult r,
    bool Function() go,
  ) async {
    final due = <String, int>{};
    final slice = CatalogSlices();
    for (final e in _games(snap, scope)) {
      if (slice.over) await slice.rest();
      final link = _newLinks[e.id] ?? e.link;
      if (link == null) continue;
      final filledFor = e.auto['ids'] is Map
          ? (e.auto['ids'] as Map)['igdb']
          : null;
      final filled = filledFor == '$link' && e.auto.containsKey('gameType');
      final key = 'fill:${e.id}:$link';
      // A new link fills now (the key names the link); one the catalogue
      // didn't return is tried again weekly, like a recent game, not on
      // every pass (review 12-14).
      if (scope.force ||
          ((!filled || _recent(e.auto)) && _due(key, catalogRecheck))) {
        due[e.id] = link;
      }
    }
    if (due.isEmpty) return;
    final facts = await service.facts(due.values, keepGoing: go);
    // A stopped pass may not have asked for every link: only a finished one
    // knows a missing link is missing.
    final complete = go();
    final changes = <CatalogChange>[];
    for (final MapEntry(key: id, value: link) in due.entries) {
      final f = facts[link];
      if (f != null || complete) _mark('fill:$id:$link');
      if (f == null) continue;
      final current = snap.byId[id]?.auto ?? const {};
      final diff = catalogAutoDiff(current, f.toAuto());
      if (diff.isEmpty) continue;
      r.filled++;
      changes.add(CatalogEntryAuto(id, diff.set, diff.remove));
    }
    await _emit(changes, r);
  }

  /// The games (and the originals of versions) the person has an entry of
  /// their own for, or did something with: the same for every list, so once
  /// a pass. Telling a filled-in entry takes a hash of its ID, for thousands
  /// of entries: in short slices, because frames wait for this (request
  /// 2026-12-22: a list dropped frames while its first pass ran). `linked`
  /// leaves out the originals.
  Future<({Set<int> own, Set<int> linked})> _ownLinks(
    CatalogSnapshot snap,
    Map<int, int> versionOf,
  ) async {
    final own = <int>{}, linked = <int>{};
    final slice = CatalogSlices();
    for (final e in snap.entries) {
      final link = _newLinks[e.id] ?? e.link;
      if (link == null || e.deleted) continue;
      if (e.personal || !e.fillCreated) {
        own
          ..add(versionOf[link] ?? link)
          ..add(link);
        linked.add(link);
      }
      if (e.queued) linked.add(link);
      if (slice.over) await slice.rest();
    }
    return (own: own, linked: linked);
  }

  // Series/Developer lists: resolve the source by name once, then the
  // membership weekly.
  Future<void> _listPhase(
    CatalogSnapshot snap,
    CatalogScope scope,
    CatalogRefreshResult r,
    bool Function() go,
  ) async {
    // Entries by displayed link; a hand-added entry beats a fill-created one.
    final byLink = <int, List<CatalogEntryView>>{};
    // Games someone deleted an entry for: hand-added, imported or
    // catalogue-made alike, a deletion stays (media.md §10).
    final deletedLinks = <int>{};
    final slice = CatalogSlices();
    for (final e in snap.entries) {
      if (slice.over) await slice.rest();
      final link = _newLinks[e.id] ?? e.link;
      if (link == null) continue;
      if (e.deleted) {
        deletedLinks.add(link);
        continue;
      }
      byLink.putIfAbsent(link, () => []).add(e);
    }
    // Deleting one of two entries for a game turns nothing down.
    deletedLinks.removeWhere(byLink.containsKey);
    for (final group in byLink.values) {
      if (group.length > 1) {
        // Hand-added first, then by ID: every device picks the same entry
        // whatever order its entries arrived in (review 12-14: the member
        // flipped between two devices every week).
        group.sort((a, b) {
          final c = (a.fillCreated ? 1 : 0) - (b.fillCreated ? 1 : 0);
          return c != 0 ? c : a.id.compareTo(b.id);
        });
        r.duplicates.add([for (final e in group) e.id]);
      }
    }
    // Versions an entry links to count as their original.
    final versionOf = <int, int>{};
    for (final e in snap.entries) {
      if (slice.over) await slice.rest();
      final versions = e.auto['versions'];
      final link = e.link;
      if (versions is! List || link == null) continue;
      for (final v in versions) {
        final id = v is Map ? int.tryParse('${v['igdb']}') : null;
        if (id != null) versionOf[id] = link;
      }
    }

    ({Set<int> own, Set<int> linked})? ownAnywhere;
    for (final list in snap.lists) {
      if (!go()) return;
      if (list.deleted || list.kind == null) continue;
      if (scope.listIds != null && !scope.listIds!.contains(list.id)) continue;
      // IGDB is a games catalogue. A list mixing media (a franchise with
      // its films, shows and books) keeps following it for its games; the
      // other members are the person's and are never added or dropped
      // here. A list of only films or shows (a film series) is not followed:
      // IGDB would fill it with games that don't belong.
      bool isOther(String id) {
        final e = snap.byId[id];
        return e != null && !e.deleted && !e.isGame;
      }

      bool isGame(String id) {
        final e = snap.byId[id];
        return e != null && !e.deleted && e.isGame;
      }

      final all = {...list.autoMembers, ...list.manualMembers};
      var source = list.source;
      CatalogListSource? resolved;
      if (all.any(isOther) && !all.any(isGame)) continue;
      if (source == null) {
        final key = 'resolve:${list.id}:${catalogNorm(list.name)}';
        if (!_due(key, const Duration(days: 30), force: scope.force)) continue;
        resolved = await service.resolveList(list.name, list.kind!);
        _mark(key);
        if (resolved == null) continue;
        source = resolved;
      } else if (!_due('list:${list.id}', catalogRecheck, force: scope.force)) {
        continue;
      }
      // Never hidden: what the person added or did something with.
      final mine = ownAnywhere ??= await _ownLinks(snap, versionOf);
      final own = {...mine.own}, linked = {...mine.linked};
      for (final id in list.manualMembers) {
        final e = snap.byId[id];
        if (e == null || e.deleted) continue;
        final link = _newLinks[e.id] ?? e.link;
        if (link == null) continue;
        own.addAll([versionOf[link] ?? link, link]);
        linked.add(link);
      }
      final members = await service.listMembers(
        source,
        own: own,
        linked: linked,
        keepGoing: go,
      );
      if (!go()) return;
      _mark('list:${list.id}');
      // An entry linked to a re-release (remaster, port, edition: the
      // app's version rule, [CatalogGame.versionOf]) stands for its
      // original when nobody has an entry for the original: the list
      // reuses it there instead of creating the original beside it.
      // A phone game that is gone has no place to stand at: its edition does.
      final inSource = {
        for (final m in members)
          if (!m.gone) m.game.id,
      };
      final countsAs = <int, int>{};
      // The game each edition belongs to, gone ones included.
      final editionOf = <int, int>{};
      final given = {for (final m in members) m.game.id};
      for (final m in members) {
        final g = m.game;
        final editions = [...g.remasters, ...g.ports, ...g.expandedGames];
        for (final v in editions) {
          editionOf[v] = g.id;
        }
        // A phone edition names its original also when this source has only
        // the edition.
        if (g.versionOf case final o? when given.contains(o) || g.mobileOnly) {
          editionOf[g.id] = o;
        }
        if (m.gone) continue;
        for (final v in editions) {
          countsAs[v] = g.id;
        }
        final o = m.kind == CatalogMemberKind.version ? m.parent : g.versionOf;
        if (o != null && inSource.contains(o)) countsAs[g.id] = o;
      }
      final viaVersion = <int, CatalogEntryView>{};
      for (final link
          in countsAs.keys.where(byLink.containsKey).toList()..sort()) {
        final o = countsAs[link]!;
        if (!byLink.containsKey(o)) {
          viaVersion.putIfAbsent(o, () => byLink[link]!.first);
        }
      }
      // What a person turned down is a game, whichever of its editions they
      // did it to: the one linked, every original above it, and what would
      // now stand for the same game.
      ({Set<int> games, Set<int> families}) turnedDown(Iterable<int> links) {
        final games = <int>{}, families = <int>{};
        for (final link in links) {
          games.add(link);
          for (
            var up = editionOf[link];
            up != null && games.add(up);
            up = editionOf[up]
          ) {}
          families.add(_familyOf(link, editionOf));
        }
        return (games: games, families: families);
      }

      // A row for a game that has, or had, its place under another edition.
      bool replaces(CatalogMember m) =>
          m.standsFor != null ||
          (m.game.mobileOnly &&
              m.game.versionOf != null &&
              !given.contains(m.game.versionOf));
      bool isDown(
        ({Set<int> games, Set<int> families}) down,
        CatalogMember m,
      ) =>
          down.games.contains(m.game.id) ||
          (replaces(m) &&
              down.families.contains(_familyOf(m.game.id, editionOf)));
      final deleted = turnedDown(deletedLinks);
      final refusedLinks = {
        for (final id in list.refused)
          if (snap.byId[id] case final e? when !e.deleted)
            ?(_newLinks[id] ?? e.link),
      };
      final refused = turnedDown(refusedLinks);
      final ratings = <CatalogChange>[];
      final memberIds = <String>[];
      final creates = <int, CatalogGame>{};
      for (final m in members) {
        final g = m.game;
        // Rows, and rows the store hides by age and ratings ("Hidden by
        // filter"). Crossovers, sub-games and phone games that are gone
        // stay out.
        final hiddenByStore =
            m.kind == CatalogMemberKind.hidden && m.why == 'few ratings';
        if (m.kind != CatalogMemberKind.row && !hiddenByStore) continue;
        final direct = byLink[g.id]?.first;
        final original = countsAs[g.id];
        if (direct != null &&
            original != null &&
            viaVersion[original]?.id == direct.id) {
          continue; // listed at its original's place
        }
        final existing = direct ?? viaVersion[g.id];
        // Turned down here under another edition: it doesn't come in. A row
        // that is here already, or that a person has, is never taken out, and
        // a console game keeps its place when an edition of it is refused.
        // Only an edition that came in before another device's word on its
        // original in this list arrived goes again. (Not for a deletion: that
        // may as well be the old entry tidied away after the edition came.)
        final late = refusedLinks.contains(m.standsFor);
        if ((existing == null ||
                !(list.autoMembers.contains(existing.id) && !late ||
                    list.refused.contains(existing.id) ||
                    linked.contains(
                      _newLinks[existing.id] ?? existing.link,
                    ))) &&
            (((m.standsFor != null || g.mobileOnly) && isDown(refused, m)) ||
                (replaces(m) && isDown(deleted, m)))) {
          continue;
        }
        if (existing != null) {
          if (!memberIds.contains(existing.id)) memberIds.add(existing.id);
          // Filled while its original still ran, and too old to be read
          // again: only when it changes what the filter does.
          final has = existing.auto['igdbRatings'];
          if (m.standsFor != null &&
              existing.link == g.id &&
              has is int &&
              has < catalogSpinoffMinRatings &&
              m.ratings >= catalogSpinoffMinRatings) {
            ratings.add(
              CatalogEntryAuto(existing.id, {'igdbRatings': m.ratings}, {}),
            );
          }
          continue;
        }
        if (isDown(deleted, m)) continue; // the person removed it
        final derived = catalogEntryId(g.id);
        final prior = snap.byId[derived];
        if (prior != null && prior.deleted) continue; // the person removed it
        memberIds.add(derived);
        if (prior == null) creates[g.id] = g;
      }
      final changes = <CatalogChange>[...ratings];
      if (creates.isNotEmpty) {
        final facts = await service.facts(creates.keys, keepGoing: go);
        for (final g in creates.values) {
          final id = catalogEntryId(g.id);
          // Filled here: the fill phase need not read it again this week.
          if (facts[g.id] != null) _mark('fill:$id:${g.id}');
          final auto = (facts[g.id] ?? CatalogFacts(g)).toAuto();
          changes.add(CatalogEntryCreate(id, g.name, auto));
          final view = CatalogEntryView(
            id: id,
            title: g.name,
            link: g.id,
            auto: auto,
          );
          byLink[g.id] = [view];
          r.created++;
        }
      }
      final want = memberIds.toSet();
      final add = [
        for (final id in memberIds)
          if (!list.autoMembers.contains(id)) id,
      ];
      final drop = [
        for (final id in list.autoMembers)
          if (!want.contains(id) && !isOther(id)) id,
      ]..sort();
      if (resolved != null || add.isNotEmpty || drop.isNotEmpty) {
        r.listsChanged++;
        changes.add(
          CatalogListAuto(list.id, source: resolved, add: add, drop: drop),
        );
      }
      await _emit(changes, r);
    }
  }
}

/// The game [id] is an edition of, past every original in [editionOf]; the
/// lowest id of a loop.
int _familyOf(int id, Map<int, int> editionOf) {
  final seen = <int>{};
  var at = id;
  while (seen.add(at)) {
    final up = editionOf[at];
    if (up == null) return at;
    at = up;
  }
  var lowest = at;
  for (var x = editionOf[at]!; x != at; x = editionOf[x]!) {
    if (x < lowest) lowest = x;
  }
  return lowest;
}

/// Runs [CatalogRefresh] while Media is open: after it opens, after the
/// data changes (debounced), and again every [recheckEvery] while it stays
/// open. Never at startup, never while Media is closed, never without a
/// key; one pass at a time; a closed Media stops the pass at the next
/// request.
class CatalogScheduler {
  CatalogScheduler({
    required this.refresh,
    required this.snapshot,
    this.settle = const Duration(seconds: 3),
    this.recheckEvery = const Duration(hours: 1),
    this.onResult,
  });

  /// Null while no key is set (no request is made).
  final CatalogPass? Function() refresh;
  final CatalogSnapshot Function() snapshot;
  final Duration settle, recheckEvery;
  final void Function(CatalogRefreshResult)? onResult;

  bool _open = false, _running = false, _again = false;
  Timer? _timer;
  bool get running => _running;

  void mediaShown() {
    _open = true;
    _schedule(settle);
  }

  void mediaHidden() {
    _open = false;
    _timer?.cancel();
  }

  /// The Media data changed (an Add, an edit, a sync).
  void changed() {
    if (_open) _schedule(settle);
  }

  void dispose() => mediaHidden();

  void _schedule(Duration after) {
    _timer?.cancel();
    _timer = Timer(after, _run);
  }

  Future<void> _run() async {
    if (!_open) return;
    if (_running) {
      _again = true;
      return;
    }
    final r = refresh();
    if (r == null) return;
    _running = true;
    try {
      final result = await r.run(snapshot(), keepGoing: () => _open);
      onResult?.call(result);
    } finally {
      _running = false;
    }
    if (!_open) return;
    if (_again) {
      _again = false;
      _schedule(settle);
    } else {
      _schedule(recheckEvery);
    }
  }
}
