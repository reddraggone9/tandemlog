# 2026.12.4-rc.1 / build166

First prerelease after stable 2026.12.3.

## Scope

Dependency updates only; the app's own code is that of 2026.12.3 (in `lib/` one comment changed). Reasons, hashes and limits:
[dependencies.md](../../design/dependencies.md).

- **Flutter 3.47.5 -> 3.47.9 (Dart 3.13.4 -> 3.13.7)** for GHSA-frr6-h895-5pxp: the TLS code in the app on Android and Windows trusted
  certificates issued with the compromised eMudhra intermediate keys. The app's catalogue requests (IGDB, Twitch, TMDB) use it. It also
  brings the Windows engine's timer fix (flutter#192513).
- **sqlite3 3.9.3 -> 3.9.4** (SQLite 3.55.0), **path_provider 2.1.6 -> 2.1.7**, **Gradle 9.8.1 -> 9.9.4** (GHSA-586q-8676-p43g).
- No change of the history format.

## The certificate fix, shown

- **Dart on Linux against the public test servers with the real compromised chains** (emudhra.we-have-a-problem.com, the AAA root
  trusted): 3.13.4 accepts all six intermediates, 3.13.7 refuses all six with `certificate revoked`. The TMDB host is accepted by both.
- **In the released files:** BoringSSL's eight blocked key fingerprints are in `libflutter.so` (all three ABIs), `flutter_windows.dll` and the Windows
  command line tool of this release, and in none of those files of 2026.12.3.
- Not shown: a refused connection from inside the Android or Windows app. Its catalogue client only contacts the catalogue hosts.

## Local correctness and CI

Full suite on the update commit before the rebase: 3,366 passed, 7 skipped. On e1d90746: analyzer and format clean, 318 tooling tests.
CI [52344822135](https://github.com/reddraggone9/tandemlog/actions/runs/52344822135) on e1d90746: all jobs passed.

## Reference performance

PASS on e1d90746. Six first-pass misses that passed their automatic rerun, all scaling comparisons of one group in one process:
`copiedChecklist.titleAndNotes.save`, `copiedChecklist.metadata.complete` and its undo, `derivedSuccessor.metadata.tags`,
`derivedSuccessor.complete.nativeChecklist` and its undo. No label missed twice.

**Native cold start:** PASS, median 530 ms; after a kill 510 ms (560, 500, 510); budget 1000 ms for both.

## Candidate and exact acceptance

Signed candidate [52350361964](https://github.com/reddraggone9/tandemlog/actions/runs/52350361964) on 030b3cbc. Candidate verification
[PASS](candidate-verification.json). Exact bytes in the retained synthetic labs ([receipt](native-acceptance52350361964.json)): all PASS.

- **Android, from the public 2026.12.3:** same open tasks, files unchanged by opening, a new task goes only to this device's
  own file and survives a cold reopen; install identity, folder grant and SQLite integrity hold. A **34 MiB history** with all 3,453 tasks.
- **Linux, from the public 2026.12.3:** two cold opens, task rows equal, files unchanged.
- **Media CLI** of the exact Flatpak on a private copy of the trial data: 13 views as 2026.12.3's code reads them; `verify` PASS.
- **Catalogue lookup, the exact signed APK** on the lab emulator with an invented workspace: Add finds games (IGDB) and films (TMDB) with
  their covers; an added film is there after a restart. The same steps in public 2026.12.3 give the same screens' content.
- **Catalogue lookup, the exact Windows ZIP's command line tool** on a Windows PC: the same results as 2026.12.3.
Not covered: Windows GUI (hosted install and portable checks only); a phone; the text selection menu by touch.

## Notes review

A separate reader checked the notes against the commit range, the advisory and Flutter's changes 3.47.5...3.47.9: accurate; wording
taken over, the Windows timer fix added, a sentence of reassurance removed.

## Publication

Published 2026-12-28T18:45:26Z as an immutable prerelease; Latest stays 2026.12.3; 96 earlier releases and tags unchanged
([public verification](public-verification.json)).
