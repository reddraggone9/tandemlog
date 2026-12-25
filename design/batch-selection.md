# Batch selection: Tasks and Food

Status: shared Tasks/Food rules; the audit fixes shipped in stable 2026.10.9 and
row-level Food selection with Move some… in 2026.10.10. Behavior is specified in
[product behavior](product-behavior.md#approved-rc3-food-editing-refinements);
this document records the 2026-10-27 consistency audit and its outcomes.

## Why

A household member reported on 2026-10-27 that long press and Ctrl+click on deleted Food rows did
not start batch editing, and that Ctrl+click did nothing on regular Food rows
either. They also asked for a Tasks/Food batch-selection consistency audit and for
bulk Food editing of every field except expiration, so that containers of one
product entered in different ways can be unified. Tasks and Food share
components rather than drifting apart.

## Root causes

- Ctrl/Cmd-click on any Food row: RC.5 (`v2026.10.7-rc.5`) had no modifier
  handling on Food rows at all; a Ctrl+click opened the editor. Commit `1b27183`
  added it after RC.5. A real-gesture test (`food_batch_selection_test`, held
  Control/Meta key plus mouse tap on Linux, macOS and Windows targets) fails on
  RC.5 source and passes now.
- Deleted rows: `food_page.dart` excluded deleted groups from every selection
  route (long press, Ctrl-click, Space, menu, semantics action and visible-ID
  pruning), as the earlier specification required ("Bulk selection remains
  active-only"). `food_selection_deleted_edit_test` passed because it long-presses
  only an active row; its deleted half taps a deleted row to edit it. The
  coverage note "verifies gesture" referred to that active long press.

## Audit outcomes

Each difference found between Tasks and Food is listed as fixed, deliberate (with
the reason) or an open question for the household.

Entry gestures:
- Long press, Ctrl/Cmd-click, Space and the Select actions on Deleted Food rows:
  fixed. Every Food row is selectable, as every visible Task row is.
- Meta-click selects only on Apple systems, where Meta is Cmd (2026-12-24). On
  Windows and Linux it is the Windows key, and Flutter 3.47.5 on Windows can
  keep it pressed after its release: until the next key press when another
  window got the release, until the app closes when a program sent the key
  without a scan code. Every plain click then selected. Pointer events correct
  Shift and Ctrl, not Meta. Both cases were reproduced on Windows; Shift and
  Ctrl didn't stick in either. One rule for Tasks, Food and Media:
  `pointerSelectionGesture`.
- Shift-click range: Tasks only. Fixed; both pages now compute selection with
  the shared `presentation/list_selection.dart` rules, so Shift-click selects the
  visible rows between the anchor and the clicked row in Food as well.
- Ctrl-click while the wide pane edits one item: Tasks selects the edited task
  and the clicked one; Food left the single-group editor open and selected only
  the clicked group. Fixed; Food now starts with the edited group after the usual
  unsaved-draft decision.
- Shift+Arrow range: Tasks only, because Food rows had no arrow-key row
  navigation at all. Resolved (request, 2026-10-27): Up/Down
  move focus between Food rows and Shift+Up/Down extend the selection from its
  anchor (the focused row when there is none), using the shared rules.
- Filter → Select matching containers: Food only. Deliberate: Food's unification
  workflow filters by Brand/Location and selects the result; Tasks has no
  equivalent need. It includes shown Deleted rows and resolves an existing dirty
  editor before changing targets (Keep editing leaves its draft/selection intact;
  Discard opens the matching single/bulk editor at wide widths).

Views that allow selection:
- Tasks: open views, Completed and Search. Food: Stock with Inbox, Retained,
  Search and now Deleted (fixed). Deleted tasks are not viewable, so there is no
  Task equivalent to Deleted.

Selection affordances:
- Both highlight selected rows and swap the selected count, Clear Selection and
  Edit into the shared entry area on narrow layouts.
- Checkbox column: removed (request, 2026-10-29). Food used a tristate checkbox per
  row because selection held exact container IDs, so an arrival left a row
  partially selected. Food selection is now row-level like Tasks (see
  [Row-level Food selection](#row-level-food-selection-request-2026-10-29)), so no
  partial state exists and neither section has a checkbox column.
- Wide layouts: Tasks opens the bulk editor in the side pane as soon as a
  selection exists; Food kept a modal bulk editor opened from Edit. Resolved
  (request, 2026-10-27 and 10-28: "standardize on tasks' behavior"): at pane widths a Food selection
  opens the editor immediately in the side pane (one whole row uses its single
  editor; multiple rows use the bulk editor). Changing selection first resolves
  an unsaved draft. Search remains visible, with no redundant count/Clear/Edit
  bar; the shared `TaskEntryArea` owns this window-width/editor condition for
  both sections. Narrow widths keep the shared count/Clear/Edit bar in place of
  Search and wait for Edit → dialog. Widening an existing selection reveals the
  pane; an open dialog becomes a pane and an open pane becomes a dialog when
  the window crosses 900 logical pixels. Narrowing a selection of two or more
  rows to one whole row returns to that row's ordinary single editor.

Bulk actions:
- Delete/Remove: Tasks offers Delete in the bulk editor opposite Cancel/Save;
  Food had no bulk Remove. Fixed: the Food bulk editor offers Remove (confirmed)
  for selected active containers and Restore for selected deleted ones, each one
  host command.
- Field pattern: Tasks uses an inline Apply checkbox per field, applies a field
  when edited, clears it when applied blank and marks disagreeing fields Mixed;
  Food used separate Apply rows plus Clear buttons. Fixed with the shared
  `presentation/bulk_apply.dart` control and Mixed hint.
- Fields offered: Tasks excludes title and notes (per-item collaborative text);
  Food now offers every descriptive field except Expiration. Deliberate: each
  follows its own goal (Food unifies one product's entries; expiration stays per
  container, as the household specified).
- Reorder: Tasks only. Deliberate: Food is ordered by expiration, not by hand.

Exit:
- Both exit on Clear Selection, deselecting the last row, closing an editor
  (after resolving any dirty draft), and after a bulk command. Escape clears a
  selection in both (Tasks' existing shortcut; Food since 2026-10-29), resolving
  an open editor's draft first; without a selection it dismisses an open editor,
  following its normal draft guard.
- Item (l) shares `retainVisibleListSelection` for **view recomputation**:
  retain visible rows (task IDs; Food row identities), drop hidden ones, always
  forget hidden range anchors, and preserve the captured selection while an
  editor is open. Pruning to zero visible IDs
  does not exit explicit selecting mode; expanding the view does not resurrect
  IDs already pruned. This did not change Tasks' input/filter handlers.
- Native audit of `5721659` (2026-10-28): Tasks' search-input and Clear search
  handlers closed the guarded editor and cleared selection, even when all
  selected rows still matched, and Food was made to match. Item (l)'s retention
  intent disagreed; the household approved the recommended follow-up on 2026-11-12:
  "Tasks and Food keep selected rows that remain visible when Search changes".
- **Search keeps visible selected rows (request, 2026-11-12).** Typing in or
  clearing Search, in both sections:
  - When every selected row (or the plain-edited row) still shows, nothing
    else changes: no prompt, the same editor keeps its draft.
  - When it hides some, the open editor's draft is resolved first; Cancel /
    Keep editing restores the previous query with the draft and selection
    intact. Hidden rows then leave the selection, the hidden range anchor is
    forgotten, and a wide pane swaps in place to edit the rows still shown
    (two-to-one returns to that row's single editor, as a gesture does).
  - When it hides all of them, selection ends, since a wide layout shows no
    count for an empty selection. Rows hidden by a search are not restored
    when it widens again.
  Tasks' own filter controls still clear selection explicitly; Food's view
  menu and More filters keep the shared recomputation policy above.
  Regression coverage: `test/food_selection_retention_test.dart` and the wide
  cases of `test/selection_layout_parity_test.dart`.

Undo:
- Every bulk command is one Undo action in both sections: Task bulk edit/delete/
  reorder, and Food bulk Save, Remove and Restore. Consistent.
  `food_bulk_edit_fields_test` proves one Undo restores every selected container
  for a five-field edit, and that the edited and undone states replay identically
  in a reopened and a fresh profile. Undo history itself is session-local
  (ADR0018), so it does not survive a restart by design.

## Row-level Food selection (request, 2026-10-29)

The request: "Food selection = row-level, like Tasks: remove selection checkboxes (no
column shift); a selected row means all containers currently in it, so a
container that joins a selected group is included and no partial state/'3 of 4'
display exists; the bulk editor shows the live container count. Add 'Move some…'
to the Food row ⋮ menu."

- Goal: selecting a Food row means "this food", not a snapshot of container IDs,
  and splitting a row takes one action.
- Method: the page's selection holds row identities (`FoodGroup.rowKey`:
  product, description, expiration, retention, location and deletion status,
  the same identity rows are grouped by). `FoodState.rows` resolves each to its
  current containers whenever they are used: the compact count, the editor
  title, Save, Remove and Restore. The shared `nextListSelection` rules run with
  one member per row, so gestures, ranges and two-to-one behavior are unchanged.
  One selected row opens its single editor, which also follows the row; a
  plain-click edit keeps its observed containers, as before. A pending-save
  retry reuses the containers its first attempt sent (exact host retry).
- A row whose containers all left contributes nothing; a selected row that is
  still populated but newly hidden is refused, as hidden IDs were.
- Rejected: keeping exact IDs and auto-adding arrivals (still needs a partial
  state when containers leave), and keeping the checkbox without tristate (still
  shifts the row when selection starts).
- Move some… (row ⋮ and secondary click, active rows with two or more
  containers): how many, 1 to the current count, and a new Location. It is the
  existing Location `changeDetails` over that many current containers, so the
  canonical format, storage semantics and Undo (one action) are unchanged.
  Allowing the full count avoids an error for "move all of them", which is the
  same as editing the row.

## Responsive regression coverage

`test/selection_layout_parity_test.dart` runs both sections at 390, 899, 900 and
1400 logical pixels, including single/multi selection, last-row deselection,
Search retention and its draft guard, narrow Edit/Cancel, resizing and guarded Select
matching. `integration_test/selection_layout_parity_workflow_test.dart` repeats
these workflows on native Linux and is registered in the main native CI suite.

## Compatibility and performance

No record, schema or Undo meaning changes: row-level selection only changes
which containers the page sends, and Move some is an ordinary Location edit,
registered as `food.moveSome`/`.undo` (see
[performance gate](performance-gate.md#food-move-some-prospective-coverage-2026-10-29)).
A bulk edit is the existing Food edit
operation with an explicit field list, already able to carry name, brand, size,
location and retention per container. Bulk Remove/Restore reuse the existing
remove and restore-batch commands. The `food.details.3` benchmark now measures
and asserts the full five-field edit the editor can send; its limits are
unchanged, and no new benchmark label is needed.

### Completion and stale selection (request, 2026-10-30)

A successfully completed Task leaves the selection, like a deleted Task; other selected rows remain. The last completion ends selection mode. An undisplayed selection editor is released first, so its completed-task snapshot cannot become a modal when selection ends. A subsequent selection gesture drops any hidden IDs before applying the gesture, even if an editor retained a snapshot. Existing post-editor visibility guards still refuse changed or invisible bulk targets. Food already intersects new gestures with its current visible row keys.

Keyboard Up/Down reveal the complete target row, including at 320dp and 200%
text. Full-width pinned heading paint must not distort row reveal coordinates;
Tasks and the matching Deleted section in Food Search share this requirement.

## RC119 Food Search focus correction (2026-11-14, local)

UX brief: Search answers which rows match while preserving the selected visible
survivors. Narrowing a wide bulk selection to one keeps the existing single-editor
pattern; the next action is to finish typing the query, not edit the food name.
No controls or layout change. Search-triggered editor replacements therefore
suppress both scope and field autofocus; explicit row/Add actions retain it.
The dirty-draft decision and hidden-target pruning rules are unchanged.

The blocked build119 Android capture showed Search `Rece` and Food name
`RC117 Receipt birthipt`: the replacement single editor's autofocus took the IME
connection midway through `Receipt`. Tasks uses the same two-to-one transition,
but its task editor has no autofocus request, so no Tasks source change is needed.
Regression coverage sends continued input through the active text connection
without tapping Search again, checks its focus/query and unchanged food name,
and verifies that widening Search does not resurrect the dropped selection.
The native Linux counterpart uses xdotool input against the active window.

This source correction invalidates the old candidate identity's qualification:
prior q20 PASS is historical evidence only, not qualification for this diff.
Exact changed-artifact Android/GTK acceptance remains release-owner work; no
publication or stable118/live-data changes are authorized by this local fix.

Local verification uses Flutter 3.47.5/Dart 3.13.4 with the pinned SDK on PATH,
localhost proxy variables removed, and the prepared native text library.
The complete Flutter unit/widget suite passed **1,927 tests**; changed-file Dart
analysis and formatting passed. The dedicated native GTK selection-retention
workflow passed **2 tests**, including real xdotool typing after pruning.
The initial full-suite invocation lacked Dart on PATH for two startup fixture
subprocesses; both passed on rerun and the corrected full-suite run passed.
The initial GTK build hit an unwritable shared `/tmp` Rust cache; a private
`TANDEMLOG_TEXT_TARGET_DIR` resolved it without source changes.

Visual check: reviewed the supplied blocked candidate's actual Android PNG,
including `Rece` in Search and `RC117 Receipt birthipt` in the editor. The
changed-source native GTK synthetic-fixture capture shows focused `Receipt`
Search; its 640×480 window capture crops the wide editor offscreen, so unchanged
name and exact surviving target are established by test assertions, not claimed
from that crop. This is local debug workflow evidence, not Android candidate
acceptance or a replacement for the release owner's exact-artifact walkthrough.

All locally identifiable Food/shared-selection native tests then passed:
**139 GTK tests** in 21m56s. A temporary grouped runner registered all 24
`integration_test/food_*test.dart` entrypoints plus selection-layout parity and
header-selection entrypoints, each in its own group. This avoids the local
multi-executable launch failure observed when passing several integration files
to one Flutter command. The runner was removed from the checkout after the run;
no CI configuration or declared release/performance cases were changed.
The final full-suite and grouped-native logs are `/tmp/rc119-all-tests-final.log`
and `/tmp/rc119-native-aggregate.log`; the temporary runner is retained at
`/tmp/rc119_changed_area_local_test.dart` for inspection/reproduction.

## Search range-anchor regression (2026-11-15)

Search narrowing a wide Food selection to a single row returns to its ordinary
editor, but must not turn that surviving row into a new range anchor. A hidden
anchor stays forgotten after clearing Search: Shift-click then selects only the
clicked row. An anchor that remains visible still starts the range. Ordinary
single-row editing establishes an anchor as before. This applies the existing
hidden-anchor rule, not a new selection model. The regression workflow starts by
plain-editing Rice, Ctrl-selects Beans, searches Rice, clears Search, then
Shift-clicks Milk; compact-only coverage missed the wide editor transition.
