import 'food_products_workflow_test.dart'
    show registerFoodProductsWorkflowTests;
import 'food_shelf_life_workflow_test.dart'
    show registerFoodShelfLifeWorkflowTests;
import 'food_tags_workflow_test.dart' show registerFoodTagsWorkflowTests;
import 'media_move_to_solo_workflow_test.dart'
    show registerMediaMoveToSoloWorkflowTests;
import 'media_play_per_person_workflow_test.dart'
    show registerMediaPlayPerPersonWorkflowTests;
import 'media_playthrough_notes_workflow_test.dart'
    show registerMediaPlaythroughNotesWorkflowTests;
import 'media_owned_addons_workflow_test.dart'
    show registerMediaOwnedAddonsWorkflowTests;
import 'media_slot_filter_workflow_test.dart'
    show registerMediaSlotFilterWorkflowTests;
import 'profile_fixture.dart';
import 'unified_history_workflow_test.dart'
    show registerUnifiedHistoryWorkflowTests;
import '../test/support/toolbar_button.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tandemlog/platform/log_folder.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tandemlog/main.dart';
import 'package:tandemlog/presentation/task_editor.dart';
import 'package:tandemlog/presentation/task_toolbar.dart';
import 'package:tandemlog/platform/folder_actions.dart';
import 'package:tandemlog/platform/view_time_source.dart';
import 'package:tandemlog/storage/local_settings.dart';
import 'package:tandemlog/storage/unified_record.dart';
import 'package:tandemlog/storage/task_store.dart';

import 'native_text_fixtures.dart';
import 'task_editor_error_keyboard_workflow_test.dart'
    show registerTaskEditorErrorKeyboardTests, registerTaskEditorResizeTests;
import 'checklist_disclosure_layout_test.dart'
    show registerChecklistDisclosureLayoutTests;
import 'sticky_task_groups_test.dart' show registerStickyTaskGroupTests;
import 'start_hints_test.dart' show registerStartHintTests;
import 'save_acknowledgement_test.dart' show registerSaveAcknowledgementTests;
import 'user_switch_refresh_test.dart' show registerUserSwitchRefreshTests;
import 'activity_batch_workflow_test.dart'
    show registerActivityBatchWorkflowTests;
import 'completion_actions_test.dart' show registerCompletionActionTests;
import 'completion_focus_test.dart' show registerCompletionFocusTests;
import 'completion_confirmation_progress_test.dart'
    show registerCompletionConfirmationProgressTests;
import 'header_selection_test.dart' show registerHeaderSelectionTests;
import 'selection_layout_parity_workflow_test.dart'
    show registerSelectionLayoutParityWorkflowTests;
import 'historical_checklist_recompletion_test.dart'
    show registerHistoricalChecklistRecompletionTests;
import 'header_search_test.dart' show registerHeaderSearchTests;
import 'task_input_mode_workflow_test.dart' show registerTaskInputModeTests;
import 'toolbar_parity_workflow_test.dart' show registerToolbarParityTests;
import 'food_bulk_details_host_undo_review_test.dart'
    show registerFoodBulkDetailsHostUndoReviewTests;
import 'food_refinements_workflow_test.dart' show registerFoodRefinementTests;
import 'food_all_status_search_workflow_test.dart'
    show registerFoodAllStatusSearchTests;
import 'task_input_mode_retry_test.dart' show registerTaskInputModeRetryTests;
import 'inbox_flow_test.dart' show registerInboxFlowTests;
import 'data_integrity_test.dart' show registerDataIntegrityTests;
import 'task_precision_test.dart' show registerTaskPrecisionTests;
import 'release_version_test.dart' show registerReleaseVersionTests;
import 'date_time_rows_test.dart' show registerDateTimeRowTests;
import 'civil_date_picker_workflow_test.dart'
    show registerCivilDatePickerWorkflowTests;
import 'text_workflow_test.dart' show registerTextWorkflowTests;
import 'recurring_text_workflow_test.dart'
    show registerRecurringTextWorkflowTests;
import 'checklist_workflow_test.dart' show registerChecklistWorkflowTests;
import 'inline_checklist_workspace_test.dart'
    show registerInlineChecklistWorkspaceTests;
import 'inline_checklist_workflow_test.dart'
    show registerInlineChecklistWorkflowTests;
import 'checklist_lifecycle_test.dart' show registerChecklistLifecycleTests;
import 'bulk_apply_semantics_test.dart' show registerBulkApplySemanticsTests;
import 'bulk_failure_visibility_test.dart'
    show registerBulkFailureVisibilityTests;
import 'field_layout_test.dart' show registerFieldLayoutTests;
import 'tag_input_workflow_test.dart' show registerTagInputWorkflowTests;
import 'food_expiration_deprecation_workflow_test.dart'
    show registerFoodExpirationDeprecationTests;
import 'task_body_hit_test.dart' show registerTaskBodyHitTests;
import 'task_drag_boundary_test.dart' show registerTaskDragBoundaryTests;
import 'continuous_drag_test.dart' show registerContinuousDragTests;
import 'task_drag_polish_test.dart' show registerTaskDragPolishTests;
import 'section_parity_capture_test.dart' show registerSectionParityTests;
import 'visible_task_move_workflow_test.dart'
    show registerVisibleTaskMoveWorkflowTests;
import 'food_production_workflow_test.dart' show registerFoodProductionTests;
import 'section_navigation_workflow_test.dart'
    show registerSectionNavigationTests;
import 'food_expiry_guidance_workflow_test.dart'
    show registerFoodExpiryGuidanceTests;
import 'food_editor_keyboard_workflow_test.dart'
    show registerFoodEditorKeyboardTests;
import 'food_view_reachability_workflow_test.dart'
    show registerFoodViewReachabilityTests;
import 'food_stock_toolbar_workflow_test.dart'
    show registerFoodStockToolbarTests;
import 'food_expiration_color_workflow_test.dart'
    show registerFoodExpirationColorTests;
import 'food_required_expiration_workflow_test.dart'
    show registerFoodRequiredExpirationTests;
import 'food_group_action_geometry_workflow_test.dart'
    show registerFoodGroupActionGeometryTests;
import 'food_account_workflow_test.dart' show registerFoodAccountWorkflowTests;
import 'food_undo_stack_workflow_test.dart'
    show registerFoodUndoStackWorkflowTests;
import 'folder_picker_progress_workflow_test.dart'
    show registerFolderPickerProgressTests;
import 'food_add_another_workflow_test.dart' show registerFoodAddAnotherTests;
import 'food_editor_pane_workflow_test.dart'
    show registerFoodEditorPaneWorkflowTests;

Finder taskScrollable() => find
    .descendant(
      of: find.byType(CustomScrollView).first,
      matching: find.byType(Scrollable),
    )
    .first;

Map<String, dynamic> readProfileSettings(WidgetTester tester) =>
    LocalSettings.protectedValues(
      (tester.state(find.byType(TasksPage)) as dynamic).profileDatabase,
    );

bool _inputModeActionEnabled(WidgetTester tester, Finder action) =>
    action.evaluate().isNotEmpty &&
    switch (tester.widget(action)) {
      ButtonStyleButton(:final onPressed) => onPressed != null,
      IconButton(:final onPressed) => onPressed != null,
      _ => false,
    };

// Capture fixtures deliberately enter Add; ordinary readiness retains Search.
Future<void> openCaptureForTest(WidgetTester tester) async {
  final capture = find.widgetWithText(TextField, 'What needs doing?');
  if (capture.evaluate().isNotEmpty) return;
  final action = find.byKey(const ValueKey('open-capture'));
  await waitForUi(tester, () => _inputModeActionEnabled(tester, action));
  await tester.ensureVisible(action);
  await tester.tap(action);
  await waitForUi(tester, () => capture.evaluate().isNotEmpty);
}

Future<void> openSearchForTest(WidgetTester tester) async {
  // Ctrl+F also exposes an already active Search hidden by compact selection.
  final action = find.byWidgetPredicate(
    (widget) =>
        widget.key == const ValueKey('open-capture') ||
        widget.key == const ValueKey('open-search'),
  );
  await waitForUi(tester, () => _inputModeActionEnabled(tester, action));
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await waitForUi(
    tester,
    () => find.byKey(const ValueKey('task-search')).evaluate().isNotEmpty,
  );
}

