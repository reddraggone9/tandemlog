import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'catalog_http.dart';

/// [IoCatalogHttp] in an isolate of its own, for the app: TLS handshakes and
/// reading answers run where the sockets are, and on a phone each took a
/// frame or more of a scrolling list (request 2026-12-22). Same rules, same
/// failures. The isolate starts with the first request, reuses its
/// connections, and ends after [idle] without one, so nobody has to close it
/// when a key or the workspace changes.
class AsideCatalogHttp implements CatalogHttp {
  AsideCatalogHttp({
    this.timeout = const Duration(seconds: 20),
    this.idle = const Duration(seconds: 30),
    this.debugClient,
  });
  final Duration timeout, idle;

  /// Tests: what the isolate sends with (a top-level or static function).
  final CatalogHttp Function(Duration timeout)? debugClient;

  RawReceivePort? _answers;
  Future<SendPort>? _worker;
  Completer<SendPort>? _starting;
  final _waiting = <int, Completer<CatalogHttpResponse>>{};
  Timer? _unused;
  int _next = 0;
  bool _closed = false;

  /// Whether an isolate is running or starting.
  bool get debugRunning => _answers != null;

  Future<SendPort> _start() {
    final ready = _starting = Completer<SendPort>();
    final answers = _answers = RawReceivePort()..keepIsolateAlive = false;
    answers.handler = (Object? message) => _answered(answers, message);
    Isolate.spawn(
      _serve,
      (answers.sendPort, timeout, debugClient),
      onExit: answers.sendPort,
      debugName: 'catalogue',
    ).catchError((Object e) {
      _gone(answers, 'no worker: $e');
      return Isolate.current;
    });
    return ready.future;
  }

  void _answered(RawReceivePort from, Object? message) {
    switch (message) {
      case final SendPort worker:
        _starting?.complete(worker);
        _starting = null;
        // Closed while it started: what waited for it fails in [send].
        if (_closed) _end(worker);
      case (
        final int id,
        final int status,
        final Map headers,
        final Object body,
      ):
        _settled(id)?.complete(
          CatalogHttpResponse(
            status,
            (body as TransferableTypedData).materialize().asUint8List(),
            headers: headers.cast<String, String>(),
          ),
        );
      case (final int id, final String offline):
        _settled(id)?.completeError(CatalogOffline(offline));
      case null:
        _gone(from, 'stopped');
    }
  }

  Completer<CatalogHttpResponse>? _settled(int id) {
    final answer = _waiting.remove(id);
    if (_waiting.isEmpty) {
      _unused?.cancel();
      _unused = Timer(idle, () {
        if (_waiting.isEmpty) unawaited(_worker?.then(_end));
      });
    }
    return answer;
  }

  /// Tells [worker] to end and forgets it; what still waits fails.
  void _end(SendPort worker) {
    worker.send(null);
    if (_answers case final answers?) _gone(answers, 'closed');
  }

  /// The isolate ended: what waits fails like a lost connection, and the
  /// next request starts another.
  void _gone(RawReceivePort from, String why) {
    from.close();
    if (!identical(from, _answers)) return;
    _answers = null;
    _worker = null;
    _unused?.cancel();
    _starting?.completeError(CatalogOffline(why));
    _starting = null;
    for (final c in _waiting.values.toList()) {
      c.completeError(CatalogOffline(why));
    }
    _waiting.clear();
  }

  @override
  Future<CatalogHttpResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    checkCatalogUrl(url);
    if (_closed) throw const CatalogOffline('closed');
    final worker = await (_worker ??= _start());
    if (_closed) throw const CatalogOffline('closed');
    _unused?.cancel();
    final id = _next++;
    final answer = _waiting[id] = Completer<CatalogHttpResponse>();
    worker.send((id, method, url.toString(), Map.of(headers), body));
    return answer.future;
  }

  @override
  void close() {
    _closed = true;
    if (_starting == null) unawaited(_worker?.then(_end));
  }

  static void _serve(
    (SendPort, Duration, CatalogHttp Function(Duration)?) start,
  ) {
    final (answers, timeout, debugClient) = start;
    final client =
        debugClient?.call(timeout) ?? IoCatalogHttp(timeout: timeout);
    final requests = RawReceivePort();
    requests.handler = (Object? message) async {
      if (message == null) {
        requests.close();
        client.close();
        return;
      }
      final (id, method, url, headers, body) =
          message as (int, String, String, Map<String, String>, List<int>?);
      try {
        final r = await client.send(
          method,
          Uri.parse(url),
          headers: headers,
          body: body,
        );
        answers.send((
          id,
          r.status,
          r.headers,
          TransferableTypedData.fromList([
            r.body is Uint8List
                ? r.body as Uint8List
                : Uint8List.fromList(r.body),
          ]),
        ));
      } on CatalogOffline catch (e) {
        answers.send((id, e.message));
      } on Object catch (e) {
        answers.send((id, '$e'));
      }
    };
    answers.send(requests.sendPort);
  }
}
