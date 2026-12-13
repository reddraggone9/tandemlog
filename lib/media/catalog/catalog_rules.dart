/// Pure catalogue rules (design/media.md "In-app catalogue"): title
/// matching, series/developer fill filters, add-on offers, version folding.
/// No I/O; `now` is always passed in.
library;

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

const _fold = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ā': 'a',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ē': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ī': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ō': 'o',
  'ø': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ū': 'u',
  'ý': 'y',
  'ÿ': 'y',
  'ß': 'ss',
  'æ': 'ae',
  'œ': 'oe',
};

/// Comparable form of a title: lower case, accents folded, punctuation
/// dropped, "&" as "and", leading "the" dropped; [roman] turns roman
/// numerals into digits.
String catalogNorm(String s, {bool roman = false}) {
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    b.write(_fold[c] ?? c);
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
    catalogNorm(a) == catalogNorm(b) ||
    catalogNorm(a, roman: true) == catalogNorm(b, roman: true);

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

/// How a game from a series/developer source appears in that list.
enum CatalogMemberKind {
  /// Its own row (main game, remake, expansion, standalone expansion,
  /// unreleased).
  row,

  /// Its own row, but behind "Hidden by filter" (old with few ratings,
  /// a crossover, a sub-game, mobile/browser only).
  hidden,

  /// Folds into another game as a version.
  version,

  /// DLC: offered on its game, never a row.
  addon,

  /// Never shown: bundle, pack, mod, update, episode, cancelled.
  dropped,
}

class CatalogMember {
  const CatalogMember(this.game, this.kind, {this.parent, this.why});
  final CatalogGame game;
  final CatalogMemberKind kind;

  /// The game it folds into (version), extends (expansion, DLC) or remakes.
  final int? parent;
  final String? why;
}

/// Classifies every game a list source returned. [viaCollection] holds the
/// ids that came through a collection (not only a franchise); a game that
/// came only through a franchise and belongs to 3+ franchises is a
/// crossover. [own] are catalogue ids the person added to the list or
/// owns as entries: never hidden, never dropped unless cancelled.
List<CatalogMember> catalogClassifyMembers(
  Iterable<CatalogGame> games, {
  required DateTime now,
  Set<int> viaCollection = const {},
  bool checkCrossovers = false,
  Set<int> own = const {},
}) {
  final byId = {for (final g in games) g.id: g};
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
      out.add(CatalogMember(g, CatalogMemberKind.dropped, why: 'cancelled'));
      continue;
    }
    if (g.type == CatalogGameType.dlc) {
      out.add(CatalogMember(g, CatalogMemberKind.addon, parent: g.parentGame));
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
      out.add(CatalogMember(g, CatalogMemberKind.dropped, why: g.type.token));
      continue;
    }
    final versionOf = g.versionOf;
    if (versionOf != null && byId.containsKey(versionOf) && !mine) {
      out.add(CatalogMember(g, CatalogMemberKind.version, parent: versionOf));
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
      if (checkCrossovers &&
          !viaCollection.contains(g.id) &&
          g.franchises.length >= 3) {
        hiddenWhy = 'crossover';
      } else if (g.type == CatalogGameType.main && g.parentGame != null) {
        hiddenWhy = 'part of another game';
      } else if (g.mobileOnly) {
        hiddenWhy = 'mobile or browser only';
      } else if (catalogHiddenBySpinoffRule(
        released: g.released,
        ratingCount: g.ratingCount,
        addedByPerson: false,
        now: now,
      )) {
        hiddenWhy = 'few ratings';
      }
    }
    out.add(
      CatalogMember(
        g,
        hiddenWhy == null ? CatalogMemberKind.row : CatalogMemberKind.hidden,
        parent: parent,
        why: hiddenWhy,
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
