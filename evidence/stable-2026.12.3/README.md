# Stable 2026.12.3 / build165

Promotion of [2026.12.3-rc.1](../prerelease-2026.12.3-rc.1/README.md) (build 164, source ff916f84). The owner confirmed the promotion on
2026-12-28 at 10:17 CST.

Version-only: this source, 5908fd8c, differs from ff916f84 only in the version and build, the metainfo entry (`-rc.1` replaced),
the release notes, `design/status.md` and rc.1's evidence. The rc.1 reference and cold-start receipts are reused;
`reference_receipt.py verify` passes on this source. The history format is unchanged (v6).

Notes: 2026.12.3 had one prerelease, so they are rc.1's reviewed bullets, line for line, under two headings
([published text](publication/release-notes.md)).

Signed candidate [52335607117](https://github.com/reddraggone9/tandemlog/actions/runs/52335607117): all jobs passed; it is the only CI run of
this source. `verify-candidate.py` [PASS](candidate-verification.json): APK 57125230…, signer pin, 2026.12.3/165, not debuggable.

## Acceptance of the exact candidate files

Invented data only ([receipt](native-acceptance.json)).

- **Android, from the public 2026.12.2, and from the public rc.1:** same install identity, folder grant and writer, task rows
  equal, folder unchanged by opening. A new task is appended to its own file only and survives two cold starts.
- **Linux Flatpak, from the public 2026.12.2 and from rc.1:** two cold opens each, normal exit, folder unchanged by opening, task rows
  equal, SQLite intact.

Not covered: Windows GUI (hosted install, replace and portable checks only); the 34 MiB history, the changed screens and the agent CLI
again (rc.1, same app code).

## Publication

Published 2026-12-28T17:01:50Z as an immutable release and Latest. The first draft upload met a 503 from GitHub, as for 2026.12.2; the same
files were uploaded into the same draft and passed the draft checks ([state](publication/release-state.json)). The anonymous download of all
four files matches the candidate, the notes match the reviewed bytes, and 95 earlier releases and 95 tags are unchanged
([public verification](publication/public-verification.json)).
