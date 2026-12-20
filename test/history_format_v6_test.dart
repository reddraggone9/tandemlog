import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/domain/event.dart';
import 'package:tandemlog/storage/history_wire_codec.dart';
import 'package:tandemlog/storage/local_profile_database.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/unified_history.dart';
import 'package:tandemlog/storage/unified_record.dart';

/// History format v6 (design/schema.md): one line per action with only what
/// cannot be derived; the reader rebuilds the exact operation envelopes.
const space = '11111111-1111-4111-8111-111111111111';
const epoch = '22222222-2222-4222-8222-222222222222';
const writer = '33333333-3333-4333-8333-333333333333';
const peer = '44444444-4444-4444-8444-444444444444';

UnifiedEffect Function(int, EventClock, String) personOf(
  String id,
  String name, {
  String w = writer,
  String s = space,
}) =>
    (sequence, clock, head) => UnifiedEffect(
      'task',
      LogEvent(s, w, sequence, clock, id, 'user.created', {
        'name': name,
      }).encode(previousHash: head),
    );

String id(int n) =>
    '${n.toRadixString(16).padLeft(8, '0')}-0000-4000-8000-000000000000';

void main() {
  group('codec', () {
    test('a live action stores only clock, hash, changed frontier and ops', () {
      final chain = UnifiedChain(space, epoch, writer);
      final header = chain.nextLive([
        (s, c, h) => UnifiedEffect.joined(),
      ], ms: 1797000000000);
      chain.advance(chain.decode(header.encode()));
      final record = chain.nextLive(
        [personOf(id(1), 'Ann'), personOf(id(2), 'Bo')],
        ms: 1797000000005,
        observed: {peer: const UnifiedFrontier(7)},
      );
      final line = jsonDecode(record.encode()) as Map<String, dynamic>;
      expect(line.keys.toSet(), {'clock', 'hash', 'observed', 'ops'});
      expect(line['clock'], 1797000000005);
      expect(line['hash'], packStoredHash(record.hash));
      expect((line['hash'] as String).length, 22);
      expect(line['observed'], {packWireString(peer): 7});
      final ops = (line['ops'] as List).cast<Map<String, dynamic>>();
      expect(ops.first.keys.toSet(), {'type', 'subject', 'value'});
      expect(ops.first['type'], 'tasks.person.create/1');

      final decoded = chain.decode(record.encode());
      expect(decoded.hash, record.hash);
      expect(
        [for (final e in decoded.effects) e.raw],
        [for (final e in record.effects) e.raw],
      );
      // Derived envelope: ids continue the writer's own namespace, op i is
      // clock*10^6+i, the first op chains from the previous record.
      expect(decoded.effects.map((e) => e.sequence), [1, 2]);
      expect(decoded.effects.map((e) => e.clock.value), [
        BigInt.parse('1797000000005000000'),
        BigInt.parse('1797000000005000001'),
      ]);
      expect(decoded.effects.first.previousHash, header.hash);
      expect(
        decoded.effects.last.previousHash,
        decoded.effects.first.integrityHash,
      );
      expect(decoded.clock, decoded.effects.last.clock);
      expect(decoded.observed, {peer: const UnifiedFrontier(7)});
    });

    test('unchanged frontier is omitted; frontier must only move forward', () {
      final chain = UnifiedChain(space, epoch, writer);
      final first = chain.nextLive(
        [personOf(id(1), 'Ann')],
        ms: 10,
        observed: {peer: const UnifiedFrontier(3)},
      );
      chain.advance(chain.decode(first.encode()));
      final same = chain.nextLive([personOf(id(2), 'Bo')], ms: 11);
      expect(jsonDecode(same.encode()), isNot(contains('observed')));
      expect(chain.decode(same.encode()).observed, {
        peer: const UnifiedFrontier(3),
      });
      expect(
        () => chain.nextLive(
          [personOf(id(2), 'Bo')],
          ms: 11,
          observed: {peer: const UnifiedFrontier(2)},
        ),
        throwsA(isA<FormatFailure>()),
      );
      final backwards = (jsonDecode(same.encode()) as Map<String, dynamic>)
        ..['observed'] = {peer: 2};
      expect(
        () => chain.decode(canonicalDataJson(backwards)),
        throwsA(isA<FormatFailure>()),
      );
    });

    test('lines are strict: anchors, versions, own frontier, noncanonical', () {
      final chain = UnifiedChain(space, epoch, writer);
      final record = chain.nextLive([personOf(id(1), 'Ann')], ms: 10);
      Map<String, dynamic> copy() =>
          jsonDecode(record.encode()) as Map<String, dynamic>;
      void refused(Map<String, dynamic> j) => expect(
        () => chain.decode(canonicalDataJson(j)),
        throwsA(isA<FormatFailure>()),
      );
      // Anchors belong to converted prefixes only.
      for (final anchor in {
        'id': {'writer': writer, 'sequence': 1},
        'clock': '10000000',
        'author': writer,
        'predecessor': chain.head,
      }.entries) {
        final j = copy();
        ((j['ops'] as List).first as Map)[anchor.key] = anchor.value;
        refused(j);
      }
      refused(copy()..['v'] = 5);
      refused(copy()..['observed'] = {writer: 0});
      refused(copy()..['observed'] = {});
      refused(copy()..['extra'] = 1);
      final subject = copy();
      ((subject['ops'] as List).first as Map)['subject'] = space;
      refused(subject); // subject equal to the space is omitted
      expect(
        () => chain.decode(' ${record.encode()}'),
        throwsA(isA<FormatFailure>()),
      );
      // History moved to another writer or epoch fails its chained hash.
      expect(
        () => UnifiedChain(space, epoch, peer).decode(record.encode()),
        throwsA(isA<FormatFailure>()),
      );
      expect(
        () => UnifiedChain(
          space,
          '55555555-5555-4555-8555-555555555555',
          writer,
        ).decode(record.encode()),
        throwsA(isA<FormatFailure>()),
      );
    });

    test('a live record must be built with derivable clocks and ids', () {
      final chain = UnifiedChain(space, epoch, writer);
      final op = personOf(id(1), 'Ann');
      expect(
        () => UnifiedRecord(
          space: space,
          epoch: epoch,
          writer: writer,
          sequence: 1,
          clock: EventClock(BigInt.parse('10000123')),
          previousHash: chain.head,
          effect: op(1, EventClock(BigInt.parse('10000123')), chain.head),
          previousLogical: 0,
        ),
        throwsA(isA<FormatFailure>()),
      );
      expect(
        () => UnifiedRecord(
          space: space,
          epoch: epoch,
          writer: writer,
          sequence: 1,
          clock: EventClock(BigInt.parse('10000000')),
          previousHash: chain.head,
          effect: op(5, EventClock(BigInt.parse('10000000')), chain.head),
          previousLogical: 0,
        ),
        throwsA(isA<FormatFailure>()),
      );
    });

    test('a converted record without data ops keeps its exact clock', () {
      // review 12-19 #5: the reverse rebuild of v5 needs every v5 byte; a
      // v5 header action (joined/named) has its own nanosecond clock.
      final chain = UnifiedChain(space, epoch, writer, sealedCount: 3);
      UnifiedRecord header(int sequence, BigInt ns, List<UnifiedEffect> e) =>
          UnifiedRecord(
            space: space,
            epoch: epoch,
            writer: writer,
            sequence: sequence,
            clock: EventClock(ns),
            previousHash: chain.head,
            effects: e,
            previousObserved: chain.observed,
            previousLogical: chain.logical,
            sealed: true,
          );
      final joined = header(1, BigInt.parse('10000123'), [
        UnifiedEffect('writer.joined', '{}'),
      ]);
      final line = jsonDecode(joined.encode()) as Map<String, dynamic>;
      expect(line['clock'], 10);
      expect((line['ops'] as List)[0], {'clock': 123, 'type': 'writer.joined'});
      final decoded = chain.decode(joined.encode());
      expect(decoded.clock, EventClock(BigInt.parse('10000123')));
      expect(decoded.hash, joined.hash);
      final restored = UnifiedDecodedCache.restoreStored([
        (decoded.encode(), UnifiedDecodedCache.typedFields(decoded)),
      ]).single;
      expect(restored.clock, decoded.clock);
      chain.advance(decoded);
      // Whole milliseconds: nothing extra on the line.
      final named = header(2, BigInt.parse('20000000'), [
        UnifiedEffect('writer.named', '{"name":"Den"}'),
      ]);
      expect(named.encode(), isNot(contains('"clock":0')));
      expect(
        chain.decode(named.encode()).clock.value,
        BigInt.parse('20000000'),
      );

      void refused(UnifiedChain c, Object ops) {
        final j = {'clock': 30, 'hash': 'AAAAAAAAAAAAAAAAAAAAAA', 'ops': ops};
        expect(
          () => c.decode(canonicalDataJson(j)),
          throwsA(
            isA<FormatFailure>().having(
              (e) => e.message,
              'message',
              contains('clock'),
            ),
          ),
        );
      }

      final sealed = UnifiedChain(space, epoch, writer, sealedCount: 3);
      refused(sealed, [
        {'type': 'writer.joined', 'clock': 0},
      ]);
      refused(sealed, [
        {'type': 'writer.joined', 'clock': 1000000},
      ]);
      refused(sealed, [
        {'type': 'writer.joined'},
        {
          'type': 'writer.named',
          'value': {'name': 'x'},
          'clock': 5,
        },
      ]);
      // Live records derive every clock.
      refused(UnifiedChain(space, epoch, writer), [
        {'type': 'writer.joined', 'clock': 5},
      ]);
    });

    test('the store form restores the expanded record without the chain', () {
      final chain = UnifiedChain(space, epoch, writer);
      final r = chain.nextLive(
        [personOf(id(1), 'Ann')],
        ms: 10,
        observed: {peer: const UnifiedFrontier(2)},
      );
      final restored = UnifiedDecodedCache.restoreStored([
        (r.encode(), UnifiedDecodedCache.typedFields(r)),
      ]).single;
      expect(restored.encode(), r.encode());
      expect(restored.hash, r.hash);
      expect(restored.observed, r.observed);
      expect(restored.effects.single.raw, r.effects.single.raw);
      expect(restored.sealed, isFalse);
    });
  });

  group('reader', () {
    late Directory root;
    late LocalLogFolder folder;
    final profiles = <LocalProfileDatabase>[];
    final histories = <UnifiedHistory>[];
    late String owner;
    late UnifiedHistory a;

    Future<LocalProfileDatabase> profile(String w) async {
      final p = await LocalProfileDatabase.open('${root.path}/profile-$w');
      profiles.add(p);
      p.transaction(
        () => p.database.execute(
          'INSERT INTO protected_settings VALUES (1,?,?)',
          [
            w,
            utf8.encode(jsonEncode({'writer': w, 'appearance': 'system'})),
          ],
        ),
      );
      return p;
    }

    setUp(() async {
      root = await Directory.systemTemp.createTemp('tandemlog-v6-');
      folder = LocalLogFolder(
        (await Directory('${root.path}/shared').create()).path,
      );
      owner = writer;
      a = await UnifiedHistory.create(
        folder,
        profile: await profile(owner),
        writer: owner,
        now: () => DateTime.utc(2026, 12, 19),
      );
      histories.add(a);
    });

    tearDown(() async {
      for (final h in histories) {
        await h.close();
      }
      histories.clear();
      for (final p in profiles) {
        await p.close();
      }
      profiles.clear();
      await root.delete(recursive: true);
    });

    Future<void> putPeer(List<String> file) async {
      final f = File('${folder.location}/$peer.applog');
      await f.writeAsString(file.map((l) => '$l\n').join());
    }

    PeerFixture fixture() => PeerFixture(a.manifest.space, a.manifest.epoch);

    test(
      'a peer file decodes and publishes; renames append small records',
      () async {
        await putPeer(fixture().lines(3));
        final s = await a.refresh();
        expect(s.published[peer], 4);
        expect(s.tasks.length, 6);
        await a.renameDevice('Kitchen');
        await a.renameDevice('Pantry');
        final own = File('${folder.location}/$owner.applog').readAsLinesSync();
        // The first action after seeing the peer records its frontier; the
        // next one has nothing new to record.
        expect(jsonDecode(own[own.length - 2])['observed'], {
          packWireString(peer): 4,
        });
        expect(jsonDecode(own.last), isNot(contains('observed')));
        expect(own.last.length, lessThan(130));
      },
    );

    for (final damage in <String, List<String> Function(List<String>)>{
      'flipped byte inside the last record': (l) => [
        ...l.take(l.length - 1),
        l.last.replaceFirst('P2', 'P3'),
      ],
      'missing middle line': (l) => [l[0], l[1], l[3]],
      'duplicated line': (l) => [l[0], l[1], l[1], l[2], l[3]],
      'swapped lines': (l) => [l[0], l[2], l[1], l[3]],
      'another writer\'s file under this name': (l) => PeerFixture(
        a.manifest.space,
        a.manifest.epoch,
      ).linesFor('66666666-6666-4666-8666-666666666666', 3),
    }.entries) {
      test('refuses ${damage.key}', () async {
        await putPeer(damage.value(fixture().lines(3)));
        await expectLater(a.refresh(), throwsA(isA<FormatFailure>()));
      });
    }

    test('an unterminated tail waits; it is not admitted', () async {
      final l = fixture().lines(2);
      final f = File('${folder.location}/$peer.applog');
      await f.writeAsString(
        '${l.take(2).map((x) => '$x\n').join()}${l[2].substring(0, 40)}',
      );
      final s = await a.refresh();
      expect(s.published[peer], 2);
      expect(s.incomplete, isTrue);
    });

    test('own appends use millisecond clocks after every clock seen', () async {
      await putPeer(fixture().lines(1, ms: 4102444800000)); // year 2100
      await a.refresh();
      await a.renameDevice('Later');
      final last =
          jsonDecode(
                File('${folder.location}/$owner.applog').readAsLinesSync().last,
              )
              as Map;
      expect(last['clock'], 4102444800002);
    });
  });
}

class PeerFixture {
  PeerFixture(this.space, this.epoch);
  final String space, epoch;
  List<String> lines(int actions, {int ms = 1797000000000}) =>
      linesFor(peer, actions, ms: ms);
  List<String> linesFor(String w, int actions, {int ms = 1797000000000}) {
    final chain = UnifiedChain(space, epoch, w);
    final out = <String>[];
    void add(UnifiedRecord r) {
      out.add(r.encode());
      chain.advance(chain.decode(r.encode()));
    }

    add(chain.nextLive([(s, c, h) => UnifiedEffect.joined()], ms: ms));
    for (var i = 0; i < actions; i++) {
      add(
        chain.nextLive([
          personOf(id(i * 2 + 100), 'P$i', w: w, s: space),
          personOf(id(i * 2 + 101), 'Q$i', w: w, s: space),
        ], ms: ms + 1 + i),
      );
    }
    return out;
  }
}
