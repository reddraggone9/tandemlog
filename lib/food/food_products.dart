import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../domain/event.dart' show isCanonicalId;
import '../domain/event_chain.dart' show canonicalDataJson;
import 'inventory.dart';

/// Products and purchases (design/food-products.md). A product describes a
/// SKU; prices live only on purchases. Containers without an explicit product
/// link belong to the implicit product derived from their own description, so
/// existing history needs no migration writes.

const foodProductNamespace = '5b0e8a52-3c4d-4f71-9a2e-6d1c7b9f0e34';
const productFieldNames = {
  'name',
  'brand',
  'size',
  'links',
  'minimum',
  'keepsFor',
  'tags',
};
const purchaseFieldNames = {
  'product',
  'date',
  'store',
  'amount',
  'currency',
  'quantity',
  'source',
  'voided',
};
const _purchaseRequired = {
  'product',
  'date',
  'store',
  'amount',
  'currency',
  'quantity',
};
const maximumFoodProducts = 100000, maximumFoodPurchases = 200000;
const maximumProductLinks = 4, maximumProductMinimum = 999;

/// The implicit product of a description: identical name/brand/size share it.
String implicitFoodProductId(FoodDetails details) => const Uuid().v5(
  foodProductNamespace,
  'tandemlog:food-product:implicit:v1\n'
  '${canonicalDataJson([details.name, details.brand, details.size])}',
);

/// Imported purchase identity is a function of its receipt line, so a retried
/// import converges on the same purchase.
String importedFoodPurchaseId(String kind, String key) => const Uuid().v5(
  foodProductNamespace,
  'tandemlog:food-purchase:v1\n$kind\n$key',
);

/// Container identity for one unit supplied by a receipt line. The ordinal is
/// independent of writer, batching, clock and delivery order.
String importedFoodContainerId(String purchase, int ordinal) => const Uuid().v5(
  foodProductNamespace,
  'tandemlog:food-container:purchase:v1\n$purchase\n$ordinal',
);

/// Narrow duplicate-birth authority: each claim must have its own earlier,
/// complete same-writer source purchase, deterministic unit IDs within quantity,
/// and untouched Inbox defaults. Ordinary births never acquire this authority.
/// The signature binds immutable purchase values, but not the locally matched
/// product (which can differ legitimately across offline catalogs).
Map<String, String> foodReceiptBirthClaims(Iterable<FoodOperation> operations) {
  final ops = operations.toList();
  final purchases = <String, List<FoodOperation>>{};
  for (final op in ops) {
    if (op.action != FoodAction.purchase || op.purchase?['source'] == null) {
      continue;
    }
    final source = op.purchase!['source'] as Map;
    if (op.targets.single !=
        importedFoodPurchaseId(
          source['kind'] as String,
          source['key'] as String,
        )) {
      continue;
    }
    (purchases['${op.id.split(':').first}:${op.targets.single}'] ??= []).add(
      op,
    );
  }
  final result = <String, String>{};
  final unitIds = <String, Set<String>>{};
  for (final op in ops) {
    if (op.action != FoodAction.add ||
        op.link?['purchase'] == null ||
        !_receiptBirthDefaults(op) ||
        canonicalDataJson(op.contents?.toJson()) !=
            canonicalDataJson(const Contents.fraction(1, 1).toJson())) {
      continue;
    }
    final purchase = op.link!['purchase'] as String;
    final evidence = purchases['${op.id.split(':').first}:$purchase'];
    for (final original in evidence ?? <FoodOperation>[]) {
      if (original.order >= op.order ||
          original.purchase!['product'] != op.link!['product']) {
        continue;
      }
      final values = Map<String, Object?>.of(original.purchase!)
        ..remove('product');
      final signature = canonicalDataJson({
        'purchase': purchase,
        'values': values,
      });
      final ids = unitIds.putIfAbsent(
        signature,
        () => {
          for (var i = 0; i < (original.purchase!['quantity'] as int); i++)
            importedFoodContainerId(purchase, i),
        },
      );
      if (op.targets.every(ids.contains)) result[op.id] = signature;
    }
  }
  return result;
}

