# Stable 2026.12.0 / build129

Promotion of Lee-accepted [RC128](../prerelease-2026.12.0-rc.1/README.md), source 966d8553. Lee accepted 2026-12-07 15:05 CST: “Looks good! Let's publish it.”

Version-only promotion: pubspec version/build and the same-base metainfo RC entry replaced by one stable entry. This stable follows stable127 and covers one RC, so the stable notes body is byte-identical to RC128's independently reviewed notes (no media); no second review is required by the notes rule. No application source, dependencies, budgets or qualification identity changed. The RC128 reference (9b2778fd) and native cold-start (966d8553) receipts are reused after verification (`reference_receipt.py verify` and `native_cold_start.py verify` PASS on the promotion tree).

Signed candidate [47919278320](https://github.com/reddraggone9/tandemlog/actions/runs/47919278320) passed all 12 jobs on f4be8389 (reference-performance with the reused RC128 receipts); `verify-candidate.py` PASS (`candidate-verification.json`): APK 80a9799a…, signer pin, 2026.12.0/129, non-debuggable.

Scripted acceptance of the exact candidate APK and Flatpak (`native-acceptance.json`), both PASS: RC128→129 on the retained labs as RC128 acceptance left them, then 127→129 after restoring the exact public stable127 bytes and RC128's recorded stable127 data. Checked install identity (UID, firstInstallTime), retained folder grant, canonical files unchanged by install and prefix-only after use, SQLite integrity, usable Android launch plus two cold reopens, two GTK cold reopens with normal exit 0. Synthetic data only. Windows GUI remains Lee's own coverage.

[Anonymous public verification](publication/public-verification.json) PASS: published 2026-12-07 21:55:26 UTC as immutable Latest stable from a private draft with all four assets attached before publication; every download matches the accepted bytes, APK signer/version verified, [notes](publication/release-notes.md) match the reviewed bytes (no images), all 62 prior releases/tags unchanged; first attempt passed. [Release](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.0). Owner-device rollout is tracked outside this repository.
