/// Pure catalogue rules (design/media.md "In-app catalogue"): title
/// matching, series/developer fill filters, add-on offers, version folding.
/// No I/O; `now` is always passed in.
library;

import '../search_text.dart';
import 'catalog_game.dart';

/// DLC is offered only with at least this many IGDB ratings…
const catalogAddonMinRatings = 10;

/// …or when released within this many days.
const catalogAddonRecentDays = 365;

/// A fill member older than [catalogSpinoffAgeDays] with fewer than
/// [catalogSpinoffMinRatings] ratings is hidden by filter, never one the
/// person added.
const catalogSpinoffMinRatings = 20;
const catalogSpinoffAgeDays = 730;

const _roman = {
  'i': '1',
  'ii': '2',
  'iii': '3',
  'iv': '4',
  'v': '5',
  'vi': '6',
  'vii': '7',
  'viii': '8',
  'ix': '9',
  'x': '10',
  'xi': '11',
  'xii': '12',
  'xiii': '13',
  'xiv': '14',
  'xv': '15',
  'xvi': '16',
};

/// Comparable form of a title: lower case, accents folded, punctuation
/// dropped, "&" as "and", leading "the" dropped; [roman] turns roman
/// numerals into digits.
String catalogNorm(String s, {bool roman = false}) {
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    b.write(accentFold[c] ?? c);
  }
  var t = b
      .toString()
      .replaceAll('&', ' and ')
      .replaceAll(RegExp(r"[™®©'’`]"), '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
  if (t.startsWith('the ')) t = t.substring(4);
  if (roman) {
    t = t.split(' ').map((w) => _roman[w] ?? w).join(' ');
  }
  return t;
}

bool catalogSameTitle(String a, String b) =>
    _sameName(a, b) ||
    catalogNorm(a, roman: true) == catalogNorm(b, roman: true) &&
        catalogNorm(a).isNotEmpty;

/// [catalogSameTitle] without taking `X` for `10`. A title in another script
/// has no comparable form: only itself is the same.
bool _sameName(String a, String b) {
  final x = catalogNorm(a);
  return x.isEmpty
      ? a.trim().toLowerCase() == b.trim().toLowerCase()
      : x == catalogNorm(b);
}

bool _named(CatalogGame g, String title) =>
    catalogSameTitle(g.name, title) ||
    g.alternativeNames.any((n) => catalogSameTitle(n, title));

/// Outcome of matching a typed or imported title.
class CatalogMatch {
  const CatalogMatch.confident(this.game, this.reason) : candidates = const [];
  const CatalogMatch.ambiguous(this.candidates, this.reason) : game = null;
  const CatalogMatch.none(this.reason) : game = null, candidates = const [];

  /// The single confident match (link it).
  final CatalogGame? game;

  /// Several plausible games: "Choose match".
  final List<CatalogGame> candidates;
  final String reason;
  bool get isConfident => game != null;
  bool get isAmbiguous => candidates.isNotEmpty;
}

bool _primary(CatalogGame g) =>
    !g.isVersion &&
    !g.cancelled &&
    const {
      CatalogGameType.main,
      CatalogGameType.expansion,
      CatalogGameType.standaloneExpansion,
      CatalogGameType.remake,
      CatalogGameType.fork,
    }.contains(g.type);

/// Matches [title] (and the known [year]) against [candidates] (search plus
/// exact-name results). Measured on a 807-title library: 97% confident,
/// ~99% of those correct (igdb-coverage).
CatalogMatch catalogMatch(
  String title,
  List<CatalogGame> candidates, {
  int? year,
}) {
  final byId = {for (final g in candidates) g.id: g};
  final exact = [
    for (final g in byId.values)
      if (_named(g, title) && !g.cancelled) g,
  ];
  final primary = [
    for (final g in exact)
      if (_primary(g)) g,
  ];
  if (primary.length == 1) {
    return CatalogMatch.confident(primary.single, 'single exact');
  }
  if (primary.isEmpty && exact.length == 1) {
    final g = exact.single;
    final parent = g.versionOf;
    if (parent != null && byId[parent] != null) {
      return CatalogMatch.confident(byId[parent]!, 'version of one game');
    }
    return CatalogMatch.confident(g, 'single exact');
  }
  if (primary.isEmpty && exact.isNotEmpty) {
    final parents = {
      for (final g in exact)
        if (!g.type.isNeverShown && g.type != CatalogGameType.dlc)
          g.versionOf ?? g.id,
    };
    if (parents.length == 1) {
      final id = parents.single;
      final g = byId[id] ?? exact.firstWhere((e) => e.versionOf == id);
      return CatalogMatch.confident(g, 'only versions of one game');
    }
    return CatalogMatch.ambiguous(exact, 'several exact, no main game');
  }
  if (primary.length > 1) {
    var pool = primary;
    if (year != null) {
      final same = [
        for (final g in primary)
          if (g.released?.year == year) g,
      ];
      if (same.length == 1) {
        return CatalogMatch.confident(same.single, 'year picks one');
      }
      if (same.isNotEmpty) pool = same;
    }
    // A main game of this very name: `X` is not `10` then, though each is the
    // other's numeral. A known year says more than that, and one that hardly
    // anybody has rated doesn't take the place of a known game.
    if (pool.any((g) => g.ratingCount >= 3 && _sameName(g.name, title))) {
      pool = [
        for (final g in pool)
          if ([g.name, ...g.alternativeNames].any((n) => _sameName(n, title)))
            g,
      ];
      if (pool.length == 1) {
        return CatalogMatch.confident(pool.single, 'of this very name');
      }
    }
    final sorted = [...pool]
      ..sort((a, b) => b.ratingCount.compareTo(a.ratingCount));
    if (sorted.length > 1 &&
        sorted[0].ratingCount >= 3 &&
        sorted[0].ratingCount >= 3 * sorted[1].ratingCount) {
      return CatalogMatch.confident(sorted[0], 'clear popularity winner');
    }
    return CatalogMatch.ambiguous(sorted, 'several exact');
  }
  return const CatalogMatch.none('no exact name');
}

