# Food RC3/build68 — exact Android acceptance handoff

The first candidate38152037169 at `16cb07d` fails unit fixtures before signing.
Replacement38153414378 at `1bd746e` exposes a native Undo-finder ambiguity and
reaches the Linux40-minute deadline; signing is skipped. Both are ineligible.
The reviewed fixture correction targets the Snackbar action; its actual Linux
native case passes in25 seconds. A Linux-only55-minute allowance keeps every
existing gate. Application/native/dependency source is unchanged.

Build65 candidate38156985011/source3c16234 failed Linux startup smoke after
other Linux gates, with owner signing skipped. Its Windows artifact is retained
historical evidence; visible window/model checks do not establish admitted UI.
Fixture-only initialization and preserved failure diagnostics address the seeder
mismatch without weakening production admission. Approved width, desktop menu,
Add another… and picker-phase changes supersede that source. Build66 then fails Windows synthetic SQLite fixture cleanup before signing;
a reviewed fixture-only close correction and monotonic code67 address that error.
Linux build66 also ends155passes/3 native fixture failures; build67 is cancelled
because those failures share source. Build68 preserves approved app/UI code,
uses reviewed bounded navigation readiness and visible-character Retained bounds,
and passes the targeted local native/widget checks with qualified capture evidence.
Full [build68 candidate38169726969](https://github.com/reddraggone9/tandemlog/actions/runs/38169726969) uses exact source `8c6ee23c78232094715b9bf79f9d3be54b3b522a` and is terminal5/5SUCCESS. Frozen-source, final editorial, original archive/member, signer and desktop lifecycle checks pass. Use the verified original APK without rebuilding:

- Android artifact ID: `11714269945`; original ZIP31,115,048 bytes, SHA256 `b21231f0991405e56e1588ce316e3a483abf23c059eb61395953c4c611449bd1`.
- APK67,099,301 bytes, SHA256 `19bfdaa8052c8522cc5e142bdcd2e92a7ee13ea81705714b7e87b63c85c58f0c`.
- Package `com.reddraggone9.tandemlog`, version `2026.10.4-rc.3`, code68, nondebuggable; armeabi-v7a/arm64-v8a/x86_64.
- Owner certificate SHA256 `0a39694089338ce29d9b5407a58d16b819621c9697e15830679a4fee24d49b2d`.

[Exact handoff and original identities](../../evidence/toolbar-2026.10.4-rc.3/candidate/build68/exact-parent-handoff.json) and [independent final review](../../evidence/toolbar-2026.10.4-rc.3/candidate/build68/build68-final-independent-artifact-review.json) retain source-bound evidence. Parent owns installed Android acceptance and publication after fresh quota; no further cloud downloads or cleanup are needed.
This document does not claim installed
Android acceptance. [Source evidence](../../evidence/toolbar-2026.10.4-rc.3/README.md)
retains failures, attributed actual checks and independent reviews.

Use disposable synthetic data and the locally coordinated fresh trial only.
Keep live synced data and the old trial/receipts intact. Existing initialized
synthetic RC2 workspaces with numeric contents can exercise retained-data upgrade.
An old uninitialized manifest or any all-null Food history/protected receipt
requires a distinct fresh path, workspace/profile identity and immutable Full
plan. Do not rewrite payloads, receipts, hashes or folder-to-UUID bindings.

## Fresh importer preparation

Create an empty authorized folder without `tandemlog-space.json`. Open it through
the admitted current profile owner and installation writer:

```dart
final engine = NativeTextEngine();
final tasks = await TaskStore.open(
  folder,
  privateRoot,
  profileDatabase: admittedProfile,
  writerIdentity: settings.writer,
  textEngine: engine,
  initializeNewWorkspaceText: true,
);
final food = await FoodStore.open(
  folder,
  profile: admittedProfile,
  installationWriter: settings.writer,
  space: tasks.space,
);
```

Retain the engine for the store lifetime and close Food/Tasks before disposing it.
The ordinary checked initializer must finish before Food import; do not write a
manifest or text baseline directly. Prepare a new immutable plan using returned
`tasks.space`, a fresh import UUID and unchanged source provenance. New Full
contents are explicitly `{numerator: 1, denominator: 1, unit: null}`; explicit
fractions/measured amounts remain exact and blank nominal size stays independent.
Call `dryRunImport(plan)` before the separate authorized `commitImport(plan)`.
The [import contract](../food-import-contract.md) retains exact retry and receipt
rules. This recipe does not authorize a live import.

## Focused installed checks

1. Bind the verified original APK hash, package, owner signer, RC3 version/code68
   and nondebuggable state. Upgrade an initialized synthetic RC2 profile and
   check retained settings, SAF grant, writer, Tasks/Food IDs and canonical bytes.
2. Create a genuinely new synthetic folder/user through the actual app. Capture
   and edit a task, confirm Settings has no shared-text setup tile, then cold
   reopen. Check initialized text remains editable and navigation/cold replay
   appends no canonical records. Rehearse the updated private trial initializer
   separately against the new folder; report that evidence separately.
3. Compare Tasks/Food Add/Undo/Filter controls in both themes at normal width and
   320dp/200% text. Check shared target sizes/colors/vertical alignment, narrow
   icon-only and wide visible Undo, active6px filter dot and accessible labels.
   Check full account identity and working Settings access. Standalone Tasks/Food now share a centered1450px desktop content limit;
   preserve existing420px Task editor and narrow modal behavior. Android widths
   stay within the viewport.
4. Search across saved view/reason/Brand/Location filters using active and deleted
   matches. Check active order, sticky Deleted heading, muted struck deleted
   title and explicit Restore. Clear Search and verify saved filters return.
5. Type Brand/Location suggestions and arbitrary new text using the actual IME.
   Include suggestions drawn from deleted Food. Save/reopen and Cancel/Discard;
   check values are neither catalog-constrained nor forcibly normalized. Select
   multiple Brand/Location filters: OR within each field, AND across fields,
   empty field means any; Search bypasses them. In Retained, verify one flat
   expiration-sorted list with interleaved reasons shown per row. Select/clear
   reason filters, exercise empty results, and verify identical containers remain
   grouped while different reasons stay separate.
6. Select matching active containers and deselect one for a partial selection.
   Verify count, mixed Brand/Location initially untouched, field-specific Apply
   labels and explicit Clear. Save Brand only and verify exact selected physical
   IDs, unchanged Location/other fields and one Undo. Exclude hidden/deleted and
   later-arriving containers. Verify no-op/Cancel append nothing, and selection
   resets on Search/filter/workspace changes. Exercise newer peer field edits
   before Undo and confirm they survive.
7. Inspect expanded contents at320dp/200%: numeric Full/fractions/amounts,
   ordinal accessible actions, no visible opaque IDs or duplicate count, lower
   overflow/Inspect and48px targets retained. Confirm no Unspecified menu option.
   Check date label/value insets with an empty focused field and a populated
   date; open the shared calendar and return/save without losing the selection.

8. Search retained/deleted Food and use the expanded menu's Add another….
   Verify copied descriptive fields, blank focused expiration and retention,
   count1, required-date validation, Cancel/Back no-write behavior, one fresh Full
   container and source-preserving Undo. Deleted source stays deleted. Desktop
   secondary click/ellipsis parity is a Linux/Windows check, not mobile long press.
9. Hold the actual Android SAF chooser open: no app work-progress bar during
   choice, duplicate chooser blocked, normal Add enabled. Cancel/reopen/same-folder
   and permission/launch error recovery preserve current workspace and drafts.
   After another folder is chosen, actual validation/loading shows work progress;
   successful/cancelled/failed switch clears it. Recheck an intervening draft and
   cold reopen after a successful synthetic switch. Linux mock-channel adapter
   evidence does not establish actual SAF lifecycle behavior.

Record actual Android OS/device, exact APK, observations, canonical/integrity
checks and a demonstration with Show taps. Restore synthetic test settings and
stop temporary services. Linux source/component evidence, old RC2 acceptance and
static signing checks do not substitute for this installed affected-flow gate.
No unrelated historical matrix needs a new local rerun. Preview publication
remains held for accepted exact binaries and coordinator clearance; stable
promotion requires the household's acceptance.
