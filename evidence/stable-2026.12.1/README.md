# Stable 2026.12.1 / build158

Promotion of [2026.12.1-rc.26](../prerelease-2026.12.1-rc.26/README.md) (build 157, source 6b51151e). The owner confirmed the promotion
and the conversion of the live workspace on 2026-12-26 at 10:18 CST.

Version-only: this source, 85f483cb, differs from 6b51151e only in the version and build, the metainfo entry, the release notes, `design/status.md`
and rc.26's evidence. The rc.26 reference and cold-start receipts are reused. Builds 155 and 156 were never published.

**First stable with history format v6** ([ADR 0039](../../design/decisions/0039-slim-history-format-v6.md)) and with Media. A workspace
written by 2026.12.0 needs the one-time offline conversion.

Notes: cumulative since 2026.12.0 ([published text](publication/release-notes.md)).

Signed candidate [51951187231](https://github.com/reddraggone9/tandemlog/actions/runs/51951187231): all 12 jobs passed. `verify-candidate.py`
[PASS](candidate-verification.json): APK d0a93a46…, signer pin, 2026.12.1/158, not debuggable. Push CI
[51951187680](https://github.com/reddraggone9/tandemlog/actions/runs/51951187680) on the same source: success.

## Acceptance of the exact candidate files

- **Android, from 2026.12.0, real-size history** (private copy): on the folder not yet converted the candidate stops and writes nothing. With the
  converted folder it opens: same install identity, folder grant and writer, task rows equal, folder unchanged by opening. A new task is
  appended to its own file only and survives two cold starts.
- **Android, from rc.26, the same history:** installed over it; same checks, same result.
- **Android, from 2026.12.0, invented data** ([receipt](native-acceptance.json)): same checks. 2026.12.0 on a converted folder shows "Can't open your data
  folder" and writes nothing.
- **Linux Flatpak, from rc.26 and from 2026.12.0, invented data** (same receipt): two cold opens each, normal exit, folder unchanged by
  opening, task rows equal, SQLite intact.

Not covered: Windows GUI (hosted install, replace and portable checks only); Linux with a real-size history; the agent CLI inside this Flatpak
(it ran in rc.26).

## Publication

Published 2026-12-26T16:24:16Z as an immutable release and Latest. The anonymous download of all four files matches the candidate, the notes match
the reviewed bytes, and 88 earlier releases and 88 tags are unchanged ([public verification](publication/public-verification.json)).