/// Whether DLC [dlc] is offered as an add-on: at least
/// [catalogAddonMinRatings] ratings, or released within
/// [catalogAddonRecentDays]. Packs, bundles, mods and updates never are.
bool catalogOffersAddon(CatalogGame dlc, DateTime now) {
  if (dlc.type != CatalogGameType.dlc || dlc.cancelled) return false;
  if (dlc.ratingCount >= catalogAddonMinRatings) return true;
  final r = dlc.released;
  if (r == null || r.earliest.isAfter(now)) return false;
  return now.difference(r.latest).inDays <= catalogAddonRecentDays;
}

/// The spin-off rule for a fill member: hidden when released more than
/// [catalogSpinoffAgeDays] ago with fewer than [catalogSpinoffMinRatings]
/// ratings, unless the person added it. The UI uses the same function for
/// "Hidden by filter (N)".
bool catalogHiddenBySpinoffRule({
  required CatalogDate? released,
  required int ratingCount,
  required bool addedByPerson,
  required DateTime now,
}) {
  if (addedByPerson || released == null) return false;
  if (ratingCount >= catalogSpinoffMinRatings) return false;
  return now.difference(released.latest).inDays > catalogSpinoffAgeDays;
}

/// The ratings [g] is judged by: the most of its own and those of the phone
/// games that are gone before it, up its originals in [byId]. People rated the
/// game under its old name, and the edition is what is left of it.
int catalogRatings(CatalogGame g, Map<int, CatalogGame> byId, DateTime now) {
  final seen = {g.id};
  var most = g.ratingCount;
  for (
    var up = byId[g.versionOf];
    up != null && up.goneFromPhones(now) && seen.add(up.id);
    up = byId[up.versionOf]
  ) {
    if (up.ratingCount > most) most = up.ratingCount;
  }
  return most;
}

/// An IGDB franchise: its name and the ids of every game that carries it.
class CatalogFranchise {
  const CatalogFranchise(this.id, this.name, this.games);
  final int id;
  final String name;
  final Set<int> games;
}

/// Two franchises are one family when at least this share of the one's other
/// games carry the other too…
const catalogFamilyShare = 1 / 3;

/// …and at least this many of them do (a franchise of one or two games says
/// nothing).
const catalogFamilyGames = 3;

/// A game named after another series is that series' own when fewer than this
/// share of its other games carry the followed franchise.
const catalogGuestShare = 1 / 20;

final _possessive = RegExp(r"['’`]s\b", caseSensitive: false);

