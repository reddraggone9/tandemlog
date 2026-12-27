> Moved from `design/status.md` when 2026.12.2 was published (2026-12-27). What each
> prerelease of 2026.12.2 brought, as written then. Not current status: see [current status](../status.md).

# Prereleases of 2026.12.2

In the prerelease 2026.12.2-rc.1: a show watched on after
a drop is In progress again; a planned show counts what its people watched from
the day they planned it ([media.md](../media.md) "The day of planning"); when one drops
a show shared with someone, it waits in the other's Solo backlog too (taken back
in the next version, below); a save no
longer copies the large Food indexes or walks this installation's whole chain; the proof
that stored Task rows are right is written with each change instead of after it, so
a start without new records writes nothing and a kill right after a change costs no
rebuild ([history-store.md](../history-store.md) "Task projection proof").

In the prerelease 2026.12.2-rc.2: a drop of what is shared leaves nobody a Solo
row, and Move to Solo is a menu entry ([media.md](../media.md) "Move to Solo"); owned
DLC has entries of its own, shown on the game's page; a followed series keeps its own
games and leaves out guest appearances ([media.md](../media.md) "Crossovers"); the first
action on an untouched repeating occurrence no longer checks the whole history
([task-latency-repair.md](../task-latency-repair.md)).

In the prerelease 2026.12.2-rc.3: hours and Last played of a game are each
person's own ([media.md](../media.md) "Whose play"); Move to Solo moves only what was
held, and a show only the other had begun stays in their Solo backlog
([media.md](../media.md) "Move to Solo"). One new optional key, `personMinutes`: once
somebody sets hours by hand, an older install stops with the update message. No
conversion.

In the prerelease 2026.12.2-rc.4: the last episode after a drop finishes the
show for whoever watched it, also when only a source recorded it, and a show gone on
with after its Solo row was taken out is in the backlog again once it is stopped,
and a shared list's show is In progress also for the one who sees it for the first time
([media.md](../media.md) "Watched out", "Watching without a run"); a tick of a repeating
task no longer indexes the task's history once per earlier occurrence
([task-latency-repair.md](../task-latency-repair.md)). The history format is unchanged.
