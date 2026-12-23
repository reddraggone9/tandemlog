# 2026.12.1-rc.18 / build147

## Scope and compatibility

- **Media:** a viewing of a show or season in progress is finished on the day of its last episode once everyone in it has
  seen every episode ([media.md](../../design/media.md) §3 "Watched out"). It is worked out, not stored, until an action
  writes another viewing or changes its end. An open Series slot suggests games only.
- **Food:** the filter follows Undo of a tag rename; an empty filtered list says that a filter is on; a new search or
  filter shows its results from the top; More filters… always shows Tags.
- A whole Media fold allocates about half as much.

**No format change.** No limit changed. The trial runs on an isolated copy.

## Reviews

Two independent reviews, both no-go at first; the findings were fixed with tests: a derived finish could reopen beside a
rewatch and be deleted as its twin, and several write paths missed the rule (now at one place, `settleWatchedOut`). The
last two app commits were read by a second reader as diffs only: go. Known and left for the next build: that rule stores
the derived finish of people who are not in the edited viewing too, so later episodes no longer reopen the show for them.
No history is lost by it.

## Local correctness and CI

On 5c7b005c: full suite 2,704 passed, 7 skipped, 0 failed; 316 tooling tests; native Linux workflows for food tags
and playthrough notes. CI [51438305717](https://github.com/reddraggone9/tandemlog/actions/runs/51438305717): attempt 1, success.
An earlier try stopped on two faults in the food tag tests themselves, which only the native window showed.

## Qualification

Request `ac9b0d1f…` on 5c7b005c: PASS, first try. Eight growth comparisons missed in the first pass and passed their one
automatic rerun (for example `food.moveSome` 10.3 ms against 8.4, rerun 5.5 against 10.1). One label the gate does not judge,
`cardinality500.food.details.3.undo`, was over its growth bound in the rerun (12.2 against 8.9).
`media.projection.rebuild`, a hair under its bound in rc.17, was not among the misses. Native cold start PASS (median 480 ms,
budget 1000; strict first launch 1750 ms). Sealed in 0d7c3add; the previous receipt is retained as `retained-5b1ca78e`.

## Candidate and exact acceptance

Signed candidate [51455788775](https://github.com/reddraggone9/tandemlog/actions/runs/51455788775) on 0d7c3add, attempt 1.
Candidate verification PASS (signer pin, v2 only, non-debuggable). APK `ae72bab7…`, Flatpak `ce2565c7…`, portable ZIP
`a9f0d583…`. [Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance51455788775.json)):

- **Android upgrade from stable 129:** v5 and v6 replays equal; stable 129 on the converted folder writes nothing; the
  exact APK installed over it opens with the same open tasks and task rows and leaves the converted files untouched on
  open; a new task survives a cold reopen; install identity, folder grant and SQLite integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks; a write appends and survives reopen. Ready 46.3 s after
  the first open, warm reopens 41.7 / 41.3 s, 36.7 s after the write. That is slower than rc.17 (36.7 / 32.7 s warm). Earlier
  paired runs on a quiet host traced such spread to host load; none was finished for this release when it was published.
- **GTK upgrade from stable 129:** two cold reopens to the first list, task rows equal, converted files unchanged, SQLite
  integrity ok.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the trial data: all 13 Media views equal to the development
  CLI's readback; `verify` PASS; copy deleted, handoff unchanged.

**By touch on a physical phone** (Pixel 6a, packaging-only rebuild, private copy of the trial data, deleted afterwards),
before publishing:

- Food: Tags in More filters…; one tag, then a second, both of which must match; the new filter and a search, each started
  from far down a list, begin at the top; a tag on 28 foods renamed, and one Undo brought back the name, the filter and the
  list; two tags no food shares give "No matching food" and "A filter is on".
- Media: the open slot of a mixed list suggests a game; a show one of two people has finished stays in progress with the
  other's own count; a season watched to its last episode is under Finished on that day and not under In progress.

Not covered: Windows GUI before publishing (hosted install/portable gates passed); GTK on an unconverted v5 folder (last
observed with rc.11); install over the published rc.17; screen readers; More filters… without any tag on a phone (widget and
native Linux tests only).

## Published and verified

[2026.12.1-rc.18](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.18)
published 2026-12-23T23:43:30Z, immutable prerelease, not Latest, with four assets. All four anonymous downloads match the
accepted hashes/sizes; signer/version, source/tag and the reviewed notes PASS. Latest remains 2026.12.0; all 79 prior
releases/tags unchanged. [Public verification](public-verification.json).

## Isolated handoff

Per releases.md §6, for the owner's Android phone and Windows PC, each with a private copy of the Media trial workspace
with food and food tags added, beside unchanged stable 129; live data untouched, no stable promotion. The PC gets the exact
published portable ZIP; the phone a packaging-only rebuild of the source (`com.reddraggone9.tandemlog.rc147`). Install
results are in the project's private notes.
