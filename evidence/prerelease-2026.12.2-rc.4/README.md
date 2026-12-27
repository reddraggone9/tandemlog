# 2026.12.2-rc.4 / build162

Fourth prerelease after stable 2026.12.1.

## Scope

- **Media, a drop gone on with** ([media.md](../../design/media.md) "Watched out", "Watching without a run"): the last episode after a drop
  finishes the show for whoever watched it, also when only a source recorded it; a show whose Solo row was taken out, watched on and
  stopped again is in the Solo backlog again.
- **Media, a shared list one of two has seen before** ("A first time beside it"): In progress for both while they watch together.
- **Tasks, ticks of a repeating task** ([task-latency-repair.md](../../design/task-latency-repair.md)): the task's history is indexed
  once per tick, not once per earlier occurrence.

No conversion and no new record or key. The finish after a drop is worked out and written as an ordinary viewing only when somebody
edits it or new episodes come.

## Reviews

Three readers who had not written the code; each compared old and new code on random histories.

- Finish after a drop: NO-GO, a finish entered or corrected by hand could appear twice; their patch and tests taken in. 6,000 histories:
  no exception, Undo and the incremental fold exact; 2026.12.1 and rc.3 read 2,000 of them.
- Ticks: GO. Results, exception types and messages equal on 60 random three-device histories, undamaged and damaged. In pairs on a busy
  machine, after 400 ticks: 549 to 105 ms, 586 to 76, 549 to 105.
- First time beside a rewatch: NO-GO, one person's Finish could be written for the other who was on their own way; their patch and tests
  taken in. 1,500 histories: no Undo or fold difference, never newly in no list. The same reader reviewed the notes; wording taken over.

On a private copy of real data the lists of both people were the same in old and new code: In progress, both backlogs, Finished, Dropped.

## Local correctness and CI

On 5b5b1a71: analyzer and format clean; full suite 3,278 passed, 7 skipped, 0 failed; tooling tests; native Linux workflows.
CI [52080699071](https://github.com/reddraggone9/tandemlog/actions/runs/52080699071): all jobs passed.

## Reference performance

PASS on 5b5b1a71. Two first-pass misses that passed their automatic rerun: `food.move.some` in `dense-1` and in `dense-food`.
No label missed twice in one history.

**Native cold start:** PASS, median 510 ms; after a kill 520 ms (500, 520, 520); budget 1000 ms for both.

## Candidate and exact acceptance

Signed candidate [52084079831](https://github.com/reddraggone9/tandemlog/actions/runs/52084079831) on 5d693281. Candidate verification
[PASS](candidate-verification.json). Exact bytes in the retained synthetic labs ([receipt](native-acceptance52084079831.json)): all PASS.

- **Android, over the published 2026.12.2-rc.3:** same open tasks, files unchanged by opening, a new task goes only to this device's
  own file and survives a cold reopen; install identity, folder grant and SQLite integrity hold.
- **Android, from 2026.12.0** with the folder converted meanwhile, and a **34 MiB history** with all 3,453 tasks.
- **Linux, over 2026.12.2-rc.3 and from 2026.12.0:** two cold opens each, task rows equal, files unchanged.
- **Media CLI** of the exact Flatpak on a private copy of the trial data: 13 views as the development CLI's; `verify` PASS.
- **Pixel 6a**, a packaging-only rebuild of the candidate's source with its own application ID, private copy of a real-size history: an invented show dropped
  and then finished by a source stands in Finished with both viewings; the first episode of a show in a shared list, marked for both, puts
  it In progress under Together on both people's sides, and Undo takes it back; a repeating task took 453 to 481 ms from the touch to the
  file on four tasks with about 85 past ticks (462 ms with rc.2, so no difference at that length); two ticks followed at once by swiping
  the app away from Recents were kept.

Not covered: Windows GUI (hosted install and portable checks only); screen readers.

## Publication

Published 2026-12-27T09:47:08Z as an immutable prerelease; Latest stays 2026.12.1; 92 earlier releases and tags unchanged
([public verification](public-verification.json)).
