# 2026.12.1-rc.2 / build131

## Scope and compatibility

Media format r2 and the reworked Media screens ([media.md](../../design/media.md)
§2, §8, §10, §11): per-playthrough states without Parked; In progress, Ongoing,
Backlog (Solo and one shared Together queue) and Finished views; Filter menu; Add
with the IGDB/TMDB catalogue and covers; entry, list and lists pages; catalogue keys
in Settings; `tandemlog-cli media …` follows the new model. **Format change against
rc.1:** r1 Media records written by 2026.12.1-rc.1 are refused with the update-style
message (prerelease-only data; the notes say so). Stable 2026.12.0 still meets any
`media` record with the Update screen and writes nothing. Not included: Dependabot
#22 (next release).

## Reviews

- UX: brief and contract in design/media.md §8/§11; screenshot review of the
  widget-test captures against the brief, ux-principles and the owner's words; finding
  fixed (Finished rows under a year heading repeated the year and lost the day).
- Shared Together queue (one queue keyed by the household people in it) and the
  stricter Together run count (only games finished together) accepted on review.
- Notes review (separate reviewer, two rounds): bullets split, removed Slots/Lists
  views named, OpenCritic → Metacritic, CLI bullet; the image is synthetic
  (Kim/Dana fixture captures), checked by eye.

## Local correctness and CI

Local on the integrated branch: full flutter test 2,102 pass / 1 skip, tool Python
314 OK, analyze clean. CI
[48729711901](https://github.com/reddraggone9/tandemlog/actions/runs/48729711901)
on 5e523842 failed only `performance` (hosted AOT correctness): the benchmark's
Media fixture still named a Together queue by one person, which the shared-queue
model rejects; fixture fixed in c72dc0dc. CI
[48762632794](https://github.com/reddraggone9/tandemlog/actions/runs/48762632794)
on f80b39b1 all 10 jobs green.

## Qualification

Request `153b09cd6d1e4f064bd072e1bede3a4c` qualified f80b39b1 once (quiet fence,
torrents paused through the qBittorrent API): absolute and both growth budgets
PASS. Five first-pass misses cleared on the gate's automatic rerun
(`dense-food:writer300.refresh.food.unchanged`,
`dense-food:writer300.refresh.tasks.unchanged`,
`food-own-history:scaling:checklist.restoreViaUndo`,
`food-own-history:scaling:explicitTask.titleAndNotes.undo`,
`task-own-history:scaling:checklist.titleAndNotes.undo`). An earlier attempt on
the same request timed out in quiet admission before claiming it (the run's own
service unit matched the admission's unit glob, plus a subtitle-sync ffmpeg);
nothing was measured. Receipt 0f7093fe; RC130's retained as `retained-43564dc3`.
Native cold start median 570 ms (budget 1000 ms; 590, 600, 530, 570, 570).

## Candidate and exact acceptance

Signed candidate [48939875776](https://github.com/reddraggone9/tandemlog/actions/runs/48939875776)
on 0f7093fe passed every job; candidate verification PASS (signer pin, v2 only,
non-debuggable). APK `955f6b59…`, Flatpak `202006ee…`. Exact APK/Flatpak installed
in the retained synthetic Android and GTK labs over 2026.12.1-rc.1/130 and over
stable 2026.12.0/129 (exact public 129 bytes with rc.1 acceptance's recorded
stable data restored): canonical files unchanged by install and prefix-only after
use, SQLite integrity, Android install identity and folder grant PASS; Android
launch and two cold reopens usable; GTK two cold reopens, normal exit 0. Exact
Flatpak CLI on a private copy of the real-data Media trial (r2 import plus the
source sync): every view read (In progress, Ongoing, Solo and Together backlogs,
Finished, all 152 lists), backlog order equals the import readback, the Together
queue reads the same for both people, `verify` PASS; copy deleted, trial unchanged.
[Receipt](native-acceptance48939875776.json).
Not covered: Windows GUI (the owner's own trial; hosted install/portable gates passed);
Media was not driven by touch in the emulator (native Linux Media workflows in
CI and the real-data CLI check cover it).

## Published and verified

[2026.12.1-rc.2](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.2)
published 2026-12-12T06:41:57Z, immutable prerelease, not Latest, with the four
assets including the Windows portable ZIP. All four anonymous downloads match the
accepted hashes/sizes; signer/version, source/tag, reviewed notes and the pinned
image PASS. Latest remains 2026.12.0; all 64 prior releases/tags unchanged.
[Public verification](public-verification.json).

## Isolated Android handoff

**Tandemlog RC131 test** (`com.reddraggone9.tandemlog.rc131`, owner-signed,
2026.12.1-rc.2/131), packaging-only rebuild of f80b39b1 (f80b39b1..0f7093fe adds
only qualification evidence), not the published APK bytes, for the owner's phone beside
unchanged stable 129. Bound folder: private copy in Documents/Tandemlog-RC131-test
of the Media-only trial workspace; live data untouched. No stable promotion.
