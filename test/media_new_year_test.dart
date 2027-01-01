import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// In progress on New Year's Day and in February: which games were played
// yesterday, which weeks ago. Invented household and titles.

/// Title, hours, scores, last played.
const _games = [
  ('Lantern Road', 570, 930, 89, '2026-12-31'),
  ('Harbor of Glass', 2520, 1680, 84, '2026-12-28'),
  ('Salt and Starlight', 1290, 2400, 91, '2026-12-11'),
  ('Old Lighthouse', 180, 720, 78, '2026-03-05'),
  ('Tin Orchard', 90, 600, 80, '2026-01-20'),
  ('Paper Comet', 45, 480, 75, '2025-11-08'),
];

Future<void> _pump(WidgetTester tester, String today) async {
  final ops = MediaOps(today: today);
  for (final (title, minutes, hltb, metacritic, day) in _games) {
    final id = ops.add(
      title,
      auto: {
        'playMinutes': minutes,
        'hltbMainMinutes': hltb,
        'metacritic': metacritic,
        'lastPlayed': day,
      },
    );
    ops.apply(
      (s) => [
        playthroughChange(s, id, {
          'id': newMediaId(),
          'state': 'inProgress',
          'who': [kim],
          'started': '2025-10-01',
        }),
      ],
    );
  }
  tester.view.physicalSize = const Size(390, 560);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        key: UniqueKey(),
        theme: tandemlogTheme(uxBrightness),
        debugShowCheckedModeBanner: false,
        builder: uxBuilder,
        home: Scaffold(
          body: MediaPage(
            state: ops.state,
            today: () => today,
            person: kim,
            people: const {kim: 'Kim', dana: 'Dana'},
            userName: 'Kim',
            onApply: (_, _) async {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The played dates of the rows, top to bottom.
List<String> _played(WidgetTester tester) => [
  for (final t in tester.widgetList<Text>(find.byType(Text)))
    if ((t.data ?? t.textSpan?.toPlainText() ?? '') case final text
        when text.startsWith('played '))
      text.split(' · ').first,
];

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  for (final (today, name, dates) in [
    (
      '2026-12-31',
      'eve',
      ['Dec 31', 'Dec 28', 'Dec 11', 'Mar 5', 'Jan 20', 'Nov 2025'],
    ),
    (
      '2027-01-01',
      'new-year',
      ['Dec 31', 'Dec 28', 'Dec 11', 'Mar 5', 'Jan 2026', 'Nov 2025'],
    ),
    (
      '2027-02-10',
      'february',
      ['Dec 31', 'Dec 28', 'Dec 11', 'Mar 5', 'Jan 2026', 'Nov 2025'],
    ),
  ]) {
    testWidgets('In progress says the day of recent play ($name)', (
      tester,
    ) async {
      await _pump(tester, today);
      await captureUx(tester, 'played-$name');
      expect(_played(tester), [for (final d in dates) 'played $d']);
    });
  }
}
