import '../domain/event.dart' show EventClock;
import '../domain/layered_map.dart';
import 'food_record.dart';
import 'inventory.dart';

/// Complete semantic admission shared by legacy and unified storage. Unknown
/// dependencies stay pending; a transport's physical order never admits them.
FoodAdmission admitFoodRecords(
  List<FoodRecord> records, {
  int maximumContainers = 100000,
  Map<String, String> legacyOwners = const {},
}) {
  validateFoodReceiptOriginals(records.map((r) => r.operation));
  final byId = {for (final r in records) r.id: r};
  final targetSets = {
    for (final r in records) r.id: r.operation.targets.toSet(),
  };
  final claims = foodReceiptBirthClaims(records.map((r) => r.operation));
  final births = <String, FoodRecord>{};
  for (final record in records) {
    if (record.operation.action != FoodAction.add) continue;
    for (final id in record.operation.targets) {
      final previous = births[id];
      if (previous != null &&
          !sameFoodReceiptClaim(previous.id, record.id, claims)) {
        throw const FormatException(
          'A physical food container has different creation records.',
        );
      }
      if (previous == null ||
          compareFoodOperations(record.operation, previous.operation) < 0) {
        births[id] = record;
      }
    }
    if (births.length > maximumContainers) {
      throw const FormatException('Too many food containers.');
    }
  }
  final dependencies = <String, List<String>>{};
  for (final r in records) {
    final refs = <String>{
      ...r.createdWith.values,
      ...r.operation.observedDeletes,
      ...r.operation.observedEdits,
      if (r.operation.retracts != null) r.operation.retracts!,
    };
    _validateReferences(r, byId, targetSets, births, legacyOwners, claims);
    dependencies[r.id] = refs.toList();
  }
  final ordered = records.toList()
    ..sort((a, b) {
      final clock = a.clock.compareTo(b.clock);
      if (clock != 0) return clock;
      final writer = a.writer.compareTo(b.writer);
      return writer != 0 ? writer : a.sequence.compareTo(b.sequence);
    });
  final ready = <String>{}, operations = <FoodOperation>[];
  for (final r in ordered) {
    if (dependencies[r.id]!.every(ready.contains)) {
      ready.add(r.id);
      operations.add(r.operation);
    }
  }
  return FoodAdmission._(
    projectFood(operations, legacyOwners: legacyOwners),
    LayeredMap.owning(births),
    Set.unmodifiable(ready),
    ready.length == byId.length
        ? _FoodAdmissionIndex(records, legacyOwners, maximumContainers)
        : null,
  );
}

void _validateReferences(
  FoodRecord r,
  Map<String, FoodRecord> byId,
  Map<String, Set<String>> targetSets,
  Map<String, FoodRecord> births,
  Map<String, String> legacyOwners,
  Map<String, String> claims,
) {
  if (r.operation.action == FoodAction.undo) {
    final basis = byId[r.operation.retracts];
    if (basis != null &&
        (basis.operation.action == FoodAction.undo ||
            (basis.writer != r.writer &&
                !(r.unified &&
                    r.operation.undoOwner == r.writer &&
                    legacyOwners[basis.writer] == r.writer)) ||
            basis.sequence >= r.sequence ||
            basis.clock >= r.clock ||
            basis.operation.targets.length != r.operation.targets.length ||
            !r.operation.targets.every(targetSets[basis.id]!.contains) ||
            (basis.operation.action.productLevel
                ? r.createdWith.isNotEmpty
                : r.createdWith.length != r.operation.targets.length))) {
      throw const FormatException(
        'Food Undo reference has wrong kind, writer, targets or clock.',
      );
    }
  }
  for (final entry in r.createdWith.entries) {
    final basis = byId[entry.value];
    if (basis != null &&
        (basis.operation.action != FoodAction.add ||
            !targetSets[basis.id]!.contains(entry.key) ||
            basis.clock >= r.clock ||
            (births[entry.key]?.id != basis.id &&
                !sameFoodReceiptClaim(
                  births[entry.key]!.id,
                  basis.id,
                  claims,
                )))) {
      throw const FormatException('Food target creation basis is invalid.');
    }
  }
  for (final (refs, kind) in [
    (r.operation.observedDeletes, FoodAction.remove),
    (r.operation.observedEdits, FoodAction.edit),
  ]) {
    for (final ref in refs) {
      final basis = byId[ref];
      if (basis == null) continue;
      if (basis.operation.action != kind ||
          basis.clock >= r.clock ||
          !r.operation.targets.every(targetSets[basis.id]!.contains) ||
          (kind == FoodAction.edit && basis.operation.contents == null)) {
        throw const FormatException(
          'Food observed reference has wrong kind, target or clock.',
        );
      }
    }
  }
}

