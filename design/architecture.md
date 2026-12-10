# Architecture

## Unified action authority

[ADR0031](decisions/0031-coordinated-unified-cutover.md) replaces old live Task/Food backends, in-app conversion and a separate timezone floor. UnifiedHistory owns current admission and writes; TaskStore/FoodStore stage both projections in one private transaction before publication. Physical action positions and logical effect IDs are distinct.

The host observes one committed revision and shared health; unknown complete semantics, conflicts and corruption stop both sections. Unchanged semantic slices retain identity. Native text owns character identity/selective Undo, not sync or durable unfinished intent.

Canonical records decide what survived restart. Exact unfinished bytes and prepared native handles remain process memory only. Read-only probes do not clean tails; provider adapters expose explicit safe owner-suffix truncation without replacing a committed prefix. [Storage](storage-and-sync.md) and [schema](schema.md) specify that boundary.

Historical normalization stays in an external one-time tool with frozen readers and prefix replay-equivalence checks. Current profile adoption preserves simple settings and resets other local state; it does not rescue intent or orchestrate live conversion. This boundary shipped in stable 2026.10.7 (build 101); the household's live cutover ran on 2026-10-27.

Status: accepted direction; see [ADR 0001](decisions/0001-client-and-storage.md) and [implemented schema](schema.md).

## Boundaries

Use a modular monolith. Start with ordinary Dart modules; extract packages only when dependency boundaries or build targets benefit.

| Area | Owns | Must not own |
| --- | --- | --- |
| Tasks domain | Commands, invariants, task/user state, deterministic projection | UI framework, SQLite, filesystem, model calls |
| Application | Use cases, current user/workspace, durability workflow, command IDs | OS-specific APIs or duplicated domain rules |
| Persistence/sync adapter | Canonical records, validation, ingestion, private cache, recovery | UI behavior or transport-defined conflict rules |
| Platform adapters | Desktop paths, Android URI trees/grants, lifecycle, later notifications/capture | Task or quantity semantics |
| UI | Rendering, input, navigation, accessible feedback | Direct SQL/log writes |
| Agent interface (`lib/agent`, `bin/tandemlog_cli.dart`) | Headless CLI/stdio MCP: registry, argument validation, revisions, dry runs/plans, whole-action Undo | Its own write semantics; GUI profiles or writer identities |

The second executable `tandemlog-cli` runs without Flutter UI. It and the app open
workspaces through the same `application/workspace_session.dart` sequence and call
the same store methods; each agent identity is its own installation with a private
profile ([agent interface](agent-interface.md), [ADR0036](decisions/0036-agent-interface.md)).

Inject time, IDs, storage and platform services at boundaries. Commands produce validated domain events; incoming events use the same versioned deterministic projection semantics, not current UI validation or current wall time. Keep diagnostics available even if a workspace cannot safely open for writing.

RC4 extracts single/bulk editor draft ownership into `presentation/task_editor.dart`; host navigation owns editor-session identity and dirty-close routing. Shared `presentation/tag_input.dart` owns focus and anchored suggestion geometry; its host owns selected values and query drafts. `presentation/tag_filter_picker.dart` is the thin Filter policy wrapper. `domain/bulk_task_edit.dart` describes explicit functional patches and per-task results, while `TaskStore` serializes validation/durable writes. UI passes target/context guards, never writes SQL/logs. A validated bulk command commits its effects in one canonical action; incomplete bytes expose no subset. Main still combines workspace/filter/selection/drag orchestration; extract a focused controller when concrete duplication or another workflow warrants it, rather than a generic framework.

Food's page owns one keyed session and captured command/target origin.
FoodEditor owns controllers, validation, one-shot Save and coalesced close through
responsive reparenting. EditorSurface shares only geometry and modal containment.
Host editorDone observes input disposal. Auxiliary-route readiness and revision
guards protect navigation without new persistence or routing authority in the
form. [ADR0025](decisions/0025-food-responsive-editor-pane.md).

