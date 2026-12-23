# 2026.12.1-rc.15 / build144

## Scope and compatibility

An episode's empty circle marks it watched today and the rest of its row opens the menu, the same in a
show's rows and in lists with single episodes; films in lists have the circle; In progress counts a
show's episodes; the backlogs leave out what isn't released ([media.md](../../design/media.md) §8, §11).

**Format:** history protocol 6, Media records as in rc.14. Stable 2026.12.0 on a converted folder writes
nothing.

## Reviews

Two independent reviews of the change found nine gaps in who a mark counts for, joint and own plans, and
rewatches. Eight were fixed with tests; the last fixes were read again before publishing, looking for a
mark for the wrong person or a lost watch, and none was found. Left: a rewatch whose start day was
removed never fills its circles in the show's rows (older than rc.15).

The exact candidate Flatpak was then used on a private copy of the trial data, deleted afterwards: the
circle on a show's page and in a list with single episodes wrote one watch each, for the viewer, dated
that day; Undo took it back; the row's tap opened the menu; the counts and Show unreleased were there.
That was with a mouse, a Solo run and the viewer alone; Together runs are covered by tests only.

The notes' picture is a widget-test capture of the app's own page with invented titles.

## Local correctness and CI

Full suite 2,624 passed, 0 failed, tooling tests ok, on c6fe176d. CI
[51254064696](https://github.com/reddraggone9/tandemlog/actions/runs/51254064696) on it all green.

## Qualification

No new run: nothing the reference or cold-start receipts measure has changed since rc.14, and both
verifiers accept c6fe176d with rc.14's receipts
([rc.14](../prerelease-2026.12.1-rc.14/README.md#qualification)).

## Candidate and exact acceptance

Signed candidate [51257889328](https://github.com/reddraggone9/tandemlog/actions/runs/51257889328) on
c6fe176d, attempt 1. Candidate verification PASS (signer pin, v2 only, non-debuggable). APK `1896ff8e…`,
Flatpak `60de7aba…`, portable ZIP `0351fc2f…`. [Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance51257889328.json)):

- **Android upgrade from stable 129:** v5 and v6 replays equal; stable 129 on the converted folder writes
  nothing; the exact APK installed over it opens with the same open tasks and task rows, leaves the
  converted files untouched on open, appends one line for a new task that survives a cold reopen; install
  identity, folder grant and SQLite integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks; a write appends and survives reopen.
  First open 30.6 s, warm reopens 27.0 / 27.0 s, 41.3 s after the write.
- **GTK upgrade from stable 129:** two cold reopens to the first list, normal exit 0, task rows equal,
  converted files unchanged, SQLite integrity ok.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the trial data: all 13 Media views equal to
  the development CLI's readback; `verify` PASS; copy deleted, handoff unchanged.

Not covered: Windows GUI before publishing (hosted install/portable gates passed); GTK on an unconverted
v5 folder (last observed with rc.11); install over the published rc.14 (same format); the new rows by
touch on a physical phone.

## Published and verified

[2026.12.1-rc.15](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.15)
published 2026-12-23T06:33:51Z, immutable prerelease, not Latest, with four assets. All four anonymous
downloads match the accepted hashes/sizes; signer/version, source/tag and reviewed notes PASS. Latest
remains 2026.12.0; all 76 prior releases/tags unchanged. [Public verification](public-verification.json).

## Isolated handoff

Per releases.md §6, for the owner's Android phone and Windows PC, each with a private copy of the Media
trial workspace, beside unchanged stable 129; live data untouched, no stable promotion. The PC gets the
exact published portable ZIP; the phone a packaging-only rebuild of c6fe176d
(`com.reddraggone9.tandemlog.rc144`, not the published APK bytes). Install results are recorded in the
project's private notes.
