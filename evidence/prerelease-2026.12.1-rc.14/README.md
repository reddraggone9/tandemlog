# 2026.12.1-rc.14 / build143

## Scope and compatibility

Empty slots are listed last in their person's Solo group and say what they are; a series slot always
follows one series; Media searches ignore accents; a list's search takes typing at once
([media.md](../../design/media.md) §8, §12). sqlite3 3.9.3 and uuid 4.7.0
([dependencies.md](../../design/dependencies.md)).

**Format:** history protocol 6, Media records as in rc.13. Stable 2026.12.0 on a converted folder writes
nothing.

## Reviews

The slot screens had an independent screenshot review before this branch. A second independent review of
the whole change against rc.13 found, before the candidate: the accent check cost about four times plain
lowercasing on every keystroke (now about the same), the platform picker missed accents, a repointed slot
kept its old series's name, and the CLI accepted a deleted series. All fixed in a87697c5, tests included;
the fixes were not re-reviewed. Left: the CLI's list names still need exact accents.

The notes' picture is a widget-test capture of the app's own page with invented titles.

## Local correctness and CI

Full suite 2,597 passed, 0 failed on 9cba6132, tooling tests ok. CI on 9cba6132 failed in the Windows job
only: a test fixture deleted its folder before closing its store. Fixed in 9674f57c (that test only); CI
[51213257075](https://github.com/reddraggone9/tandemlog/actions/runs/51213257075) on it all green.

## Qualification

Controller `6c39ea3a…` unchanged; the host profile binds the new lockfile and inventory, the Linux SQLite
library is the same file. Request `48c8e0ee…` on 9674f57c: PASS on the first attempt; two first-pass misses
(one Food, one Task history-scaling label) cleared on the automatic rerun, none confirmed. `media.search`
0.96 ms. Native cold start PASS (median 490 ms, strict first launch 1740 ms). Sealed in 5bb7b9c3; RC142's
receipt retained as `retained-087228ad`.

## Candidate and exact acceptance

Signed candidate [51225515476](https://github.com/reddraggone9/tandemlog/actions/runs/51225515476) on
5bb7b9c3, attempt 2: in attempt 1 one of the Linux workflow jobs stopped in sqlite3's build hook, which
downloads the library, before any test loaded, while the same step passed in the other jobs; read as a
failed download (the log names no cause) and rerun once. Candidate verification PASS (signer pin, v2 only,
non-debuggable). APK `32388dfe…`, Flatpak `a6c179e8…`, portable ZIP `fd1389a8…`.
[Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance51225515476.json)):

- **Android upgrade from stable 129:** v5 and v6 replays equal; stable 129 on the converted folder writes
  nothing; the exact APK installed over it opens with the same open tasks and task rows, leaves the
  converted files untouched on open, appends one line for a new task that survives a cold reopen; install
  identity, folder grant and SQLite integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks; a write appends and survives reopen.
  First open 31.3 s, warm reopens 37.3 / 36.9 s.
- **GTK upgrade from stable 129:** two cold reopens to the first list, normal exit 0, task rows equal,
  converted files unchanged, SQLite integrity ok.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the trial data: all 13 Media views equal to
  the development CLI's readback; `verify` PASS; copy deleted, handoff unchanged.

**rc.13's slow large-folder open, repeated on a quiet host** (published APKs, same lab, order
rc.12/13/13/12): first open 17.9 / 17.2 / 17.2 / 17.0 s; warm reopens 21.8-27.5 s in both. The 56-64 s
recorded for rc.13 came from the busy host; there is no regression.

**rc.14 against rc.13, after publication**, for the new Android SQLite build (published APKs, quiet
window, order rc.13/14/14/13): first open 22.6 / 21.6 / 17.2 / 17.3 s; warm reopens 31.4+26.8 /
31.6+26.8 / 21.7+21.8 / 21.9+21.8 s. The first two runs were slower for both versions as the host
settled; no difference between the versions. The acceptance times above are from a shared host.

Not covered: Windows GUI (the owner's own trial; hosted install/portable gates passed); GTK on an
unconverted v5 folder (last observed with rc.11); install over the published rc.13 (same format).

## Published and verified

[2026.12.1-rc.14](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.14)
published 2026-12-23T03:10:36Z, immutable prerelease, not Latest, with four assets. All four anonymous
downloads match the accepted hashes/sizes; signer/version, source/tag and reviewed notes PASS. Latest
remains 2026.12.0; all 75 prior releases/tags unchanged. [Public verification](public-verification.json).

## Isolated handoff

Per releases.md §6, for the owner's Android phone and Windows PC, each with a private copy of the Media
trial workspace, beside unchanged stable 129; live data untouched, no stable promotion. The PC gets the
exact published portable ZIP; the phone a packaging-only rebuild of 5bb7b9c3
(`com.reddraggone9.tandemlog.rc143`, not the published APK bytes). Install results are recorded in the
project's private notes.