/// Whether [g], a game of franchise [followed], is a crossover there: a guest
/// appearance, not a game of the series. IGDB tags a game with every name of
/// its family (Megami Tensei, Shin Megami Tensei, Persona) and equally with
/// every series that makes an appearance, so the number of tags says little.
///
/// A game whose title carries the followed name is never one. Otherwise it is
/// when two of its other franchises are no family of the followed one
/// ([catalogFamilyShare]; one that shares more with a third franchise of the
/// game belongs there), or one is and the game is named after it.
/// [franchises] are the game's, by id; one that is missing counts as no
/// family.
bool catalogIsCrossover(
  CatalogGame g,
  int followed,
  Map<int, CatalogFranchise> franchises,
) {
  if (g.franchises.length < 2) return false;
  // In the possessive too: `Kelpo's Woods` is Kelpo's own.
  final titles = [
    for (final t in [g.name, g.name.replaceAll(_possessive, '')])
      ' ${catalogNorm(t)} ',
  ];
  bool names(int id) {
    final n = catalogNorm(franchises[id]?.name ?? '');
    return n.isNotEmpty && titles.any((t) => t.contains(' $n '));
  }

  if (names(followed)) return false;
  // How many of [a]'s games, [g] apart, carry [b] too, and which share.
  (int, double) shared(int a, int b) {
    final x = franchises[a]?.games ?? const <int>{};
    final y = franchises[b]?.games ?? const <int>{};
    final others = x.length - (x.contains(g.id) ? 1 : 0);
    if (others == 0) return (0, 0);
    var n = 0;
    for (final id in x) {
      if (id != g.id && y.contains(id)) n++;
    }
    return (n, n / others);
  }

  bool within(int a, int b) {
    final (n, share) = shared(a, b);
    return n >= catalogFamilyGames && share >= catalogFamilyShare;
  }

  bool family(int id) =>
      within(followed, id) ||
      (within(id, followed) &&
          !g.franchises.any(
            (o) =>
                o != id &&
                o != followed &&
                shared(id, o).$2 > shared(id, followed).$2,
          ));
  int? other;
  for (final id in g.franchises) {
    if (id == followed || family(id)) continue;
    if (other != null) return true;
    other = id;
  }
  // One other series: a joint game (Tokyo Mirage Sessions) belongs to both.
  return other != null &&
      names(other) &&
      franchises[other]!.games.length > 1 &&
      shared(other, followed).$2 < catalogGuestShare;
}

/// How a game from a series/developer source appears in that list.
enum CatalogMemberKind {
  /// Its own row (main game, remake, expansion, standalone expansion,
  /// unreleased).
  row,

  /// Not a row: old with few ratings (the list keeps it behind "Hidden by
  /// filter"), or left out: a crossover, a sub-game, a phone game that is
  /// gone ([catalogGone]).
  hidden,

  /// Folds into another game as a version.
  version,

  /// DLC: offered on its game, never a row.
  addon,

  /// Never shown: bundle, pack, mod, update, episode, cancelled.
  dropped,
}

/// [CatalogMember.why] of a phone or browser game nobody can start any more.
const catalogGone = 'gone from phones';

class CatalogMember {
  CatalogMember(
    this.game,
    this.kind, {
    this.parent,
    this.why,
    this.standsFor,
    this.gone = false,
    int? ratings,
  }) : ratings = ratings ?? game.ratingCount;
  final CatalogGame game;
  final CatalogMemberKind kind;

  /// The game it folds into (version), extends (expansion, DLC) or remakes.
  final int? parent;
  final String? why;

  /// The gone original this edition takes the place of.
  final int? standsFor;

  /// What "Hidden by filter" goes by ([catalogRatings]).
  final int ratings;

  /// A phone game that is gone and nobody has: whatever its [kind], nothing
  /// is listed at its place.
  final bool gone;
}