class _FoodAdmissionIndex {
  _FoodAdmissionIndex(
    List<FoodRecord> records,
    Map<String, String> owners,
    this.maximumContainers,
  ) : legacyOwners = Map.unmodifiable(owners),
      byId = LayeredMap.owning({for (final r in records) r.id: r}),
      targets = LayeredMap.owning({
        for (final r in records)
          r.id: Set<String>.unmodifiable(r.operation.targets),
      }),
      byTarget = _indexTargets(records),
      retractions = LayeredMap.owning({
        for (final record in records)
          if (record.operation.action == FoodAction.undo)
            record.operation.retracts!: true,
      }),
      concurrentReceipts = Set.unmodifiable(
        concurrentFoodReceipts(records.map((r) => r.operation)).keys,
      ),
      receiptClaims = LayeredMap.owning(
        foodReceiptBirthClaims(records.map((r) => r.operation)),
      ),
      productRecords = List.unmodifiable(
        records.where((r) => r.operation.action.productLevel),
      ),
      maximumClock = records.isEmpty
          ? null
          : records.map((r) => r.clock).reduce((a, b) => a > b ? a : b);
  _FoodAdmissionIndex._updated(
    this.byId,
    this.targets,
    this.byTarget,
    this.maximumClock,
    _FoodAdmissionIndex context,
    this.retractions,
    this.productRecords,
    this.receiptClaims,
  ) : concurrentReceipts = context.concurrentReceipts,
      legacyOwners = context.legacyOwners,
      maximumContainers = context.maximumContainers;
  final Map<String, String> legacyOwners;
  final int maximumContainers;

  /// These grow with the whole history, so an append adds to them in layers
  /// instead of copying them.
  final LayeredMap<String, FoodRecord> byId;
  final LayeredMap<String, Set<String>> targets;
  final LayeredMap<String, List<FoodRecord>> byTarget;

  /// Keyed by the retracted operation.
  final LayeredMap<String, bool> retractions;
  final LayeredMap<String, String> receiptClaims;
  final Set<String> concurrentReceipts;

  /// Product-level records, for refolding the catalog after product changes.
  final List<FoodRecord> productRecords;
  final EventClock? maximumClock;
  static LayeredMap<String, List<FoodRecord>> _indexTargets(
    List<FoodRecord> records,
  ) {
    final result = <String, List<FoodRecord>>{};
    for (final r in records) {
      for (final target in r.operation.targets) {
        (result[target] ??= []).add(r);
      }
    }
    return LayeredMap.owning(
      result.map(
        (key, value) => MapEntry(key, List<FoodRecord>.unmodifiable(value)),
      ),
    );
  }
}

