# 2026.12.1-rc.16 / build145

## Scope and compatibility

Long lists scroll with far fewer dropped frames while covers and the catalogue's answers arrive; covers on the
Hidden by filter page appear when they arrive ([media.md](../../design/media.md) §10).

**Format:** history protocol 6, Media records as in rc.15. Stable 2026.12.0 on a converted folder writes
nothing.

## Why, and what was measured

The household saw dropped frames in a list of 2,600 entries on rc.14. Release builds of rc.15 and of the
change (f39242ab), same flings and data on a Pixel 6a (60 Hz): right after a fresh install 234 to 261
dropped frames before, 9 to 15 after; restarted with covers cached 171 to 205 before, 4 to 7 after; a list
of 8,253 rows 370 and 418 before, 5 and 16 after. Not measured on a 120 Hz phone.

## Reviews

An independent review of f39242ab found IDs, writes and rows unchanged, and two faults, both fixed with
tests in 2bf2f16a: Media closing and opening again while a list was being read could count the part read
as the whole list; the network isolates stayed for the rest of the process after a key or workspace
change. A second reviewer read the fixes and the notes: nothing above minor, the note was widened.
Left, older than this release: a pass cut off by the network can mark a new list or a title as checked
before its result is written, so it waits up to 30 days.

## Local correctness and CI

Full suite 2,632 passed, 6 skipped, 0 failed, tooling tests ok, on aa10047c. CI
[51292322327](https://github.com/reddraggone9/tandemlog/actions/runs/51292322327) on it all green.

## Qualification

New run: the catalogue code and media_record.dart are inside the benchmark's measured source, so both
receipts were stale. Controller `6c39ea3a…` unchanged. Request `91e33c48…` on aa10047c: PASS, no
first-pass misses, no reruns. Two earlier requests were refused by the controller before any workload
started (another adb client on the host; less than 8 GiB of memory free), so nothing was measured in
them. Native cold start PASS (median 490 ms, budget 1000; strict first launch 1680 ms). Sealed in
a4e124fc; RC143's receipt retained as `retained-48c8e0ee`.

## Candidate and exact acceptance

Signed candidate [51314862529](https://github.com/reddraggone9/tandemlog/actions/runs/51314862529) on
a4e124fc, attempt 1. Candidate verification PASS (signer pin, v2 only, non-debuggable). APK `7bfe8b93…`,
Flatpak `2f12ff2c…`, portable ZIP `c02f2fd5…`. [Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance51314862529.json)):

- **Android upgrade from stable 129:** v5 and v6 replays equal; stable 129 on the converted folder writes
  nothing; the exact APK installed over it opens with the same open tasks and task rows, leaves the
  converted files untouched on open, appends one line for a new task that survives a cold reopen; install
  identity, folder grant and SQLite integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks; a write appends and survives reopen.
  First open 18.8 s, warm reopens 26.5 / 27.6 s, 26.5 s after the write.
- **GTK upgrade from stable 129:** two cold reopens to the first list, normal exit 0, task rows equal,
  converted files unchanged, SQLite integrity ok.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the trial data: all 13 Media views equal to
  the development CLI's readback; `verify` PASS; copy deleted, handoff unchanged.

**Catalogue on a physical phone** (Pixel 6a, the packaging-only rebuild of the exact source, private copy
of the trial data, deleted afterwards; run after publishing):

- Same flings in the same list of 2,600 entries (newer trial data), 60 Hz. First open after clearing the app or installing
  it: 39, 11, 9 and 5 dropped frames. Restarted: 12 and 9. The 39 was the very first run; three repeats,
  one of them after a reinstall, didn't show it again and its cause is not known.
- The catalogue pass ran: over the runs it wrote 420 entry and 25 list changes to the copy. It was not
  followed to its end, and its fills were not split by catalogue.
- Add found a game on IGDB and a film on TMDB, both with covers.
- rc.15's circle by touch: a tap marks an episode watched, Undo takes it back, a tap on the row opens its
  menu.

Not covered: Windows GUI before publishing (hosted install/portable gates passed); GTK on an unconverted
v5 folder (last observed with rc.11); install over the published rc.15 (same format); 120 Hz.

## Published and verified

[2026.12.1-rc.16](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.16)
published 2026-12-23T11:40:28Z, immutable prerelease, not Latest, with four assets. All four anonymous
downloads match the accepted hashes/sizes; signer/version, source/tag and reviewed notes PASS. Latest
remains 2026.12.0; all 77 prior releases/tags unchanged. [Public verification](public-verification.json).

## Isolated handoff

Per releases.md §6, for the owner's Android phone and Windows PC, each with a private copy of the Media
trial workspace, beside unchanged stable 129; live data untouched, no stable promotion. The PC gets the
exact published portable ZIP; the phone a packaging-only rebuild of the source
(`com.reddraggone9.tandemlog.rc145`, not the published APK bytes). Install results are recorded in the
project's private notes.
