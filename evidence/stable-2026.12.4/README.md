# Stable 2026.12.4 / build167

Promotion of [2026.12.4-rc.1](../prerelease-2026.12.4-rc.1/README.md) (build 166, source 030b3cbc). The owner confirmed the promotion on
2026-12-28 at 13:24 CST.

Version-only: this source, cd527897, differs from 030b3cbc only in the version and build, the metainfo entry (`-rc.1` replaced),
the release notes, `design/status.md`, `design/dependencies.md` and rc.1's evidence. The rc.1 reference and cold-start receipts are
reused; `reference_receipt.py verify` and `native_cold_start.py verify` pass on this source. The history format is unchanged (v6).

Notes: 2026.12.4 had one prerelease, so they are rc.1's reviewed bullets, word for word ([published text](publication/release-notes.md)).

Signed candidate [52368329165](https://github.com/reddraggone9/tandemlog/actions/runs/52368329165): all jobs passed; it is the only CI run of
this source. `verify-candidate.py` [PASS](candidate-verification.json): APK 41c8f35f…, signer pin, 2026.12.4/167, not debuggable.

## Acceptance of the exact candidate files

Invented data only ([receipt](native-acceptance.json)).

- **Android, from the public 2026.12.3, and from the public rc.1:** same install identity, folder grant and writer, task rows
  equal, folder unchanged by opening. A new task is appended to its own file only and survives two cold starts.
- **Linux Flatpak, from the public 2026.12.3 and from rc.1:** two cold opens each, normal exit, folder unchanged by opening, task rows
  equal, SQLite intact.

Not covered: Windows GUI (hosted install, replace and portable checks only); the 34 MiB history, the catalogue lookup and the agent CLI
again (rc.1, same app code).

## Publication

Published 2026-12-28T20:06:10Z as an immutable release and Latest. The first draft upload met a 503 from GitHub, as for 2026.12.3; the same
files were uploaded into the same draft and passed the draft checks ([state](publication/release-state.json)). The anonymous download of all
four files matches the candidate, the notes match the reviewed bytes, and 97 earlier releases and 97 tags are unchanged
([public verification](publication/public-verification.json)).