/// A receipt birth is an untouched Inbox default. A prefilled birth
/// (container.add revision 3) may also carry the product's usual location and
/// a date estimated from its Keeps for; importers with different catalogs can
/// disagree on those, so they are not part of the claim.
bool _receiptBirthDefaults(FoodOperation op) {
  final details = op.details!;
  if (details.retention.isNotEmpty) return false;
  if (op.link?['prefill'] == true) {
    return details.estimated == (details.expiry != null);
  }
  return details.expiry == null &&
      details.location.isEmpty &&
      details.estimated == false;
}

/// Original source purchase values are immutable even when no new containers
/// were needed. Product matching may differ offline; all receipt facts may not.
void validateFoodReceiptOriginals(Iterable<FoodOperation> operations) {
  final originals = <String, String>{};
  for (final op in operations) {
    if (op.action != FoodAction.purchase || op.purchase?['source'] == null) {
      continue;
    }
    final source = op.purchase!['source'] as Map;
    final id = op.targets.single;
    if (id !=
        importedFoodPurchaseId(
          source['kind'] as String,
          source['key'] as String,
        )) {
      continue;
    }
    final signature = canonicalDataJson(
      Map<String, Object?>.of(op.purchase!)..remove('product'),
    );
    final previous = originals[id];
    if (previous != null && previous != signature) {
      throw const FormatException(
        'A source purchase has conflicting immutable original values.',
      );
    }
    originals[id] = signature;
  }
}

/// Only identical source purchases recorded by distinct installations require
/// cross-claim allocation. Return their original quantities, never edited ones.
Map<String, int> concurrentFoodReceipts(Iterable<FoodOperation> operations) {
  final writers = <String, Set<String>>{};
  final quantities = <String, int>{};
  final signatures = <String, String>{};
  final conflicts = <String>{};
  for (final op in operations) {
    if (op.action != FoodAction.purchase || op.purchase?['source'] == null) {
      continue;
    }
    final source = op.purchase!['source'] as Map;
    final id = op.targets.single;
    if (id !=
        importedFoodPurchaseId(
          source['kind'] as String,
          source['key'] as String,
        )) {
      continue;
    }
    final values = Map<String, Object?>.of(op.purchase!)..remove('product');
    final signature = canonicalDataJson(values);
    if (signatures.containsKey(id) && signatures[id] != signature) {
      conflicts.add(id);
    }
    signatures[id] = signature;
    (writers[id] ??= {}).add(op.id.split(':').first);
    quantities[id] = op.purchase!['quantity'] as int;
  }
  return {
    for (final entry in writers.entries)
      if (entry.value.length > 1 && !conflicts.contains(entry.key))
        entry.key: quantities[entry.key]!,
  };
}

bool sameFoodReceiptClaim(String a, String b, Map<String, String> claims) =>
    claims[a] != null && claims[a] == claims[b];

Never _invalid(String what) => throw FormatException('Invalid food $what.');

void _text(Object? value, int limit, {bool required = false}) {
  if (value is! String ||
      value.length > limit ||
      (required && value.trim().isEmpty) ||
      value.contains('\u0000')) {
    _invalid('text');
  }
}

bool isFoodCivilDate(Object? value) {
  if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    return false;
  }
  final date = DateTime.tryParse(value);
  return date != null &&
      date.year.toString().padLeft(4, '0') == value.substring(0, 4) &&
      date.month.toString().padLeft(2, '0') == value.substring(5, 7) &&
      date.day.toString().padLeft(2, '0') == value.substring(8, 10);
}

/// A store link: an absolute http(s) URL of at most 2,048 bytes.
bool isFoodStoreLink(Object? value) {
  if (value is! String ||
      value.trim() != value ||
      utf8.encode(value).length > 2048) {
    return false;
  }
  final uri = Uri.tryParse(value);
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
}

