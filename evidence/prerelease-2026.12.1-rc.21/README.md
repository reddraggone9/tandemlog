# 2026.12.1-rc.21 / build150

## Scope and compatibility

- **Media, records of a show:** Drop, Finish and Not watched keep the finishes a show had before, with their days, also after
  a new season or while it is watched again. When one of two people drops a show the other has seen whole, the other gets the
  finish; a shared viewing somebody started still waits for both. Watched all of it and Watched up to here count for each what
  they lack.
- **Media, backlog and In progress:** a dropped show stands once in the backlog; a finished show with a new season is in
  progress with the company of its list ([media.md](../../design/media.md) §3).

**No format change.** The trial runs on an isolated copy. Older versions read the records, but still lose an earlier finish
when Drop is tapped on them; finishes an earlier version lost or made up are not repaired.

## Reviews

Four independent reviews, each by a new reader. The first three were each a no-go: three regressions (a finish after a drop,
one of Watched all of it taken back, a shared show in no backlog), three more (a rewatch taken back, one's own viewing dropped,
one finish stored twice), then one more, with a smaller one beside it (a row with a day hidden after Drop; the one ahead left in
progress). All are fixed with tests. The fourth read the last fixes (78368d2e; the same library and test code as the release)
and was a go. It compared 2,028 random drops with rc.20: no show was missing from a backlog that rc.20 kept it in, and 19 that
rc.20 lost are there now. Known and left: a show whose viewing got a start day by hand, seen whole by one person and dropped by
the other, is in no backlog (rc.20 shows it but loses the earlier finish); three rarer cases, two of them as in rc.20.

## Local correctness and CI

On ae43c294: analyzer and format clean; full suite 2,848 passed, 7 skipped, 0 failed; 316 tooling tests; native Linux
workflows for Task header selection, watching again, watching rules, slot filter and playthrough notes. CI
[51709423161](https://github.com/reddraggone9/tandemlog/actions/runs/51709423161): attempt 1, success.

## Qualification

Request `fa98e691…` on ae43c294: PASS. One growth label missed its bound in the first pass and passed the automatic rerun:
`food-own-history:scaling:cardinality500.food.add.1` 9.29 ms (bound 8.53), then 4.97 (12.12). This release changes nothing in
Food. Native cold start PASS (median 480 ms, budget 1000; strict first launch 1770 ms). Sealed in 0ac7268a; the previous
receipt is retained as `retained-21b40aac`.

## Candidate and exact acceptance

Signed candidate [51719788111](https://github.com/reddraggone9/tandemlog/actions/runs/51719788111) on 0ac7268a, attempt 1.
Candidate verification PASS (signer pin, v2 only, non-debuggable). APK `929aeaad…`, Flatpak `82f4d035…`, portable ZIP
`9d9abb43…`. [Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance51719788111.json)):

- **Android upgrade from stable 129:** v5 and v6 replays equal; stable 129 on the converted folder writes nothing; the
  exact APK installed over it opens with the same open tasks and task rows and leaves the converted files untouched on
  open; a new task survives a cold reopen; install identity, folder grant and SQLite integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks; a write appends and survives reopen. Ready 18.4 s after
  the first open, warm reopens 26.6 / 26.5 s, 26.4 s after the write (rc.20: 31.2, 47.8 / 46.3, 41.6 s). Single runs on a
  shared host, not a paired comparison.
- **GTK upgrade from stable 129:** two cold reopens to the first list, task rows equal, converted files unchanged, SQLite
  integrity ok.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the trial data: all 13 Media views equal to the development
  CLI's readback; `verify` PASS; copy deleted, handoff unchanged.

**By touch on a physical phone** (Pixel 6a, packaging-only rebuild, private copy of the trial data, deleted afterwards),
before publishing:

- Two shows a list has one person watch again, one with an earlier finish and one without: after marking an episode, Drop on
  the show's page took it out of In progress, left it in the backlog once and kept the earlier finish on its day.
- The last episode of a show finished years ago, marked as seen again by mistake: no new finish; Not watched put the page
  back as it was, with the old finish and day.
- A show two people watch, seen whole by one of them: the other's Drop recorded a drop for them alone, and the first got the
  finish, on the day of their last episode.

Seen there and left, as in rc.20: Drop on a **season's** page, where a list's row leads, drops the season only; its show
stays in In progress until it is dropped on its own page. No finish is lost by it.

Not covered: by touch, a finished show that a new season brought back (automated tests only); Finish and Watched all of it
by touch; Windows GUI before publishing (hosted install/portable gates passed); GTK on an unconverted v5 folder (last
observed with rc.11); install over the published rc.20; screen readers.

## Published and verified

[2026.12.1-rc.21](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.21)
published 2026-12-25T04:58:43Z, immutable prerelease, not Latest, with four assets. All four anonymous downloads match the
accepted hashes/sizes; signer/version, source/tag and the reviewed notes PASS. Latest remains 2026.12.0; all
82 prior releases/tags unchanged. [Public verification](public-verification.json).

## Isolated handoff

Per releases.md §6, for the owner's Android phone, with a private copy of the Media trial workspace with food and food tags
added, beside unchanged stable 129; live data untouched, no stable promotion. The phone gets a packaging-only rebuild of the
source (`com.reddraggone9.tandemlog.rc150`), a Windows PC later the exact published portable ZIP. Install results are in the
project's private notes.
