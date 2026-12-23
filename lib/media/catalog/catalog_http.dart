import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

/// The only hosts the catalogue may contact (design/media.md "In-app
/// catalogue"): the Twitch token endpoint, the IGDB API and IGDB's keyless
/// image CDN. Anything else is refused before a socket opens.
const catalogHosts = {
  'id.twitch.tv',
  'api.igdb.com',
  'images.igdb.com',
  'api.themoviedb.org',
  'image.tmdb.org',
  // Bulbapedia's images (rc.12: Pokémon manga covers); images only.
  'archives.bulbagarden.net',
};

/// One HTTP answer, already read in full (bounded by the transport).
class CatalogHttpResponse {
  const CatalogHttpResponse(this.status, this.body, {this.headers = const {}});
  final int status;
  final List<int> body;

  /// Lower-case header names.
  final Map<String, String> headers;
  String get text => utf8.decode(body, allowMalformed: true);

  /// The body as JSON ([FormatException] when it isn't). A large one (a
  /// batch of 500 games) is read off the UI isolate: on a phone it took
  /// several frames.
  Future<Object?> json() async =>
      body.length < 16 * 1024 ? jsonDecode(text) : await _jsonAside(body);
}

/// Transport seam: [IoCatalogHttp] in the app and CLI, a fake in tests (no
/// network in tests).
abstract interface class CatalogHttp {
  Future<CatalogHttpResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers,
    List<int>? body,
  });
  void close();
}

/// The network could not be reached (offline, DNS, TLS, timeout, reset).
/// Callers stop the current pass and keep what they have; nothing is retried
/// in a loop.
class CatalogOffline implements Exception {
  const CatalogOffline(this.message);
  final String message;
  @override
  String toString() => 'Catalogue unreachable: $message';
}

/// Twitch refused the client id/secret (wrong, reset or revoked key).
class CatalogKeyRejected implements Exception {
  const CatalogKeyRejected(this.status);
  final int status;
  @override
  String toString() => 'IGDB key rejected ($status)';
}

/// No key is set: the catalogue makes no API request (images stay keyless).
class CatalogNoKey implements Exception {
  const CatalogNoKey();
  @override
  String toString() => 'No IGDB key set';
}

/// IGDB answered with an error that retrying will not fix, or kept failing
/// after the retries.
class CatalogRequestFailed implements Exception {
  const CatalogRequestFailed(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => 'IGDB request failed ($status): $message';
}

/// dart:io transport (no package dependency). HTTPS only, [catalogHosts]
/// only, no redirects, bounded body, bounded time.
class IoCatalogHttp implements CatalogHttp {
  IoCatalogHttp({
    this.timeout = const Duration(seconds: 20),
    this.maxBodyBytes = 16 * 1024 * 1024,
    String userAgent = 'Tandemlog',
  }) : _client = HttpClient()
         ..connectionTimeout = const Duration(seconds: 10)
         ..idleTimeout = const Duration(seconds: 15)
         ..userAgent = userAgent;

  final Duration timeout;
  final int maxBodyBytes;
  final HttpClient _client;

  @override
  Future<CatalogHttpResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    checkCatalogUrl(url);
    try {
      return await _send(method, url, headers, body).timeout(timeout);
    } on TimeoutException {
      throw const CatalogOffline('timed out');
    } on SocketException catch (e) {
      throw CatalogOffline(e.osError?.message ?? e.message);
    } on HandshakeException catch (e) {
      throw CatalogOffline('TLS: ${e.message}');
    } on HttpException catch (e) {
      throw CatalogOffline(e.message);
    } on OSError catch (e) {
      throw CatalogOffline(e.message);
    }
  }

  Future<CatalogHttpResponse> _send(
    String method,
    Uri url,
    Map<String, String> headers,
    List<int>? body,
  ) async {
    final request = await _client.openUrl(method, url);
    request.followRedirects = false;
    headers.forEach(request.headers.set);
    if (body != null) {
      request.contentLength = body.length;
      request.add(body);
    }
    final response = await request.close();
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      bytes.add(chunk);
      if (bytes.length > maxBodyBytes) {
        throw const HttpException('response too large');
      }
    }
    final out = <String, String>{};
    response.headers.forEach((name, values) {
      out[name.toLowerCase()] = values.join(',');
    });
    return CatalogHttpResponse(
      response.statusCode,
      bytes.takeBytes(),
      headers: out,
    );
  }

  @override
  void close() => _client.close(force: true);
}

/// Throws [ArgumentError] unless [url] is HTTPS to a catalogue host.
void checkCatalogUrl(Uri url) {
  if (url.scheme != 'https' || !catalogHosts.contains(url.host)) {
    throw ArgumentError.value(url.host, 'url', 'not a catalogue host');
  }
}

/// Alone, so the closure sent to the isolate holds only [body].
Future<Object?> _jsonAside(List<int> body) async {
  Object? read() => jsonDecode(utf8.decode(body, allowMalformed: true));
  try {
    return await Isolate.run(read);
  } on IsolateSpawnException {
    return read();
  }
}