/// Reuse only a fully admitted immutable base. New records cannot retroactively
/// resolve pending old dependencies. Keep original bulk target sets in every
/// validation and affected-container projection.
FoodAdmission? appendReadyFoodRecords(
  FoodAdmission base,
  List<FoodRecord> delta, {
  int maximumContainers = 100000,
  Map<String, String> legacyOwners = const {},
}) {
  final index = base._index;
  if (index == null ||
      base.readyIds.length != index.byId.length ||
      maximumContainers != index.maximumContainers ||
      legacyOwners.length != index.legacyOwners.length ||
      legacyOwners.entries.any((e) => index.legacyOwners[e.key] != e.value)) {
    return null;
  }
  if (delta.any((r) => index.byId.containsKey(r.id))) {
    throw const FormatException('Food append reuses an operation identity.');
  }
  if (delta.isEmpty) return base;
  if (index.maximumClock != null &&
      delta.any((r) => r.clock <= index.maximumClock!)) {
    return null;
  }
  // A newly arriving second receipt claim, or a mutation of an already
  // concurrent receipt's containers, can change its derived unit allocation.
  // Refold that rare case in full; ordinary histories retain incremental saves.
  final seenPurchases = <String>{};
  for (final record in delta) {
    final operation = record.operation;
    if (operation.action == FoodAction.purchase &&
        (!seenPurchases.add(operation.targets.single) ||
            (index.byTarget[operation.targets.single] ?? const <FoodRecord>[])
                .any((r) => r.operation.action == FoodAction.purchase))) {
      return null;
    }
    if (index.concurrentReceipts.isEmpty) continue;
    final basis = operation.action == FoodAction.undo
        ? index.byId[operation.retracts]?.operation
        : operation;
    if (basis != null &&
        (index.concurrentReceipts.contains(basis.link?['purchase']) ||
            (basis.action.productLevel &&
                basis.targets.any(index.concurrentReceipts.contains)))) {
      return null;
    }
    for (final target in operation.targets) {
      if ((index.byTarget[target] ?? const <FoodRecord>[]).any(
        (r) => index.concurrentReceipts.contains(r.operation.link?['purchase']),
      )) {
        return null;
      }
    }
  }
  final newRecords = <String, FoodRecord>{};
  final newTargets = <String, Set<String>>{};
  final newBirths = <String, FoodRecord>{};
  final affected = <String>{};
  final claims = index.receiptClaims.adding(
    foodReceiptBirthClaims(delta.map((r) => r.operation)),
  );
  for (final record in delta) {
    record.operation.validate();
    if (newRecords.containsKey(record.id)) {
      throw const FormatException('Food append reuses an operation identity.');
    }
    newRecords[record.id] = record;
    newTargets[record.id] = Set.unmodifiable(record.operation.targets);
    affected.addAll(record.operation.targets);
    if (record.operation.action == FoodAction.add) {
      for (final target in record.operation.targets) {
        final previous = newBirths[target] ?? base.births[target];
        if (previous != null) {
          if (!sameFoodReceiptClaim(previous.id, record.id, claims)) {
            throw const FormatException(
              'A physical food container has different creation records.',
            );
          }
          return null; // Full admission retains all receipt birth bases.
        }
        newBirths[target] = record;
      }
      if (base.births.length + newBirths.length > maximumContainers) {
        throw const FormatException('Too many food containers.');
      }
    }
  }
  final byId = index.byId.adding(newRecords);
  final targets = index.targets.adding(newTargets);
  final births = base._births.adding(newBirths);
  // Every record of a fully admitted base is ready; of the new ones, those
  // already passed in canonical order.
  final ready = <String>{};
  final ordered = delta.toList()
    ..sort((a, b) {
      final clock = a.clock.compareTo(b.clock);
      return clock != 0 ? clock : a.id.compareTo(b.id);
    });
  for (final r in ordered) {
    _validateReferences(r, byId, targets, births, legacyOwners, claims);
    final refs = {
      ...r.createdWith.values,
      ...r.operation.observedDeletes,
      ...r.operation.observedEdits,
      if (r.operation.retracts != null) r.operation.retracts!,
    };
    if (!refs.every((id) => index.byId.containsKey(id) || ready.contains(id))) {
      return null;
    }
    ready.add(r.id);
  }
  final added = <String, List<FoodRecord>>{};
  for (final record in delta) {
    for (final target in targets[record.id]!) {
      (added[target] ??= []).add(record);
    }
  }
  final byTarget = index.byTarget.adding({
    for (final target in affected)
      target: List.unmodifiable([
        ...?index.byTarget[target],
        ...added[target]!,
      ]),
  });
  final history = <String, FoodOperation>{};
  for (final target in affected) {
    for (final record in byTarget[target]!) {
      history[record.id] = record.operation;
    }
  }
  final retractions = index.retractions.adding({
    for (final record in ordered)
      if (record.operation.action == FoodAction.undo)
        record.operation.retracts!: true,
  });
  final productChange = ordered.any(
    (r) =>
        r.operation.action.productLevel ||
        (r.operation.action == FoodAction.undo &&
            byId[r.operation.retracts]!.operation.action.productLevel),
  );
  final productRecords = !productChange
      ? index.productRecords
      : List<FoodRecord>.unmodifiable([
          ...index.productRecords,
          ...ordered.where((r) => r.operation.action.productLevel),
        ]);
  // A product-level change filters/sorts all retained product history, rebuilds
  // the full catalog and re-resolves every container; container-only changes
  // reuse the catalog. This is not per-product incremental refolding.
  final catalog = !productChange
      ? base.state.catalog
      : FoodCatalog.build(
          productRecords
              .where((r) => !retractions.containsKey(r.id))
              .map((r) => r.operation)
              .toList()
            ..sort(compareFoodOperations),
        );
  final changed = projectFood(
    history.values,
    legacyOwners: legacyOwners,
    catalog: catalog,
    receiptClaims: claims,
  );
  final containers = productChange
      ? [
          for (final c in base.state.containers)
            if (!affected.contains(c.id)) c.withCatalog(catalog),
          ...changed.containers.where((c) => affected.contains(c.id)),
        ]
      : [
          ...base.state.containers.where((c) => !affected.contains(c.id)),
          ...changed.containers.where((c) => affected.contains(c.id)),
        ];
  containers.sort((a, b) => a.id.compareTo(b.id));
  return FoodAdmission._(
    FoodState(containers, catalog: catalog),
    births,
    MapKeySet(byId),
    _FoodAdmissionIndex._updated(
      byId,
      targets,
      byTarget,
      ordered.last.clock,
      index,
      retractions,
      productRecords,
      claims,
    ),
  );
}

