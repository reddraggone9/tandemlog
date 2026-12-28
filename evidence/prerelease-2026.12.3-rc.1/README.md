# 2026.12.3-rc.1 / build164

First prerelease after stable 2026.12.2.

## Scope

The findings of the quality review of 2026-12-28, each with a test that fails on 2026.12.2:

- **Media, counting from a day** ([media.md](../../design/media.md) "Counting from a date"): a replay counts from the day after the last
  time there is, also one a source dates tomorrow.
- **Media, queues:** a game or book dropped together after both had finished it is back in the Together backlog; a row moved to a queue
  where its title is done waits there; a finish without a full date after a drop.
- **Media, undo:** a playthrough somebody went on with keeps whose it was when its beginning is undone.
- **Media, runs, slots and lists:** add-ons leave a run with their game and have a menu of their own; a planned game keeps its slots;
  a list whose creation was undone goes on a new day too; more title forms group by series.
- **Media, screens:** Add shows the title typed first and counts the rest; a film of the Together backlog is offered as watched together;
  a drag that ends without a drop changes nothing; Watched all of it waits for episodes still loading.
- **Catalogue:** a possessive title is the series' own; the exact title before its numeral twin; thumbnail addresses of covers.
- **Tasks:** a checklist completed twice, the history of the second still missing, no longer stops the refresh.
- **CLI:** `media watched --who` with a viewing planned.

No conversion and no new record or key.

## Reviews

Three readers who had not written the code, the first two with probes of their own on old and new code.

- Rules and sync: NO-GO until its patch (which playthrough was the last one, a remake finished after a drop, arrival order of an undone
  beginning), taken in with 14 tests. 600 random households: the only differences are the findings. 300 three-device histories with Undo:
  the incremental result equals a whole fold.
- Screens and catalogue: NO-GO until its patch (two taps recorded two viewings, a known year before the exact title, a late frame that
  dropped a selection as one row), taken in.
- The merged patches and the notes: GO; wording of the notes taken over.

On a private copy of real data the lists of both people were the same in old and new code: In progress, Ongoing, both backlogs, Finished,
Dropped, Lists.

Known limit: days are all a source gives, so a next watch dated the same day as the last one (watched late, dated tomorrow) doesn't count.

## Local correctness and CI

On 1d6fa0e1: analyzer and format clean; full suite 3,366 passed, 7 skipped, 0 failed; tooling tests; native Linux workflows.
CI [52265522374](https://github.com/reddraggone9/tandemlog/actions/runs/52265522374): all jobs passed.

## Reference performance

PASS on 1d6fa0e1. Three first-pass misses that passed their automatic rerun: `food.product.keepsFor.undo` and
`food.product.renameTag.undo` in `dense-1`, `converted.checklist.uncompleteViaUndo` in the task's own history. No label missed twice in
one history.

**Native cold start:** PASS, median 510 ms; after a kill 510 ms (510, 500, 520); budget 1000 ms for both.

## Candidate and exact acceptance

Signed candidate [52272471476](https://github.com/reddraggone9/tandemlog/actions/runs/52272471476) on ff916f84. Candidate verification
[PASS](candidate-verification.json). Exact bytes in the retained synthetic labs ([receipt](native-acceptance52272471476.json)): all PASS.

- **Android, from the public 2026.12.2:** same open tasks, files unchanged by opening, a new task goes only to this device's
  own file and survives a cold reopen; install identity, folder grant and SQLite integrity hold. A **34 MiB history** with all 3,453 tasks.
- **Linux, from the public 2026.12.2:** two cold opens, task rows equal, files unchanged.
- **Media CLI** of the exact Flatpak on a private copy of the trial data: 13 views as the development CLI's; `verify` PASS.
- **Android emulator, the exact signed APK** on an invented workspace: a film and a show whose last watch a source dated tomorrow, put back
  today, stand in the Solo backlog as `replay planned`, also after a restart, and count from the day after that watch; the next film watch
  after it takes the film off. A game both had finished, dropped after a second time together, is in the Together backlog. Typing `up` in
  Add shows `Up` first. Not on a phone this time.

Not covered: Windows GUI (hosted install and portable checks only); screen readers.

## Publication

Published 2026-12-28T10:59:53Z as an immutable prerelease; Latest stays 2026.12.2; 94 earlier releases and tags unchanged
([public verification](public-verification.json)).