The text integration released in stable2026.10.2 adds `application/task_text_session.dart`
for captured private drafts and `application/text_save_command.dart` for exact
canonical receipt/commit orchestration. `storage/text_cache.dart` validates and
materializes native field checkpoints in the same disposable SQLite cache.
Bounded process-local immutable-record/proof memos belong to storage/text
resolution, never editor/Undo ownership; every reused checkpoint must match the
independently verified native state.
The current shared-history redesign replaces per-prefix inherited packet arrays
with immutable original-operation references. Resolver admission shares original
claims and incremental unowned native documents; its bounded pool carries sparse
historical checkpoints. Memo entries carry visible summaries and references.
Original authority is retained once separately from disposable cache budgets.
New reference proofs and compact SQLite reference rows now avoid inherited BLOBs
and operation-ID arrays per occurrence; exact editor/receipt state is reconstructed
on demand. Adapter1 proof/checkpoint meanings remain supported. Full observed-prefix
scans and warm command costs remain scaling work; this is not a constant-latency
claim. Native keystroke `edit`, `composition`, `anchor` and remote `apply` calls
mutate the live replica and then run the same per-owner and global admission; a
rejection rebuilds the exact prior replica from its retained replay. They no longer
replay the whole session per call (O(history), about 5 ms at keystroke 4000 on desktop
release), so their cost tracks the field's state instead. Save/prepare, owned
receipts and Undo still verify the full session replay once per call; per-call
O(state) encodes/admission and a cold adapter1 `TextCache` rebuild that applies one
packet per call remain scaling work. Independent review and exact platform acceptance completed for that stable
release;[the stable receipt](../evidence/stable-2026.10.2/README.md) records them. See the
[implementation evidence](../evidence/production-text/shared-history/README.md).
`text/native_text_engine.dart` owns typed FFI handles and bounded exact packets;
the single Rust implementation owns character identity and selective Undo only.
Domain context/actor claims and required event validation stay in Dart. See
[ADR 0010](decisions/0010-collaborative-text-adoption.md) for the legacy baseline,
offline new-task exception and historically attributed implementation gates.

Media (unreleased, [media.md](media.md)) is the third module on the same action history and profile queue: a pure incremental projection (`lib/media/`), `MediaStore` opened by `WorkspaceSession` after Food, its own effect kind and families, no private tables and no cross-module operations.

The approved [Food inventory module](decisions/0014-food-inventory.md) retains its pure physical-container projection and shares current canonical action history and the app-owned SQLite queue with Tasks. Future games and nutrition remain separate domain modules with explicit integration commands. A food entry that deducts stock is one logical operation, with linked idempotency and reversal rules, rather than two UI callbacks. Shared foundations should stay small: workspace/user identity, event envelope, quantities where needed, and adapter contracts. No plugin engine, universal entity/field store, generalized CRDT framework or microservices now.

`application/food_undo_history.dart` owns bounded session-local original receipts;
the host records/pops complete confirmed actions and retains pending save/inverse
packets. `FoodStore` owns immutable preparation, admission, exact-byte recovery
and selective durable inverses; the pure Food projection owns retraction meaning.
The histories remain separate from Tasks. See[ADR0018](decisions/0018-food-session-undo.md).
Shared `presentation/task_toolbar.dart` owns responsive geometry and header
insets without module semantics. `presentation/toolbar_action.dart` owns common
20px Add/Filter glyphs,24px Undo, minimum48px action targets, outlined wide
actions and the existing6px active-filter dot. Native popup menus remain the
sole input/focus/semantic owner of their decorated trigger. The host supplies
progress state, placed after either section header; section labels are measured
as actually rendered. Module callbacks, filters, counts and identity eligibility
retain their own inputs. `presentation/civil_date_input.dart` owns date typing/picker presentation
and focus (its calendar is the recorded Flutter fork in `presentation/calendar_date_picker_fork.dart`); Task/Food editors retain their distinct validation and draft ownership.

The isolated checklist component keeps membership/order, item kind and durable
descendant protection in `domain/checklist.dart`. `storage/checklist_store.dart`
shares the existing TaskStore command/ingestion transaction as a focused part;
it owns parent/anchor admission and native copy-proof validation. Item title/notes
reuse item-scoped native contexts and receipts without new Rust or dependencies.
The native-enabled Task projection aggregates items under their tasks, while the ordinary
task list excludes item rows. Immutable-prefix baseline selection and live
selection use the same pure descendant-protection rule. Editor captures and local
item writes check the containing task's availability; remote late work retains
normal deterministic restoration. The task list owns collapsed checklist disclosure and inline child panels;
children are outside parent selection/focus and task drag/drop geometry.
Reusable item widgets delegate durable commands to the host, using parent-,
workspace- and snapshot-scoped drag admission. Local sparse expansion entries
use the existing cache metadata and do not enter canonical history.
The host owns item capture/receipt lifetime independently from the parent draft.
`ChecklistCompletionCommand` reconciles a complete immutable item snapshot before
consent and again before preparation, renewing consent after incoming changes.
Exact Windows/Android acceptance completed before stable2026.10.2; see
[ADR0011](decisions/0011-one-level-checklists.md).

