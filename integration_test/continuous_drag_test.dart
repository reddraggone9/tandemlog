import 'profile_fixture.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tandemlog/main.dart';
import 'package:tandemlog/presentation/list_reorder.dart';
import 'package:tandemlog/storage/log_folder.dart';
import 'package:uuid/uuid.dart';

import 'native_text_fixtures.dart';
import 'task_flow_test.dart' show waitForUi, filterChoice;

/// The app's folder, able to hold a save's append so the frames between
/// letting go and the save landing can be checked.
class _HeldSaveFolder implements LogFolder, BoundedLogFolder {
  _HeldSaveFolder(this.inner);
  final LocalLogFolder inner;
  Completer<void>? appendStarted, releaseAppend;
  @override
  String get location => inner.location;
  @override
  Future<List<LogFileInfo>> list() => inner.list();
  @override
  Future<Uint8List> readBounded(String name, int maximumBytes) =>
      inner.readBounded(name, maximumBytes);
  @override
  Future<Uint8List> read(String name) => inner.read(name);
  @override
  Future<void> create(String name, Uint8List bytes) async {
    appendStarted?.complete();
    appendStarted = null;
    await releaseAppend?.future;
    await inner.create(name, bytes);
  }

  @override
  Future<void> append(String name, Uint8List bytes) async {
    appendStarted?.complete();
    appendStarted = null;
    await releaseAppend?.future;
    await inner.append(name, bytes);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerContinuousDragTests();
}

void registerContinuousDragTests() {
  for (final hiddenKind in ['none', 'assignee', 'completed', 'tag']) {
    final hidden = hiddenKind != 'none';
    testWidgets(
      'continuous same-gap drag follows short viewport scrolling and sticky heading hidden:$hiddenKind',
      (tester) async {
        final root = await Directory.systemTemp.createTemp(
          'continuous-drag-synthetic-',
        );
        final data = await Directory('${root.path}/data').create();
        final profile = await Directory('${root.path}/profile').create();
        final appFolder = _HeldSaveFolder(LocalLogFolder(data.path));
        final peer = await openNativeFixtureStore(
          LocalLogFolder(data.path),
          '${root.path}/peer',
        );
        final user = const Uuid().v4();
        final ids = List.generate(18, (_) => const Uuid().v4());
        final hiddenId = const Uuid().v4();
        final initial = [ids[0], ids[1], if (hidden) hiddenId, ...ids.skip(2)];
        try {
          await peer.command(user, 'user.created', {
            'name': 'Synthetic scrolling household',
          });
          final today = DateTime.now().toIso8601String().substring(0, 10);
          for (var i = 0; i < ids.length; i++) {
            await peer.createNativeFixtureTask(ids[i], {
              'title': [
                'Synthetic source',
                'Synthetic upper row',
                'Synthetic lower row',
                ...List.generate(15, (j) => 'Synthetic following row $j'),
              ][i],
              'description': '',
              'assignee': user,
              'tags': ['Visible'],
              'schedule': {'dueDate': today},
            });
          }
          if (hidden) {
            final otherUser = const Uuid().v4();
            await peer.command(otherUser, 'user.created', {
              'name': 'Synthetic hidden household member',
            });
            await peer.createNativeFixtureTask(hiddenId, {
              'title': 'Synthetic hidden anchor',
              'description': '',
              'assignee': hiddenKind == 'assignee' ? otherUser : user,
              'tags': [hiddenKind == 'tag' ? 'Other' : 'Visible'],
              'schedule': {'dueDate': today},
            });
          }
          if (hiddenKind == 'completed') {
            await peer.complete(
              hiddenId,
              localZoneId: 'UTC',
              completionInstant: DateTime.now().toUtc(),
            );
          }
          for (final id in initial) {
            await peer.moveBefore(id, null);
          }
          await seedNativeProfile(profile.path, {
            'folder': data.path,
            'user': user,
            'appearance': 'dark',
          });
          tester.view.devicePixelRatio = 1;
          //620x415 including the31px desktop decoration in the supplied report.
          tester.view.physicalSize = const Size(620, 384);
          await tester.pumpWidget(
            RepaintBoundary(
              key: const ValueKey('continuous-scene'),
              child: TandemlogApp(
                profilePath: profile.path,
                folderFactory: (_) => appFolder,
              ),
            ),
          );
          Finder row(int index) => find.byKey(
            ValueKey('task-drop-${ids[index]}'),
            skipOffstage: false,
          );
          await waitForUi(tester, () => row(2).evaluate().isNotEmpty);
          await tester.pumpAndSettle();
          if (hiddenKind == 'tag') {
            await filterChoice(tester, '#Visible');
            await tester.pumpAndSettle();
            expect(find.byKey(ValueKey('task-drop-$hiddenId')), findsNothing);
          }
          final scrollable = find
              .ancestor(of: row(1), matching: find.byType(Scrollable))
              .first;
          final scroll = tester.state<ScrollableState>(scrollable).position;
          final viewport = tester.getRect(
            find
                .ancestor(of: row(1), matching: find.byType(CustomScrollView))
                .first,
          );
          final gapKeys = <String>[];
          final measurements = <Map<String, Object?>>[];
          Future<List<String>> order() async {
            await peer.refresh();
            return peer.rows
                .where((r) => r['kind'] == 'task')
                .map((r) => r['id'] as String)
                .toList();
          }

          Future<void> measure(String phase, bool afterUpper) async {
            await tester.pump();
            final upper = tester.getRect(row(1)),
                lower = tester.getRect(row(2));
            // One gap opens, always the same one, between the two rows.
            final open = [
              for (final e
                  in find.byType(ReorderGap, skipOffstage: false).evaluate())
                if ((e.widget as ReorderGap).open)
                  (e.widget.key! as ValueKey<String>).value,
            ];
            final gap = open.length == 1
                ? tester.getRect(
                    find.byKey(ValueKey(open.single), skipOffstage: false),
                  )
                : null;
            final sample = <String, Object?>{
              'phase': phase,
              'hidden': hidden,
              'hiddenKind': hiddenKind,
              'expectedBeforeId': ids[2],
              'scroll': scroll.pixels,
              'upperTop': upper.top,
              'upperBottom': upper.bottom,
              'lowerTop': lower.top,
              'gaps': open,
              'gapTop': gap?.top,
              'gapBottom': gap?.bottom,
              'sourceTop': tester.getTopLeft(row(0)).dy,
            };
            measurements.add(sample);
            debugPrint('CONTINUOUS_DRAG=${jsonEncode(sample)}');
            await _captureContinuousFrame(
              tester,
              'continuous-hidden-$hiddenKind-${phase.replaceAll(RegExp('[^a-zA-Z0-9-]'), '-')}',
            );
            expect(
              open,
              hasLength(1),
              reason: 'A visible valid place keeps one open gap: $sample',
            );
            gapKeys.add(open.single);
            expect(
              gapKeys.toSet(),
              hasLength(1),
              reason:
                  'The gap stays at the same row boundary while scrolling: $sample',
            );
            expect(gap!.top, greaterThanOrEqualTo(upper.bottom - 1));
            expect(gap.bottom, lessThanOrEqualTo(lower.top + 1));
            expect(
              await order(),
              initial,
              reason: 'A held drag must not append a reorder.',
            );
          }

          for (final dropAfterUpper in [true, false]) {
            scroll.jumpTo(0);
            await tester.pumpAndSettle();
            final handle = find.descendant(
              of: row(0),
              matching: find.byType(Draggable<String>),
            );
            await waitForUi(
              tester,
              () =>
                  tester
                      .widget<Draggable<String>>(handle)
                      .maxSimultaneousDrags !=
                  0,
            );
            final gesture = await tester.startGesture(
              tester.getCenter(handle),
              kind: PointerDeviceKind.mouse,
            );
            await gesture.moveBy(const Offset(-24, 0));
            await tester.pump();
            // The lifted copy is a picture of the row (rc.8 review: the
            // full row, as in Media), so look for it by key.
            expect(
              find.byKey(const ValueKey('task-drag-feedback')),
              findsOneWidget,
              reason: 'A real handle drag has started.',
            );
            expect(
              find.descendant(
                of: find.byKey(const ValueKey('task-drag-feedback')),
                matching: find.byType(RawImage),
              ),
              findsOneWidget,
              reason: 'The lifted copy is the row itself, not a title bar.',
            );
            // No hover tips on the handles while a row is lifted or landing
            // (rc.8 review): every handle tip is held back by a long hover
            // delay, and gets its normal delay back once the drop settles.
            void expectHandleTipsHeld(bool held, String when) {
              final tips = tester
                  .widgetList<Tooltip>(
                    find.byWidgetPredicate(
                      (widget) =>
                          widget is Tooltip &&
                          widget.message ==
                              'Drag to reorder within this group, date and time',
                    ),
                  )
                  .toList();
              expect(tips, isNotEmpty, reason: 'Handles have tips ($when).');
              for (final tip in tips) {
                expect(
                  (tip.waitDuration ?? Duration.zero) >=
                      const Duration(hours: 1),
                  held,
                  reason: held
                      ? 'No hover tips on the handles $when.'
                      : 'Handle tips come back $when.',
                );
              }
            }

            expectHandleTipsHeld(true, 'while dragging');
            //Peak, not final: the source folds away while a gap shows, so the
            //upper row's bottom sits inside this short viewport's top edge
            //zone and later steps correctly scroll back up a little; where
            //that settles depends on row layout, not on whether autoscroll
            //ran. Both are read on the frame each step's pointer first lands.
            var peakScroll = scroll.pixels;
            var highestSourceTop = tester.getTopLeft(row(0)).dy;
            for (var step = 0; step < 8; step++) {
              //One unbroken gesture alternates between both halves of the same gap.
              if (step == 2) {
                //Enter the actual lower edge autoscroll zone without releasing.
                await gesture.moveTo(
                  Offset(viewport.right - 48, viewport.bottom - 24),
                );
                for (var tick = 0; tick < 2; tick++) {
                  await tester.pump(const Duration(milliseconds: 16));
                  peakScroll = math.max(peakScroll, scroll.pixels);
                }
              }
              final afterUpper = step.isEven;
              Future<void> aim() async {
                final target = tester.getRect(row(afterUpper ? 1 : 2));
                await gesture.moveTo(
                  Offset(target.right - 48, _aimY(target, afterUpper)),
                );
                await tester.pump(const Duration(milliseconds: 16));
              }

              await aim();
              peakScroll = math.max(peakScroll, scroll.pixels);
              highestSourceTop = math.min(
                highestSourceTop,
                tester.getTopLeft(row(0)).dy,
              );
              //Rows still moving (the source folding, the edge scroll) can
              //slide the aimed half out from under the pointer, as they do
              //under a hand; like a hand, follow the row once they settle.
              for (
                var t = Duration.zero;
                t < reorderDuration;
                t += const Duration(milliseconds: 16)
              ) {
                await tester.pump(const Duration(milliseconds: 16));
              }
              await aim();
              await measure(
                'dropAfterUpper:$dropAfterUpper step:$step afterUpper:$afterUpper',
                afterUpper,
              );
              if (step == 0 || step == 7) {
                await _captureContinuousFrame(
                  tester,
                  'continuous-hidden-$hiddenKind-${dropAfterUpper ? 'upper' : 'lower'}-$step',
                );
              }
            }
            expect(
              peakScroll,
              greaterThan(20),
              reason: 'Exercise actual autoscroll, not a fixed viewport.',
            );
            expect(
              highestSourceTop,
              lessThan(viewport.top + 28),
              reason: 'The source crosses under the sticky date heading.',
            );
            final last = tester.getRect(row(dropAfterUpper ? 1 : 2));
            await gesture.moveTo(
              Offset(last.right - 48, _aimY(last, dropAfterUpper)),
            );
            await tester.pump(const Duration(milliseconds: 16));
            await measure('releaseAfterUpper:$dropAfterUpper', dropAfterUpper);
            //No snap back (rc.8 item 15): the save is held, and from the
            //release until it has shown, frame by frame, the source is never
            //drawn back at its old place above the upper row.
            final saveStarted = appFolder.appendStarted = Completer<void>();
            final release = appFolder.releaseAppend = Completer<void>();
            await gesture.up();
            //Sample every frame while the save is held for several
            //animation lengths, then for a while after it lands.
            final hold = 3 * (reorderDuration.inMilliseconds ~/ 16);
            var savingFrames = 0, afterFrames = 0;
            for (var frame = 0; frame < 600 && afterFrames < 30; frame++) {
              await tester.pump(const Duration(milliseconds: 16));
              if (release.isCompleted) {
                afterFrames++;
              } else if (saveStarted.isCompleted && ++savingFrames >= hold) {
                release.complete();
              }
              if (savingFrames == 4 && !release.isCompleted) {
                expectHandleTipsHeld(true, 'while the row lands');
                //Mid-save evidence for review: the row sits at its new place.
                await _captureContinuousFrame(
                  tester,
                  'continuous-hidden-$hiddenKind-saving-afterUpper-$dropAfterUpper',
                );
              }
              final fold = find
                  .ancestor(
                    of: row(0),
                    matching: find.byType(ReorderFold, skipOffstage: false),
                  )
                  .first;
              final shade = find
                  .ancestor(
                    of: row(0),
                    matching: find.byType(Opacity, skipOffstage: false),
                  )
                  .first;
              final drawnAtHome =
                  tester.getSize(fold).height > 1 &&
                  tester.widget<Opacity>(shade).opacity > 0 &&
                  tester.getTopLeft(row(0)).dy < tester.getTopLeft(row(1)).dy;
              expect(
                drawnAtHome,
                isFalse,
                reason: 'frame $frame after release: the row snapped back',
              );
            }
            expect(
              saveStarted.isCompleted,
              isTrue,
              reason: 'The move was saved through the held folder.',
            );
            appFolder.releaseAppend = null;
            debugPrint(
              'CONTINUOUS_RELEASE_FRAMES=${jsonEncode({'hiddenKind': hiddenKind, 'afterUpper': dropAfterUpper, 'savingFrames': savingFrames, 'afterFrames': afterFrames})}',
            );
            await tester.pumpAndSettle();
            expect(
              tester.getTopLeft(row(0)).dy,
              greaterThan(tester.getTopLeft(row(1)).dy),
              reason: 'Settled at the new place.',
            );
            expectHandleTipsHeld(false, 'after the drop settles');
            await _captureContinuousFrame(
              tester,
              'continuous-hidden-$hiddenKind-settled-afterUpper-$dropAfterUpper',
            );
            await waitForUi(
              tester,
              () => find
                  .byKey(const ValueKey('undo-task-action'))
                  .evaluate()
                  .isNotEmpty,
            );
            final saved = await order();
            debugPrint(
              'CONTINUOUS_SAVED=${jsonEncode({'hidden': hidden, 'hiddenKind': hiddenKind, 'afterUpper': dropAfterUpper, 'source': ids[0], 'order': saved, 'beforeId': saved[saved.indexOf(ids[0]) + 1]})}',
            );
            expect(saved, [
              ids[1],
              if (hidden) hiddenId,
              ids[0],
              ...ids.skip(2),
            ]);
            await tester.tap(find.byKey(const ValueKey('undo-task-action')));
            await tester.pumpAndSettle();
            expect(await order(), initial);
          }
          debugPrint('CONTINUOUS_DRAG_COMPLETE=${jsonEncode(measurements)}');
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          await peer.close();
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          await root.delete(recursive: true);
        }
      },
    );
  }
}

/// Where to hold the pointer (the lifted row's middle: it is grabbed by
/// the handle) for the one landing place between the upper and lower row,
/// from either side of it. The landing place follows how much of a row the
/// lifted row covers, as in Media's list (rc.9): just above the upper row's
/// bottom, or with less than half of the lower row covered.
double _aimY(Rect target, bool afterUpper) =>
    afterUpper ? target.bottom - 4 : target.top - 0.6 * target.height;

Future<void> _captureContinuousFrame(WidgetTester tester, String name) async {
  final directory = Platform.environment['TANDEMLOG_NATIVE_QA_SCREENSHOTS'];
  if (directory == null) return;
  final scene = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('continuous-scene')),
  );
  await tester.runAsync(() async {
    final image = await scene.toImage(pixelRatio: 1);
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
