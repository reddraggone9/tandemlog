import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/utf8_size_guard_cases.dart';

void main() {
  test('UTF8 size guards retain e23 caller errors and ordering', () {
    final expected =
        jsonDecode(
              File(
                'test/fixtures/utf8-size-guards/callers-e23.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    // History format v6 (ADR0039) changed exactly two entries of the e23
    // snapshot: an action line no longer carries `v`, so `{}` now fails on
    // its missing fields (still a format error before any hash), and the
    // constructed action is a v6 line (frozen in action-v6.jsonl).
    final v6Action = File(
      'test/fixtures/utf8-size-guards/action-v6.jsonl',
    ).readAsLinesSync().single;
    expect(utf8CallerOutcomes(), {
      ...expected['errors'] as Map<String, dynamic>,
      'action.formatBeforeHash': {
        'type': 'FormatFailure',
        'message':
            'Unknown action fields. Update the app; history was preserved.',
      },
    });
    expect(utf8FrozenRecordValues(), {
      ...expected['wire'] as Map<String, dynamic>,
      'constructedAction': v6Action,
    });
  });

  test(
    'current operation fixtures and independent Unicode action stay frozen',
    () {
      for (final (name, expected) in [
        (
          'persons.operations',
          '4c8c32877d15e520e510a8d96d4b38fb9cd16787f9a15c1875e010f3e52b741d',
        ),
        (
          'food.operations',
          '79de9af9c528fafebea549beb95397d15b0549d05412eb106e379cb9933d369f',
        ),
      ]) {
        expect(
          sha256
              .convert(
                File(
                  'test/fixtures/current-operation-v1/$name',
                ).readAsBytesSync(),
              )
              .toString(),
          expected,
        );
      }
      final raw = File(
        'test/fixtures/utf8-size-guards/action-v6.jsonl',
      ).readAsLinesSync().single;
      expect(namedAction().encode(), raw);
    },
  );
}
