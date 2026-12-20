import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/domain/event.dart';
import 'package:tandemlog/storage/local_profile_database.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/storage/unified_history.dart';
import 'package:tandemlog/storage/unified_manifest.dart';
import 'unified_conversion_test.dart' as fixture;

/// Format conversions in the manifest (ADR0039, review 12-19 #4): the
/// anchored prefix and the list of conversions are separate, so a later
/// conversion appends an entry instead of overloading one field. A profile
/// bound to any listed epoch is checked against that conversion's sources.
const owner = fixture.owner, space = fixture.space;
const older = '77777777-7777-4777-8777-777777777777';
const unlisted = '88888888-8888-4888-8888-888888888888';
final olderHead = 'ab' * 32;

UnifiedManifest withConversions(
  UnifiedManifest m,
  List<Map<String, dynamic>> conversions,
) => UnifiedManifest(
  m.space,
  m.epoch,
  m.sourceDigest,
  m.owners,
  m.referenceAuthors,
  anchored: m.anchored,
  conversions: conversions,
);

void main() {
  late Directory root;
  late UnifiedManifest base;
  late LocalLogFolder folder;
  final opened = <UnifiedHistory>[];
  final profiles = <LocalProfileDatabase>[];

  setUp(() async {
    root = await Directory.systemTemp.createTemp('tandemlog-adoption-');
    final p = fixture.plan();
    final converted = p.convert(fixture.ack(p));
    base = converted.manifest;
    folder = LocalLogFolder(
      (await Directory('${root.path}/shared').create()).path,
    );
    for (final e in converted.files.entries) {
      await folder.create(e.key, Uint8List.fromList(e.value));
    }
  });
  tearDown(() async {
    for (final h in opened) {
      await h.close();
    }
    opened.clear();
    for (final p in profiles) {
      await p.close();
    }
    profiles.clear();
    await root.delete(recursive: true);
  });

  Future<void> putManifest(UnifiedManifest m) => File(
    '${folder.location}/tandemlog-space.json',
  ).writeAsString(m.encode(), flush: true);

  /// A profile bound to [epoch] whose own protected head is [sequence]/[hash].
  Future<LocalProfileDatabase> boundProfile(
    String epoch,
    int sequence,
    String hash,
  ) async {
    final p = await LocalProfileDatabase.open(
      '${root.path}/profile-${profiles.length}',
    );
    profiles.add(p);
    p.transaction(() {
      p.database.execute('INSERT INTO protected_settings VALUES (1,?,?)', [
        owner,
        utf8.encode(jsonEncode({'writer': owner, 'appearance': 'system'})),
      ]);
      p.database.execute(
        'INSERT INTO protected_app_workspaces VALUES (?,?,?,?)',
        [
          space,
          epoch,
          '{}',
          jsonEncode([owner]),
        ],
      );
      p.database.execute(
        'INSERT INTO protected_app_heads VALUES (?,?,?,?,?,?,?,?)',
        [space, epoch, owner, sequence, hash, 0, 'x', sequence],
      );
    });
    return p;
  }

  Future<UnifiedHistory> open(LocalProfileDatabase p) async {
    final h = await UnifiedHistory.open(
      folder,
      profile: p,
      writer: owner,
      now: () => DateTime.utc(2026, 12, 20),
    );
    opened.add(h);
    return h;
  }

  Map<String, dynamic> current() => base.conversions.single;

  test('the manifest keeps the anchored prefix apart from the conversions', () {
    final j = jsonDecode(base.encode()) as Map<String, dynamic>;
    expect(j.keys, containsAll(['anchored', 'conversions']));
    expect(j, isNot(contains('sourceEpoch')));
    expect(j, isNot(contains('converted')));
    expect(
      (j['anchored'] as Map)[owner].keys,
      unorderedEquals(['count', 'head']),
    );
    expect(j['conversions'], hasLength(1));
    expect(
      UnifiedManifest.decode(base.encode()).encode(),
      base.encode(),
      reason: 'round-trips canonically',
    );
  });

  test('a second conversion appends an entry; both decode', () {
    final m = withConversions(base, [
      {
        'from': older,
        'sources': {
          owner: {'count': 3, 'head': olderHead},
        },
      },
      current(),
    ]);
    expect(UnifiedManifest.decode(m.encode()).conversions, hasLength(2));
    expect(m.conversionFrom(older)!['sources'][owner]['count'], 3);
    expect(m.conversionFrom(unlisted), isNull);
  });

  for (final bad in <String, List<Map<String, dynamic>> Function()>{
    'a repeated source epoch': () => [current(), current()],
    'the current epoch as a source': () => [
      {'from': base.epoch, 'sources': current()['sources']},
    ],
    'a source without a head': () => [
      {
        'from': older,
        'sources': {
          owner: {'count': 3},
        },
      },
    ],
    'an extra key': () => [
      {...current(), 'note': 'x'},
    ],
    'no conversions beside an anchored prefix': () => [],
  }.entries) {
    test('refuses ${bad.key}', () {
      expect(
        () => withConversions(base, bad.value()),
        throwsA(isA<FormatFailure>()),
      );
    });
  }

  test('a profile bound to the latest source epoch adopts and drops the old '
      'epoch task cache', () async {
    await putManifest(base);
    final src = (current()['sources'] as Map)[owner] as Map;
    final p = await boundProfile(
      current()['from'] as String,
      src['count'] as int,
      src['head'] as String,
    );
    // The v5 app's task cache for this folder (TaskStore.openUnified key).
    final oldKey = bytesDigest(
      utf8.encode('${folder.location}#app5:${current()['from']}'),
    );
    final otherKey = bytesDigest(utf8.encode('/elsewhere#app5:x'));
    p.transaction(() {
      for (final k in [oldKey, otherKey]) {
        p.database.execute('CREATE TABLE tasks_${k}_events (x)');
        p.database.execute('INSERT INTO profile_metadata VALUES (?,?)', [
          'app5.task.cache.$k',
          '{}',
        ]);
      }
    });
    final h = await open(p);
    expect(h.adoptedConversion, isTrue);
    expect(h.manifest.epoch, base.epoch);
    List<String> names(String k) => [
      for (final r in p.database.select(
        "SELECT name FROM sqlite_schema WHERE name GLOB ?",
        ['tasks_${k}_*'],
      ))
        r['name'] as String,
    ];
    expect(names(oldKey), isEmpty);
    expect(
      p.database.select('SELECT 1 FROM profile_metadata WHERE key=?', [
        'app5.task.cache.$oldKey',
      ]),
      isEmpty,
    );
    // Another folder's cache is not this adoption's to drop.
    expect(names(otherKey), isNotEmpty);
  });

  test('a profile bound to an earlier conversion\'s epoch adopts by that '
      'entry', () async {
    await putManifest(
      withConversions(base, [
        {
          'from': older,
          'sources': {
            owner: {'count': 3, 'head': olderHead},
          },
        },
        current(),
      ]),
    );
    final h = await open(await boundProfile(older, 3, olderHead));
    expect(h.adoptedConversion, isTrue);
  });

  test('a profile whose own head is not in that conversion stops, '
      'unchanged', () async {
    await putManifest(
      withConversions(base, [
        {
          'from': older,
          'sources': {
            owner: {'count': 3, 'head': olderHead},
          },
        },
        current(),
      ]),
    );
    final p = await boundProfile(older, 4, 'cd' * 32);
    await expectLater(
      open(p),
      throwsA(
        isA<FormatFailure>().having(
          (e) => e.message,
          'message',
          contains('did not include'),
        ),
      ),
    );
    expect(
      p.database
          .select('SELECT epoch FROM protected_app_workspaces')
          .single['epoch'],
      older,
    );
  });

  test('a profile bound to an epoch no conversion lists stops', () async {
    await putManifest(base);
    await expectLater(
      open(await boundProfile(unlisted, 1, olderHead)),
      throwsA(isA<FormatFailure>()),
    );
  });
}