const _storeNames = {
  'walmart.com': 'Walmart',
  'kroger.com': 'Kroger',
  'target.com': 'Target',
  'amazon.com': 'Amazon',
  'costco.com': 'Costco',
  'samsclub.com': "Sam's Club",
  'aldi.us': 'ALDI',
  'heb.com': 'H-E-B',
  'instacart.com': 'Instacart',
  'traderjoes.com': "Trader Joe's",
  'wholefoodsmarket.com': 'Whole Foods',
  'publix.com': 'Publix',
  'samsungfood.com': 'Samsung Food',
};

/// A store link's readable name: the store for known domains, else the host
/// without `www.`. Never the full URL.
String storeLinkLabel(String link) {
  final host = Uri.tryParse(link)?.host.toLowerCase() ?? '';
  if (host.isEmpty) return link;
  for (final MapEntry(:key, :value) in _storeNames.entries) {
    if (host == key || host.endsWith('.$key')) return value;
  }
  return host.startsWith('www.') ? host.substring(4) : host;
}

void validateFoodProductValues(Map<String, Object?> values) {
  if (values.isEmpty ||
      values.keys.any((k) => !productFieldNames.contains(k))) {
    _invalid('product fields');
  }
  for (final MapEntry(:key, :value) in values.entries) {
    switch (key) {
      case 'name':
        _text(value, 500, required: true);
      case 'brand' || 'size':
        _text(value, 200);
      case 'links':
        if (value is! List ||
            value.length > maximumProductLinks ||
            value.toSet().length != value.length ||
            value.any((link) => !isFoodStoreLink(link))) {
          _invalid('store links');
        }
      case 'minimum':
        if (value != null &&
            (value is! int || value < 0 || value > maximumProductMinimum)) {
          _invalid('minimum');
        }
      case 'keepsFor':
        if (value != null && FoodKeepsFor.fromJson(value) == null) {
          _invalid('keeps for');
        }
      case 'tags':
        if (!isFoodTagList(value)) _invalid('tags');
    }
  }
}

void validateFoodPurchaseValues(
  Map<String, Object?> values, {
  required bool complete,
}) {
  final keys = values.keys.toSet();
  if (keys.any((k) => !purchaseFieldNames.contains(k)) ||
      (complete
          ? !keys.containsAll(_purchaseRequired) || keys.contains('voided')
          : keys.isEmpty || keys.contains('source'))) {
    _invalid('purchase fields');
  }
  for (final MapEntry(:key, :value) in values.entries) {
    final valid = switch (key) {
      'product' => isCanonicalId(value),
      'date' => isFoodCivilDate(value),
      'store' =>
        value is String && value.length <= 200 && !value.contains('\u0000'),
      'amount' => value is int && value >= 0 && value <= 1000000000,
      'currency' => value is String && RegExp(r'^[A-Z]{3}$').hasMatch(value),
      'quantity' => value is int && value >= 1 && value <= 1000,
      'voided' => value is bool,
      _ =>
        value is Map &&
            value.length == 2 &&
            value['kind'] is String &&
            RegExp(r'^[a-z0-9][a-z0-9.-]{0,39}$').hasMatch(value['kind']) &&
            value['key'] is String &&
            (value['key'] as String).isNotEmpty &&
            (value['key'] as String).length <= 200 &&
            !(value['key'] as String).contains('\u0000'),
    };
    if (!valid) _invalid('purchase $key');
  }
}

/// container.add revision 2 requires a product; container.link names a
/// subset of product/purchase, where a null purchase clears the link.
/// `prefill: true` (container.add revision 3) marks a receipt birth that
/// carries a usual location or an estimated date.
void validateFoodLink(Map<String, Object?> values, {required bool creation}) {
  final keys = values.keys.toSet();
  if (keys.remove('prefill') &&
      (!creation || values['prefill'] != true || values['purchase'] == null)) {
    _invalid('container link');
  }
  if (keys.isEmpty ||
      keys.any((k) => k != 'product' && k != 'purchase') ||
      (creation && !keys.contains('product')) ||
      (keys.contains('product') && !isCanonicalId(values['product'])) ||
      (keys.contains('purchase') &&
          !(values['purchase'] == null && !creation) &&
          !isCanonicalId(values['purchase']))) {
    _invalid('container link');
  }
}

