import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'package:crypto/crypto.dart';
import '../domain/event.dart';
import '../domain/time_zone_policy.dart';
import 'unified_record.dart';

String bytesDigest(List<int> bytes) => sha256.convert(bytes).toString();

void assertWorkspaceTaskTimeZonePolicy(
  LogEvent event,
  TimeZoneNamePolicy policy,
) {
  try {
    policy.assertTaskEventAllowed(event);
  } on FormatException catch (e) {
    throw FormatFailure(e.message.toString());
  }
}

/// Immutable normalized bootstrap. Source bytes and conversion proofs belong to
/// the offline conversion report, never to a second runtime storage backend.
class UnifiedManifest {
  UnifiedManifest(
    this.space,
    this.epoch,
    this.sourceDigest,
    Map<String, Map<String, dynamic>> owners,
    Map<String, String> referenceAuthors, {
    Map<String, Map<String, dynamic>> anchored = const {},
    List<Map<String, dynamic>> conversions = const [],
  }) : anchored = Map.unmodifiable(
         anchored.map(
           (k, v) => MapEntry(k, Map<String, dynamic>.unmodifiable(v)),
         ),
       ),
       conversions = List.unmodifiable(conversions.map(_frozenConversion)),
       owners = Map.unmodifiable(
         owners.map(
           (k, v) => MapEntry(k, Map<String, dynamic>.unmodifiable(v)),
         ),
       ),
       referenceAuthors = Map.unmodifiable(referenceAuthors) {
    if (!isCanonicalId(space) ||
        !isCanonicalId(epoch) ||
        !isEventHash(sourceDigest) ||
        owners.isEmpty ||
        owners.length > 256 ||
        owners.keys.any((id) => !isCanonicalId(id)) ||
        referenceAuthors.length > 512 ||
        referenceAuthors.entries.any(
          (e) => !isCanonicalId(e.key) || !owners.containsKey(e.value),
        ) ||
        anchored.isEmpty != conversions.isEmpty ||
        anchored.length > 256 ||
        anchored.entries.any(
          (e) =>
              !isCanonicalId(e.key) ||
              !_validAnchored(e.value, owners[e.key]?['count'] ?? 0),
        ) ||
        conversions.length > 16 ||
        conversions.any((c) => !_validConversion(c, epoch)) ||
        conversions.map((c) => c['from']).toSet().length !=
            conversions.length) {
      throw FormatFailure('Invalid normalized workspace manifest.');
    }
    for (final entry in owners.entries) {
      final p = entry.value;
      if (p.length != 3 ||
          p['count'] is! int ||
          p['count'] < 0 ||
          p['count'] > 9007199254740991 ||
          !isEventHash(p['head']) ||
          !isEventHash(p['digest']) ||
          p['count'] == 0 &&
              (p['head'] != unifiedGenesis(space, epoch, entry.key) ||
                  p['digest'] != bytesDigest(const []))) {
        throw FormatFailure('Invalid normalized bootstrap prefix.');
      }
    }
  }
  static Map<String, dynamic> _frozenConversion(Map<String, dynamic> c) =>
      Map<String, dynamic>.unmodifiable({
        for (final e in c.entries)
          e.key: e.value is Map
              ? Map<String, dynamic>.unmodifiable(
                  (e.value as Map).map(
                    (k, v) => MapEntry(
                      k as String,
                      v is Map ? Map<String, dynamic>.unmodifiable(v) : v,
                    ),
                  ),
                )
              : e.value,
      });

  static bool _validCount(Object? c, int minimum) =>
      c is int && c >= minimum && c <= 9007199254740991;

  static bool _validAnchored(Object? a, Object? historical) =>
      a is Map &&
      a.length == 2 &&
      historical is int &&
      _validCount(a['count'], historical < 1 ? 1 : historical) &&
      isEventHash(a['head']);

