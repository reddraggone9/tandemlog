# 2026.12.0-rc.1 / build128

## Scope and compatibility

Weekly-review fixes of 11-30 and 12-07, agent read-only open, and two dependency
updates. Saves held for a related change from folder sync now fail as
`HeldForSyncFailure` ("Waiting for related changes from folder sync…"; agent
`write_pending`, exit 7) instead of the "incomplete command; recover" message;
own uncertain appends keep their old error. Agent `tasks add` checks
`TaskCaptureResult` (no false "Added"; partial → `partial: true`). Agent reads and
dry runs open the real agent profile in a never-committed scratch session (no
temporary copy; dry-run copy in `<profile>/dry-run/`, swept under the lock); new
`tandemlog-cli refresh`. Purchase-suggestion rules, `food show` JSON contents,
product `rev` in text output, MCP `purchases_plan` not read-only and `food_edit`/
`undo` destructive. serde_json 1.0.154 → 1.0.157 (RUSTSEC-2026-0649/0650); Kotlin
2.5.0, AGP 9.4.1, Gradle 9.8.1 (supersedes Dependabot #1/#2). No format revision
or migration.

## Reviews

Independent code and notes review of 545c7b43..6bb5c0e5: PASS with fixes. Applied
in 72b514fc: a failed agent open now releases engine and identity lock even if the
profile close throws (an MCP server would otherwise refuse every later call as
`profile_in_use`); `refresh` closes on error; docs (status, empty-WAL wording,
`scratchNeedsWrite` names `refresh`); notes rewritten to the reviewer's text (one
bullet trimmed to a single change). Open, low: an always-rolled-back store
transaction relies on its `Never` body type for an exact savepoint (fails safe).

## Reference registration (0b7d6170)

Bender moved to kernel 7.3.6-arch1-2 and installed ZFS 2.4.5 (2.4.4 still loaded);
the serde bump changes `libtandemlog_text.so`. Controller `ce07993d…` and text
library `073419af…` registered; independent controller review PASS
([qualification doc](../../design/performance-reference-qualification.md#text-engine-and-arc-accounting-refresh-2026-12-07)).

## Local correctness and CI

Local on the combined line: format/analyze clean, cargo test, tool Python 314 OK,
flutter test 1966/1966; after review fixes agent/profile suites 74 PASS. CI
[47867920868](https://github.com/reddraggone9/tandemlog/actions/runs/47867920868)
on 72b514fc: all 10 jobs PASS (Android on the new Kotlin/AGP/Gradle tuple).

## Qualification

Request `2c16c09b28b916858e633f750855360e` qualified 72b514fc once (quiet fence,
torrents paused through the qBittorrent API): absolute and both growth budgets
PASS. One first-pass miss (`dense-2:writer300.refresh.tasks.unchanged` 10.04 ms vs
10 ms) cleared on the gate's automatic rerun (9.67 ms). Receipt 9b2778fd; RC126's
retained as `retained-52e14803`. Native cold start median 550 ms (budget 1000 ms;
580, 550, 550, 550, 550), 966d8553.

## Candidate and exact acceptance

Signed candidate [47883878261](https://github.com/reddraggone9/tandemlog/actions/runs/47883878261)
on 966d8553 passed all 12 jobs; candidate verification PASS (signer pin, v2 only,
non-debuggable). Exact APK/Flatpak installed over exact public stable 2026.11.5/127
in the retained synthetic Android and GTK labs: canonical files unchanged by install
and prefix-only after use, SQLite integrity, Android install identity and folder
grant PASS; Android launch and two cold reopens usable; GTK two cold reopens,
normal exit 0. Exact Flatpak CLI with a fresh agent profile: `refresh`, reads leave
the profile byte-identical, `food show` JSON contents, product text `rev`, plan
suggestions (name match; brand-only, joining-word and pack-count lines none),
`tasks add` saved, `verify` PASS. [Receipt](native-acceptance47883878261.json).
Not covered: Windows GUI (Lee's own trial; hosted install/portable gates passed);
the held-for-sync app message was not produced in a GUI run (store and agent tests
cover it).

## Published and verified

[2026.12.0-rc.1](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.0-rc.1)
published 2026-12-07T18:26:50Z, immutable prerelease, not Latest. All four anonymous
downloads match the accepted hashes/sizes; signer/version, source/tag and reviewed
notes PASS. Latest remains 2026.11.5; all 61 prior releases/tags unchanged.
[Public verification](public-verification.json).

## Isolated Android handoff

Background-installed **Tandemlog RC128 test** (`com.reddraggone9.tandemlog.rc128`,
owner-signed, 2026.12.0-rc.1/128) on Lee's phone beside unchanged stable 127.
Packaging-only rebuild of 72b514fc (app ID, label, activity name; 72b514fc..966d8553
changes only evidence), not the published APK bytes. Bound folder: private snapshot
copy in Documents/Tandemlog-RC128-test; live data untouched. Binding and first
launch wait for Lee's folder picker. No stable promotion.
