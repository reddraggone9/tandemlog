import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../domain/event.dart' show isCanonicalId;
import '../domain/event_chain.dart' show canonicalDataJson;
import 'inventory.dart';

/// Existing products a receipt line without a product ID most likely is, best
/// first (design/agent-interface.md, purchase import step 1). A product
/// qualifies by a shared name word (singular or plural), or, when its name has
/// no name word ("7 Up", "V8", "M&M's"), by the line containing its whole
/// name. Weaker overlaps (a size word after a number, a joining word like
/// "con" when it is all two names share) still qualify but rank after every
/// real match: the agent gets the top matches ordered by how much they match,
/// not a filtered list (rc.8, request 2026-12-14: "give the model the top
/// results ordered by how much they match rather than using either rule to
/// filter out partial matches entirely"). A shared brand alone never
/// qualifies. More shared name words rank higher, then more weak words, then
/// a product name the line covers more closely, then a matching brand, then
/// more containers.
List<FoodProductSummary> likelyFoodProducts(
  FoodState state, {
  required String name,
  String brand = '',
  int limit = 3,
}) {
  final tokens = _nameTokens(name), words = _nameWords(tokens);
  final all = _foodTokens('$name $brand').toSet();
  bool has(Set<String> line, String word) =>
      line.any((w) => _sameFoodWord(w, word));
  // How closely the line's best word matches a product word: 1 when equal,
  // less when its plural rewrites the stem (half/halves vs pecan/pecans).
  double closeness(String word) {
    var best = 0.0;
    for (final w in words) {
      if (_sameFoodWord(w, word)) {
        var common = 0;
        while (common < w.length &&
            common < word.length &&
            w[common] == word[common]) {
          common++;
        }
        final c = common / (w.length > word.length ? w.length : word.length);
        if (c > best) best = c;
      }
    }
    return best;
  }

  final weakLine = _weakWords(tokens);
  final ranked = <(FoodProductSummary, int, int, double, bool)>[];
  for (final p in state.products.values) {
    final ownTokens = _nameTokens(p.name), own = _nameWords(ownTokens);
    var shared = own.where((w) => has(words, w)).length;
    var weak = 0;
    // A word joining two others in both names ("Arroz Con Pollo", "CHILE
    // CON QUESO"), when it is all they share, is weak evidence: it ranks
    // after every real match, whatever the case.
    final joints = _jointWords(tokens), ownJoints = _jointWords(ownTokens);
    if (shared > 0 &&
        own
            .where((w) => has(words, w))
            .every((w) => has(joints, w) && has(ownJoints, w))) {
      weak += shared;
      shared = 0;
    }
    // Size words ("Liter" in "2-Liter") and lower-case joining words shared
    // by both names: weak, too.
    weak += _weakWords(ownTokens).where((w) => has(weakLine, w)).length;
    // A name without a name word must appear whole in the line, spaced or
    // not: "7 Up 12 pk" and "7up" are 7 Up; "Up" or "12" alone is not.
    final shortMatch = own.isEmpty && _containsName(tokens, ownTokens);
    if (shared == 0 && weak == 0 && !shortMatch) continue;
    final brandWords = _foodTokens(p.brand).where((w) => w.length > 2);
    ranked.add((
      p,
      shortMatch ? 1 : shared,
      weak,
      shortMatch
          ? 1.0
          : own.map(closeness).fold<double>(0, (a, b) => a + b) / own.length,
      brandWords.isNotEmpty && brandWords.every((w) => has(all, w)),
    ));
  }
  ranked.sort((a, b) {
    for (final c in [
      b.$2.compareTo(a.$2),
      b.$3.compareTo(a.$3),
      b.$4.compareTo(a.$4),
      (b.$5 ? 1 : 0) - (a.$5 ? 1 : 0),
      b.$1.containers.compareTo(a.$1.containers),
      a.$1.name.compareTo(b.$1.name),
      a.$1.id.compareTo(b.$1.id),
    ]) {
      if (c != 0) return c;
    }
    return 0;
  });
  return [for (final r in ranked.take(limit)) r.$1];
}

