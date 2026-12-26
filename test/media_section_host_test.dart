import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/application/activity_log.dart';
import 'package:tandemlog/main.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/media/ui/media_list_group_rows.dart';
import 'package:tandemlog/media/media_store.dart';
import 'package:tandemlog/platform/android_section_navigation.dart';
import 'package:tandemlog/presentation/section_menu.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'section_navigation_host_test.dart' as host;
import 'support/ux_capture.dart';

/// The Media section inside the real app shell: remembered section, launcher
/// shortcut, Add → Start, session Undo and the Activity labels of
/// those actions, against a real workspace folder and the native text engine.
void main() {
  final configured = Platform.environment['TANDEMLOG_TEXT_LIBRARY'];
  if (configured == null ||
      configured.isEmpty ||
      !File(configured).existsSync()) {
    throw StateError(
      'media_section_host_test requires TANDEMLOG_TEXT_LIBRARY to name the '
      'real native test library built by CI.',
    );
  }
  host.nativeHostLibraryPath = File(configured).absolute.path;
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });
  const channel = MethodChannel('tandemlog/media-sections-host-test');
  setUp(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => null),
  );
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );
  Future<void> native(WidgetTester tester, int id, String section) async {
    final done = Completer<void>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall('openSection', {'id': id, 'section': section}),
          ),
          (_) => done.complete(),
        );
    await done.future;
    await tester.pump();
  }

  testWidgets('Media opens where it was left, adds, starts and undoes, and '
      'follows the launcher shortcut', (tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final data = (await tester.runAsync(
      () => host.fixture(section: AppSection.media),
    ))!;
    try {
      await tester.pumpWidget(
        TandemlogApp(
          textEngineFactory: host.createHostTextEngine,
          timeSourceFactory: host.createHostTimeSource,
          profilePath: data.profile,
          sectionNavigation: AndroidSectionNavigation(channel: channel),
        ),
      );
      await host.ready(
        tester,
        () => find.byType(MediaPage).evaluate().isNotEmpty,
      );
      final app = tester.state(find.byType(TasksPage)) as dynamic;
      expect(app.mediaVisible, isTrue);
      expect(find.byTooltip('Switch section (current: Media)'), findsOneWidget);
      // In progress is the default view.
      expect(find.text('Nothing in progress'), findsOneWidget);

      // Add turns Search into the Add field; no key → own matches and
      // "as typed" only.
      await tester.tap(find.byKey(const ValueKey('media-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('media-search')),
        'Synthetic quest',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('media-add-typed')));
      final media = app.mediaStore as MediaStore;
      await host.ready(tester, () => media.state.visible.isNotEmpty);
      final entry = media.state.visible.single;
      final person = app.user as String;
      expect(entry.title, 'Synthetic quest');
      expect(entry.added, media.today());
      expect(
        media.state.view(person).backlog('Solo').single.entry!.id,
        entry.id,
        reason: 'Add lands at the top of the Solo queue',
      );

      final page = tester.state<MediaPageState>(find.byType(MediaPage));
      expect(page.view, MediaView.backlog, reason: 'Add shows its queue');
      // A tap opens the entry page (a route over the section).
      expect(page.openEntry(entry.id), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(MediaEntryPage), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('media-entry-start')));
      await host.ready(
        tester,
        () => media.state.entries[entry.id]!.activeOf(person) != null,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(MediaEntryPage), findsNothing);
      expect(find.byTooltip('Undo Start Synthetic quest'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('undo-media-action')));
      await host.ready(
        tester,
        () => media.state.entries[entry.id]!.activeOf(person) == null,
      );
      expect(find.byTooltip('Undo Add Synthetic quest'), findsOneWidget);

      // Activity names the actions and the entry.
      final activity = activityEntries(media.unified.snapshot);
      final labels = [
        for (final a in activity)
          if (a.targets.contains(entry.id) ||
              a.types.contains('media.media.undo'))
            a.summary,
      ];
      expect(labels, ['Media change undone', 'Media started', 'Media added']);

      // Leaving Media closes an open entry page.
      expect(page.openEntry(entry.id), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(MediaEntryPage), findsOneWidget);
      tester
          .widget<SectionMenu>(find.byType(SectionMenu, skipOffstage: false))
          .onSelected!(AppSection.tasks);
      await host.ready(tester, () => app.tasksVisible == true);
      await tester.pumpAndSettle();
      expect(find.byType(MediaEntryPage), findsNothing);
      expect(app.settings.lastSection, AppSection.tasks);
      await native(tester, 1, 'media');
      await host.ready(tester, () => app.mediaVisible == true);
      expect(app.settings.lastSection, AppSection.media);
      expect(find.text('Nothing in progress'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      final resources = host.hostResources(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await host.waitForHostShutdown(tester, resources);
      await tester.runAsync(() => data.root.delete(recursive: true));
    }
  });

  // A start shows its tasks without reading Media (design/media.md §4
  // "Loading"); Media then loads by itself, in another folder too.
  testWidgets('Media loads after the task list, also in another folder', (
    tester,
  ) async {
    final data = (await tester.runAsync(host.fixture))!;
    final other = (await tester.runAsync(host.fixture))!;
    final picker = host.HeldPicker();
    try {
      await tester.pumpWidget(
        TandemlogApp(
          textEngineFactory: host.createHostTextEngine,
          timeSourceFactory: host.createHostTimeSource,
          profilePath: data.profile,
          folderActions: picker,
          sectionNavigation: AndroidSectionNavigation(channel: channel),
        ),
      );
      await host.ready(
        tester,
        () => find.text('Synthetic section task').evaluate().isNotEmpty,
      );
      final app = tester.state(find.byType(TasksPage)) as dynamic;
      final first = app.mediaStore as MediaStore;
      await host.ready(tester, () => first.loaded);
      expect(app.tasksVisible, isTrue);
      await tester.tap(find.byKey(const ValueKey('identity-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await host.ready(
        tester,
        () => find.text('Use a different folder').evaluate().isNotEmpty,
      );
      await tester.ensureVisible(find.text('Use a different folder'));
      await tester.tap(find.text('Use a different folder'));
      await host.ready(tester, () => picker.started);
      picker.picked.complete(other.folder.location);
      await host.ready(tester, () => !identical(app.mediaStore, first));
      final second = app.mediaStore as MediaStore;
      await host.ready(tester, () => second.loaded);
      expect(app.mediaVisible, isFalse);
      expect(find.byType(MediaStoreBuilder), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      final resources = host.hostResources(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await host.waitForHostShutdown(tester, resources);
      await tester.runAsync(() => data.root.delete(recursive: true));
      await tester.runAsync(() => other.root.delete(recursive: true));
    }
  });

  // Leaving Media by the launcher shortcut closes whatever Media has open over
  // the section: an entry page's dialog, a row's sheet in the Together queue,
  // the Media page's own dialogs (q:media-ui:dialog-outlives-media-route).
  testWidgets('leaving Media closes its dialogs and sheets', (tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final data = (await tester.runAsync(
      () => host.fixture(section: AppSection.media),
    ))!;
    try {
      await tester.pumpWidget(
        TandemlogApp(
          textEngineFactory: host.createHostTextEngine,
          timeSourceFactory: host.createHostTimeSource,
          profilePath: data.profile,
          sectionNavigation: AndroidSectionNavigation(channel: channel),
        ),
      );
      await host.ready(
        tester,
        () => find.byType(MediaPage).evaluate().isNotEmpty,
      );
      final app = tester.state(find.byType(TasksPage)) as dynamic;
      final media = app.mediaStore as MediaStore;
      await tester.tap(find.byKey(const ValueKey('media-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('media-search')),
        'Synthetic quest',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('media-add-typed')));
      await host.ready(tester, () => media.state.visible.isNotEmpty);
      final entry = media.state.visible.single;
      var shortcut = 0;
      Future<void> leaveAndReturn() async {
        await native(tester, ++shortcut, 'tasks');
        await host.ready(tester, () => app.tasksVisible == true);
        await tester.pumpAndSettle();
        expect(find.byType(MediaEntryPage), findsNothing);
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(BottomSheet), findsNothing);
        await native(tester, ++shortcut, 'media');
        await host.ready(tester, () => app.mediaVisible == true);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(BottomSheet), findsNothing);
      }

      // An entry page's Edit dialog: closed, nothing written.
      final page = tester.state<MediaPageState>(find.byType(MediaPage));
      expect(page.openEntry(entry.id), isTrue);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-entry-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-entry-menu-edit')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('media-entry-edit-dialog')),
        findsOneWidget,
      );
      await leaveAndReturn();
      expect(media.state.entries[entry.id]!.deleted, isFalse);
      expect(media.state.entries[entry.id]!.title, 'Synthetic quest');

      // A Together row's sheet.
      Future<void> view(String key) async {
        await tester.tap(find.byKey(const ValueKey('media-filter')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }

      await view('media-view-backlog-solo');
      await tester.longPress(find.text('Synthetic quest'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-menu-other')));
      await host.ready(
        tester,
        () =>
            media.state.view(app.user as String).backlog('Together').isNotEmpty,
      );
      await tester.pumpAndSettle();
      await view('media-view-backlog-together');
      await tester.longPress(find.text('Synthetic quest'));
      await tester.pumpAndSettle();
      // The row menu is a popover anchored at the row (rc.8 item 16).
      expect(find.byKey(const ValueKey('media-menu-top')), findsOneWidget);
      await leaveAndReturn();
      expect(find.byKey(const ValueKey('media-menu-top')), findsNothing);

      // The Media page's own dialog (Slots…).
      await tester.tap(find.byKey(const ValueKey('media-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-slots')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('media-slots-dialog')), findsOneWidget);
      await leaveAndReturn();
      expect(tester.takeException(), isNull);
    } finally {
      final resources = host.hostResources(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await host.waitForHostShutdown(tester, resources);
      await tester.runAsync(() => data.root.delete(recursive: true));
    }
  });

  // One tap marks an episode, so taking it back is one tap too, on the page
  // where it happened (rc.13): the notice, then the page's ⋮, then Ctrl+Z.
  testWidgets('a wrong episode is undone on the list and on the show page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final data = (await tester.runAsync(
      () => host.fixture(section: AppSection.media),
    ))!;
    try {
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('ux-root'),
          child: TandemlogApp(
            textEngineFactory: host.createHostTextEngine,
            timeSourceFactory: host.createHostTimeSource,
            profilePath: data.profile,
            sectionNavigation: AndroidSectionNavigation(channel: channel),
          ),
        ),
      );
      await host.ready(
        tester,
        () => find.byType(MediaPage).evaluate().isNotEmpty,
      );
      final app = tester.state(find.byType(TasksPage)) as dynamic;
      final media = app.mediaStore as MediaStore;
      final show = newMediaId(), list = newMediaId();
      final parts = [for (var n = 1; n <= 3; n++) newMediaId()];
      // Written as the app writes: not awaited, its frames run in [ready].
      unawaited(
        media.apply(
          (s) => [
            addEntryChange(id: show, title: 'Kelp Street', type: 'Show'),
            for (final (i, id) in parts.indexed)
              addEntryChange(
                id: id,
                title: 'Kelp Street S1E${i + 1} “Part ${i + 1}”',
                type: 'Episode',
              ),
            createListChange(id: list, name: 'Couch shelf'),
            listChange(
              list,
              members: [
                {'entry': show, 'in': true},
              ],
            ),
          ],
        ),
      );
      await host.ready(tester, () => media.state.list(list) != null);
      unawaited(
        media.apply(
          (s) => [
            for (final (id, tmdb) in [
              (show, 'tv/1'),
              for (final (i, id) in parts.indexed)
                (id, 'tv/1/season/1/episode/${i + 1}'),
            ])
              ?editEntryChange(
                s,
                id,
                manual: {
                  'ids': {'tmdb': tmdb},
                },
              ),
          ],
        ),
      );
      await host.ready(tester, () => media.state.entries[show]!.place != null);
      Set<String?> seen() => {
        for (final w in media.state.entries[show]!.watches) w.episode,
      };
      final notice = find.byKey(const ValueKey('media-undo-notice'));
      Future<void> mark(int n) async {
        await tester.tap(
          find.descendant(
            of: find.ancestor(
              of: find.textContaining('Part $n'),
              matching: find.byType(MediaEpisodeLine),
            ),
            matching: find.byKey(const ValueKey('media-episode-mark')),
          ),
        );
        await host.ready(tester, () => seen().contains('s1e$n'));
        await tester.pumpAndSettle();
        expect(notice, findsOneWidget);
        expect(
          find.descendant(
            of: notice,
            matching: find.text('Watched Kelp Street S1E$n'),
          ),
          findsOneWidget,
        );
      }

      Future<void> undone(int n) async {
        await host.ready(tester, () => !seen().contains('s1e$n'));
        await tester.pumpAndSettle();
        expect(notice, findsNothing);
      }

      final page = tester.state<MediaPageState>(find.byType(MediaPage));
      page.widget.onOpenList!(list);
      await tester.pumpAndSettle();
      // Its episodes are read from the device's files first.
      Future<void> listed() => host.ready(
        tester,
        () => find.textContaining('Part 3').evaluate().isNotEmpty,
      );
      await tester.tap(find.byKey(ValueKey('media-show-fold-$show')));
      await listed();
      // Search takes typing at once, though the page holds focus for Ctrl+Z.
      await tester.tap(find.byKey(const ValueKey('media-list-search-toggle')));
      await tester.pumpAndSettle();
      expect(
        tester
            .state<EditableTextState>(
              find.descendant(
                of: find.byKey(const ValueKey('media-list-search')),
                matching: find.byType(EditableText),
              ),
            )
            .widget
            .focusNode
            .hasFocus,
        isTrue,
      );
      await tester.tap(find.byKey(const ValueKey('media-list-search-toggle')));
      await tester.pumpAndSettle();
      // The notice.
      await mark(1);
      await mark(2);
      await captureUx(tester, 'rc13-undo-notice');
      await tester.tap(find.widgetWithText(SnackBarAction, 'Undo'));
      await undone(2);
      expect(seen(), {'s1e1'});
      // ⋮, also when the notice is gone, and it says what goes.
      await mark(3);
      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      expect(notice, findsNothing);
      await tester.tap(find.byKey(const ValueKey('media-list-menu')));
      await tester.pumpAndSettle();
      await captureUx(tester, 'rc13-undo-menu');
      await tester.tap(find.text('Undo Watched Kelp Street S1E3'));
      await undone(3);
      // The show's own page.
      await tester.tap(find.text('Kelp Street'));
      await listed();
      expect(find.byType(MediaEntryPage), findsOneWidget);
      await tester.ensureVisible(find.textContaining('Part 3'));
      await tester.pumpAndSettle();
      await mark(2);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await undone(2);
      await mark(2);
      await tester.tap(find.byKey(const ValueKey('media-entry-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo Watched Kelp Street S1E2'));
      await undone(2);
      expect(seen(), {'s1e1'});
      expect(tester.takeException(), isNull);
      for (var i = 0; i < 2; i++) {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    } finally {
      final resources = host.hostResources(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await host.waitForHostShutdown(tester, resources);
      await tester.runAsync(() => data.root.delete(recursive: true));
    }
  });
}
