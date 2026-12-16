# 0038 — Local database WAL checkpoints when the app is idle

Status: Accepted 2026-12-14 (option D of four: "run SQLite WAL checkpoints
while the app is idle"); implemented for rc.8.

## Context

The local profile database is a SQLite cache of the canonical per-device
logs, in WAL mode with `synchronous=FULL` and one exclusive connection.
SQLite checkpoints the WAL by itself once it holds ~1000 pages (4 MB), on
the commit that crosses the line. That commit pays the checkpoint (page
copies and fsyncs): during rc.7 qualification a timed Food details save
on the dense large fixture carried ~1.3 ms plus a tail of it, in rc.6 and
rc.7 alike. On a phone the same cost lands inside whichever save a person
happens to make.

## Decision

The app opens the profile with an idle checkpoint (2 s): after each
commit (and after each queued profile operation) a timer is re-armed;
when it fires with no transaction open, the app runs
`PRAGMA wal_checkpoint(PASSIVE)`. SQLite's own checkpoint stays as a
backstop at 10,000 pages (~40 MB) for a profile that is never idle that
long. Close cancels the timer (SQLite checkpoints on close as before).
Scratch opens, memory snapshots, tools, tests and the performance
benchmarks keep SQLite's default unless they ask for it.

Durability is unchanged: a commit is durable in the WAL at commit
(`synchronous=FULL`) whether or not it has been checkpointed; recovery
after a crash replays the WAL as before. No canonical data or format
changes (the database is a cache).

## Alternatives and consequences

- Benchmarks checkpointing after setup (B) or a looser bound (C) would
  only change what is measured. Rejected in favour of D.
- `wal_autocheckpoint=0` with idle checkpoints only: an always-busy
  profile's WAL would grow without bound. Rejected for the backstop.
- TRUNCATE/RESTART checkpoints: extra work and waits for no gain with one
  connection; PASSIVE copies everything here.

Consequences: saves no longer pay checkpoints in ordinary use; the WAL
file may grow to the backstop between idle moments (reads scan a larger
WAL index, negligible at this size); the checkpoint runs on the UI
isolate when nothing else is happening (about a millisecond for 1000
pages). The benchmarks still use SQLite's default, so their bounds keep
measuring the old periodic checkpoint: conservative, not loosened.

## Revisit trigger

Phone traces showing the idle checkpoint visible to a person (jank on an
idle screen), WAL growth near the backstop in real use, or a change to a
multi-connection design.
