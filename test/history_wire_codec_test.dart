import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/domain/event.dart';
import 'package:tandemlog/storage/history_wire_codec.dart';
import 'package:tandemlog/storage/unified_record.dart';

/// Value-level spelling of history v6 lines: registered defaults and packed
/// identifiers must round-trip exactly and have one spelling only.
const space = '11111111-1111-4111-8111-111111111111';
const epoch = '22222222-2222-4222-8222-222222222222';
const writer = '33333333-3333-4333-8333-333333333333';

const lettered = 'abcdef44-4444-4444-8444-444444444444';
const hash = '5f6b540d53fc8c3aeca9c77ed901db475faaed94f4fe950eaf32167e3e2a21e9';

Map<String, dynamic> schedule({String? due, String? recurrence}) => {
  'dueDate': due,
  'dueMaxDays': null,
  'dueMinDays': null,
  'dueTime': null,
  'recurrence': recurrence,
  'scheduledDate': null,
  'scheduledTime': null,
  'startDate': due,
  'startTime': null,
  'timeZone': null,
};

void main() {
  group('defaults', () {
    test(
      'Food container details and full contents leave out their defaults',
      () {
        const type = 'food.container.add/2';
        Map<String, dynamic> value(Object? estimated, int numerator) => {
          'creationBasis': <String, dynamic>{},
          'values': {
            'contents': {
              'denominator': 1,
              'numerator': numerator,
              'unit': null,
            },
            'createdAt': '2026-11-30',
            'details': {
              'brand': '',
              'estimated': estimated,
              'expiry': null,
              'location': 'Pantry',
              'retention': '',
              'size': '',
            },
            'fields': <Object?>[],
            'link': null,
            'observedDeletes': <Object?>[],
            'observedEdits': <Object?>[],
            'targets': <Object?>[],
          },
        };
        final full = value(false, 1);
        final slim = slimOpValue(type, full)!;
        expect((slim['values'] as Map)['contents'], <String, dynamic>{});
        expect((slim['values'] as Map)['details'], {'location': 'Pantry'});
        expect(
          canonicalDataJson(expandOpValue(type, slim)),
          canonicalDataJson(full),
        );
        // Not the default: kept, and still restored exactly.
        for (final other in [value(null, 1), value(true, 2)]) {
          final s = slimOpValue(type, other)!;
          expect(
            canonicalDataJson(expandOpValue(type, s)),
            canonicalDataJson(other),
          );
        }
        expect(
          ((slimOpValue(type, value(null, 2))!['values'] as Map)['details']
              as Map)['estimated'],
          isNull,
        );
        expect(
          (slimOpValue(type, value(null, 2))!['values'] as Map)['contents'],
          {'numerator': 2},
        );
        // Revision 1 keeps its null default for `estimated`.
        final r1 = slimOpValue('food.container.add/1', value(false, 1))!;
        expect(((r1['values'] as Map)['details'] as Map)['estimated'], false);
      },
    );

    test('a full schedule leaves out null fields and restores them', () {
      const type = 'tasks.task.update/1';
      final value = {
        'values': {
          'schedule': schedule(due: '2026-11-30', recurrence: 'every day'),
        },
      };
      final slim = slimOpValue(type, value)!;
      expect((slim['values'] as Map)['schedule'], {
        'dueDate': '2026-11-30',
        'recurrence': 'every day',
        'startDate': '2026-11-30',
      });
      expect(
        canonicalDataJson(expandOpValue(type, slim)),
        canonicalDataJson(value),
      );
    });

    test('a value missing a registered key is stored exact', () {
      // A patch that leaves a registered key out must not gain it on read.
      final partial = schedule()..remove('timeZone');
      expect(
        slimOpValue('tasks.task.update/1', {
          'values': {'schedule': partial},
        }),
        isNull,
      );
      expect(
        slimOpValue('media.playthrough.edit/2', {
          'playthrough': {'finished': '2026-01-01', 'id': writer},
        }),
        isNull,
      );
    });

    test('list items and nested positions use their own defaults', () {
      const type = 'media.list.edit/2';
      final value = {
        'members': [
          {'entry': writer, 'excluded': false, 'in': true},
          {'entry': space, 'excluded': true, 'in': true, 'manualPosition': 1},
        ],
        'values': <String, dynamic>{},
      };
      final slim = slimOpValue(type, value)!;
      expect(slim, {
        'members': [
          {'entry': writer},
          {'entry': space, 'excluded': true, 'manualPosition': 1},
        ],
      });
      expect(
        canonicalDataJson(expandOpValue(type, slim)),
        canonicalDataJson(value),
      );
    });

    test('types without rules are written unchanged', () {
      final value = {
        'auto': {'owned': null},
        'source': 'games-on',
      };
      expect(slimOpValue('media.entry.auto/2', value), same(value));
      expect(expandOpValue('media.entry.auto/2', value), same(value));
    });

    test('history. types share the rules of their live type', () {
      final value = {
        'values': {'schedule': schedule()},
      };
      expect(slimOpValue('history.tasks.task.update/1', value), {
        'values': {'schedule': <String, dynamic>{}},
      });
    });
  });

  group('lines', () {
    UnifiedRecord liveRecord(UnifiedChain chain) {
      final header = chain.nextLive([
        (s, c, h) => UnifiedEffect.joined(),
      ], ms: 1797000000000);
      chain.advance(chain.decode(header.encode()));
      return chain.nextLive([
        (sequence, clock, head) => UnifiedEffect(
          'task',
          LogEvent(space, writer, sequence, clock, writer, 'user.created', {
            'name': '#1 fan $hash',
          }).encode(previousHash: head),
        ),
      ], ms: 1797000000005);
    }

    test('a record round-trips with readable identifiers and hex hashes', () {
      final chain = UnifiedChain(space, epoch, writer);
      final record = liveRecord(chain);
      final line = jsonDecode(record.encode()) as Map<String, dynamic>;
      final op = (line['ops'] as List).single as Map<String, dynamic>;
      expect(op['subject'], writer);
      expect(line['hash'], hasLength(unifiedStoredHashLength));
      expect(line['hash'], record.hash.substring(0, 32));
      expect(line['hash'], matches(RegExp(r'^[0-9a-f]{32}$')));
      // Strings in values are written as they are, hashes and `#` included.
      expect(record.encode(), contains('"#1 fan $hash"'));
      final decoded = chain.decode(record.encode());
      expect(decoded.effects.single.raw, record.effects.single.raw);
    });

    test('other spellings of the same record are refused', () {
      final chain = UnifiedChain(space, epoch, writer);
      final record = liveRecord(chain);
      final raw = record.encode();
      // Earlier draft spellings: a packed UUID subject, a base64url record
      // hash; and an uppercase hex hash.
      const packed = '#MzMzMzMzQzODMzMzMzMzMw';
      final stored = record.hash.substring(0, 32);
      final base64Hash = base64Url
          .encode([
            for (var i = 0; i < 32; i += 2)
              int.parse(stored.substring(i, i + 2), radix: 16),
          ])
          .replaceAll('=', '');
      for (final variant in [
        raw.replaceFirst('"hash":"$stored"', '"hash":"$base64Hash"'),
        raw.replaceFirst(
          '"hash":"$stored"',
          '"hash":"${stored.toUpperCase()}"',
        ),
        raw.replaceFirst('"hash":"$stored"', '"hash":"${record.hash}"'),
        raw.replaceFirst('"value":', '"exact":'),
        raw.replaceFirst('"subject":"$writer"', '"subject":"$packed"'),
        raw.replaceFirst('"ops":[{', '"ops":[{"exact":{},'),
      ]) {
        expect(variant, isNot(raw));
        expect(
          () => chain.decode(variant),
          throwsA(isA<FormatFailure>()),
          reason: variant,
        );
      }
    });
  });
}