/// One receipt line after per-field last-writer-wins.
class FoodPurchase {
  const FoodPurchase({
    required this.id,
    required this.product,
    required this.date,
    required this.store,
    required this.amount,
    required this.currency,
    required this.quantity,
    this.source,
    this.voided = false,
  });
  final String id, product, date, store, currency;
  final int amount, quantity;
  final Map<String, Object?>? source;
  final bool voided;

  /// Cost of one container in minor units (fractional).
  double get unitCost => amount / quantity;

  FoodPurchase _apply(Map<String, Object?> values) => FoodPurchase(
    id: id,
    product: values['product'] as String? ?? product,
    date: values['date'] as String? ?? date,
    store: values['store'] as String? ?? store,
    amount: values['amount'] as int? ?? amount,
    currency: values['currency'] as String? ?? currency,
    quantity: values['quantity'] as int? ?? quantity,
    source: values.containsKey('source')
        ? Map.unmodifiable(values['source'] as Map)
        : source,
    voided: values['voided'] as bool? ?? voided,
  );

  Map<String, Object?> toJson() => {
    'product': product,
    'date': date,
    'store': store,
    'amount': amount,
    'currency': currency,
    'quantity': quantity,
    if (source != null) 'source': source,
  };
}

/// Product-level state folded from non-retracted product-level operations in
/// canonical order: per-field product values, merge aliases and purchases.
class FoodCatalog {
  FoodCatalog._(this.products, this.aliases, this.purchases);
  static final empty = FoodCatalog._(const {}, const {}, const {});

  /// Edited product fields by product ID (merged-away products included).
  final Map<String, Map<String, Object?>> products;

  /// Merged-away product ID to its current root.
  final Map<String, String> aliases;
  final Map<String, FoodPurchase> purchases;
  bool get isEmpty => products.isEmpty && aliases.isEmpty && purchases.isEmpty;

  String resolve(String product) => aliases[product] ?? product;

  /// Same product-level state (for view reuse after a full re-admission).
  bool equivalent(FoodCatalog other) =>
      identical(this, other) ||
      (isEmpty && other.isEmpty) ||
      _signature == other._signature;
  late final String _signature = canonicalDataJson({
    'products': products,
    'aliases': aliases,
    'purchases': {
      for (final p in purchases.values)
        p.id: {...p.toJson(), 'voided': p.voided},
    },
  });

  /// Product IDs referenced by any edit or merge.
  bool knows(String product) =>
      products.containsKey(product) || aliases.containsKey(product);

  /// Purchases by resolved product, newest first (date, then ID).
  late final Map<String, List<FoodPurchase>> purchasesByProduct = () {
    final result = <String, List<FoodPurchase>>{};
    for (final purchase in purchases.values) {
      (result[resolve(purchase.product)] ??= []).add(purchase);
    }
    for (final list in result.values) {
      list.sort((a, b) {
        final date = b.date.compareTo(a.date);
        return date != 0 ? date : b.id.compareTo(a.id);
      });
    }
    return result;
  }();

