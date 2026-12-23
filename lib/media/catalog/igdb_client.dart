import 'dart:async';
import 'dart:convert';

import 'catalog_http.dart';

/// IGDB credentials: a Twitch application's client id and secret, read from
/// the synced setting. Never logged, never put in a URL.
class CatalogKey {
  const CatalogKey(this.clientId, this.clientSecret);
  final String clientId, clientSecret;
  bool get isComplete =>
      clientId.trim().isNotEmpty && clientSecret.trim().isNotEmpty;
  @override
  String toString() => 'CatalogKey(<redacted>)';
}

final _twitchToken = Uri.parse('https://id.twitch.tv/oauth2/token');
final _igdbBase = Uri.parse('https://api.igdb.com/v4/');

/// Client-credentials token from Twitch, kept in memory only (it is minted
/// from the key, about 55 days valid; a new process mints a new one).
class TwitchTokenClient {
  TwitchTokenClient(this._http, this.key, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final CatalogHttp _http;
  final CatalogKey key;
  final DateTime Function() _now;
  String? _token;
  DateTime? _expires;
  Future<String>? _pending;

  /// Number of tokens minted (tests, diagnostics).
  int minted = 0;

  Future<String> token() {
    final t = _token, e = _expires;
    if (t != null && e != null && _now().isBefore(e)) return Future.value(t);
    return _pending ??= _mint().whenComplete(() {
      _pending = null;
    });
  }

  void invalidate() {
    _token = null;
    _expires = null;
  }

  Future<String> _mint() async {
    if (!key.isComplete) throw const CatalogNoKey();
    // Form body, not query string: the secret stays out of URLs and logs.
    final body = utf8.encode(
      Uri(
        queryParameters: {
          'client_id': key.clientId.trim(),
          'client_secret': key.clientSecret.trim(),
          'grant_type': 'client_credentials',
        },
      ).query,
    );
    final r = await _http.send(
      'POST',
      _twitchToken,
      headers: {
        'content-type': 'application/x-www-form-urlencoded',
        'accept': 'application/json',
      },
      body: body,
    );
    if (r.status == 400 || r.status == 401 || r.status == 403) {
      throw CatalogKeyRejected(r.status);
    }
    if (r.status != 200) {
      throw CatalogRequestFailed(r.status, 'token');
    }
    final Object? json;
    try {
      json = jsonDecode(r.text);
    } on FormatException {
      throw const CatalogRequestFailed(200, 'token: not JSON');
    }
    if (json is! Map ||
        json['access_token'] is! String ||
        json['expires_in'] is! num) {
      throw const CatalogRequestFailed(200, 'token: unexpected shape');
    }
    minted++;
    _token = json['access_token'] as String;
    final seconds = (json['expires_in'] as num).toInt();
    // Renew a minute early so a long pass never meets an expired token.
    _expires = _now().add(Duration(seconds: seconds > 120 ? seconds - 60 : 0));
    return _token!;
  }
}

/// IGDB v4 client. One request at a time, at most [requestsPerSecond]
/// (IGDB allows 4), retries 429/5xx with backoff (honouring Retry-After),
/// renews the token once on 401, and turns network failures into
/// [CatalogOffline] without retrying (offline-safe: the caller stops).
class IgdbClient {
  IgdbClient(
    this._http,
    this._tokens, {
    DateTime Function()? now,
    Future<void> Function(Duration)? sleep,
    double requestsPerSecond = 3.8,
    this.maxAttempts = 4,
  }) : _now = now ?? DateTime.now,
       _sleep = sleep ?? Future<void>.delayed,
       _interval = Duration(microseconds: (1000000 / requestsPerSecond).ceil());

  final CatalogHttp _http;
  final TwitchTokenClient _tokens;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _sleep;
  final Duration _interval;
  final int maxAttempts;
  DateTime? _lastStart;
  Future<void> _queue = Future.value();

  /// Requests sent to IGDB (retries count), for budgets and tests.
  int requests = 0;

  /// IGDB's page size limit.
  static const pageSize = 500;