const _foodConnectors = {
  'a',
  'an',
  'and',
  'de',
  'for',
  'in',
  'of',
  'or',
  'the',
  'with',
};
const _packUnits = {
  'cal',
  'count',
  'ct',
  'fl',
  'g',
  'gal',
  'kg',
  'lb',
  'lbs',
  'ml',
  'oz',
  'pack',
  'pk',
};

final _foodTokenPattern = RegExp(
  r'[\p{L}\p{N}][\p{L}\p{N}\p{M}]*',
  unicode: true,
);
final _foodLetters = RegExp(r'^\p{L}[\p{L}\p{M}]*$', unicode: true);
final _latinMarks = RegExp(r'([a-z])\p{M}+', unicode: true);
const _accentGroups = {
  'a': 'àáâãäåāăą',
  'c': 'çćč',
  'e': 'èéêëēėęě',
  'i': 'ìíîïīį',
  'n': 'ñńň',
  'o': 'òóôõöōő',
  's': 'śšş',
  'u': 'ùúûüūůű',
  'y': 'ýÿ',
  'z': 'źżž',
};
final _foodAccents = {
  for (final entry in _accentGroups.entries)
    for (final accent in entry.value.split('')) accent: entry.key,
};
final _foodAccentPattern = RegExp('[${_foodAccents.keys.join()}]');

String _foldFood(String text) => text
    .toLowerCase()
    .replaceAllMapped(_foodAccentPattern, (m) => _foodAccents[m[0]]!)
    .replaceAllMapped(_latinMarks, (m) => m[1]!);

List<String> _foodTokens(String text) => [
  for (final match in _foodTokenPattern.allMatches(_foldFood(text))) match[0]!,
];

final _digits = RegExp(r'^\p{N}+$', unicode: true);
final _upperInitial = RegExp(r'^\p{Lu}', unicode: true);
final _lowerInitial = RegExp(r'^\p{Ll}', unicode: true);
// Between a number and its unit: space or a hyphen ("2 Liter", "2-Liter").
final _sizeGap = RegExp(r'^[\s\p{Pd}]+$', unicode: true);
final _anyLetter = RegExp(r'\p{L}', unicode: true);

/// A folded token, and whether its place in the name rules it out as name
/// evidence.
typedef _NameToken = ({String word, bool incidental});

/// Tokens of [text] in order. A word directly after a number ("2 Liter",
/// "2-Liter", "16 Ounce", "1 Dozen"; "2Liter" is one token with a digit) is a
/// size, and a lower-case word between two
/// capitalized ones ("Chile con Queso") joins a name; neither identifies a
/// product, whatever the word.
List<_NameToken> _nameTokens(String text) {
  final matches = _foodTokenPattern.allMatches(text).toList();
  bool capitalized(int i) =>
      i >= 0 && i < matches.length && _upperInitial.hasMatch(matches[i][0]!);
  return [
    for (var i = 0; i < matches.length; i++)
      (
        word: _foldFood(matches[i][0]!),
        incidental:
            (i > 0 &&
                _digits.hasMatch(matches[i - 1][0]!) &&
                _sizeGap.hasMatch(
                  text.substring(matches[i - 1].end, matches[i].start),
                )) ||
            (_lowerInitial.hasMatch(matches[i][0]!) &&
                capitalized(i - 1) &&
                capitalized(i + 1)),
      ),
  ];
}

/// Words that are weak evidence on their own: incidental words (a size
/// after a number, a lower-case word joining capitalized ones) of three or
/// more characters with a letter (not the "s" of "Reese's"), other than
/// connectors and pack units.
Set<String> _weakWords(List<_NameToken> tokens) => {
  for (final t in tokens)
    if (t.incidental &&
        t.word.length >= 3 &&
        _anyLetter.hasMatch(t.word) &&
        !_foodConnectors.contains(t.word) &&
        !_packUnits.contains(t.word))
      t.word,
};

