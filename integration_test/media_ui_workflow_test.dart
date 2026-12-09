// Native Media UI run on a synthetic library (design/media.md §8,
// performance-gate.md "Media coverage"): the real app on Linux GTK, with
// review captures and per-interaction UI frame timings. A diagnostic, not a
// gate. Build it as a release bundle (`flutter build linux --release -t
// integration_test/media_ui_workflow_test.dart`) and run the bundle under the
// private-runtime xvfb harness with MEDIA_UI_OUT (fresh directory) and
// TANDEMLOG_TEXT_LIBRARY set. Inputs are generated public synthetic data.
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tandemlog/main.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_import.dart';
import 'package:tandemlog/media/media_page.dart';
import 'package:tandemlog/media/media_store.dart';
import 'package:tandemlog/storage/local_profile_database.dart';
import 'package:tandemlog/storage/local_settings.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:tandemlog/text/native_text_engine.dart';
import 'package:uuid/uuid.dart';

import 'media_ui_fixture.dart';
import 'native_text_fixtures.dart';

void check(bool value, String reason) {
  if (!value) throw StateError(reason);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final out = Platform.environment['MEDIA_UI_OUT'] ?? '';
  final library = Platform.environment['TANDEMLOG_TEXT_LIBRARY'] ?? '';
  testWidgets('Media UI: captures and frame timings on a synthetic library', (
    tester,
  ) async {
    check(Platform.isLinux, 'Linux only.');
    check(out.isNotEmpty && File(library).existsSync(), 'Inputs required.');
    final root = Directory(out)..createSync(recursive: true);
    final shots = Directory('${root.path}/screenshots')..createSync();
    final results = <Map<String, Object?>>[];

    // Workspace: two people, then the library through the import path.
    final data = Directory('${root.path}/workspace/data')
      ..createSync(recursive: true);
    final folder = LocalLogFolder(data.path);
    final lee = const Uuid().v4(), hester = const Uuid().v4();
    await tester.runAsync(() async {
      final seed = await openNativeFixtureStore(
        folder,
        '${root.path}/workspace/seed',
        nativeLibraryPath: library,
      );
      await seed.command(lee, 'user.created', {'name': 'Lee'});
      await seed.command(hester, 'user.created', {'name': 'Hester'});
      final media = await MediaStore.openUnified(seed.unified!);
      final plan = MediaImportPlan.decode(mediaUiFixturePlan());
      for (final action in plan.actions) {
        await media.apply(
          (state) => action.changes(state).$1,
          provenance: plan.provenance(action.index),
        );
      }
      check(media.state.entries.length > 2000, 'Library not imported.');
      await media.close();
      await seed.close();
      final profile = await LocalProfileDatabase.open(
        '${root.path}/workspace/profile',
      );
      await LocalSettings.initialize(profile);
      final settings = LocalSettings(profile.root, profileDatabase: profile);
      await settings.load();
      settings.folder = folder.location;
      settings.user = lee;
      settings.appearance = Appearance.dark;
      await settings.save();
      await settings.saveSection(AppSection.media);
      await profile.close();
    });

    // Frame timings: UI-thread build and raster per delivered frame.
    final frames = <FrameTiming>[];
    SchedulerBinding.instance.addTimingsCallback(frames.addAll);

    Future<void> idle([int ms = 250]) async {
      final until = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(until)) {
        await Future<void>.delayed(const Duration(milliseconds: 8));
      }
    }

    Future<void> waitFor(bool Function() ready, String what) async {
      final deadline = DateTime.now().add(const Duration(seconds: 30));
      while (!ready()) {
        check(DateTime.now().isBefore(deadline), 'Timed out: $what');
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
    }

    Future<void> capture(String name) async {
      await tester.pump();
      await idle(500);
      final found = await Process.run('xdotool', [
        'search',
        '--onlyvisible',
        '--name',
        r'^tandemlog$',
      ]);
      final window = found.stdout.toString().trim().split('\n').last;
      final result = await Process.run('import', [
        '-window',
        window,
        '${shots.path}/$name.png',
      ]);
      check(result.exitCode == 0, 'Capture failed: ${result.stderr}');
    }

    Future<void> measure(
      String name,
      Future<void> Function() act,
      bool Function() ready, {
      Future<void> Function()? before,
    }) async {
      await before?.call();
      await idle(1200); // Earlier frames' timings arrive in batches.
      frames.clear();
      final watch = Stopwatch()..start();
      await act();
      try {
        await waitFor(ready, name);
      } catch (_) {
        print(
          'MEDIA_UI_VISIBLE ${tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).take(40).toList()}',
        );
        await capture('failed-$name');
        rethrow;
      }
      final stateReady = watch.elapsedMicroseconds;
      final frame = Completer<void>();
      SchedulerBinding.instance.addPostFrameCallback((_) => frame.complete());
      SchedulerBinding.instance.scheduleFrame();
      await frame.future;
      final visible = watch.elapsedMicroseconds;
      await idle(1200); // Trailing frames and late timing batches.
      final builds = [for (final f in frames) f.buildDuration.inMicroseconds];
      final rasters = [for (final f in frames) f.rasterDuration.inMicroseconds];
      builds.sort();
      rasters.sort();
      results.add({
        'name': name,
        'stateReadyUs': stateReady,
        'inputToPostFrameUs': visible,
        'frames': builds.length,
        'maxBuildUs': builds.isEmpty ? 0 : builds.last,
        'medianBuildUs': builds.isEmpty ? 0 : builds[builds.length ~/ 2],
        'maxRasterUs': rasters.isEmpty ? 0 : rasters.last,
        'framesOverOneFrame': builds.where((b) => b > 16700).length,
        'objectives': {'frameBuildUs': 16700, 'visibleResponseUs': 100000},
      });
      print('MEDIA_UI_ACTION ${jsonEncode(results.last)}');
    }

    Future<void> resize(Size size, double scale) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      final found = await Process.run('xdotool', [
        'search',
        '--onlyvisible',
        '--name',
        r'^tandemlog$',
      ]);
      final window = found.stdout.toString().trim().split('\n').last;
      await Process.run('xdotool', [
        'windowsize',
        window,
        '${size.width.round()}',
        '${size.height.round()}',
      ]);
      await Process.run('xdotool', ['windowmove', window, '0', '0']);
      await tester.pump();
      await idle(400);
    }

    await tester.pumpWidget(
      TandemlogApp(
        profilePath: '${root.path}/workspace/profile',
        textEngineFactory: () => NativeTextEngine(libraryPath: library),
      ),
    );
    await waitFor(
      () => find.byType(MediaPage).evaluate().isNotEmpty,
      'Media opens',
    );
    final host = tester.state(find.byType(TasksPage)) as dynamic;
    final store = host.mediaStore as MediaStore;
    await resize(const Size(1280, 860), 1);

    // ---- Frame timings (wide, dark, 100% text) ----
    final filter = find.byKey(const ValueKey('media-filter'));
    Future<void> openMenu() async {
      await tester.tap(filter);
      await tester.pump();
      await idle(400);
    }

    Future<void> pick(String view) =>
        tester.tap(find.byKey(ValueKey('media-view-$view')));
    Future<void> chooseView(String view) async {
      await openMenu();
      await pick(view);
    }

    await measure(
      'media.ui.lists',
      () => pick('lists'),
      () => find.text('Pokémon Living Dex').evaluate().isNotEmpty,
      before: openMenu,
    );
    await measure(
      'media.ui.longList.open',
      () => tester.tap(find.text('Pokémon Living Dex')),
      () =>
          find.byKey(const ValueKey('media-list-back')).evaluate().isNotEmpty &&
          find.text('Dex #0641').hitTestable().evaluate().isNotEmpty,
    );
    await capture('timing-long-list-open');
    final scrollable = find.byType(Scrollable).first;
    await measure('media.ui.longList.fling', () async {
      await tester.fling(scrollable, const Offset(0, -3000), 4000);
    }, () => true);
    await measure(
      'media.ui.all',
      () => pick('all'),
      () => find.text('In progress · 3').evaluate().isNotEmpty,
      before: openMenu,
    );
    await measure(
      'media.ui.search.keystroke',
      () => tester.enterText(find.byKey(const ValueKey('media-search')), 'f'),
      () => find.text('Final Fantasy VII').evaluate().isNotEmpty,
    );
    await tester.enterText(find.byKey(const ValueKey('media-search')), '');
    await tester.pump();
    await measure(
      'media.ui.slots',
      () => pick('slots'),
      () => find.text('Other in progress').evaluate().isNotEmpty,
      before: openMenu,
    );
    await measure(
      'media.ui.editor.open',
      () => tester.tap(find.text('Final Fantasy XVI').first),
      () => find
          .byKey(const ValueKey('media-editor-title'))
          .evaluate()
          .isNotEmpty,
    );
    await measure(
      'media.ui.editor.close',
      () => tester.tap(find.byKey(const ValueKey('media-editor-close'))),
      () => find.byKey(const ValueKey('media-editor-title')).evaluate().isEmpty,
    );
    final mm = store.state.visible.firstWhere(
      (e) => e.title == "Majora's Mask",
    );
    final series = store.state.slots.firstWhere((s) => s.name == 'Series');
    await measure(
      'media.ui.slot.start',
      () => tester.tap(find.byKey(ValueKey('media-slot-start-${series.id}'))),
      () => store.state.entries[mm.id]!.status == 'In progress',
    );
    await measure(
      'media.ui.undo',
      () => tester.tap(find.byKey(const ValueKey('undo-media-action'))),
      () => store.state.entries[mm.id]!.status == 'Backlog',
    );
    // The same write without UI: the store's own share of Start and Undo.
    for (var i = 0; i < 3; i++) {
      final watch = Stopwatch()..start();
      final written = await store.apply(
        (state) => [statusChange(state, mm.id, MediaStatusAction.start)],
      );
      final start = watch.elapsedMicroseconds;
      watch.reset();
      await store.undo(written);
      results.add({
        'name': 'media.store.startAndUndo.$i',
        'startUs': start,
        'undoUs': watch.elapsedMicroseconds,
      });
      print('MEDIA_UI_ACTION ${jsonEncode(results.last)}');
    }
    // Comparison on the same process and folder: a bare refresh, and a Task
    // write through the shared append path.
    for (var i = 0; i < 3; i++) {
      final watch = Stopwatch()..start();
      await store.refresh();
      final refresh = watch.elapsedMicroseconds;
      watch.reset();
      await (host.store as dynamic).command(const Uuid().v4(), 'task.created', {
        'title': 'Synthetic timing task $i',
        'description': '',
        'assignee': lee,
      });
      results.add({
        'name': 'shared.refreshAndTaskWrite.$i',
        'refreshUs': refresh,
        'taskCreateUs': watch.elapsedMicroseconds,
      });
      print('MEDIA_UI_ACTION ${jsonEncode(results.last)}');
    }
    final stalls = results.where(
      (r) => ((r['framesOverOneFrame'] as int?) ?? 0) > 0,
    );
    print('MEDIA_UI_STALLED_ACTIONS ${stalls.map((r) => r['name']).toList()}');

    // ---- Review captures ----
    MediaPageState page() =>
        tester.state<MediaPageState>(find.byType(MediaPage));
    String listId(String name) =>
        store.state.lists.firstWhere((l) => l.name == name).id;
    String entryId(String title) =>
        store.state.visible.firstWhere((e) => e.title == title).id;
    final appearance = host.widget.appearance as ValueNotifier<Appearance>;
    for (final dark in [true, false]) {
      appearance.value = dark ? Appearance.dark : Appearance.light;
      for (final (label, size, scale) in [
        ('wide', const Size(1280, 860), 1.0),
        ('390', const Size(390, 844), 1.0),
        ('390-200pct', const Size(390, 844), 2.0),
        ('wide-200pct', const Size(1280, 860), 2.0),
      ]) {
        final prefix = '${dark ? 'dark' : 'light'}-$label';
        await resize(size, scale);
        await chooseView('slots');
        await tester.pump();
        await capture('$prefix-1-slots');
        await chooseView('lists');
        await tester.pump();
        await capture('$prefix-2-lists');
        page().openList(listId('The Legend of Zelda'));
        await tester.pump();
        await capture('$prefix-3-list-zelda');
        await tester.tap(find.byKey(const ValueKey('media-list-back')));
        await tester.pump();
        await idle(200);
        page().openList(listId('Pokémon Living Dex'));
        await tester.pump();
        await idle(600);
        await capture('$prefix-4-list-living-dex');
        await chooseView('all');
        await tester.pump();
        await capture('$prefix-5-all');
        page().openEntry(entryId('Final Fantasy XVI'));
        await tester.pump();
        await capture('$prefix-6-editor');
        await tester.tap(find.byKey(const ValueKey('media-editor-close')));
        await tester.pump();
        await idle(200);
        page().openEntry(entryId('Bastion'));
        await tester.pump();
        await capture('$prefix-7-editor-replay');
        // The same editor scrolled to its history (Notes, Playthroughs).
        final editorScroll = find.descendant(
          of: find.byKey(const ValueKey('media-editor')),
          matching: find.byType(Scrollable),
        );
        final controller = tester
            .state<ScrollableState>(editorScroll.first)
            .position;
        controller.jumpTo(controller.maxScrollExtent);
        await tester.pump();
        await capture('$prefix-7b-editor-replay-history');
        await tester.tap(find.byKey(const ValueKey('media-editor-close')));
        await tester.pump();
        await idle(200);
        page().searchFor('zel');
        await tester.pump();
        await capture('$prefix-8-search');
        page().searchFor('');
        await tester.pump();
        await idle(200);
      }
    }
    File('${root.path}/results.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'release': kReleaseMode,
        'platform': 'linux-gtk-xvfb',
        'synthetic': true,
        'actions': results,
      }),
    );
    print('MEDIA_UI_DONE');
  });
}
