# 2026.12.2-rc.2 / build160

Second prerelease after stable 2026.12.1.

## Scope

- **Media, dropping what is shared** ([media.md](../../design/media.md)): dropped for both; it leaves nobody a Solo row.
- **Media, Move to Solo:** the deliberate way to go on alone, from In progress, the Together backlog and the page.
- **Media, owned add-ons:** DLC has entries of its own with copies, shown on the game's page, apart from whether to play it.
- **Media, crossovers:** a followed series keeps its own games and leaves out guest appearances.
- **Tasks** ([task-latency-repair.md](../../design/task-latency-repair.md)): the first action on an untouched repeating occurrence, and
  Undo of a repeating tick, no longer check the whole history; one folder read before a tick instead of four.

No history format change.

## Reviews

- Each branch had an independent reader before this release.
- The four together: GO on d1413411 with three should-fixes in Media, all fixed. That reader also ran 40 random runs of two devices
  working offline, comparing the fast check of repeating ticks with the whole check after every step: no difference.
- The fixes: a second reader's NO-GO for one thing (moving one season could put another, half seen together, in the other person's
  Solo backlog). Fixed with that reader's patch and tests. In 4,543 random moves and drops afterwards no drop gave the other person
  a row, moves only gave one to somebody who had watched episodes on their own, and every Undo restored both.
- A last reader: GO on cbff204d. Four rare points are left for the next build.

## Local correctness and CI

On cbff204d: analyzer and format clean; full suite 3,235 passed, 7 skipped, 0 failed; tooling tests; native Linux workflows, now also for owned add-ons and
Move to Solo. CI [52034393777](https://github.com/reddraggone9/tandemlog/actions/runs/52034393777): all jobs passed.

## Reference performance

PASS on cbff204d. One first-pass miss that passed its automatic rerun: `task-own-history:scaling:cardinality500.food.restore.3.undo`
(10.8 ms against a bound of 9.6; 5.1 ms in the rerun). No label missed twice.

**Native cold start:** PASS, median 500 ms; after a kill 510 ms (500, 510, 510); budget 1000 ms for both; strict first launch 3250 ms.

**Pixel 6a**, a packaging-only rebuild of 04f802fc (before the review fixes in Media) with its own application ID, private copy of a
real-size history, repeating tasks:

- From the touch to the record in the file: 462 ms for one that repeats daily; four others 285 to 342 ms counted from the end of the tap
  command (39 to 76 ms long). Before this change about 1,430 ms (measured on the same phone the same day).
- Closed by force-stop 392 to 452 ms after the tap command: 3 of 5 ticks kept (398, 443, 452), 2 lost (392, 396). So a tick can
  still be lost when the app is closed in under half a second.
- Drop of a shared show, Move to Solo from In progress and from the Together backlog with one Undo, and a game's add-ons were used by
  touch there.

## Candidate and exact acceptance

Signed candidate [52041201611](https://github.com/reddraggone9/tandemlog/actions/runs/52041201611) on f37c915a. Candidate verification
[PASS](candidate-verification.json). Exact bytes in the retained synthetic labs ([receipt](native-acceptance52041201611.json)): all PASS.

- **Android, over the published 2026.12.2-rc.1:** same open tasks, files unchanged by opening, a new task goes only to this device's
  own file and survives a cold reopen; install identity, folder grant and SQLite integrity hold.
- **Android, from 2026.12.0** with the folder converted meanwhile, and a **34 MiB history** with all 3,453 tasks.
- **Linux, over 2026.12.2-rc.1 and from 2026.12.0:** two cold opens each, task rows equal, files unchanged.
- **Media CLI** of the exact Flatpak on a private copy of the trial data: 13 views as the development CLI's; `verify` PASS.

Not covered: Windows GUI (hosted install and portable checks only); screen readers; the Media fixes after 04f802fc by touch (tests and the
native Linux workflow only); a followed series' own weekly refresh in the app.

## Publication

Published 2026-12-27T02:46:35Z as an immutable prerelease; Latest stays 2026.12.1; 90 earlier releases and tags unchanged
([public verification](public-verification.json)).
