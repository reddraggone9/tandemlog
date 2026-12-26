# 2026.12.1-rc.26 / build157

## Scope and compatibility

- **Start with Media:** Media-only rows are restored as bytes and decoded on another isolate after the first list (history store
  generation 4, local only).
- **Start after the app was stopped:** the Task proof is marked while a start uses it, kept after the first list, and written again
  in small steps soon after a change ([history-store.md](../../design/history-store.md#task-projection-proof)).
- **Task rebuild:** checklist activity of an old recurring task is found by index, not by reading every record.
- **Start gate:** a Media library of a real one's size, and starts that follow a SIGKILL while the list was on screen.

**No history format change.** The first start after the update reads the logs once. Build 155 belongs to unpublished work and
build 156 to a stable candidate that was never published.

## Reviews

Media start: four review rounds. Kept proof: a reader who had not built it, GO, with random sequences of saves, undo, refresh,
seals, kills and rollbacks compared against strict rebuilds (68 seeds), and the indexed lookup compared with the scan. Two low
findings fixed with tests that fail without the fix. A second reader: GO for those lines; the notes were reworded as asked.
Known and left: after a folder switch the proof can be kept a moment before the list shows (no wrong rows possible); a kill within
about a second of a change still costs a rebuild.

## Local correctness and CI

Full suite, tooling tests and native Linux workflows passed on e4e2e904. Its CI
[51938385417](https://github.com/reddraggone9/tandemlog/actions/runs/51938385417) failed twice over: the Android job could not
download a Gradle plugin, and a test looked for a Linux-only path on Windows. The test was fixed in 9858762b (no other change) and
CI [51941759018](https://github.com/reddraggone9/tandemlog/actions/runs/51941759018) on it passed. The full local suite was not run again for that line.

## Reference performance

PASS on e4e2e904; the later test-only commit keeps its identity. First-pass misses that passed their automatic rerun:
`dense-2:task.capture.1`, `food-own-history:scaling:cardinality500.food.details.1`, `food-own-history:scaling:converted.task.metadata.tags.undo`, `task-own-history:scaling:task.capture.1`, `task-own-history:scaling:task.capture.3`. No label missed twice. Native cold start PASS: median 540 ms, after a kill 510 ms, budget
1000 ms for both; strict first launch 3270 ms.

## Candidate and exact acceptance

Signed candidate [51944535039](https://github.com/reddraggone9/tandemlog/actions/runs/51944535039) on 6b51151e. Candidate verification
[PASS](candidate-verification.json). Exact bytes in the retained synthetic labs ([receipt](native-acceptance51944535039.json)): Android
upgrade from stable 129, a large history on Android, Linux upgrade, and the Media CLI: all PASS. Windows: hosted install checks
only, no GUI pass.

Pixel 6a, a packaging-only rebuild of this source (own application ID) on a private copy of a real-size history with Media, time to
the first list by the app's own clock, one start each: after Home 1351 ms, killed in front 1386, after a change 1424, after a change
and Home 1360. rc.25 on the same history without Media took 20 to 22 s when killed in front.

## Publication

Published 2026-12-26T12:59:13Z as an immutable prerelease; Latest unchanged; 87 earlier releases and tags unchanged
([public verification](public-verification.json)).