/// Words with a word on each side ("con" in "Chile con Queso").
Set<String> _jointWords(List<_NameToken> tokens) => {
  for (var i = 1; i < tokens.length - 1; i++)
    if (_anyLetter.hasMatch(tokens[i - 1].word) &&
        _anyLetter.hasMatch(tokens[i + 1].word))
      tokens[i].word,
};

Set<String> _nameWords(List<_NameToken> tokens) => {
  for (final t in tokens)
    if (!t.incidental &&
        t.word.length > 2 &&
        _foodLetters.hasMatch(t.word) &&
        !_foodConnectors.contains(t.word) &&
        !_packUnits.contains(t.word))
      t.word,
};

/// Whether consecutive [line] tokens spell all of [name]'s tokens, ignoring
/// the spaces and punctuation between them. The name must contain a letter,
/// so a bare number never qualifies.
bool _containsName(List<_NameToken> line, List<_NameToken> name) {
  final target = name.map((t) => t.word).join();
  if (!_anyLetter.hasMatch(target)) return false;
  for (var i = 0; i < line.length; i++) {
    final run = StringBuffer();
    for (var j = i; j < line.length && run.length < target.length; j++) {
      run.write(line[j].word);
      if (run.toString() == target) return true;
    }
  }
  return false;
}

/// Equal, or one is the other's plural: banana/bananas, tomato/tomatoes,
/// strawberry/strawberries, loaf/loaves, knife/knives.
bool _sameFoodWord(String a, String b) {
  bool plural(String one, String many) =>
      many == '${one}s' ||
      many == '${one}es' ||
      (one.endsWith('f') && many == '${one.substring(0, one.length - 1)}ves') ||
      (one.endsWith('fe') &&
          many == '${one.substring(0, one.length - 2)}ves') ||
      (one.endsWith('y') && many == '${one.substring(0, one.length - 1)}ies');
  return a == b || plural(a, b) || plural(b, a);
}

/// Receipt lines prepared by Vex's YNAB itemization workflow
/// (design/food-products.md, section 5). Tandemlog validates and commits; it
/// never parses receipts.
final class FoodPurchaseLine {
  FoodPurchaseLine({
    required this.sourceKind,
    required this.sourceKey,
    required this.date,
    required this.store,
    required this.amount,
    this.currency = 'USD',
    required this.quantity,
    this.product,
    this.name,
    this.brand = '',
    this.size = '',
    this.link,
  });
  final String sourceKind, sourceKey, date, store, currency, brand, size;
  final int amount, quantity;

  /// An existing product ID (explicit or implicit), or else a description.
  final String? product, name, link;

  String get purchaseId => importedFoodPurchaseId(sourceKind, sourceKey);
  Map<String, Object?> get source => {'kind': sourceKind, 'key': sourceKey};

  Map<String, dynamic> toJson() => {
    'source': source,
    'date': date,
    'store': store,
    'amount': amount,
    'currency': currency,
    'quantity': quantity,
    if (product != null) 'product': product,
    if (name != null) 'name': name,
    if (name != null) 'brand': brand,
    if (name != null) 'size': size,
    if (link != null) 'link': link,
  };

  factory FoodPurchaseLine.fromJson(Map<String, dynamic> j) {
    const allowed = {
      'source',
      'date',
      'store',
      'amount',
      'currency',
      'quantity',
      'product',
      'name',
      'brand',
      'size',
      'link',
    };
    final source = j['source'];
    if (j.keys.any((k) => !allowed.contains(k)) ||
        source is! Map ||
        source.length != 2 ||
        source['kind'] is! String ||
        source['key'] is! String ||
        j['date'] is! String ||
        j['store'] is! String ||
        j['amount'] is! int ||
        j['currency'] is! String ||
        j['quantity'] is! int ||
        (j['product'] != null && j['product'] is! String) ||
        (j['name'] != null && j['name'] is! String) ||
        (j['brand'] != null && j['brand'] is! String) ||
        (j['size'] != null && j['size'] is! String) ||
        (j['link'] != null && j['link'] is! String) ||
        (j['name'] == null &&
            (j.containsKey('brand') || j.containsKey('size')))) {
      throw const FormatException('Invalid purchase line.');
    }
    final line = FoodPurchaseLine(
      sourceKind: source['kind'] as String,
      sourceKey: source['key'] as String,
      date: j['date'] as String,
      store: j['store'] as String,
      amount: j['amount'] as int,
      currency: j['currency'] as String,
      quantity: j['quantity'] as int,
      product: j['product'] as String?,
      name: j['name'] as String?,
      brand: j['brand'] as String? ?? '',
      size: j['size'] as String? ?? '',
      link: j['link'] as String?,
    );
    line.validate();
    return line;
  }