  static bool _validConversion(Object? c, String epoch) {
    if (c is! Map || c.length != 2) return false;
    final from = c['from'], sources = c['sources'];
    return from is String &&
        isCanonicalId(from) &&
        from != epoch &&
        sources is Map &&
        sources.length <= 256 &&
        sources.entries.every(
          (e) =>
              e.key is String &&
              isCanonicalId(e.key as String) &&
              e.value is Map &&
              (e.value as Map).length == 2 &&
              _validCount((e.value as Map)['count'], 0) &&
              isEventHash((e.value as Map)['head']),
        );
  }

  final String space, epoch, sourceDigest;

  /// Per writer whose first records came from a format conversion (v6): that
  /// anchored prefix `{count, head}`. Those records keep their operations'
  /// original anchors; later records never carry anchors.
  final Map<String, Map<String, dynamic>> anchored;

  /// Every format conversion this workspace went through, oldest first (v6):
  /// `{from, sources}` with the epoch converted from and, per writer, the
  /// `{count, head}` of its history in that epoch. A profile bound to any
  /// listed epoch compares its own protected head with that entry on its
  /// first open (adoption check). A later conversion appends an entry.
  final List<Map<String, dynamic>> conversions;
  int anchoredCount(String writer) => anchored[writer]?['count'] as int? ?? 0;
  String? anchoredHead(String writer) => anchored[writer]?['head'] as String?;

  /// The conversion from [epoch], or null if this workspace never was in it.
  Map<String, dynamic>? conversionFrom(String epoch) {
    for (final c in conversions) {
      if (c['from'] == epoch) return c;
    }
    return null;
  }

  final Map<String, Map<String, dynamic>> owners;
  final Map<String, String> referenceAuthors;
  TimeZoneNamePolicy get timeZonePolicy => TimeZoneNamePolicy.additional2026eV1;
  String get digest => bytesDigest(utf8.encode(encode()));
  String authorOfReference(String writer) =>
      referenceAuthors[writer] ??
      (throw FormatFailure('Unmapped historical reference namespace.'));
  Map<String, dynamic> toJson() => {
    'v': unifiedProtocol,
    'id': space,
    'epoch': epoch,
    'sourceDigest': sourceDigest,
    'owners': owners,
    'referenceAuthors': referenceAuthors,
    if (anchored.isNotEmpty) 'anchored': anchored,
    if (conversions.isNotEmpty) 'conversions': conversions,
  };
  String encode() => canonicalDataJson(toJson());
  factory UnifiedManifest.empty(String space, String writer) {
    final epoch = const Uuid().v4();
    return UnifiedManifest(
      space,
      epoch,
      bytesDigest(const []),
      {
        writer: {
          'count': 0,
          'head': unifiedGenesis(space, epoch, writer),
          'digest': bytesDigest(const []),
        },
      },
      {writer: writer},
    );
  }
  factory UnifiedManifest.decode(String raw) {
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final extra = j.containsKey('anchored') && j.containsKey('conversions');
      if (j.length != (extra ? 8 : 6) || j['v'] != unifiedProtocol) {
        throw FormatFailure(
          'Unsupported workspace. Use the coordinated offline conversion before opening it.',
        );
      }
      final m = UnifiedManifest(
        j['id'] as String,
        j['epoch'] as String,
        j['sourceDigest'] as String,
        (j['owners'] as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map)),
        ),
        Map<String, String>.from(j['referenceAuthors'] as Map),
        anchored: extra
            ? (j['anchored'] as Map<String, dynamic>).map(
                (k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map)),
              )
            : const {},
        conversions: extra
            ? [
                for (final c in j['conversions'] as List)
                  Map<String, dynamic>.from(c as Map),
              ]
            : const [],
      );
      if (m.encode() != raw) {
        throw FormatFailure('Noncanonical workspace manifest.');
      }
      return m;
    } on FormatFailure {
      rethrow;
    } catch (e) {
      throw FormatFailure('Invalid normalized manifest: $e');
    }
  }
}