Checklist validation currently revisits existing completion prefixes during
reconciliation/commands. Impact: larger checklists add work to the separately
documented historical prefix CPU debt. Owner: Tandemlog implementation with the household;
exit: measured checklist native workflows meet the agreed device budget or a
bounded indexed verifier is independently reviewed. Revisit before another
checklist expansion or measured performance regression; do not claim linear
replay or open-ended optimization here.

## Trust and privacy

A selected user is not a security principal. A Syncthing peer that can alter the shared directory can fabricate another user's content; encrypted transport does not add application authorization or encrypt files at rest. Initially assume explicitly trusted household devices. Keep secrets, tokens and SQLite caches private. Before adding personal food/weight data, decide sharing boundaries; hiding a screen is not privacy. Workspace separation is simpler than field-level permissions on a shared log.

Model-derived content is untrusted input. A later ingestion adapter produces a proposal with source/provenance, uncertainty and structured fields. Deterministic parsing/validation and an explicit human acceptance step create normal commands. Never allow receipts or transcripts to issue tool calls, select arbitrary filesystem paths, invent IDs, or write logs directly. Keep imported strings inert in UI; bound attachment/event sizes. Uploads to an external model require an intentional user workflow.

## Growth and review

The app-wide profile owner released in stable2026.10.3 serializes workspace and settings work through one SQLite connection; task namespaces borrow it explicitly. Startup retains simple settings from recognized old profiles and resets disposable state before opening current adapters, and failed workspace switches retain prior UI/importer/Undo ownership. See [ADR0013](decisions/0013-app-wide-local-database.md) for the integrated local persistence boundary and completed acceptance. The Flatpak uses its private XDG profile (`packaging/linux/tandemlog`), with no automatic host-profile migration. Since stable 2026.11.1 the same database also holds the decoded canonical history as persistent rows ([history store](history-store.md)), so a warm start reads only bytes after each writer's sealed offset.

At each milestone, review dependencies, duplicated rules, error/recovery paths, UX consistency and actual performance. For every module addition, review cross-module transactions and compatibility before UI expansion. Record refactors and bounded debt; do not use “future flexibility” to justify unused infrastructure.

Food search is a read-only `FoodState.view` projection over all statuses when a
query is nonempty. It partitions active/deleted containers before descriptive
grouping, preserving active ordering and the existing deleted recency comparator.
The page uses the shared native pinned heading inside `SliverMainAxisGroup` for
its separate Deleted results; row commands follow the group's actual status,
never the saved view. Search pauses all saved filters without mutating them.
No record schema, replay, persistence, transport or native dependency changes.


Food selection and Brand/Location suggestions/filters are page-local projections. Tasks and Food compute selection changes with the shared `presentation/list_selection.dart` rules (rows owning one task or one group's container IDs); each page keeps its own visibility, editor and layout decisions. Both bulk editors use the shared `presentation/bulk_apply.dart` Apply control. Bulk Save captures an immutable physical-container list and explicit field names, then uses the existing host command, FoodStore batch append and single Undo receipt; bulk Remove/Restore reuse the existing remove and restore-batch commands. It introduces no catalog, record format or wildcard update. The page receives the admitted FoodStore identity solely to invalidate workspace-local selections and guard open drafts.

The RC-only unspecified contents branch is removed. Numeric fraction/amount encoding and existing frozen numeric record hashes are unchanged; omitted Add contents and import-builder contents default Full. All-null payloads fail decoding rather than changing signed bytes. Old import vectors remain frozen as rejection evidence; a new independently generated Full vector covers current identities and hashes.

## Section adapter (Android shortcuts)

The Android bridge emits only validated constant section destinations and monotonically sequenced delivery IDs. The existing application host owns readiness, coalescing, editor guards and successful LocalSettings persistence. Native shortcut publication and restored-intent suppression stay in the Android adapter; domain, canonical replay and sync remain independent. [ADR 0021](decisions/0021-local-sections-and-launcher-shortcuts.md) records the accepted boundary and alternatives.

## Shared form presentation

`presentation/form_validation.dart` owns structured field issues, reveal state, input anchors and stable review/submit/retry intent. Individual forms still own their domain validation, controllers, explicit bulk masks, captured commands and lifecycle guards. `domain/occurrence_due_migration.dart` proposes pure conversions; TaskStore owns fresh-snapshot guarded append and the application chooses the safe admission boundary. [ADR 0026](decisions/0026-field-help-validation-and-occurrence-due.md).