  void validate() {
    validateFoodPurchaseValues({
      'product': product ?? foodProductNamespace,
      'date': date,
      'store': store,
      'amount': amount,
      'currency': currency,
      'quantity': quantity,
      'source': source,
    }, complete: true);
    if ((product == null) == (name == null) ||
        (product != null && !isCanonicalId(product)) ||
        (link != null && !isFoodStoreLink(link))) {
      throw const FormatException(
        'A purchase line names one product or one description.',
      );
    }
    if (name != null) {
      FoodDetails(name: name!, brand: brand, size: size).validate();
    }
  }
}

final class FoodPurchaseImportPlan {
  FoodPurchaseImportPlan({
    required this.space,
    required this.importId,
    required this.sourceSha256,
    required List<FoodPurchaseLine> lines,
  }) : lines = List.unmodifiable(lines) {
    validate();
  }
  final String space, importId, sourceSha256;
  final List<FoodPurchaseLine> lines;
  static const maximumLines = 500, maximumBytes = 1024 * 1024;

  Map<String, dynamic> toJson() => {
    'v': 1,
    'space': space,
    'importId': importId,
    'sourceSha256': sourceSha256,
    'lines': [for (final line in lines) line.toJson()],
  };
  String get canonicalJson => canonicalDataJson(toJson());
  String get planHash => sha256
      .convert(
        utf8.encode('tandemlog:food-purchase-import-plan:v1\n$canonicalJson'),
      )
      .toString();

  factory FoodPurchaseImportPlan.decode(String encoded) {
    if (utf8.encode(encoded).length > maximumBytes) {
      throw const FormatException('Purchase plan exceeds staging limit.');
    }
    final j = jsonDecode(encoded);
    if (j is! Map<String, dynamic> ||
        j.length != 5 ||
        j['v'] != 1 ||
        j['space'] is! String ||
        j['importId'] is! String ||
        j['sourceSha256'] is! String ||
        j['lines'] is! List ||
        (j['lines'] as List).length > maximumLines) {
      throw const FormatException('Invalid purchase plan.');
    }
    return FoodPurchaseImportPlan(
      space: j['space'] as String,
      importId: j['importId'] as String,
      sourceSha256: j['sourceSha256'] as String,
      lines: [
        for (final line in j['lines'] as List)
          if (line is Map<String, dynamic>)
            FoodPurchaseLine.fromJson(line)
          else
            throw const FormatException('Invalid purchase line.'),
      ],
    );
  }

  void validate() {
    if (!isCanonicalId(space) ||
        !isCanonicalId(importId) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(sourceSha256) ||
        lines.isEmpty ||
        lines.length > maximumLines) {
      throw const FormatException('Invalid purchase plan identity or count.');
    }
    final ids = <String>{};
    for (final line in lines) {
      line.validate();
      if (!ids.add(line.purchaseId)) {
        throw const FormatException('Duplicate purchase line source.');
      }
    }
    if (utf8.encode(canonicalJson).length > maximumBytes) {
      throw const FormatException('Purchase plan exceeds staging limit.');
    }
  }
}

enum FoodPurchaseLineStatus { recorded, present }

class FoodPurchaseLineReport {
  FoodPurchaseLineReport({
    required this.purchase,
    required this.product,
    required this.status,
    required List<String> matched,
    required List<String> created,
    this.newProduct = false,
    this.expiry,
    this.location = '',
  }) : matched = List.unmodifiable(matched),
       created = List.unmodifiable(created);
  final String purchase, product;
  final FoodPurchaseLineStatus status;

