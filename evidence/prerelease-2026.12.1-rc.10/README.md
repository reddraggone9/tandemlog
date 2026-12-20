# 2026.12.1-rc.10 / build139

## Scope and compatibility

The owner's 2026-12-19 round on top of rc.9 (design/prerelease-notes.md and
[status.md](../../design/status.md)): Tasks, Food and Media lay the toolbar out by
width, text size and the person's name only, so the same controls sit in the same
places in all three, and Add, Undo and Filter become icons when enlarged text leaves
their labels no room; fields with several values are joined with " · " instead of
commas; Media list rows drop the list's name only where a subtitle separator (a colon,
or a spaced hyphen, en dash or em dash) follows it, decided row by row, after the
owner rejected rows cut to fragments such as "2" or "the Hedgehog".

**Format:** no change. rc.9 and rc.10 read and write the same records.

## Reviews

- UX review (independent; native Linux captures at phone 412x892, the owner's
  708x559 window and 1280x800, dark, 1x, plus the rendered row titles of every list
  the rule touches): PASS WITH CHANGES, 0 blockers. Toolbar controls pixel-identical
  across the three sections at all three widths; no row cut to a fragment. Not
  changed in this RC (present in rc.9 already, queued for the next): Add/Undo vs
  Undo/Filter spacing, the entry header's 3-platform/2-developer limit without a
  "+N", letter tiles taken from the full title. Blank covers in two captures were
  images still loading. Not captured: light theme and 200% text (the toolbar is
  swept at 320-1600 px x 1/1.3/2x text by `test/toolbar_section_parity_test.dart`).
- Notes review (separate reviewer): PASS WITH CHANGES (toolbar wording says the
  sections match rather than that nothing moves, large-text icons as their own
  bullet, " · " scope); recheck PASS. No images needed.

## Local correctness and CI

Full flutter test on the release source: 2,440 pass / 5 skip (two Media tests
updated for the new title rule); native Linux `task_flow_test.dart` 281/281 and the
activity, food row selection, food toolbar, section navigation, section parity and
toolbar parity workflows pass; analyze and format clean. CI
[50648522752](https://github.com/reddraggone9/tandemlog/actions/runs/50648522752)
on d95c1150: all 10 jobs green.

## Qualification

No benchmark, tool, lockfile or native-engine change: the RC137 controlled-reference
receipt (request `3b1f1d99…`) and native cold start still verify for this source
(`reference_receipt.py verify`, `native_cold_start.py verify`), so no new
qualification ran.

## Candidate and exact acceptance

Signed candidate [50651279065](https://github.com/reddraggone9/tandemlog/actions/runs/50651279065)
on d95c1150: every job green on the first attempt. Candidate verification PASS (signer
pin, v2 only, non-debuggable). APK `93b09b29…`, Flatpak `ebd00ff3…`, portable ZIP
`caa75509…`. [Candidate verification](candidate-verification.json).

Exact APK/Flatpak installed in the retained synthetic Android and GTK labs over
2026.12.1-rc.9/138 (the previous published RC) and over stable 2026.12.0/129 (exact
public 129 bytes with the recorded stable data restored): canonical files unchanged by
install and prefix-only after use, SQLite integrity, Android install identity and
folder grant PASS; Android launch and two cold reopens usable; GTK two cold reopens,
normal exit 0. Exact Flatpak CLI on a private copy of the real-data Media trial bytes
handed to the owner's devices: every view for both people equal in total and order to
the rc.9 development-CLI readback of the same bytes (unchanged since), the Together
queue the same for both people, all 166 lists read, `verify` PASS; copy deleted,
handoff copy unchanged. [Receipt](native-acceptance50651279065.json). Not covered:
Windows GUI (the owner's own trial; hosted install/portable gates passed); the changed
list rows and toolbar were exercised natively on Linux, not in the Android lab.

## Published and verified

[2026.12.1-rc.10](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.10)
published 2026-12-20T17:19:20Z, immutable prerelease, not Latest, with the four assets
including the Windows portable ZIP. All four anonymous downloads match the accepted
hashes/sizes; signer/version, source/tag and reviewed notes PASS. Latest remains
2026.12.0; all prior releases/tags unchanged.
[Public verification](public-verification.json).

## Isolated handoff

Per [releases.md](../../design/releases.md) §6, on both the owner's Android phone and
Windows PC, each with a private copy of the Media trial workspace; live data untouched;
no stable promotion. "Tandemlog RC139 test" from the exact published portable ZIP on
the PC, and a packaging-only rebuild of d95c1150 (`com.reddraggone9.tandemlog.rc139`,
owner-signed, not the published APK bytes) on the phone, each beside unchanged stable
129; older RC tests are removed after the new one verifies. Install results are
recorded in the project's private notes.