  /// [ordered] holds non-retracted product-level operations in canonical
  /// order. Later operations win each field.
  factory FoodCatalog.build(Iterable<FoodOperation> ordered) {
    final operations = ordered.toList();
    validateFoodReceiptOriginals(operations);
    final products = <String, Map<String, Object?>>{};
    final aliases = <String, String>{};
    final purchases = <String, FoodPurchase>{};
    final pendingEdits = <String, Map<String, Object?>>{};
    String resolve(String id) => aliases[id] ?? id;
    for (final op in operations) {
      final target = op.targets.single;
      switch (op.action) {
        case FoodAction.product:
          (products[target] ??= {}).addAll(op.product!);
        case FoodAction.merge:
          final source = resolve(target), into = resolve(op.into!);
          if (source == into) continue;
          aliases[source] = into;
          for (final entry in aliases.entries.toList()) {
            if (entry.value == source) aliases[entry.key] = into;
          }
        case FoodAction.purchase:
          final previous = purchases[target];
          final values = op.purchase!;
          purchases[target] = previous != null
              ? previous._apply(values)
              : FoodPurchase(
                  id: target,
                  product: values['product'] as String,
                  date: values['date'] as String,
                  store: values['store'] as String,
                  amount: values['amount'] as int,
                  currency: values['currency'] as String,
                  quantity: values['quantity'] as int,
                  source: values['source'] == null
                      ? null
                      : Map.unmodifiable(values['source'] as Map),
                )._apply(pendingEdits.remove(target) ?? const {});
        case FoodAction.purchaseEdit:
          final previous = purchases[target];
          if (previous != null) {
            purchases[target] = previous._apply(op.purchase!);
          } else {
            (pendingEdits[target] ??= {}).addAll(op.purchase!);
          }
        default:
          throw ArgumentError('Not a product-level Food operation.');
      }
      if (products.length + aliases.length > maximumFoodProducts) {
        throw const FormatException('Too many food products.');
      }
      if (purchases.length + pendingEdits.length > maximumFoodPurchases) {
        throw const FormatException('Too many food purchases.');
      }
    }
    return FoodCatalog._(
      Map<String, Map<String, Object?>>.unmodifiable({
        for (final e in products.entries)
          e.key: Map<String, Object?>.unmodifiable(e.value),
      }),
      Map<String, String>.unmodifiable(aliases),
      Map<String, FoodPurchase>.unmodifiable(purchases),
    );
  }

  /// Displayed details: product fields over the container's own.
  FoodDetails overlay(FoodDetails own, String root) {
    final fields = products[root];
    if (fields == null) return own;
    final name = fields['name'] as String?,
        brand = fields['brand'] as String?,
        size = fields['size'] as String?;
    if ((name == null || name == own.name) &&
        (brand == null || brand == own.brand) &&
        (size == null || size == own.size)) {
      return own;
    }
    return FoodDetails(
      name: name ?? own.name,
      brand: brand ?? own.brand,
      expiry: own.expiry,
      estimated: own.estimated,
      retention: own.retention,
      location: own.location,
      size: size ?? own.size,
    );
  }
}

/// Derived product figures for the editor and Running low.
class FoodProductSummary {
  FoodProductSummary({
    required this.id,
    required this.name,
    required this.brand,
    required this.size,
    required this.links,
    required this.minimum,
    this.keepsFor,
    this.tags = const [],
    required this.onHand,
    required this.containers,
    required this.purchases,
  });
  final String id, name, brand, size;
  final List<String> links;
  final int? minimum;

  /// Shelf life of fresh food with no printed date; null for everything else.
  final FoodKeepsFor? keepsFor;

  /// Paths such as `Snacks > Candy`; parents are implied, not listed.
  final List<String> tags;

  /// Non-deleted containers (decision 5), and every container.
  final int onHand, containers;

  /// Non-voided purchases, newest first.
  final List<FoodPurchase> purchases;
  bool get runningLow => minimum != null && onHand < minimum!;
  FoodPurchase? get last => purchases.firstOrNull;

  /// Median of up to 5 purchases in the newest purchase's currency, within
  /// 12 months of today; at least 2 same-currency purchases (decision 10).
  double? typicalUnitCost(DateTime today) {
    final cutoff = DateTime.utc(today.year - 1, today.month, today.day);
    final recent = purchases
        .where(
          (p) =>
              p.currency == last?.currency &&
              !DateTime.parse('${p.date}T00:00:00Z').isBefore(cutoff),
        )
        .take(5)
        .map((p) => p.unitCost)
        .toList();
    if (recent.length < 2) return null;
    recent.sort();
    final middle = recent.length ~/ 2;
    return recent.length.isOdd
        ? recent[middle]
        : (recent[middle - 1] + recent[middle]) / 2;
  }

  FoodDetails get description =>
      FoodDetails(name: name, brand: brand, size: size);
}