  /// Recent hand entries linked to this purchase, and new Inbox containers.
  final List<String> matched, created;
  final bool newProduct;

  /// What the new containers arrive with: a date estimated from the product's
  /// Keeps for (null: undated, in the Inbox) and its usual location.
  final String? expiry;
  final String location;
}

enum FoodPurchaseImportStatus { ready, committed }

class FoodPurchaseImportReport {
  FoodPurchaseImportReport(
    this.status,
    this.planHash,
    List<FoodPurchaseLineReport> lines,
  ) : lines = List.unmodifiable(lines);
  final FoodPurchaseImportStatus status;
  final String planHash;
  final List<FoodPurchaseLineReport> lines;
}

/// The writes one purchase import makes, in order.
sealed class FoodImportStep {
  const FoodImportStep();
}

class FoodImportProduct extends FoodImportStep {
  const FoodImportProduct(this.product, this.values);
  final String product;
  final Map<String, Object?> values;
}

class FoodImportPurchase extends FoodImportStep {
  const FoodImportPurchase(this.purchase, this.values);
  final String purchase;
  final Map<String, Object?> values;
}

class FoodImportLink extends FoodImportStep {
  const FoodImportLink(this.containers, this.purchase);
  final List<String> containers;
  final String purchase;
}

class FoodImportCreate extends FoodImportStep {
  const FoodImportCreate(
    this.containers,
    this.details,
    this.product,
    this.purchase,
  );
  final List<String> containers;
  final FoodDetails details;
  final String product, purchase;
}

/// Hand entries match from the day before the purchase through 14 days after.
const purchaseMatchDaysBefore = 1, purchaseMatchDaysAfter = 14;

