import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/domain/event.dart';
import 'package:tandemlog/domain/projection.dart'
    show deriveSuccessorSnapshot, successorDigest;
import 'package:tandemlog/storage/history_wire_codec.dart' show unpackWire;
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/task_store.dart';
import 'package:uuid/uuid.dart';
import '../integration_test/native_text_fixtures.dart';
import 'support/v6_history.dart';

final _library = Platform.environment['TANDEMLOG_TEXT_LIBRARY'];

String _successorId(String parent) => const Uuid().v5(parent, 'successor');

/// The ops of [type] in [writer]'s file, as stored on the line.
List<Map<String, dynamic>> _lineOps(String folder, String writer, String type) {
  final lines = File('$folder/$writer.applog').readAsLinesSync().skip(1);
  return [
    for (final line in lines)
      for (final op in (jsonDecode(line) as Map)['ops'] as List)
        if ((op as Map)['type'] == type) op.cast<String, dynamic>(),
  ];
}

/// The fields a successor copies; schedule keys that are null are left out
/// (a successor row has every key, a created task only the set ones).
Map<String, dynamic> _shape(Map<String, dynamic>? row) => {
  for (final key in ['title', 'description', 'assignee', 'tags'])
    key: row?[key],
  'schedule': {
    for (final MapEntry(:key, :value) in (row?['schedule'] as Map).entries)
      key: ?value,
  },
};

