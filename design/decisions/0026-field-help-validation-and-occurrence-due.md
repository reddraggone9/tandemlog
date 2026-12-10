# Field help, form validation and occurrence Due conversion

Status: accepted by the household on 2026-10-17; published experimentally in 2026.10.7-rc.1/build86 after full candidate and exact signed native acceptance. Shipped in stable 2026.10.7. [Publication evidence](../../evidence/prerelease-2026.10.7-rc.1/publication/README.md) binds independent reviews and public bytes. Separate standing ready-RC publication authorization applies after all gates; this decision does not authorize stable promotion.

## Context

The Task editor explained scheduling with terms absent from its controls. This occurrence used separate full-width fields, unlike Start/Due. Invalid input could disable Save while its explanation had scrolled out of view. Food, checklist, setup and capture used different validation policies.

## Decision

Pair This occurrence date and optional Time with the existing responsive date/time row. Preserve field identity, focus, selection/composition, explicit midnight, date-only precision and independent bulk masks. Stack at the existing measured narrow/large-text boundary and retain 48px controls.

Provide one accessible Task field help button beside the editor heading. The household accepted the editor header cleanup on October 17: single and bulk headers show only Edit task / Edit n tasks and accessible Help, without a repeated selection count or Clear Selection. Footer Cancel keeps its existing dirty-draft guard. The narrow list retains its selection count and Clear action, and Escape/Back retain guarded selection clearing. The Help guide uses Start, Due, Repeat, This occurrence and Sort-date bounds; remove superseded inline paragraphs. Closing help owns only its current dialog route and restores the previous editor focus. Remember the last attached input within this form before a mouse can focus the Help button. Done restores and reveals that input only on the current owner route; a newer focus change prevents stale scrolling.

Forms start with neutral Add/Save/Continue and no red pristine errors. Reveal field-local explanations on blur or deliberate validation. Known-invalid forms show Review errors in the same stable button footprint; it reveals and focuses the first erroneous input and explanation. Pristine partial typing stays quiet; active IME composition retains the settled error/action state. Once an error is revealed, a committed correction updates its explanation and the normal action together, including calendar selection and programmatic controller changes, without requiring blur or another Review. Review never writes, even if validity changes during its pointer gesture. Explicit commit gates still validate before commands. Busy actions are one-shot. Operational/partial-save failures stay beside actions; retries keep immutable captured intent and bypass reparsing frozen drafts. Shared presentation state does not replace domain validation or host ownership guards. Error growth must not move the primary action: Task and Food editor modals open vertically centered and then keep their footer where it settled, growing upward (the household preferred centering over RC.5's bottom anchoring, 10-27; `SettledCenterAlignment`); name-entry modals anchor their footer to the bottom; setup anchors its action group, and capture retains its embedded right-hand suffix action. On a very narrow viewport with enlarged text and the keyboard open, the existing compact fallback scrolls the whole dialog, keeping the first-error region and all actions separately reachable. This retains natural content sizing and scrollability without blank pristine error rows. Create-suggestion admission remains independently validated even while error text is hidden.

The household approved a bounded simple-input refinement on 2026-10-18. Quick capture,
first-user setup and Add user leave their normal action inactive for
empty/whitespace-only input, show no empty-field error or Review errors, and
treat keyboard submission as a quiet no-op without losing focus or reserving a
command. Name-length, IME and exact pending-write recovery remain guarded.
Multi-field editors and optional Device name retain their substantive validation.

The household also requested restoring quick capture's original embedded right-hand +
action (wide + Add when it fits). The validation change had moved that action
outside its field; the diff audit found no other relocated embedded controls.
Capture's suffix action directly validates a nonempty overlong title and
reveals its local error, without a separate Review action; corrected input can
be added normally. Its shared interaction guard retains one-shot/held-pointer
handling, a 48-pixel target, accessible Add tasks and explicit frozen Retry Add.
Search/Add toolbar switching, multiline submission and composition are retained.

Copy existing This occurrence date/time into an absent Due and clear the occurrence fields using ordinary append-only v3 task.edited schedule edits. Preserve existing Due and all unrelated task fields. The household explicitly accepts the Start-only recurrence-anchor consequence: retaining the copied Due can change later cadence compared with the old fallback after the override cleared. Never change canonical parsers, historical payload meanings, UUIDs, clocks, hashes or prior bytes. Reopen/replay itself remains read-only; the application explicitly invokes the guarded compatibility command after shared workspace admission and safe external refresh. A row with Due is already converted. Refresh/revalidate snapshots before append. Existing v3 whole-schedule last-writer ordering still applies to unseen older offline clients; this adds no conditional merge protocol.

If conversion would put Due before Start (or another existing admission constraint fails), preserve every field and keep an editable, visible field-local resolution. Do not silently move Start, create an invalid Due, discard the override or stop the entire workspace from opening.

Future This occurrence editing requires both Due and Repeat. The household accepted on 2026-10-17 that intentionally removing Due or Repeat clears This occurrence in that draft, with a brief notice before Save; Cancel preserves saved values. Settle removal on blur, explicit bulk application or deliberate validation, not while typing a replacement or composing. Re-adding a valid prerequisite or unapplying the bulk removal before Save restores the backed-up occurrence draft and its prior bulk masks unless that dependent draft changed in the meantime. A Save gesture that first changes dependent fields is review-only so the notice is visible before a subsequent Save; existing canonical v3 Undo restores the full acknowledged schedule. Original conversion conflicts retain editable resolution even without the usual prerequisites.

## Alternatives and consequences

A separate link beside disabled Save would retain the old interaction but leave inconsistent app-wide feedback. Eager errors for pristine partial input and active IME composition were rejected because both are normal. A revealed error and the primary action share one validity update so a corrected field cannot leave a stale Review errors action. One fixed button preserves pointer, keyboard and layout identity. Per-field structured issue keys avoid parsing English to navigate.

A parser-level conversion, rewritten logs or direct production database updates would change historical meaning or bypass writer safety; they are excluded. Conflicts are per-task, not global startup failures. Automatic conversion is observable normal history and remains readable by existing v3 clients.

## Verification and revisit

Require focused IME/reflow/field-focus/action-race/frozen-retry/bulk/partial-save tests; exact prefix, sync, repeated-run and cold-replay proofs; independent source review; actual native desktop and Android light/dark/narrow/large-text visual acceptance and input-visible videos. Keep private fixtures and raw evidence out of Git. Revisit if additional real form policies diverge or a future protocol offers conditional schedule operations. Exact RC86 native acceptance and independent final review passed with the platform and compact-IME qualifications recorded in the candidate evidence.
