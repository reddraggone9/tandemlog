# 2026.12.1-rc.13 / build142

## Scope and compatibility

What was watched is episodes, never a count; list pages show series and shows as groups, and a show
unfolds to its episodes ([media.md](../../design/media.md) §3 "Watches", §11 "Groups in a list" and
"Unfolding a show"; [status.md](../../design/status.md)). Design and release tooling name roles
instead of people.

**Format:** history protocol 6, unchanged. The Media records of earlier test versions don't open; the
notes lead with this. Stable 2026.12.0 on a converted folder writes nothing.

## Reviews

Two independent reviews before the candidate. Notes and screens, on widget captures: the next-episode
button vanished at the end of a season, and "Watched all of it" finished a show whose episodes couldn't
be read; both reproduced and fixed in 70f2c255, notes replaced by the reviewed text. Use of the native
Linux build on a private data copy: "Not watched" left the viewing its episode had finished; fixed in
2aa7bab9, test included. The fixes and the last note lines were not re-reviewed.

The notes' pictures are widget-test captures of the app's own pages with invented titles.

## Local correctness and CI

Full suite 2,589 passed, 0 failed on 2aa7bab9, tooling tests ok. CI
[51159657125](https://github.com/reddraggone9/tandemlog/actions/runs/51159657125) on 2aa7bab9 all green.

## Qualification

Controller `6c39ea3a…`: only its limits digest changed, for the three labels declared before their first
measurement. Request `087228ad…` on 2aa7bab9: PASS; nine first-pass misses (eight Food and one Task
history-scaling labels) cleared on the automatic rerun, none confirmed. Two earlier attempts the same
day were refused before any workload ran: a build frozen by its container still listed as a heavy
process, then an idle adb server left by the acceptance lab. Native cold start PASS (median 490 ms,
strict first launch 1740 ms). Sealed in f663e6f6; RC141's receipt retained as `retained-dd469b93`.

## Candidate and exact acceptance

Signed candidate [51183053385](https://github.com/reddraggone9/tandemlog/actions/runs/51183053385) on
f663e6f6, attempt 1. Candidate verification PASS (signer pin, v2 only, non-debuggable). APK `482fffa1…`,
Flatpak `f350c33b…`, portable ZIP `8e970525…`. [Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance51183053385.json)):

- **Android upgrade from stable 129:** v5 and v6 replays equal; stable 129 on the converted folder writes
  nothing; the exact APK installed over it opens with the same open tasks, 24/24 task rows equal, leaves
  the converted files untouched on open, appends one line for a new task that survives a cold reopen;
  install identity, folder grant and SQLite integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks; a write appends and survives reopen.
  Onboarding on a fresh profile took 64.4 s to ready, and warm
  reopens 47.4 / 72.4 s to the first list, on a host shared with a large build; repeated with less other
  load 55.9 s and 37.3 / 36.5 s. rc.12 recorded 24.9 s and 42.2 / 26.5 s. No storage code changed (only
  comments), and the emulator timings are not a gate; not measured on an idle host.
- **GTK upgrade from stable 129:** two cold reopens to the first list (287 / 238 ms), normal exit 0, 40/40
  task rows equal, converted files unchanged, SQLite integrity ok.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the trial data: all 13 Media views equal to
  the development CLI's readback; `verify` PASS; copy deleted, handoff unchanged.

Not covered: Windows GUI (the owner's own trial; hosted install/portable gates passed); GTK on an
unconverted v5 folder (last observed with rc.11); install over the published rc.12; the new list and show
pages by touch on a physical phone.

## Published and verified

[2026.12.1-rc.13](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.13)
published 2026-12-22T23:36:35Z, immutable prerelease, not Latest, with four assets. All four anonymous
downloads match the accepted hashes/sizes; signer/version, source/tag and reviewed notes PASS. Latest
remains 2026.12.0; all 74 prior releases/tags unchanged. [Public verification](public-verification.json).

## Isolated handoff

Per releases.md §6, on the owner's Android phone and Windows PC, each with a private copy of the Media
trial workspace, beside unchanged stable 129; live data untouched, no stable promotion. The PC runs the
exact published portable ZIP; the phone a packaging-only rebuild of f663e6f6
(`com.reddraggone9.tandemlog.rc142`, not the published APK bytes). Install results are recorded in the
project's private notes.
