import 'profile_fixture.dart';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tandemlog/main.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/member_titles.dart';

// Review captures of the 2026-12-19 batch on a copy of real data (native
// Linux build): the Tasks, Food and Media toolbars at phone, laptop and
// desktop widths ("The Tasks, Food, and Media toolbar should all behave the
// same at the same widths"), an entry's multi-value fields joined with " · "
// and a list whose rows all start with its name.
//
// Runs only when TANDEMLOG_UI_CAPTURE_DATA names a workspace folder (it is
// copied to a temp folder first; the named folder is never opened) and
// TANDEMLOG_UI_CAPTURE_PERSON the person to open it as. PNGs go to
// TANDEMLOG_NATIVE_QA_SCREENSHOTS. Real data never goes into the repo.

final _data = Platform.environment['TANDEMLOG_UI_CAPTURE_DATA'];
final _person = Platform.environment['TANDEMLOG_UI_CAPTURE_PERSON'];

/// File name prefix (one per data copy).
final _tag = Platform.environment['TANDEMLOG_UI_CAPTURE_TAG'] ?? 'ui1219';

/// Start of the name of the list to capture first (lower case), if any.
final _listPick = (Platform.environment['TANDEMLOG_UI_CAPTURE_LIST'] ?? '')
    .toLowerCase();