  /// POST an Apicalypse [body] to [endpoint]; returns the JSON objects.
  Future<List<Map<String, Object?>>> query(String endpoint, String body) {
    if (!RegExp(r'^[a-z_]{1,40}$').hasMatch(endpoint)) {
      throw ArgumentError.value(endpoint, 'endpoint');
    }
    final done = Completer<List<Map<String, Object?>>>();
    _queue = _queue.then((_) async {
      try {
        done.complete(await _send(endpoint, body));
      } catch (e, s) {
        done.completeError(e, s);
      }
    });
    return done.future;
  }

  /// Objects for [ids] in batches of [pageSize].
  Future<List<Map<String, Object?>>> byIds(
    String endpoint,
    Iterable<int> ids,
    String fields, {
    bool Function()? keepGoing,
  }) async {
    final sorted = ids.toSet().toList()..sort();
    final out = <Map<String, Object?>>[];
    for (var i = 0; i < sorted.length; i += pageSize) {
      if (keepGoing != null && !keepGoing()) break;
      final chunk = sorted.sublist(
        i,
        i + pageSize > sorted.length ? sorted.length : i + pageSize,
      );
      out.addAll(
        await query(
          endpoint,
          'fields $fields; where id = (${chunk.join(',')}); limit $pageSize;',
        ),
      );
    }
    return out;
  }

  /// Every object matching [where], paging by [pageSize] up to [maxPages].
  Future<List<Map<String, Object?>>> all(
    String endpoint,
    String fields,
    String where, {
    int maxPages = 10,
    bool Function()? keepGoing,
  }) async {
    final out = <Map<String, Object?>>[];
    for (var page = 0; page < maxPages; page++) {
      if (keepGoing != null && !keepGoing()) break;
      final rows = await query(
        endpoint,
        'fields $fields; where $where; sort id asc; '
        'limit $pageSize; offset ${page * pageSize};',
      );
      out.addAll(rows);
      if (rows.length < pageSize) break;
    }
    return out;
  }

  Future<List<Map<String, Object?>>> _send(String endpoint, String body) async {
    var renewed = false;
    for (var attempt = 1; ; attempt++) {
      await _pace();
      final token = await _tokens.token();
      requests++;
      final r = await _http.send(
        'POST',
        _igdbBase.resolve(endpoint),
        headers: {
          'client-id': _tokens.key.clientId.trim(),
          'authorization': 'Bearer $token',
          'accept': 'application/json',
          'content-type': 'text/plain',
        },
        body: utf8.encode(body),
      );
      if (r.status == 200) return await _decode(r);
      if (r.status == 401 && !renewed) {
        renewed = true;
        _tokens.invalidate();
        attempt--;
        continue;
      }
      if (r.status == 401 || r.status == 403) {
        throw CatalogKeyRejected(r.status);
      }
      final retryable = r.status == 429 || r.status >= 500;
      if (!retryable || attempt >= maxAttempts) {
        throw CatalogRequestFailed(r.status, _brief(r.text));
      }
      await _sleep(_backoff(attempt, r.headers['retry-after']));
    }
  }

  Future<void> _pace() async {
    final last = _lastStart;
    if (last != null) {
      final wait = _interval - _now().difference(last);
      if (wait > Duration.zero) await _sleep(wait);
    }
    _lastStart = _now();
  }

  static Duration _backoff(int attempt, String? retryAfter) {
    final seconds = int.tryParse(retryAfter?.trim() ?? '');
    if (seconds != null && seconds >= 0 && seconds <= 60) {
      return Duration(seconds: seconds);
    }
    return Duration(milliseconds: 500 * (1 << (attempt - 1)).clamp(1, 16));
  }

  static Future<List<Map<String, Object?>>> _decode(
    CatalogHttpResponse r,
  ) async {
    final Object? json;
    try {
      json = await r.json();
    } on FormatException {
      throw const CatalogRequestFailed(200, 'not JSON');
    }
    if (json is! List) throw const CatalogRequestFailed(200, 'not a list');
    return [
      for (final o in json)
        if (o is Map) o.cast<String, Object?>(),
    ];
  }

  static String _brief(String s) =>
      s.length > 200 ? '${s.substring(0, 200)}…' : s;
}

/// Apicalypse string literal.
String igdbString(String s) =>
    '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
