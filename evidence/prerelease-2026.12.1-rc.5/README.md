# 2026.12.1-rc.5 / build134

## Scope and compatibility

rc.4 (build133) was not published; its changes are in this release. Media format r2
with two optional fields: on a playthrough, `platformReason` (why a platform) and
`platformIgdb` beside `platform` (a platform picked from IGDB's list, searchable, the
game's own platforms first); owned copies reported by sources (automatic `owned`, per
person, marked "<source> · automatic" and not editable); the Owned, unplanned view in
the Filter menu; Plan on any not-done game and the planned platform on Backlog rows;
Last played counts playthrough ends and starts. CLI: `media platforms`,
`media owned-unplanned`, `media auto create`, `media catalog resolve`,
`media plan --platform --platform-reason`, `media owned --copy-format` (a global option
given twice is refused). Design: [media.md](../../design/media.md) §2, §8, §11–§13.

**Format:** records carrying `platformReason` or `platformIgdb` stop rc.1–rc.4
installs with the update message (closed key sets), as §2 describes; nothing they
accept changes meaning. Stable 2026.12.0 still meets any `media` record with the
Update screen and writes nothing.

## Reviews

- UX: design brief with an independent review before building; independent screenshot
  review of the rc.5 screens at the owner's phone width (384 dp) at 90% and 200% text,
  findings fixed in 3039b05f (platform reason at full width, Add heading names the
  queue, 16 dp button edges, typed platform row aligned, source copies without a
  repeated store, line 2 wraps between values); synthetic widget-test captures
  regenerated and checked.
- Notes review (separate reviewer) applied before the candidate.
- Architecture: new writes go through the shared change builders used by the CLI;
  owned copies from two stores on one platform and format keep separate ids (a8f79a18).

## Local correctness and CI

Full flutter test 2,278 pass on the rc.5 source (one renamed-heading test fixed in
73301c41 and rerun green), analyze clean. CI
[49112812500](https://github.com/reddraggone9/tandemlog/actions/runs/49112812500) on
73301c41 all green. The release adds only the controller registration (0e61e666) and
the qualification receipt (029b8470): CI
[49118750591](https://github.com/reddraggone9/tandemlog/actions/runs/49118750591) on
0e61e666 all 10 jobs green on attempt 2. Attempt 1's `linux-workflows (1)` failed in
the runner's `apt-get update` (packages.microsoft.com 403, "no longer signed") before
any test ran; one `rerun --failed` for that diagnosed infrastructure failure.

## Qualification

The reference host's kernel moved to 7.3.8-arch1-1 in weekly maintenance, so the
controller was refreshed first (0e61e666; [ARC accounting kernel refresh
(2026-12-13)](../../design/performance-reference-qualification.md#arc-accounting-kernel-refresh-2026-12-13)):
controller `185763b4…` accepts the reviewed kernel releases as a set; independent review
approved before registration. Request `5fa07cc5d757e8718f08a8683cb960ba` qualified
0e61e666 once (quiet fence): absolute and both growth budgets PASS. Three first-pass
misses cleared on the gate's automatic rerun
(`food-own-history:scaling:food.product.addWithProduct.undo`,
`task-own-history:scaling:converted.task.titleAndNotes.save`,
`task-own-history:scaling:food.product.addWithProduct.undo`). Receipt 029b8470; RC132's
retained as `retained-b565b044`. Native cold start median 560 ms (budget 1000 ms;
590, 560, 560, 540, 560).

## Candidate and exact acceptance

Signed candidate [49123127106](https://github.com/reddraggone9/tandemlog/actions/runs/49123127106)
on 029b8470 passed every job; candidate verification PASS (signer pin, v2 only,
non-debuggable). APK `df6ea8f8…`, Flatpak `2643697f…`. Exact APK/Flatpak installed in
the retained synthetic Android and GTK labs over 2026.12.1-rc.3/132 (the previous
published RC) and over stable 2026.12.0/129 (exact public 129 bytes with the recorded
stable data restored): canonical files unchanged by install and prefix-only after use,
SQLite integrity, Android install identity and folder grant PASS; Android launch and two
cold reopens usable; GTK two cold reopens, normal exit 0. Exact Flatpak CLI on a private
copy of the real-data Media trial: every view read (In progress, Ongoing, Solo and
Together backlogs, Finished, Owned, unplanned for both people, all 152 lists), backlog
order equals the import readback, the Together queue reads the same for both people,
`verify` PASS; copy deleted, trial unchanged. [Receipt](native-acceptance49123127106.json).
Not covered: Windows GUI (the owner's own trial; hosted install/portable gates passed);
the new pickers were not driven by touch in the emulator (the system folder picker
ignored injected input on the morning's lab run); widget tests, native Linux workflows
in CI and the real-data CLI check cover them.

## Published and verified

[2026.12.1-rc.5](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.5)
published 2026-12-13T15:50:52Z, immutable prerelease, not Latest, with the four assets
including the Windows portable ZIP. All four anonymous downloads match the accepted
hashes/sizes; signer/version, source/tag and reviewed notes PASS. Latest remains
2026.12.0; all 66 prior releases/tags unchanged.
[Public verification](public-verification.json).

## Isolated Android handoff

**Tandemlog RC134 test** (`com.reddraggone9.tandemlog.rc134`, owner-signed,
2026.12.1-rc.5/134), packaging-only rebuild of 73301c41 (73301c41..029b8470 adds only
the controller registration and qualification evidence; no app code), not the
published APK bytes, on the owner's phone beside unchanged stable 129; the RC133 test
app and its folder were removed. Bound folder: private copy in
Documents/Tandemlog-RC134-test of the Media trial workspace; live data untouched. No
stable promotion.
