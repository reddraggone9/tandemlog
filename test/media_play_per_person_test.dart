import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_rows.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// Whose play it is (design/media.md §3 "Whose play"): each person sees their
// own hours and Last played of a game. Invented household and titles.

const _today = '2026-12-10';

/// What the source [name] says of play on [entry]; [people]: whose it is.
void _play(
  MediaOps ops,
  String entry,
  String name, {
  int? minutes,
  String? day,
  List<String> people = const [],
}) => ops.apply(
  (s) => [
    autoEntryChange(
      s,
      entry,
      source: name,
      auto: {
        'playMinutes': ?minutes,
        'lastPlayed': ?day,
        if (people.isNotEmpty)
          'watches': {for (final p in people) mediaWatchKey(p, day): true},
      },
    )!,
  ],
);

MediaOps _ops() {
  final ops = MediaOps(today: _today);
  ops.apply(
    (s) => [
      ?sourceChange(s, 'desk', {'name': 'Kim’s launcher'}),
      ?sourceChange(s, 'deck', {'name': 'Dana’s launcher'}),
    ],
  );
  return ops;
}

String? _hours(MediaEntry e, String person) =>
    switch (e.playMinutesOf(person)) {
      null => null,
      final m => mediaHours(m),
    };

void main() {
  group('Whose play', () {
    test('both play: each sees their own hours and date', () {
      final ops = _ops();
      final id = ops.add('Marsh Lantern');
      _play(ops, id, 'desk', minutes: 1290, day: '2026-03-14', people: [kim]);
      _play(ops, id, 'deck', minutes: 1314, day: '2026-09-08', people: [dana]);
      final e = ops.state.entries[id]!;
      expect(_hours(e, kim), '21½ h');
      expect(e.playMinutesOf(dana), 1314);
      expect(e.playMinutesSources(kim), ['desk']);
      expect(e.playMinutesSources(dana), ['deck']);
      expect(e.lastPlayedOf(kim)?.date, '2026-03-14');
      expect(e.lastPlayedOf(dana)?.date, '2026-09-08');
      expect(e.playMinutes, 2604, reason: 'the field: every source');
    });

    test('a source that names nobody counts for everyone, as before', () {
      final ops = _ops();
      final id = ops.add('Marsh Lantern');
      _play(ops, id, 'desk', minutes: 600, day: '2026-03-14');
      _play(ops, id, 'arcade', minutes: 60, day: '2026-06-01');
      var e = ops.state.entries[id]!;
      for (final p in [kim, dana, null]) {
        expect(e.playMinutesOf(p), 660);
        expect(e.lastPlayedOf(p)?.date, '2026-06-01');
      }
      // Dana's account reports too: nothing of Kim's changes or doubles.
      _play(ops, id, 'deck', minutes: 90, day: '2026-09-08', people: [dana]);
      e = ops.state.entries[id]!;
      expect(e.playMinutesOf(kim), 660);
      expect(e.lastPlayedOf(kim)?.date, '2026-06-01');
      expect(e.playMinutesOf(dana), 750);
      expect(e.lastPlayedOf(dana)?.date, '2026-09-08');
    });

    test('only one played: the other sees nothing', () {
      final ops = _ops();
      final id = ops.add('Marsh Lantern', auto: {'released': '2025-04-08'});
      _play(ops, id, 'deck', minutes: 90, day: '2026-09-08', people: [dana]);
      final e = ops.state.entries[id]!;
      expect(e.playMinutesOf(kim), isNull);
      expect(e.playMinutesSources(kim), isEmpty);
      expect(e.lastPlayedOf(kim), isNull);
      expect(mediaOwnedLine(e, person: kim, today: _today), '2025');
      expect(
        mediaOwnedLine(e, person: dana, today: _today),
        '2025 · played Sep 8 · 1½ h',
      );
    });

    test('hours without a date: an undated name says whose', () {
      final ops = _ops();
      final id = ops.add('Marsh Lantern');
      _play(ops, id, 'desk', minutes: 300, people: [kim]);
      var e = ops.state.entries[id]!;
      expect(e.playMinutesOf(kim), 300);
      expect(e.playMinutesOf(dana), isNull);
      expect(e.lastPlayedOf(kim), isNull);
      // A date beside only an undated name is that person's too.
      ops.apply(
        (s) => [
          autoEntryChange(
            s,
            id,
            source: 'desk',
            auto: {'lastPlayed': '2026-05-01'},
          )!,
        ],
      );
      e = ops.state.entries[id]!;
      expect(e.lastPlayedOf(kim)?.date, '2026-05-01');
      expect(e.lastPlayedOf(dana), isNull);
    });

    test('a film keeps its rules: an undated watch hides no date', () {
      final ops = _ops();
      final id = ops.add('Paper Harbour', type: 'Movie');
      _play(ops, id, 'desk', people: [kim]);
      _play(ops, id, 'desk', day: '2026-05-01');
      final e = ops.state.entries[id]!;
      expect(e.lastPlayedOf(dana)?.date, '2026-05-01');
    });

    test('played only together on one account: both see it', () {
      final ops = _ops();
      final id = ops.add('Marsh Lantern');
      _play(ops, id, 'desk', minutes: 600, day: '2026-06-01', people: [kim]);
      void run(String state, List<String> who, List<String> watchers) =>
          ops.apply(
            (s) => [
              playthroughChange(s, id, {
                'id': newMediaId(),
                'state': state,
                'who': who,
                'watchers': watchers,
                'started': state == 'planned' ? null : '2026-04-01',
              }),
            ],
          );
      (int?, String?) of(String p) {
        final e = ops.state.entries[id]!;
        return (e.playMinutesOf(p), e.lastPlayedOf(p)?.date);
      }

      run('planned', [kim, dana], const []);
      expect(of(dana), (null, null), reason: 'a plan is no play');
      run('inProgress', [kim], [dana]);
      expect(of(dana), (600, '2026-06-01'));
      expect(of(kim), (600, '2026-06-01'));
      expect(ops.state.entries[id]!.playMinutesSources(dana), ['desk']);
      // Her own account reports it too: hers only, never both.
      _play(ops, id, 'deck', minutes: 90, day: '2026-05-01', people: [dana]);
      expect(of(dana), (90, '2026-05-01'));
      expect(of(kim), (600, '2026-06-01'));
      ops.apply(
        (s) => [
          autoEntryChange(
            s,
            id,
            source: 'deck',
            auto: const {},
            replace: true,
          )!,
        ],
      );
      expect(of(dana), (600, '2026-06-01'));
      // A run of Kim's alone: the sum can't be split, so it is Kim's.
      run('finished', [kim], const []);
      expect(of(dana), (null, '2026-04-01'));
      expect(of(kim), (600, '2026-06-01'));
    });

    test('In progress is ordered by the person\'s own play', () {
      final ops = _ops();
      final a = ops.add('Marsh Lantern'), b = ops.add('Copper Isles');
      for (final id in [a, b]) {
        ops.apply(
          (s) => startChanges(s, id, person: kim, started: '2026-01-05'),
        );
      }
      _play(ops, a, 'desk', day: '2026-05-01', people: [kim]);
      _play(ops, b, 'desk', day: '2026-06-01', people: [kim]);
      _play(ops, a, 'deck', day: '2026-12-01', people: [dana]);
      expect(
        [
          for (final r in ops.state.view(kim).inProgress.single.rows)
            '${r.entry.title} ${r.activity}',
        ],
        ['Copper Isles 2026-06-01', 'Marsh Lantern 2026-05-01'],
      );
    });
  });

  group('By hand', () {
    test('Played today moves only the person\'s own date', () {
      final ops = _ops();
      final id = ops.add('Marsh Lantern');
      _play(ops, id, 'desk', day: '2026-03-14', people: [kim]);
      ops.apply((s) => [playedTodayChange(s, id, '2026-12-08', person: dana)!]);
      ops.apply((s) => [playedTodayChange(s, id, _today, person: dana)!]);
      var e = ops.state.entries[id]!;
      expect(e.ownPlayedKeys(dana), [mediaWatchKey(dana, _today)]);
      expect(e.lastPlayedOf(dana)?.date, _today);
      expect(e.lastPlayedOf(dana)?.from, MediaPlayedFrom.person);
      expect(e.lastPlayedFloor(dana), isNull);
      expect(e.lastPlayedOf(kim)?.date, '2026-03-14');
      expect(e.watched, isEmpty, reason: 'a game is played, not watched');
      expect(playedTodayChange(ops.state, id, _today, person: dana), isNull);
      ops.apply((s) => [ownPlayedChange(s, id, dana, null)!]);
      e = ops.state.entries[id]!;
      expect(e.lastPlayedOf(dana), isNull);
    });

    test('hours of one person; Use automatic goes back', () {
      final ops = _ops();
      final id = ops.add('Marsh Lantern');
      _play(ops, id, 'desk', minutes: 600, day: '2026-03-14', people: [kim]);
      ops.apply((s) => [ownMinutesChange(s, id, dana, 120)!]);
      var e = ops.state.entries[id]!;
      expect(e.playMinutesOf(dana), 120);
      expect(e.playMinutesOf(kim), 600);
      expect(e.playMinutes, 600);
      ops.apply((s) => [ownMinutesChange(s, id, kim, 0)!]);
      e = ops.state.entries[id]!;
      expect(e.playMinutesOf(kim), 0);
      expect(e.playMinutesSources(kim), isEmpty);
      ops.apply((s) => [ownMinutesChange(s, id, kim, null)!]);
      ops.apply((s) => [ownMinutesChange(s, id, dana, null)!]);
      e = ops.state.entries[id]!;
      expect(e.playMinutesOf(kim), 600);
      expect(e.playMinutesOf(dana), isNull);
      expect(e.manual, isEmpty);
    });

    test('older values set by hand still count for everyone', () {
      final ops = _ops();
      final id = ops.add('Marsh Lantern');
      _play(ops, id, 'desk', minutes: 600, day: '2026-03-14', people: [kim]);
      ops.apply(
        (s) => [
          editEntryChange(
            s,
            id,
            manual: {'playMinutes': 900, 'lastPlayed': '2026-06-02'},
          )!,
        ],
      );
      var e = ops.state.entries[id]!;
      for (final p in [kim, dana]) {
        expect(e.playMinutesOf(p), 900);
        expect(e.lastPlayedOf(p)?.date, '2026-06-02');
      }
      // One's own beats them for that person.
      ops.apply((s) => [ownMinutesChange(s, id, dana, 60)!]);
      e = ops.state.entries[id]!;
      expect((e.playMinutesOf(kim), e.playMinutesOf(dana)), (900, 60));
      // A later date of one's own leaves the one for everyone; an earlier
      // one takes it away, and the other keeps it.
      const both = [kim, dana];
      ops.apply(
        (s) => [ownPlayedChange(s, id, dana, '2026-07-01', household: both)!],
      );
      e = ops.state.entries[id]!;
      expect(e.manual['lastPlayed'], '2026-06-02');
      expect(e.lastPlayedOf(dana)?.date, '2026-07-01');
      ops.apply(
        (s) => [ownPlayedChange(s, id, dana, '2026-06-01', household: both)!],
      );
      e = ops.state.entries[id]!;
      expect(e.isManual('lastPlayed'), isFalse);
      expect(e.lastPlayedOf(dana)?.date, '2026-06-01');
      expect(e.lastPlayedOf(kim)?.date, '2026-06-02');
      // Use automatic: one's own and the hours for everyone, in one step.
      ops.apply((s) => [ownMinutesChange(s, id, dana, null, household: both)!]);
      expect(ops.state.entries[id]!.playMinutesOf(dana), isNull);
      expect(ops.state.entries[id]!.playMinutesOf(kim), 900);
    });

    test('Played on an earlier day takes nothing from anyone', () {
      final ops = _ops();
      final id = ops.add('Marsh Lantern');
      ops.apply(
        (s) => [
          editEntryChange(s, id, manual: {'lastPlayed': '2026-06-02'})!,
        ],
      );
      for (final day in ['2026-05-01', '2026-06-02']) {
        expect(playedTodayChange(ops.state, id, day, person: dana), isNull);
      }
      ops.apply((s) => [playedTodayChange(s, id, '2026-06-03', person: dana)!]);
      final e = ops.state.entries[id]!;
      expect(e.lastPlayedOf(dana)?.date, '2026-06-03');
      expect(e.lastPlayedOf(kim)?.date, '2026-06-02');
    });

    test('taking back hours nobody typed writes nothing', () {
      final ops = _ops();
      final id = ops.add('Marsh Lantern');
      expect(ownMinutesChange(ops.state, id, dana, null), isNull);
      expect(
        editEntryChange(
          ops.state,
          id,
          manual: {
            'personMinutes': {dana: null},
          },
        ),
        isNull,
      );
    });

    test('Undo takes back one person\'s hours', () {
      final ops = _ops();
      final id = ops.add('Marsh Lantern');
      ops.apply((s) => [ownMinutesChange(s, id, kim, 60)!]);
      final set = ops.apply((s) => [ownMinutesChange(s, id, kim, 120)!]);
      ops.apply((s) => undoChanges(mediaSpace, set));
      expect(ops.state.entries[id]!.playMinutesOf(kim), 60);
    });

    test('the record refuses what is no person or no number', () {
      void check(Object? v) => validateMediaLayerField('personMinutes', v);
      check({kim: 60, dana: null});
      expect(() => check(<String, Object?>{}), throwsFormatException);
      expect(() => check({'Kim': 60}), throwsFormatException);
      expect(() => check({kim: -1}), throwsFormatException);
      expect(() => check({kim: 'x'}), throwsFormatException);
      expect(
        () =>
            validateMediaLayerField('personMinutes', {kim: 60}, manual: false),
        throwsFormatException,
      );
    });
  });

  registerMediaPlayPerPersonUiTests();
}