/// Plans one purchase import against [state] (decision 7): each line links up
/// to its quantity of recent unlinked hand entries of its product and creates
/// the remaining units as Inbox containers. Lines already recorded with the
/// same values are skipped; different values for the same source fail.
({FoodPurchaseImportReport report, List<FoodImportStep> steps})
planFoodPurchaseImport(
  FoodState state,
  FoodPurchaseImportPlan plan, {
  Map<String, FoodPurchase>? recordedPurchases,
}) {
  final steps = <FoodImportStep>[];
  final reports = <FoodPurchaseLineReport>[];
  final claimed = <String>{};
  final newProducts = <String, String>{};
  final edited = <String, List<String>>{};
  for (final line in plan.lines) {
    final purchaseId = line.purchaseId;
    final existing = (recordedPurchases ?? state.catalog.purchases)[purchaseId];
    if (existing != null) {
      final recorded = existing.toJson()..remove('product');
      final requested = {
        'date': line.date,
        'store': line.store,
        'amount': line.amount,
        'currency': line.currency,
        'quantity': line.quantity,
        'source': line.source,
      };
      if (canonicalDataJson(recorded) != canonicalDataJson(requested) ||
          (line.product != null &&
              state.catalog.resolve(existing.product) !=
                  state.catalog.resolve(line.product!))) {
        throw FormatException(
          'Purchase ${line.sourceKind} ${line.sourceKey} was recorded with different values.',
        );
      }
      reports.add(
        FoodPurchaseLineReport(
          purchase: purchaseId,
          product: state.catalog.resolve(existing.product),
          status: FoodPurchaseLineStatus.present,
          matched: const [],
          created: const [],
        ),
      );
      continue;
    }
    String root;
    var created = false;
    if (line.product != null) {
      root = state.catalog.resolve(line.product!);
      if (!state.products.containsKey(root) &&
          !newProducts.containsValue(root)) {
        throw FormatException('Unknown product ${line.product}.');
      }
    } else {
      final details = FoodDetails(
        name: line.name!,
        brand: line.brand,
        size: line.size,
      );
      final key = foodDescriptionKey(details.name, details.brand, details.size);
      final planned = newProducts[key];
      if (planned != null) {
        root = planned;
      } else {
        final add = planFoodAdd(
          state,
          details,
          newId: () => const Uuid().v5(
            foodProductNamespace,
            'tandemlog:food-product:import:v1\n$purchaseId',
          ),
        );
        root =
            add.product ??
            state.catalog.resolve(implicitFoodProductId(details));
        if (add.create != null) {
          steps.add(FoodImportProduct(root, add.create!));
          created = true;
        }
        if (!state.products.containsKey(root)) {
          newProducts[key] = root;
          created = true;
        }
      }
    }
    final values = {
      'product': root,
      'date': line.date,
      'store': line.store,
      'amount': line.amount,
      'currency': line.currency,
      'quantity': line.quantity,
      'source': line.source,
    };
    if (line.link != null) {
      final links =
          edited[root] ??
          List.of(state.products[root]?.links ?? const <String>[]);
      if (!links.contains(line.link) && links.length < maximumProductLinks) {
        links.add(line.link!);
        edited[root] = links;
      }
    }
    final purchased = DateTime.parse('${line.date}T00:00:00Z');
    final from = purchased.subtract(
      const Duration(days: purchaseMatchDaysBefore),
    );
    final to = purchased.add(const Duration(days: purchaseMatchDaysAfter + 1));
    final candidates =
        state.containers.where((c) {
          if (c.product != root ||
              c.purchase != null ||
              claimed.contains(c.id)) {
            return false;
          }
          final at = DateTime.tryParse(c.createdAt)?.toUtc();
          return at != null && !at.isBefore(from) && at.isBefore(to);
        }).toList()..sort((a, b) {
          final time = DateTime.parse(
            a.createdAt,
          ).compareTo(DateTime.parse(b.createdAt));
          return time != 0 ? time : a.id.compareTo(b.id);
        });
    final matched = [for (final c in candidates.take(line.quantity)) c.id];
    claimed.addAll(matched);
    final fresh = [
      for (var i = 0; i < line.quantity - matched.length; i++)
        importedFoodContainerId(purchaseId, i),
    ];
    steps.add(FoodImportPurchase(purchaseId, values));
    for (var i = 0; i < matched.length; i += 100) {
      steps.add(
        FoodImportLink(
          matched.sublist(i, (i + 100).clamp(0, matched.length)),
          purchaseId,
        ),
      );
    }
    final product = state.products[root];
    // Fresh food arrives dated purchase day + Keeps for, marked estimated;
    // everything else stays undated in the Inbox. Both get the usual location.
    final expiry = product?.keepsFor?.addTo(line.date);
    final location = product == null ? '' : foodUsualLocation(state, root);
    final details = FoodDetails(
      name: product?.name ?? line.name!,
      brand: product?.brand ?? line.brand,
      size: product?.size ?? line.size,
      expiry: expiry,
      estimated: expiry != null,
      location: location,
    );
    for (var i = 0; i < fresh.length; i += 100) {
      steps.add(
        FoodImportCreate(
          fresh.sublist(i, (i + 100).clamp(0, fresh.length)),
          details,
          root,
          purchaseId,
        ),
      );
    }
    reports.add(
      FoodPurchaseLineReport(
        purchase: purchaseId,
        product: root,
        status: FoodPurchaseLineStatus.recorded,
        matched: matched,
        created: fresh,
        newProduct: created,
        expiry: fresh.isEmpty ? null : expiry,
        location: fresh.isEmpty ? '' : location,
      ),
    );
  }
  for (final MapEntry(key: product, value: links) in edited.entries) {
    steps.insert(
      0,
      FoodImportProduct(product, {
        if (!state.catalog.products.containsKey(product) &&
            state.products[product] != null) ...{
          'name': state.products[product]!.name,
          'brand': state.products[product]!.brand,
          'size': state.products[product]!.size,
        },
        'links': links,
      }),
    );
  }
  final recorded = reports.any(
    (r) => r.status == FoodPurchaseLineStatus.recorded,
  );
  return (
    report: FoodPurchaseImportReport(
      recorded
          ? FoodPurchaseImportStatus.ready
          : FoodPurchaseImportStatus.committed,
      plan.planHash,
      reports,
    ),
    steps: recorded ? steps : const [],
  );
}
