import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/application/activity_log.dart';
import 'package:tandemlog/main.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_store.dart';
import 'package:tandemlog/platform/android_section_navigation.dart';
import 'package:tandemlog/presentation/section_menu.dart';

import 'section_navigation_host_test.dart' as host;

/// The Media section inside the real app shell: remembered section, launcher
/// shortcut, Add → editor → Start, session Undo and the Activity labels of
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
      // No slots in this workspace: Lists is the default view.
      expect(find.text('No lists yet'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('media-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('media-add-title')),
        'Synthetic quest',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('media-add-confirm')));
      final media = app.mediaStore as MediaStore;
      await host.ready(
        tester,
        () => find
            .byKey(const ValueKey('media-editor-title'))
            .evaluate()
            .isNotEmpty,
      );
      final entry = media.state.visible.single;
      expect(entry.title, 'Synthetic quest');
      expect(entry.who, ['Synthetic section user']);
      expect(entry.added, media.today());

      await tester.tap(find.byKey(const ValueKey('media-status-start')));
      await host.ready(
        tester,
        () => media.state.entries[entry.id]!.status == 'In progress',
      );
      expect(find.byTooltip('Undo Start Synthetic quest'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('undo-media-action')));
      await host.ready(
        tester,
        () => media.state.entries[entry.id]!.status == 'Backlog',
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

      tester.widget<SectionMenu>(find.byType(SectionMenu)).onSelected!(
        AppSection.tasks,
      );
      await host.ready(tester, () => app.tasksVisible == true);
      expect(app.settings.lastSection, AppSection.tasks);
      await native(tester, 1, 'media');
      await host.ready(tester, () => app.mediaVisible == true);
      expect(app.settings.lastSection, AppSection.media);
      expect(find.text('Synthetic quest'), findsNothing); // Lists view.
      expect(tester.takeException(), isNull);
    } finally {
      final resources = host.hostResources(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await host.waitForHostShutdown(tester, resources);
      await tester.runAsync(() => data.root.delete(recursive: true));
    }
  });
}