/// Also run natively (integration_test/media_play_per_person_workflow_test).
void registerMediaPlayPerPersonUiTests() {
  group('Screens', () {
    setUpAll(() async {
      await loadSdkRoboto();
      await loadUxIcons();
    });

    late MediaOps ops;
    late String both, kims, danas;
    setUp(() {
      ops = _ops();
      String game(String title, String released) => ops.add(
        title,
        auto: {
          'released': released,
          'hltbMainMinutes': 720,
          'metacritic': 79,
          'developers': ['Brightmoth Works'],
          'owned': [
            {'platform': 'PC', 'format': 'digital'},
          ],
        },
        source: 'igdb',
      );
      both = game('Marsh Lantern', '2025-04-08');
      kims = game('Copper Isles', '2023-02-14');
      danas = game('Quiet Orchard', '2024-09-03');
      _play(ops, both, 'desk', minutes: 1290, day: '2026-03-14', people: [kim]);
      _play(
        ops,
        both,
        'deck',
        minutes: 1314,
        day: '2026-09-08',
        people: [dana],
      );
      _play(ops, kims, 'desk', minutes: 600, day: '2026-07-01', people: [kim]);
      _play(ops, danas, 'deck', minutes: 90, day: '2026-08-20', people: [dana]);
    });

    Future<void> show(
      WidgetTester tester,
      Widget Function(
        void Function(List<MediaChange> Function(MediaState)) apply,
      )
      page, {
      required Size size,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('ux-root'),
          child: MaterialApp(
            key: UniqueKey(),
            debugShowCheckedModeBanner: false,
            theme: tandemlogTheme(uxBrightness),
            builder: uxBuilder,
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: page((plan) {
                  ops.apply(plan);
                  setState(() {});
                }),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    const names = {kim: 'Kim', dana: 'Dana'};
    const phone = Size(390, 800), desktop = Size(1280, 800);
    Future<void> entry(
      WidgetTester tester,
      String id,
      String me, {
      Size size = phone,
    }) => show(
      tester,
      (apply) => MediaEntryPage(
        state: ops.state,
        entryId: id,
        person: me,
        people: names,
        onApply: (label, plan) async => apply(plan),
        onOpenList: (_, {runId}) {},
      ),
      size: size,
    );
    Finder row(String field, String text) => find.descendant(
      of: find.byKey(ValueKey('media-entry-field-$field')),
      matching: find.textContaining(text),
    );

    for (final (where, size) in [('phone', phone), ('desktop', desktop)]) {
      testWidgets('the game page is each person\'s own ($where)', (
        tester,
      ) async {
        await entry(tester, both, dana, size: size);
        expect(row('playMinutes', '22 h'), findsOneWidget);
        expect(row('playMinutes', 'Dana’s launcher'), findsOneWidget);
        expect(row('lastPlayed', 'Sep 8'), findsOneWidget);
        await captureUx(tester, 'play-$where-both-dana');
        await entry(tester, both, kim, size: size);
        expect(
          row('playMinutes', 'Kim’s launcher · automatic'),
          findsOneWidget,
        );
        expect(row('playMinutes', 'Dana'), findsNothing);
        expect(row('lastPlayed', 'Mar 14'), findsOneWidget);
        await captureUx(tester, 'play-$where-both-kim');
        await entry(tester, kims, dana, size: size);
        expect(find.text('10 h'), findsNothing);
        expect(find.textContaining('Jul 1'), findsNothing);
        expect(find.textContaining('Kim’s launcher · automatic'), findsNothing);
        expect(find.text('Kim’s launcher'), findsNothing);
        await captureUx(tester, 'play-$where-kims-dana');
      });

      testWidgets('the list rows too ($where)', (tester) async {
        for (final (me, name) in [(kim, 'kim'), (dana, 'dana')]) {
          await show(
            tester,
            (apply) => MediaPage(
              state: ops.state,
              today: () => _today,
              person: me,
              people: names,
              userName: names[me],
              onApply: (label, plan) async => apply(plan),
            ),
            size: size,
          );
          final all = find.byKey(const ValueKey('media-filter'));
          if (all.evaluate().isNotEmpty) {
            await tester.tap(all);
            await tester.pumpAndSettle();
          }
          final view = find.byKey(const ValueKey('media-view-ownedNotPlanned'));
          await tester.ensureVisible(view);
          await tester.pumpAndSettle();
          await tester.tap(view);
          await tester.pumpAndSettle();
          final mine = name == 'kim' ? 'Mar 14' : 'Sep 8';
          expect(find.textContaining('played $mine · 2'), findsOneWidget);
          expect(
            find.textContaining('played Jul 1'),
            name == 'kim' ? findsOneWidget : findsNothing,
          );
          expect(
            find.textContaining('played Aug 20'),
            name == 'kim' ? findsNothing : findsOneWidget,
          );
          await captureUx(tester, 'play-$where-owned-$name');
        }
      });
    }

    testWidgets('hours and date typed on one side stay there', (tester) async {
      await entry(tester, kims, dana, size: const Size(390, 1600));
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.byKey(const ValueKey('media-entry-field-playMinutes')));
      await tester.enterText(
        find.byKey(const ValueKey('media-field-value')),
        '3',
      );
      await captureUx(tester, 'play-hand-hours');
      await tap(find.byKey(const ValueKey('media-field-save')));
      expect(row('playMinutes', '3 h'), findsOneWidget);
      var e = ops.state.entries[kims]!;
      expect((e.playMinutesOf(dana), e.playMinutesOf(kim)), (180, 600));
      await captureUx(tester, 'play-hand-dana');
      // Taken back: emptied, as there is nothing automatic of hers.
      await tap(find.byKey(const ValueKey('media-entry-field-playMinutes')));
      expect(find.byKey(const ValueKey('media-field-use-auto')), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('media-field-value')),
        '',
      );
      await tap(find.byKey(const ValueKey('media-field-save')));
      e = ops.state.entries[kims]!;
      expect(e.playMinutesOf(dana), isNull);
      expect(e.manual, isEmpty);
    });
  });
}
