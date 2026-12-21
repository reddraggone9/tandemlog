# 2026.12.1-rc.11 / build140

## Scope and compatibility

History format v6 ([ADR0039](../../design/decisions/0039-slim-history-format-v6.md)) and the
owner's 2026-12-20 Media Next rules (design/prerelease-notes.md and
[status.md](../../design/status.md)).

**Format:** changes. rc.11 reads and writes protocol 6 only. An existing folder is converted once,
offline, while every device is closed and synced; rc.11 on an unconverted folder shows "Can’t open
your data folder … Unsupported workspace. Use the coordinated offline conversion before opening it."
and changes nothing; stable 2026.12.0 and earlier on a converted folder show "Can’t open your data
folder" and write nothing. The notes lead with this.

## Reviews

- UX review (independent; native captures, private): PASS WITH CHANGES; fixes in 0787d3d8 (a slot's
  Series is the second line of its own radio row, "Put back in order", "Next game of a chosen Series").
- Notes review (separate reviewer): FAIL r1 (missing protocol-6 compatibility note; split bullets;
  synthetic ™ example); all findings applied in 92d7d5f8, and the compatibility wording checked
  against the shipped strings and a GTK run of the candidate on an unconverted folder.

## Local correctness and CI

Media tests 452 pass; CI [50688059416](https://github.com/reddraggone9/tandemlog/actions/runs/50688059416)
on 0787d3d8 all green; the candidate's own full matrix on 14cfd4eb green.

## Qualification

The kernel moved to 7.3.9-arch1-1 on 2026-12-19; the controller refused it until the reviewed
re-pin (08f2ae44, [ARC accounting kernel refresh (2026-12-20)](../../design/performance-reference-qualification.md#arc-accounting-kernel-refresh-2026-12-20),
independent review: approve). A second request stopped at plan preflight on an idle lab ADB server
(no workload ran). Request `c88a39c0…` on 08f2ae44: PASS, six first-pass misses cleared on rerun,
none confirmed. Native cold start PASS (median 480 ms, strict first launch 1720 ms). Sealed in
14cfd4eb; RC137's receipt retained as `retained-3b1f1d99`.

## Candidate and exact acceptance

Signed candidate [50699385452](https://github.com/reddraggone9/tandemlog/actions/runs/50699385452)
on 14cfd4eb: every job green on the first attempt, including reference performance. Candidate
verification PASS (signer pin, v2 only, non-debuggable). APK `fceb3dd8…`, Flatpak `960b03ef…`,
portable ZIP `8cd8efc3…`. [Candidate verification](candidate-verification.json).

Exact bytes in the retained synthetic labs ([receipt](native-acceptance50699385452.json)):

- **Android upgrade from stable 129:** exact public 129 with RC130's synthetic v5 data opens (3 open);
  the folder is converted by the release checkout's converter (v5 and v6 replays equal); stable 129
  on the converted folder shows "Can’t open your data folder" and writes nothing; the exact APK
  installed over it opens, adopts the v6 workspace (this folder's old task cache dropped, 24/24 task
  rows equal, 3 open), leaves the converted files untouched on open, appends one v6 line for a new
  task (replay +1 record, +1 task row), two cold reopens show it; install identity, folder grant and
  SQLite integrity hold.
- **Android, 34 MiB v6 history file:** opens with all 3,453 tasks (onboarding ready 29.1 s on a
  fresh profile; warm reopens 41.4 / 37.1 s to the first list with ~21 s main-thread stalls on the
  emulator), a write appends and survives reopen.
- **GTK upgrade from stable 129:** exact public 129 Flatpak with RC130's synthetic data, folder
  converted, exact candidate Flatpak installed over it: two cold reopens to the first list
  (299 / 202 ms), normal exit 0, v6 adopted, 40/40 task rows equal, converted files unchanged,
  SQLite integrity ok. On an unconverted v5 folder the candidate shows the conversion message and
  leaves the folder unchanged.
- **Media CLI:** the exact Flatpak's CLI on a private copy of the v6 trial bytes handed to the
  owner's devices: all 13 Media views for both people equal, key for key, to the development rc.11
  CLI's readback of the same bytes; `verify` PASS; copy deleted, handoff unchanged.

Not covered: Windows GUI (the owner's own trial; hosted install/portable gates passed); install over
the published rc.10 (same v5 format and the same conversion and adoption path as stable 129).

## Published and verified

[2026.12.1-rc.11](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.11)
published 2026-12-21T01:17:40Z, immutable prerelease, not Latest, with the four assets including the
Windows portable ZIP. All four anonymous downloads match the accepted hashes/sizes; signer/version,
source/tag and reviewed notes PASS. Latest remains 2026.12.0; all 72 prior releases/tags unchanged.
[Public verification](public-verification.json).

## Isolated handoff

Per [releases.md](../../design/releases.md) §6, on both the owner's Android phone and Windows PC,
each with a private v6 copy of the Media trial workspace (converted and proven: reverse proof,
cross-check and replay equal); live data untouched; no stable promotion. "Tandemlog RC140 test" from
the exact published portable ZIP on the PC, and a packaging-only rebuild of 14cfd4eb
(`com.reddraggone9.tandemlog.rc140`, owner-signed, not the published APK bytes) on the phone, each
beside unchanged stable 129. Install results are recorded in the project's private notes.