/// Money in minor units, e.g. \$3.48 (USD) or 3.48 EUR.
String foodMoney(double minorUnits, String currency) {
  final value = (minorUnits / 100).toStringAsFixed(2);
  return currency == 'USD' ? '\$$value' : '$value $currency';
}

String _normal(String value) => value.trim().toLowerCase();
String foodDescriptionKey(String name, String brand, String size) =>
    canonicalDataJson([_normal(name), _normal(brand), _normal(size)]);

/// Product changes requested with a Food edit: [changes] holds only changed
/// fields (name/brand/size, and links/minimum from the single-row editor).
/// `addTags` and `removeTags` are tag lists applied to each product's own tags.
class FoodProductChange {
  const FoodProductChange({this.roots = const [], this.changes = const {}});
  final List<String> roots;
  final Map<String, Object?> changes;
  bool get isEmpty => roots.isEmpty || changes.isEmpty;
}

/// One product-level step of a planned edit.
sealed class FoodProductStep {
  const FoodProductStep();
}

class FoodProductEdit extends FoodProductStep {
  FoodProductEdit(this.product, Map<String, Object?> values)
    : values = Map.unmodifiable(values);
  final String product;
  final Map<String, Object?> values;
}

class FoodProductMerge extends FoodProductStep {
  const FoodProductMerge(this.source, this.into);
  final String source, into;
}

/// Plans product changes. [changes] holds only the fields the user changed:
/// name/brand/size and, from the single-row editor, links/minimum/keepsFor
/// (keepsFor as its JSON object, or null to clear), and addTags/removeTags,
/// which change each product's own tags. Products
/// whose resulting descriptions coincide with each other, or with another
/// existing product, merge (decisions 2 and 4), unless only tags change:
/// tagging a selection never merges foods.
List<FoodProductStep> planFoodProductChanges(
  FoodState state,
  List<String> roots,
  Map<String, Object?> changes,
) {
  final products = state.products;
  final selected = roots.toSet();
  final tagsOnly = foodChangesOnlyTags(changes);
  final steps = <FoodProductStep>[];
  final groups = <String, List<FoodProductSummary>>{};
  for (final root in roots) {
    final product = products[root];
    if (product == null || state.catalog.resolve(root) != root) {
      throw const FormatException(
        'This product changed or merged while editing. Keep your draft and reopen the current product.',
      );
    }
    final name = changes['name'] as String? ?? product.name,
        brand = changes['brand'] as String? ?? product.brand,
        size = changes['size'] as String? ?? product.size;
    (groups[tagsOnly ? root : foodDescriptionKey(name, brand, size)] ??= [])
        .add(product);
  }
  for (final MapEntry(key: description, value: members) in groups.entries) {
    final outside = state.productsByDescription[description]
        ?.where((p) => !selected.contains(p.id))
        .firstOrNull;
    // Keep the identity with the most containers (lowest ID on a tie), so the
    // fewest containers change product.
    final target =
        outside ??
        members.reduce(
          (a, b) =>
              b.containers > a.containers ||
                  (b.containers == a.containers && b.id.compareTo(a.id) < 0)
              ? b
              : a,
        );
    final sources = members.where((p) => p.id != target.id).toList();
    final values = <String, Object?>{};
    if (outside == null) {
      for (final (field, current) in [
        ('name', target.name),
        ('brand', target.brand),
        ('size', target.size),
      ]) {
        final next = changes[field] as String?;
        if (next != null && next != current) values[field] = next;
      }
    }
    if (changes.containsKey('links') &&
        canonicalDataJson(changes['links']) !=
            canonicalDataJson(target.links)) {
      values['links'] = changes['links'];
    }
    if (changes.containsKey('minimum') &&
        changes['minimum'] != target.minimum) {
      values['minimum'] = changes['minimum'];
    }
    if (changes.containsKey('keepsFor')) {
      if (changes['keepsFor'] != null &&
          FoodKeepsFor.fromJson(changes['keepsFor']) == null) {
        _invalid('keeps for');
      }
      if (FoodKeepsFor.fromJson(changes['keepsFor']) != target.keepsFor) {
        values['keepsFor'] = changes['keepsFor'];
      }
    } else if (target.keepsFor == null) {
      // A merge keeps the shelf life only the merged-away product had.
      final kept = sources.map((p) => p.keepsFor).nonNulls.firstOrNull;
      if (kept != null) values['keepsFor'] = kept.toJson();
    }
    final addTags = changes['addTags'] as List? ?? const [],
        removeTags = changes['removeTags'] as List? ?? const [];
    if (addTags.isNotEmpty || removeTags.isNotEmpty || sources.isNotEmpty) {
      // A merge keeps the tags of every product it joins.
      final tags = changeFoodTags(
        [...target.tags, for (final source in sources) ...source.tags],
        add: addTags.cast(),
        remove: removeTags.cast(),
      );
      if (canonicalDataJson(tags) != canonicalDataJson(target.tags)) {
        values['tags'] = tags;
      }
    }
    // The first edit of an implicit product, or a merge into it, records its
    // description so it no longer depends on any container's own fields.
    if (values.isNotEmpty || sources.isNotEmpty) {
      _describeFoodProduct(state, target, values);
    }
    if (values.isNotEmpty) steps.add(FoodProductEdit(target.id, values));
    for (final source in sources) {
      steps.add(FoodProductMerge(source.id, target.id));
    }
  }
  return steps;
}

