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
Scratch opens, memory snapshots, tools and tests keep SQLite's default
unless they ask for it.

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
pages).

## Benchmarks open the profile as the app does (request, 2026-12-23)

After rc.8 the performance benchmark kept SQLite's default, so its bounds
went on measuring the old periodic checkpoint. In the qualifications of rc.16
to rc.19 that checkpoint fell inside `converted.checklist.delete`, on the
food history only; in rc.19 the label missed its growth bound in both passes.
About half of the extra time over dense-1 (2.3 of 5 ms) was the checkpoint,
which the app no longer runs in a save; most of the rest was garbage
collection that happened to fall there. In ten paired diagnostic runs the
label missed 5 times with SQLite's default and once with the app's setting,
so a single miss stays possible.

Asked "May Tandemlog's speed check open the database the way the app does?",
with the note that the limits stay and what is measured changes, the
household answered: "Yes, change the check" (2026-12-23). The benchmark's
profile opens now pass the app's idle checkpoint (2 s). The agent CLI calls
keep SQLite's default, as the real CLI does. This is a change of method, not
of budget: limits, samples and the rerun rule are as before. Option B above
put a checkpoint where the app has none; this uses the app's own setting.

What it gives up: checkpoint work used to land inside some timed actions (in
one full diagnostic run, five on the food history and one on dense-2) and is
now in none of those. A costlier checkpoint, or an action that writes much
more and so brings the next one forward, no longer shows up that way. Each
action's own writes are still timed.

## Revisit trigger

Phone traces showing the idle checkpoint visible to a person (jank on an
idle screen), WAL growth near the backstop in real use, or a change to a
multi-connection design.
