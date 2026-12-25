# 2026.12.1-rc.20 / build149

## Scope and compatibility

- **Media, a list's end:** what doesn't count in a list, or what its run leaves out, folds into one line with its number;
  the last row above it is the last one that counts.
- **Media, watching again in a list:** a show that a list's run counts from a day, whole or from a season on, goes on from
  there on its own page, in In progress and in the backlog. Worked out from the run, nothing stored. A list's row says how
  far one is in its show ([media.md](../../design/media.md) §3, §8, §11).
- **Tasks and Media:** a new search or filter starts at the top of the list.

**No format change.** The trial runs on an isolated copy.

## Reviews

Seven independent reviews of the watching-again rules. The first four were each a no-go on wrong or lost records in the log,
which the next version fixed with tests (a part recorded as the whole show, watches written for someone who had not seen the
episode, an old watch or finish taken back with a new one); after the third the rule was simplified: watching again in a list
writes only the episodes' watches, and a finish is recorded only for someone who had never finished the show. The fifth found
six more points about whom a tap counts for; all but one are fixed in 17480d80 and 2c703f61. The sixth (17480d80) and the
seventh (2c703f61, by reading) were a go. Known and left for the next build: Drop or Finish on a show with an earlier finish
that new episodes had reopened changes that finish (as in rc.19); Not watched can leave a finish its own mark made; catching up
with someone when two lists count one show from different days. The fold at a list's end had its own review and a second reader.
Notes and pictures: reviewed; the pictures hold invented titles only.

## Local correctness and CI

On 66a3d929: full suite 2,801 passed, 7 skipped, 0 failed; 316 tooling tests; native Linux workflows for Task header
selection, Media, watching rules, goals and platform, playthrough notes. CI
[51681553404](https://github.com/reddraggone9/tandemlog/actions/runs/51681553404): attempt 1, success. CI on the two commits
before it (09f65ac2, 2c703f61) **failed** in one test, header selection at two sizes: it expected the task list's old scroll
position after a search, which this release changes on purpose. 66a3d929 changes only that test.

## Qualification

Request `21b40aac…` on 66a3d929: PASS. Three growth labels missed their bound in the first pass and passed the automatic
rerun: `food-own-history:scaling:checklist.reorder` 14.19 ms (bound 13.11), then 9.39 (14.68);
`task-own-history:scaling:cardinality500.food.contents.APIonly.undo` 12.35 (9.13), then 5.22 (10.41);
`task-own-history:scaling:cardinality500.food.delete.1` 8.72 (8.54), then 4.85 (12.05). Native cold start PASS (median
480 ms, budget 1000; strict first launch 1560 ms). Sealed in ad4ac84c; the previous receipt is retained as `retained-cad01e38`.

## Candidate and exact acceptance

Signed candidate [51687379142](https://github.com/reddraggone9/tandemlog/actions/runs/51687379142) on ad4ac84c, attempt 1.
Candidate verification PASS (signer pin, v2 only, non-debuggable). APK `c11ac06c…`, Flatpak `4c8e55cd…`, portable ZIP
`7d7b5863…`. [Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance51687379142.json)):

- **Android upgrade from stable 129:** v5 and v6 replays equal; stable 129 on the converted folder writes nothing; the
  exact APK installed over it opens with the same open tasks and task rows and leaves the converted files untouched on
  open; a new task survives a cold reopen; install identity, folder grant and SQLite integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks; a write appends and survives reopen. Ready 31.2 s after
  the first open, warm reopens 47.8 / 46.3 s, 41.6 s after the write (rc.19: 29.7, 36.7 / 37.0, 36.5 s). Slower than rc.19
  in every figure; single runs on a shared host, not a paired comparison, and the cause was not looked into.
- **GTK upgrade from stable 129:** two cold reopens to the first list, task rows equal, converted files unchanged, SQLite
  integrity ok.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the trial data: all 13 Media views equal to the development
  CLI's readback; `verify` PASS; copy deleted, handoff unchanged.

**By touch on a physical phone** (Pixel 6a, packaging-only rebuild, private copy of the trial data, deleted afterwards),
before publishing:

- A 200-entry list ends with its newest entries, then one line for what its run leaves out and one for what doesn't count;
  the second opened and showed its entries.
- Two shows watched again, one from a later season and one from the start: the list's next season, the season's page and the
  show's page agree on the next episode. After marking one episode, In progress and the show's page count from there, with one
  row per show; Undo and Not watched each took it back and left the earlier date and progress. A Together show marked the
  episode for both people.
- A list's row says how far it is in the show being watched.
- After scrolling down, a search and a change of filter in Media, and a search and a filter in Tasks (30 tasks typed in for
  this), started at the top.

Not covered: Windows GUI before publishing (hosted install/portable gates passed); Drop, Finish and Watched all of it on a
show watched again (automated tests only, not by touch); GTK on an unconverted v5 folder (last observed with rc.11); install
over the published rc.19; screen readers.

## Published and verified

[2026.12.1-rc.20](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.20)
published 2026-12-25T00:42:27Z, immutable prerelease, not Latest, with four assets. All four anonymous downloads match the
accepted hashes/sizes; signer/version, source/tag, the reviewed notes and their two pictures PASS. Latest remains 2026.12.0; all
81 prior releases/tags unchanged. [Public verification](public-verification.json).

## Isolated handoff

Per releases.md §6, for the owner's Android phone and Windows PC, each with a private copy of the Media trial workspace
with food and food tags added, beside unchanged stable 129; live data untouched, no stable promotion. The PC gets the exact
published portable ZIP; the phone a packaging-only rebuild of the source (`com.reddraggone9.tandemlog.rc149`). Install
results are in the project's private notes.
