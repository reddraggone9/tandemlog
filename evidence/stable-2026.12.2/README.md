# Stable 2026.12.2 / build163

Promotion of [2026.12.2-rc.4](../prerelease-2026.12.2-rc.4/README.md) (build 162, source 5d693281). The owner confirmed the promotion on
2026-12-27 at 09:59 CST.

Version-only: this source, 49810c2d, differs from 5d693281 only in the version and build, the metainfo entry (the four `-rc.N` entries
replaced by one), the release notes, `design/status.md` and rc.4's evidence. The rc.4 reference and cold-start receipts are reused;
`reference_receipt.py verify` passes on this source. The history format is unchanged (v6).

Notes: cumulative since 2026.12.1 ([published text](publication/release-notes.md)). A separate reader checked them against both versions'
code, with probes run on both: go with fixes, all six taken over (ed81fadc).

Signed candidate [52134472038](https://github.com/reddraggone9/tandemlog/actions/runs/52134472038): all jobs passed; it is the only CI run of
this source. `verify-candidate.py` [PASS](candidate-verification.json): APK cd90b9cd…, signer pin, 2026.12.2/163, not debuggable.

## Acceptance of the exact candidate files

Invented data only ([receipt](native-acceptance.json)).

- **Android, from the public 2026.12.1, and over rc.4 with the 34 MiB history:** same install identity, folder grant and writer, task rows
  equal, folder unchanged by opening. A new task is appended to its own file only and survives two cold starts.
- **Linux Flatpak, from the public 2026.12.1 and over rc.4:** two cold opens each, normal exit, folder unchanged by opening, task rows
  equal, SQLite intact.

Not covered: Windows GUI (hosted install, replace and portable checks only); the changed screens and the agent CLI again (rc.4, same app code).

## Publication

Published 2026-12-27T16:46:15Z as an immutable release and Latest. The first draft upload met a 503 from GitHub; the same files were uploaded
into the same draft and passed the draft checks ([state](publication/release-state.json)). The anonymous download of all four files matches the
candidate, the notes match the reviewed bytes, and 93 earlier releases and 93 tags are unchanged
([public verification](publication/public-verification.json)).
