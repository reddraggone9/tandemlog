# 2026.12.1-rc.7 / build136

## Scope and compatibility

A Series list that mixes games with films, shows or books keeps following IGDB for
its games and never adds or drops the other members; a list of only films or shows is
still not followed ([media.md](../../design/media.md) §10 "Lists"). One undated notes
field per Media entry and per list, the collaborative text task notes use (new
families `entry.notes`/`list.notes`; older dated notes are shown after the field until
a save or `media notes migrate` takes them in; media.md §2 "Notes"). TMDB ids in the
stored path form are read as `movie:ID` / `tv:ID`. A run counts a done member with a
replay planned as not done (media.md "Runs"). 12-14 review fixes, agent CLI
`media list --full` and `media notes get/set/migrate`, and faster agent opens (split
decode; MCP keeps the decoded history between calls).

**Format:** records of the new `entry.notes`/`list.notes` families stop rc.6 and older
installs with the update message (closed key sets), as §2 describes. Stable
2026.12.0 still meets any `media` record with the Update screen and writes nothing.

## Reviews

- 12-14 review pass: all medium, low and agent-interface findings fixed before the
  release head (b067470c..bc336abf).
- Notes review (separate reviewer): two overstated bullets corrected and eleven
  missing user-visible changes added (0abd8cd7).

## Local correctness and CI

Full flutter test 2,382 pass / 2 skip on 3e3ddee5, format and analyze clean. CI
[49284128788](https://github.com/reddraggone9/tandemlog/actions/runs/49284128788)
on 4c28d067 and
[49299356740](https://github.com/reddraggone9/tandemlog/actions/runs/49299356740)
on 0abd8cd7 (docs only after it): all 10 jobs green.

## Qualification

New notes labels registered with their limits digest (a69a26e7; controller `aab7b8c3…`
= the reviewed kernel 7.3.8 controller with only the limits line changed).

The first request (`9bb8e346`, on 4c28d067) failed
`food-own-history:scaling:cardinality500.food.paired.details.save` growth twice
(10.603 / 11.774 ms against bounds 9.67 / 9.42). Interleaved A/B on the 2-CPU cap
(n=20) showed no rc.7 regression (rc.6 large 7.35 ms, rc.7 7.24 ms median): the tail is
SQLite's periodic WAL auto-checkpoint landing inside the timed save on the large
fixture, present in rc.6 too. The owner chose one requalification as-is, with no
budget, gate or benchmark change; idle-time checkpoints are a separate item for the
next release.

Request `f78c5d86…` on 0abd8cd7 (same controller, quiet fence): absolute and both
growth budgets PASS; four first-pass misses cleared on the gate's automatic rerun,
none confirmed; the food details save passed on its first pass. Native cold start
median 460 ms (budget 1000 ms), strict first launch 2350 ms. Receipt b26e2b0f; RC135's
retained as `retained-d2b311e3`.

## Candidate and exact acceptance

Signed candidate [49412552917](https://github.com/reddraggone9/tandemlog/actions/runs/49412552917)
on b26e2b0f: every job green on the first attempt. Candidate verification PASS (signer
pin, v2 only, non-debuggable). APK `8c9b237b…`, Flatpak `c62eb098…`, portable ZIP
`b2386121…`. [Candidate verification](candidate-verification.json).

Exact APK/Flatpak installed in the retained synthetic Android and GTK labs over
2026.12.1-rc.6/135 (the previous published RC) and over stable 2026.12.0/129 (exact
public 129 bytes with the recorded stable data restored): canonical files unchanged by
install and prefix-only after use, SQLite integrity, Android install identity and
folder grant PASS; Android launch and two cold reopens usable; GTK two cold reopens,
normal exit 0. Exact Flatpak CLI on a private copy of the real-data Media trial bytes
handed to the owner's devices: every view for both people (In progress, Ongoing,
Finished, Solo and Together backlogs, Owned, unplanned; all pages) equal in total and
order to a development-CLI readback of the same bytes, the Together queue the same
for both people, all 166 lists read, `verify` PASS; copy deleted, handoff copy
unchanged. [Receipt](native-acceptance49412552917.json). Not covered: Windows GUI
(the owner's own trial; hosted install/portable gates passed).

## Published and verified

[2026.12.1-rc.7](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.7)
published 2026-12-15T02:28:13Z, immutable prerelease, not Latest, with the four assets
including the Windows portable ZIP. All four anonymous downloads match the accepted
hashes/sizes; signer/version, source/tag and reviewed notes PASS. Latest remains
2026.12.0; all 68 prior releases/tags unchanged.
[Public verification](public-verification.json).

## Isolated handoff

Per [releases.md](../../design/releases.md) §6, on both the owner's Android phone and
Windows PC, each with a private copy of the Media trial workspace; live data untouched;
no stable promotion. "Tandemlog RC136 test" from the exact published portable ZIP on
the PC, and a packaging-only rebuild of b26e2b0f (`com.reddraggone9.tandemlog.rc136`,
owner-signed, not the published APK bytes) on the phone, each beside unchanged stable
129. Install results are recorded in the project's private notes.
