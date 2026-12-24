# 2026.12.1-rc.19 / build148

## Scope and compatibility

- **Media, watching:** a show watched partway is in progress only if the person started it or watched an episode in the last
  three months; otherwise it stands in the backlog with how far it got and what comes next. A show the app finished comes
  back when new episodes are listed; one finished by hand stays finished. An edit to one viewing no longer stores the
  worked-out finish of people outside it.
- **Media, planning:** a Slot filter for the Solo backlog, with each slot's next game; a goal has its own line; the only
  platform of a game needs no choice ([media.md](../../design/media.md) §3, §8, §13).
- **Performance gate:** the benchmark opens its database with the app's own checkpoint setting. Limits, samples and rerun
  rules are unchanged ([ADR 0038](../../design/decisions/0038-idle-wal-checkpoints.md)).

**No format change.** The trial runs on an isolated copy.

## Reviews

The app changes had three independent reviews. Two found no blockers; the last was no-go on two points (one
person's correction reopened the finish for the other person, and one line of the notes). Both were fixed with tests in
51a212fb; that commit was not read by another reviewer. The change to the benchmark was reviewed on its own: go, wording
only. The notes and their picture were reviewed before the candidate was built.

## Local correctness and CI

On 28980880: full suite 2,739 passed, 7 skipped, 0 failed; 316 tooling tests; native Linux workflows for food tags,
playthrough notes, the slot filter with the only platform, and the watching rules. CI
[51506863553](https://github.com/reddraggone9/tandemlog/actions/runs/51506863553): attempt 1, success.

## Qualification

An earlier qualification, on 51a212fb, **failed**: `food-own-history:scaling:converted.checklist.delete` measured 14.305 ms
(bound 14.274) and 14.597 ms in the rerun (bound 13.934). The cause was an SQLite checkpoint inside the timed action, which
the app runs when idle and the benchmark did not. The benchmark was changed as described above, with the owner's agreement;
`lib/` is the same in both commits.

Request `cad01e38…` on 28980880: PASS, with no miss in the first pass and so no rerun. Native cold start PASS (median 490 ms,
budget 1000; strict first launch 1950 ms). Sealed in 6ecdbbf2; the previous receipt is retained as `retained-ac9b0d1f`.

## Candidate and exact acceptance

Signed candidate [51530103662](https://github.com/reddraggone9/tandemlog/actions/runs/51530103662) on 6ecdbbf2, attempt 3.
Attempts 1 and 2 stopped in the signed Android job before anything was compiled: Gradle could not download the Kotlin plugin
from Maven Central. The source was unchanged between attempts.
Candidate verification PASS (signer pin, v2 only, non-debuggable). APK `e68e935b…`, Flatpak `7ee4a6c4…`, portable ZIP
`ff7653de…`. [Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance51530103662.json)):

- **Android upgrade from stable 129:** v5 and v6 replays equal; stable 129 on the converted folder writes nothing; the
  exact APK installed over it opens with the same open tasks and task rows and leaves the converted files untouched on
  open; a new task survives a cold reopen; install identity, folder grant and SQLite integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks; a write appends and survives reopen. Ready 29.7 s after
  the first open, warm reopens 36.7 / 37.0 s, 36.5 s after the write (rc.18: 46.3, 41.7 / 41.3, 36.7 s). Single runs, not a
  paired comparison.
- **GTK upgrade from stable 129:** two cold reopens to the first list, task rows equal, converted files unchanged, SQLite
  integrity ok.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the trial data: all 13 Media views equal to the development
  CLI's readback; `verify` PASS; copy deleted, handoff unchanged.

**By touch on a physical phone** (Pixel 6a, packaging-only rebuild, private copy of the trial data, deleted afterwards),
before publishing:

- In progress holds only shows watched within three months; stopped shows stand at the end of the Solo backlog with their
  count and next season or episode.
- A show's page gives the day it was last watched and its progress; touching an episode gives that episode's day.
- Slot… lists each slot with its next game and filters the Solo backlog; Any brings the whole backlog back. Holding a game
  in progress names the next one in its slot.
- Goals stand on their own line for games and for a list. A game with one platform shows it; one that also exists in
  another version does not. Playthrough notes stand with their own playthrough.

Not covered: Windows GUI before publishing (hosted install/portable gates passed); a finished show coming back when episodes
are added, Drop on a stopped show, and Start recording the only platform (automated tests only, not by touch); GTK on an
unconverted v5 folder (last observed with rc.11); install over the published rc.18; screen readers.

## Published and verified

[2026.12.1-rc.19](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.19)
published 2026-12-24T08:44:05Z, immutable prerelease, not Latest, with four assets. All four anonymous downloads match the
accepted hashes/sizes; signer/version, source/tag, the reviewed notes and their picture PASS. Latest remains 2026.12.0; all
80 prior releases/tags unchanged. [Public verification](public-verification.json).

## Isolated handoff

Per releases.md §6, for the owner's Android phone and Windows PC, each with a private copy of the Media trial workspace
with food and food tags added, beside unchanged stable 129; live data untouched, no stable promotion. The PC gets the exact
published portable ZIP; the phone a packaging-only rebuild of the source (`com.reddraggone9.tandemlog.rc148`). Install
results are in the project's private notes.