void main() {
  final skip = _library == null
      ? 'Requires the production text engine.'
      : false;
  late Directory root;
  late String shared;
  late TaskStore store;
  late String user;
  final opened = <TaskStore>[];

  Future<TaskStore> open(String folder, String profile) async {
    final s = await openNativeFixtureStore(
      LocalLogFolder(folder),
      '${root.path}/$profile',
      nativeLibraryPath: _library,
    );
    opened.add(s);
    return s;
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('derived-successor-');
    shared = (await Directory('${root.path}/shared').create()).path;
    store = await open(shared, 'a');
    user = const Uuid().v4();
    await store.command(user, 'user.created', {'name': 'Synthetic'});
  });
  tearDown(() async {
    for (final s in opened.reversed) {
      await s.close();
    }
    opened.clear();
    await root.delete(recursive: true);
  });

  Future<String> chore(TaskStore s, {String rule = 'every day'}) async {
    final id = const Uuid().v4();
    await s.createNativeFixtureTask(id, {
      'title': 'Check the mailbox',
      'description': 'Bring in packages too.',
      'assignee': user,
      'tags': ['chore'],
      'schedule': {
        'dueDate': '2030-05-14',
        'startDate': '2030-05-14',
        'startTime': '17:00',
        'recurrence': rule,
      },
    });
    return id;
  }

  Future<LogEvent> complete(TaskStore s, String id, int day) => s.complete(
    id,
    completionInstant: DateTime.utc(2030, 5, day, 12),
    localZoneId: 'UTC',
  );

  test(
    'a text completion stores only the changed dates and rebuilds the same successor',
    () async {
      final parent = await chore(store);
      final before = _shape(store.visibleTaskRow(parent));
      final done = await complete(store, parent, 14);
      expect(done.type, 'task.completedWithText');
      expect(done.operationRevision, 6);
      expect(done.data['successor'], {
        'id': _successorId(parent),
        'digest': matches(RegExp(r'^[A-Za-z0-9_-]{22}$')),
      });
      expect(done.data['next'], {
        'dueDate': '2030-05-15',
        'startDate': '2030-05-15',
      });
      final op = _lineOps(shared, store.writer, 'tasks.task.complete/6').single;
      final values = (op['value'] as Map)['values'] as Map;
      expect(values.containsKey('successor'), isFalse);
      expect(values['next'], done.data['next']);
      expect(values['inheritance'], isA<Map>());

      final child = _shape(store.visibleTaskRow(_successorId(parent)));
      expect(child, {
        ...before,
        'schedule': {
          ...(before['schedule'] as Map),
          'dueDate': '2030-05-15',
          'startDate': '2030-05-15',
        },
      });

      // Another installation reads the line and rebuilds the same row.
      final reader = await open(shared, 'reader');
      expect(_shape(reader.visibleTaskRow(_successorId(parent))), child);
      // Full audit (throws on any refused byte), then a forced replay.
      await reader.verifyHistory();
      await reader.rebuildCache();
      expect(_shape(reader.visibleTaskRow(_successorId(parent))), child);
    },
    skip: skip,
  );

  group('lean proofs (revision 6)', () {
    Map<String, dynamic> copy(Object? v) =>
        jsonDecode(jsonEncode(v)) as Map<String, dynamic>;
    LogEvent taskEvent(String id) => decodeFolderLog(shared, store.writer)
        .expand((r) => r.effects)
        .map((e) => e.task)
        .firstWhere((e) => e?.id == id)!;

    test('the line holds sequences and history hashes only', () async {
      final parent = await chore(store);
      final done = await complete(store, parent, 14);
      expect(done.operationRevision, 6);
      final op = _lineOps(shared, store.writer, 'tasks.task.complete/6').single;
      final packed =
          ((op['value'] as Map)['values'] as Map)['inheritance'] as Map;
      // On the line, namespace UUIDs and hashes are packed (# + 22 / 43).
      expect(
        (packed['frontiers'] as Map).keys,
        everyElement(matches(RegExp(r'^#[A-Za-z0-9_-]{22}$'))),
      );
      final proof = unpackWire(packed) as Map;
      expect((proof['frontiers'] as Map).values, everyElement(isA<int>()));
      expect(proof['fields'], {
        for (final field in ['title', 'description'])
          field: {'historyHash': matches(RegExp(r'^[0-9a-f]{64}$'))},
      });
      // A reader rebuilds the full proof the writer would have stored.
      final full = expandCompletionProof(
        copy(proof),
        parent: parent,
        hashOf: (id) => taskEvent(id).hash!,
        contextOf: (entity, field) => ('c$entity$field', 's$entity$field'),
      );
      expect(
        (full['frontiers'] as Map).values,
        everyElement(containsPair('hash', isA<String>())),
      );
      expect(leanCompletionProof(full), proof);
    }, skip: skip);

    test('one spelling per revision', () async {
      final parent = await chore(store);
      final done = await complete(store, parent, 14);
      final lean = done.data;
      String raw(Map<String, dynamic> data, int revision) => LogEvent(
        done.space,
        done.writer,
        done.sequence,
        done.clock,
        done.entity,
        done.type,
        data,
        operationRevision: revision,
      ).encode(previousHash: '0' * 64);
      expect(LogEvent.decode(raw(lean, 6)).operationRevision, 6);
      final inheritance = lean['inheritance'] as Map<String, dynamic>;
      final full = expandCompletionProof(
        copy(inheritance),
        parent: parent,
        hashOf: (id) => taskEvent(id).hash!,
        contextOf: (entity, field) => ('a' * 64, 'b' * 64),
      );
      final invalid = <String, Map<String, dynamic>>{
        'full proof at revision 6': {...lean, 'inheritance': full},
        'zero sequence': {
          ...lean,
          'inheritance': {
            ...inheritance,
            'frontiers': {
              ...(inheritance['frontiers'] as Map<String, dynamic>),
              const Uuid().v4(): 0,
            },
          },
        },
        // review 12-19 #6: the revision decides the spelling, not the
        // first frontier value.
        'empty frontier at revision 6': {
          ...lean,
          'inheritance': {...inheritance, 'frontiers': <String, dynamic>{}},
        },
        'a full entry after lean ones': {
          ...lean,
          'inheritance': {
            ...inheritance,
            'frontiers': {
              ...(inheritance['frontiers'] as Map<String, dynamic>),
              'ffffffff-ffff-4fff-8fff-ffffffffffff': {
                'seq': 1,
                'hash': 'a' * 64,
              },
            },
          },
        },
        'context kept in a lean field': {
          ...lean,
          'inheritance': {
            ...inheritance,
            'fields': {
              ...(inheritance['fields'] as Map<String, dynamic>),
              'title': {
                ...((inheritance['fields'] as Map)['title'] as Map),
                'seedHash': 'b' * 64,
              },
            },
          },
        },
      };
      for (final MapEntry(:key, :value) in invalid.entries) {
        expect(
          () => LogEvent.decode(raw(value, 6)),
          throwsA(isA<FormatFailure>()),
          reason: key,
        );
      }
      expect(
        () => LogEvent.decode(raw(lean, 5)),
        throwsA(isA<FormatFailure>()),
        reason: 'lean proof at revision 5',
      );
      expect(
        () => LogEvent.decode(
          raw({
            ...lean,
            'inheritance': {
              ...full,
              'frontiers': {
                '00000000-ffff-4fff-8fff-ffffffffffff': 1,
                ...(full['frontiers'] as Map<String, dynamic>),
              },
            },
          }, 5),
        ),
        throwsA(isA<FormatFailure>()),
        reason: 'a lean entry first in a revision 5 proof',
      );
      // The writer picks revision 6 only when every proof it has is lean.
      expect(
        hasLeanCompletionProof({
          'inheritance': {'frontiers': <String, dynamic>{}},
          'checklist': {
            'frontiers': {'ffffffff-ffff-4fff-8fff-ffffffffffff': 1},
          },
        }),
        isFalse,
      );
      expect(hasLeanCompletionProof(lean), isTrue);
      expect(hasLeanCompletionProof({...lean, 'inheritance': full}), isFalse);
    }, skip: skip);

    test('a lean proof with another history hash is refused', () async {
      final parent = await chore(store);
      final done = await complete(store, parent, 14);
      final records = decodeFolderLog(shared, store.writer);
      final last = records.last;
      final builder = AppLogBuilder.after(
        last.space,
        last.epoch,
        store.writer,
        records.sublist(0, records.length - 1),
      );
      final data = copy(done.data);
      ((data['inheritance'] as Map)['fields'] as Map)['title'] = {
        'historyHash': 'f' * 64,
      };
      builder.task(
        LogEvent(
          done.space,
          done.writer,
          done.sequence,
          done.clock,
          done.entity,
          done.type,
          data,
          operationRevision: 6,
        ),
        ms: msOf(last.clock),
        observed: last.observed,
      );
      final folder = await Directory('${root.path}/tampered').create();
      for (final f in Directory(shared).listSync().whereType<File>()) {
        f.copySync('${folder.path}/${f.uri.pathSegments.last}');
      }
      File(
        '${folder.path}/${store.writer}.applog',
      ).writeAsBytesSync(builder.bytes);
      Object? error;
      TaskStore? reader;
      try {
        reader = await open(folder.path, 'reader');
        await reader.verifyHistory();
      } catch (e) {
        error = e;
      }
      // Either the open or the full audit stops on the proof itself.
      expect('$error', contains('Observed parent text proof differs'));
      if (reader != null) {
        expect(reader.visibleTaskRow(_successorId(parent)), isNull);
      }
    }, skip: skip);
  });

  test('a chain of derived successors reads back after a fresh open', () async {
    var id = await chore(store);
    final ids = [id];
    for (var day = 14; day < 18; day++) {
      final done = await complete(store, id, day);
      expect(done.operationRevision, 6, reason: 'day $day');
      id = _successorId(id);
      ids.add(id);
    }
    final rows = {for (final i in ids) i: _shape(store.visibleTaskRow(i))};
    expect(rows[ids.last]!['title'], 'Check the mailbox');
    expect((rows[ids.last]!['schedule'] as Map)['dueDate'], '2030-05-18');
    await store.close();
    opened.remove(store);
    final again = await open(shared, 'a');
    final reader = await open(shared, 'reader');
    for (final s in [again, reader]) {
      for (final i in ids) {
        expect(_shape(s.visibleTaskRow(i)), rows[i], reason: i);
      }
    }
  }, skip: skip);

  test(
    'a long chain whose older links were forgotten rebuilds oldest first',
    () async {
      var id = await chore(store);
      final ids = [id];
      for (var day = 14; day < 26; day++) {
        expect((await complete(store, id, day)).operationRevision, 6);
        id = _successorId(id);
        ids.add(id);
      }
      final rows = {for (final i in ids) i: _shape(store.visibleTaskRow(i))};
      // Nothing cached: completing the newest needs its seed, whose parent
      // needs its seed, and so on back to the first completion.
      store.forgetDerivedSuccessors();
      final done = await complete(store, ids.last, 26);
      expect(done.operationRevision, 6);
      expect(
        (_shape(store.visibleTaskRow(_successorId(ids.last)))['schedule']
            as Map)['dueDate'],
        '2030-05-27',
      );
      store.forgetDerivedSuccessors();
      await store.rebuildCache();
      for (final i in ids) {
        expect(_shape(store.visibleTaskRow(i)), rows[i], reason: i);
      }
      expect(
        TaskStore.derivedSuccessorCacheEntries,
        greaterThanOrEqualTo(ids.length),
      );
    },
    skip: skip,
  );

  test(
    'every 64th link of a chain stores the full snapshot (keyframe)',
    () async {
      // review 12-19 #7: rebuilding the current task walks at most 63
      // derived completions back to a stored snapshot.
      var id = await chore(store);
      final revisions = <int>[];
      const n = TaskStore.successorKeyframeInterval;
      for (var day = 14; day < 14 + n + 2; day++) {
        final done = await complete(store, id, day);
        revisions.add(done.operationRevision!);
        if (revisions.length == n) {
          expect(done.data.containsKey('next'), isFalse);
          expect((done.data['successor'] as Map).keys, contains('title'));
        }
        id = _successorId(id);
      }
      expect(revisions.take(n - 1), everyElement(6));
      expect(revisions[n - 1], lessThan(5), reason: 'link $n is a keyframe');
      expect(revisions.skip(n), everyElement(6), reason: 'then derived again');
      final row = _shape(store.visibleTaskRow(id));
      store.forgetDerivedSuccessors();
      await store.rebuildCache();
      expect(_shape(store.visibleTaskRow(id)), row);
      final reader = await open(shared, 'reader');
      expect(_shape(reader.visibleTaskRow(id)), row);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'undo and recompletion of a derived completion; two seeds fall back',
    () async {
      final parent = await chore(store);
      final child = _successorId(parent);
      final first = await complete(store, parent, 14);
      expect(first.operationRevision, 6);
      expect((await store.undoOperations([first.id])).error, isNull);
      expect(store.visibleTaskRow(child), isNull);
      expect(store.visibleTaskRow(parent)!['completed'], isNot(true));
      final again = await complete(store, parent, 15);
      expect(again.operationRevision, 6);
      final row = _shape(store.visibleTaskRow(child));
      // "every day" counts from the due date, not the completion day.
      expect((row['schedule'] as Map)['dueDate'], '2030-05-15');
      // The child now has two creating completions: its own completion keeps
      // the snapshot instead of choosing between them.
      expect((await complete(store, child, 16)).operationRevision, 3);
      final reader = await open(shared, 'reader');
      expect(_shape(reader.visibleTaskRow(child)), row);
      expect(
        _shape(reader.visibleTaskRow(_successorId(child))),
        _shape(store.visibleTaskRow(_successorId(child))),
      );
    },
    skip: skip,
  );

  test(
    'a parent whose plain fields differ from its text keeps the snapshot (r3)',
    () async {
      final parent = await chore(store);
      final capture = await store.captureTaskText(parent);
      try {
        final field = capture.fields['title']!;
        final draft = field.document.captureDraft(actorClientId: field.actor)
          ..replaceText('Check the mailbox and the porch');
        final prepared = draft.prepareSave();
        OperationReceipt? receipt;
        await store.editNativeTask(parent, {
          'title': {
            'context': field.context,
            'allocation': field.allocation,
            'actor': field.actor,
            'update': prepared.update.encoded,
          },
        }, onPrepared: (value) => receipt = value);
        prepared.commit(receiptUpdate: prepared.update);
        store.registerTextOperation(receipt!, capture);
      } finally {
        store.releaseTextCapture(capture);
      }
      final done = await complete(store, parent, 14);
      expect(done.operationRevision, 3);
      expect(
        (done.data['successor'] as Map)['title'],
        'Check the mailbox and the porch',
      );
      expect(
        store.visibleTaskRow(_successorId(parent))!['title'],
        'Check the mailbox and the porch',
      );
      // Its successor's plain title is that text again: the next one derives.
      expect(
        (await complete(store, _successorId(parent), 15)).operationRevision,
        6,
      );
    },
    skip: skip,
  );

  test(
    'an edit the completing writer had not seen stays out of the successor',
    () async {
      final other = const Uuid().v4();
      await store.command(other, 'user.created', {'name': 'Other'});
      final parent = await chore(store);
      // Writer B works offline on a copy of the folder.
      final offline = '${root.path}/offline';
      await Directory(offline).create();
      for (final f in Directory(shared).listSync().whereType<File>()) {
        f.copySync('$offline/${f.uri.pathSegments.last}');
      }
      final b = await open(offline, 'b');
      await b.command(parent, 'task.edited', {'assignee': other});
      // A completes later without having seen B's edit.
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final done = await complete(store, parent, 14);
      expect(done.operationRevision, 6);
      File(
        '$offline/${b.writer}.applog',
      ).copySync('$shared/${b.writer}.applog');

      final reader = await open(shared, 'reader');
      // B's edit is ordered before the completion but was outside A's
      // frontier: the parent has it, the successor keeps what A saw.
      expect(reader.visibleTaskRow(_successorId(parent))!['assignee'], user);
      expect(await store.refresh(), isTrue);
      expect(store.visibleTaskRow(_successorId(parent))!['assignee'], user);
      final edits = reader.rows.where((r) => r['id'] == parent).toList();
      if (edits.isNotEmpty) expect(edits.single['assignee'], other);
    },
    skip: skip,
  );

  group('successor digest (review: non-text fields)', () {
    List<LogEvent> parentEvents(String parent) => [
      for (final r in decodeFolderLog(shared, store.writer))
        for (final e in r.effects)
          if (e.task?.entity == parent) e.task!,
    ];
    LogEvent withData(LogEvent e, Map<String, dynamic> data) => LogEvent(
      e.space,
      e.writer,
      e.sequence,
      e.clock,
      e.entity,
      e.type,
      data,
      operationRevision: e.operationRevision,
    );

    test('the completion stores the digest of the rebuilt snapshot', () async {
      final parent = await chore(store);
      final done = await complete(store, parent, 14);
      final op = _lineOps(shared, store.writer, 'tasks.task.complete/6').single;
      final digest = (done.data['successor'] as Map)['digest'];
      expect(
        ((op['value'] as Map)['values'] as Map)['successorDigest'],
        digest,
      );
      final rebuilt = deriveSuccessorSnapshot(
        done,
        parentEvents(parent),
        const [],
        (_) => throw StateError('no seeds'),
      );
      expect(successorDigest(rebuilt), digest);
    }, skip: skip);

    test('a rebuild that differs from what the writer saw stops', () async {
      final parent = await chore(store);
      final other = const Uuid().v4();
      await store.command(other, 'user.created', {'name': 'Other'});
      await store.command(parent, 'task.edited', {'assignee': other});
      final done = await complete(store, parent, 14);
      expect(done.operationRevision, 6);
      final events = parentEvents(parent);
      final edit = events.singleWhere((e) => e.type == 'task.edited');
      // Same positions, other content (what a fresh device would read from a
      // substituted peer file, or a changed projection would produce): the
      // assignee is not covered by the text proof, so only the digest sees it.
      final substituted = [
        for (final e in events) e == edit ? withData(e, {'assignee': user}) : e,
      ];
      expect(
        () => deriveSuccessorSnapshot(
          done,
          substituted,
          const [],
          (_) => throw StateError('no seeds'),
        ),
        throwsA(
          isA<FormatFailure>().having(
            (f) => f.message,
            'message',
            contains('differs from what its writer saw'),
          ),
        ),
      );
      // A tampered digest stops the same way.
      final forged = withData(done, {
        ...done.data,
        'successor': {
          ...(done.data['successor'] as Map),
          'digest': 'AAAAAAAAAAAAAAAAAAAAAA',
        },
      });
      expect(
        () => deriveSuccessorSnapshot(
          forged,
          events,
          const [],
          (_) => throw StateError('no seeds'),
        ),
        throwsA(isA<FormatFailure>()),
      );
      // Before the frontier has all arrived, the rebuild is provisional.
      expect(
        deriveSuccessorSnapshot(
          done,
          substituted,
          const [],
          (_) => throw StateError('no seeds'),
          frontierAdmitted: false,
        )['assignee'],
        user,
      );
    }, skip: skip);
  });

  group('a reader that gets the completion before what it depends on', () {
    // Writer B edits the parent; A sees the edit and completes (revision 5,
    // B's edit inside the frontier). A reader that has A's completion but not
    // yet B's edit must wait for it, then rebuild the same successor.
    late String parent, other;
    late Map<String, dynamic> expected;
    late Map<String, List<int>> withoutEdit, beforeCompletion, all;
    late TaskStore b;

    Map<String, List<int>> files(String folder) => {
      for (final f in Directory(folder).listSync().whereType<File>())
        f.uri.pathSegments.last: f.readAsBytesSync(),
    };

    Future<String> folderOf(Map<String, List<int>> bytes, String name) async {
      final dir = await Directory('${root.path}/$name').create();
      for (final e in bytes.entries) {
        File('${dir.path}/${e.key}').writeAsBytesSync(e.value);
      }
      return dir.path;
    }

    void put(String folder, String name, List<int> bytes) =>
        File('$folder/$name').writeAsBytesSync(bytes);

    setUp(() async {
      other = const Uuid().v4();
      await store.command(other, 'user.created', {'name': 'Other'});
      parent = await chore(store);
      b = await open(shared, 'b');
      final bFile = '${b.writer}.applog';
      final bJoined = File('$shared/$bFile').readAsBytesSync();
      await b.command(parent, 'task.edited', {'assignee': other});
      expect(await store.refresh(), isTrue);
      expect(store.visibleTaskRow(parent)!['assignee'], other);
      beforeCompletion = files(shared);
      final done = await complete(store, parent, 14);
      expect(done.operationRevision, 6);
      expected = _shape(store.visibleTaskRow(_successorId(parent)));
      expect(expected['assignee'], other);
      all = files(shared);
      withoutEdit = {...all, bFile: bJoined};
    });

    test('a fresh reader holds the completion, then rebuilds it', () async {
      final folder = await folderOf(withoutEdit, 'late');
      final reader = await open(folder, 'reader');
      // Nothing stale is shown: no successor yet, the parent not completed.
      expect(reader.visibleTaskRow(_successorId(parent)), isNull);
      expect(reader.visibleTaskRow(parent)!['assignee'], user);
      put(folder, '${b.writer}.applog', all['${b.writer}.applog']!);
      expect(await reader.refresh(), isTrue);
      expect(_shape(reader.visibleTaskRow(_successorId(parent))), expected);
      await reader.verifyHistory();
      await reader.rebuildCache();
      expect(_shape(reader.visibleTaskRow(_successorId(parent))), expected);
    }, skip: skip);

    test('a fresh reader without the editing writer at all', () async {
      final folder = await folderOf(
        {...all}..remove('${b.writer}.applog'),
        'missing',
      );
      final reader = await open(folder, 'reader');
      expect(reader.visibleTaskRow(_successorId(parent)), isNull);
      put(folder, '${b.writer}.applog', all['${b.writer}.applog']!);
      expect(await reader.refresh(), isTrue);
      expect(_shape(reader.visibleTaskRow(_successorId(parent))), expected);
    }, skip: skip);

    test('an open reader gets the completion first, the edit later', () async {
      final bFile = '${b.writer}.applog';
      final folder = await folderOf({
        ...beforeCompletion,
        bFile: withoutEdit[bFile]!,
      }, 'warm');
      final reader = await open(folder, 'reader');
      expect(reader.visibleTaskRow(parent)!['assignee'], user);
      put(folder, '${store.writer}.applog', all['${store.writer}.applog']!);
      await reader.refresh();
      expect(reader.visibleTaskRow(_successorId(parent)), isNull);
      put(folder, bFile, all[bFile]!);
      expect(await reader.refresh(), isTrue);
      expect(_shape(reader.visibleTaskRow(_successorId(parent))), expected);
      // A second reader that saw everything at once agrees.
      final whole = await open(await folderOf(all, 'whole'), 'whole');
      expect(_shape(whole.visibleTaskRow(_successorId(parent))), expected);
    }, skip: skip);
  });
}
