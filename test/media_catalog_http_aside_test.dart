import 'dart:convert';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/catalog/catalog_http.dart';
import 'package:tandemlog/media/catalog/catalog_http_aside.dart';

/// Answers in the worker isolate; says which isolate it ran in.
class _Client implements CatalogHttp {
  int sent = 0;
  @override
  Future<CatalogHttpResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    sent++;
    switch (url.path) {
      case '/offline':
        throw const CatalogOffline('timed out');
      case '/broken':
        throw StateError('odd');
      case '/ends':
        Isolate.exit();
      case '/slow':
        await Future<void>.delayed(const Duration(milliseconds: 80));
    }
    return CatalogHttpResponse(
      207,
      utf8.encode(
        '$method ${url.path} ${headers['x']} '
        '${body == null ? '-' : utf8.decode(body)} $sent '
        '${Isolate.current.debugName}',
      ),
      headers: const {'retry-after': '3'},
    );
  }

  @override
  void close() {}
}

CatalogHttp _client(Duration timeout) => _Client();

void main() {
  Uri at(String path) => Uri.https('api.igdb.com', path);
  late AsideCatalogHttp http;
  setUp(() => http = AsideCatalogHttp(debugClient: _client));
  tearDown(() => http.close());

  test('requests run in one isolate of their own; answers match', () async {
    final slow = http.send('GET', at('/slow'));
    final r = await http.send(
      'POST',
      at('/games'),
      headers: {'x': 'y'},
      body: utf8.encode('fields name;'),
    );
    expect(r.status, 207);
    expect(r.headers['retry-after'], '3');
    expect(r.text, 'POST /games y fields name; 2 catalogue');
    expect((await slow).text, startsWith('GET /slow null - '));
    expect((await http.send('GET', at('/again'))).text, contains(' 3 '));
  });

  test('failures there are lost connections here', () async {
    final offline = isA<CatalogOffline>();
    await expectLater(http.send('GET', at('/offline')), throwsA(offline));
    await expectLater(http.send('GET', at('/broken')), throwsA(offline));
    // The isolate ending fails what waits, and the next request has another.
    await expectLater(http.send('GET', at('/ends')), throwsA(offline));
    expect((await http.send('GET', at('/new'))).text, contains(' 1 '));
  });

  test('only catalogue hosts; closed is closed', () async {
    await expectLater(
      http.send('GET', Uri.https('example.com', '/')),
      throwsArgumentError,
    );
    final waiting = http.send('GET', at('/slow'));
    final failed = expectLater(waiting, throwsA(isA<CatalogOffline>()));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    http.close();
    await failed;
    await expectLater(
      http.send('GET', at('/later')),
      throwsA(isA<CatalogOffline>()),
    );
  });

  test(
    'the isolate ends when unused; closing as it starts fails what waits',
    () async {
      http = AsideCatalogHttp(
        debugClient: _client,
        idle: const Duration(milliseconds: 60),
      );
      await http.send('GET', at('/quick'));
      // Longer than idle: a request under way keeps it.
      expect((await http.send('GET', at('/slow'))).text, contains(' 2 '));
      expect(http.debugRunning, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(http.debugRunning, isFalse);
      // Another starts, and counts from one again.
      expect((await http.send('GET', at('/new'))).text, contains(' 1 '));

      final starting = AsideCatalogHttp(debugClient: _client);
      final failed = expectLater(
        starting.send('GET', at('/a')),
        throwsA(isA<CatalogOffline>()),
      );
      await Future<void>.delayed(Duration.zero);
      starting.close();
      await failed;
      expect(starting.debugRunning, isFalse);
    },
  );
}
