# 2026.12.1-rc.3 / build132

## Scope and compatibility

Media editing and polish on format r2 ([media.md](../../design/media.md) §3, §8,
§11, §12): runs at the same time per company (solo and together at once; Start
asks who; one wording for a run's company everywhere); In progress ordered by last
played or run start, never by notes; tapping an In progress row opens the entry at
that run; notes editable and shown as Markdown (new dependency `markdown` 7.4.0,
reviewed in [dependencies.md](../../design/dependencies.md)); editors in the app for
playthroughs, entries, owned copies, a person's values (including values no source
has), lists (name, kind, sharers, notes), runs (goal, which games, left out) and
slots (Filter → Slots…); Plan a replay; an add-on back to not decided; Counts for
(remake); a Series slot names its list; one-row top bar with the Solo and Together
backlogs in the Filter menu, radio and checkbox marks; `tandemlog-cli media slot
edit`, `media goal --playthrough`, `playthrough edit --hours unknown`. Outside Media: the shared toolbar keeps an
8 dp gap between Undo and Filter on wide windows (Tasks and Food too).

**No format change against rc.2:** `lib/media/media_record.dart` (families, closed
key sets, revisions) is unchanged since 0f7093fe, so Media written by rc.2 reads as
is and rc.3's records stay within r2. Stable 2026.12.0 still meets any `media`
record with the Update screen and writes nothing. Known limit (in the notes): a
person's Last played is merged as the latest of every source and the person's date,
so it can only move the shown date later.

The development branch had two merge commits; it was linearized onto `main` with
the exact merged trees (each merge became one commit per side), and the release
branch is `vex/media-rc3-release`.

## Reviews

- UX: per-feature briefs before building (design/media.md §8/§11/§12); independent
  screenshot reviews per feature (concurrent runs, top bar, Markdown notes) and one
  fresh review of the whole rc.3 set at the owner's phone width (384 dp) at 90% and
  200% text, light and dark (29 findings; every must/should fixed, captures
  regenerated). Left as judgment calls: ISO date shown in the date fields, platform
  in the Since line, bare-URL link label, run-row icon, navigation items in the
  Filter menu, Create vs Add wording.
- Architecture/duplication: every new editor writes through the existing change
  builders (`media_changes.dart`) shared with the CLI, one record and one Undo per
  action; one new builder (`runDeleteChanges`) is used by both. No storage,
  history or migration code changed.
- Notes review (separate reviewer, two rounds): bullets split to one change each,
  four missing changes added (replay on backlog add, Lists row count, together run
  stays in Solo, list notes; editing earlier playthroughs), the list-page
  long-press bullet corrected, the Last played limit reworded, alt text corrected,
  and the rc.2-data compatibility line dropped (an assurance, not an action; the
  fact is recorded above). The image is two synthetic widget-test captures
  (invented household), checked by eye.

## Local correctness and CI

Local on the development branch: full flutter test 2,249 pass / 1 skip, Media and
agent-parity set 284 pass / 1 skip on the final source, analyze and format clean.
Release branch: tool Python 314 OK after the version bump and the host-profile
re-registration. CI
[49000112624](https://github.com/reddraggone9/tandemlog/actions/runs/49000112624)
on f0c3bd88 all 10 jobs green (71fab3bb after it changes only the notes).

## Qualification

`markdown` 7.4.0 changed `pubspec.lock`, so the host profile was re-registered
first (af1e2524: lockfile, package names and contract, compiled dependency
inventory of 5,383 files; Dart, libraries, controller, caps, limits and budgets
unchanged; the same derivation reproduces the previous registration on rc.2's
qualified source). Request `b565b044c371e46d5799f5c5af105d0d` qualified 71fab3bb
once (quiet fence; it waited for an unrelated maintenance cycle to release first):
absolute and both growth budgets PASS. Three first-pass misses cleared on the
gate's automatic rerun (`task-own-history:scaling:converted.checklist.recompleteViaUndo`,
`task-own-history:scaling:converted.checklist.uncompleteViaUndo`,
`task-own-history:scaling:food.product.importEstimated.commit`). Receipt b0b0599c;
RC131's retained as `retained-153b09cd`. Native cold start median 570 ms (budget
1000 ms; 590, 590, 570, 560, 550).

## Candidate and exact acceptance

Signed candidate [49009709376](https://github.com/reddraggone9/tandemlog/actions/runs/49009709376)
on b0b0599c passed every job; candidate verification PASS (signer pin, v2 only,
non-debuggable). APK `e857f062…`, Flatpak `37c3db9d…`. Exact APK/Flatpak installed
in the retained synthetic Android and GTK labs over 2026.12.1-rc.2/131 and over
stable 2026.12.0/129 (exact public 129 bytes with the recorded stable data
restored): canonical files unchanged by install and prefix-only after use, SQLite
integrity, Android install identity and folder grant PASS; Android launch and two
cold reopens usable; GTK two cold reopens, normal exit 0. Exact Flatpak CLI on a
private copy of the real-data Media trial: every view read (In progress, Ongoing,
Solo and Together backlogs, Finished, all 152 lists), backlog order equals the
import readback, the Together queue reads the same for both people, `verify` PASS;
copy deleted, trial unchanged. [Receipt](native-acceptance49009709376.json).
Not covered: Windows GUI (the owner's own trial; hosted install/portable gates
passed); the new editors were not driven by touch in the emulator (widget tests,
native Linux workflows in CI and the real-data CLI check cover them).

## Published and verified

[2026.12.1-rc.3](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.3)
published 2026-12-12T19:01:40Z, immutable prerelease, not Latest, with the four
assets including the Windows portable ZIP. All four anonymous downloads match the
accepted hashes/sizes; signer/version, source/tag, reviewed notes and the pinned
image PASS. Latest remains 2026.12.0; all 65 prior releases/tags unchanged.
[Public verification](public-verification.json).

## Isolated Android handoff

**Tandemlog RC132 test** (`com.reddraggone9.tandemlog.rc132`, owner-signed,
2026.12.1-rc.3/132), packaging-only rebuild of f0c3bd88 (f0c3bd88..b0b0599c adds
only the notes fix and qualification evidence), not the published APK bytes, for
the owner's phone beside unchanged stable 129 and the RC131 test app. Bound
folder: private copy in Documents/Tandemlog-RC132-test of the Media-only trial
workspace; live data untouched. No stable promotion.
