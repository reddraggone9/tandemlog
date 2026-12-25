# 2026.12.1-rc.22 / build151

## Scope and compatibility

- **Media, what a viewing counts:** a viewing somebody started counts what was watched in it, and what lies behind that; a
  shared one what both have. Seasons seen another time have no ticks and say when; the next episode is the first one left after
  the last watched ([media.md](../../design/media.md) §3).
- **Media, Drop on a season's page:** a season watched as part of its show drops the show. In a viewing of two that somebody
  started it is the tapper's alone there; on the show's own page it ends for both.
- **Media, series:** phone games that can still be played join their series; one that is gone stays out.
- **Tasks, Food, Media on Windows:** the Windows key no longer counts as Cmd, so a click opens a row after that key was used.

**No format change.** The trial runs on an isolated copy.

## Reviews

What a viewing counts had three independent reviews, each a no-go with its findings fixed; Drop on a season's page two, the
same; phone games four. A last reader, who had built none of it, read the final commit of the first together with the second
and was a go on fdc2708b (the same library and test code as the release): 37 hand-picked evenings on rc.22 and rc.21 and a
random walk of 1,030 invented households with 6,337 taps, 964 of them drops. No watch or finish was lost. Known and left, all
rare: a finished show can leave its last season in progress for the one whose older watches aren't recorded; a mistaken mark
taken back the evening before a viewing starts leaves its count one short; the count can fall when one goes on alone and both
then mark an old episode.

## Local correctness and CI

On 5947b9b5: analyzer and format clean; full suite 2,954 passed, 7 skipped, 0 failed; 316 tooling tests; native Linux
workflows for Task header selection, what a viewing counts, watching again, watching rules, slot filter and playthrough notes.
CI [51750418498](https://github.com/reddraggone9/tandemlog/actions/runs/51750418498): attempt 1, success.

## Qualification

Request `f135cd80…` on 5947b9b5: PASS. Six growth labels missed their bound in the first pass and passed the automatic rerun
(sample at large history, bound in brackets, ms):

| Label | First pass | Rerun |
| --- | --- | --- |
| food: `cardinality500.food.details.1.undo` | 10.67 (8.87) | 8.98 (9.47) |
| food: `cardinality500.food.restore.3.undo` | 15.38 (9.70) | 5.71 (9.70) |
| food: `food.product.edit.undo` | 9.40 (8.99) | 7.99 (9.57) |
| food: `food.product.merge` | 9.45 (8.47) | 7.99 (9.81) |
| task: `media.projection.rebuild` | 13.88 (13.77) | 12.91 (24.17) |
| task: `recurring.complete.nativeChecklist` | 40.81 (40.05) | 29.68 (38.17) |

No label missed twice. Between rc.15 and rc.21 single runs had up to eight such misses, mostly other labels. Part of the run overlapped with
short other work on the reference host, a likely but unproven cause. Native cold start PASS (median 470 ms, budget 1000;
strict first launch 1730 ms). Sealed in 1ac414c4; the previous receipt is retained as `retained-fa98e691`.

## Candidate and exact acceptance

Signed candidate [51758076094](https://github.com/reddraggone9/tandemlog/actions/runs/51758076094) on 1ac414c4, attempt 1.
Candidate verification PASS (signer pin, v2 only, non-debuggable). APK `1cc213c8…`, Flatpak `53c30faf…`, portable ZIP
`491d9e8c…`. [Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance51758076094.json)):

- **Android upgrade from stable 129:** v5 and v6 replays equal; stable 129 on the converted folder writes nothing; the
  exact APK installed over it opens with the same open tasks and task rows and leaves the converted files untouched on
  open; a new task survives a cold reopen; install identity, folder grant and SQLite integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks; a write appends and survives reopen. Ready 20.1 s after
  the first open, warm reopens 27.1 / 26.6 s, 26.7 s after the write (rc.21: 18.4, 26.6 / 26.5, 26.4 s). Single runs on a
  shared host, not a paired comparison.
- **GTK upgrade from stable 129:** two cold reopens to the first list, task rows equal, converted files unchanged, SQLite
  integrity ok.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the trial data: all 13 Media views equal to the development
  CLI's readback; `verify` PASS; copy deleted, handoff unchanged.

**By touch on a physical phone** (Pixel 6a, packaging-only rebuild of 5947b9b5, private copy of the trial data, deleted
afterwards), before the qualification:

- A show two people started again, one of whom had seen season 2 years before: after the last episodes of season 1 its row
  and page count season 1 only, season 2 has no ticks and says the year, the button offers its first episode.
- A season's page that a list led to: Drop show took the show out of In progress, with a notice and Undo.
- Shows seen partway, with gaps: the button offers the episode after the last watched one.
- A phone game that was made playable offline stands in its series.

Not covered: the click after the Windows key in the Windows build before publishing (automated tests; reproduced and fixed at
its cause); GTK on an unconverted v5 folder (last observed with rc.11); install over the published rc.21; screen readers.

## Published and verified

[2026.12.1-rc.22](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.22)
published 2026-12-25T09:44:46Z, immutable prerelease, not Latest, with four assets. All four anonymous downloads match the
accepted hashes/sizes; signer/version, source/tag and the reviewed notes PASS. Latest remains 2026.12.0; all
83 prior releases/tags unchanged. [Public verification](public-verification.json).

## Isolated handoff

Per releases.md §6, for the owner's Android phone, with a private copy of the Media trial workspace with food and food tags
added, beside unchanged stable 129; live data untouched, no stable promotion. The phone gets a packaging-only rebuild of the
source (`com.reddraggone9.tandemlog.rc151`), a Windows PC later the exact published portable ZIP. Install results are in the
project's private notes.