class FoodAdmission {
  FoodAdmission(
    FoodState state,
    Map<String, FoodRecord> births,
    Set<String> readyIds,
  ) : this._(
        state,
        LayeredMap.owning(Map.of(births)),
        Set.unmodifiable(readyIds),
        null,
      );

  /// [readyIds] is unmodifiable already.
  FoodAdmission._(this.state, this._births, this.readyIds, this._index);
  final _FoodAdmissionIndex? _index;
  final LayeredMap<String, FoodRecord> _births;
  final FoodState state;
  Map<String, FoodRecord> get births => _births;
  final Set<String> readyIds;

  /// Null means the full ready index is unavailable; callers retain their
  /// existing ready-record fallback. Hash identity is the semantic reference
  /// hash, including sealed imported records whose integrity hash differs.
  bool? confirmsReadyRecord(FoodRecord record) {
    final index = _index;
    if (index == null) return null;
    return readyIds.contains(record.id) &&
        index.byId[record.id]?.hash == record.hash;
  }

  /// Only a fully ready canonical graph can certify an existing retraction.
  bool? hasReadyRetraction(String operation) =>
      _index?.retractions.containsKey(operation);
}

/// A local admission memo is bound to exact bytes, not a persisted digest.
/// Hash only the shape for bucket selection; equality checks every ID/raw pair.
/// This avoids serializing and hashing the whole Food history on each open.
final class FoodAdmissionInput {
  FoodAdmissionInput(this.manifest, Map<String, String> records)
    : records = Map.unmodifiable(records);
  final String manifest;
  final Map<String, String> records;
  @override
  int get hashCode => Object.hash(manifest, records.length);
  @override
  bool operator ==(Object other) =>
      other is FoodAdmissionInput &&
      manifest == other.manifest &&
      records.length == other.records.length &&
      records.entries.every((e) => other.records[e.key] == e.value);
}
