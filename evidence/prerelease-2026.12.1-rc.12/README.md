# 2026.12.1-rc.12 / build141

## Scope and compatibility

Runs count from a date, and each synced watch is kept with its day and person (media.md §3
"Counting from a date" and "Watches"; design/prerelease-notes.md and
[status.md](../../design/status.md)). The owner made both a condition of this release (2026-12-21).

**Format:** history protocol 6, unchanged from rc.11. The Media records of earlier test versions
don't open; the notes lead with this. Stable 2026.12.0 on a converted folder shows "Can’t open your
data folder" and writes nothing.

## Reviews

UX review with a second look, and notes review: findings applied in 7323f87c and 46ecfa3e, tests
first. The reviewer's four last small fixes were not re-reviewed.

## Local correctness and CI

Full suite 2,543 passed, 0 failed on 46ecfa3e; 97a1fde7 changes the benchmark only. CI
[50968287006](https://github.com/reddraggone9/tandemlog/actions/runs/50968287006) on 97a1fde7 all
green, after earlier runs failed on the benchmark's use of the removed notes format.

## Qualification

Request `dd469b93…` on 97a1fde7: PASS, one first-pass miss cleared on rerun
(`task-own-history:scaling:converted.checklist.reorder`), none confirmed. Native cold start PASS
(median 490 ms, strict first launch 1680 ms). Sealed in 9f82257c; RC140's receipt retained as
`retained-c88a39c0`.

## Candidate and exact acceptance

Signed candidate [51000287280](https://github.com/reddraggone9/tandemlog/actions/runs/51000287280)
on 9f82257c, **attempt 2**. Attempt 1 failed in signed-android only: Gradle could not download the
`org.jetbrains.kotlin.jvm` 2.2.20 plugin on the runner, while checks/android on the same source
passed. That was the one `rerun --failed` [releases.md](../../design/releases.md) allows for a
runner failure; attempt 1's log and run record are kept privately. Candidate verification PASS
(signer pin, v2 only, non-debuggable). APK `2214173f…`, Flatpak `524ee28b…`, portable ZIP
`f5638e23…`. [Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance51000287280.json)):

- **Android upgrade from stable 129:** the folder is converted by the release checkout's converter
  (v5 and v6 replays equal); stable 129 on the converted folder writes nothing; the exact APK
  installed over it opens with the same 3 open tasks, 24/24 task rows equal, leaves the converted
  files untouched on open, appends one line for a new task, and two cold reopens show it; install
  identity, folder grant and SQLite integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks (onboarding ready 24.9 s on a
  fresh profile; warm reopens 42.2 / 26.5 s to the first list with 24 / 15 s main-thread stalls on
  the emulator); a write appends and survives reopen.
- **GTK upgrade from stable 129:** two cold reopens to the first list (322 / 222 ms), normal exit 0,
  40/40 task rows equal, converted files unchanged, SQLite integrity ok.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the trial data: all 13 Media views
  equal to the development CLI's readback; `verify` PASS; copy deleted, handoff unchanged.

Not covered: Windows GUI (the owner's own trial; hosted install/portable gates passed); GTK on an
unconverted v5 folder (last observed with rc.11); install over the published rc.11.

## Published and verified

[2026.12.1-rc.12](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.12)
published 2026-12-22T08:33:24Z, immutable prerelease, not Latest, with four assets. All four
anonymous downloads match the accepted hashes/sizes; signer/version, source/tag and reviewed notes
PASS. Latest remains 2026.12.0; all 73 prior releases/tags unchanged.
[Public verification](public-verification.json).

## Isolated handoff

Per releases.md §6, on the owner's Android phone and Windows PC, each with a private copy of the
Media trial workspace, beside unchanged stable 129; live data untouched, no stable promotion. The PC
runs the exact published portable ZIP; the phone a packaging-only rebuild of 9f82257c
(`com.reddraggone9.tandemlog.rc141`, not the published APK bytes). Install results are recorded in
the project's private notes.