/// Classifies every game a list source returned. For a list
/// that follows an IGDB franchise, [franchise] is its id and [franchises] the
/// ones its games carry: [catalogIsCrossover] then leaves guest appearances
/// out, also of a game someone has (one added to this list by hand is their
/// member, whatever this says). [own] are catalogue ids the person added to
/// the list or owns as entries: otherwise never hidden, never dropped unless
/// cancelled. [linked]
/// are the ones an entry of theirs or a backlog row links itself ([own] also
/// holds the originals of linked editions, and leaves out backlog rows): only
/// these keep a phone game that is gone. An edition of
/// a gone game that can still be played takes its place, one per game: the
/// one a person has, else the oldest, so every device picks the same.
List<CatalogMember> catalogClassifyMembers(
  Iterable<CatalogGame> games, {
  required DateTime now,
  int? franchise,
  Map<int, CatalogFranchise> franchises = const {},
  Set<int> own = const {},
  Set<int>? linked,
}) {
  final byId = {for (final g in games) g.id: g};
  final has = linked ?? own;
  bool gone(CatalogGame g) => !has.contains(g.id) && g.goneFromPhones(now);
  // The game an edition belongs to: up past originals that are gone, to the
  // first that isn't, else the last of them.
  CatalogGame? originalOf(CatalogGame g) {
    final seen = {g.id};
    CatalogGame? at;
    for (
      var up = byId[g.versionOf];
      up != null && seen.add(up.id);
      up = byId[up.versionOf]
    ) {
      at = up;
      if (!gone(up)) break;
    }
    return at;
  }

  bool crossover(CatalogGame g) =>
      franchise != null && catalogIsCrossover(g, franchise, franchises);
  // Why a game from the source gets no row of its own, few ratings apart.
  String? leftOut(CatalogGame g) => crossover(g)
      ? 'crossover'
      : g.type == CatalogGameType.main && g.parentGame != null
      ? 'part of another game'
      : null;
  // Whether edition [g] can stand for a gone original: it would be a row, and
  // can still be played (on a console too).
  bool canStand(CatalogGame g) =>
      !g.cancelled &&
      !g.type.isNeverShown &&
      g.type != CatalogGameType.dlc &&
      g.type != CatalogGameType.fork &&
      ((own.contains(g.id) || has.contains(g.id))
          ? !crossover(g)
          : (g.type != CatalogGameType.episode &&
                g.type != CatalogGameType.season &&
                g.status != 5 &&
                !gone(g) &&
                leftOut(g) == null));

  final standIn = <int, CatalogGame>{};
  for (final g in byId.values) {
    if (!canStand(g) || gone(g)) continue;
    final original = originalOf(g);
    if (original == null || !gone(original)) continue;
    final have = standIn[original.id];
    final mine = has.contains(g.id);
    if (have == null ||
        (mine && !has.contains(have.id)) ||
        (mine == has.contains(have.id) && catalogReleaseOrder(g, have) < 0)) {
      standIn[original.id] = g;
    }
  }
  final remakeOf = <int, int>{};
  for (final g in byId.values) {
    for (final r in g.remakes) {
      remakeOf[r] = g.id;
    }
  }
  final out = <CatalogMember>[];
  for (final g in byId.values) {
    final mine = own.contains(g.id);
    if (g.cancelled) {
      out.add(
        CatalogMember(
          g,
          CatalogMemberKind.dropped,
          why: 'cancelled',
          gone: gone(g),
        ),
      );
      continue;
    }
    if (g.type == CatalogGameType.dlc) {
      out.add(
        CatalogMember(
          g,
          CatalogMemberKind.addon,
          parent: g.parentGame,
          gone: gone(g),
        ),
      );
      continue;
    }
    // A type the app never shows (bundle, pack, mod, update, fork) stays out
    // even when someone has an entry for it: the projection would hide the
    // member, so a pass would add it again every time (rc.6).
    if (g.type.isNeverShown ||
        g.type == CatalogGameType.fork ||
        (!mine &&
            (g.type == CatalogGameType.episode ||
                g.type == CatalogGameType.season))) {
      out.add(
        CatalogMember(
          g,
          CatalogMemberKind.dropped,
          why: g.type.token,
          gone: gone(g),
        ),
      );
      continue;
    }
    final original = originalOf(g);
    final lost = original != null && gone(original);
    final stands = lost && standIn[original.id]?.id == g.id;
    if (original != null && !mine && !stands) {
      // Without a stand-in it folds into a game that isn't there: left out.
      final into = lost ? standIn[original.id] : original;
      out.add(
        CatalogMember(
          g,
          CatalogMemberKind.version,
          parent: (into ?? original).id,
          gone: gone(g),
        ),
      );
      continue;
    }
    if (gone(g)) {
      out.add(
        CatalogMember(
          g,
          CatalogMemberKind.hidden,
          why: catalogGone,
          gone: true,
        ),
      );
      continue;
    }
    final parent = g.type == CatalogGameType.remake
        ? (remakeOf[g.id] ?? g.parentGame)
        : (g.type == CatalogGameType.expansion ||
              g.type == CatalogGameType.standaloneExpansion)
        ? g.parentGame
        : null;
    String? hiddenWhy;
    if (!mine) {
      hiddenWhy = leftOut(g);
      if (hiddenWhy == null &&
          catalogHiddenBySpinoffRule(
            released: g.released,
            ratingCount: catalogRatings(g, byId, now),
            addedByPerson: false,
            now: now,
          )) {
        hiddenWhy = 'few ratings';
      }
    } else if (crossover(g)) {
      hiddenWhy = 'crossover';
    }
    out.add(
      CatalogMember(
        g,
        hiddenWhy == null ? CatalogMemberKind.row : CatalogMemberKind.hidden,
        parent: parent,
        why: hiddenWhy,
        standsFor: stands ? original.id : null,
        ratings: catalogRatings(g, byId, now),
      ),
    );
  }
  out.sort((a, b) => catalogReleaseOrder(a.game, b.game));
  return out;
}

/// Release order; unknown dates last, then by id for a stable order.
int catalogReleaseOrder(CatalogGame a, CatalogGame b) {
  final ra = a.released, rb = b.released;
  if (ra != null && rb != null) {
    final c = ra.compareTo(rb);
    if (c != 0) return c;
  } else if (ra != null) {
    return -1;
  } else if (rb != null) {
    return 1;
  }
  return a.id.compareTo(b.id);
}
