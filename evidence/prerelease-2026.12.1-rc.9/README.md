# 2026.12.1-rc.9 / build138

## Scope and compatibility

The owner's 2026-12-18 RC137 round on top of rc.8 (design/prerelease-notes.md and
[status.md](../../design/status.md)): Tasks, Food and Media share the Add button,
search field and empty-list look (Media list pages included; an empty list hides
its count and search); a title the app bar cuts shows in full at the top of its
entry or list page; Developer, Publisher, Genres and Platforms edit as separate
values with library suggestions; entry-page action rows keep one height at desktop
density; HLTB fields are named; Tasks drag draws one row, makes room once the
lifted row covers half of the next, and a drop doesn't slide in again.

**Format:** no change. rc.8 and rc.9 read and write the same records.

## Reviews

- UX review (independent, native Linux captures at the owner's 708x559 window and
  widget captures at phone 100%/200% text, dark/light): 0 blockers, 7 should-fix.
  Fixed: Media In progress hint wording (films and shows are watched), list empty
  hint names games, shows and movies as the Media filter does, empty list hides its
  0 of 0 count and search, Not set names never break over two lines (stacked
  below the label at large text), stale captures replaced; plain list icon (nit).
  Not changed: page values joined by commas (display, not in the reports); Tasks'
  toolbar shows the person's initial where Food and Media show the name at 708 px
  (the shared toolbar's existing fit rule: Tasks' open count takes the room);
  row titles that repeat the list name (needs the owner's call).
- Notes review (separate reviewer): PASS WITH CHANGES (image recaptured on the
  current source, HLTB bullet covers set and unset times, one change per bullet,
  empty-list count/search bullet added); recheck PASS.
- Notes image: Before = rc.8 (fc7aa2e3), After = 0faba50e, both native Linux
  frames at 708x559 from `integration_test/section_parity_capture_test.dart`
  (`TANDEMLOG_NATIVE_QA_SCREENSHOTS`); crop 708x330 from the top-left, 12 px
  border rgb(29,35,33), centered Noto Sans Medium 22 Before/After labels.

## Local correctness and CI

Full flutter test green on 0faba50e (2,431 pass / 5 skip); native Linux
section parity and Tasks drag polish (5/5; 4 of 5 fail on rc.8 code) pass;
analyze and format clean. CI
[50477727781](https://github.com/reddraggone9/tandemlog/actions/runs/50477727781)
on 5a615514 and
[50481125263](https://github.com/reddraggone9/tandemlog/actions/runs/50481125263)
on 0faba50e: all 10 jobs green. 8d01c043 changes only the notes and their image.

## Qualification

No benchmark, tool, lockfile or native-engine change: the RC137 controlled-reference
receipt (request `3b1f1d99…`) and native cold start (median 470 ms) still verify for
this source (`reference_receipt.py verify`, `native_cold_start.py verify`), so no new
qualification ran.

## Candidate and exact acceptance

Signed candidate [50482808888](https://github.com/reddraggone9/tandemlog/actions/runs/50482808888)
on 8d01c043: every job green on the first attempt. Candidate verification PASS (signer
pin, v2 only, non-debuggable). APK `29ce94b5…`, Flatpak `3a1ff95b…`, portable ZIP
`fd2eaab3…`. [Candidate verification](candidate-verification.json).

Exact APK/Flatpak installed in the retained synthetic Android and GTK labs over
2026.12.1-rc.8/137 (the previous published RC) and over stable 2026.12.0/129 (exact
public 129 bytes with the recorded stable data restored): canonical files unchanged by
install and prefix-only after use, SQLite integrity, Android install identity and
folder grant PASS; Android launch and two cold reopens usable; GTK two cold reopens,
normal exit 0. Exact Flatpak CLI on a private copy of the real-data Media trial bytes
handed to the owner's devices: every view for both people equal in total and order to
a development-CLI readback (built from the release source) of the same bytes, the
Together queue the same for both people, all 166 lists read, `verify` PASS; copy
deleted, handoff copy unchanged. [Receipt](native-acceptance50482808888.json). Not
covered: Windows GUI (the owner's own trial; hosted install/portable gates passed).

## Published and verified

[2026.12.1-rc.9](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.9)
published 2026-12-19T12:16:01Z, immutable prerelease, not Latest, with the four assets
including the Windows portable ZIP. All four anonymous downloads match the accepted
hashes/sizes; signer/version, source/tag, reviewed notes and the note image PASS.
Latest remains 2026.12.0; all 70 prior releases/tags unchanged.
[Public verification](public-verification.json).

## Isolated handoff

Per [releases.md](../../design/releases.md) §6, on both the owner's Android phone and
Windows PC, each with a private copy of the Media trial workspace; live data untouched;
no stable promotion. "Tandemlog RC138 test" from the exact published portable ZIP on
the PC, and a packaging-only rebuild of 8d01c043 (`com.reddraggone9.tandemlog.rc138`,
owner-signed, not the published APK bytes) on the phone, each beside unchanged stable
129; the RC137 tests were removed. Install results are recorded in the project's
private notes.
