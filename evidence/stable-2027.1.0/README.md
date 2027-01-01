# Stable 2027.1.0 / build168

One fix on top of stable 2026.12.4: dates in Media rows keep their day across New Year (a211da34, `mediaShortDate`). The owner
asked for it on 2027-01-01 and confirmed at 10:21 CST that it goes straight to stable, without a prerelease.

**Scope:** `lib/media/media_rows.dart` and its tests, the version, the release notes and the design docs. No dependency change; the
history format is unchanged (v6).

**Notes image:** native Linux build, 390 px wide, dark, invented games; before = 2605e4e9 (2026.12.4), after = a211da34.

**Review:** an independent reader checked the fix, its tests and the whole commit range before the push: nothing to change.

## Tests and qualification of 11585271

- Analyze, format, the full unit and widget suite, the tool tests and ten native Linux workflows passed locally; CI green.
- **Reference qualification:** PASS on its first complete run. An earlier start was refused before any workload, because an `adb` client was
  running. Four labels missed their first pass and passed the automatic rerun: `dense-food:food.product.addWithProduct.undo` and, with the
  large food history, `cardinality500.food.add.1.undo`, `cardinality500.food.details.3` and `food.product.addWithProduct.undo`.
- **Native cold start:** PASS, median 510 ms; after a kill 510 ms (510, 510, 510); budget 1000 ms for both.

## Candidate and exact acceptance

Signed candidate [53179203514](https://github.com/reddraggone9/tandemlog/actions/runs/53179203514): all jobs passed. `verify-candidate.py`
[PASS](candidate-verification.json): 2027.1.0/168, signer pin, not debuggable. Exact bytes, invented data unless said ([receipt](native-acceptance.json)):

- **Android, from the public 2026.12.4:** same install identity, folder grant and writer, task rows equal, folder unchanged by
  opening; a new task goes to its own file only and survives a cold reopen. A 34 MiB history opens with all 3,453 tasks.
- **Linux Flatpak, from the public 2026.12.4:** two cold opens, folder unchanged by opening, task rows equal, SQLite intact.
- **Media CLI** of the exact Flatpak on a private copy: every view as the source reads it; `verify` PASS.

Not covered: Windows GUI (hosted install, replace and portable checks only).

## Publication

Published 2027-01-01T19:01:06Z as an immutable release and Latest, after the upgrade tests. The first draft upload met a 503 from GitHub, as for
the stables before; the same files were uploaded into the same draft and passed the draft checks ([state](publication/release-state.json)).
The anonymous download of all four files matches the candidate, the notes and their image match the reviewed bytes, and
98 earlier releases and 98 tags are unchanged ([public verification](publication/public-verification.json)).
