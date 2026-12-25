# 2026.12.1-rc.23 / build152

## Scope and compatibility

- **Media, a viewing planned with someone:** it begins for everyone in it with the first episode marked on a day, whoever marks
  it, from the show's page, a season's page or a list ([media.md](../../design/media.md) §3 "A viewing planned with someone").
  An episode dated before the last finish leaves the plan alone.
- **Media, the button:** a planned viewing offers its first episode, on the show's page and on the page of the season it begins in.
- **Media, a season's own page** follows its show's viewing: count, ticks, next episode, and whom a mark counts for.
- **Media, others in a rewatch** have a line of their own only when they are ahead.

**No format change.** The trial runs on an isolated copy.

## Reviews

The first of the four commits had a second reader, whose fixes are the other three. A third reader, who had built none of it,
read those three on 21892e6e (the same library and test code as the release) and was a go: hand-picked evenings on this build
and rc.22, and random walks with 7,557 marks through the change functions. No watch was lost, no finish or drop changed, nobody
recorded who wasn't meant. Known and left, all rare: with a viewing planned alone and a dated shared backlog row for the same
show, a mark counts for both although the page says Just me (rc.22 too; the notice says so, with Undo); with such a row the new
viewing can start on an evening before a drop, or on one that only one of them watched; an old mark still begins a plan when no
earlier finish has a known day (rc.22 too).

## Local correctness and CI

On a7f6e263: analyzer and format clean; full suite 2,982 passed, 7 skipped, 0 failed; 316 tooling tests; native Linux
workflows for Task header selection, viewings planned with someone, what a viewing counts, watching again, watching rules, slot
filter and playthrough notes.
CI [51773139258](https://github.com/reddraggone9/tandemlog/actions/runs/51773139258): success.

## Qualification

Request `6039668d…` on a7f6e263: PASS. Five labels missed their bound in the first pass and passed the automatic rerun
(sample, bound in brackets, ms):

| Label | First pass | Rerun |
| --- | --- | --- |
| task: `food.product.bulkEdit` (absolute) | 15.20 (15.00) | 7.62 (15.00) |
| task: `food.product.bulkEdit` (growth) | 15.20 (11.65) | 7.62 (11.52) |
| task: `cardinality500.food.contents.APIonly` | 9.48 (8.65) | 4.78 (9.41) |
| food: `cardinality500.food.details.1.undo` | 9.16 (8.83) | 6.98 (8.90) |
| food: `food.product.addWithProduct.undo` | 10.49 (9.92) | 9.29 (9.70) |

No judged label missed twice. `food.product.merge` passed the first pass and was over its bound in a rerun of its family
(8.44, bound 8.22); the gate records that without judging it. `cardinality500.food.details.1.undo` also missed the first
pass in rc.15 and rc.22 and passed each rerun. Native cold start PASS (median 500 ms, budget 1000; strict first launch
1630 ms). Sealed in f56f0425; the previous receipt is retained as `retained-f135cd80`.

## Candidate and exact acceptance

Signed candidate [51778989017](https://github.com/reddraggone9/tandemlog/actions/runs/51778989017) on f56f0425, attempt 1.
Candidate verification PASS (signer pin, v2 only, non-debuggable). APK `cf1784f3…`, Flatpak `9d0427a3…`, portable ZIP
`0c6c764a…`. [Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance51778989017.json)):

- **Android upgrade from stable 129:** v5 and v6 replays equal; stable 129 on the converted folder writes nothing; the
  exact APK installed over it opens with the same open tasks and task rows and leaves the converted files untouched on
  open; a new task survives a cold reopen; install identity, folder grant and SQLite integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks; a write appends and survives reopen. Ready 29.7 s after
  the first open, warm reopens 36.6 / 26.7 s, 36.5 s after the write (rc.22: 20.1, 27.1 / 26.6, 26.7 s; rc.20: 31.2,
  47.8 / 46.3, 41.6 s). Single runs on a shared host, not a paired comparison.
- **GTK upgrade from stable 129:** two cold reopens to the first list, task rows equal, converted files unchanged, SQLite
  integrity ok.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the trial data: all 13 Media views equal to the development
  CLI's readback; `verify` PASS; copy deleted, handoff unchanged.

**By touch on a physical phone** (Pixel 6a, packaging-only rebuild of a7f6e263, private copy of the trial data, deleted
afterwards), before the qualification:

- A show both had finished, planned again together: an episode dated before the finish left the plan alone; its first episode
  counted for both, the page said this rewatch 1 of 18, season 2 had no ticks, and both saw it in In progress.
- The same from the page of season 1; season 2's page had no button before the start and no ticks after it.
- A show one of them had seen partway years ago, planned together and begun by the other: it counted for both.

The packaging-only rebuild of f56f0425 that goes to the owner's phone was opened on the same Pixel before publishing: the
first of these cases again, planned with someone and begun with its first episode: 1 of 18, in In progress for both.

Not covered: a mark while one of the two is watching the show alone (automated tests only);
the Windows build by hand before publishing; GTK on an unconverted v5 folder (last observed with rc.11); install
over the published rc.22; screen readers; three people by touch.

## Published and verified

[2026.12.1-rc.23](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.23)
published 2026-12-25T12:31:11Z, immutable prerelease, not Latest, with four assets. All four anonymous downloads match the
accepted hashes/sizes; signer/version, source/tag and the reviewed notes PASS. Latest remains 2026.12.0; all
84 prior releases/tags unchanged. [Public verification](public-verification.json).

## Isolated handoff

Per releases.md §6, for the owner's Android phone, with a private copy of the Media trial workspace with food and food tags
added, beside unchanged stable 129; live data untouched, no stable promotion. The phone gets a packaging-only rebuild of the
source (`com.reddraggone9.tandemlog.rc152`), a Windows PC later the exact published portable ZIP. Install results are in the
project's private notes.
