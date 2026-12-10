# 2026.12.1-rc.1 / build130

## Scope and compatibility

The Media module ([media.md](../../design/media.md)): a new `media` effect kind in
the v5 action with ten required families, incremental projection, store, import
plans, `tandemlog-cli media …`/MCP, frozen fixtures, and the Media section UI
(Slots, Lists, a list, All, Search, entry editor, session Undo, remembered section,
Android launcher shortcut, Activity labels). **Format change:** stable 2026.12.0
meets a `media` record with the Update screen and writes nothing (pinned fixture
proof; also checked on a real-data trial copy). New clients read all old history.
Not included: Dependabot #22 (next release).

## Reviews

- UX: brief in design/media.md §8; independent screenshot review of the native
  captures, findings fixed before RC (82be6855).
- Pre-freeze format/code review (r1): 3 must-fix (import provenance admitted only
  five families; out-of-range values read as damage instead of "Update the app";
  an "Untitled" ghost after Undo of a creation), partial playthrough dates decided
  yes, 9 smaller bugs (replay no longer a list's Next, same-day note order, status
  changes close open playthroughs, dated import status edits, …). All fixed
  test-first in 6074c2a8 with new frozen fixtures; existing fixture bytes unchanged.
- Notes review (separate reviewer, two rounds): the first image showed a real
  household slot setup taken from the test fixture, so it was replaced by the
  Lists view and a series list; type names, the slot suggestion, Lists, list
  add/exclude, partial dates, search, launcher shortcut and Activity labels
  corrected or added (bbf50b58).

## Reference registration (a42488f1)

The limits file gains six prospective `media.*` labels (budgets declared before
the first measurement; no existing budget changed): limits `e02af7c8…`, controller
`1c9c57a7…` (differs from `ce07993d…` only in the limits digest it pins).

## Local correctness and CI

Local: full flutter test 2,041 pass, tool Python 314 OK, analyze/format clean, AOT
media family 8/8, native Media UI workflow pass (6074c2a8). CI
[48430659898](https://github.com/reddraggone9/tandemlog/actions/runs/48430659898)
on 6074c2a8 all green (Android passed on its one infrastructure rerun: Gradle
could not resolve `org.jetbrains.kotlin.jvm` 2.2.20). CI
[48436291366](https://github.com/reddraggone9/tandemlog/actions/runs/48436291366)
on a42488f1: Android hit the same plugin resolution failure (not rerun); Windows
failed `agent_cli_test` "food add-another dates" at 00:07 UTC: the CLI uses the
Windows system zone while the test assumed `TZ=America/Chicago`, so it failed
whenever the UTC date was ahead of Chicago. Fixed in 343e2de7 (the test names
`--tz`; reproduced locally with a host zone of Pacific/Kiritimati: fails before,
passes after); the candidate's validation is its CI.

## Qualification

Request `43564dc3c26d30f820c8d462abb5d0b9` qualified bbf50b58 once (quiet fence,
torrents paused through the qBittorrent API): absolute and both growth budgets
PASS. One first-pass miss (`dense-2:writer300.refresh.tasks.unchanged` 10.30 ms vs
10 ms) cleared on the gate's automatic rerun (8.98 ms). Media labels: Start 8.2-9.6
ms, Undo 6.5-7.1 ms, projection rebuild 10.0-12.6 ms, views 0.1-2.8 ms, search
0.7-2.4 ms. An earlier attempt on the same request was refused at preflight before
claiming it (a phone logcat `adb` client counted as competing load); nothing was
measured. Receipt 5d0c3d0e; RC128's retained as `retained-2c16c09b`. Native cold
start median 560 ms (budget 1000 ms; 550, 580, 540, 560, 570).

## Candidate and exact acceptance

Signed candidate [48443444571](https://github.com/reddraggone9/tandemlog/actions/runs/48443444571)
on 343e2de7 passed all 12 jobs; candidate verification PASS (signer pin, v2 only,
non-debuggable). APK `619f67e2…`, Flatpak `298226c5…`. Exact APK/Flatpak installed
over stable 2026.12.0/129 in the retained synthetic Android and GTK labs (RC128 is
superseded by 129, same code): canonical files unchanged by install and
prefix-only after use, SQLite integrity, Android install identity and folder grant
PASS; Android launch and two cold reopens usable; GTK two cold reopens, normal exit
0. Exact Flatpak CLI on a private copy of a real-data Media trial (807 entries,
146 lists, 5 slots): fresh agent join 3.8 s, every list read back and checked
against the import plan (0 mismatches), `verify` PASS; copy deleted.
[Receipt](native-acceptance48443444571.json).
Not covered: Windows GUI (Lee's own trial; hosted install/portable gates passed);
Media was not driven by touch in the emulator (native Linux Media workflows in
CI and the real-data CLI check cover it).

## Published and verified

[2026.12.1-rc.1](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.1)
published 2026-12-10T01:31:42Z, immutable prerelease, not Latest, with the four
assets including the Windows portable ZIP. All four anonymous downloads match the
accepted hashes/sizes; signer/version, source/tag, reviewed notes and the pinned
image PASS. Latest remains 2026.12.0; all 63 prior releases/tags unchanged.
[Public verification](public-verification.json). The first draft attempt stopped
before any GitHub change (the draft's `git worktree add` lacked write access to
the checkout as the calling user); rerun as the checkout's owner.

## Isolated Android handoff

Background-installed **Tandemlog RC130 test** (`com.reddraggone9.tandemlog.rc130`,
owner-signed, 2026.12.1-rc.1/130) on Lee's phone beside unchanged stable 129.
Packaging-only rebuild of a42488f1 (app ID, label, activity name; a42488f1..343e2de7
changes only notes, evidence and one test), not the published APK bytes. Bound
folder: private copy in Documents/Tandemlog-RC130-test of a live snapshot (12-09
18:00) plus the full Media import written by the RC CLI; live data untouched.
Binding and first launch wait for Lee's folder picker. No stable promotion.
