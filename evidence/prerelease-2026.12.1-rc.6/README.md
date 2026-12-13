# 2026.12.1-rc.6 / build135

## Scope and compatibility

An owned copy a person entered can belong to one person or be Shared (optional
`owned.person`): Owner in the owned-copy dialog, a new copy belongs to the person
adding it, the game's page names whose a copy is, and Owned, unplanned counts only
the person's own and shared copies ([media.md](../../design/media.md) §13 "Whose
copy"). Filter menu shows only what applies (§8), Media drag handles match Tasks, a
Series list treats a remaster, port or edition already in the data as the game
(§ "Lists"), and film/show lists are not followed from IGDB. Agent CLI parity with the
app's editors: `media owned --owner/--shared`, `media show` names the owner, task
Sort-date bounds on `tasks edit`/`show`/`list`, every schedule field on
`tasks bulk-edit`, `media queue move --to-queue`, `media list` pages by members.
History refresh no longer looks up every history twice (69998afe).

**Format:** records carrying `owned.person` stop rc.2–rc.5 installs with the update
message (closed key sets), as §2 describes; nothing they accept changes meaning.
Stable 2026.12.0 still meets any `media` record with the Update screen and writes
nothing.

## Reviews

- UX: Filter menu brief and independent screenshot review (captures rc6-04..07);
  findings fixed in 0f4fafea (no 0 count on views, divider before Slots…).
- Notes review (separate reviewer) applied before the candidate (67d200f5).
- Perf: the history-refresh change was reviewed (a symlink is still refused before any
  read; the character-level id check is tested against the package's own).

## Local correctness and CI

Full flutter test 2,298 pass / 1 skip on 58bc032c, tool tests 314 OK, format and
analyze clean. CI [49146307453](https://github.com/reddraggone9/tandemlog/actions/runs/49146307453)
on 58bc032c all 10 jobs green; after the refresh fix, CI
[49158223516](https://github.com/reddraggone9/tandemlog/actions/runs/49158223516) on
69998afe all green.

## Qualification

Request `d2b311e3897cf37dd462f6a88ad7a8d0` on 69998afe
(controller `185763b4…`, kernel 7.3.8-arch1-1, quiet fence): absolute and both growth
budgets PASS; five first-pass misses cleared on the gate's automatic rerun. Receipt
1f7427b2; RC134's retained as `retained-5fa07cc5`. Native cold start median 540 ms
(budget 1000 ms; 540, 520, 530, 550, 570), strict first launch 2250 ms.

An earlier request on 58bc032c failed
`dense-2:writer300.refresh.tasks.unchanged` twice (10.272 / 10.049 ms against 10 ms).
Interleaved A/B (n=20) showed no rc.6 regression (rc.5 8.595 ms, rc.6 8.623 ms
median): the cost was pre-existing, a second per-file lookup after the listing plus a
regex id check. 69998afe removes both (8.86 → 4.57 ms median); budget unchanged.

## Candidate and exact acceptance

Signed candidate [49163739822](https://github.com/reddraggone9/tandemlog/actions/runs/49163739822)
on 1f7427b2: attempt 1's `checks/android` failed at Gradle plugin resolution
(`kotlin.jvm` 2.2.20 not found in the plugin repositories; the same files built green
an hour earlier), one `rerun --failed` for that diagnosed infrastructure failure, then
every job green. Candidate verification PASS (signer pin, v2 only, non-debuggable).
APK `bbd54d42…`, Flatpak `5500d50c…`.
[Candidate verification](candidate-verification.json).

Exact APK/Flatpak installed in the retained synthetic Android and GTK labs over
2026.12.1-rc.5/134 (the previous published RC) and over stable 2026.12.0/129 (exact
public 129 bytes with the recorded stable data restored): canonical files unchanged by
install and prefix-only after use, SQLite integrity, Android install identity and
folder grant PASS; Android launch and two cold reopens usable; GTK two cold reopens,
normal exit 0. Exact Flatpak CLI on a private copy of the real-data Media trial bytes
handed to the owner's devices: every view for both people (In progress, Ongoing,
Finished, Solo and Together backlogs, Owned, unplanned; all pages) equal in total and
order to a development-CLI readback of the same bytes, the Together queue the same
for both people, all 153 lists read, `verify` PASS; copy deleted, handoff copy
unchanged. [Receipt](native-acceptance49163739822.json). Not covered: Windows GUI
(the owner's own trial; hosted install/portable gates passed).

## Published and verified

[2026.12.1-rc.6](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.6)
published 2026-12-13T22:23:02Z, immutable prerelease, not Latest, with the four assets
including the Windows portable ZIP. All four anonymous downloads match the accepted
hashes/sizes; signer/version, source/tag and reviewed notes PASS. Latest remains
2026.12.0; all 67 prior releases/tags unchanged.
[Public verification](public-verification.json).

## Isolated handoff

Per [releases.md](../../design/releases.md) §6, on both the owner's Android phone and
Windows PC, each with a private copy of the Media trial workspace; live data untouched;
no stable promotion.

- **Windows PC:** "Tandemlog RC135 test" (Start menu; own root under the user's local
  app data) from the exact published portable ZIP (20 members verified), private data
  copy hash-checked, its own profile bound to that copy; verify launch showed Media,
  In progress, as the owner; stable 2026.12.0/129 unchanged. The RC134 test root was
  removed after this one verified.
- **Android phone:** "Tandemlog RC135 test" (`com.reddraggone9.tandemlog.rc135`,
  owner-signed, packaging-only rebuild of 1f7427b2, not the published APK bytes) with
  the same data copy (3 files, hashes matched on the phone): installed 2026-12-13
  16:57 CST beside unchanged stable 129. Live data untouched.
