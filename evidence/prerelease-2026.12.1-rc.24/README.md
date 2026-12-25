# 2026.12.1-rc.24 / build153

## Scope and compatibility

- **Media, who a mark counts for** ([media.md](../../design/media.md) §3 "Who a mark counts for"): one rule for the page and the
  record. A show in the shared backlog without a day or a plan counts for its people, and the first mark begins their viewing;
  while one of them has it as their own (a viewing going, a plan, a Solo row, watching it alone lately), each one's marks are
  their own.
- **Media, a plan of one's own** beside a dated shared row counts for that person alone, as the page says.
- **Media, the button** of such a show offers the first episode they haven't both seen; the page says who with.
- **Media, a planned viewing** no longer starts on an evening before a finish or drop; an old mark leaves the plan alone when no
  finish has a known day.

**No format change.** The trial runs on an isolated copy.

## Reviews

Three readers in turn, none of whom had built it, each a no-go: seven blockers, all fixed with tests. After the last fix no
fourth reader ran: all probes of the three (eleven sets of hand-picked evenings, two random walks of about 3,900 taps on the
pages) were run again on be40f7d0 and showed none of the seven. No watch, finish or drop was lost in any round. Known and
left: a list's own page marks for everyone in its run while one of them has a viewing of their own; once someone is through
their own viewing, the other one's next mark by a dated row counts for both, as the page says; several viewings begun and ended
on one day can offer an episode twice.

## Local correctness and CI

On be40f7d0: analyzer and format clean; full suite 3,014 passed, 7 skipped, 0 failed; 316 tooling tests; native Linux workflows for Task
header selection, viewings planned with someone (with the shared rows), what a viewing counts, watching again, watching rules,
slot filter and playthrough notes. CI [51801143819](https://github.com/reddraggone9/tandemlog/actions/runs/51801143819): success.

## Qualification

Request `f223eb93…` on be40f7d0: PASS. Five labels missed their growth bound in the first pass and passed the automatic rerun
(sample, bound in brackets, ms):

| Label | First pass | Rerun |
| --- | --- | --- |
| food: `cardinality500.food.details.1` | 9.38 (9.18) | 5.52 (9.40) |
| food: `food.product.addWithProduct.undo` | 11.64 (10.26) | 5.88 (10.36) |
| food: `food.product.import.commit` | 12.12 (11.74) | 6.45 (13.39) |
| food: `media.projection.rebuild` | 16.55 (15.04) | 10.21 (21.52) |
| task: `converted.task.metadata.assignee` | 14.23 (13.85) | 9.40 (14.03) |

No label missed twice. `food.product.addWithProduct.undo` also missed the first pass in rc.23, and `media.projection.rebuild` in
rc.17 and rc.22; each passed its rerun. Native cold start PASS (median 470 ms, budget 1000; strict first launch 1780 ms). Sealed
in 2916a245; the previous receipt is retained as `retained-6039668d`.

`cardinality500.food.details.1.undo`, which missed first passes in rc.15, rc.22 and rc.23, was compared over the receipts of rc.14
to rc.23: it does not grow with history (5.2 ms at the large food history in rc.16 and rc.17, as at the small one, with the
same reads); a pause of 3 to 5 ms falls on one of four neighbouring actions in most runs.

## Candidate and exact acceptance

Signed candidate [51808949245](https://github.com/reddraggone9/tandemlog/actions/runs/51808949245) on 2916a245, attempt 1.
Candidate verification PASS (signer pin, v2 only, non-debuggable). APK `e19a7ee2…`, Flatpak `0b5c1972…`, portable ZIP
`1fe90d2a…`. [Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance51808949245.json)):

- **Android upgrade from stable 129:** v5 and v6 replays equal; stable 129 on the converted folder writes nothing; the
  exact APK installed over it opens with the same open tasks and task rows and leaves the converted files untouched on
  open; a new task survives a cold reopen; install identity, folder grant and SQLite integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks; a write appends and survives reopen. Ready 31.2 s after
  the first open, warm reopens 41.7 / 36.6 s, 36.5 s after the write (rc.23: 29.7, 36.6 / 26.7, 36.5 s). Single runs on a
  shared host, not a paired comparison.
- **GTK upgrade from stable 129:** two cold reopens to the first list, task rows equal, converted files unchanged, SQLite
  integrity ok.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the trial data: all 13 Media views equal to the development
  CLI's readback; `verify` PASS; copy deleted, handoff unchanged.

**By touch on a physical phone** (Pixel 6a, packaging-only rebuild of be40f7d0, private copy of the trial data, deleted
afterwards), before the qualification:

- A show in the shared backlog, partly seen by one of them long ago: the page said Next viewing, with the other one, S1E1; the tap
  counted for both and put it under Together in In progress, for both people; the other one's next tap counted for both too.
- A show one of them marked as just theirs: their next tap stayed theirs, and the other one's page was their own.
- A show seen whole by one and never by the other, in a shared list: S1E1 for both, then S1E2.
- A rewatch planned alone with a dated shared row beside it: Just me on the page, and recorded for that person alone.

The packaging-only rebuild of 2916a245 that goes to the owner's phone was opened on the same Pixel before publishing: the first
of these cases again, with both people: 1 of 27 after the first tap, 2 of 27 after the other one's.

Not covered: the Windows build by hand before publishing; GTK on an unconverted v5 folder (last observed with rc.11); install
over the published rc.23; screen readers; three people by touch.

## Published and verified

[2026.12.1-rc.24](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.24)
published 2026-12-25T16:38:06Z, immutable prerelease, not Latest, with four assets. All four anonymous downloads match the
accepted hashes/sizes; signer/version, source/tag and the reviewed notes PASS. Latest remains 2026.12.0; all
85 prior releases/tags unchanged. [Public verification](public-verification.json).

## Isolated handoff

Per releases.md §6, for the owner's Android phone, with a private copy of the Media trial workspace with food and food tags
added, beside unchanged stable 129; live data untouched, no stable promotion. The phone gets a packaging-only rebuild of the
source (`com.reddraggone9.tandemlog.rc153`), a Windows PC later the exact published portable ZIP. Install results are in the
project's private notes.