bool foodChangesOnlyTags(Map<String, Object?> changes) =>
    changes.isNotEmpty &&
    changes.keys.every((k) => k == 'addTags' || k == 'removeTags');

void _describeFoodProduct(
  FoodState state,
  FoodProductSummary product,
  Map<String, Object?> values,
) {
  if (state.catalog.products.containsKey(product.id)) return;
  values.putIfAbsent('name', () => product.name);
  values.putIfAbsent('brand', () => product.brand);
  values.putIfAbsent('size', () => product.size);
}

/// Tag changes for a list of foods as product edits for one action; foods
/// whose tags stay the same plan nothing.
List<FoodProductEdit> planFoodTags(
  FoodState state,
  Map<String, List<String> Function(List<String> tags)> changes,
) {
  final steps = <FoodProductEdit>[];
  final seen = <String>{};
  for (final MapEntry(:key, :value) in changes.entries) {
    final product = state.products[state.catalog.resolve(key)];
    if (product == null) throw FormatException('Unknown product $key.');
    if (!seen.add(product.id)) {
      throw const FormatException('A product is listed twice.');
    }
    final tags = value(product.tags);
    if (canonicalDataJson(tags) == canonicalDataJson(product.tags)) continue;
    final values = <String, Object?>{'tags': tags};
    _describeFoodProduct(state, product, values);
    steps.add(FoodProductEdit(product.id, values));
  }
  return steps;
}

/// Renames or moves [from] and everything below it on every food, or takes
/// it off when [to] is null. Foods with nothing in stock are included, so a
/// later purchase doesn't bring the old tag back.
List<FoodProductEdit> planFoodTagRename(
  FoodState state,
  String from,
  String? to,
) => planFoodTags(state, {
  for (final product in state.products.values)
    if (product.tags.any((t) => foodTagWithin(t, from)))
      product.id: (tags) => renameFoodTag(tags, from, to),
});

/// One line of a shelf-life list: an existing product by ID, or a
/// description that may not have a product yet (cut or cooked food).
class FoodKeepsForEntry {
  const FoodKeepsForEntry({this.product, this.description, this.keepsFor});
  final String? product;
  final FoodDetails? description;

  /// Null clears the product's Keeps for.
  final FoodKeepsFor? keepsFor;
}