Future<void> openFilters(WidgetTester tester) async {
  final button = find.byKey(const ValueKey('task-filter'));
  if (button.evaluate().isEmpty) {
    tester.state<ScrollableState>(taskScrollable()).position.jumpTo(0);
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> chooseFilter(WidgetTester tester, String label) async {
  if (label == 'All tags') {
    final clear = find.byTooltip('Clear tag filters');
    if (clear.evaluate().isNotEmpty) {
      await tester.ensureVisible(clear);
      await tester.pumpAndSettle();
      await tester.tap(clear);
    }
  } else if (label.startsWith('#')) {
    if (find
        .byKey(ValueKey('selected-tag-${label.substring(1)}'))
        .evaluate()
        .isNotEmpty) {
      return;
    }
    final search = find.byKey(const ValueKey('tag-search'));
    await tester.ensureVisible(search);
    await tester.pumpAndSettle();
    await tester.tap(search);
    await tester.pumpAndSettle();
    await tester.enterText(search, label.substring(1));
    await tester.pumpAndSettle();
    final result = find.byKey(ValueKey('tag-option-${label.substring(1)}'));
    await tester.ensureVisible(result);
    await tester.pumpAndSettle();
    await tester.tap(result);
  } else {
    final choice = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(label),
    );
    await tester.ensureVisible(choice);
    await tester.pumpAndSettle();
    await tester.tap(choice);
  }
  await tester.pumpAndSettle();
}

Future<void> filterChoice(WidgetTester tester, String label) async {
  await openFilters(tester);
  await chooseFilter(tester, label);
  await tester.tap(find.text('Done').last);
  await tester.pumpAndSettle();
}

Future<void> openSettings(WidgetTester tester) async {
  final recovery = find.byKey(const ValueKey('shared-recovery-settings'));
  final direct = find.byTooltip('Settings');
  if (recovery.evaluate().isNotEmpty) {
    await tester.ensureVisible(recovery);
    await tester.tap(recovery);
  } else if (direct.evaluate().isNotEmpty) {
    await tester.tap(direct);
  } else {
    await tester.tap(find.byKey(const ValueKey('identity-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings').last);
  }
  await tester.pumpAndSettle();
}

Future<void> selectTask(
  WidgetTester tester,
  String id, {
  bool control = true,
  bool shift = false,
  bool longPress = false,
}) async {
  final body = find.byKey(ValueKey('task-body-$id'));
  // Top alignment can put this target beneath a pinned group heading.
  // Centre the intended gesture target, then require a real hit before acting.
  await Scrollable.ensureVisible(tester.element(body), alignment: .5);
  await tester.pumpAndSettle();
  expect(body.hitTestable(), findsOneWidget);
  if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  if (longPress) {
    await tester.longPress(body);
  } else {
    await tester.tap(body);
  }
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

Finder clearSelection() {
  final editor = find.byWidgetPredicate(
    (widget) => widget is TaskEditor || widget is BulkTaskEditor,
  );
  if (editor.evaluate().isNotEmpty) {
    return find.descendant(
      of: editor,
      matching: find.widgetWithText(TextButton, 'Cancel'),
    );
  }
  return find.byKey(const ValueKey('clear-selected-tasks'));
}

bool taskSelected(WidgetTester tester, String id) => tester
    .widget<Semantics>(
      find
          .ancestor(
            of: find.byKey(ValueKey('task-body-$id')),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics && widget.properties.selected != null,
            ),
          )
          .first,
    )
    .properties
    .selected!;
Finder selectionSummary(int count) => find.text(
  find.byType(BulkTaskEditor).evaluate().isNotEmpty
      ? 'Edit $count tasks'
      : '$count selected',
);

Future<void> waitForUi(WidgetTester tester, bool Function() ready) async {
  await tester.pump();
  for (var attempt = 0; attempt < 100 && !ready(); attempt++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(
    ready(),
    isTrue,
    reason: 'The expected async UI state did not become ready.',
  );
  await tester.pumpAndSettle();
}

/// Common admission is an explicit read-only step after a provider error.
/// It does not finish an uncertain Save or allocate replacement identities.
Future<void> recoverSharedReadForTest(WidgetTester tester) async {
  final retry = find.byKey(const ValueKey('retry-shared-read'));
  if (retry.evaluate().isEmpty) return;
  final host = tester.state(find.byType(TasksPage)) as dynamic;
  await waitForUi(tester, () => !host.busy);
  expect(retry.hitTestable(), findsOneWidget);
  await tester.tap(retry);
  await waitForUi(tester, () => host.sharedSafetyError == null && !host.busy);
}

/// Synthetic text updates schedule the frame that enables the suffix action.
Future<void> waitForCaptureAction(WidgetTester tester) async {
  final action = find.byKey(const ValueKey('capture-add'));
  final renderedEnabled =
      action.evaluate().isNotEmpty &&
      toolbarButton(tester, action).onPressed != null;
  debugPrint('CAPTURE_RENDERED_ENABLED_BEFORE_WAIT=$renderedEnabled');
  await waitForUi(
    tester,
    () =>
        action.evaluate().isNotEmpty &&
        toolbarButton(tester, action).onPressed != null,
  );
  expect(action.hitTestable(), findsOneWidget);
}

void main() {
  // Native flutter test initializes this binding before invoking the target.
  // Reuse it; constructing another binding fails before any case can run.
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerFoodProductsWorkflowTests();
  registerFoodShelfLifeWorkflowTests();
  registerFoodTagsWorkflowTests();
  registerMediaPlaythroughNotesWorkflowTests();
  registerMediaOwnedAddonsWorkflowTests();
  registerMediaPlayPerPersonWorkflowTests();
  registerMediaMoveToSoloWorkflowTests();
  registerMediaSlotFilterWorkflowTests();
  // Integration bindings otherwise default to no timeout, overriding CLI bounds.
  binding.defaultTestTimeout = const Timeout(Duration(minutes: 3));
  registerStickyTaskGroupTests();
  registerStartHintTests();
  registerSaveAcknowledgementTests();
  registerUserSwitchRefreshTests();
  registerActivityBatchWorkflowTests();
  registerCompletionActionTests();
  registerCompletionFocusTests();
  registerCompletionConfirmationProgressTests();
  registerHeaderSelectionTests();
  registerSelectionLayoutParityWorkflowTests();
  registerUnifiedHistoryWorkflowTests();
  registerHistoricalChecklistRecompletionTests();
  registerBulkFailureVisibilityTests();
  registerHeaderSearchTests();
  registerTaskInputModeTests();
  registerToolbarParityTests();
  registerFoodAllStatusSearchTests();
  registerFoodRefinementTests();
  registerTaskInputModeRetryTests();
  registerInboxFlowTests();
  registerDataIntegrityTests();
  registerTaskPrecisionTests();
  registerReleaseVersionTests();
  registerDateTimeRowTests();
  registerCivilDatePickerWorkflowTests();
  registerTextWorkflowTests();
  registerRecurringTextWorkflowTests();
  registerChecklistWorkflowTests();
  registerInlineChecklistWorkflowTests();
  registerChecklistDisclosureLayoutTests();
  registerInlineChecklistWorkspaceTests();
  registerChecklistLifecycleTests();
  registerBulkApplySemanticsTests();
  registerFieldLayoutTests();
  registerTagInputWorkflowTests();
  registerFoodProductionTests();
  registerSectionNavigationTests();
  registerTaskBodyHitTests();
  registerTaskDragBoundaryTests();
  registerContinuousDragTests();
  registerTaskDragPolishTests();
  registerSectionParityTests();
  registerVisibleTaskMoveWorkflowTests();
  registerFoodExpiryGuidanceTests();
  registerFoodExpirationDeprecationTests();
  registerFoodEditorKeyboardTests();
  registerFoodViewReachabilityTests();
  registerFoodStockToolbarTests();
  registerFoodExpirationColorTests();
  registerFoodRequiredExpirationTests();
  registerFoodGroupActionGeometryTests();
  registerFoodAccountWorkflowTests();
  registerFoodUndoStackWorkflowTests();
  registerFolderPickerProgressTests();
  registerTaskEditorErrorKeyboardTests();
  registerTaskEditorResizeTests();
  registerFoodAddAnotherTests();
  registerFoodEditorPaneWorkflowTests();
  registerFoodBulkDetailsHostUndoReviewTests();
  testWidgets('phone single and bulk editors keep fields usable with the IME', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final root = await Directory.systemTemp.createTemp('rc4-phone-editors-');
      final folder = await Directory('${root.path}/shared').create();
      final profile = await Directory('${root.path}/profile').create();
      final writer = await openNativeFixtureStore(
        LocalLogFolder(folder.path),
        '${root.path}/writer',
      );
      final user = const Uuid().v4();
      final ids = [const Uuid().v4(), const Uuid().v4()];
      await writer.command(user, 'user.created', {'name': 'Alex Example'});
      for (var i = 0; i < ids.length; i++) {
        await writer.createNativeFixtureTask(ids[i], {
          'title': 'Synthetic editor task ${i + 1}',
          'description': 'Reference notes for keyboard regression.',
          'assignee': user,
          'schedule': {
            'dueDate': '2030-05-01',
            'dueTime': i == 0 ? '12:30' : '13:45',
            'recurrence': 'every week when done',
          },
        });
      }
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': user,
      });
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      await tester.pumpAndSettle();
      tester.view.devicePixelRatio = 1.5;
      tester.view.physicalSize = const Size(540, 960);
      tester.view.viewPadding = const FakeViewPadding(top: 36, bottom: 36);
      tester.view.padding = const FakeViewPadding(top: 36, bottom: 36);
      await tester.pumpAndSettle();
      Future<Map<String, String>> canonicalContents() async => {
        await for (final entry in folder.list())
          if (entry is File)
            entry.path: base64Encode(await entry.readAsBytes()),
      };
      final before = await canonicalContents();
      for (final scale in [1.0, 1.3, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pumpAndSettle();
        for (final bulk in [false, true]) {
          if (bulk) {
            await selectTask(tester, ids[0], control: false, longPress: true);
            await selectTask(tester, ids[1], control: false);
            // The selection commands remain outside the scrolling task viewport.
            tester.state<ScrollableState>(taskScrollable()).position.jumpTo(0);
            await tester.pumpAndSettle();
            await tester.ensureVisible(
              find.byKey(const ValueKey('edit-selected-tasks')),
            );
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('edit-selected-tasks')));
          } else {
            await selectTask(tester, ids[0], control: false);
          }
          await tester.pumpAndSettle();
          final initial = find.byKey(ValueKey(bulk ? 'addTags' : 'title'));
          await tester.ensureVisible(initial);
          await tester.pumpAndSettle();
          await tester.tap(initial);
          await tester.pumpAndSettle();
          tester.view.padding = const FakeViewPadding(top: 36);
          tester.view.viewInsets = const FakeViewPadding(bottom: 420);
          await tester.pumpAndSettle();
          void usable(Finder field) {
            final viewport = tester.getRect(
              find
                  .ancestor(
                    of: field,
                    matching: find.byType(SingleChildScrollView),
                  )
                  .first,
            );
            expect(viewport.height, greaterThanOrEqualTo(48));
            final state = tester.state<EditableTextState>(
              find.descendant(of: field, matching: find.byType(EditableText)),
            );
            expect(state.widget.focusNode.hasFocus, isTrue);
            final local = state.renderEditable.getLocalRectForCaret(
              state.widget.controller.selection.extent,
            );
            final caret = local.shift(
              state.renderEditable.localToGlobal(Offset.zero),
            );
            expect(caret.top, greaterThanOrEqualTo(viewport.top - 1));
            expect(caret.bottom, lessThanOrEqualTo(viewport.bottom + 1));
            expect(caret.bottom, lessThanOrEqualTo(360));
            expect(tester.takeException(), isNull);
          }

          usable(initial);
          for (final key in [
            'dueTime',
            bulk ? 'removeTags' : 'description',
            bulk ? 'addTags' : 'title',
          ]) {
            final field = find.byKey(ValueKey(key));
            await tester.ensureVisible(field);
            await tester.pumpAndSettle();
            await tester.tap(field);
            await tester.pumpAndSettle();
            usable(field);
          }
          // Repeat keyboard closing/opening without another edit or route.
          tester.view.resetViewInsets();
          tester.view.padding = const FakeViewPadding(top: 36, bottom: 36);
          await tester.pumpAndSettle();
          tester.view.padding = const FakeViewPadding(top: 36);
          tester.view.viewInsets = const FakeViewPadding(bottom: 420);
          await tester.pumpAndSettle();
          usable(initial);
          if (find.byKey(const ValueKey('tag-results')).evaluate().isNotEmpty) {
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await tester.pumpAndSettle();
            expect(find.byKey(const ValueKey('tag-results')), findsNothing);
          }
          await captureNativeFixtureUi(
            tester,
            'phone-editor-${bulk ? 'bulk' : 'single'}-${scale.toString().replaceAll('.', '-')}-before-cancel',
          );
          // At enlarged text the reviewed dialog scrolls actions with the form.
          // Prove the user can drag to a full-size actionable Cancel while the
          // IME remains open, after the focused caret checks above.
          final cancel = find.widgetWithText(TextButton, 'Cancel').last;
          if (cancel.hitTestable().evaluate().isEmpty) {
            final actionScroll = find
                .ancestor(of: cancel, matching: find.byType(Scrollable))
                .first;
            await tester.scrollUntilVisible(
              cancel,
              120,
              scrollable: actionScroll,
              maxScrolls: 30,
            );
          }
          await tester.pumpAndSettle();
          expect(cancel.hitTestable(), findsOneWidget);
          expect(tester.getRect(cancel).height, greaterThanOrEqualTo(48));
          expect(tester.getRect(cancel).bottom, lessThanOrEqualTo(360));
          expect(tester.widget<TextButton>(cancel).onPressed, isNotNull);
          expect(tester.view.viewInsets.bottom, 420);
          await captureNativeFixtureUi(
            tester,
            'phone-editor-${bulk ? 'bulk' : 'single'}-${scale.toString().replaceAll('.', '-')}-cancel-reachable',
          );
          await tester.tap(cancel);
          await tester.pumpAndSettle();
          expect(find.text('Unsaved changes'), findsNothing);
          tester.view.resetViewInsets();
          tester.view.padding = const FakeViewPadding(top: 36, bottom: 36);
          await tester.pumpAndSettle();
          expect(find.byType(TaskEditor), findsNothing);
          expect(find.byType(BulkTaskEditor), findsNothing);
        }
      }
      expect(await canonicalContents(), before);
      await writer.refresh();
      expect(writer.rows.where((row) => row['kind'] == 'task').length, 2);
      expect(
        writer.rows.firstWhere(
          (row) => row['id'] == ids[0],
        )['schedule']['dueTime'],
        '12:30',
      );
      expect(
        writer.rows.firstWhere(
          (row) => row['id'] == ids[1],
        )['schedule']['dueTime'],
        '13:45',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      tester.view.resetViewInsets();
      tester.view.resetViewPadding();
      tester.view.resetPadding();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await writer.close();
      await root.delete(recursive: true);
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });
  testWidgets('phone tag dropdown stays tappable above an open keyboard', (
    tester,
  ) async {
    final root = await Directory.systemTemp.createTemp('rc4-phone-picker-');
    final folder = await Directory('${root.path}/shared').create();
    final profile = await Directory('${root.path}/profile').create();
    final writer = await openNativeFixtureStore(
      LocalLogFolder(folder.path),
      '${root.path}/writer',
    );
    addTearDown(() async {
      // Failed expectations must not leave phone metrics, overlay routes or
      // a scaled font active for the rest of the native integration suite.
      tester.view.resetViewInsets();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await writer.close();
      if (await root.exists()) await root.delete(recursive: true);
    });
    final user = const Uuid().v4(), task = const Uuid().v4();
    await writer.command(user, 'user.created', {'name': 'Alex Example'});
    await writer.createNativeFixtureTask(task, {
      'title': 'Review synthetic supplies',
      'description': '',
      'assignee': user,
    });
    await writer.edit(
      task,
      {},
      tags: ['edgeqa', 'Other', ...List.generate(9, (i) => 'size-tag-$i')],
      observedTagRefs: {},
    );
    await seedNativeProfile(profile.path, {
      'folder': folder.path,
      'user': user,
    });
    final before = {
      await for (final f in folder.list())
        if (f is File) f.path: base64Encode(await f.readAsBytes()),
    };
    for (final scale in [1.0, 2.0]) {
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      await tester.pumpAndSettle();
      // Android density 240: 540x960 physical / 360x640 logical. IME metrics
      // are simulated on Linux, not proof of the Android input-method bridge.
      tester.view.devicePixelRatio = 1.5;
      tester.view.physicalSize = const Size(540, 960);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpAndSettle();
      await openFilters(tester);
      final search = find.byKey(const ValueKey('tag-search'));
      await tester.ensureVisible(search);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Expand tag options'));
      await tester.pumpAndSettle();
      final popup = find.byKey(const ValueKey('tag-results'));
      // Empty query, no reopening or typing during the initial IME animation.
      for (final inset in [90.0, 240.0, 420.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset);
        await tester.pumpAndSettle();
        expect(
          popup,
          findsOneWidget,
          reason:
              'Initial options must survive keyboard relayout at $scale inset $inset.',
        );
        expect(find.byTooltip('Collapse tag options'), findsOneWidget);
        expect(tester.widget<TextField>(search).focusNode!.hasFocus, isTrue);
      }
      final dialogRect = tester.getRect(find.byType(AlertDialog));
      final result = find.byKey(const ValueKey('tag-option-edgeqa'));
      for (final query in ['does-not-exist', '', 'edge']) {
        await tester.enterText(search, query);
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(search).focusNode!.hasFocus, isTrue);
        final rect = tester.getRect(popup);
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(360));
        expect(tester.getRect(find.byType(AlertDialog)), dialogRect);
        expect(
          query == 'does-not-exist'
              ? find.text('No matching tags').hitTestable()
              : result.hitTestable(),
          findsOneWidget,
        );
      }
      await tester.tap(result);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('selected-tag-edgeqa')), findsOneWidget);
      // At 200%, a partially visible last row is not treated as a full target:
      // scroll the actual overlay list to bring a later option fully into view.
      await tester.enterText(search, '');
      await tester.pumpAndSettle();
      final later = find.byKey(const ValueKey('tag-option-size-tag-8'));
      await tester.scrollUntilVisible(
        later,
        60,
        scrollable: find
            .descendant(of: popup, matching: find.byType(Scrollable))
            .first,
      );
      await tester.pumpAndSettle();
      final row = tester.getRect(later), bounds = tester.getRect(popup);
      expect(row.top, greaterThanOrEqualTo(bounds.top - 1));
      expect(row.bottom, lessThanOrEqualTo(bounds.bottom + 1));
      expect(row.height, greaterThanOrEqualTo(48));
      await tester.tap(later);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('selected-tag-size-tag-8')),
        findsOneWidget,
      );
      final done = find.text('Done').last;
      await tester.ensureVisible(done);
      await tester.pumpAndSettle();
      await tester.tap(done);
      await waitForUi(
        tester,
        () => find.byType(AlertDialog).evaluate().isEmpty,
      );
      // Mock keyboard metrics are not removed by disposing the real query.
      // Dismiss the simulated IME before inspecting the enlarged-text list;
      // awaiting the rendered rows also handles asynchronous platform frames.
      tester.view.resetViewInsets();
      await waitForUi(
        tester,
        () => find.text('Review synthetic supplies').evaluate().isNotEmpty,
      );
      await openFilters(tester);
      expect(
        find.byKey(const ValueKey('selected-tag-size-tag-8')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      tester.view.resetViewInsets();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    }
    final after = {
      await for (final f in folder.list())
        if (f is File) f.path: base64Encode(await f.readAsBytes()),
    };
    expect(
      after,
      before,
      reason: 'Filter/keyboard transitions write no canonical events.',
    );
    await writer.close();
    await root.delete(recursive: true);
  });
  testWidgets(
    'multi-tag selection bulk editing deletion and guarded editor sessions',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('rc4-native-');
      final folder = await Directory('${root.path}/shared').create(),
          profile = await Directory('${root.path}/profile').create();
      final writer = await openNativeFixtureStore(
        LocalLogFolder(folder.path),
        '${root.path}/writer',
      );
      final user = const Uuid().v4(), other = const Uuid().v4();
      await writer.command(user, 'user.created', {'name': 'Alex Example'});
      await writer.command(other, 'user.created', {'name': 'Sam Example'});
      final ids = <String, String>{};
      Future<void> add(
        String title,
        List<String> tags, {
        String? assigned,
        bool done = false,
      }) async {
        final id = ids[title] = const Uuid().v4();
        await writer.createNativeFixtureTask(id, {
          'title': title,
          'description': 'Reference notes for $title',
          'assignee': assigned ?? user,
          'schedule': {'dueDate': '2030-05-01'},
        });
        await writer.edit(id, {}, tags: tags, observedTagRefs: {});
        if (done) {
          await writer.command(id, 'task.completed', {
            'completedInstant': '2026-10-12T12:00:00.000000Z',
          });
        }
      }

      await add('Review household supplies', ['Home']);
      await add('Read planning notes', ['Planning']);
      await add('Arrange reference shelf', ['Home', 'Planning']);
      await add('Other user review', ['Home'], assigned: other);
      await add('Finished planning', ['Planning'], done: true);
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': user,
      });
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      await tester.pumpAndSettle();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Task actions'), findsNothing);
      await openFilters(tester);
      final dialogRect = tester.getRect(find.byType(AlertDialog));
      expect(find.byKey(const ValueKey('tag-results')), findsNothing);
      await tester.tap(find.byTooltip('Expand tag options'));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(AlertDialog)), dialogRect);
      final overlaySearch = find.byKey(const ValueKey('tag-search'));
      for (final query in ['Planning', 'no matching tag', '']) {
        await tester.enterText(overlaySearch, query);
        await tester.pumpAndSettle();
        expect(tester.getRect(find.byType(AlertDialog)), dialogRect);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tag-results')), findsNothing);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.getRect(find.byType(AlertDialog)), dialogRect);
      await tester.tap(find.byTooltip('Expand tag options'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tag-results')), findsNothing);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.byTooltip('Expand tag options'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tag-results')), findsNothing);
      await chooseFilter(tester, '#Home');
      await chooseFilter(tester, '#Planning');
      expect(find.byType(InputChip), findsNWidgets(2));
      final tagSearch = find.byKey(const ValueKey('tag-search'));
      await tester.enterText(tagSearch, 'Planning');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('selected-tag-Planning')),
        findsOneWidget,
      );
      await tester.tap(find.text('Done').last);
      await tester.pumpAndSettle();
      for (final title in [
        'Review household supplies',
        'Read planning notes',
        'Arrange reference shelf',
      ]) {
        expect(find.text(title), findsOneWidget);
      }
      expect(find.text('Other user review'), findsNothing);
      await openSearchForTest(tester);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('task-search')),
        'review',
      );
      await tester.pumpAndSettle();
      expect(find.text('Other user review'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      await openFilters(tester);
      expect(find.byType(InputChip), findsNWidgets(2));
      final homeChip = find.byKey(const ValueKey('selected-tag-Home'));
      await tester.tap(
        find.descendant(
          of: homeChip,
          matching: find.byTooltip('Remove #Home from tag filters'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('selected-tag-Home')), findsNothing);
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(find.byType(InputChip), findsNothing);
      await tester.tap(find.text('Done').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review household supplies'));
      await tester.pumpAndSettle();
      expect(tester.widget<TaskEditor>(find.byType(TaskEditor)).panel, isTrue);
      final titleField = find.widgetWithText(TextField, 'Title');
      await tester.enterText(titleField, 'Unsubmitted household edit');
      tester.view.physicalSize = const Size(390, 900);
      await tester.pumpAndSettle();
      expect(tester.widget<TaskEditor>(find.byType(TaskEditor)).panel, isFalse);
      expect(
        tester.widget<TextField>(titleField).controller!.text,
        'Unsubmitted household edit',
      );
      tester.view.physicalSize = const Size(1200, 900);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Read planning notes'));
      await tester.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(titleField).controller!.text,
        'Unsubmitted household edit',
      );
      await tester.tap(find.text('Read planning notes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(titleField).controller!.text,
        'Read planning notes',
      );
      await tester.enterText(titleField, 'Read current planning notes');
      await tester.tap(find.text('Save changes'));
      for (
        var attempt = 0;
        attempt < 100 && find.byType(TaskEditor).evaluate().isNotEmpty;
        attempt++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      expect(find.byType(TaskEditor), findsNothing);
      await writer.refresh();
      expect(
        writer.rows.firstWhere(
          (row) => row['id'] == ids['Review household supplies'],
        )['title'],
        'Review household supplies',
      );
      expect(
        writer.rows.firstWhere(
          (row) => row['id'] == ids['Read planning notes'],
        )['title'],
        'Read current planning notes',
      );
      for (
        var attempt = 0;
        attempt < 100 && find.byType(TaskEditor).evaluate().isNotEmpty;
        attempt++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(TaskEditor), findsNothing);
      tester.state<ScrollableState>(taskScrollable()).position.jumpTo(0);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('select-tasks')), findsNothing);
      await selectTask(tester, ids['Review household supplies']!);
      expect(taskSelected(tester, ids['Review household supplies']!), isTrue);
      await selectTask(tester, ids['Read planning notes']!, control: false);
      expect(find.byType(BulkTaskEditor), findsOneWidget);
      expect(selectionSummary(2), findsOneWidget);
      await selectTask(tester, ids['Read planning notes']!, control: false);
      expect(find.byType(TaskEditor), findsOneWidget);
      expect(taskSelected(tester, ids['Review household supplies']!), isTrue);
      await selectTask(tester, ids['Arrange reference shelf']!, control: false);
      expect(
        tester.widget<TextField>(titleField).controller!.text,
        'Arrange reference shelf',
      );
      await tester.tap(clearSelection());
      await tester.pumpAndSettle();
      expect(find.byType(TaskEditor), findsNothing);

      await selectTask(tester, ids['Arrange reference shelf']!, control: false);
      await selectTask(
        tester,
        ids['Review household supplies']!,
        control: false,
        shift: true,
      );
      expect(selectionSummary(3), findsOneWidget);
      await tester.tap(clearSelection());
      await tester.pumpAndSettle();
      await selectTask(
        tester,
        ids['Review household supplies']!,
        control: false,
        longPress: true,
      );
      await selectTask(tester, ids['Read planning notes']!, control: false);
      await tester.enterText(
        find.byKey(const ValueKey('addTags')),
        'Selection draft',
      );
      await selectTask(tester, ids['Arrange reference shelf']!, control: false);
      expect(find.text('Unsaved changes'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(selectionSummary(2), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('addTags')))
            .controller!
            .text,
        'Selection draft',
      );
      await selectTask(tester, ids['Arrange reference shelf']!, control: false);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(selectionSummary(3), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('addTags')))
            .controller!
            .text,
        isEmpty,
      );
      await tester.tap(clearSelection());
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(390, 900);
      await tester.pumpAndSettle();
      await selectTask(
        tester,
        ids['Review household supplies']!,
        control: false,
        longPress: true,
      );
      expect(find.byType(TaskEditor), findsNothing);
      expect(find.text('1 selected'), findsOneWidget);
      await selectTask(tester, ids['Read planning notes']!, control: false);
      expect(find.byType(BulkTaskEditor), findsNothing);
      expect(selectionSummary(2), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('edit-selected-tasks')));
      await tester.pumpAndSettle();
      expect(find.byType(BulkTaskEditor), findsOneWidget);
      await tester.tap(clearSelection());
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(1200, 900);
      await tester.pumpAndSettle();

      for (final title in [
        'Review household supplies',
        'Read planning notes',
      ]) {
        await selectTask(tester, ids[title]!);
      }
      final sourceRow = find.byKey(
        ValueKey('task-drop-${ids['Review household supplies']}'),
      );
      final targetRow = find.byKey(
        ValueKey('task-drop-${ids['Arrange reference shelf']}'),
      );
      final handle = find.descendant(
        of: sourceRow,
        matching: find.byType(Draggable<String>),
      );
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 100));
      final targetRect = tester.getRect(targetRow);
      await gesture.moveTo(
        Offset(targetRect.right - 60, targetRect.bottom - 8),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.up();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await writer.refresh();
      final globalIds = writer.rows
          .where((row) => row['kind'] == 'task')
          .map((row) => row['id'])
          .toList();
      expect(
        globalIds.indexOf(ids['Arrange reference shelf']),
        lessThan(globalIds.indexOf(ids['Review household supplies'])),
      );
      expect(
        globalIds.indexOf(ids['Review household supplies']),
        lessThan(globalIds.indexOf(ids['Read planning notes'])),
      );

      expect(find.byType(BulkTaskEditor), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Title'), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('addTags')),
        'Frozen draft',
      );
      await writer.editNativeFixtureTask(ids['Review household supplies']!, {
        'description': 'Updated reference notes',
      });
      final tagsBeforeRejectedSave = List<String>.from(
        writer.rows.firstWhere(
          (row) => row['id'] == ids['Review household supplies'],
        )['tags'],
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tag-results')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tag-results')), findsNothing);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('addTags')))
            .controller!
            .text,
        'Frozen draft',
      );
      expect(find.text('Save changes').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Save changes'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.textContaining('changed'), findsWidgets);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('addTags')))
            .controller!
            .text,
        'Frozen draft',
      );
      expect(find.text('Save changes').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Save changes'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await writer.refresh();
      expect(
        writer.rows.firstWhere(
          (row) => row['id'] == ids['Review household supplies'],
        )['tags'],
        tagsBeforeRejectedSave,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      for (final title in [
        'Review household supplies',
        'Read planning notes',
      ]) {
        await selectTask(tester, ids[title]!);
      }
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('addTags')))
            .controller!
            .text,
        isEmpty,
      );
      await tester.enterText(find.byKey(const ValueKey('addTags')), 'Reviewed');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tag-results')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tag-results')), findsNothing);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('addTags')))
            .controller!
            .text,
        'Reviewed',
      );
      expect(find.text('Save changes').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Save changes'));
      for (
        var attempt = 0;
        attempt < 100 && find.byType(BulkTaskEditor).evaluate().isNotEmpty;
        attempt++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      expect(find.byType(BulkTaskEditor), findsNothing);
      await writer.refresh();
      for (final title in [
        'Review household supplies',
        'Read planning notes',
      ]) {
        expect(
          writer.rows.firstWhere((row) => row['id'] == ids[title])['tags'],
          contains('Reviewed'),
        );
      }
      for (final title in [
        'Review household supplies',
        'Read planning notes',
      ]) {
        await selectTask(tester, ids[title]!);
      }
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete 2 tasks?'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(find.text('Review household supplies'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await writer.refresh();
      expect(
        writer.rows.any((row) => row['id'] == ids['Review household supplies']),
        isFalse,
      );
      expect(
        writer.rows.any((row) => row['id'] == ids['Read planning notes']),
        isFalse,
      );
      expect(find.text('Arrange reference shelf'), findsOneWidget);
      final checkbox = find.descendant(
        of: find.byKey(ValueKey('task-drop-${ids['Arrange reference shelf']}')),
        matching: find.byType(Checkbox),
      );
      final checkboxGesture = find.descendant(
        of: checkbox,
        matching: find.byType(GestureDetector),
      );
      Focus.of(tester.element(checkboxGesture.first)).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await writer.refresh();
      expect(
        writer.rows.firstWhere(
          (row) => row['id'] == ids['Arrange reference shelf'],
        )['completed'],
        isTrue,
      );
      expect(find.byType(TaskEditor), findsNothing);
      expect(find.byType(BulkTaskEditor), findsNothing);
      expect(find.text('1 selected'), findsNothing);
      expect(tester.takeException(), isNull);
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await writer.close();
      await root.delete(recursive: true);
    },
  );

  testWidgets(
    'workspace search preserves filters and completion sections while carrying Add drafts',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 850);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final root = await Directory.systemTemp.createTemp('workspace-search-');
      final folder = await Directory('${root.path}/shared').create();
      final profile = await Directory('${root.path}/profile').create();
      final writer = await openNativeFixtureStore(
        LocalLogFolder(folder.path),
        '${root.path}/writer',
      );
      final user = const Uuid().v4(), other = const Uuid().v4();
      await writer.command(user, 'user.created', {'name': 'Alex Example'});
      await writer.command(other, 'user.created', {'name': 'Sam Example'});
      final ids = <String>[];
      Future<void> add(
        String title, {
        String description = '',
        String? assigned,
        bool done = false,
        bool upcoming = false,
      }) async {
        final id = const Uuid().v4();
        ids.add(id);
        await writer.createNativeFixtureTask(id, {
          'title': title,
          'description': description,
          'assignee': assigned ?? user,
          'schedule': upcoming ? {'startDate': '2099-01-01'} : {},
        });
        // This search scenario intentionally reorders organized tasks across
        // assignees. Raw Inbox captures use a separate manual-order bucket.
        await writer.editNativeFixtureTask(id, {'title': title});
        if (done) {
          await writer.command(id, 'task.completed', {
            'completedInstant': '2026-10-12T12:00:00.000000Z',
          });
        }
      }

      await add('Planning available');
      await add(
        'Other household task',
        description: 'Planning reference',
        assigned: other,
      );
      await add('Planning future', upcoming: true);
      await add('Planning finished', done: true);
      await add('Unrelated task');
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': user,
      });
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      await tester.pumpAndSettle();
      await filterChoice(tester, 'Completed');
      final capture = find.widgetWithText(TextField, 'What needs doing?');
      await openSearchForTest(tester);
      await tester.pumpAndSettle();
      final searchField = find.byKey(const ValueKey('task-search'));
      await tester.enterText(searchField, '  PLANNING  ');
      await tester.pumpAndSettle();
      for (final width in [390.0, 1200.0]) {
        tester.view.physicalSize = Size(width, 850);
        await tester.pumpAndSettle();
        final filter = tester.widget(find.byKey(const ValueKey('task-filter')));
        expect(
          filter,
          width < 600 ? isA<IconButton>() : isA<ButtonStyleButton>(),
        );
        final filterAction = switch (filter) {
          ButtonStyleButton(:final onPressed) => onPressed,
          IconButton(:final onPressed) => onPressed,
          _ => throw StateError('Filter must remain a button.'),
        };
        expect(filterAction, isNull);
        expect(
          tester.widget<TextField>(searchField).controller!.text,
          '  PLANNING  ',
        );
      }
      for (final title in [
        'Planning available',
        'Other household task',
        'Planning future',
        'Planning finished',
      ]) {
        expect(find.text(title), findsOneWidget);
      }
      expect(find.text('Unrelated task'), findsNothing);
      expect(find.textContaining('Starts Jan 1 2099'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Planning finished')).dy,
        greaterThan(tester.getTopLeft(find.text('Planning available')).dy),
      );
      final doneRow = find.byKey(ValueKey('task-row-${ids[3]}'));
      expect(
        tester
            .widget<Checkbox>(
              find.descendant(of: doneRow, matching: find.byType(Checkbox)),
            )
            .value,
        isTrue,
      );

      await selectTask(tester, ids[0], control: false);
      await selectTask(tester, ids[3], control: false, shift: true);
      expect(find.byType(BulkTaskEditor), findsOneWidget);
      expect(selectionSummary(4), findsOneWidget);
      await tester.tap(clearSelection());
      await tester.pumpAndSettle();

      Future<void> drag(String source, String target) async {
        final sourceRow = find.byKey(ValueKey('task-drop-$source'));
        final handle = find.descendant(
          of: sourceRow,
          matching: find.byType(Draggable<String>),
        );
        await tester.ensureVisible(handle);
        await tester.pumpAndSettle();
        final gesture = await tester.startGesture(tester.getCenter(handle));
        await gesture.moveBy(const Offset(-24, 0));
        await tester.pump();
        await gesture.moveTo(
          tester.getCenter(find.byKey(ValueKey('task-drop-$target'))),
        );
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();
      }

      await writer.refresh();
      final beforeMove = writer.taskSnapshot;
      await drag(ids[0], ids[1]);
      await writer.refresh();
      expect(writer.taskSnapshot, isNot(beforeMove));
      final beforeRejected = writer.taskSnapshot;
      await drag(ids[0], ids[3]);
      await writer.refresh();
      expect(writer.taskSnapshot, beforeRejected);
      tester.state<ScrollableState>(taskScrollable()).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(searchField);
      await tester.enterText(searchField, 'no matching task');
      await tester.pumpAndSettle();
      expect(find.text('No tasks match your search'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('Planning finished'), findsOneWidget);
      expect(find.text('Planning available'), findsNothing);
      await filterChoice(tester, 'Open');
      await openCaptureForTest(tester);
      Future<Map<String, String>> canonicalContents() async => {
        await for (final entry in folder.list())
          if (entry is File)
            entry.path: base64Encode(await entry.readAsBytes()),
      };
      final beforeToggle = await canonicalContents();
      await tester.enterText(capture, 'Unsubmitted household draft');
      final captureController = tester.widget<TextField>(capture).controller!;
      final carried = captureController.value.copyWith(
        selection: const TextSelection(baseOffset: 3, extentOffset: 15),
      );
      captureController.value = carried;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(searchField).controller!.value, carried);
      expect(captureController.value, carried);
      expect(await canonicalContents(), beforeToggle);
      await tester.enterText(searchField, 'planning');
      await tester.pumpAndSettle();
      expect(capture, findsNothing);
      expect(captureController.value, carried);
      expect(await canonicalContents(), beforeToggle);
      await writer.createNativeFixtureTask(const Uuid().v4(), {
        'title': 'Planning incoming',
        'description': '',
        'assignee': other,
      });
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('Planning incoming'), findsOneWidget);
      expect(
        tester.widget<TextField>(searchField).controller!.text,
        'planning',
      );

      final finished = find.byKey(ValueKey('task-row-${ids[3]}'));
      final reopen = find.descendant(
        of: finished,
        matching: find.byType(Checkbox),
      );
      await tester.ensureVisible(reopen);
      await tester.pumpAndSettle();
      await tester.tap(reopen);
      await tester.pumpAndSettle();
      await writer.refresh();
      expect(
        writer.rows.firstWhere((row) => row['id'] == ids[3])['completed'],
        isFalse,
      );
      expect(find.text('Completed'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await writer.close();
      await root.delete(recursive: true);
    },
  );
  testWidgets(
    'native capture, edit, completion, undo, restart and error recovery',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('tandemlog-ui');
      final folder = await Directory('${root.path}/shared').create();
      final profile = await Directory('${root.path}/private').create();
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': null,
      });
      Future<void> closeApp() async {
        final retired = tester.state(find.byType(TasksPage)) as dynamic;
        await tester.pumpWidget(const SizedBox());
        await waitForUi(tester, () {
          final owner = retired.profileDatabase;
          if (owner == null) return false;
          try {
            owner.database;
            return false;
          } on StateError {
            return true;
          }
        });
      }

      // Interrupt startup before settling; discarded states must release their
      // profile only after startup has drained, before a new owner is admitted.
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      await closeApp();
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      await waitForUi(
        tester,
        () => find.byType(TextField).evaluate().isNotEmpty,
      );
      expect(find.byType(AlertDialog), findsNothing);
      await tester.enterText(find.byType(TextField), 'Kim');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();
      expect(find.text('No open tasks'), findsOneWidget);
      await openCaptureForTest(tester);
      await tester.enterText(find.byType(TextField), 'Pick up groceries');
      await waitForCaptureAction(tester);
      await tester.tap(find.byTooltip('Add tasks'));
      await tester.pumpAndSettle();
      expect(find.text('Pick up groceries'), findsOneWidget);
      await tester.tap(find.text('Pick up groceries'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Buy oats',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Notes'),
        'Large bag',
      );
      await tester.tap(find.text('Save changes'));
      await waitForUi(tester, () => find.byType(TaskEditor).evaluate().isEmpty);
      expect(find.text('Buy oats'), findsOneWidget);
      expect(find.text('Large bag'), findsOneWidget);
      await tester.tap(find.byTooltip('Complete Buy oats'));
      await tester.pumpAndSettle();
      expect(find.text('No open tasks'), findsOneWidget);
      final transientUndo = find.widgetWithText(SnackBarAction, 'Undo');
      expect(transientUndo, findsOneWidget);
      await tester.tap(transientUndo);
      await tester.pumpAndSettle();
      expect(find.text('Buy oats'), findsOneWidget);
      await tester.tap(find.byTooltip('Complete Buy oats'));
      await tester.pumpAndSettle();
      // Persistent completed browsing works even after dismissing transient Undo.
      ScaffoldMessenger.of(
        tester.element(find.byType(Scaffold)),
      ).clearSnackBars();
      await tester.pumpAndSettle();
      await filterChoice(tester, 'Completed');
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
      expect(
        tester.getSize(find.byType(Checkbox)).width,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getSize(find.byType(Checkbox)).height,
        greaterThanOrEqualTo(48),
      );
      expect(find.text('Large bag'), findsOneWidget);
      await tester.tap(find.byTooltip('Reopen Buy oats'));
      await tester.pumpAndSettle();
      expect(find.text('No completed tasks'), findsOneWidget);
      await filterChoice(tester, 'Open');
      await tester.pumpAndSettle();
      expect(find.text('Buy oats'), findsOneWidget);
      expect(find.text('Inbox'), findsNothing);
      await tester.tap(find.byTooltip('Complete Buy oats'));
      await tester.pumpAndSettle();
      await filterChoice(tester, 'Completed');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Reopen Buy oats'));
      await tester.pumpAndSettle();
      expect(transientUndo, findsNothing);
      await filterChoice(tester, 'Open');
      await tester.pumpAndSettle();
      // Periodic ingestion must not steal an unfinished capture's input/focus.
      await tester.enterText(find.byType(TextField), 'Unsubmitted draft');
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text('Unsubmitted draft'), findsOneWidget);
      await closeApp();
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      await waitForUi(
        tester,
        () => find.text('Buy oats').evaluate().isNotEmpty,
      );
      expect(find.text('Buy oats'), findsOneWidget);
      expect(find.text('Large bag'), findsOneWidget);
      final bad = File(
        '${folder.path}/11111111-1111-4111-8111-111111111111.applog',
      );
      await bad.writeAsString('{"v":99}\n');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      // Plain Update screen; the exact refusal stays in Technical details.
      expect(find.text('Update Tandemlog'), findsOneWidget);
      await tester.tap(find.text('Technical details'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Unknown app history version'),
        findsOneWidget,
      );
      expect(find.text('Buy oats'), findsOneWidget);
      await bad.delete();
      await recoverSharedReadForTest(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Unknown app history version'), findsNothing);
      await closeApp();
      await root.delete(recursive: true);
    },
  );
  testWidgets('desktop onboarding, live theme, inline retry and folder actions', (
    tester,
  ) async {
    final root = await Directory.systemTemp.createTemp('tandemlog-onboarding');
    final profile = Directory('${root.path}/profile');
    final actions = TestFolders();
    Future<void> launch() async {
      await tester.pumpWidget(
        TandemlogApp(profilePath: profile.path, folderActions: actions),
      );
      await tester.pumpAndSettle();
    }

    Future<void> settings() async {
      await openSettings(tester);
      await tester.pumpAndSettle();
    }

    Future<void> theme(String name) async {
      await settings();
      await tester.tap(find.text('Theme'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    Brightness brightness() =>
        Theme.of(tester.element(find.byType(Scaffold))).brightness;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await launch();
    expect(brightness(), Brightness.dark);
    expect(await Directory('${profile.path}/shared-data').exists(), isFalse);
    await settings();
    await tester.tap(find.text('Theme'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(brightness(), Brightness.dark);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await theme('Light');
    expect(brightness(), Brightness.light);
    expect(await Directory('${profile.path}/shared-data').exists(), isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await launch();
    expect(brightness(), Brightness.light);
    await theme('System');
    expect(brightness(), Brightness.dark);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light);
    // Canceling the secondary chooser must not create the default workspace.
    await tester.tap(find.text('Choose an existing folder'));
    await tester.pumpAndSettle();
    expect(actions.picks, 1);
    expect(await Directory('${profile.path}/shared-data').exists(), isFalse);
    final start = tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'Start'))
        .onPressed!;
    start();
    start();
    await waitForUi(
      tester,
      () =>
          find.byType(TextField).evaluate().length == 1 &&
          tester
                  .widget<TextField>(find.byType(TextField))
                  .focusNode
                  ?.hasFocus ==
              true,
    );
    expect(find.byType(AlertDialog), findsNothing);
    final name = tester.widget<TextField>(find.byType(TextField));
    expect(name.focusNode!.hasFocus, isTrue);
    await tester.enterText(find.byType(TextField), '   ');
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Continue'))
          .onPressed,
      isNull,
    );
    final blankName = tester.widget<TextField>(find.byType(TextField));
    blankName.onSubmitted!('   ');
    await tester.pumpAndSettle();
    expect(blankName.controller!.text, '   ');
    expect(blankName.focusNode!.hasFocus, isTrue);
    expect(
      tester.widget<TextField>(find.byType(TextField)).decoration!.errorText,
      isNull,
    );
    expect(find.text('Review errors'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Kim');
    final manifest = File('${profile.path}/shared-data/tandemlog-space.json');
    final originalManifest = await manifest.readAsString();
    await manifest.rename('${manifest.path}.removed');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await waitForUi(
      tester,
      () =>
          tester
              .widget<TextField>(find.byType(TextField))
              .focusNode
              ?.hasFocus ==
          true,
    );
    expect(find.text('Kim'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isTrue,
    );
    await File('${manifest.path}.removed').rename(manifest.path);
    final submit = tester
        .widget<TextField>(find.byType(TextField))
        .onSubmitted!;
    final profileOwner =
        (tester.state(find.byType(TasksPage)) as dynamic).profileDatabase;
    profileOwner.database.execute(
      "CREATE TRIGGER fail_name_preferences BEFORE UPDATE ON protected_settings BEGIN SELECT RAISE(ABORT,'synthetic preference failure'); END",
    );
    submit('Kim');
    submit('Kim');
    await tester.pumpAndSettle();
    expect(find.text('Kim'), findsOneWidget);
    final setupState = tester.state(find.byType(TasksPage)) as dynamic;
    expect(
      tester.widget<TextField>(find.byType(TextField)).readOnly,
      isTrue,
      reason:
          'Synthetic setup: busy=${setupState.busy}, user=${setupState.user}, '
          'error=${setupState.error}, shared=${setupState.sharedSafetyError}, '
          'pending=${setupState.pendingUserId}/${setupState.pendingUserName}',
    );
    profileOwner.database.execute('DROP TRIGGER fail_name_preferences');
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pumpAndSettle();
    expect(find.text('No open tasks'), findsOneWidget);
    final records = <dynamic>[];
    await for (final f in Directory('${profile.path}/shared-data').list()) {
      if (f.path.endsWith('.applog')) {
        records.addAll(
          taskEffectMapsOf(
            await appLogRecords(
              LocalLogFolder('${profile.path}/shared-data'),
              f.uri.pathSegments.last,
            ),
          ),
        );
      }
    }
    expect(records.where((r) => r['type'] == 'user.created').length, 1);
    expect(await manifest.readAsString(), originalManifest);
    await theme('Dark');
    expect(brightness(), Brightness.dark);
    await settings();
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Open data folder'),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    actions.available = true;
    actions.failOpen = true;
    await settings();
    await tester.tap(find.text('Open data folder'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Test file manager failure'), findsOneWidget);
    expect(find.text('No open tasks'), findsOneWidget);
    // Failed folder switching keeps the old workspace and preference intact.
    actions.selection = '${root.path}/missing';
    await settings();
    await tester.tap(find.text('Use a different folder'));
    await tester.pumpAndSettle();
    expect(find.text('No open tasks'), findsOneWidget);
    final saved = readProfileSettings(tester);
    expect(saved['folder'], '${profile.path}/shared-data');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await launch();
    expect(brightness(), Brightness.dark);
    expect(find.text('No open tasks'), findsOneWidget);
    expect(await manifest.readAsString(), originalManifest);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
    await root.delete(recursive: true);
  });

  testWidgets(
    'explicit Add finalizes composing drafts once while Enter leaves IME candidates alone',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('rc5-ime-submit-');
      final folder = await Directory('${root.path}/shared').create();
      final profile = await Directory('${root.path}/profile').create();
      final writer = await openNativeFixtureStore(
        LocalLogFolder(folder.path),
        '${root.path}/writer',
      );
      final user = const Uuid().v4();
      await writer.command(user, 'user.created', {'name': 'Example'});
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': user,
      });
      final previousPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        // The production mobile capture branch, hosted by native Linux here.
        // Real Gboard acceptance must also pass on the exact Android APK.
        await tester.pumpWidget(
          TandemlogApp(
            profilePath: profile.path,
            folderActions: TestFolders(android: true),
          ),
        );
        await waitForUi(
          tester,
          () => find.byTooltip('Add tasks').evaluate().isNotEmpty,
        );
        await openCaptureForTest(tester);
        final input = find.widgetWithText(TextField, 'What needs doing?');
        expect(
          Theme.of(tester.element(input)).platform,
          TargetPlatform.android,
        );
        final controller = tester.widget<TextField>(input).controller!;
        Future<void> composing(String text) async {
          await tester.tap(input);
          await tester.pumpAndSettle();
          tester.testTextInput.updateEditingValue(
            TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
              composing: TextRange(start: 0, end: text.length),
            ),
          );
          await tester.pumpAndSettle();
        }

        Future<List<String>> titles() async {
          await writer.refresh();
          return writer.rows
              .where((row) => row['kind'] == 'task')
              .map((row) => row['title'] as String)
              .toList();
        }

        await composing('Compose');
        expect(controller.value.composing.isCollapsed, isFalse);
        await tester.tap(find.byTooltip('Add tasks'));
        await tester.pumpAndSettle();
        expect(await titles(), ['Compose']);
        expect(controller.text, isEmpty);
        expect(controller.value.composing.isValid, isFalse);
        expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);

        await composing('買い物');
        final candidate = controller.value;
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(controller.value, candidate);
        expect(await titles(), ['Compose']);
        // Multiple deliberate callbacks in one frame cannot start two writes.
        final add = toolbarButton(
          tester,
          find.byKey(const ValueKey('capture-add')),
        ).onPressed!;
        add();
        add();
        await tester.pumpAndSettle();
        expect((await titles()).where((title) => title == '買い物').length, 1);
        expect(controller.text, isEmpty);

        // A mobile newline action only edits the buffer. Explicit Add submits
        // all nonblank lines, including a composition ending after pasted text.
        await composing('Line one\nLine two\n  ');
        await tester.testTextInput.receiveAction(TextInputAction.newline);
        await tester.pumpAndSettle();
        expect(controller.text, 'Line one\nLine two\n  ');
        expect((await titles()).length, 2);
        await tester.tap(find.byTooltip('Add tasks'));
        await tester.pumpAndSettle();
        expect((await titles()).toSet(), {
          'Compose',
          '買い物',
          'Line one',
          'Line two',
        });

        await composing('IME submit');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(
          (await titles()).where((title) => title == 'IME submit').length,
          1,
        );

        await composing(' ' * 3);
        await tester.tap(find.byTooltip('Add tasks'));
        await tester.pumpAndSettle();
        expect(controller.text, ' ' * 3);
        expect((await titles()).length, 5);
        await composing('x' * 501);
        await tester.tap(find.byTooltip('Add tasks'));
        await tester.pumpAndSettle();
        expect(controller.text, 'x' * 501);
        expect(
          find.text('Keep each task title to 500 characters or fewer.'),
          findsOneWidget,
        );
        expect((await titles()).length, 5);

        // Failed canonical ingestion never consumes the accepted visible draft;
        // retry after recovery commits that same pending ID exactly once.
        await composing('Retry composition');
        final corrected = controller.value;
        final primary = find.byKey(const ValueKey('capture-add'));
        expect(find.text('Review errors'), findsNothing);
        expect(controller.value, corrected);
        expect((await titles()).length, 5);
        final broken = File('${folder.path}/${const Uuid().v4()}.applog');
        await broken.writeAsString('{"version":999}\n', flush: true);
        await tester.tap(primary);
        await tester.pumpAndSettle();
        expect(controller.text, 'Retry composition');
        expect(controller.value.composing.isValid, isFalse);
        final dynamic host = tester.state(find.byType(TasksPage));
        final pending = (host.pendingCapture as Iterable).toList();
        expect(pending, hasLength(1));
        final dynamic reserved = pending.single;
        final reservedId = reserved.id as String;
        expect(reserved.title, 'Retry composition');
        expect(find.byTooltip('Retry Add'), findsOneWidget);
        await broken.delete();
        await recoverSharedReadForTest(tester);
        expect(host.pendingCapture.single.id, reservedId);
        await tester.tap(primary);
        await tester.pumpAndSettle();
        expect(
          (await titles())
              .where((title) => title == 'Retry composition')
              .length,
          1,
        );
        expect(controller.text, isEmpty);
        expect(host.pendingCapture, isEmpty);
        expect(
          writer.rows.singleWhere(
            (row) => row['title'] == 'Retry composition',
          )['id'],
          reservedId,
        );
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = previousPlatform;
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        await writer.close();
        await root.delete(recursive: true);
      }
    },
  );

  testWidgets(
    'automatic imports preserve edit/capture buffers and keyboard submission',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('tandemlog-input');
      final folder = await Directory('${root.path}/shared').create();
      final profile = await Directory('${root.path}/profile').create();
      final user = const Uuid().v4(), task = const Uuid().v4();
      final remote = await openNativeFixtureStore(
        LocalLogFolder(folder.path),
        '${root.path}/remote',
      );
      await remote.command(user, 'user.created', {'name': 'Kim'});
      await remote.createNativeFixtureTask(task, {
        'title': 'Original task',
        'description': 'Original notes',
        'assignee': user,
      });
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': user,
      });
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      await tester.pumpAndSettle();
      expect(await Directory('${profile.path}/shared-data').exists(), isFalse);
      expect(find.byTooltip('Refresh folder'), findsNothing);
      expect(find.textContaining('Saved on this device'), findsNothing);
      await openCaptureForTest(tester);
      await tester.enterText(find.byType(TextField), 'Enter task');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Enter task'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Line one');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Line one\n',
      );
      await tester.enterText(
        find.byType(TextField),
        'Line one\nLine two\n  \n',
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Line one'), findsOneWidget);
      expect(find.text('Line two'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '買い物');
      final capture = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      capture.value = capture.value.copyWith(
        composing: const TextRange(start: 0, end: 3),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(capture.text, '買い物');
      expect(find.byTooltip('Complete 買い物'), findsNothing);
      capture.value = capture.value.copyWith(composing: TextRange.empty);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Complete 買い物'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Unsent draft');
      await tester.tap(find.text('Original task'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Local edited title',
      );
      final localSelection = tester
          .widget<TextField>(find.widgetWithText(TextField, 'Title'))
          .controller!
          .selection;
      await remote.editNativeFixtureTask(task, {
        'description': 'Arrived automatically',
        // Incoming native text alone may merge. Retain the existing stale
        // editor contract by also changing a guarded nontext detail.
        'schedule': {'dueDate': '2026-10-01'},
      });
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Title'))
            .controller!
            .text,
        'Local edited title',
      );
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Title'))
            .controller!
            .selection,
        localSelection,
      );
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Notes'))
            .controller!
            .text,
        'Original notes',
      );
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('This task’s other details changed.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Title'))
            .controller!
            .text,
        'Local edited title',
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Original task'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Local edited title',
      );
      await tester.tap(find.text('Save changes'));
      await waitForUi(tester, () => find.byType(TaskEditor).evaluate().isEmpty);
      expect(find.text('Local edited title'), findsOneWidget);
      expect(find.text('Arrived automatically'), findsOneWidget);
      expect(capture.text, 'Unsent draft');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await remote.editNativeFixtureTask(task, {
        'description': 'Changed while suspended',
      });
      // Hidden native windows do not schedule frames: resume before pumping.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Changed while suspended'), findsOneWidget);
      expect(capture.text, 'Unsent draft');
      const notes =
          'Bring reusable bags and check the pantry before shopping.\n'
          'Include fruit, vegetables and ingredients for the weekend meals.';
      await tester.tap(find.text('Local edited title'));
      await tester.pumpAndSettle();
      final notesField = find.widgetWithText(TextField, 'Notes');
      await tester.tap(notesField);
      await tester.pumpAndSettle();
      await tester.enterText(notesField, notes);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(notesField).controller!.text, notes);
      await tester.tap(find.text('Save changes'));
      await waitForUi(tester, () => find.byType(TaskEditor).evaluate().isEmpty);
      final preview = tester.widget<Text>(
        find.text(notes.replaceAll('\n', ' ')),
      );
      expect(preview.maxLines, 1);
      expect(preview.overflow, TextOverflow.ellipsis);
      await tester.tap(find.text('Local edited title'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Notes'))
            .controller!
            .text,
        notes,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(390, 740);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await openSettings(tester);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Theme'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('System'), findsWidgets);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await remote.close();
      await root.delete(recursive: true);
    },
  );

  testWidgets(
    'desktop Start retains existing default data after settings reset',
    (tester) async {
      final root = await Directory.systemTemp.createTemp(
        'tandemlog-legacy-default',
      );
      final profile = await Directory('${root.path}/profile').create();
      final legacy = await Directory('${profile.path}/data').create();
      final seed = await openNativeFixtureStore(
        LocalLogFolder(legacy.path),
        '${root.path}/seed',
      );
      final user = const Uuid().v4();
      await seed.command(user, 'user.created', {'name': 'Legacy example'});
      await seed.createNativeFixtureTask(const Uuid().v4(), {
        'title': 'Retained example task',
        'description': '',
        'assignee': user,
      });
      await seed.close();
      final original = <String, List<int>>{};
      await for (final entry in legacy.list()) {
        original[entry.path] = await File(entry.path).readAsBytes();
      }
      Future<void> launch() async {
        await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
        await tester.pumpAndSettle();
      }

      await launch();
      expect(find.text('Start'), findsOneWidget);
      await tester.tap(find.text('Start'));
      await waitForUi(
        tester,
        () => find.text('Legacy example').evaluate().isNotEmpty,
      );
      await tester.tap(find.text('Legacy example'));
      await waitForUi(
        tester,
        () => find.text('Retained example task').evaluate().isNotEmpty,
      );
      expect(await Directory('${profile.path}/shared-data').exists(), isFalse);
      expect(readProfileSettings(tester)['folder'], legacy.path);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await launch();
      expect(find.text('Start'), findsNothing);
      expect(find.text('Retained example task'), findsOneWidget);
      expect(await Directory('${profile.path}/shared-data').exists(), isFalse);
      for (final entry in original.entries) {
        expect(await File(entry.key).readAsBytes(), entry.value);
      }
      final writer = readProfileSettings(tester)['writer'] as String;
      final enrolled = File('${legacy.path}/${unifiedLogName(writer)}');
      expect(original.containsKey(enrolled.path), isFalse);
      final records = await appLogRecords(
        LocalLogFolder(legacy.path),
        unifiedLogName(writer),
      );
      expect(records, hasLength(1));
      expect(records.single.writer, writer);
      expect(records.single.sequence, 1);
      expect(records.single.effects, hasLength(1));
      expect(records.single.effect.kind, 'writer.joined');
      expect(await legacy.list().length, original.length + 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await root.delete(recursive: true);
    },
  );

  testWidgets('missing saved workspace does not silently create a default', (
    tester,
  ) async {
    final root = await Directory.systemTemp.createTemp('tandemlog-missing');
    await seedNativeProfile(root.path, {
      'folder': '${root.path}/absent',
      'user': null,
    });
    await tester.pumpWidget(TandemlogApp(profilePath: root.path));
    await tester.pumpAndSettle();
    expect(find.text('Start'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(await Directory('${root.path}/shared-data').exists(), isFalse);
    expect(readProfileSettings(tester)['folder'], '${root.path}/absent');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await root.delete(recursive: true);
  });

  testWidgets(
    'Android Start keeps picker and cancel creates no private workspace',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('tandemlog-picker');
      final actions = TestFolders(android: true);
      await tester.pumpWidget(
        TandemlogApp(profilePath: root.path, folderActions: actions),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      expect(actions.picks, 1);
      expect(await Directory('${root.path}/shared-data').exists(), isFalse);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await root.delete(recursive: true);
    },
  );
  testWidgets('Shift+Enter reveals caret before any further input', (
    tester,
  ) async {
    final root = await Directory.systemTemp.createTemp('capture-scroll-');
    final folder = await Directory('${root.path}/shared').create();
    final profile = await Directory('${root.path}/profile').create();
    final user = const Uuid().v4();
    final store = await openNativeFixtureStore(
      LocalLogFolder(folder.path),
      '${root.path}/writer',
    );
    await store.command(user, 'user.created', {'name': 'Test user'});
    await store.close();
    await seedNativeProfile(profile.path, {
      'folder': folder.path,
      'user': user,
    });
    await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
    await tester.pumpAndSettle();
    await openCaptureForTest(tester);
    final field = find.byType(TextField);
    final controller = tester.widget<TextField>(field).controller!;
    final editable = tester.state<EditableTextState>(find.byType(EditableText));
    Future<void> newline() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
    }

    void expectVisible() {
      final render = editable.renderEditable;
      final caret = render.getLocalRectForCaret(controller.selection.extent);
      expect(caret.top, greaterThanOrEqualTo(-1));
      expect(caret.bottom, lessThanOrEqualTo(render.size.height + 1));
    }

    for (final scale in [1.0, 2.0]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpAndSettle();
      await tester.enterText(field, 'One\nTwo\nThree\nFour');
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await newline();
        expectVisible();
      }
      // Multiline paste, then replace a middle selection rather than append.
      await Clipboard.setData(
        const ClipboardData(text: 'One\nTwo\nThree\nFour\nFive\nSix'),
      );
      controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: controller.text.length,
      );
      await editable.pasteText(SelectionChangedCause.keyboard);
      await tester.pumpAndSettle();
      expectVisible();
      controller.selection = const TextSelection(
        baseOffset: 8,
        extentOffset: 13,
      );
      await newline();
      expect(controller.text, 'One\nTwo\n\n\nFour\nFive\nSix');
      expect(controller.selection, const TextSelection.collapsed(offset: 9));
      expectVisible();
      // Composition must not be replaced by the desktop shortcut.
      controller.value = controller.value.copyWith(
        composing: const TextRange(start: 0, end: 3),
      );
      final composingValue = controller.value;
      await newline();
      expect(controller.value, composingValue);
      controller.value = controller.value.copyWith(composing: TextRange.empty);
    }
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await root.delete(recursive: true);
  });
  testWidgets('compact filters compose reopen reset and keep identity separate', (
    tester,
  ) async {
    final root = await Directory.systemTemp.createTemp('compact-filter-');
    final folder = await Directory('${root.path}/shared').create();
    final profile = await Directory('${root.path}/profile').create();
    final writer = await openNativeFixtureStore(
      LocalLogFolder(folder.path),
      '${root.path}/writer',
    );
    final user = const Uuid().v4(), other = const Uuid().v4();
    const activeName = 'Alexandria Example Household Member';
    await writer.command(user, 'user.created', {'name': activeName});
    await writer.command(other, 'user.created', {'name': 'Sam Example'});
    Future<void> add(
      String title,
      String assignee, {
      bool future = false,
      bool done = false,
      String tag = 'Home',
    }) async {
      final id = const Uuid().v4();
      await writer.createNativeFixtureTask(id, {
        'title': title,
        'description': '',
        'assignee': assignee,
        'schedule': future ? {'startDate': '2099-01-01'} : {},
      });
      await writer.edit(id, {}, tags: [tag], observedTagRefs: {});
      if (done) {
        await writer.command(id, 'task.completed', {
          'completedInstant': '2026-10-12T12:00:00.000000Z',
        });
      }
    }

    await add('Ready household task', user);
    await add('Future household task', user, future: true);
    await add('Other household task', other);
    await add('Completed household task', other, done: true);
    await add('Different tag task', user, tag: 'home');
    await seedNativeProfile(profile.path, {
      'folder': folder.path,
      'user': user,
    });
    await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
    await tester.pumpAndSettle();
    await openCaptureForTest(tester);
    final capture = find.widgetWithText(TextField, 'What needs doing?');
    const draft = TextEditingValue(
      text: 'Retain this draft',
      selection: TextSelection(baseOffset: 3, extentOffset: 9),
      composing: TextRange(start: 3, end: 9),
    );
    tester.widget<TextField>(capture).controller!.value = draft;
    await openFilters(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<RadioGroup<bool>>(
            find.ancestor(
              of: find.text('Everyone'),
              matching: find.byType(RadioGroup<bool>),
            ),
          )
          .groupValue,
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<RadioGroup<bool>>(
            find.ancestor(
              of: find.text('Everyone'),
              matching: find.byType(RadioGroup<bool>),
            ),
          )
          .groupValue,
      isFalse,
    );
    await chooseFilter(tester, 'Everyone');
    await chooseFilter(tester, 'Show upcoming');
    await chooseFilter(tester, '#Home');
    await chooseFilter(tester, 'Completed');
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    expect(find.text('Completed household task'), findsOneWidget);
    expect(find.text('Different tag task'), findsNothing);
    expect(find.byTooltip('Active user: $activeName'), findsOneWidget);
    final badge = find.descendant(
      of: find.byKey(const ValueKey('task-filter')),
      matching: find.byType(Badge),
    );
    expect(tester.widget<Badge>(badge).isLabelVisible, isTrue);
    await openFilters(tester);
    expect(
      tester
          .widget<RadioGroup<bool>>(
            find.ancestor(
              of: find.text('Everyone'),
              matching: find.byType(RadioGroup<bool>),
            ),
          )
          .groupValue,
      isTrue,
    );
    expect(
      tester
          .widget<RadioGroup<bool>>(
            find.ancestor(
              of: find.text('Completed'),
              matching: find.byType(RadioGroup<bool>),
            ),
          )
          .groupValue,
      isTrue,
    );
    expect(find.byKey(const ValueKey('selected-tag-Home')), findsOneWidget);
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Show upcoming'),
          )
          .value,
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.widget<Badge>(badge).isLabelVisible, isTrue);
    await tester.tap(find.byKey(const ValueKey('identity-menu')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CheckedPopupMenuItem<String>>(
            find.ancestor(
              of: find.text(activeName),
              matching: find.byType(CheckedPopupMenuItem<String>),
            ),
          )
          .checked,
      isTrue,
    );
    await tester.tap(
      find.ancestor(
        of: find.text('Sam Example').last,
        matching: find.byType(CheckedPopupMenuItem<String>),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Active user: Sam Example'), findsOneWidget);
    expect(find.text('Completed household task'), findsOneWidget);
    await openFilters(tester);
    expect(
      tester
          .widget<RadioGroup<bool>>(
            find.ancestor(
              of: find.text('Everyone'),
              matching: find.byType(RadioGroup<bool>),
            ),
          )
          .groupValue,
      isTrue,
    );
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<RadioGroup<bool>>(
            find.ancestor(
              of: find.text('Active user'),
              matching: find.byType(RadioGroup<bool>),
            ),
          )
          .groupValue,
      isFalse,
    );
    expect(find.byType(InputChip), findsNothing);
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Show upcoming'),
          )
          .value,
      isFalse,
    );
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Active user: Sam Example'), findsOneWidget);
    expect(find.text('Other household task'), findsOneWidget);
    expect(find.text('Ready household task'), findsNothing);
    // Native IMEs may end composition when focus moves into a dialog/menu.
    // The app must retain text/selection, without reviving a stale IME session.
    final retained = tester.widget<TextField>(capture).controller!.value;
    expect(retained.text, draft.text);
    expect(retained.selection, draft.selection);
    expect(retained.composing, anyOf(draft.composing, TextRange.empty));
    expect(tester.widget<Badge>(badge).isLabelVisible, isFalse);
    await openSettings(tester);
    expect(find.text('Settings'), findsOneWidget);
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Active user: Sam Example'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await writer.close();
    await root.delete(recursive: true);
  });
  testWidgets('bounded tag search and responsive task metadata remain readable', (
    tester,
  ) async {
    final root = await Directory.systemTemp.createTemp('tag-picker-rows-');
    final folder = await Directory('${root.path}/shared').create();
    final profile = await Directory('${root.path}/profile').create();
    final writer = await openNativeFixtureStore(
      LocalLogFolder(folder.path),
      '${root.path}/writer',
    );
    final user = const Uuid().v4(), other = const Uuid().v4();
    await writer.command(user, 'user.created', {'name': 'Alex Example'});
    await writer.command(other, 'user.created', {'name': 'Sam Example'});
    final ids = <String, String>{};
    Future<void> add(
      String title, {
      String? assigned,
      List<String> tags = const [],
      Map<String, dynamic> schedule = const {},
      String description = '',
    }) async {
      final id = ids[title] = const Uuid().v4();
      await writer.createNativeFixtureTask(id, {
        'title': title,
        'description': description,
        'assignee': assigned ?? user,
        'schedule': schedule,
      });
      if (tags.isNotEmpty) {
        await writer.edit(id, {}, tags: tags, observedTagRefs: {});
      }
    }

    const targetTag =
        'UniqueX099/VeryLongOrdinaryTagForNarrowAccessibilityInspection';
    await add(
      'Review supplies',
      tags: ['Home'],
      schedule: {'dueDate': '2030-04-23'},
    );
    const longTitle =
        'Read the complete notes for next month’s shared household planning and prepare a checklist for the weekend';
    await add(
      longTitle,
      tags: ['Planning'],
      schedule: {
        'dueDate': '2030-04-23',
        'dueTime': '17:30',
        'startDate': '2020-01-01',
        'timeZone': 'America/Argentina/Buenos_Aires',
      },
    );
    await add('A task without metadata');
    await add(
      'Bring the reference notes',
      tags: ['home'],
      description: 'Bring the current notes\nand checklist.',
    );
    await add('Search result target', tags: [targetTag]);
    await add(
      'Other user tag inventory',
      assigned: other,
      tags: List.generate(
        100,
        (i) =>
            'Planning/LongOrdinaryTagForSearchAndAccessibility${i.toString().padLeft(3, '0')}',
      ),
    );
    await seedNativeProfile(profile.path, {
      'folder': folder.path,
      'user': user,
    });
    await tester.pumpWidget(
      TandemlogApp(
        profilePath: profile.path,
        timeSourceFactory: (onChanged) =>
            ViewTimeSource(onChanged: onChanged, loadZone: () async => 'UTC'),
      ),
    );
    await tester.pumpAndSettle();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 820);
    await tester.pumpAndSettle();
    final shortTitle = find.byKey(
      ValueKey('task-title-${ids['Review supplies']}'),
    );
    final shortMeta = find.byKey(
      ValueKey('task-metadata-${ids['Review supplies']}'),
    );
    expect(tester.widget<Text>(shortMeta).data, '#Home');
    expect(tester.getRect(shortMeta).top, tester.getRect(shortTitle).top);
    expect(
      tester.getRect(shortMeta).left - tester.getRect(shortTitle).right,
      closeTo(12, 1),
    );
    final deadline = tester.widget<Text>(
      find.byKey(ValueKey('task-metadata-${ids[longTitle]}')),
    );
    expect(deadline.data, contains('Due 20:30'));
    expect(deadline.data, isNot(contains('2030-04-23')));
    expect(deadline.data, isNot(contains('2020-01-01')));
    expect(deadline.data, isNot(contains('Start')));
    expect(deadline.data, isNot(contains('America/')));
    expect(deadline.maxLines, isNull);
    expect(
      tester
          .widget<Text>(find.byKey(ValueKey('task-title-${ids[longTitle]}')))
          .maxLines,
      isNull,
    );
    expect(
      find.byKey(ValueKey('task-metadata-${ids['A task without metadata']}')),
      findsNothing,
    );
    expect(
      tester
          .widget<ListTile>(
            find.ancestor(
              of: find.text('A task without metadata'),
              matching: find.byType(ListTile),
            ),
          )
          .subtitle,
      isNull,
    );
    expect(
      tester
          .widget<Text>(find.text('Bring the current notes and checklist.'))
          .maxLines,
      1,
    );
    await openFilters(tester);
    final search = find.byKey(const ValueKey('tag-search'));
    await tester.ensureVisible(search);
    await tester.pumpAndSettle();
    await tester.tap(search);
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const ValueKey('tag-results'))).height,
      lessThanOrEqualTo(200),
    );
    expect(
      find
          .byWidgetPredicate(
            (widget) =>
                widget is ListTile &&
                widget.key is ValueKey<String> &&
                ((widget.key as ValueKey<String>).value).startsWith(
                  'tag-option-',
                ),
          )
          .evaluate()
          .length,
      lessThan(30),
    );
    await tester.enterText(search, 'does-not-exist');
    await tester.pumpAndSettle();
    expect(find.text('No matching tags'), findsOneWidget);
    await tester.enterText(search, 'home');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tag-option-Home')), findsOneWidget);
    expect(find.byKey(const ValueKey('tag-option-home')), findsOneWidget);
    await tester.enterText(search, 'uniquex099');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tag-option-$targetTag')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('selected-tag-$targetTag')),
      findsOneWidget,
    );
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    expect(find.text('Search result target'), findsOneWidget);
    expect(find.text('Review supplies'), findsNothing);
    await openFilters(tester);
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    expect(
      find.byKey(const ValueKey('selected-tag-$targetTag')),
      findsOneWidget,
    );
    await chooseFilter(tester, 'All tags');
    expect(find.byType(InputChip), findsNothing);
    await tester.enterText(search, 'home');
    await tester.pumpAndSettle();
    // Below-first suggestions are an overlay: dismiss them before using the
    // underlying footer, as selection/Escape/Tab/collapse do in normal use.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Reset').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    for (final scale in [1.0, 2.0]) {
      tester.view.physicalSize = const Size(390, 820);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpAndSettle();
      // Same-day timed rows precede this date-only row. At enlarged text the
      // long timed title may push it beyond the lazy viewport's built range.
      await tester.scrollUntilVisible(
        shortTitle,
        200,
        scrollable: taskScrollable(),
      );
      await tester.ensureVisible(shortTitle);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(shortMeta).top,
        scale == 1
            ? tester.getRect(shortTitle).top
            : greaterThanOrEqualTo(tester.getRect(shortTitle).bottom),
      );
      final checkbox = find.byType(Checkbox).first;
      expect(tester.getSize(checkbox).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(checkbox).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    }
    await openFilters(tester);
    await tester.ensureVisible(search);
    await tester.pumpAndSettle();
    await tester.tap(search);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tag-results')), findsOneWidget);
    // The keyboard may appear after opening; no typing or scrolling is needed
    // to update the overlay's bounds or hide a now-offscreen anchor.
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    final movedPopup = find.byKey(const ValueKey('tag-results'));
    if (movedPopup.evaluate().isNotEmpty) {
      expect(tester.getRect(movedPopup).bottom, lessThanOrEqualTo(540));
    }
    await tester.ensureVisible(search);
    await tester.pumpAndSettle();
    await tester.tap(search);
    await tester.pumpAndSettle();
    final insetDialogRect = tester.getRect(find.byType(AlertDialog));
    for (final query in ['home', 'does-not-exist', '']) {
      await tester.enterText(search, query);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(AlertDialog)), insetDialogRect);
      final popup = tester.getRect(find.byKey(const ValueKey('tag-results')));
      expect(popup.top, greaterThanOrEqualTo(0));
      expect(popup.bottom, lessThanOrEqualTo(540));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tag-results')), findsNothing);
    expect(find.byType(AlertDialog), findsOneWidget);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await writer.close();
    await root.delete(recursive: true);
  });
  testWidgets('header controls stay fixed between open and completed tabs', (
    tester,
  ) async {
    final setup = Stopwatch()..start();
    final root = await Directory.systemTemp.createTemp('header-layout-');
    TaskStore? store;
    dynamic host;
    dynamic connection;
    // Leave time for app shutdown before the integration binding's three-minute
    // deadline. Each UI wait uses the remaining body budget, never the SDK's
    // default ten-minute settle timeout.
    Duration bodyRemaining() {
      final remaining = const Duration(seconds: 135) - setup.elapsed;
      if (remaining <= Duration.zero) {
        throw TestFailure('Header layout body exceeded its reserved budget.');
      }
      return remaining;
    }

    Future<void> settleHeader() async {
      final remaining = bodyRemaining();
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        remaining < const Duration(seconds: 20)
            ? remaining
            : const Duration(seconds: 20),
      );
    }

    Future<void> readyHeader(bool Function() ready) async {
      while (!ready()) {
        bodyRemaining();
        await tester.pump(const Duration(milliseconds: 100));
      }
      await settleHeader();
    }

    Future<void> openHeaderCapture() async {
      final capture = find.widgetWithText(TextField, 'What needs doing?');
      if (capture.evaluate().isNotEmpty) return;
      final action = find.byKey(const ValueKey('open-capture'));
      await readyHeader(() => _inputModeActionEnabled(tester, action));
      await tester.ensureVisible(action);
      await tester.tap(action);
      await readyHeader(() => capture.evaluate().isNotEmpty);
    }

    Future<void> chooseHeaderFilter(String label) async {
      final button = find.byKey(const ValueKey('task-filter'));
      if (button.evaluate().isEmpty) {
        tester.state<ScrollableState>(taskScrollable()).position.jumpTo(0);
        await settleHeader();
      }
      await tester.ensureVisible(button);
      await settleHeader();
      await tester.tap(button);
      await settleHeader();
      final choice = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(label),
      );
      await tester.ensureVisible(choice);
      await settleHeader();
      await tester.tap(choice);
      await settleHeader();
      await tester.tap(find.text('Done').last);
      await settleHeader();
    }

    try {
      final folder = await Directory('${root.path}/shared').create();
      final profile = await Directory('${root.path}/profile').create();
      final user = const Uuid().v4();
      store = await openNativeFixtureStore(
        LocalLogFolder(folder.path),
        '${root.path}/writer',
      );
      await store.command(user, 'user.created', {
        'name': 'Alexandria Example Household Member',
      });
      final ids = List.generate(1001, (_) => const Uuid().v4());
      // Keep the full badge boundary in one bounded production capture action,
      // avoiding repeated native replay of an increasingly large fixture.
      final result = await store.createTasks({
        for (var i = 0; i < ids.length; i++) ids[i]: 'Example task $i',
      }, user);
      expect(result.error, isNull);
      expect(result.committedIds.toSet(), ids.toSet());
      expect(result.remainingIds, isEmpty);
      debugPrint('HEADER_CAPTURE_TASKS=1001 MS=${setup.elapsedMilliseconds}');
      await store.command(ids.first, 'task.completed', {
        'completedInstant': '2026-10-12T12:00:00.000000Z',
      });
      final tasks = store.rows.where((row) => row['kind'] == 'task').toList();
      expect(tasks, hasLength(1001));
      expect(tasks.where((row) => row['completed'] == true), hasLength(1));
      expect(tasks.where((row) => row['completed'] != true), hasLength(1000));
      debugPrint('HEADER_COMPLETION_READY MS=${setup.elapsedMilliseconds}');
      await store.close();
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': user,
      });
      debugPrint('HEADER_PROFILE_READY MS=${setup.elapsedMilliseconds}');
      bodyRemaining();
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      host = tester.state(find.byType(TasksPage)) as dynamic;
      await settleHeader();
      debugPrint('HEADER_UI_READY MS=${setup.elapsedMilliseconds}');
      for (final sample in [
        (1000, 1.0),
        (390, 1.0),
        (320, 1.0),
        (350, 2.0),
        (390, 2.0),
        (390, 2.5),
      ]) {
        debugPrint(
          'HEADER_VIEWPORT=${sample.$1}/${sample.$2} MS=${setup.elapsedMilliseconds}',
        );
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(sample.$1.toDouble(), 820);
        tester.platformDispatcher.textScaleFactorTestValue = sample.$2;
        await settleHeader();
        final userBefore = tester.getRect(
          find.byKey(const ValueKey('identity-menu')),
        );
        final filterBefore = tester.getRect(
          find.byKey(const ValueKey('task-filter')),
        );
        final headerBefore = tester.getRect(
          find.byKey(const ValueKey('task-header')),
        );
        await openHeaderCapture();
        final captureBefore = tester.getRect(
          find.widgetWithText(TextField, 'What needs doing?'),
        );
        expect(find.text('Everyone'), findsNothing);
        expect(find.text('Show upcoming'), findsNothing);
        expect(
          find.descendant(
            of: find.byType(TaskToolbar),
            matching: find.byType(SegmentedButton<bool>),
          ),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('section-menu')), findsOneWidget);
        expect(find.byType(SegmentedButton<bool>), findsNothing);
        await chooseHeaderFilter('Completed');
        expect(
          tester.getRect(find.byKey(const ValueKey('identity-menu'))),
          userBefore,
        );
        expect(
          tester.getRect(find.byKey(const ValueKey('task-filter'))),
          filterBefore,
        );
        expect(
          tester.getRect(find.byKey(const ValueKey('task-header'))),
          headerBefore,
        );
        expect(tester.takeException(), isNull);
        await chooseHeaderFilter('Open');
        expect(
          tester.getRect(find.widgetWithText(TextField, 'What needs doing?')),
          captureBefore,
        );
        expect(
          tester.getRect(find.byKey(const ValueKey('task-filter'))),
          filterBefore,
        );
        expect(tester.takeException(), isNull);
      }
    } finally {
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      // Capture the actual connection: the profile getter also rejects a
      // poisoned profile, which would not prove its resources were released.
      try {
        if (host != null) {
          await (host.starting as Future<void>?)?.timeout(
            const Duration(seconds: 10),
          );
          connection = host.profileDatabase?.database;
        }
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
      }
      expect(
        host == null || connection != null,
        isTrue,
        reason: 'Header app connection was unavailable; fixture retained.',
      );
      final cleanup = Stopwatch()..start();
      var closed = connection == null;
      while (!closed && cleanup.elapsed < const Duration(seconds: 20)) {
        try {
          connection.select('SELECT 1');
          await tester.pump(const Duration(milliseconds: 100));
        } on StateError catch (error) {
          if (error.message != 'This database has already been closed') rethrow;
          closed = true;
        }
      }
      expect(closed, isTrue, reason: 'Header app profile did not close.');
      await store?.close();
      await root.delete(recursive: true);
    }
  });
  testWidgets(
    'dates, zones, tags and order with historical v3 recurrence compatibility',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('parity-ui-');
      final folder = await Directory('${root.path}/shared').create();
      final profile = await Directory('${root.path}/profile').create();
      final user = const Uuid().v4(), task = const Uuid().v4();
      final remote = await openNativeFixtureStore(
        LocalLogFolder(folder.path),
        '${root.path}/reader',
      );
      await remote.command(user, 'user.created', {'name': 'Example user'});
      await remote.createHistoricalRecurrenceFixtureTask(task, {
        'title': 'Monthly review',
        'description': 'Keep the original notes.',
        'assignee': user,
        'tags': ['original'],
        'schedule': {
          'startDate': '2026-01-29',
          'scheduledDate': '2026-01-30',
          'dueDate': '2026-01-31',
          'startTime': null,
          'timeZone': null,
          'recurrence': 'every month',
        },
      });
      await remote.createNativeFixtureTask(const Uuid().v4(), {
        'title': 'Second task',
        'description': '',
        'assignee': user,
        'schedule': {'scheduledDate': '2026-01-30', 'scheduledTime': '08:00'},
      });
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': user,
      });
      await tester.pumpWidget(
        TandemlogApp(
          profilePath: profile.path,
          timeSourceFactory: (onChanged) => ViewTimeSource(
            onChanged: onChanged,
            now: () => DateTime.utc(2026, 3, 1),
            loadZone: () async => 'UTC',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Monthly review'));
      await tester.pumpAndSettle();
      Future<void> fill(String label, String value) async {
        final field = label == 'This occurrence time'
            ? find.byKey(const ValueKey('scheduledTime'))
            : label == 'Start time'
            ? find.byKey(const ValueKey('startTime'))
            : label == 'Due time'
            ? find.byKey(const ValueKey('dueTime'))
            : label == 'Tags'
            ? find.byKey(const ValueKey('tags'))
            : find.widgetWithText(TextField, label);
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.tap(field);
        await tester.pumpAndSettle();
        await tester.enterText(field, value);
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(field).controller!.text, value);
      }

      await fill('Start date', '2026-02-01');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.byType(TaskEditor), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Start date'))
            .controller!
            .text,
        '2026-02-01',
      );
      await remote.refresh();
      expect(
        (remote.rows.firstWhere((r) => r['id'] == task)['schedule']
            as Map)['startDate'],
        '2026-01-29',
      );
      await fill('Start date', '2026-01-29');
      await fill('Start time', '09:30');
      await fill('This occurrence time', '08:00');
      await fill('Due time', '17:00');
      await fill('Time zone', 'UTC');
      // Replacing the original set now removes its chip explicitly; typing in
      // the shared query adds tags without silently replacing selected values.
      final clearTags = find.byTooltip('Clear Tags');
      await tester.ensureVisible(clearTags);
      await tester.tap(clearTags);
      await tester.pumpAndSettle();
      await fill('Tags', '#home #weekly');
      await tester.tap(find.text('Save changes'));
      await waitForUi(tester, () => find.byType(TaskEditor).evaluate().isEmpty);
      expect(
        find.byType(AlertDialog),
        findsNothing,
        reason: tester
            .widgetList<Text>(
              find.descendant(
                of: find.byType(AlertDialog),
                matching: find.byType(Text),
              ),
            )
            .map((w) => w.data)
            .join(' | '),
      );
      await remote.refresh();
      var state = remote.rows.firstWhere((r) => r['id'] == task);
      expect(state['tags'], unorderedEquals(['home', 'weekly']));
      expect((state['schedule'] as Map)['timeZone'], 'UTC');
      expect((state['schedule'] as Map)['dueTime'], '17:00');
      expect((state['schedule'] as Map)['scheduledTime'], '08:00');
      expect(find.textContaining('Start 09:30'), findsNothing);
      expect(find.textContaining('09:30 UTC'), findsNothing);
      expect(find.byTooltip('Task actions'), findsNothing);
      final reorder = find
          .descendant(
            of: find.byKey(ValueKey('task-row-$task')),
            matching: find.byType(Semantics),
          )
          .evaluate()
          .map((element) => element.widget as Semantics)
          .firstWhere(
            (widget) =>
                widget.properties.customSemanticsActions?.keys.any(
                  (action) => action.label == 'Move down',
                ) ??
                false,
          );
      await captureNativeFixtureUi(tester, 'mixed-order-before');
      reorder.properties.customSemanticsActions!.entries
          .firstWhere((entry) => entry.key.label == 'Move down')
          .value();
      try {
        await waitForUi(
          tester,
          () =>
              tester.getTopLeft(find.text('Second task')).dy <
              tester.getTopLeft(find.text('Monthly review')).dy,
        );
      } catch (_) {
        await remote.refresh();
        debugPrint('TANDEMLOG_PARITY_ORDER_ROWS=${jsonEncode(remote.rows)}');
        debugPrint(
          'TANDEMLOG_PARITY_ORDER_MOVES=${jsonEncode(remote.unified!.snapshot.tasks.where((event) => event.type == 'task.moved').map((event) => event.canonicalRaw).toList())}',
        );
        debugPrint(
          'TANDEMLOG_PARITY_ORDER_UI=${jsonEncode(tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).toList())}',
        );
        rethrow;
      }
      expect(
        tester.getTopLeft(find.text('Second task')).dy,
        lessThan(tester.getTopLeft(find.text('Monthly review')).dy),
      );
      await captureNativeFixtureUi(tester, 'mixed-order-after');
      await tester.tap(find.byTooltip('Complete Monthly review'));
      await tester.pumpAndSettle();
      await remote.refresh();
      final occurrences = remote.rows
          .where((r) => r['title'] == 'Monthly review')
          .toList();
      expect(occurrences.length, 2);
      final successor = occurrences.singleWhere((r) => r['id'] != task);
      expect((successor['schedule'] as Map)['dueDate'], '2026-02-28');
      expect((successor['schedule'] as Map)['scheduledDate'], isNull);
      expect((successor['schedule'] as Map)['timeZone'], 'UTC');
      expect(
        tester.getTopLeft(find.text('Second task')).dy,
        lessThan(tester.getTopLeft(find.text('Monthly review')).dy),
      );
      ScaffoldMessenger.of(
        tester.element(find.byType(Scaffold)),
      ).clearSnackBars();
      await tester.pumpAndSettle();
      await filterChoice(tester, 'Completed');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Reopen Monthly review'));
      await tester.pumpAndSettle();
      await remote.refresh();
      expect(
        remote.rows.where((r) => r['title'] == 'Monthly review').length,
        2,
      );
      expect(
        remote.rows
            .where((r) => r['title'] == 'Monthly review')
            .every((r) => r['completed'] == false),
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await remote.close();
      await root.delete(recursive: true);
    },
  );
  testWidgets('future event clock warns without blocking capture', (
    tester,
  ) async {
    final root = await Directory.systemTemp.createTemp('clock-warning-ui-');
    final folder = await Directory('${root.path}/shared').create();
    final profile = await Directory('${root.path}/profile').create();
    final user = const Uuid().v4();
    final remote = await openNativeFixtureStore(
      LocalLogFolder(folder.path),
      '${root.path}/remote',
      now: () => DateTime.now().add(const Duration(minutes: 10)),
    );
    await remote.command(user, 'user.created', {'name': 'Example user'});
    await seedNativeProfile(profile.path, {
      'folder': folder.path,
      'user': user,
    });
    await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
    await tester.pumpAndSettle();
    expect(find.textContaining('ahead of this device'), findsOneWidget);
    await openCaptureForTest(tester);
    final field = find.widgetWithText(TextField, 'What needs doing?');
    expect(tester.widget<TextField>(field).enabled, isTrue);
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.enterText(field, 'Capture remains available');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Capture remains available'), findsOneWidget);
    expect(find.textContaining('ahead of this device'), findsOneWidget);
    await remote.refresh();
    expect(remote.rows.where((r) => r['kind'] == 'task').length, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await remote.close();
    await root.delete(recursive: true);
  });
  testWidgets(
    'native tag filters preserve drafts and selected block drag scrolls offscreen',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('tag-scroll-');
      final folder = await Directory('${root.path}/shared').create();
      final profile = await Directory('${root.path}/profile').create();
      final writer = await openNativeFixtureStore(
        LocalLogFolder(folder.path),
        '${root.path}/writer',
      );
      final user = const Uuid().v4(), other = const Uuid().v4();
      await writer.command(user, 'user.created', {'name': 'Example'});
      await writer.command(other, 'user.created', {'name': 'Other'});
      final ids = <String>[];
      for (var i = 0; i < 35; i++) {
        final id = const Uuid().v4();
        ids.add(id);
        await writer.createNativeFixtureTask(id, {
          'title': 'Task $i',
          'description': '',
          'assignee': i == 1 ? other : user,
          'schedule': i == 2 ? {'startDate': '2099-11-01'} : {},
        });
        await writer.edit(
          id,
          {},
          tags: [i == 3 ? 'OtherTag' : 'Home'],
          observedTagRefs: {},
        );
      }
      await writer.command(ids[4], 'task.completed', {
        'completedInstant': '2026-10-12T12:00:00.000000Z',
      });
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': user,
      });
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      await tester.pumpAndSettle();
      await openCaptureForTest(tester);
      final capture = find.widgetWithText(TextField, 'What needs doing?');
      await tester.enterText(capture, 'Keep this draft');
      await filterChoice(tester, '#Home');
      await tester.pumpAndSettle();
      expect(find.text('Task 3'), findsNothing);
      expect(find.text('Task 1'), findsNothing);
      expect(find.text('Task 2'), findsNothing);
      await filterChoice(tester, 'Everyone');
      await tester.pumpAndSettle();
      expect(find.text('Task 1'), findsOneWidget);
      await filterChoice(tester, 'Show upcoming');
      await tester.pumpAndSettle();
      expect(find.text('Task 2'), findsOneWidget);
      await filterChoice(tester, 'Completed');
      await tester.pumpAndSettle();
      expect(find.text('Task 4'), findsOneWidget);
      await filterChoice(tester, 'Open');
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(capture).controller!.text,
        'Keep this draft',
      );
      await filterChoice(tester, 'All tags');
      await tester.pumpAndSettle();
      expect(find.text('Task 3'), findsOneWidget);
      await filterChoice(tester, '#Home');
      await tester.pumpAndSettle();

      for (final id in ids.take(2)) {
        await selectTask(tester, id);
      }
      // Selecting another row may scroll the lazy list past the first handle.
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
      final handle = find.descendant(
        of: find.byKey(ValueKey('task-drop-${ids[0]}')),
        matching: find.byType(Draggable<String>),
      );
      await tester.ensureVisible(handle);
      await tester.pumpAndSettle();
      final beforeCancel = writer.taskSnapshot;
      final cancelGesture = await tester.startGesture(tester.getCenter(handle));
      await cancelGesture.moveBy(const Offset(-20, 0));
      await tester.pump();
      final peer = tester.getRect(find.byKey(ValueKey('task-drop-${ids[5]}')));
      await cancelGesture.moveTo(peer.center);
      await tester.pump();
      await cancelGesture.cancel();
      await tester.pumpAndSettle();
      await writer.refresh();
      expect(writer.taskSnapshot, beforeCancel);
      final gesture = await tester.startGesture(tester.getCenter(handle));
      // Touch users may hold before moving; a tooltip must not win the gesture.
      await tester.pump(const Duration(milliseconds: 700));
      expect(
        find.text('Drag to reorder within this date and time'),
        findsNothing,
      );
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump();
      final list = find.byType(CustomScrollView).first;
      final viewport = tester.getRect(list);
      expect(find.byKey(ValueKey('task-drop-${ids.last}')), findsNothing);
      await gesture.moveTo(Offset(viewport.center.dx, viewport.bottom - 12));
      for (var i = 0; i < 250; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final last = find.byKey(ValueKey('task-drop-${ids.last}'));
      expect(
        tester.getRect(last).bottom,
        lessThanOrEqualTo(viewport.bottom + 1),
      );
      await gesture.up();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await writer.refresh();
      expect(
        writer.rows.where((row) => row['kind'] == 'task').last['id'],
        ids[1],
      );
      expect(
        writer.rows
            .where((row) => row['kind'] == 'task')
            .map((row) => row['id'])
            .toList(),
        [...ids.skip(2), ...ids.take(2)],
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Badge>(
              find.descendant(
                of: find.byKey(const ValueKey('task-filter')),
                matching: find.byType(Badge),
              ),
            )
            .isLabelVisible,
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await writer.close();
      await root.delete(recursive: true);
    },
  );
  testWidgets('native drag preserves hidden order and rejects other time buckets', (
    tester,
  ) async {
    final root = await Directory.systemTemp.createTemp('drag-order-');
    final folder = await Directory('${root.path}/shared').create();
    final profile = await Directory('${root.path}/profile').create();
    final writer = await openNativeFixtureStore(
      LocalLogFolder(folder.path),
      '${root.path}/writer',
    );
    final user = const Uuid().v4(), other = const Uuid().v4();
    await writer.command(user, 'user.created', {'name': 'Example'});
    await writer.command(other, 'user.created', {'name': 'Other'});
    final ids = <String, String>{};
    Future<void> add(
      String title, {
      String? assignee,
      Map<String, dynamic> schedule = const {},
    }) async {
      final id = ids[title] = const Uuid().v4();
      await writer.createNativeFixtureTask(id, {
        'title': title,
        'description': '',
        'assignee': assignee ?? user,
        'schedule': schedule,
      });
    }

    await add('First');
    await add('Hidden assignee', assignee: other);
    await add('Second');
    await add('Hidden future', schedule: {'startDate': '2026-11-01'});
    await add('Third');
    await add('Dated', schedule: {'dueDate': '2026-10-02', 'dueMinDays': 1});
    await add(
      'Dated peer',
      schedule: {'scheduledDate': '2026-10-02', 'dueMinDays': 1},
    );
    await add(
      'Different time',
      schedule: {'dueDate': '2026-10-02', 'dueTime': '10:00'},
    );
    final originalCanonical = {
      await for (final entry in folder.list())
        if (entry is File) entry.path: await entry.readAsBytes(),
    };
    await seedNativeProfile(profile.path, {
      'folder': folder.path,
      'user': user,
    });
    var viewNow = DateTime.utc(2026, 10, 1);
    late ViewTimeSource source;
    await tester.pumpWidget(
      TandemlogApp(
        profilePath: profile.path,
        timeSourceFactory: (onChanged) => source = ViewTimeSource(
          onChanged: onChanged,
          loadZone: () async => 'UTC',
          now: () => viewNow,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await writer.refresh();
    final migratedSchedule =
        writer.rows.firstWhere(
              (row) => row['id'] == ids['Dated peer'],
            )['schedule']
            as Map;
    expect(migratedSchedule['dueDate'], '2026-10-02');
    expect(migratedSchedule['scheduledDate'], isNull);
    expect(migratedSchedule['scheduledTime'], isNull);
    expect(migratedSchedule['dueMinDays'], 1);
    for (final entry in originalCanonical.entries) {
      expect(
        await File(entry.key).readAsBytes(),
        entry.value,
        reason: 'Occurrence conversion must append without rewriting history.',
      );
    }
    Finder target(String title) =>
        find.byKey(ValueKey('task-drop-${ids[title]}'));
    Finder handle(String title) => find.descendant(
      of: target(title),
      matching: find.byType(Draggable<String>),
    );
    Future<void> drag(
      String from,
      String to, {
      bool after = true,
      bool invalidate = false,
      bool advanceClock = false,
      bool invalidSelection = false,
    }) async {
      await tester.ensureVisible(handle(from));
      await tester.pumpAndSettle();
      final start = tester.getCenter(handle(from));
      final rect = tester.getRect(target(to));
      final point = Offset(
        rect.center.dx,
        after ? rect.bottom - 8 : rect.top + 8,
      );
      final gesture = await tester.startGesture(start);
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump();
      await gesture.moveTo(point);
      await tester.pump();
      if (invalidate) {
        source.onChanged();
        await tester.pump();
      }
      if (invalidate || invalidSelection || to == 'Different time') {
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                widget.properties.label ==
                    'Cannot reorder here: different group, date or time, or the list changed.',
          ),
          findsOneWidget,
        );
      }
      if (advanceClock) viewNow = viewNow.add(const Duration(days: 1));
      await gesture.up();
      await tester.pumpAndSettle();
    }

    expect(tester.getSize(handle('First')).width, greaterThanOrEqualTo(48));
    await drag('First', 'Third');
    await writer.refresh();
    List<String> order() => writer.rows
        .where((r) => r['kind'] == 'task')
        .map((r) => r['title'] as String)
        .toList();
    expect(order(), [
      'Hidden assignee',
      'Second',
      'Hidden future',
      'Third',
      'First',
      'Dated',
      'Dated peer',
      'Different time',
    ]);
    final before = order();
    final bytes = await folder
        .list()
        .where((f) => f.path.endsWith('.applog'))
        .asyncMap((f) => File(f.path).readAsString())
        .toList();
    await drag('Dated', 'Different time');
    expect(
      find.text(
        'Reorder canceled. Drop beside a task with the same group, date and time.',
      ),
      findsOneWidget,
    );
    await writer.refresh();
    expect(order(), before);
    expect(
      await folder
          .list()
          .where((f) => f.path.endsWith('.applog'))
          .asyncMap((f) => File(f.path).readAsString())
          .toList(),
      bytes,
    );

    for (final title in ['Dated', 'Third']) {
      await selectTask(tester, ids[title]!);
    }
    await drag('Dated', 'Dated peer', invalidSelection: true);
    await writer.refresh();
    expect(
      order(),
      before,
      reason: 'Every selected task must share the target key.',
    );
    // The rejected-drag snackbar covers the footer Cancel control. Dismiss
    // the already-checked feedback before closing the selection, rather than
    // tapping through it as the former header Clear control allowed.
    ScaffoldMessenger.of(
      tester.element(find.byType(Scaffold)),
    ).clearSnackBars();
    await tester.pumpAndSettle();
    expect(clearSelection().hitTestable(), findsOneWidget);
    await tester.tap(clearSelection());
    await tester.pumpAndSettle();
    expect(find.byType(BulkTaskEditor), findsNothing);
    expect(taskSelected(tester, ids['Dated']!), isFalse);
    expect(taskSelected(tester, ids['Third']!), isFalse);
    await drag('Second', 'First', invalidate: true);
    expect(
      find.text('The task list changed. Try dragging again.'),
      findsOneWidget,
    );
    await writer.refresh();
    expect(order(), before);
    ScaffoldMessenger.of(
      tester.element(find.byType(Scaffold)),
    ).clearSnackBars();
    await tester.pumpAndSettle();
    await drag('Dated', 'Dated peer', advanceClock: true);
    expect(
      find.text('The task list changed. Try moving the task again.'),
      findsOneWidget,
    );
    await writer.refresh();
    expect(order(), before);
    viewNow = DateTime.utc(2026, 10, 1);
    source.onChanged();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dated peer'));
    await tester.pumpAndSettle();
    // Existing schedule starts expanded.
    await tester.pumpAndSettle();
    final due = find.byKey(const ValueKey('dueDate'));
    final occurrence = find.byKey(const ValueKey('scheduledDate'));
    final repeat = find.widgetWithText(TextField, 'Repeat');
    expect(tester.widget<TextField>(due).controller!.text, '2026-10-02');
    expect(occurrence, findsNothing);
    await tester.ensureVisible(repeat);
    await tester.pumpAndSettle();
    await tester.enterText(repeat, 'every week');
    await tester.pumpAndSettle();
    expect(occurrence, findsOneWidget);
    expect(tester.widget<TextField>(occurrence).enabled, isTrue);
    expect(tester.widget<TextField>(occurrence).controller!.text, isEmpty);
    expect(tester.widget<TextField>(due).controller!.text, '2026-10-02');
    await tester.enterText(repeat, '');
    await tester.pumpAndSettle();
    expect(occurrence, findsNothing);
    expect(tester.widget<TextField>(due).controller!.text, '2026-10-02');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    await writer.refresh();
    final schedule =
        writer.rows.firstWhere(
              (row) => row['id'] == ids['Dated peer'],
            )['schedule']
            as Map;
    expect(schedule['dueDate'], '2026-10-02');
    expect(schedule['scheduledDate'], isNull);
    expect(schedule['scheduledTime'], isNull);
    expect(schedule['dueMinDays'], 1);
    expect(schedule['recurrence'], isNull);
    expect(find.text('Hidden future'), findsNothing);
    await openCaptureForTest(tester);
    final capture = find.widgetWithText(TextField, 'What needs doing?');
    await tester.enterText(capture, 'Keep this draft');
    await filterChoice(tester, 'Show upcoming');
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(capture).controller!.text,
      'Keep this draft',
    );
    await tester.scrollUntilVisible(
      find.text('Hidden future'),
      150,
      scrollable: taskScrollable(),
    );
    await tester.tap(find.text('Hidden future'));
    await tester.pumpAndSettle();
    final notes = find.widgetWithText(TextField, 'Notes');
    await tester.enterText(notes, 'Edited before availability');
    expect(
      tester.widget<TextField>(notes).controller!.text,
      'Edited before availability',
    );
    await tester.tap(find.text('Save changes'));
    // Settled frames alone do not acknowledge asynchronous native/file work.
    await waitForUi(tester, () => find.byType(TaskEditor).evaluate().isEmpty);
    expect(tester.takeException(), isNull);
    await writer.refresh();
    expect(
      writer.rows.firstWhere(
        (row) => row['id'] == ids['Hidden future'],
      )['description'],
      'Edited before availability',
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      TandemlogApp(
        profilePath: profile.path,
        timeSourceFactory: (onChanged) => ViewTimeSource(
          onChanged: onChanged,
          loadZone: () async => 'UTC',
          now: () => DateTime.utc(2026, 10, 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await openFilters(tester);
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Show upcoming'),
          )
          .value,
      isFalse,
    );
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    expect(find.text('Hidden future'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await writer.close();
    await root.delete(recursive: true);
  });
  testWidgets('loaded startup marker waits for a rendered time projection', (
    tester,
  ) async {
    final root = await Directory.systemTemp.createTemp('startup-projection-');
    final folder = await Directory('${root.path}/shared').create();
    final profile = await Directory('${root.path}/profile').create();
    final writer = await openNativeFixtureStore(
      LocalLogFolder(folder.path),
      '${root.path}/writer',
    );
    final user = const Uuid().v4();
    await writer.command(user, 'user.created', {'name': 'Example user'});
    await writer.createNativeFixtureTask(const Uuid().v4(), {
      'title': 'Ready after projection',
      'description': '',
      'assignee': user,
      'schedule': {
        'dueDate': '2026-10-01',
        'dueTime': '17:30',
        'timeZone': 'UTC',
      },
    });
    await writer.close();
    await seedNativeProfile(profile.path, {
      'folder': folder.path,
      'user': user,
    });
    final printed = <String>[];
    final originalPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message != null) printed.add(message);
      originalPrint(message, wrapWidth: wrapWidth);
    };
    try {
      var zone = Completer<String>();
      late ViewTimeSource source;
      await tester.pumpWidget(
        TandemlogApp(
          profilePath: profile.path,
          timeSourceFactory: (onChanged) => source = ViewTimeSource(
            onChanged: onChanged,
            loadZone: () => zone.future,
            now: () => DateTime.utc(2026, 10, 1),
          ),
        ),
      );
      for (
        var attempt = 0;
        attempt < 100 &&
            !printed.any((line) => line.startsWith('TANDEMLOG_ROWS'));
        attempt++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
      expect(printed.any((line) => line.startsWith('TANDEMLOG_ROWS')), isTrue);
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        printed.where((line) => line.startsWith('TANDEMLOG_READY_MS=')),
        isEmpty,
      );
      zone.complete('UTC');
      await tester.pumpAndSettle();
      expect(find.text('Ready after projection'), findsOneWidget);
      expect(
        printed.where((line) => line.startsWith('TANDEMLOG_READY_MS=')),
        hasLength(1),
      );
      source.onChanged();
      await tester.pumpAndSettle();
      expect(
        printed.where((line) => line.startsWith('TANDEMLOG_READY_MS=')),
        hasLength(1),
      );
      zone = Completer<String>();
      source.stop();
      source.start();
      source.onChanged();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Due 17:30'), findsOneWidget);
      zone.complete('UTC');
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    } finally {
      debugPrint = originalPrint;
      await root.delete(recursive: true);
    }
  });
  testWidgets(
    'timed task groups preserve drafts and editors without log writes',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('timed-view-ui-');
      final folder = await Directory('${root.path}/shared').create();
      final profile = await Directory('${root.path}/profile').create();
      final user = const Uuid().v4();
      final remote = await openNativeFixtureStore(
        LocalLogFolder(folder.path),
        '${root.path}/reader',
      );
      await remote.command(user, 'user.created', {'name': 'Example user'});
      final ids = <String, String>{};
      Future<void> add(String title, Map<String, dynamic> schedule) async {
        final id = ids[title] = const Uuid().v4();
        await remote.createNativeFixtureTask(id, {
          'title': title,
          'description': 'Original notes',
          'assignee': user,
          'schedule': schedule,
        });
      }

      await add('Scheduled before due', {
        'scheduledDate': '2026-10-02',
        'dueDate': '2026-10-10',
      });
      await add('Due earlier', {'dueDate': '2026-10-01'});
      await add('Someday example', {});
      await add('Boundary arrival', {
        'startDate': '2026-10-01',
        'startTime': '10:00',
        'dueDate': '2026-10-03',
      });
      await add('Second arrival', {
        'startDate': '2026-10-01',
        'startTime': '10:01',
        'dueDate': '2026-10-04',
      });
      await add('Completed future history', {
        'startDate': '2026-11-01',
        'dueDate': '2026-11-02',
      });
      await remote.complete(
        ids['Completed future history']!,
        localZoneId: 'UTC',
        completionInstant: DateTime.utc(2026, 9, 30),
      );
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': user,
      });
      Future<Map<String, String>> logs() async => {
        for (final file
            in await folder
                .list()
                .where((entry) => entry.path.endsWith('.applog'))
                .toList())
          file.path: await File(file.path).readAsString(),
      };
      final before = await logs();
      var base = DateTime.utc(2026, 10, 1, 9, 59, 30);
      final elapsed = Stopwatch()..start();
      late ViewTimeSource source;
      await tester.pumpWidget(
        TandemlogApp(
          profilePath: profile.path,
          timeSourceFactory: (onChanged) => source = ViewTimeSource(
            onChanged: onChanged,
            now: () => base.add(elapsed.elapsed),
            loadZone: () async => 'UTC',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Boundary arrival'), findsNothing);
      expect(find.text('Second arrival'), findsNothing);
      expect(find.text('Someday'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Due earlier')).dy,
        lessThan(tester.getTopLeft(find.text('Scheduled before due')).dy),
      );
      await openCaptureForTest(tester);
      final capture = find.widgetWithText(TextField, 'What needs doing?');
      await tester.tap(capture);
      await tester.enterText(capture, 'Unsubmitted draft');
      final captureWidget = tester.widget<TextField>(capture);
      final draft = captureWidget.controller!.value;
      expect(captureWidget.focusNode!.hasFocus, isTrue);
      base = DateTime.utc(2026, 10, 1, 9, 59, 59);
      elapsed.reset();
      source.onChanged();
      await tester.pumpAndSettle();
      await Future<void>.delayed(const Duration(milliseconds: 1250));
      await tester.pumpAndSettle();
      expect(find.text('Boundary arrival'), findsOneWidget);
      expect(tester.widget<TextField>(capture).controller!.value, draft);
      expect(tester.widget<TextField>(capture).focusNode!.hasFocus, isTrue);
      expect(await logs(), before);
      await tester.ensureVisible(find.text('Scheduled before due'));
      await tester.tap(find.text('Scheduled before due'));
      await tester.pumpAndSettle();
      final notes = find.widgetWithText(TextField, 'Notes');
      await tester.tap(notes);
      await tester.enterText(notes, 'An interrupted edit remains here.');
      final editing = tester.widget<TextField>(notes).controller!.value;
      base = DateTime.utc(2026, 10, 1, 10, 0, 59);
      elapsed.reset();
      source.onChanged();
      await tester.pumpAndSettle();
      await Future<void>.delayed(const Duration(milliseconds: 1250));
      await tester.pumpAndSettle();
      expect(find.byType(TaskEditor), findsOneWidget);
      expect(tester.widget<TextField>(notes).controller!.value, editing);
      expect(await logs(), before);
      Future<void> fill(String label, String text) async {
        final field = find.widgetWithText(TextField, label);
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.tap(field);
        await tester.enterText(field, text);
        await tester.pumpAndSettle();
      }

      await fill('Minimum days', '5');
      await fill('Maximum days', '2');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('minimum no greater than maximum'),
        findsOneWidget,
      );
      expect(await logs(), before);
      await fill('Minimum days', '1');
      await fill('Maximum days', '3');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      await waitForUi(tester, () => find.byType(TaskEditor).evaluate().isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Second arrival'), findsOneWidget);
      expect(tester.widget<TextField>(capture).controller!.value, draft);
      await remote.refresh();
      final edited = remote.rows.firstWhere(
        (row) => row['id'] == ids['Scheduled before due'],
      );
      expect((edited['schedule'] as Map)['dueMinDays'], 1);
      expect((edited['schedule'] as Map)['dueMaxDays'], 3);
      expect((edited['schedule'] as Map)['dueDate'], '2026-10-10');
      await filterChoice(tester, 'Completed');
      await tester.pumpAndSettle();
      expect(find.text('Completed future history'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await remote.close();
      await root.delete(recursive: true);
    },
  );
  testWidgets(
    'session Undo survives notices, protects drafts and preserves newer synced edits',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('rc5-native-undo-');
      final folder = await Directory('${root.path}/shared').create(),
          profile = await Directory('${root.path}/profile').create();
      final writer = await openNativeFixtureStore(
        LocalLogFolder(folder.path),
        '${root.path}/writer',
      );
      final user = const Uuid().v4(), id = const Uuid().v4();
      await writer.command(user, 'user.created', {
        'name': 'Alexandria Example Household',
      });
      await writer.createNativeFixtureTask(id, {
        'title': 'Review household supplies',
        'description': 'Keep reference notes',
        'assignee': user,
        'schedule': {'dueDate': '2030-05-01'},
      });
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': user,
        'appearance': 'dark',
      });
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      await waitForUi(
        tester,
        () => find.text('Review household supplies').evaluate().isNotEmpty,
      );
      final undo = find.byKey(const ValueKey('undo-task-action'));
      expect(toolbarButton(tester, undo).onPressed, isNull);
      Future<void> editTitle(String current, String next) async {
        await tester.tap(find.text(current));
        await tester.pumpAndSettle();
        final field = find.byKey(const ValueKey('title'));
        await tester.enterText(field, next);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save changes'));
        await waitForUi(
          tester,
          () => find.byType(TaskEditor).evaluate().isEmpty,
        );
        try {
          expect(
            find.byType(SnackBar),
            findsNothing,
            reason: 'Ordinary edits are quiet.',
          );
        } catch (_) {
          await writer.refresh();
          debugPrint(
            'TANDEMLOG_SESSION_SAVE_NOTICE_ROWS=${jsonEncode(writer.rows)}',
          );
          debugPrint(
            'TANDEMLOG_SESSION_SAVE_NOTICE_UI=${jsonEncode(tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).toList())}',
          );
          await captureNativeFixtureUi(tester, 'session-save-notice-failure');
          rethrow;
        }
      }

      await editTitle('Review household supplies', 'Check household supplies');
      expect(toolbarButton(tester, undo).onPressed, isNotNull);
      await editTitle('Check household supplies', 'Plan household supplies');
      // Capture keeps its own text undo; Ctrl+Z must not consume task history.
      await openCaptureForTest(tester);
      final capture = find.widgetWithText(TextField, 'What needs doing?');
      await tester.tap(capture);
      await tester.enterText(capture, 'Unsent capture draft');
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await writer.refresh();
      expect(
        writer.rows.firstWhere((r) => r['id'] == id)['title'],
        'Plan household supplies',
      );
      await tester.enterText(capture, 'Unsent capture draft');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      try {
        await waitForUi(
          tester,
          () => find.text('Check household supplies').evaluate().isNotEmpty,
        );
      } catch (_) {
        await writer.refresh();
        debugPrint('TANDEMLOG_SESSION_UNDO_ROWS=${jsonEncode(writer.rows)}');
        debugPrint(
          'TANDEMLOG_SESSION_UNDO_EVENTS=${jsonEncode(writer.db.select("SELECT raw FROM ${writer.tables.events} WHERE entity=?", [id]).map((row) => row['raw']).toList())}',
        );
        debugPrint(
          'TANDEMLOG_SESSION_UNDO_UI=${jsonEncode(tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).toList())}',
        );
        debugPrint(
          'TANDEMLOG_SESSION_UNDO_FOCUS=${FocusManager.instance.primaryFocus}',
        );
        await captureNativeFixtureUi(tester, 'session-undo-failure');
        rethrow;
      }
      expect(
        tester.widget<TextField>(capture).controller!.text,
        'Unsent capture draft',
      );
      await tester.tap(undo);
      try {
        await waitForUi(
          tester,
          () => find.text('Review household supplies').evaluate().isNotEmpty,
        );
      } catch (_) {
        await writer.refresh();
        debugPrint(
          'TANDEMLOG_SESSION_UNDO_SECOND_ROWS=${jsonEncode(writer.rows)}',
        );
        debugPrint(
          'TANDEMLOG_SESSION_UNDO_SECOND_EVENTS=${jsonEncode(writer.db.select("SELECT raw FROM ${writer.tables.events} WHERE entity=?", [id]).map((row) => row['raw']).toList())}',
        );
        debugPrint(
          'TANDEMLOG_SESSION_UNDO_SECOND_UI=${jsonEncode(tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).toList())}',
        );
        await captureNativeFixtureUi(tester, 'session-undo-second-failure');
        rethrow;
      }
      expect(toolbarButton(tester, undo).onPressed, isNull);
      await captureNativeFixtureUi(tester, 'session-second-undo-restored');
      // Completion remains undoable after its transient notice expires.
      final checkbox = find.descendant(
        of: find.byKey(ValueKey('task-row-$id')),
        matching: find.byType(Checkbox),
      );
      await tester.tap(checkbox);
      await waitForUi(
        tester,
        () => find.text('Review household supplies').evaluate().isEmpty,
      );
      await Future<void>.delayed(const Duration(seconds: 11));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(toolbarButton(tester, undo).onPressed, isNotNull);
      await tester.tap(undo);
      await waitForUi(
        tester,
        () => find.text('Review household supplies').evaluate().isNotEmpty,
      );
      // Accessibility mode, action focus/hover, a completion burst and an
      // unrelated metrics rebuild must not make the notice persistent.
      final burst = const Uuid().v4();
      await writer.createNativeFixtureTask(burst, {
        'title': 'Burst completion reference',
        'description': '',
        'assignee': user,
      });
      await waitForUi(
        tester,
        () => find.text('Burst completion reference').evaluate().isNotEmpty,
      );
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      await tester.pumpAndSettle();
      await tester.tap(checkbox);
      await waitForUi(
        tester,
        () => find.text('Review household supplies').evaluate().isEmpty,
      );
      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey('task-row-$burst')),
          matching: find.byType(Checkbox),
        ),
      );
      await waitForUi(
        tester,
        () => find.text('Burst completion reference').evaluate().isEmpty,
      );
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      final actionText = find.descendant(
        of: find.byType(SnackBarAction),
        matching: find.text('Undo'),
      );
      final actionFocus = Focus.of(tester.element(actionText));
      actionFocus.requestFocus();
      await tester.pump();
      expect(actionFocus.hasFocus, isTrue);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(actionText));
      await mouse.moveTo(tester.getCenter(actionText));
      await tester.pump();
      await Future<void>.delayed(const Duration(seconds: 5));
      tester.view.padding = const FakeViewPadding(top: 2);
      await tester.pumpAndSettle();
      await Future<void>.delayed(const Duration(seconds: 6));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(toolbarButton(tester, undo).onPressed, isNotNull);
      await mouse.removePointer();
      tester.view.resetPadding();
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await tester.tap(undo);
      await waitForUi(
        tester,
        () => find.text('Burst completion reference').evaluate().isNotEmpty,
      );
      await tester.tap(undo);
      await waitForUi(
        tester,
        () => find.text('Review household supplies').evaluate().isNotEmpty,
      );
      // Dirty editor guard blocks Undo, retaining text on Cancel.
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      await editTitle('Review household supplies', 'Local edited supplies');
      await tester.tap(find.text('Local edited supplies'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('description')),
        'Unsaved notes',
      );
      await tester.pumpAndSettle();
      await tester.tap(undo);
      await tester.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('description')))
            .controller!
            .text,
        'Unsaved notes',
      );
      expect(
        toolbarButton(tester, undo).onPressed,
        isNotNull,
        reason: 'Cancelling the dirty close must re-enable session Undo.',
      );
      await captureNativeFixtureUi(tester, 'session-undo-cancel-retains-draft');
      await tester.tap(undo);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await waitForUi(
        tester,
        () => find.text('Review household supplies').evaluate().isNotEmpty,
      );
      // Peer-owned appended characters survive identity-scoped Undo; the
      // separately pinned causal replacement case covers reused local IDs.
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      await editTitle('Review household supplies', 'Local pending review');
      await writer.editNativeFixtureTask(id, {
        'title': 'Local pending review · peer note',
      });
      const afterSelectiveUndo = 'Review household supplies · peer note';
      await tester.tap(undo);
      try {
        await waitForUi(
          tester,
          () => find.text(afterSelectiveUndo).evaluate().isNotEmpty,
        );
      } catch (_) {
        await writer.refresh();
        debugPrint('TANDEMLOG_NEWER_WAIT_ROWS=${jsonEncode(writer.rows)}');
        debugPrint(
          'TANDEMLOG_NEWER_WAIT_UI=${jsonEncode(tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).toList())}',
        );
        await captureNativeFixtureUi(tester, 'session-newer-wait-failure');
        rethrow;
      }
      try {
        expect(find.textContaining('Newer changes were kept'), findsOneWidget);
      } catch (_) {
        await writer.refresh();
        debugPrint(
          'TANDEMLOG_SESSION_NEWER_UNDO_ROWS=${jsonEncode(writer.rows)}',
        );
        debugPrint(
          'TANDEMLOG_SESSION_NEWER_UNDO_EVENTS=${jsonEncode(writer.db.select("SELECT raw FROM ${writer.tables.events} WHERE entity=?", [id]).map((row) => row['raw']).toList())}',
        );
        debugPrint(
          'TANDEMLOG_SESSION_NEWER_UNDO_UI=${jsonEncode(tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).toList())}',
        );
        await captureNativeFixtureUi(
          tester,
          'session-newer-undo-notice-failure',
        );
        rethrow;
      }
      // Deletion restores only our tombstone, then restart clears session history.
      await tester.tap(find.text(afterSelectiveUndo));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await waitForUi(
        tester,
        () =>
            find.byType(TaskEditor).evaluate().isEmpty &&
            find.text(afterSelectiveUndo).evaluate().isEmpty,
      );
      await tester.tap(undo);
      await waitForUi(
        tester,
        () => find.text(afterSelectiveUndo).evaluate().isNotEmpty,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      await waitForUi(
        tester,
        () => find.text(afterSelectiveUndo).evaluate().isNotEmpty,
      );
      expect(toolbarButton(tester, undo).onPressed, isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      await writer.close();
      await root.delete(recursive: true);
    },
  );
  testWidgets(
    'historical v3 recurrence compatibility enables unchanged completion at midnight',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('rc5-native-repeat-');
      final folder = await Directory('${root.path}/shared').create();
      final profile = await Directory('${root.path}/profile').create();
      final writer = await openNativeFixtureStore(
        LocalLogFolder(folder.path),
        '${root.path}/writer',
      );
      final user = const Uuid().v4(), id = const Uuid().v4();
      await writer.command(user, 'user.created', {'name': 'Alex Example'});
      await writer.createHistoricalRecurrenceFixtureTask(id, {
        'title': 'Plan tomorrow',
        'description': '',
        'assignee': user,
        'schedule': {
          'dueDate': '2026-10-02',
          'recurrence': 'every day when done',
        },
      });
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': user,
        'appearance': 'dark',
      });
      var base = DateTime.utc(2026, 10, 1, 23, 59, 55);
      final elapsed = Stopwatch()..start();
      late ViewTimeSource source;
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        TandemlogApp(
          profilePath: profile.path,
          timeSourceFactory: (onChanged) => source = ViewTimeSource(
            onChanged: onChanged,
            loadZone: () async => 'UTC',
            now: () => base.add(elapsed.elapsed),
          ),
        ),
      );
      await waitForUi(
        tester,
        () => find
            .byKey(ValueKey('completion-unavailable-$id'))
            .evaluate()
            .isNotEmpty,
      );
      final before = await File(
        '${folder.path}/${writer.writer}.applog',
      ).readAsString();
      await openCaptureForTest(tester);
      final capture = find.widgetWithText(TextField, 'What needs doing?');
      await tester.tap(capture);
      await tester.enterText(capture, 'Keep this draft');
      await tester.tap(find.byKey(ValueKey('completion-unavailable-$id')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('The next occurrence would have the same dates.'),
        findsOneWidget,
      );
      expect(find.byType(TaskEditor), findsNothing);
      expect(
        await File('${folder.path}/${writer.writer}.applog').readAsString(),
        before,
      );
      // Native timer, without another edit or invalidation, must enable at midnight.
      base = DateTime.utc(2026, 10, 1, 23, 59, 59);
      elapsed.reset();
      source.onChanged();
      await tester.pumpAndSettle();
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('completion-unavailable-$id')), findsNothing);
      expect(
        tester.widget<TextField>(capture).controller!.text,
        'Keep this draft',
      );
      final checkbox = find.descendant(
        of: find.byKey(ValueKey('task-row-$id')),
        matching: find.byType(Checkbox),
      );
      await tester.tap(checkbox);
      await waitForUi(
        tester,
        () =>
            find.text('Plan tomorrow').evaluate().length == 1 &&
            find.textContaining('Completed 1 task').evaluate().isNotEmpty,
      );
      await writer.refresh();
      expect(writer.rows.where((r) => r['kind'] == 'task').length, 2);
      final successor = writer.rows.firstWhere(
        (r) => r['id'] == const Uuid().v5(id, 'successor'),
      );
      expect((successor['schedule'] as Map)['dueDate'], '2026-10-03');
      await tester.tap(find.byKey(const ValueKey('undo-task-action')));
      await tester.pumpAndSettle();
      await writer.refresh();
      expect(
        writer.rows.firstWhere((r) => r['id'] == id)['completed'],
        isFalse,
      );
      expect(writer.rows.where((r) => r['kind'] == 'task').length, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      await writer.close();
      await root.delete(recursive: true);
    },
  );
  testWidgets(
    'single and bulk dirty panes stay mounted through drag and reorder Undo',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('rc5-native-pane-');
      final folder = await Directory('${root.path}/shared').create();
      final profile = await Directory('${root.path}/profile').create();
      final writer = await openNativeFixtureStore(
        LocalLogFolder(folder.path),
        '${root.path}/writer',
      );
      final user = const Uuid().v4(), other = const Uuid().v4();
      await writer.command(user, 'user.created', {'name': 'Alex Example'});
      await writer.command(other, 'user.created', {'name': 'Blair Example'});
      final ids = <String, String>{};
      for (final title in [
        'First',
        'Hidden',
        'Second',
        'Third',
        'Fourth',
        'Dated',
      ]) {
        final id = const Uuid().v4();
        ids[title] = id;
        await writer.createNativeFixtureTask(id, {
          'title': title,
          'description': '',
          'assignee': title == 'Hidden' ? other : user,
          'schedule': title == 'Dated' ? {'dueDate': '2026-10-05'} : {},
        });
        // Keep this pane/drag fixture in the organized bucket after a real
        // notes save. Inbox departure is covered by the dedicated flow.
        await writer.editNativeFixtureTask(id, {'title': title});
      }
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': user,
      });
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      await waitForUi(tester, () => find.text('First').evaluate().isNotEmpty);
      await tester.tap(find.text('First'));
      await tester.pumpAndSettle();
      final notes = find.widgetWithText(TextField, 'Notes');
      await tester.tap(notes);
      await tester.enterText(notes, 'Unsaved reference notes');
      final single = tester.state<TaskEditorState>(find.byType(TaskEditor));
      final notesController = tester.widget<TextField>(notes).controller;
      final notesFocus = tester.widget<TextField>(notes).focusNode;
      final editorRect = tester.getRect(find.byType(TaskEditor));
      var missingFrames = 0;
      var monitor = true;
      void inspect(Duration _) {
        if (!monitor) return;
        if (find.byType(TaskEditor).evaluate().isEmpty) missingFrames++;
        WidgetsBinding.instance.addPostFrameCallback(inspect);
      }

      WidgetsBinding.instance.addPostFrameCallback(inspect);
      Finder target(String title) =>
          find.byKey(ValueKey('task-drop-${ids[title]}'));
      Future<void> drag(String from, String to, {bool cancel = false}) async {
        final handle = find.descendant(
          of: target(from),
          matching: find.byType(Draggable<String>),
        );
        final gesture = await tester.startGesture(tester.getCenter(handle));
        await gesture.moveBy(const Offset(-20, 0));
        await tester.pump();
        final rect = tester.getRect(target(to));
        await gesture.moveTo(Offset(rect.center.dx, rect.bottom - 8));
        await tester.pump();
        if (cancel) {
          await gesture.cancel();
        } else {
          await gesture.up();
        }
        await tester.pumpAndSettle();
      }

      await drag('First', 'Third', cancel: true);
      expect(
        identical(
          tester.state<TaskEditorState>(find.byType(TaskEditor)),
          single,
        ),
        isTrue,
      );
      await drag('First', 'Dated');
      expect(find.text('Unsaved changes'), findsNothing);
      await drag('First', 'Third');
      expect(
        identical(
          tester.state<TaskEditorState>(find.byType(TaskEditor)),
          single,
        ),
        isTrue,
      );
      expect(
        identical(tester.widget<TextField>(notes).controller, notesController),
        isTrue,
      );
      expect(
        identical(tester.widget<TextField>(notes).focusNode, notesFocus),
        isTrue,
      );
      expect(notesController!.text, 'Unsaved reference notes');
      expect(tester.getRect(find.byType(TaskEditor)), editorRect);
      expect(missingFrames, 0);
      await writer.refresh();
      expect(
        writer.rows.where((r) => r['kind'] == 'task').map((r) => r['title']),
        ['Hidden', 'Second', 'Third', 'First', 'Fourth', 'Dated'],
      );
      await tester.tap(find.byKey(const ValueKey('undo-task-action')));
      await tester.pumpAndSettle();
      expect(
        identical(
          tester.state<TaskEditorState>(find.byType(TaskEditor)),
          single,
        ),
        isTrue,
      );
      expect(notesController.text, 'Unsaved reference notes');
      expect(find.text('Unsaved changes'), findsNothing);
      monitor = false;
      await tester.drag(find.byType(SnackBar), const Offset(0, 150));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await waitForUi(tester, () => find.byType(TaskEditor).evaluate().isEmpty);
      await writer.refresh();
      expect(
        writer.rows.firstWhere((r) => r['id'] == ids['First'])['description'],
        'Unsaved reference notes',
      );
      await selectTask(tester, ids['First']!, control: false);
      await drag('First', 'Third');
      // The anchor survives by ID. Shift uses its new visible position and
      // excludes the hidden assignee rather than reverting to a plain click.
      await selectTask(tester, ids['Second']!, control: false, shift: true);
      expect(find.text('Edit 3 tasks'), findsOneWidget);
      final bulk = tester.state<BulkTaskEditorState>(
        find.byType(BulkTaskEditor),
      );
      final addTags = find.byKey(const ValueKey('addTags'));
      await tester.ensureVisible(addTags);
      await tester.tap(addTags);
      await tester.enterText(addTags, 'Reviewed');
      final bulkController = tester.widget<TextField>(addTags).controller;
      final bulkRect = tester.getRect(find.byType(BulkTaskEditor));
      await drag('First', 'Fourth');
      expect(
        identical(
          tester.state<BulkTaskEditorState>(find.byType(BulkTaskEditor)),
          bulk,
        ),
        isTrue,
      );
      expect(
        tester.widget<TextField>(addTags).controller,
        same(bulkController),
      );
      expect(bulkController!.text, 'Reviewed');
      expect(tester.getRect(find.byType(BulkTaskEditor)), bulkRect);
      await tester.tap(find.byKey(const ValueKey('undo-task-action')));
      await tester.pumpAndSettle();
      expect(
        identical(
          tester.state<BulkTaskEditorState>(find.byType(BulkTaskEditor)),
          bulk,
        ),
        isTrue,
      );
      expect(bulkController.text, 'Reviewed');
      await tester.drag(find.byType(SnackBar), const Offset(0, 150));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await waitForUi(
        tester,
        () => find.byType(BulkTaskEditor).evaluate().isEmpty,
      );
      await writer.refresh();
      for (final title in ['First', 'Second', 'Third']) {
        expect(
          writer.rows.firstWhere((r) => r['id'] == ids[title])['tags'],
          contains('Reviewed'),
        );
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      await writer.close();
      await root.delete(recursive: true);
    },
  );
  testWidgets(
    'capture batches update draft once and retain responsive native frames',
    (tester) async {
      final root = await Directory.systemTemp.createTemp('rc5-native-batch-');
      final folder = await Directory('${root.path}/shared').create();
      final profile = await Directory('${root.path}/profile').create();
      final writer = await openNativeFixtureStore(
        LocalLogFolder(folder.path),
        '${root.path}/writer',
      );
      final user = const Uuid().v4();
      await writer.command(user, 'user.created', {'name': 'Example'});
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': user,
      });
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      await openCaptureForTest(tester);
      var total = 0;
      for (final count in [1, 30, 100]) {
        await openCaptureForTest(tester);
        final capture = find.widgetWithText(TextField, 'What needs doing?');
        await tester.ensureVisible(capture);
        await tester.tap(capture);
        final lines = List.generate(
          count,
          (i) => 'Synthetic $total batch task $i',
        ).join('\n');
        await tester.enterText(capture, lines);
        await tester.pumpAndSettle();
        final controller = tester.widget<TextField>(capture).controller!;
        final changes = <String>[];
        var lastText = controller.text;
        void changed() {
          if (controller.text != lastText) {
            lastText = controller.text;
            changes.add(lastText);
          }
        }

        controller.addListener(changed);
        final elapsed = Stopwatch()..start();
        await tester.tap(find.byTooltip('Add tasks'));
        var frames = 0;
        while (controller.text.isNotEmpty && frames++ < 300) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        elapsed.stop();
        final clearedMs = elapsed.elapsedMilliseconds;
        final settled = Stopwatch()..start();
        await tester.pumpAndSettle();
        settled.stop();
        controller.removeListener(changed);
        expect(controller.text, isEmpty);
        expect(changes, [''], reason: 'No progressive line-by-line clearing.');
        total += count;
        await writer.refresh();
        expect(writer.rows.where((r) => r['kind'] == 'task').length, total);
        debugPrint(
          'TANDEMLOG_NATIVE_BATCH count=$count input_clear_ms=$clearedMs settle_ms=${settled.elapsedMilliseconds} frames=$frames input_updates=${changes.length}',
        );
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      await writer.close();
      await root.delete(recursive: true);
    },
  );
  testWidgets(
    'compact selection commands stay reachable through scrolling and resize',
    (tester) async {
      final root = await Directory.systemTemp.createTemp(
        'rc5-compact-selection-',
      );
      final folder = await Directory('${root.path}/shared').create();
      final profile = await Directory('${root.path}/profile').create();
      final writer = await openNativeFixtureStore(
        LocalLogFolder(folder.path),
        '${root.path}/writer',
      );
      final user = const Uuid().v4();
      await writer.command(user, 'user.created', {'name': 'Alex Example'});
      final ids = List.generate(60, (_) => const Uuid().v4());
      await writer.createTasks({
        for (var i = 0; i < ids.length; i++) ids[i]: 'Reference task ${i + 1}',
      }, user);
      await seedNativeProfile(profile.path, {
        'folder': folder.path,
        'user': user,
      });
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      await tester.pumpWidget(TandemlogApp(profilePath: profile.path));
      await waitForUi(
        tester,
        () => find.text('Reference task 1').evaluate().isNotEmpty,
      );
      Future<Map<String, String>> contents() async => {
        await for (final e in folder.list())
          if (e is File) e.path: base64Encode(await e.readAsBytes()),
      };
      final before = await contents();
      final viewport = find.byType(CustomScrollView).first;
      ScrollPosition position() => tester
          .state<ScrollableState>(
            find
                .descendant(of: viewport, matching: find.byType(Scrollable))
                .first,
          )
          .position;
      final bar = find.byKey(const ValueKey('compact-selection-actions'));
      Future<void> pick(
        String id, {
        bool longPress = false,
        bool control = false,
      }) async {
        position().jumpTo(0);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(ValueKey('task-body-$id')),
          300,
          scrollable: find
              .descendant(of: viewport, matching: find.byType(Scrollable))
              .first,
          maxScrolls: 60,
        );
        await selectTask(tester, id, control: control, longPress: longPress);
      }

      for (final scale in [1.0, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pumpAndSettle();
        await pick(ids[45], longPress: true);
        await pick(ids[46]);
        expect(find.text('2 selected'), findsOneWidget);
        final fixed = tester.getRect(bar);
        expect(fixed.top, greaterThanOrEqualTo(24));
        for (final edge in [0.0, position().maxScrollExtent]) {
          position().jumpTo(edge);
          await tester.pumpAndSettle();
          expect(tester.getRect(bar), fixed);
          expect(
            tester.getRect(viewport).top,
            greaterThanOrEqualTo(fixed.bottom),
          );
          expect(
            find.byKey(const ValueKey('clear-selected-tasks')).hitTestable(),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('edit-selected-tasks')).hitTestable(),
            findsOneWidget,
          );
        }
        await tester.scrollUntilVisible(
          find.byKey(ValueKey('task-body-${ids.last}')),
          300,
          scrollable: find
              .descendant(of: viewport, matching: find.byType(Scrollable))
              .first,
          maxScrolls: 60,
        );
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.byKey(ValueKey('task-body-${ids.last}'))).bottom,
          lessThanOrEqualTo(tester.getRect(viewport).bottom),
        );
        await tester.tap(find.byKey(const ValueKey('edit-selected-tasks')));
        await tester.pumpAndSettle();
        expect(find.byType(BulkTaskEditor), findsOneWidget);
        expect(bar, findsNothing);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(bar, findsNothing);
        await pick(ids[45], longPress: true);
        // A plain tap on the sole selected row is a no-op; Ctrl-click clears.
        await pick(ids[45]);
        expect(find.text('1 selected'), findsOneWidget);
        await pick(ids[45], control: true);
        expect(bar, findsNothing);
        expect(tester.takeException(), isNull);
      }
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await tester.pumpAndSettle();
      await pick(ids[40], longPress: true);
      // The edge-scroll viewport begins below the fixed command strip.
      final dragHandle = find.descendant(
        of: find.byKey(ValueKey('task-drop-${ids[40]}')),
        matching: find.byType(Draggable<String>),
      );
      final drag = await tester.startGesture(tester.getCenter(dragHandle));
      await drag.moveBy(const Offset(-20, 0));
      await tester.pump();
      final scrollBefore = position().pixels;
      final bounds = tester.getRect(viewport);
      await drag.moveTo(Offset(bounds.center.dx, bounds.top + 2));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(position().pixels, lessThan(scrollBefore));
      await drag.moveTo(
        tester.getCenter(bar),
      ); // Fixed controls are not drop targets.
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
      expect(await contents(), before);
      tester.view.physicalSize = const Size(899, 800);
      await tester.pumpAndSettle();
      expect(bar, findsOneWidget);
      tester.view.physicalSize = const Size(900, 800);
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
      expect(find.byType(TaskEditor), findsOneWidget);
      tester.view.physicalSize = const Size(899, 800);
      await tester.pumpAndSettle();
      expect(find.byType(TaskEditor), findsOneWidget);
      expect(bar, findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
      expect(await contents(), before);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetViewPadding();
      tester.view.resetPadding();
      await writer.close();
      await root.delete(recursive: true);
    },
  );
}

class TestFolders extends FolderActions {
  TestFolders({this.android = false});
  final bool android;
  bool available = false, failOpen = false;
  int picks = 0;
  String? selection;
  @override
  bool get requiresPicker => android;
  @override
  Future<String?> pick() async {
    picks++;
    return selection;
  }

  @override
  Future<bool> canOpen(String location) async => available;
  @override
  Future<void> open(String location) async {
    if (failOpen) throw StateError('Test file manager failure');
  }
}
