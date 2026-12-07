# Stable 2026.12.0 / build129

Promotion of Lee-accepted [RC128](../prerelease-2026.12.0-rc.1/README.md), source 966d8553. Lee accepted 2026-12-07 15:05 CST: “Looks good! Let's publish it.”

Version-only promotion: pubspec version/build and the same-base metainfo RC entry replaced by one stable entry. This stable follows stable127 and covers one RC, so the stable notes body is byte-identical to RC128's independently reviewed notes (no media); no second review is required by the notes rule. No application source, dependencies, budgets or qualification identity changed. The RC128 reference (9b2778fd) and native cold-start (966d8553) receipts are reused after verification (`reference_receipt.py verify` and `native_cold_start.py verify` PASS on the promotion tree).