/// Plans a list of Keeps for values as product edits for one action
/// (design/food-shelf-life.md, Seed data). A description without a product
/// becomes a product with no containers, so Add suggests it and dates it.
/// Entries that already hold their value plan nothing.
List<FoodProductEdit> planFoodKeepsFor(
  FoodState state,
  List<FoodKeepsForEntry> entries,
) {
  final steps = <FoodProductEdit>[];
  final seen = <String>{};
  for (final entry in entries) {
    final description = entry.description;
    if ((entry.product == null) == (description == null)) {
      _invalid('shelf-life entry');
    }
    var root = entry.product == null
        ? null
        : state.catalog.resolve(entry.product!);
    if (root != null && !state.products.containsKey(root)) {
      throw FormatException('Unknown product ${entry.product}.');
    }
    if (description != null) {
      description.validate();
      root = state
          .productsByDescription[foodDescriptionKey(
            description.name,
            description.brand,
            description.size,
          )]
          ?.first
          .id;
    }
    final Map<String, Object?> values;
    if (root != null) {
      values =
          planFoodProductChanges(
            state,
            [root],
            {'keepsFor': entry.keepsFor?.toJson()},
          ).whereType<FoodProductEdit>().firstOrNull?.values ??
          const {};
    } else {
      if (entry.keepsFor == null) continue;
      // A renamed or merged-away product keeps its derived ID.
      final implicit = implicitFoodProductId(description!);
      root = state.catalog.knows(implicit)
          ? const Uuid().v5(
              foodProductNamespace,
              'tandemlog:food-product:shelf-life:v1\n'
              '${canonicalDataJson([description.name, description.brand, description.size])}',
            )
          : implicit;
      values = {
        'name': description.name,
        'brand': description.brand,
        'size': description.size,
        if (entry.keepsFor != null) 'keepsFor': entry.keepsFor!.toJson(),
      };
    }
    if (!seen.add(root)) {
      throw const FormatException('A product is listed twice.');
    }
    if (values.isNotEmpty) steps.add(FoodProductEdit(root, values));
  }
  return steps;
}

/// How an Add or import attaches new containers to a product.
class FoodAddPlan {
  const FoodAddPlan({this.product, this.create});

  /// Explicit product link; null writes container.add revision 1 (implicit).
  final String? product;

  /// Values of a new explicit product to create in the same action.
  final Map<String, Object?>? create;
}

/// Matches typed name/brand/size against existing products (trimmed,
/// case-insensitive; most containers wins a tie). [preferred] keeps Add
/// another on its row's product while the description still matches.
FoodAddPlan planFoodAdd(
  FoodState state,
  FoodDetails details, {
  String? preferred,
  String Function()? newId,
}) {
  final key = foodDescriptionKey(details.name, details.brand, details.size);
  if (!state.usesProducts && preferred == null) {
    // Every product is implicit: one pass over cached description keys, with
    // no product summaries or derived IDs unless the case differs.
    final counts = <String, (FoodDetails, int)>{};
    for (final c in state.containers) {
      if (c.descriptionKey != key) continue;
      final own = c.ownDetails;
      if (own.name == details.name &&
          own.brand == details.brand &&
          own.size == details.size) {
        return const FoodAddPlan();
      }
      final exact = canonicalDataJson([own.name, own.brand, own.size]);
      final seen = counts[exact];
      counts[exact] = (own, (seen?.$2 ?? 0) + 1);
    }
    if (counts.isEmpty) return const FoodAddPlan();
    final best = counts.values.reduce((a, b) => b.$2 > a.$2 ? b : a);
    return FoodAddPlan(product: implicitFoodProductId(best.$1));
  }
  final implicit = implicitFoodProductId(details);
  FoodProductSummary? match;
  if (preferred != null) {
    final product = state.products[state.catalog.resolve(preferred)];
    if (product != null &&
        foodDescriptionKey(product.name, product.brand, product.size) == key) {
      match = product;
    }
  }
  match ??= state.productsByDescription[key]?.first;
  if (match != null) {
    return state.catalog.resolve(implicit) == match.id
        ? const FoodAddPlan()
        : FoodAddPlan(product: match.id);
  }
  // A renamed or merged-away product keeps its derived ID; a new product with
  // that old description needs its own identity.
  if (state.catalog.knows(implicit)) {
    return FoodAddPlan(
      product: (newId ?? () => const Uuid().v4())(),
      create: {
        'name': details.name,
        'brand': details.brand,
        'size': details.size,
      },
    );
  }
  return const FoodAddPlan();
}
