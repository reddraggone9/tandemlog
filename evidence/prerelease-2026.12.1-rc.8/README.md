# 2026.12.1-rc.8 / build137

## Scope and compatibility

The owner's 2026-12-14 UI round on top of rc.7 (design/prerelease-notes.md and
[status.md](../../design/status.md)): films and shows are watched, not started
(Watched / Watched up to…, Just me / With X, a show watched partway is in progress by
itself, a rewatch counts its own episodes, Jellyfin-watched films count as done; CLI
`media watched`); Played today on the run card and notes at entry level; tracking
parameters stripped from pasted links; Food suggestions ranked instead of filtered;
TMDB season/episode pictures; Choose match with poster, kind, votes and overview; a gone
TMDB link flagged on the entry (auto `linkGone`); view-menu counts for In progress and
Finished; one height for action rows; stacked shared-list rows at large text; popover
row menus; Media backlog selection and multi-row drag; Tasks drag lifts the whole row
and opens a gap, with no snap back after a drop in Tasks or Media; SQLite WAL
checkpoints while the app is idle (ADR 0038).

**Format:** the optional playthrough field `episodes` and the automatic `linkGone`
field stop rc.7 and older installs with the update message (closed key sets), as
[media.md](../../design/media.md) describes. Stable 2026.12.0 still meets any `media`
record with the Update screen and writes nothing.

## Reviews

- UX review (independent, widget and native captures at dark/light, 360-390 px and
  200% text): 0 blockers, 12 should-fix, all fixed; recheck found every item resolved
  and no new should-fix.
- Notes review (separate reviewer): PASS WITH CHANGES, all applied; reviewed
  Before/After crops for the film actions, Choose match and large-text shared rows,
  rechecked PASS.
- Drag frame cost (profile build, 20 drags x 2 runs against the commit before the tooltip change): no
  steady-state or release frame over 16.7 ms on the release source.

## Local correctness and CI

Full flutter test green on 746d0831 (2,421 pass / 5 skip, including the startup smoke
contract with the toolchain on PATH); integration task_flow 275 pass, continuous drag,
drag boundary, visible move and precision suites pass; analyze and format clean. CI
[50207692556](https://github.com/reddraggone9/tandemlog/actions/runs/50207692556)
on 746d0831: all 10 jobs green.

## Qualification

No limits change, so the registered controller (limits digest `51b27a41…`, kernel
7.3.8) was reused. Request `3b1f1d99…` on 746d0831 (quiet fence): absolute and both
growth budgets PASS; eight first-pass misses cleared on the gate's automatic rerun, none
confirmed. Native cold start median 470 ms (budget 1000 ms; samples 460-490), strict
first launch 2630 ms. The combined window's cold start stopped before measuring on a
harness ordering bug (the workspace parent was fingerprinted before it existed); it was
measured in its own fenced window on the same source, and the harness fix goes into the
next release. Receipt 0894d560; RC136's retained as `retained-f78c5d86`.

## Candidate and exact acceptance

Signed candidate [50238420242](https://github.com/reddraggone9/tandemlog/actions/runs/50238420242)
on 0894d560: every job green on the first attempt. Candidate verification PASS (signer
pin, v2 only, non-debuggable). APK `7317977b…`, Flatpak `3020d23d…`, portable ZIP
`ef647945…`. [Candidate verification](candidate-verification.json).

Exact APK/Flatpak installed in the retained synthetic Android and GTK labs over
2026.12.1-rc.7/136 (the previous published RC) and over stable 2026.12.0/129 (exact
public 129 bytes with the recorded stable data restored): canonical files unchanged by
install and prefix-only after use, SQLite integrity, Android install identity and
folder grant PASS; Android launch and two cold reopens usable; GTK two cold reopens,
normal exit 0. Exact Flatpak CLI on a private copy of the real-data Media trial bytes
handed to the owner's devices: every view for both people (In progress, Ongoing,
Finished, Solo and Together backlogs, Owned, unplanned; all pages) equal in total and
order to a development-CLI readback (built from the release source) of the same bytes,
the Together queue the same for both people, all 166 lists read, `verify` PASS; copy
deleted, handoff copy unchanged. [Receipt](native-acceptance50238420242.json). Not
covered: Windows GUI (the owner's own trial; hosted install/portable gates passed).

## Published and verified

[2026.12.1-rc.8](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.8)
published 2026-12-18T06:52:53Z, immutable prerelease, not Latest, with the four assets
including the Windows portable ZIP. All four anonymous downloads match the accepted
hashes/sizes; signer/version, source/tag, reviewed notes and the three note images PASS.
Latest remains 2026.12.0; all 69 prior releases/tags unchanged.
[Public verification](public-verification.json).

## Isolated handoff

Per [releases.md](../../design/releases.md) §6, on both the owner's Android phone and
Windows PC, each with a private copy of the Media trial workspace; live data untouched;
no stable promotion. "Tandemlog RC137 test" from the exact published portable ZIP on
the PC, and a packaging-only rebuild of 0894d560 (`com.reddraggone9.tandemlog.rc137`,
owner-signed, not the published APK bytes) on the phone, each beside unchanged stable
129. Install results are recorded in the project's private notes.
