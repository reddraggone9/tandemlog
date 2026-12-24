import 'profile_fixture.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tandemlog/main.dart';
import 'package:tandemlog/platform/log_folder.dart';
import 'package:tandemlog/platform/view_time_source.dart';
import 'package:tandemlog/presentation/task_editor.dart';
import 'package:tandemlog/presentation/sticky_task_group.dart';
import 'package:uuid/uuid.dart';
import 'native_text_fixtures.dart';
import 'task_flow_test.dart' as flows;
import '../test/task_editor_header_test.dart' show exerciseHelpWithKeyboard;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerHeaderSelectionTests();
}

void registerHeaderSelectionTests() {
  for (final variant in const [
    (width: 390.0, scale: 1.0, theme: 'light'),
    (width: 320.0, scale: 2.0, theme: 'dark'),
  ]) {
    testWidgets(
      'combined header and stationary selection ${variant.width} x${variant.scale}',
      (tester) async {
        final root = await Directory.systemTemp.createTemp('header-selection-');
        final folder = await Directory('${root.path}/shared').create();
        final profile = await Directory('${root.path}/profile').create();
        final writer = await openNativeFixtureStore(
          LocalLogFolder(folder.path),
          '${root.path}/writer',
        );
        final user = const Uuid().v4();
        final ids = List.generate(70, (_) => const Uuid().v4());
        try {
          await writer.command(user, 'user.created', {
            'name': 'Alexandria Example Household',
          });
          for (var i = 0; i < ids.length; i++) {
            await writer.createNativeFixtureTask(ids[i], {
              'title': 'Reference task ${i + 1}',
              'description': '',
              'assignee': user,
              'schedule': {'dueDate': '2026-10-01'},
              'tags': ['reference'],
            });
          }
          await seedNativeProfile(profile.path, {
            'folder': folder.path,
            'user': user,
            'appearance': variant.theme,
          });
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(variant.width, 820);
          tester.platformDispatcher.textScaleFactorTestValue = variant.scale;
          await tester.pumpWidget(
            TandemlogApp(
              profilePath: profile.path,
              folderActions: flows.TestFolders(android: true),
              timeSourceFactory: (changed) => ViewTimeSource(
                onChanged: changed,
                now: () => DateTime.utc(2026, 10, 3, 12),
                loadZone: () async => 'UTC',
              ),
            ),
          );
          await flows.waitForUi(
            tester,
            () => find.text('Reference task 1').evaluate().isNotEmpty,
          );
          Future<Map<String, String>> contents() async => {
            await for (final e in folder.list())
              if (e is File) e.path: base64Encode(await e.readAsBytes()),
          };
          final before = await contents();
          final searchField = find.byKey(const ValueKey('task-search'));
          await tester.tap(searchField);
          await tester.pumpAndSettle();
          final searchFocus = tester
              .widget<EditableText>(
                find.descendant(
                  of: searchField,
                  matching: find.byType(EditableText),
                ),
              )
              .focusNode;
          expect(searchFocus.hasFocus, isTrue);
          await tester.drag(
            find.byType(CustomScrollView).first,
            const Offset(0, -100),
          );
          await tester.pumpAndSettle();
          debugPrint('TASK_DRAG_SEARCH_FOCUS=${searchFocus.hasFocus}');
          tester
              .state<ScrollableState>(
                find
                    .descendant(
                      of: find.byType(CustomScrollView).first,
                      matching: find.byType(Scrollable),
                    )
                    .first,
              )
              .position
              .jumpTo(0);
          await tester.pumpAndSettle();
          await flows.openCaptureForTest(tester);
          final capture = find.widgetWithText(TextField, 'What needs doing?');
          await tester.enterText(
            capture,
            'First draft\nSecond draft\nThird draft\nFourth draft',
          );
          final controller = tester.widget<TextField>(capture).controller!;
          controller.selection = const TextSelection(
            baseOffset: 2,
            extentOffset: 12,
          );
          final draft = controller.value;
          // Simulated native window metrics are separate from Android runtime
          // evidence: keyboard opening/closing must retain the entire draft.
          tester.view.viewInsets = const FakeViewPadding(bottom: 280);
          await tester.pumpAndSettle();
          expect(controller.value, draft);
          expect(tester.takeException(), isNull);
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
          expect(controller.value, draft);
          final viewport = find.byType(CustomScrollView).first;
          final scrollable = find
              .descendant(of: viewport, matching: find.byType(Scrollable))
              .first;
          final position = tester.state<ScrollableState>(scrollable).position;
          Finder body(int i) => find.byKey(ValueKey('task-body-${ids[i]}'));
          // This is setup for stationary selection, not a fling-speed test.
          // Wrapped titles/metadata change row height at narrow/large-text
          // sizes. Seek the lazy row using the actual viewport and extent,
          // rather than a fixed drag count that can expire before it is built.
          var seekSteps = 0;
          while (body(35).evaluate().isEmpty) {
            expect(
              seekSteps,
              lessThan(ids.length * 8),
              reason: 'Seeking Task 36 exceeded the finite fixture budget.',
            );
            final next = (position.pixels + position.viewportDimension / 2)
                .clamp(position.minScrollExtent, position.maxScrollExtent);
            expect(
              next,
              greaterThan(position.pixels),
              reason: 'Task 36 was not built by the end of the task list.',
            );
            position.jumpTo(next);
            await tester.pumpAndSettle();
            seekSteps++;
          }
          // Keep the gesture target clear of the pinned group heading.
          await Scrollable.ensureVisible(
            tester.element(body(35)),
            alignment: .5,
          );
          await tester.pumpAndSettle();
          expect(body(35), findsOneWidget);
          expect(body(35).hitTestable(), findsOneWidget);
          debugPrint(
            'HEADER_SELECTION_SEEK ${jsonEncode({'width': variant.width, 'text_scale': variant.scale, 'steps': seekSteps, 'viewport_height': position.viewportDimension, 'offset': position.pixels, 'max_extent': position.maxScrollExtent, 'row_height': tester.getSize(body(35)).height})}',
          );
          final rowBefore = tester.getRect(body(35));
          final viewBefore = tester.getRect(viewport);
          final headerBefore = tester.getRect(
            find.byKey(const ValueKey('task-header')),
          );
          final slotBefore = tester.getRect(
            find.byKey(const ValueKey('task-entry-area')),
          );
          final scrollBefore = position.pixels;
          await tester.longPress(body(35));
          await tester.pumpAndSettle();
          expect(tester.getRect(body(35)), rowBefore);
          expect(tester.getRect(viewport), viewBefore);
          expect(
            tester.getRect(find.byKey(const ValueKey('task-header'))),
            headerBefore,
          );
          expect(
            tester.getRect(find.byKey(const ValueKey('task-entry-area'))),
            slotBefore,
          );
          expect(position.pixels, scrollBefore);
          expect(find.byType(TaskEditor), findsNothing);
          expect(controller.value, draft);
          expect(find.text('1 selected'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('task-filter')).hitTestable(),
            findsOneWidget,
          );
          final sticky = find.byType(StickyTaskGroupHeading).first;
          final heading = tester.widget<StickyTaskGroupHeading>(sticky);
          expect(
            tester.getRect(find.byKey(heading.headingKey!)).top,
            closeTo(viewBefore.top, .1),
          );
          // Keyboard movement/range and toggling back to one remain in selection,
          // without opening a modal or stealing the list's space.
          final focus = tester
              .widget<Focus>(
                find
                    .ancestor(
                      of: body(35),
                      matching: find.byWidgetPredicate(
                        (widget) =>
                            widget is Focus &&
                            widget.focusNode?.debugLabel == 'Reference task 36',
                      ),
                    )
                    .first,
              )
              .focusNode!;
          focus.requestFocus();
          await tester.pumpAndSettle();
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await tester.pumpAndSettle();
          expect(find.text('2 selected'), findsOneWidget);
          // Arrow navigation reveals the next row when it crosses the viewport
          // edge. Pointer toggles must retain their own starting row and offset.
          final keyboardTarget = tester.getRect(
            find.byKey(ValueKey('task-drop-${ids[36]}')),
          );
          expect(keyboardTarget.top, greaterThanOrEqualTo(viewBefore.top));
          expect(keyboardTarget.bottom, lessThanOrEqualTo(viewBefore.bottom));
          expect(keyboardTarget.left, greaterThanOrEqualTo(viewBefore.left));
          expect(keyboardTarget.right, lessThanOrEqualTo(viewBefore.right));
          await captureNativeFixtureUi(
            tester,
            'task-keyboard-reveal-${variant.width.round()}-${variant.scale.round()}x',
          );
          void expectStationarySelection(Rect row, double offset) {
            expect(tester.getRect(body(35)), row);
            expect(position.pixels, offset);
            expect(tester.getRect(viewport), viewBefore);
            expect(
              tester.getRect(find.byKey(const ValueKey('task-header'))),
              headerBefore,
            );
            expect(
              tester.getRect(find.byKey(const ValueKey('task-entry-area'))),
              slotBefore,
            );
          }

          final rowBeforeToggle = tester.getRect(body(35));
          final offsetBeforeToggle = position.pixels;
          expectStationarySelection(rowBeforeToggle, offsetBeforeToggle);
          await tester.tap(body(36));
          await tester.pumpAndSettle();
          expect(find.text('1 selected'), findsOneWidget);
          expect(find.byType(TaskEditor), findsNothing);
          expectStationarySelection(rowBeforeToggle, offsetBeforeToggle);
          final rowBeforeClear = tester.getRect(body(35));
          final offsetBeforeClear = position.pixels;
          // A plain tap on the sole selected row is a no-op; Ctrl-click
          // deselects it.
          await tester.tap(body(35));
          await tester.pumpAndSettle();
          expect(find.text('1 selected'), findsOneWidget);
          expectStationarySelection(rowBeforeClear, offsetBeforeClear);
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.tap(body(35));
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('compact-selection-actions')),
            findsNothing,
          );
          expectStationarySelection(rowBeforeClear, offsetBeforeClear);
          expect(controller.value, draft);
          // Selection survives opening/closing Filter. Changing filters/search
          // still deliberately clears it under the existing behavior.
          await tester.longPress(body(35));
          await tester.pumpAndSettle();
          await flows.openFilters(tester);
          await tester.tap(find.text('Done').last);
          await tester.pumpAndSettle();
          expect(find.text('1 selected'), findsOneWidget);
          final undoBeforeSearch = tester.getRect(
            find.byKey(const ValueKey('undo-task-action')),
          );
          await flows.openSearchForTest(tester);
          await tester.pumpAndSettle();
          expect(
            tester.getRect(find.byKey(const ValueKey('undo-task-action'))),
            undoBeforeSearch,
          );
          expect(
            find.byKey(const ValueKey('compact-selection-actions')),
            findsNothing,
          );
          expect(controller.value, draft);
          expect(
            tester
                .widget<TextField>(find.byKey(const ValueKey('task-search')))
                .controller!
                .value,
            draft,
          );
          await tester.enterText(
            find.byKey(const ValueKey('task-search')),
            'Reference task 36',
          );
          await tester.pumpAndSettle();
          await tester.longPress(body(35));
          await tester.pumpAndSettle();
          expect(find.text('1 selected'), findsOneWidget);
          final searchingGeometry = tester.getRect(viewport);
          await tester.tap(find.byKey(const ValueKey('clear-selected-tasks')));
          await tester.pumpAndSettle();
          expect(tester.getRect(viewport), searchingGeometry);
          await tester.tap(find.byTooltip('Clear search'));
          await tester.pumpAndSettle();
          expect(
            tester.getRect(find.byKey(const ValueKey('undo-task-action'))),
            undoBeforeSearch,
          );
          // Breakpoint changes retain active Search; wide selection uses its existing
          // side editor and the top toolbar remains the same height.
          tester.view.physicalSize = const Size(1200, 820);
          await tester.pumpAndSettle();
          // The search made a new list with its own position, at its top.
          final searched = tester.state<ScrollableState>(scrollable).position;
          expect(searched, isNot(same(position)));
          expect(searched.pixels, 0);
          await tester.pumpAndSettle();
          final wideHeader = tester.getRect(
            find.byKey(const ValueKey('task-header')),
          );
          await tester.longPress(body(0));
          await tester.pumpAndSettle();
          expect(find.byType(TaskEditor), findsOneWidget);
          expect(find.text('1 selected'), findsNothing);
          expect(find.text('Clear Selection'), findsNothing);
          final help = find.byTooltip('Task field help');
          expect(help.hitTestable(), findsOneWidget);
          expect(tester.getSize(help).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(help).height, greaterThanOrEqualTo(48));
          if (variant.scale == 1) {
            expect(
              tester.getCenter(help).dy,
              closeTo(tester.getCenter(find.text('Edit task')).dy, 1),
            );
          }
          expect(
            tester.getRect(find.byKey(const ValueKey('task-header'))),
            wideHeader,
          );
          expect(controller.value, draft);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          await flows.openSettings(tester);
          expect(find.text('Settings'), findsWidgets);
          await tester.tap(find.text('Done').last);
          await tester.pumpAndSettle();
          expect(await contents(), before);
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
          tester.view.resetViewInsets();
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
          await writer.close();
          await root.delete(recursive: true);
        }
      },
    );
  }
  for (final bulk in [false, true]) {
    testWidgets(
      '${bulk ? 'bulk' : 'single'} header cleanup preserves guarded Cancel, Escape and narrow Clear',
      (tester) async {
        final root = await Directory.systemTemp.createTemp('header-cleanup-');
        final folder = await Directory('${root.path}/shared').create();
        final profile = await Directory('${root.path}/profile').create();
        final writer = await openNativeFixtureStore(
          LocalLogFolder(folder.path),
          '${root.path}/writer',
        );
        final user = const Uuid().v4();
        final ids = [const Uuid().v4(), const Uuid().v4()];
        try {
          await writer.command(user, 'user.created', {
            'name': 'Header trial user',
          });
          for (var i = 0; i < ids.length; i++) {
            await writer.createNativeFixtureTask(ids[i], {
              'title': 'Header trial ${i + 1}',
              'description': '',
              'assignee': user,
              'schedule': <String, dynamic>{},
              'tags': <String>[],
            });
          }
          await seedNativeProfile(profile.path, {
            'folder': folder.path,
            'user': user,
            'appearance': 'dark',
          });
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(1200, 820);
          await tester.pumpWidget(
            TandemlogApp(
              profilePath: profile.path,
              folderActions: flows.TestFolders(android: true),
              timeSourceFactory: (changed) => ViewTimeSource(
                onChanged: changed,
                now: () => DateTime.utc(2026, 10, 17, 12),
                loadZone: () async => 'UTC',
              ),
            ),
          );
          Finder body(int i) => find.byKey(ValueKey('task-body-${ids[i]}'));
          await flows.waitForUi(tester, () => body(0).evaluate().isNotEmpty);
          Future<Map<String, String>> contents() async => {
            await for (final entry in folder.list())
              if (entry is File)
                entry.path: base64Encode(await entry.readAsBytes()),
          };
          bool selected(int i) => tester
              .widget<Semantics>(
                find
                    .ancestor(
                      of: body(i),
                      matching: find.byWidgetPredicate(
                        (widget) =>
                            widget is Semantics &&
                            widget.properties.selected != null,
                      ),
                    )
                    .first,
              )
              .properties
              .selected!;
          final before = await contents();
          if (bulk) {
            await tester.longPress(body(0));
            await tester.pumpAndSettle();
            await tester.tap(body(1));
          } else {
            await tester.tap(body(0));
          }
          await tester.pumpAndSettle();
          expect(
            find.text(bulk ? 'Edit 2 tasks' : 'Edit task'),
            findsOneWidget,
          );
          expect(find.text('Clear Selection'), findsNothing);
          expect(find.textContaining(' selected'), findsNothing);
          expect(selected(0), isTrue);
          expect(selected(1), bulk);
          final input = find.byKey(ValueKey(bulk ? 'addTags' : 'title'));
          await tester.ensureVisible(input);
          await tester.enterText(input, 'Retained host draft');
          final controller = tester.widget<TextField>(input).controller!;
          // Desktop single-line inputs select all on keyboard focus. Start
          // the bulk tag query with that platform selection; the multiline
          // single-task title also checks restoration of a partial range.
          controller.selection = bulk
              ? TextSelection(
                  baseOffset: 0,
                  extentOffset: controller.text.length,
                )
              : const TextSelection(baseOffset: 2, extentOffset: 7);
          final draft = controller.value;
          await exerciseHelpWithKeyboard(tester, input);
          if (bulk) {
            // Help restores the tag query, including its suggestions overlay.
            // Escape dismisses those suggestions before the footer is reached.
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await tester.pumpAndSettle();
            expect(find.text('Unsaved changes'), findsNothing);
            expect(controller.value, draft);
          }
          final cancel = find.widgetWithText(TextButton, 'Cancel');
          await tester.ensureVisible(cancel);
          Focus.of(tester.element(find.text('Cancel'))).requestFocus();
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          expect(find.text('Unsaved changes'), findsOneWidget);
          await tester.tap(find.widgetWithText(TextButton, 'Cancel').last);
          await tester.pumpAndSettle();
          expect(tester.widget<TextField>(input).controller!.value, draft);
          expect(selected(0), isTrue);
          expect(selected(1), bulk);
          expect(await contents(), before);
          // Leave the active tag query before testing the app-level Escape
          // action: Escape inside its suggestions first dismisses that input.
          await tester.ensureVisible(cancel);
          Focus.of(tester.element(find.text('Cancel'))).requestFocus();
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(find.text('Unsaved changes'), findsOneWidget);
          await tester.tap(find.text('Discard'));
          await tester.pumpAndSettle();
          expect(find.byType(TaskEditor), findsNothing);
          expect(find.byType(BulkTaskEditor), findsNothing);
          expect(selected(0), isFalse);
          expect(selected(1), isFalse);
          tester.view.physicalSize = const Size(390, 820);
          await tester.pumpAndSettle();
          await tester.longPress(body(0));
          await tester.pumpAndSettle();
          expect(find.text('1 selected'), findsOneWidget);
          expect(find.byType(TaskEditor), findsNothing);
          final clear = find.byKey(const ValueKey('clear-selected-tasks'));
          expect(clear.hitTestable(), findsOneWidget);
          await tester.tap(clear);
          await tester.pumpAndSettle();
          expect(find.text('1 selected'), findsNothing);
          expect(
            find.byKey(const ValueKey('compact-selection-actions')),
            findsNothing,
          );
          expect(selected(0), isFalse);
          expect(await contents(), before);
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          await writer.close();
          await root.delete(recursive: true);
        }
      },
    );
  }
}
