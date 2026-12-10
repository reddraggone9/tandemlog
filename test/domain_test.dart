import 'dart:math';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/domain/event.dart';
import 'package:uuid/uuid.dart';

void main() {
  test(
    'deletion is a validated permanent tombstone in every arrival order',
    () {
      final space = const Uuid().v4(),
          writer = const Uuid().v4(),
          id = const Uuid().v4();
      final events = roundTripChain([
        LogEvent(space, writer, 1, testClock(1, 0), id, 'task.created', {
          'title': 'Old',
          'description': '',
          'assignee': writer,
        }),
        LogEvent(space, writer, 2, testClock(2, 0), id, 'task.deleted', {}),
        LogEvent(space, writer, 3, testClock(3, 0), id, 'task.edited', {
          'title': 'Later',
          'assignee': space,
        }),
        LogEvent(space, writer, 4, testClock(4, 0), id, 'task.completed', {
          'completedInstant': '2026-10-12T12:00:00.000000Z',
        }),
      ]);
      final expected = project([...events]);
      for (var i = 0; i < 20; i++) {
        final reordered = [...events]..shuffle(Random(i));
        expect(project(reordered), expected);
        expect(project(reordered)!['deleted'], isTrue);
      }
      expect(events[1].toJson()['version'], 1);
      expect(events[1].toJson()['format'], 'tandemlog.operation');
      expect(
        () => LogEvent.decode(
          LogEvent(space, writer, 5, testClock(5, 0), id, 'task.deleted', {
            'restore': true,
          }).encode(previousHash: events.last.hash),
        ),
        throwsA(isA<FormatFailure>()),
      );
    },
  );
  test(
    'canonical id check equals the package validator on lowercase shape',
    () {
      final shape = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      );
      bool reference(Object? v) =>
          v is String && shape.hasMatch(v) && Uuid.isValidUUID(fromString: v);
      const nil = '00000000-0000-0000-0000-000000000000',
          max = 'ffffffff-ffff-ffff-ffff-ffffffffffff';
      final bases = <String>[
        nil,
        max,
        const Uuid().v1(),
        const Uuid().v4(),
        const Uuid().v5(Namespace.url.value, 'fixture'),
        const Uuid().v6(),
        const Uuid().v7(),
        const Uuid().v8(),
        '12345678-9abc-4def-8123-456789abcdef',
      ];
      const alphabet = '0123456789abcdefABCDEFgz-_ .:\n\u00e9';
      final candidates = <Object?>[null, 1, <String>[], '', ...bases];
      for (final base in bases) {
        candidates.addAll([
          base.toUpperCase(),
          '$base\n',
          '\n$base',
          base.substring(1),
          '${base}0',
          base.replaceAll('-', ''),
        ]);
        for (var i = 0; i < base.length; i++) {
          for (final c in alphabet.split('')) {
            candidates.add(base.replaceRange(i, i + 1, c));
          }
        }
      }
      for (final version in '0123456789abcdef'.split('')) {
        for (final variant in '0123456789abcdef'.split('')) {
          candidates.add(
            '12345678-9abc-${version}def-${variant}123-456789abcdef',
          );
        }
      }
      var accepted = 0;
      for (final v in candidates) {
        expect(isCanonicalId(v), reference(v), reason: '$v');
        if (reference(v)) accepted++;
      }
      expect(accepted, greaterThan(bases.length));
    },
  );

  test(
    'canonical UUID admission matches namespace validation and rejects aliases',
    () {
      final good = const Uuid().v4();
      for (final id in [
        good,
        const Uuid().v5(good, 'fixture'),
        '00000000-0000-0000-0000-000000000000',
        'ffffffff-ffff-ffff-ffff-ffffffffffff',
      ]) {
        expect(isCanonicalId(id), isTrue);
        expect(() => const Uuid().v5(id, 'successor'), returnsNormally);
      }
      for (final bad in [
        '------------------------------------',
        '11111111-1111-1111-1111-111111111111',
        good.toUpperCase(),
        good.replaceAll('-', ''),
      ]) {
        expect(isCanonicalId(bad), isFalse);
        for (final entry in [
          LogEvent(good, good, 1, testClock(1, 0), bad, 'user.created', {
            'name': 'Fixture',
          }),
          LogEvent(
            good,
            good,
            1,
            testClock(1, 0),
            good,
            'task.completionUndone',
            {'completion': '$bad:1'},
          ),
          LogEvent(good, good, 1, testClock(1, 0), good, 'task.edited', {
            'tagChanges': {
              'add': <String>[],
              'remove': ['$bad:1:0'],
            },
          }),
        ]) {
          expect(
            () => LogEvent.decode(entry.encode()),
            throwsA(isA<FormatFailure>()),
          );
        }
      }
    },
  );
  test(
    'all arrival permutations yield identical field conflict and undo state',
    () {
      final space = const Uuid().v4(),
          a = const Uuid().v4(),
          b = const Uuid().v4(),
          id = const Uuid().v4();
      final events = [
        LogEvent(space, a, 1, testClock(1, 0), id, 'task.created', {
          'title': 'First',
          'description': '',
          'assignee': a,
        }),
        LogEvent(space, a, 2, testClock(2, 0), id, 'task.edited', {
          'title': 'A',
        }),
        LogEvent(space, b, 1, testClock(2, 0), id, 'task.edited', {
          'title': 'B',
        }),
        LogEvent(space, a, 3, testClock(3, 0), id, 'task.completed', {
          'completedInstant': '2026-10-12T12:00:00.000000Z',
        }),
        LogEvent(space, a, 4, testClock(4, 0), id, 'task.completionUndone', {
          'completion': '$a:3',
        }),
      ];
      final expected = project([...events]);
      for (var i = 0; i < 100; i++) {
        expect(project([...events]..shuffle(Random(i))), expected);
      }
      expect(expected!['completed'], false);
      expect(expected['title'], a.compareTo(b) > 0 ? 'A' : 'B');
    },
  );
  test('unknown event/fields and counter overflow are rejected', () {
    final id = const Uuid().v4();
    for (final e in [
      LogEvent(id, id, 1, testClock(1, 0), id, 'future.event', {}),
      LogEvent(id, id, 1, testClock(1, 0), id, 'task.created', {
        'title': 'Fixture',
        'description': '',
        'assignee': id,
        'futureField': {'unsupported': true},
      }),
      LogEvent(id, id, 1, testClock(1, 0), id, 'user.created', {
        'name': 'Kim',
        'future': true,
      }),
      LogEvent(id, id, 1, testClock(9007199254740992, 0), id, 'user.created', {
        'name': 'Kim',
      }),
    ]) {
      expect(() => LogEvent.decode(e.encode()), throwsA(isA<FormatFailure>()));
    }
  });
  test(
    'historical v1 events and invalid new active fields fail explicitly',
    () {
      final id = const Uuid().v4();
      final old = LogEvent(id, id, 1, testClock(1, 0), id, 'user.created', {
        'name': 'Fixture',
      }).toJson()..['v'] = 1;
      expect(
        () => LogEvent.decode(jsonEncode(old)),
        throwsA(isA<FormatFailure>()),
      );
      for (final e in [
        LogEvent(id, id, 1, testClock(1, 0), id, 'task.edited', {
          'schedule': {'startDate': '2026-11-02', 'dueDate': '2026-11-01'},
        }),
        LogEvent(id, id, 1, testClock(1, 0), id, 'task.edited', {
          'schedule': {'timeZone': 'Unrecognised/Place'},
        }),
        LogEvent(id, id, 1, testClock(1, 0), id, 'task.edited', {
          'schedule': {'futureField': 'value'},
        }),
        LogEvent(id, id, 1, testClock(1, 0), id, 'task.completed', {
          'completedInstant': '2026-02-30T00:00:00.000000Z',
        }),
        LogEvent(id, id, 1, testClock(1, 0), id, 'task.moved', {'before': id}),
        LogEvent(id, id, 1, testClock(1, 0), id, 'task.edited', {
          'tagChanges': {
            'add': ['tag'],
            'remove': ['not-observed-token'],
          },
        }),
      ]) {
        expect(
          () => LogEvent.decode(e.encode()),
          throwsA(isA<FormatFailure>()),
        );
      }
    },
  );
}

EventClock testClock(int wallMs, int increment) => EventClock(
  BigInt.from(wallMs) * BigInt.from(1000000) + BigInt.from(increment),
);

List<LogEvent> roundTripChain(List<LogEvent> events) {
  String? head;
  return events.map((event) {
    final decoded = LogEvent.decode(event.encode(previousHash: head));
    head = decoded.hash;
    return decoded;
  }).toList();
}
