# Product behavior and milestones

## Current workspace and device names

[The coordinated-cutover decision](decisions/0031-coordinated-unified-cutover.md) shipped in stable 2026.10.7; the household authorized the live cutover on 2026-10-27. Current workspaces have no in-app upgrade wizard or timezone opt-in. Newly supported timezone names establish their required operation revision when first saved. Startup, draft selection and Cancel write no compatibility metadata; incompatible older readers must update.

Settings offers an optional Device name, up to80characters; blank clears it. The immutable short installation ID remains visible. Equal labels are allowed and do not decide ownership/deduplication. Existing validation, IME, keyboard/viewport reveal and one-shot route rules remain.

Tasks/Food share one admitted revision. Unknown complete required effects or corruption stop both sections. The current session retains exact uncertain-write/native ownership; restart forgets unfinished intent. Fully appended valid actions remain canonical. Drafts and session Undo stacks do not survive restart; recorded Undo and native text lineage do.

Converting a workspace written by 2026.10.6 or earlier is coordinated outside the app with frozen accepted copies, explicit writer mapping and immutable originals (see the README's upgrade note).

## Released local sections and Food refinements

Released in stable 2026.10.5. Each device remembers its last successfully visited Tasks/Food section. Unknown or missing preferences default to Tasks. Cancelled editor guards do not change the remembered section. Android Tasks/Food launcher shortcuts override that preference for an explicit launch and wait for workspace and user setup. Fresh newer requests take precedence; Recents and activity restoration do not replay an old shortcut.

Food keeps Stock/Retained/Deleted choices. **More filters…** contains [Tags](food-tags.md) once a food has any, Brand and Location and, only in Retained mode, **Retention reason** with **All reasons** when empty. Search bypasses those filters. Add and Add another omit retention; Edit retains it. Secondary Food metadata and checklist notes use existing secondary colors. All supported packages share the existing green-square white-checkmark app identity. The Food Android shortcut uses the existing fridge glyph; Tasks keeps the checkmark. [Accepted rationale and alternatives](decisions/0021-local-sections-and-launcher-shortcuts.md).


The approved second capability is [food inventory](decisions/0014-food-inventory.md).
Its scope is separate from tasks. It uses production navigation and the shared
profile DB. Stock lists undated,
unretained Inbox food at the top, keeps retained food exclusively
Retained, and uses Filter for Stock/Retained/Deleted choices. **Search food** matches all food regardless of saved Stock/Retained/Deleted or
retention-reason filters. Active matches keep their ordinary ordering; deleted
matches follow in a separate sticky **Deleted** group, ordered by deletion
recency and visibly distinguished with explicit Restore actions. Equal active
and deleted descriptions remain separate groups. Searching never restores food.
Clearing search returns to the chosen view and reasons unchanged. The account
menu retains app-wide user switching and Settings. Expiration date text uses
local-calendar red/orange/yellow urgency thresholds with theme-readable tones for
active and retained food. Deleted rows use neutral secondary date text in Deleted
and all-status search; Restore returns them to the normal urgency colors.
[Food Stock refinement](decisions/0017-food-stock-and-toolbar-refinements.md).
Manual Food Add/detail editing requires
expiration using the shared Tasks date input/picker; undated records remain
readable, Cancel retains them and unrelated fieldwise edits preserve untouched
dates. Other descriptive fields remain optional without optional label suffixes.

## Responsive Food editing

Food Edit, Add and Add another use a side pane at section widths of at least
900 px and guarded dialogs below that width. Opening retains the outer content
cap and toolbar edges; inventory uses the remaining width. Resizing retains one
draft, caret/composition and focus. Row/section/workspace changes resolve it first.
Add another copies descriptive fields with count 1, blank focused expiration and
blank retention. At the same widths a bulk selection opens the bulk editor in the
side pane straight away, as on Tasks (request, 2026-10-28); narrower windows use the
selection bar's Edit and a dialog. Row Remove/Restore stays separate from draft editing. [Rationale](decisions/0025-food-responsive-editor-pane.md).

## Accepted direction

Settings shows the release version compiled into the running app, with a copy
action. Display/copy excludes the platform build counter. The row sits near the
bottom of Settings rather than occupying the task list; missing metadata or a
clipboard failure receives a contextual response. This is presentation-only.

Start and Due each pair a wider date control with a smaller always-visible
input labeled **Time**. A blank time retains date-only precision; focusing it
does not invent a value. The existing X clears time and retains its date.
Controls stack when width or larger text requires it. Tags and Assignee follow
all scheduling content, before actions, in single and bulk editors. [Layout rationale](decisions/0009-date-and-optional-time-rows.md).

Offline household task management first. Windows and Android are the first intended user platforms. Food inventory is the approved second capability; future modules include games, nutrition logging, and assisted input. Time tracking was [dropped](time-tracking-deferred.md).

The current section identity in the toolbar opens the Tasks/Food menu. Wide
layouts show its icon, name and downward triangle; sufficiently narrow layouts
show the icon and triangle with the full current-section accessibility label.
The menu always names both sections and marks the current selection. Counts,
filters, account identity and section actions retain their existing roles.
Switching resolves any active editor draft first; choosing the current section
leaves it alone. Food navigation and Settings remain available on its unavailable
screen. Both sections use matching toolbar action sizes and vertical alignment.
Tasks, Food and Media lay the toolbar out by width, text size and the person's
name only: the same controls sit in the same places and change (labelled or
icon-only actions, the person's name or initial, the section name shown or
not) at the same widths in all three; Tasks' count fits in room every section
reserves (request 2026-12-19, ux-principles 50).
Wide Add and Filter actions share an outlined style. Active filters use the same
small dot plus an accessible active-filter description, without numeric badges
or a layout shift; Food pauses every filter while searching; Tasks retains its existing active-filter conditions. [Approved rationale](decisions/0015-toolbar-section-navigation.md).

Tasks defaults to one full-width **Search tasks** input.
The toolbar's plus **Add** action switches it to **What needs doing?**; the
magnifier **Search** action switches back. Wide actions may show their names;
narrow actions keep full accessible descriptions and touch targets. An explicit
mode change carries the typed text into the other input and pauses Search while
in Add, keeping chosen filters ([ADR0034](decisions/0034-bounded-ux-refinements.md)
replaced the earlier clearing rule). Pending submitted captures retain their confirmation/
retry ownership and block the switch. Successful capture stays in Add for
repeated entry. Default Search does not summon the keyboard on section navigation;
deliberate Add focuses entry. Task-editor draft guards remain separate.
[Original rationale](decisions/0016-task-search-and-add-input.md).

The first slice was folder/user selection, capture, edit, complete, undo, persistence, and convergence tests. Recurrence, reminders, deletion, advanced dates, floating priorities, manual shared sorting, and other modules are outside this slice.

## Platform verification milestone M0 — remove platform uncertainty

With Flutter and provider-independent folder sync approved, use dedicated disposable test folders and the implemented platform adapter to prove Android tree selection and retained access; two-way file transport with a selected wrapper; replacement/reopen; reboot and process death; and no-internet hotspot behavior on the intended phones. Also launch a minimal Windows build and verify text input, folder selection and packaging prerequisites. Record versions and results. M1 implementation proceeds in parallel, but this remains a release acceptance gate. Failure prompts a product/transport decision, not an automatic broad-storage permission workaround.

## Completed initial milestone M1 — persistent shared tasks

- Choose/create a supported workspace namespace in an authorized folder. Detect existing workspaces and incompatible formats. Do not mutate unrelated files. Distinguish “saved locally” from transport status; never imply other devices received a change without evidence.
- Create/select a stable user ID and display name; allow switching users. This is attribution, not authentication. Default new task assignment to the active user; retain an all-tasks view.
- Capture a title rapidly; edit title and optional description. Completion removes the task from the active list. Offer immediate undo of that completion, targeting the completion operation so it cannot undo someone else's later action blindly.
- Keep initial ordering stable and simple (creation order with ID tie-break). Do not implement date sorting without date semantics. Avoid a generic database editor or future-module navigation placeholders.
- Persist acknowledged changes through restart. Never report a failed write as saved. Recover from a log write followed by cache failure without duplicating the command.
- Import two independent devices' edits, including duplicate and out-of-order delivery, and show the same materialized state after the same event set is available. Document the chosen per-field conflict rule. Rebuilding the cache must produce the same result.

The initial protocol covered this slice; the current [protocol](schema.md) extends it for M2. Do not revive the removed generic field-change draft.

## Acceptance evidence

Core tests cover shuffled delivery, duplicate completion/undo, different-field versus same-field edits, missing dependencies, restart, cache removal, truncated tail, file replacement, write failures and incompatible versions. Target acceptance still requires the two-device offline/edit/reconnect/restart script in [runtime QA](runtime-qa.md); local folder-copy tests are not phone transport verification.

For UI changes run and visually inspect capture/edit/complete/undo plus empty/error states and keyboard/touch layout. Include desktop and Android videos when those runtimes work. Native acceptance remains pending when only browser results exist; see [runtime QA](runtime-qa.md).

## Onboarding and everyday interaction

Follow [decision 0002](decisions/0002-onboarding-and-everyday-interface.md): explicit desktop Start with a default folder, secondary existing-folder choice, unchanged Android SAF selection, inline first user, local System/Light/Dark preference, compact filtered task count and automatic foreground imports. Workspace switching and opening are settings actions. No permanent refresh control or explanatory sync footer. Preserve capture/edit buffers and selection through incoming updates. Desktop Enter submits and Shift+Enter inserts another task line; Android Enter is a newline. Hardware Enter must leave active IME composition to candidate selection. Deliberate Add and supported keyboard submit actions finalize the visible composition and submit once. Failed capture retains unconfirmed content.

New desktop setup names the canonical folder `shared-data` under the existing application-support root (`%APPDATA%\com.reddraggone9\tandemlog\shared-data` on Windows; on Linux, `~/.var/app/com.reddraggone9.tandemlog/data/com.reddraggone9.tandemlog/shared-data` in the released Flatpak and `~/.local/share/com.reddraggone9.tandemlog/shared-data` for a native build; see [packaging](../packaging/README.md)). Sync only that chosen canonical folder, never its private parent. Saved selections are retained, with no automatic move or empty replacement. The earlier populated `data` default remains available after a settings reset as described in decision 0002. Android still selects an external sync-compatible SAF folder.

The explicit capture control uses a plus icon: **+ Add** when the entry has room at the current text scale, and plus-only on narrow layouts. Its accessible name is **Add tasks**. Keyboard submission, multiline splitting, composing-input handling and failure/retry behavior are unchanged.

Quick capture treats an empty or whitespace-only draft as ready for input.
Its embedded right-hand **+** (or **+ Add** when it fits) stays inactive,
with no empty-field error or Review errors action. Keyboard submission is a
quiet no-op that preserves the draft and focus. A nonempty overlong title
receives a local error from the suffix action; corrected input can be added
directly. Frozen pending capture retains its enabled exact **Retry Add** action
and accessible retry name. First-user setup and Add user likewise keep
Continue/Create user inactive for blank names, preserving name-length/IME
validation and pending setup recovery.

## Completed tasks and capture grouping

The Open/Completed choice in Filter defaults to Open. Completed tasks use the same rows with checked checkboxes; unchecking reopens the task. Task title/notes remain editable in either view, and assignee filtering applies to both. The active Search/Add input remains available in Open and Completed; changing filter choices preserves the same active input buffer. Toolbar Undo persists through snackbar expiry within the session; completed history remains independently accessible.

Reopening reverses the completion events this device has observed, using existing targeted undo records. A concurrent unseen completion survives; after sync the task can remain Completed and can be unchecked again. Retrying after partial failure reverses only remaining observed completions.

Inbox groups raw captures at the top, in shared manual order, until their first saved edit. New captures receive the first shared manual position, preserving multiline entry order; their initial rank survives leaving Inbox. A raw capture has no notes, tags or scheduling fields. Populated creations and generated recurring successors begin organized. Opening/canceling an editor, moving or completing a task does not count as an edit; Undo of its surviving edits restores Inbox. Completed browsing uses its viewer-local completion chronology, and reopening an unedited raw task restores its Inbox presentation. There is no separate never-edited flag. Inbox is a derived projection from existing events; cache replay updates earlier projections without rewriting canonical history. Manual reorder cannot cross Inbox and other groups.


Description previews use one ellipsized line with embedded whitespace flattened for display; whitespace-only notes reserve no subtitle. Titles wrap fully in the list. New title input stays one logical line, initially one visual line and growing to two with internal scrolling beyond that; pasted line breaks become spaces after IME composition commits. Historical multiline titles remain readable and are preserved on unrelated edits. Notes grow with content beyond three lines up to a viewport/keyboard-aware cap, then scroll internally; editor actions remain reachable. Settings exposes Theme/current choice, with System/Light/Dark radio choices and cancel without saving.

Title and quieter metadata are content-sized blocks in a wrapping layout: share a row when both fit, otherwise use subsequent lines. This is the household's approved comparison option B. It removes the fixed-width metadata allocation and forced narrow stacking without mixing title and metadata into one paragraph. There is no density setting; complete title wrapping, description preview and comfortable hit targets remain.

Settings **Check data integrity** is an explicit full audit of the current canonical chains and any retained previous-history baseline. Show a scrollable/selectable report with affected log, record and byte offset where known, and Copy report. It writes no canonical events or repairs, preserves drafts/edits/selection/Undo, and may import valid arriving records normally. Ordinary startup remains incremental. The report distinguishes consistency from authentication and remote sync; [ADR 0007](decisions/0007-canonical-history-integrity.md) specifies the limits.

## Milestone M2 — Markdown task parity (complete)

Separate start/scheduled/due dates with optional times and a shared Local or explicit IANA zone, spelling-preserving tags, shared relative manual ordering and all 37 observed recurrence forms. Keep date precision rather than fabricate midnight/end-of-day timestamps. Start must not follow due; derive date-only due as the exclusive beginning of the following day. The entire coupled schedule is one validated register, so concurrent field edits cannot produce an invalid hybrid.

Completion writes its successor proposal atomically. Recurrence uses the configured removal of scheduled date and places the successor before completed history. Reopening history preserves the successor; recompleting does not duplicate it. The compact list retains one preview line and full title wrapping; details remain in the editor. Notifications and general planner views remain out of scope. Renderer parity now requires the time-dependent visibility and effective-date ordering below.

See [ADR 0003](decisions/0003-task-parity-and-prerelease-boundary.md) for reasons, temporal/recurrence rules, event-clock correction and the explicit prerelease compatibility break. Private one-off migration tooling is outside the app repository and release scope. It validated domain-only round trips against a copied snapshot; tasks moved from Markdown to Tandemlog on 2026-10-04.


## Effective date and availability — accepted renderer parity

Open tasks appear when their start date/time has arrived; absent start means available. Completed history remains accessible regardless of start. The effective sorting date uses scheduled first, then due, then Someday. Optional minimum/maximum days-from-today bounds clamp this effective date, not the stored schedule or deadline. Minimum is applied first; maximum second. Contradictory bound pairs and duplicate reserved source tags are rejected. An undated minimum-only task stays Someday; an undated maximum becomes today plus that number of local calendar days.

Sort ascending by effective calendar day, then exact time; date-only tasks follow all timed tasks within that day. Stored manual order breaks ties, including between date-only tasks. Scheduled overrides supply both the effective day and its precision; an underlying due time does not turn a date-only scheduled override into a timed value. Group by local calendar date and weekday, with Someday separate. The household confirmed the precise-time extension: clamp the local civil day while retaining the time within that day; pinned instants are converted to the viewer's local zone. Date-only values retain their civil date and precision, without fabricated end-of-day timestamps. Start boundaries use the shared task zone when explicitly pinned, including midnight for a date-only start; otherwise they use local time. This retains the schedule invariant’s existing zone interpretation. This extension does not move a real deadline when a sorting bound changes.

The Today group also includes tomorrow's explicitly timed effective due/occurrence
values at or before the current instant plus 24 hours. Untimed tomorrow tasks stay
in tomorrow's calendar group. Tomorrow rows in Today retain their actual date
in Due/occurrence metadata. Effective sorting values and manual-move buckets
remain unchanged; the rolling-horizon boundary and local midnight refresh this
derived grouping without writing task records.

Completed tasks in both Completed and search's bottom section sort globally by
exact completion instant newest first. Headings and search metadata use the
viewer's local date, not Due or the completing device's calendar. Equal instants
use canonical selected completion-operation order, then immutable task ID.
Completed rows omit repeated date metadata in both Completed and Search. No time badge or
approximation marker is added. Reopen/Undo selects one surviving contribution
atomically; chronological rows cannot be manually reordered. See [ADR0035](decisions/0035-exact-completion-instants.md).

Recompute while the app remains open at the next availability or date-bound boundary, immediately on resume and time/zone changes, and after task/filter updates. These are derived views: no event writes or storage replay for clock ticks. Drafts and active editors remain intact. See [time-driven view implementation plan](time-driven-task-view.md) for adapter and validation requirements.

The household approved an off-by-default Show upcoming filter so future-start tasks remain accessible for editing without changing normal visibility. Keep it within existing filtering; no separate Upcoming or manual-sort view. Like the existing user/list filters, this is session state rather than a synced task fact: a new app session starts with upcoming hidden. Turning it on preserves task dates and makes future tasks editable; completion history already stays accessible.

Scheduled dates are intended as overrides for a repeating occurrence. Existing nonrecurring scheduled values remain valid and preserved; the editor shows a concise warning instead of rejecting or silently clearing them. Recurrence continues to anchor due-first, so a scheduled override does not shift the underlying cadence when a due date exists.

Date-sorted drag-and-drop is constrained to an exact effective date/time and precision bucket, matching the accessible move actions. Explicit midnight and date-only on the same day are different buckets. Invalid destinations must be apparent during dragging; no drag may silently change schedule fields or pretend to override automatic ordering. Revalidate source/target after concurrent updates and preserve the relative order of unaffected hidden/filtered tasks in the shared manual sequence. Moving A after B in `A, hidden, B` produces `hidden, B, A`: no hidden task is moved or edited, but its absolute index naturally changes. This is a relative insertion contract, not a fixed-slot permutation of the visible tasks.

For UI drag destinations, exclude the complete moving set and resolve the eligible visible neighbors. Both halves of an interior gap insert immediately before its later visible task. At the start insert before the first eligible visible task; at the end insert immediately after the last eligible visible task, ahead of its first non-moving global successor. Preserve global moving-block order and unaffected hidden-row relative order. A drop that leaves visible order unchanged authors no event and keeps existing Undo. The insertion marker and command share one plan; revalidate inferred neighbors with the current projection and clock at commit time. [ADR0024](decisions/0024-visible-task-drop-gaps.md) records the accepted policy; existing v3 event meaning and historical replay remain unchanged.

Ordinary-tag filtering selects multiple exact spelling-preserving tags, matching any selected tag and intersecting with assignee, completion and upcoming filters. Removable chips expose the active set; a fresh session starts unfiltered. Selected chips occupy a row above the full-width query in the shared tag control. Suggestions use an anchored dropdown outside the dialog layout, so query/result-count changes do not resize Filter. The dropdown is bounded and scrollable within the viewport/keyboard bounds. Options include ordinary tags across the current space, not scheduling-bound fields. Filtering never changes task data or manual order.

The single-task editor, bulk Add/Remove and Filter use the same tag control and space-wide suggestions. Search ignores case; choosing an existing tag preserves its spelling. Task editing and bulk Add can stage new tags; Save/Apply validates and commits them with the other draft changes. An unfinished query participates in the unsaved-change guard and must not disappear on Save or Cancel. Bulk Remove and Filter choose existing tags only. Bulk Add and Remove retain separate deltas, while Filter applies its selected set immediately. [Accepted shared-control decision](decisions/0012-shared-tag-input.md).

Dragging near the list viewport edge scrolls during the active gesture so off-screen peers are reachable. Eligibility remains restricted to equal effective date/time, including after scrolling, clock changes and incoming updates; invalid targets remain visible during the gesture. Stop scroll work when the drag ends/cancels, the app suspends or the workspace/view changes.

The everyday header uses one Filter control rather than permanent filter rows. Its single scrollable surface contains assignee scope, Open/Completed, upcoming and ordinary tag options. A nondefault-state indicator and Reset make current scope discoverable without repeating infrastructure. Reset restores active-user/Open/upcoming-hidden/all-tags; it never changes the active identity. The section icon/title/count and Add-or-Search/Undo/Filter/identity share a row when space permits; Search itself occupies the full-width input below it. Narrow layouts omit the title, use icon Filter and an account avatar, and show the count only when it fits; enlarged text can use two rows. Counts reserve both Open/Completed measurements, so switching status does not move controls. Current identity belongs in the top bar, with Settings in that menu; onboarding and recovery retain Settings access when no identity is available. This consolidates existing behavior to preserve vertical task space, not to add a general filter framework.

Date and Someday group headings remain visible while scrolling through their tasks. Each heading pins below the fixed toolbar and any compact selection controls; the next group pushes it away. Search retains its Open/Completed section labels and existing date groups. A heading is one opaque, accessible header rather than a duplicated overlay. Drag edge scrolling remains available, but a pointer over a pinned heading cannot target a task obscured beneath it. This keeps date context visible without changing grouping, filters, ordering or stored task data.

Tag choice must scale beyond a short fixed list: selected chips and case-insensitive search over bounded lazy results support a larger inventory. Searching options alone does not change the applied set. Wide task rows place dates/tags adjacent to the title without reserving an empty column; narrow or enlarged-text layouts use secondary metadata. Titles wrap fully, important deadlines remain readable, and descriptions get one preview line only when present. These are responsive defaults, not density or sort-mode settings.

Within a day group, due/occurrence metadata shows local times and role labels without calendar dates or timezone labels. Pinned times are converted using the device zone observed for the displayed task view; floating times remain local. The editor retains original pinned zones and schedule values. Full start/scheduled/due dates remain in the editor, including dates different from the effective group because of overrides or bounds. This is display simplification, not deadline mutation.

A visible unavailable task shows a future start hint: “Starts 17:00” later today, or “Starts Oct 5” with its local time when explicitly set for a later date. Include the year across years; preserve date-only precision rather than inventing an explicit time. Passed starts and completed history have no start hint. This applies both to Show upcoming and to search results, replacing search's separate Upcoming line. Use the same resolved availability instant and time observation as visibility; update at the start boundary, viewer midnight, resume and clock/zone changes without task writes. Date context is intentionally shown only for future starts, superseding the earlier times-only preference for that case.

Task search is separate from filters. A trimmed, case-insensitive query matches titles or descriptions across the current workspace, including other assignees, future-start tasks and completed history. While searching, filter choices are paused and retained; clearing search restores them. Open matches retain date/manual ordering, with completed matches in their own bottom section. No query changes task facts, identity or workspace boundaries. Future matches remain identifiable, and constrained reordering cannot cross completion sections or effective sorting values.

List schedule metadata shows this occurrence's override when present, otherwise the base due value; it never repeats both. The editor calls the override “This occurrence” and explains that recurrence clears it without changing the underlying due cadence. Stored scheduled fields remain unchanged.

## Direct and bulk editing — RC4

Follow [decision 0004](decisions/0004-editing-bulk-actions-and-installers.md). Task rows open editing directly. Each row also has a separate menu immediately left of its far-right drag handle; right-click and Context Menu/Shift+F10 expose the same Add checklist and Delete task actions. These actions target that row even during multi-selection. Wide layouts show a side editor; smaller ones use a modal. Protect unsaved drafts across navigation and resizing; validate changes immediately. Delete is opposite Cancel/Save and requires confirmation. Occurrence controls appear for repeating tasks or retained override data.

Rows use selection highlights, with a separate completion checkbox and drag handle. Ordinary clicks edit one task; Ctrl/Cmd-click or long-press enters explicit selection and subsequent plain clicks toggle membership except that a plain click on the sole selected row is a no-op. Ctrl/Cmd-click or Space toggles it off; Esc/close closes. While any selection remains, wide panes stay mounted and swap editor content in place after the usual draft decision. Initial explicit one-item selection retains bulk intent; a later two-to-one reduction returns single editing in the wide pane, while compact selection stays active until Edit or clear; zero closes/exits. Shift ranges use current visible order, including different date groups for editing. Wide selection automatically opens a pane with count/Clear; layouts without the side pane swap selected count, Clear Selection and Edit into the fixed task-entry area above the scroll viewport. Keep the active Search or Add buffer mounted and preserve it while the selection overlay temporarily hides that same mode. Reserve the same area before/during selection at the current text scale. A deliberate mode change first resolves the task editor, exits selection and carries the current text/selection into the other input; Ctrl+F in already active Search exposes it and retains its query. Selection entry/exit does not insert/remove a row, move the pressed task or cover rows/drag targets. Search and Filter remain available while selected. Changing or clearing Search keeps the selected tasks it still shows (request, 2026-11-12): while all of them show, the selection and any open editor stay as they are; if it hides some, the editor's draft is resolved first (Cancel keeps the previous query), hidden tasks leave the selection and a wide pane edits the rest, returning to single editing when one remains; hiding all of them ends selection. No permanent selection button or second checkbox column. Dirty selection/target changes require Save/Discard/Cancel, retaining the old frozen draft and selection if validation or saving fails. Completion and drag gestures never change selection.

Bulk edits exclude title/notes, retain untouched mixed values and apply only explicit schedule/assignee/tag deltas. Validate the selection before writing and disclose any partial durable progress; preserve/reconcile remaining drafts for retry. Bulk drag retains selected tasks' global relative order and unaffected tasks' relative order within an exact date/time and completion bucket, even though edit selections may span groups. Absolute indexes can shift; filters never cause hidden-task move records. Confirmed deletion is a canonical tombstone, recoverable through session Undo while preserving history and independent recurrence successors; deletion belongs in the editor rather than a duplicate selection toolbar.

Bulk schedule and Assignee apply checkboxes expose their field names to accessibility services, including distinct Start/Due date and time names in both row and stacked layouts. They retain native checked, disabled, focus and activation semantics. Add tags and Remove tags remain separate labeled text inputs without apply checkboxes.

Bulk-modal save and delete failures appear beside the fixed actions, so a
bottom-scrolled draft does not hide a stale-selection rejection. Long messages
scroll independently within the available editor height; rejecting Save retains
the draft, focus and form scroll position. Validation stays with the heading or
relevant tag input. Single-editor and wide-panel placement are unchanged. An
extreme keyboard viewport whose enlarged actions already consume the entire
editor remains a constrained-layout limitation; see [runtime QA](runtime-qa.md).

## Session Undo and toolbar fit

Food retains its own50-action session stack for Add, details/date/brand/retention,
contents changes, Remove and Restore. Bulk commands occupy one action. Undo
withdraws only original operation contributions and preserves newer or independent
peer work, physical births and unrelated deletion tokens. Ordinary search, Filter,
section and app-wide user changes preserve history; successful workspace change
or restart clears it. Failed originals and inverses retain exact protected receipts
until fully admitted. Task Undo callbacks remain unavailable in Food. See
[Food Undo contract and downgrade recovery](decisions/0018-food-session-undo.md).

Follow [decision 0005](decisions/0005-session-undo-and-toolbar.md): at most 50 confirmed session actions, repeated toolbar Undo, native text Undo in inputs, quiet editing/reorder and brief completion/deletion notices sharing the same action. Completing a repeating task says when the next one is due: "Completed 1 task. Next due 2026-11-10." (or "Next starts …"; "Next occurrence scheduled." without a date or for several), in plain words rather than internal terms (request, 2026-11-03). Retract only the named operation, preserving independent later contributions. Checkbox Reopen retains recurring successors; true Undo of recurring completion retracts an untouched successor proposal while preserving independently changed or referenced successor work. Late-arriving work restores its protected successor deterministically. Restart/workspace change clears local action history. The checkmark remains in the task toolbar; the active name fits in full or uses an accessible initial avatar. Changes are attributed to the writing device, not a person (request, 2026-11-02); the read-only [Activity log](activity-log.md) shows them.


## Approved one-level checklists

The household approved title, optional notes, completion and order, one level deep.
Recurrence copies fresh unchecked items and preserves successor edits. Parents
with items show a compact completed/total disclosure, initially collapsed.
Expanded items appear below the parent in the list, outside its editor and drag
area. Items have independent Save/Cancel editing, within-parent reorder and
confirmed Delete with session Undo. Parent and item drafts remain independent.

Add checklist opens an empty expanded block and focuses bottom Add item; it
writes no canonical record until an item is saved. Parent disclosures expand or
collapse independently; there is no global checklist control in the Tasks toolbar.
Expansion is a local workspace
preference in the existing cache metadata; losing the cache resets it.
Unfinished items trigger a warn-but-allow parent completion dialog; incoming
changes renew consent before bytes are prepared. The operation stays guarded
while this dialog awaits a decision, without showing pending-write progress.
See [ADR0011](decisions/0011-one-level-checklists.md).

## Completion eligibility and reorder continuity — RC5 follow-up

An open repeating task cannot be completed when its computed successor preserves all three stored dates (start, due and this-occurrence override). A cleared override counts as a change. Sorting bounds/group labels are not inputs to this rule, and recurrence calculation itself is unchanged. The unavailable checkbox explains on tap, hover and keyboard focus. This prevents another identical scheduled occurrence; recording repeated same-period work is not a current requirement. Advancing, overdue and nonrepeating tasks remain completable. History reopening and Undo remain available. The store checks after ingestion and before append; accepted older history is never retroactively rejected.

Eligibility follows the completion day in the task's explicit zone or current local zone and refreshes at that zone's civil midnight, including DST, and on existing resume/clock/zone invalidation. A clock-only view change writes no event. Recurrence beyond the supported calendar range explains the need to edit the schedule instead of crashing the list.

Valid reorders retain the mounted single/bulk editor session, selection, draft controllers, focus and scroll. They do not ask to save/discard unrelated content. Bulk order tokens advance only across exact confirmed local moves that reproduce the observed snapshot; other changes retain the conflict guard. Undo of a move also keeps the editor, while Undo of content-changing operations retains the existing dirty-draft guard. Selection anchors are task identities: a subsequent Shift selection uses the anchor's current visible position after own or external order changes. Only an anchor that becomes unavailable/hidden/removed is invalidated.

The tag popup prefers below when enough usable rows fit, including one-row/empty results. It flips above only when needed by the actual safe viewport/keyboard bounds, not because the dialog footer happens to be close or the space above is larger. Visible suggestions expose their label, selected state and selection action outside the query scroll viewport in the accessibility tree. The bounded overlay may temporarily cover a footer; selection, Escape/Tab, outside dismissal or collapse exposes it without resizing the dialog.

Multiline capture presents one acknowledged update, not progressive line clearing. On failure it retains unconfirmed lines, using the original task identities for safe retry. Bulk creation, edits/tags, moves, deletion and operation Undo share validated multi-record appends; their crash semantics remain per-record rather than whole-batch atomic.


Task completion controls for repeating tasks use the household's approved repeat-checkbox v6 outline: an 18px square perimeter with a 2px stroke, rounded tails and filled tips. The vector occupies 18×26px so its intentional tip bleed is not squeezed into an 18px-height slot. The larger tips and clear gaps distinguish the arrows at normal size. It is centered over the native padded checkbox; focus, hover/touch reaction, checked state and assistive semantics remain native. Completed tasks use the same ordinary checked checkbox whether or not they repeat; reopening restores the open repeating outline. Unavailable completion uses the dimmed outline while tap/hover/focus still explains the guard. The separate repeating marker is removed to avoid duplicate information and an otherwise-empty metadata line. Full recurrence wording remains in accessible semantics and the editor. Completion never selects or starts dragging a row. This replaces v4 after hands-on feedback and the household's explicit v6 approval on 2026-10-02; no persistence or recurrence semantics change.


Keyboard metrics and the dialog's later viewport animation must not collapse an intentionally opened tag dropdown. Reveal the focused query against changed viewport extents, retain its text/selection and keep suggestions actionable. Deliberately scrolling the query out of view still dismisses the popup. Enlarged-text users can scroll partially visible options fully into view and select them; clipping alone is not reported as a crash.

Folder failures explain recovery in ordinary language. A missing file names the canonical file and suggests restoring it or waiting for folder sync; only actually denied access suggests selecting the folder again. Generic read/write failures report availability rather than assuming a revoked grant. Preserve independently confirmed partial progress, unconfirmed drafts and normal retry/integrity checks; human error formatting does not repair or discard canonical data. Framework/provider exception wrappers remain diagnostic causes, not task UI copy.


Keyboard completion retains native checkbox focus when the same task remains in the current view, including status regrouping in Search. A short pending write rejects additional completion commands without disabling the control and releasing its focus. Deliberate traversal elsewhere stays elsewhere; when the task leaves the filtered view, normal focus fallback applies. No async focus restoration steals focus from another control.

## Accepted historical recompletion

When a reopened old occurrence has an existing, independently initialized next
occurrence, completing the old task retains that next occurrence exactly. Its
edits, notes, schedule, tags, manual order, draft and scoped Undo survive; completed
or deleted children keep that status. Undo/reopen affects the old parent's
completion and keeps the existing child. Forward native recurrence retains its
approved completion-observed union. See the [policy and compatibility boundary](archive/historical-recurring-text-policy.md).


Food expiration is a calendar date only in the interface. Historical certainty
values remain readable in published records, but do not appear as controls,
labels or display-group distinctions. New additions make no certainty assertion;
edits preserve existing hidden values without rewriting history. See the
[Food compatibility rationale](decisions/0014-food-inventory.md#accepted-simplification-expiration-date-only).


### Approved RC3 Food editing refinements

Brand and Location remain optional free text. Suggestions come from exact nonblank existing values, including Deleted, and do not create a separate catalog. Each filter accepts multiple values: OR within a field, AND between Brand and Location; an empty field means any. Search pauses all saved filters and clearing it restores them.

Food and Tasks share one selection rule set ([batch selection](batch-selection.md)). Food selection is row-level, like Tasks (request, 2026-10-29): long press on any Food row, including Deleted rows, starts selection with that row. A selected row means the containers currently in it (same product, expiration, retention reason, location and deletion status): a container that joins the row while it is selected is included and one that leaves it is not. There is no partial or "N of M" selection state. Ctrl/Cmd-click toggles a row, Shift-click selects the visible range from the last selected row, and Space on the focused row toggles membership; the row's Select food accessibility action or Select/Deselect in the row Actions menu act like long press. Starting selection while the wide pane edits one group selects that group too, after the usual unsaved-draft decision. Further taps toggle group selection except a plain tap on the sole selected group, which is a no-op; long press never starts a menu or writes history. Filter → Select matching containers selects every shown row, including shown Deleted rows. Rows have no selection checkbox: the highlight shows selection, so entering selection shifts no layout. Esc clears the selection, resolving an open editor's draft first, as on Tasks. The search slot shows the selected rows' current container count, Clear Selection and Edit. The bulk editor's title counts current containers and updates as containers arrive or leave; Save, Remove and Restore act on the selected rows' containers at that moment, and a pending-save retry keeps the containers its first attempt sent. Plain-click editing of one row still targets the containers it observed when opened. The bulk editor offers every descriptive field except Expiration: Food name, Brand, Container size, Location and Retention reason. As in the Tasks bulk editor, each has an Apply checkbox; editing a field applies it, an applied blank field clears it (Food name cannot be blank), and fields whose selected values differ start blank as Mixed. Only applied fields that change some target are written; unapplied fields, Expiration and deletion state stay per container. Opposite Cancel/Save, Remove (confirmed) removes the selected active containers and Restore restores the selected deleted ones. Each Save, Remove or Restore is one Undo action. Changing the view or filters retains visible selected rows and drops hidden rows and the hidden range anchor, through the shared Tasks view-recomputation rule; pruning to zero rows preserves explicit selecting mode. Typing in or clearing Search keeps the selected rows it still shows, as on Tasks (request, 2026-11-12); a plain-edited row counts as selected, so its editor stays open while the row shows. When Search prunes a wide bulk selection into a new single or bulk editor, keyboard focus stays with the query so typing can continue; explicit editor-opening actions retain their usual autofocus. An open editor keeps its selected rows until it closes and refuses a workspace change or a selected row that became hidden. A workspace change and completed commands still clear selection. Expanding a view does not resurrect pruned rows. Cancel in the Food bulk editor closes the editor and exits selection entirely, as closing any editor does on Tasks (the household confirmed it on Android, 2026-10-30, [ADR0037](decisions/0037-food-bulk-cancel.md)); it does not retain a selection for another edit. Cancel and unchanged Save author no records. Exact pending-save retry remains owned by the host.

Tasks and Food share compact flat row surfaces with subtle dividers and hover, pressed and keyboard-focus feedback. Below600px row surfaces reach the content edges while internal padding and separate controls retain their sizes; wider lists retain16px outer insets. Shared search alignment and the1450px content limit remain unchanged. [ADR0023](decisions/0023-shared-list-row-surfaces.md) records this presentation boundary.

Food uses flat whole-container rows. Row tap/click/Enter edits the entire observed group; Space toggles its selection, as on Task rows. The dedicated button removes one container, or restores one in Deleted. The ellipsis and desktop secondary click share Add another, Select/Deselect, Move some… on active rows with at least two containers, plus Remove/Restore of the entire observed group. There are no expandable groups, contents controls, split-group editor or edit-count interface. Rows show name and container count, then expiration · location · retention reason, then brand · size. A linked product adds Open *store* link ("Open Walmart link", or the link's host for unknown stores) to the row menu, without another row button. [ADR 0022](decisions/0022-food-whole-container-rows.md) records the accepted scope, symmetric quantities and compatibility boundary.

**Move some…** (request, 2026-10-29) asks how many containers (1 to the row's current count; default 1) and a new Location, using the editor's Location suggestions, with errors beside each field: a count outside the range, or the row's own location. Move applies one Location edit to that many of the row's current containers, so they form their own row; it is one host command and one session Undo action. Moving all of them equals editing the row's Location. Retention reason is not split this way. Cancel writes nothing. This replaces Add another plus Remove one per container as the only way to split a row.

Historical fractions, measured amounts and conflicts remain readable with their original meaning, IDs and bytes; they are not UI choices or rewritten as full containers. New/imported containers retain the existing internal Full default. Existing all-null rejection rules remain. Development uses separate synthetic/trial folders and profiles.

Standalone Tasks and Food share a centered 1450px content limit and existing
padding. Task side-panel/modal breakpoints and outer width stay unchanged.
Desktop secondary click opens the same Food group actions as the row
ellipsis. Add another… opens a normal prefilled Add draft from active, retained
or deleted search results: copied name/Brand/size/Location, blank focused
expiration and retention, count 1. Submission uses normal validation and creates
a fresh Full container; Cancel/Back write nothing, and Undo affects only the new
container. Deleted templates are not restored. See
[accepted workflow choices](decisions/0019-food-field-editing-and-contents-defaults.md).

A pending native folder chooser has its own duplicate-dialog guard. It does not
show running-work progress or disable ordinary Add actions. After choosing a
different folder, guarded validation/loading uses the normal busy state and
progress. Recheck drafts and active workspace before committing the switch;
Cancel, same-folder selection, errors and stale results preserve prior state.

Retained shows one flat expiration-sorted list with each row’s retention reason.
The existing reason input and autocomplete filter items directly. Physical
container grouping still includes the reason; rows remain flat.
Search bypasses saved filters and includes Deleted; clearing Search restores
the selected reasons.

## Form feedback and scheduling guidance

The accepted [field help and validation decision](decisions/0026-field-help-validation-and-occurrence-due.md) applies neutral fresh actions, local blur/review errors and synchronized revealed-error and action state after committed corrections across Task/Food/checklist/setup/user forms, with the approved simple-input exceptions above. Task field guidance is in one scrollable help surface. This occurrence shares the responsive date/optional-Time pattern. The same decision records the approved existing-occurrence-to-Due conversion, conflict preservation and accepted prerequisite-removal interaction. These shipped in stable 2026.10.7.

### Food products (stable 2026.10.9)

Settled by the household on 2026-10-27; rationale and method in [Food as products](food-products.md). Containers belong to a product; existing containers belong to the product their name/brand/size describe, so rows look the same after the upgrade. Rows group one product's containers with equal expiration, retention and location. Name, Brand and Container size edit the product, so a fix reaches every container of it; the row editor says "Also changes N other containers" when there are any, and renaming into another product's exact description merges the two ("Merges with N containers of …"; one Undo). The bulk editor's Name/Brand/Container size edit the selected products the same way, so applying one name unifies them. The row editor adds Store link (with an open button) and Keep at least, and shows "Last … · store · date · typical …" once purchases exist. Products below Keep at least enable a Running low view in the Stock/Retained/Deleted menu and a warning dot on the closed filter button. That view has product rows with name and warning-colored "1 of 3", then brand · size, plus a store-link button named for the store ("Walmart") and Add another; no container expiration/location/retention line. There is no low-stock section in Stock. When the low set empties, the active view falls back to Stock. Add suggests existing products and joins one whose description matches, ignoring case. Receipt imports (Vex's YNAB workflow) link recent hand entries of the product and create the remaining purchased containers in the Inbox. Food rows support Up/Down focus and Shift+Up/Down range selection; at pane widths a selection opens the bulk editor in the side pane. Older installations stop with "Update the app" once a product record arrives.

### 2026-10-26 Food and date-entry refinements

Deleted Food rows can open the ordinary editor, including deleted search matches.
A details Save leaves all tombstones intact; Restore is separate. The editor keeps
its observed physical IDs and deletion context, refusing a peer status change
rather than retargeting the draft. Add another copies corrected values but still
clears/focuses expiry and creates new containers. Deleted rows can join a bulk selection.

The shared civil-date picker opens from the date field, which remains the place
to type a date; the dialog itself has no text-input mode. Its header reads
"October ▾ 2026 ▾ ‹ ›": ‹ › page months; the month opens a 12-month grid and the
year opens the year list, where a picked year shows that year's month grid. Both
grids replace the day grid in the SAME dialog, and picking a month returns to the
day grid. Back/Escape returns to the day grid before closing. Narrow dialogs show a
three-letter month, shrinking only those header labels (never below 100%) if the
month, year and paging would otherwise not fit. The dialog is sized to its
content. The selected year is initially visible at100/200% text;
a month jump seeds that month with the currently selected day clamped to its valid length. Only
calendar OK commits the draft date; Cancel dismisses the picker without changing the draft.
The jump is shared by Food and Tasks, with the same owner-lifetime/picker guards.

Completed rows do not repeat the completion date already shown in their heading, in the Completed view or in Search, where completed matches are grouped under the same viewer-local date headings.

See [ADR0035](decisions/0035-exact-completion-instants.md) for required revision3 completion instants, offline cutover approximation, viewer-local Completed/search chronology, and unchanged recurrence/Undo.
