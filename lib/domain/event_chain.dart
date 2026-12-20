import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Protocol v3 uses domain-separated SHA-256 over canonical UTF-8 JSON.
/// This detects accidental edits; without a trusted head it does not authenticate
/// writers or prove that the final records of a history have not been removed.
const eventHashDomain = 'tandemlog:event:v3\n';
const eventGenesisDomain = 'tandemlog:genesis:v3\n';
const eventEnvelopeKeys = [
  'v',
  'space',
  'writer',
  'seq',
  'clock',
  'entity',
  'type',
  'data',
  'previousHash',
  'hash',
];

bool isEventHash(Object? value) =>
    value is String && RegExp(r'^[0-9a-f]{64}$').hasMatch(value);

String eventGenesisHash(String space, String writer) => sha256
    .convert(utf8.encode('$eventGenesisDomain$space\n$writer\n'))
    .toString();

String eventRecordHash(Map<String, dynamic> record) => sha256
    .convert(
      utf8.encode(
        '$eventHashDomain${canonicalEventJson(record, includeHash: false)}',
      ),
    )
    .toString();

/// Envelope keys have the fixed order above; all nested object keys are sorted
/// by Unicode scalar value. Arrays keep their order. There is no whitespace or
/// Unicode normalization. Integers use plain decimal in the JSON-safe range;
/// floating-point numbers are outside the v3 data model.
String canonicalEventJson(
  Map<String, dynamic> record, {
  bool includeHash = true,
}) {
  final keys = includeHash
      ? eventEnvelopeKeys
      : eventEnvelopeKeys.take(eventEnvelopeKeys.length - 1);
  return '{${keys.map((key) {
    if (!record.containsKey(key)) {
      throw FormatException('Missing event field $key.');
    }
    return '${_string(key)}:${_value(record[key])}';
  }).join(',')}}';
}

/// Canonical nested data encoding, shared by domain-separated descriptors.
/// This is the same encoder used inside canonical event envelopes.
String canonicalDataJson(Object? value) => _value(value);

String _value(Object? value) {
  if (value == null) return 'null';
  if (value is bool) return value ? 'true' : 'false';
  if (value is int) {
    if (value < -9007199254740991 || value > 9007199254740991) {
      throw const FormatException('JSON integer exceeds the exact safe range.');
    }
    return value.toString();
  }
  if (value is String) return _string(value);
  if (value is List) return '[${value.map(_value).join(',')}]';
  if (value is Map) {
    if (value.keys.any((key) => key is! String)) {
      throw const FormatException('JSON object keys must be strings.');
    }
    final keys = value.keys.cast<String>().toList()..sort(_compareScalars);
    return '{${keys.map((key) => '${_string(key)}:${_value(value[key])}').join(',')}}';
  }
  throw const FormatException('Unsupported JSON value in event.');
}

/// Unicode scalar (code point) order. UTF-16 code-unit order is the same
/// except that a surrogate (part of a code point above U+FFFF) sorts after
/// every other unit, so only that case needs care; no rune iteration.
int _compareScalars(String a, String b) {
  final length = a.length < b.length ? a.length : b.length;
  for (var i = 0; i < length; i++) {
    final x = a.codeUnitAt(i), y = b.codeUnitAt(i);
    if (x == y) continue;
    final xSurrogate = x >= 0xd800 && x <= 0xdfff;
    final ySurrogate = y >= 0xd800 && y <= 0xdfff;
    if (xSurrogate != ySurrogate) return xSurrogate ? 1 : -1;
    return x < y ? -1 : 1;
  }
  return a.length == b.length ? 0 : (a.length < b.length ? -1 : 1);
}

/// Quote/backslash and controls are escaped. Controls use b/f/n/r/t where
/// available and lowercase u00xx otherwise. All other scalar values are literal.
/// Unpaired UTF-16 surrogates are rejected instead of being replaced by UTF-8.
String _string(String value) {
  StringBuffer? result;
  var start = 0;
  for (var i = 0; i < value.length; i++) {
    final unit = value.codeUnitAt(i);
    if (unit >= 0xd800 && unit <= 0xdbff) {
      if (i + 1 >= value.length ||
          value.codeUnitAt(i + 1) < 0xdc00 ||
          value.codeUnitAt(i + 1) > 0xdfff) {
        throw const FormatException('Unpaired Unicode surrogate in event.');
      }
      i++;
      continue;
    }
    if (unit >= 0xdc00 && unit <= 0xdfff) {
      throw const FormatException('Unpaired Unicode surrogate in event.');
    }
    final escaped = switch (unit) {
      0x22 => r'\"',
      0x5c => r'\\',
      0x08 => r'\b',
      0x0c => r'\f',
      0x0a => r'\n',
      0x0d => r'\r',
      0x09 => r'\t',
      < 0x20 => '\\u${unit.toRadixString(16).padLeft(4, '0')}',
      _ => null,
    };
    if (escaped != null) {
      // Copy normal runs once, rather than dispatching every literal code unit
      // through StringBuffer. The validation/escaping contract is unchanged.
      final buffer = result ??= StringBuffer('"');
      buffer.write(value.substring(start, i));
      buffer.write(escaped);
      start = i + 1;
    }
  }
  // Most protocol fields need no escaping. Still validate every code unit
  // above, then avoid the buffer and substring allocations for that case.
  if (result == null) return '"$value"';
  result.write(value.substring(start));
  result.write('"');
  return result.toString();
}
