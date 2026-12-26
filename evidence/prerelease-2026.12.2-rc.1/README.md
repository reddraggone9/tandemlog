# 2026.12.2-rc.1 / build159

First prerelease after stable 2026.12.1.

## Scope

- **Media, dropped and watched on** ([media.md](../../design/media.md)): the whole show is In progress again.
- **Media, the day of planning:** a planned show counts what its people watched from the day they planned it, also when only a
  source records it; the day can be seen and changed.
- **Media, one drops a shared show:** it goes to the other's Solo backlog too.
- **Start** ([history-store.md](../../design/history-store.md) "Task projection proof"): the proof that stored Task rows are right is
  written in the transaction of each change, comparing only the rows it wrote. An open without new records writes nothing, and a
  kill right after a change costs no rebuild.
- **Saves** no longer copy the whole Food indexes or walk this installation's whole chain.

No history format change.

## Reviews

- Media: two independent readers during the work; their blockers are fixed with tests.
- Storage (saves): one independent reader, GO; both guards it found untested were looked at, one has a test now.
- Start proof: four independent looks. Looks 1 and 3 were a no-go for one thing each (stored rows that can't be shown were trusted
  again; a fast open could prove rows changed after it read them); both are fixed with tests. Look 4 read the last three commits:
  GO, with three low points left as they are: a flag that a failed stage leaves set (nothing can use it today), no test of its own
  for deleting vanished positions, and a NULL id in positions (never written).
- Notes: a separate reviewer; its wording is used, with the place of the planned day made exact afterwards.

## Local correctness and CI

On 4d028315: analyzer and format clean; full suite 3,127 passed, 7 skipped, 0 failed; tooling tests; native Linux workflows.
CI [52001944871](https://github.com/reddraggone9/tandemlog/actions/runs/52001944871) on it failed on Windows only: 20 tests of
`start_proof_test.dart` deleted their folder before the store was closed. Test-only fix, and the tests now notice an open file on
Linux too (the old order fails the same 20 there). CI
[52005604798](https://github.com/reddraggone9/tandemlog/actions/runs/52005604798) on 7f5f871f: all jobs passed.

## Reference performance

PASS on 4d028315; the later test and notes commits keep its identity. First-pass misses that passed their automatic rerun:
`dense-1:food.product.addWithProduct.undo`, `.bulkEdit.undo`, `.import.undo`, `.keepsFor.undo`, `dense-2:food.product.import.undo`
and `task-own-history:scaling:media.projection.rebuild`. No label missed twice.

The five Undo misses (18 to 34 ms, bound 15) were looked into, because builds 150 to 157 had 5 to 12 ms there. Each is the first
save after a reopen. SQLite sets up its write-ahead log at the first write after a normal close; until 2026.12.1 every start wrote a
mark and paid for that, now the first save does. System call trace, 56 such saves per build: 4 syncs in the save instead of 2, 5
instead of 7 in start and save together; time in syncs for both together 4.7 ms median instead of 10.3. It doesn't depend on
the history's size. The qualifying samples themselves weren't traced. No budget was changed.

**Native cold start:** PASS, median 510 ms; after a kill 520 ms (500, 520, 520); budget 1000 ms for both; strict first launch 3400 ms.

**Pixel 6a**, a packaging-only rebuild of 7f5f871f with its own application ID, private copy of a real-size history with Media (5,215
records), ms to the first list by the app's own clock, one start each:

| how it was left | ms |
|---|---|
| in front, killed | 1,282 |
| Home, killed | 1,222 / 1,251 |
| plain tick, killed 0.6 s later | 1,263 / 1,277 / 1,276 |
| plain tick, killed 4 s later | 1,224 / 1,382 |
| recurring tick, killed 0.6 s later | 1,240 / 1,242 |
| recurring tick, killed 3 s later | 1,227 / 1,283 |

All twelve took the stored rows over; none rebuilt. 2026.12.1 took 8.1 to 8.8 s in the third case (measured earlier the same
day on the same phone). The plain ticks were there afterwards. The recurring ones killed after 0.6 s were not: saving one takes 1.4 s
on this phone, before and after this change.

## Candidate and exact acceptance

Signed candidate [52009524894](https://github.com/reddraggone9/tandemlog/actions/runs/52009524894) on 990691c9. Candidate verification
[PASS](candidate-verification.json). Exact bytes in the retained synthetic labs ([receipt](native-acceptance52009524894.json)): all PASS.

- **Android, over the published 2026.12.1:** same open tasks, files unchanged by opening, a new task goes only to this device's own
  file and survives a cold reopen; install identity, folder grant and SQLite integrity hold.
- **Android, from 2026.12.0** with the folder converted meanwhile, and a **34 MiB history** with all 3,453 tasks.
- **Linux, over 2026.12.1 and from 2026.12.0:** two cold opens each, task rows equal, files unchanged.
- **Media CLI** of the exact Flatpak on a private copy of the trial data: 13 views as the development CLI's; `verify` PASS.
- The packaging-only test app built from 990691c9 opened on the Pixel 6a with that trial data.

By touch on the Pixel 6a (the rebuild above): a finished show planned again with the other person has the field Planned with today's
day in its editor. Dropping, the other person's backlog and Undo were seen there on an earlier build of the same Media code.

Not covered: Windows GUI (hosted install and portable checks only); screen readers; a real source recording a planned show.

## Publication

Published 2026-12-26T22:08:35Z as an immutable prerelease; Latest stays 2026.12.1; 89 earlier releases and tags unchanged
([public verification](public-verification.json)).
