# 2026.12.1-rc.17 / build146

## Scope and compatibility

- **Tags on foods with levels** ([food-tags.md](../../design/food-tags.md)): editor, bulk editor, filter, Search, rename, CLI.
- **Optional notes on a playthrough or viewing** beside the entry's ([media.md](../../design/media.md) §2).
- Toolbar gap, list letter tile, letter folding in Media search, accent-free Media names in the CLI.

**Format change:** `product.edit` revision 3 and the Media family `playthrough.notes`, both on history protocol 6. An
install without them stops with the update message and writes nothing. The trial runs on an isolated copy.

**Limits:** `food.product.renameTag` and `.undo` at 50 ms median / 75 ms maximum on all three shapes, the household's
decision of 2026-12-23. No other limit changed (3,888 existing values equal, 46 added for the three food tag labels).

**Reference controller:** `b51d87b2…` replaces `6c39ea3a…`: ARC accounting is checked on the running kernel instead of
against a list of kernel releases. Independently reviewed; only the limits digest differs from the reviewed bytes.

## Reviews

An independent review of the whole range found no wrong merge, Undo or replay. Fixed before this commit: marking an
episode not watched deleted a finished viewing together with its new notes; a tag edit's line spelled out an empty
default that other food operations leave out (the spelling can't change once released); a test note was too close to a
real one and is replaced; the notes. A second review of the fixes: go. Left: finishing one of two runs with the same
company that overlap can delete the hidden one with its notes (rare; needs two offline devices, or a rewatch with
"not watched" on the first viewing's last day); a rename that gets too deep or too long is refused with an unclear message.

## Local correctness and CI

On fa2478d4: full suite 2,688 passed, 7 skipped, 0 failed; 316 tooling tests; native Linux workflows for food tags
and playthrough notes. CI [51346288863](https://github.com/reddraggone9/tandemlog/actions/runs/51346288863): attempt 1, all green.

On a private converted copy of a household workspace, with the development CLI (deleted afterwards): 83 products tagged
in one action, a tag moved under a new one on 25 stock rows, one Undo, `verify` passed, the other writers' files unchanged.
rc.13's reader on the result: "Update the app; history was preserved", nothing written.

## Qualification

Request `5b1ca78e…` on fa2478d4, the new controller's first run: PASS. Three growth comparisons missed in the
first pass and passed their one automatic rerun: `food.moveSome.undo` (9.8 ms, bound 9.4; rerun 6.5, bound 9.6),
`food.product.keepsFor.undo` (13.4 / 10.9; rerun 9.8 / 11.3) and `media.projection.rebuild` (25.1 / 23.5; rerun
20.09 / 20.12, so by a hair). `food.product.renameTag` took 32.5 to 33.2 ms and its `.undo` 36.1 to 38.2 ms over the
three shapes (limit 50). An early `prepare` before the window was set aside; nothing was measured in it.
Native cold start PASS (median 460 ms, budget 1000; strict first launch 1680 ms). Sealed in 4d49fc42; the previous
receipt is retained as `retained-91e33c48`.

## Candidate and exact acceptance

Signed candidate [51354555381](https://github.com/reddraggone9/tandemlog/actions/runs/51354555381) on 4d49fc42,
attempt 1. Candidate verification PASS (signer pin, v2 only, non-debuggable). APK `2210101e…`, Flatpak `3ad74c61…`,
portable ZIP `c420ddc1…`. [Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance51354555381.json)). A first try stopped before it
tested the candidate, because the private converter was missing from the checkout; the checks ran again on the same
candidate, except the large file, which had passed:

- **Android upgrade from stable 129:** v5 and v6 replays equal; stable 129 on the converted folder writes nothing; the
  exact APK installed over it opens with the same open tasks and task rows, leaves the converted files untouched on
  open, appends one line for a new task that survives a cold reopen; install identity, folder grant and SQLite
  integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks; a write appends and survives reopen. First open
  27.8 s, warm reopens 36.7 / 32.7 s, 41.7 s after the write. rc.16 had 18.8 and 26.5 / 27.6 s, rc.14 31.3 and
  37.3 / 36.9 s; a paired run on a quiet host traced that spread to host load for rc.13 and rc.14. No paired run was
  made for this release.
- **GTK upgrade from stable 129:** two cold reopens to the first list, normal exit 0, task rows equal, converted files
  unchanged, SQLite integrity ok.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the trial data: all 13 Media views equal to the
  development CLI's readback; `verify` PASS; copy deleted, handoff unchanged.

**Food tags on a physical phone** (Pixel 6a, packaging-only rebuild, private copy of the trial data, deleted afterwards),
by touch before publishing: a new tag added in the editor with the keyboard up (field, suggestion and Save all
reachable), saved and seen on reopening; a tag added to 39 selected containers (27 foods) and taken back by one Undo;
Search by tag; the filter by a parent tag nobody typed on its own; a rename on 28 foods, from Save to the closed dialog
0.40, 0.40 and 0.43 s in 60 Hz recordings, mostly animation, and its Undo in 0.27 s. A note on a playthrough: added,
shown on its In progress row, undone, added again and still there after a forced stop. Found, not fixed here: after Undo
of a rename the filter keeps the vanished name, and the empty list then says "No food in stock"; a search or filter
started from a scrolled list keeps the offset, so the first results can be above the screen.

Not covered: Windows GUI before publishing (hosted install/portable gates passed); GTK on an unconverted v5 folder
(last observed with rc.11); install over the published rc.16; screen readers.

## Published and verified

[2026.12.1-rc.17](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.17)
published 2026-12-23T18:25:03Z, immutable prerelease, not Latest, with four assets. All four anonymous downloads match the
accepted hashes/sizes; signer/version, source/tag, the reviewed notes and their three pictures PASS. Latest remains
2026.12.0; all 78 prior releases/tags unchanged. [Public verification](public-verification.json).

## Isolated handoff

Per releases.md §6, for the owner's Android phone and Windows PC, each with a private copy of the Media trial workspace
with food added, beside unchanged stable 129; live data untouched, no stable promotion. The PC gets the exact published
portable ZIP; the phone a packaging-only rebuild of the source (`com.reddraggone9.tandemlog.rc146`). Install results are
in the project's private notes.
