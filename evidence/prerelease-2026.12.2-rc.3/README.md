# 2026.12.2-rc.3 / build161

Third prerelease after stable 2026.12.1.

## Scope

- **Media, whose play** ([media.md](../../design/media.md)): hours and Last played of a game are each person's own, by the people its
  source names; typed hours and dates count for the one who typed them.
- **Media, Move to Solo:** only the viewing that was held moves; a show only the other person had begun stays in their Solo backlog.

No conversion. One new optional key, `personMinutes`, written when somebody sets hours by hand (or takes back hours set for everyone):
2026.12.1 then stops with the update message and writes nothing.

## Reviews

- Hours per person: a first reader's seven findings, all fixed; a second reader: GO on 74bd83b8 with three small findings, fixed.
  That reader ran 2026.12.1's CLI beside the new one on one folder: they work together until hours are typed; then it refuses with
  the update message, the folder unchanged.
- The fixes: another reader's GO on 4312a3ff, with a patch for a show that still vanished when it was started on the evening of the
  move; taken in with tests. In 4,543 random moves and drops no drop gave the other person a row, moves only gave one to somebody who
  had watched on their own, and every Undo restored both.

## Local correctness and CI

On 7934b09f: analyzer and format clean; full suite 3,261 passed, 7 skipped, 0 failed; tooling tests; native Linux workflows, now also for hours per person.
CI [52064898863](https://github.com/reddraggone9/tandemlog/actions/runs/52064898863): all jobs passed.

## Reference performance

PASS on 7934b09f. Four first-pass misses that passed their automatic rerun: `dense-2:food.product.import.undo`,
`food-own-history:scaling:food.restore.1`, `task-own-history:scaling:food.product.edit.undo`, `task-own-history:scaling:food.product.import.undo`.
No label missed twice.

**Native cold start:** PASS, median 510 ms; after a kill 510 ms (500, 510, 510); budget 1000 ms for both.

## Candidate and exact acceptance

Signed candidate [52067957179](https://github.com/reddraggone9/tandemlog/actions/runs/52067957179) on 24a5777f. Candidate verification
[PASS](candidate-verification.json). Exact bytes in the retained synthetic labs ([receipt](native-acceptance52067957179.json)): all PASS.

- **Android, over the published 2026.12.2-rc.2:** same open tasks, files unchanged by opening, a new task goes only to this device's
  own file and survives a cold reopen; install identity, folder grant and SQLite integrity hold.
- **Android, from 2026.12.0** with the folder converted meanwhile, and a **34 MiB history** with all 3,453 tasks.
- **Linux, over 2026.12.2-rc.2 and from 2026.12.0:** two cold opens each, task rows equal, files unchanged.
- **Media CLI** of the exact Flatpak on a private copy of the trial data: 13 views as the development CLI's; `verify` PASS.
- **Pixel 6a**, a packaging-only rebuild of the candidate's source with its own application ID, private copy of a real-size history with
  the per-person source data: one game on both people's sides, hours typed on one side and taken back, Move to Solo with Undo, and a
  shared Drop were used by touch.

Not covered: Windows GUI (hosted install and portable checks only); screen readers.

## Publication

Published 2026-12-27T07:09:15Z as an immutable prerelease; Latest stays 2026.12.1; 91 earlier releases and tags unchanged
([public verification](public-verification.json)).