const _sizes = {
  'phone': Size(412, 892),
  'leela': Size(708, 559),
  'desktop': Size(1280, 800),
};

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'real data: one toolbar in all sections; " · " values; short list rows',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('ui-batch-capture-');
      final folder = await Directory('${root.path}/shared').create();
      for (final f in Directory(_data!).listSync().whereType<File>()) {
        await f.copy('${folder.path}/${f.uri.pathSegments.last}');
      }
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final report = <String>[];
      try {
        for (final MapEntry(key: size, value: logical) in _sizes.entries) {
          final profile = await Directory(
            '${root.path}/profile-$size',
          ).create();
          await seedNativeProfile(profile.path, {
            'folder': folder.path,
            'user': _person,
            'appearance': 'dark',
            'lastSection': 'tasks',
          });
          tester.view.physicalSize = logical;
          await tester.pumpWidget(
            RepaintBoundary(
              key: const ValueKey('capture-scene'),
              child: TandemlogApp(profilePath: profile.path),
            ),
          );
          await _waitFor(
            tester,
            find.byKey(const ValueKey('section-menu')),
            seconds: 120,
          );
          final bars = <String, Map<String, Rect?>>{};
          for (final section in ['tasks', 'food', 'media']) {
            if (section != 'tasks') await _section(tester, section);
            bars[section] = _toolbar(tester);
            await _capture(tester, '$_tag-$size-$section', size);
          }
          report.add('$size toolbar: $bars');
          for (final other in ['food', 'media']) {
            for (final k in bars['tasks']!.keys) {
              final a = bars['tasks']![k], b = bars[other]![k];
              expect(a, isNotNull, reason: '$size tasks $k');
              expect(b, isNotNull, reason: '$size $other $k');
              expect(
                (a!.left - b!.left).abs() < 0.5 &&
                    (a.width - b.width).abs() < 0.5,
                isTrue,
                reason: '$size $k: tasks $a, $other $b',
              );
            }
          }
          if (size != 'desktop') {
            report.add(await _multiValueEntry(tester, size));
            report.add(await _prefixList(tester, size));
          }
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 1));
        }
      } finally {
        debugPrint('UI1219_REPORT\n${report.join('\n')}');
        await tester.pumpWidget(const SizedBox());
        await root.delete(recursive: true);
      }
    },
    skip: _data == null || _person == null,
    timeout: const Timeout(Duration(minutes: 20)),
  );
}

Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  int seconds = 20,
}) async {
  for (var i = 0; i < seconds * 10 && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsWidgets);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

Future<void> _section(WidgetTester tester, String section) async {
  await _tap(tester, find.byKey(const ValueKey('section-menu')));
  await _tap(tester, find.byKey(ValueKey('module-$section')));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pumpAndSettle();
}

/// Add, Undo, Filter and the person control in the shown toolbar.
Map<String, Rect?> _toolbar(WidgetTester tester) {
  final header = find.byKey(const ValueKey('task-header'));
  Rect? button(IconData icon) {
    final f = find.ancestor(
      of: find.descendant(of: header, matching: find.byIcon(icon)),
      matching: find.byWidgetPredicate(
        (w) => w is IconButton || w is ButtonStyleButton,
      ),
    );
    return f.evaluate().isEmpty ? null : tester.getRect(f.first);
  }

  final identity = find.byKey(const ValueKey('identity-menu'));
  return {
    'add': button(Icons.add),
    'undo': button(Icons.undo),
    'filter': button(Icons.filter_list),
    'person': identity.evaluate().isEmpty ? null : tester.getRect(identity),
  };
}

MediaState _state(WidgetTester tester) =>
    tester.widget<MediaPage>(find.byType(MediaPage)).state;

/// Opens [e] from Media's Add search ("In your media").
Future<void> _openEntry(WidgetTester tester, MediaEntry e) async {
  final shows = e.type != 'Game';
  if (shows) {
    await _tap(tester, find.byKey(const ValueKey('media-filter')));
    await _tap(tester, find.byKey(const ValueKey('media-kind-shows')));
  }
  await _tap(tester, find.byKey(const ValueKey('media-add')));
  await tester.enterText(find.byKey(const ValueKey('media-search')), e.title);
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
  await _tap(tester, find.byKey(ValueKey('media-own-${e.id}')));
}

Future<void> _back(WidgetTester tester) async {
  await tester.pageBack();
  await tester.pumpAndSettle();
}

/// (a) The real entry with the most multi-value fields, one with a comma
/// inside a value first.
Future<String> _multiValueEntry(WidgetTester tester, String size) async {
  final state = _state(tester);
  int score(MediaEntry e) {
    final dev = e.list('developers');
    return (dev.any((d) => d.contains(',')) ? 100 : 0) +
        (dev.length > 1 ? 20 : 0) +
        (e.list('genres').length > 1 ? 10 : 0) +
        (e.list('publishers').length > 1 ? 5 : 0) +
        (e.list('platforms').length > 1 ? 5 : 0);
  }

  final games =
      state.entries.values.where((e) => !e.deleted && e.type == 'Game').toList()
        ..sort((a, b) => score(b).compareTo(score(a)));
  if (games.isEmpty) return '$size values: no games in this data';
  final e = games.first;
  await _openEntry(tester, e);
  await _capture(tester, '$_tag-$size-values-header', size);
  final details = find.byKey(const ValueKey('media-entry-field-developers'));
  await tester.scrollUntilVisible(
    details,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await _capture(tester, '$_tag-$size-values-details', size);
  final shown = tester
      .widgetList<Text>(
        find.descendant(of: details, matching: find.byType(Text)),
      )
      .map((t) => t.data)
      .join(' | ');
  await _back(tester);
  await _escapeAdd(tester);
  return '$size values: ${e.title} developers=${e.list('developers')} '
      'genres=${e.list('genres')} -> "$shown"';
}

Future<void> _escapeAdd(WidgetTester tester) async {
  final close = find.byKey(const ValueKey('media-search-close'));
  if (close.evaluate().isNotEmpty) await _tap(tester, close);
}

/// (b) A list whose rows all start with its name; the one whose name
/// starts with TANDEMLOG_UI_CAPTURE_LIST first, when set.
Future<String> _prefixList(WidgetTester tester, String size) async {
  final state = _state(tester);
  bool shortened(MediaList l) {
    final titles = [for (final m in l.members) m.entry.title];
    final short = memberRowTitles(l.name, titles);
    return titles.length > 1 &&
        [
          for (var i = 0; i < titles.length; i++) short[i] != titles[i],
        ].any((x) => x);
  }

  final lists = state.lists.where(shortened).toList()
    ..sort(
      (a, b) => (b.name.toLowerCase().startsWith(_listPick) ? 1 : 0).compareTo(
        a.name.toLowerCase().startsWith(_listPick) ? 1 : 0,
      ),
    );
  if (lists.isEmpty) return '$size list: none in this data';
  if (size == 'phone') {
    // Every list the rule shortens, for review (private run log only).
    for (final l in lists) {
      final short = memberRowTitles(l.name, [
        for (final m in l.members) m.entry.title,
      ]);
      debugPrint('SHORTENED "${l.name}": ${short.join(' | ')}');
    }
  }
  final list = lists.first;
  final member = list.members.first.entry;
  await _openEntry(tester, member);
  final row = find.byKey(ValueKey('media-entry-list-${list.id}'));
  await tester.scrollUntilVisible(
    row,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await _tap(tester, row);
  await _capture(tester, '$_tag-$size-list-rows', size);
  final titles = memberRowTitles(list.name, [
    for (final m in list.members) m.entry.title,
  ]);
  await _back(tester);
  await _back(tester);
  await _escapeAdd(tester);
  return '$size list "${list.name}" (${lists.length} lists shortened): '
      '${titles.join(' | ')}';
}

Future<void> _capture(WidgetTester tester, String name, String size) async {
  final directory = Platform.environment['TANDEMLOG_NATIVE_QA_SCREENSHOTS'];
  if (directory == null) return;
  final scene = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('capture-scene')),
  );
  await tester.runAsync(() async {
    final image = await scene.toImage(pixelRatio: size == 'phone' ? 2 : 1);
    try {
      await Directory(directory).create(recursive: true);
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await File(
        '$directory/$name.png',
      ).writeAsBytes(bytes.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}
