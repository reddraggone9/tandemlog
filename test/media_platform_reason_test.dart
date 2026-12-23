import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_record.dart';
import 'package:tandemlog/media/media_rows.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'media_ui_pages_test.dart' show Library, people, pump;
import 'support/media_platform_pick.dart';
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// The platform a game is meant to be played on, and why (design/media.md §2
// playthrough `platformReason`, §11 Next playthrough): a request after rc.3,
// "it's nice to be able to note that in case it changes". Invented household
// (Kim, Dana) and titles.

Future<void> _entry(WidgetTester tester, Library lib, String id) => pump(
  tester,
  lib,
  (s, w) => MediaEntryPage(
    state: s,
    entryId: id,
    person: kim,
    people: people,
    onApply: w,
    onOpenList: (_, {runId}) {},
  ),
  height: 2400,
);

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

const _why = 'The desktop port is missing the expansion and runs at 30 fps.';

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  test('format: optional in a complete playthrough, bounded, clearable', () {
    final lib = Library();
    final s = lib.state;
    final e = lib.second;
    // A complete playthrough without it (every record before rc.4) is valid.
    final plan = planChange(s, e, person: kim);
    expect(
      (plan.value['playthrough'] as Map).containsKey('platformReason'),
      isFalse,
    );
    // With it, and the plan shows it.
    lib.ops.apply(
      (s) => [
        planChange(
          s,
          e,
          person: kim,
          platform: 'Console',
          platformReason: _why,
        ),
      ],
    );
    var p = lib.state.entries[e]!.plannedOf(kim)!;
    expect((p.platform, p.platformReason), ('Console', _why));
    expect(
      mediaBacklogLine(lib.state.entries[e]!, person: kim),
      contains('on Console'),
    );
    // Planning again without them keeps both; an empty value clears.
    lib.ops.apply((s) => [planChange(s, e, person: kim, goal: '100%')]);
    p = lib.state.entries[e]!.plannedOf(kim)!;
    expect(p.platformReason, _why);
    lib.ops.apply((s) => [planChange(s, e, person: kim, platformReason: ' ')]);
    p = lib.state.entries[e]!.plannedOf(kim)!;
    expect(p.platformReason, isNull);
    expect(p.toJson().containsKey('platformReason'), isFalse);
    // Bounded at 1,000 characters.
    final pt = {
      'id': p.id,
      'platformReason': 'x' * (maximumMediaPlatformReason + 1),
    };
    expect(
      () => validateMediaValue('playthrough.edit', e, mediaSpace, {
        'playthrough': pt,
      }),
      throwsFormatException,
    );
  });

  testWidgets('a game not played yet: Plan, then platform and why', (
    tester,
  ) async {
    final lib = Library();
    // Starfall Saga II: not done, nothing planned, on several platforms (with
    // one there is nothing to choose: media_only_platform_test.dart).
    lib.ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          lib.second,
          source: 'igdb',
          auto: {
            'platforms': ['PlayStation 3', 'Nintendo Switch'],
          },
        ),
      ],
    );
    await _entry(tester, lib, lib.second);
    await _tap(tester, 'media-entry-plan-replay');
    expect(find.text('Plan Starfall Saga II'), findsOneWidget);
    await _tap(tester, 'media-start-solo');
    expect(find.text('Next playthrough'), findsOneWidget);
    final p = lib.state.entries[lib.second]!.plannedOf(kim)!;
    // No platform yet: no line ("lines that don't apply disappear").
    expect(find.text('Platform'), findsNothing);
    await _tap(tester, 'media-entry-edit-${p.id}');
    expect(find.text('The one you mean to use'), findsOneWidget);
    await pickPlatform(tester, 'media-pt-platform', search: 'Console');
    await tester.enterText(
      find.byKey(const ValueKey('media-pt-platform-reason')),
      _why,
    );
    await tester.pumpAndSettle();
    await _tap(tester, 'media-pt-save');
    final saved = lib.state.entries[lib.second]!.plannedOf(kim)!;
    expect((saved.platform, saved.platformReason), ('Console', _why));
    expect(find.text('Platform'), findsOneWidget);
    expect(find.text('Console'), findsOneWidget);
    expect(find.text(_why), findsOneWidget);
    // Tap the line: the editor again, with the reason to revise.
    await _tap(tester, 'media-entry-platform-next');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('media-pt-platform-reason')),
        matching: find.text(_why),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a run keeps it: own Platform line under Since, why below', (
    tester,
  ) async {
    final lib = Library();
    lib.ops.apply(
      (s) => [
        planChange(
          s,
          lib.second,
          person: kim,
          platform: 'Console',
          platformReason: _why,
        ),
      ],
    );
    lib.ops.apply(
      (s) => startChanges(s, lib.second, person: kim, started: '2026-12-01'),
    );
    await _entry(tester, lib, lib.second);
    expect(find.text('Playing now'), findsOneWidget);
    expect(find.text('Platform'), findsOneWidget);
    expect(find.text(_why), findsOneWidget);
    // An earlier playthrough's row names its platform.
    lib.ops.apply(
      (s) => finishChanges(s, lib.second, person: kim, date: '2026-12-09'),
    );
    await _entry(tester, lib, lib.second);
    expect(find.textContaining('Console'), findsOneWidget);
  });
}
