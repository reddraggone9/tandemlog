# 2026.12.1-rc.25 / build154

## Scope and compatibility

- **Media, Plan on a show seen partway** ([media.md](../../design/media.md)): its page offers Plan beside Drop, alone or with
  someone; the page then offers the first episode of the planned viewing.
- **Media, what is over:** a show finished together leaves no season In progress for the one whose older watches were never
  recorded.
- **Media, a dated shared row** counts only for whom it still waits: not for someone who has been through it alone or planned it
  alone.
- **Media, dropped:** a viewing of one's own that is dropped stands in a backlog, by Drop and by the viewing's editor.

**No format change.** The trial runs on an isolated copy.

## Reviews

Two readers in turn, neither of whom had built it. The first was a no-go: a season begun again on the evening of the finish
vanished from In progress; fixed with tests. The second was a go for the code and found three untrue sentences in the notes; the
code was changed to match them. After that change no third reader ran: the second reader's probes were run again on 9429555f.
Known and left: going on with the same season on the evening of its finish hides it from In progress until a later day; after
one person drops a viewing of their own beside a dated row, the other's next mark counts for both again, as the page says.

On a private copy of the trial data, the build before and this one gave the same In progress, backlogs, Finished, Dropped, counts
and people for every show and season.

## Local correctness and CI

On 9429555f: analyzer and format clean; full suite 3,027 passed, 7 skipped, 0 failed; 316 tooling tests; native Linux workflows.
CI [51824914618](https://github.com/reddraggone9/tandemlog/actions/runs/51824914618): success.

## Qualification

Request `27dc3764…` on 9429555f: PASS. Five labels missed their growth bound in the first pass and passed the automatic rerun
(sample, bound in brackets, ms):

| Label | First pass | Rerun |
| --- | --- | --- |
| food: `food.product.edit` | 13.20 (12.89) | 8.14 (12.68) |
| food: `food.product.merge` | 9.78 (8.62) | 8.04 (8.43) |
| food: `media.projection.rebuild` | 17.13 (15.08) | 9.39 (17.92) |
| task: `cardinality500.food.delete.1` | 8.86 (8.58) | 4.75 (8.78) |
| task: `media.projection.rebuild` | 16.51 (15.08) | 13.25 (17.92) |

No label missed twice. The rerun recorded one more over its bound without judging it, `food.product.addWithProduct` (10.30, bound
9.20). The food product actions do grow with food history, slowly (separate diagnostic runs: about 1.2 ms per 1,000 food
records); a change of its own is planned. `media.projection.rebuild` also missed first passes in rc.17, rc.22 and rc.24; its
single samples in the kept receipts overlap between the small and the large histories, which neither shows nor rules out a
growth of a millisecond or two. Native cold start PASS (median 480 ms, budget 1000; strict first launch 1580 ms). Sealed in
85a01cd1; the previous receipt is retained as `retained-f223eb93`.

## Candidate and exact acceptance

Signed candidate [51829241907](https://github.com/reddraggone9/tandemlog/actions/runs/51829241907) on 85a01cd1, attempt 1.
Candidate verification PASS (signer pin, v2 only, non-debuggable). APK `d25f1a7d…`, Flatpak `3916421a…`, portable ZIP
`cd915f1e…`. [Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance51829241907.json)):

- **Android upgrade from stable 129:** v5 and v6 replays equal; stable 129 on the converted folder writes nothing; the
  exact APK installed over it opens with the same open tasks and task rows and leaves the converted files untouched on
  open; a new task survives a cold reopen; install identity, folder grant and SQLite integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks; a write appends and survives reopen. Ready 32.7 s after
  the first open, warm reopens 36.9 / 36.8 s, 36.8 s after the write (rc.24: 31.2, 41.7 / 36.6, 36.5 s). Single runs on a
  shared host, not a paired comparison.
- **GTK upgrade from stable 129:** two cold reopens to the first list, task rows equal, converted files unchanged, SQLite
  integrity ok.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the trial data: all 13 Media views equal to the development
  CLI's readback; `verify` PASS; copy deleted, handoff unchanged.

**By touch on a physical phone, before publishing** (Pixel 6a, the packaging-only rebuild of 85a01cd1 that goes to the owner's
phone, private copy of the trial data, deleted afterwards):

- A show in the shared backlog, 16 of 18 seen by one person, none recorded for the other: the last two episodes marked for both.
  After the first it was 17 of 18; after the second it was in In progress for neither person, and no season of it was left there.
- A show seen partway years ago: Plan beside Drop; planned with the other person, the page offers its first episode.

Not covered by touch: Drop after a viewing of one's own, Dropped in the editor, the dated shared row (tests and probes only); the
Windows build by hand before publishing; GTK on an unconverted v5 folder (last observed with rc.11); install over the published
rc.24; screen readers; three people by touch.

## Published and verified

[2026.12.1-rc.25](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.25)
published 2026-12-25T19:23:41Z, immutable prerelease, not Latest, with four assets. All four anonymous downloads match the
accepted hashes/sizes; signer/version, source/tag and the reviewed notes PASS. Latest remains 2026.12.0; all
86 prior releases/tags unchanged. [Public verification](public-verification.json).

## Isolated handoff

Per releases.md §6, for the owner's Android phone, with a private copy of the Media trial workspace with food and food tags
added, beside unchanged stable 129; live data untouched, no stable promotion. The phone gets a packaging-only rebuild of the
source (`com.reddraggone9.tandemlog.rc154`), a Windows PC later the exact published portable ZIP. Install results are in the
project's private notes.
