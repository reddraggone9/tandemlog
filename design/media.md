# Media tracker

Status: **released in stable 2026.12.1** (build 158, 2026-12-26), format r2.
The format is frozen since then: changes need a new required revision that older
versions refuse ([schema.md](schema.md)).

## 1. Goal (request, 2026-12-09)

A list in Tandemlog to "play entire series of video games and keep track of
which ones I have and haven't played and beaten", as "a media backlog or a
media tracker rather than a game tracker that also happens to have media". It
replaces Grouvee and an old Pokémon checklist. The household uses it directly; its
agent, Vex, reads it through `tandemlog-cli` for picks when asked.

Agreed requirements (spec walk-through with a household member, 2026-12-09): statuses Backlog /
In progress / Finished / Dropped (Parked dropped 2026-12-09: a dropped game
returns to the backlog and the next start is a fresh playthrough); playthrough history
with dates and completion level, several per entry; ordered Series
lists (release order) and Developer lists with exclusions, where any entry can
be pulled out and stays in its lists through every status; ownership
(platform, physical/digital, several); metadata (genre, developer, publisher,
release date, platforms; IGDB for games, TheTVDB for shows) filled
automatically; HowLongToBeat main/100% and an OpenCritic score for games; a
Credits/100% target set automatically and overridable by hand; per-entry notes
as one undated field (request 2026-12-13: "I don't *do* these [journal
notes], do I? I was imagining more of a single, undated notes field"; dates
belong on playthroughs, not notes), including on unreleased entries; a Slots view showing each rotation slot's
games and, for an empty slot, the app's own model-free next candidate, with no
warnings; a finish verdict of Loved it / Glad I played it / Wish I'd spent the
time elsewhere instead of star ratings; Grouvee and an Obsidian backlog note
imported. The rest of this document is method and can change.

## 2. Format (module `media`, revision 2)

A third module beside `tasks` and `food`, in the existing unified action
([schema.md](schema.md)): each Media operation is a `tandemlog.operation`
v1 envelope with `module: "media"`, carried by the effect kind `media` in the
same v5 action. Same per-writer chain, logical sequence, frontier, admission,
size limits and provenance; one user action is one record and one Undo. No
manifest change, epoch or conversion.

**Revision 2 is the first released format.** Revision 1 was a test build's
and no stable release wrote Media, so readers keep no path for what only
prerelease builds wrote (decided 2026-12-21: "There's no point in hanging
onto code to support a format that the stable logs will never see"); test
workspaces are rebuilt from the import plan. Once a stable release writes
Media, the compatibility rule of [AGENTS.md](../AGENTS.md) applies in full.

**Older installs fail closed.** A release before Media does not know the
`media` effect kind and raises "…Update the app; history was preserved.";
the unified admission stops Tasks and Food at the last good state without
writing. `test/media_old_reader_test.dart` runs the published stable
2026.12.0 `lib/` (f4be8389) in its own process against an app Add and an
import action: refused whole, own and peer, running and on reopen, every
byte kept. Within Media every value
object has a closed key set and every choice a closed list, so a later
revision or field stops an r2 install with the update message; the record
passed its content hash, so only a hash or chain failure reads as damage.
**Revision rule:** a change that alters what an accepted record means is a
new revision of its families; a new key, choice or bound that older
installs already refuse whole with the update message (tested against the
older build) ships without one.

**People are person IDs** (the workspace's people, as task assignees), never
names: playthrough `who`/`watchers`, list `owners`, run/queue/slot `person`,
Together run/queue `people`,
`watches` keys. There is no built-in person; a view is for the person this
device opens as.

Families (`subject` is the entry, list, run, queue, slot, source record or
setting ID; the space for Undo):

| Family | Value |
|---|---|
| `entry.import` | one complete entry: `values` (type, title, partOf, added, addonOf), `manual`, `auto` (by source), `addons` (decisions), `owned[]`, `playthroughs[]` |
| `entry.edit` | base fields and manual layer, fieldwise: `values` (incl. `deleted`), `manual`, `useAuto` (fields, or `ids.<key>` / `watches.<key>` / `personMinutes.<person>`, whose manual value is removed), `addons` (catalogue id → included / skipped / null); an edit that sets the title creates the entry |
| `entry.auto` | automatic layer of one `source`: `auto` (fields; keyed fields merge per key, null removes), optional `replace: true` (the source's earlier values not named are removed: a relink) |
| `playthrough.edit` | one playthrough `{id, …fields, deleted?}` |
| `owned.edit` | one item `{id, …fields, deleted?}` |
| `entry.notes`, `list.notes`, `playthrough.notes` | one save of the entry's, list's or playthrough's notes field: `update` (Yrs update, Base64), `text` (the field as its author saw it after saving), `after` (the last notes save it built on), `undoes` (a save it takes back); `playthrough.notes` is its entry's operation and names the `playthrough` (2026.12.1-rc.17) |
| `list.edit` | `values` (name, kind, owners, catalog, deleted) and `members[]` `{entry, auto?, in?, excluded?, manualPosition?, after?}` |
| `run.edit` | `values` (list, queue, person for a Solo run / people for a Together run, goal, scope `all`/`chosen`, `since` a day or null, deleted) and `members[]` `{entry, in?, last?, since?}` (`since` a day, `ever` or null) |
| `queue.edit` | `queue` Solo with `person`, or `queue` Together with `people` (sorted, unique, at least one); `rows[]` `{target, kind entry/run, position?, saved?, removed?, since?}` (`since` a day or null, entry rows only) |
| `slot.edit` | `values` (name, person, position, candidates `tags`/`series`, list, deleted) |
| `source.edit` | `key` and `values` (name, description, schedule, notes, lastRun, lastChange, status) |
| `setting.edit` | `name` (`igdb.clientId`, `igdb.clientSecret`, `tmdb.apiKey`) and `value` (null removes) |
| `media.undo` | `retracts: writer:sequence` |

**Playthrough:** `state` planned / inProgress / ongoing / finished / dropped,
`who` (household people who play, sorted), `watchers` (household people who
watch), `with` (free text: people outside the household), `goal` (Credits,
100% or short text), `started`, `finished` (YYYY, YYYY-MM or YYYY-MM-DD),
`level` (Credits, Credits + extras, 100%, Watched, Read, unknown), `verdict`
(Loved it / Glad I played it / Wish I'd spent the time elsewhere), `minutes`,
`platform`, `slots` (slot IDs), and optional `platformReason` and
`platformIgdb` (§13). A planned playthrough holds the details of the next
playthrough (company, goal, platform and why, slots) and decides no count
(rc.12, §3 "Counting from a date"). Of a show or season its `started` is the
day it was planned (§3 "The day of planning"); shown as `Planned` in the
editor, `plannedOn` in the CLI.

**Notes** (request 2026-12-13, 19:40: "I don't *do* these [journal notes], do
I? I was imagining more of a single, undated notes field"; at 19:36: dates
belong on playthroughs, not notes; 19:42: "We already have a text field
that merges edits. That seems appropriate here, no? Anywhere else in this
RC work?"). Goal: one Markdown notes field per entry, like a task's, that
two people can edit at once without losing either's words. Method: the
collaborative text tasks use ([ADR0010](decisions/0010-collaborative-text-adoption.md),
the same native Yrs engine), for an entry's notes and a list's notes. Each
save is an `entry.notes` / `list.notes` operation holding the Yrs update the
editor made against the notes it opened (so edits received meanwhile merge
character by character), the text its author saw after saving, and `after`,
the last save it built on. While the saves of a field form one chain (each
`after` the previous save in canonical order) the field is the newest save's
`text`, with no native call; when two saves share a base, the projection
merges their updates in the engine (cached per subject; a reader without
the engine shows the newest save's text). Every field starts from the same
empty seed; a save's native actor is derived from its subject, base and
text, so a dry run and its commit write the same bytes and the same save
made twice from one base merges as one. Undo of a save is a new save that
takes back exactly what it did (`undoes`), keeping later edits. Bound:
20,000 UTF-16 code units per save (a list's notes reached 15,557 in the
trial data, over the 10,000 of task notes). Short labels stay whole-value,
last writer wins, because merging two renames of a short label gives
garbage: an entry's title, list and slot names, run and playthrough goals
and the platform reason.
An import plan's `notes` are the first save of the field.

**Playthrough notes** (requests 2026-12-22: "Slap that in the … playthrough's
notes. Notes are per-playthrough, right?", and 2026-12-23 on keeping the
entry's field and adding an optional one to each playthrough: "Both";
2026.12.1-rc.17). What belongs to one run (where
its base is, what to bring next time) sits on that run; what belongs to the
game (a checklist, a watch order) stays on the entry. It is the same field
as above in every way (Markdown, undated, merging, 20,000 characters, Undo of
one save): family `playthrough.notes`, an operation of the entry that names
its `playthrough`. The notes go where the playthrough goes: kept when a plan
starts and when a run ends, not carried to the next run, gone with a deleted
playthrough and back with its Undo. A playthrough shared by two people is one
record, so whoever is in it sees and edits its notes, as its goal and dates.
An install without the family stops with the update message; a playthrough
without notes reads and hashes as before.

**Platform and why** (request 2026-12-12: "do we have the ability to
indicate the platform I intend to play a game on and what platform each
playthrough was done on? … if I choose console, it's because the PC port
is horrendous or missing something, so it's nice to be able to note that in
case it changes"). The intended platform is the planned playthrough's
`platform`; `platformReason` (text, up to 1,000 characters) says why, and
stays on the run when the plan starts, so a finished playthrough keeps why
it was played there. It sits on the playthrough, not the entry: a platform
is chosen per playthrough, and a reason only means something beside the
choice it explains.

**Layer fields.** Both layers: `target`, `released`, `genres`, `developers`,
`publishers`, `platforms`, `hltbMainMinutes`, `hltb100Minutes`, `metacritic`
(0–100), `ids` (per catalogue key), `cover` `{provider igdb/tmdb/bulbagarden, id}`,
`gameType`, `remakeOf`, `lastPlayed`, `playMinutes`, `objectives`
`{open, label}`, `episodes` (how many a show has), `watches` (each watch, §3
"Watches"; the only record of what was watched; of a game, whose play it is,
§3 "Whose play"). Automatic only:
`igdbRatings`, `versions`, `addons`, `matches` (catalogue items `{id, name,
label?, released?, ratings?, gameType?, platforms?, cover?}`; `cover` only
in `matches`), `owned` (copies a source reports, §13). Manual only:
`version` (a picked version's id), `countsFor` (a remake counts for the game
it remakes), `personMinutes` (`{person: minutes}`, hours a person set for
themselves, merged per key; new in 2026.12.2: an older install refuses a
record that carries it with the update message, so it is written only by hand:
when someone types hours, or takes back hours set for everyone, which the
others then keep as theirs). Import plan: `personHours`, people by name. Every automatic value carries the **source** key that wrote it:
the app's own sources are `igdb`, `tmdb` and `import`; any other key is an
outside source that describes itself with a source record. Tandemlog code
names no outside source.

Bounds: title 500 characters, other text 200, a platform reason 1,000,
notes and list notes 20,000 (a notes field: 20,000 UTF-16 code units per
save),
setting values 500; 1,000 items per imported collection, 10,000 members per
list operation, 10,000 rows per queue operation, 1 MiB per operation.
**Soft limits** (checked by this app before it appends, not by readers): at
most 200,000 entries, 10,000 lists, 100 slots and 50 source records per
space.

Derived IDs are UUIDv5 under the fixed namespace
`8f3c2d1e-6a4b-4c7d-9e2f-1b5a7c3d9e40` of `tandemlog:<kind>:v1\n<key>`
(`media-entry`, `media-list`, `media-run`, `media-queue` of `person\nSolo`
for a Solo queue and of the sorted people joined by `\n` then `\nTogether`
for a Together queue,
`media-slot`, `media-source` of the key, `media-setting` of the name,
`media-import`; child items `media-note`/`media-playthrough`/`media-owned` of
`<entryKey>\n<childKey>`). An entry filled from a catalogue item is
`media-entry` of `catalog:<provider>:<id>`, so devices that fill the same
item converge.

**Settings** are ordinary synced values in history (request, 2026-12-10).
Readers keep only the value; the app shows which settings are set and never
renders a value (Activity: "IGDB key changed"). The setting record's value
is one field of one family.

Frozen synthetic bytes for every r2 family, their projection and one
complete action are in `test/fixtures/media/` (README there; not
regenerated once a stable release writes Media).

## 3. Projection and merge rules

`lib/media/media_state.dart`, pure and rebuildable; no private tables.

- **Field writes, last writer wins.** Every operation writes fields of exactly
  one subject; canonical order (clock, writer, sequence) decides. Collections
  (playthroughs, notes, owned copies, list and run members, queue rows) are
  sets of individually identified items, so concurrent adds survive.
- **Undo** retracts every write of its operation; each field falls back to its
  previous write. An entry exists while a non-retracted `entry.import`, or an
  `entry.edit` that sets the title, is among its writes: Undo of its creation
  removes it even when someone wrote to it since. **A playthrough somebody
  has gone on with stays theirs** (2026-12-28; chosen here, no request): one
  started or planned on one device, then started, finished or dropped on
  another before the first one's Undo, keeps whose it was
  (`who`, `watchers`, `with`) from the undone write, and loses the rest of it,
  its start day too. Until then the finish belonged to nobody. The reason is
  the rule for finishes (Watched out, below): a tap loses nothing somebody
  finished. Undoing what they did as well takes it away whole.
- **Layers.** Display = manual value if present, else the newest automatic
  value among sources, except: `lastPlayed` shows the latest date across
  sources and the manual value; `playMinutes` sums the sources unless a
  person set one, and pages, rows and the CLI show each person's own part of
  both ("Whose play", below); keyed fields (`ids`, `watches`,
  `personMinutes`) merge per key; `owned` is the union
  of every source's copies (never newest-wins; no manual value, no Use
  automatic; §13). Nothing automatic
  changes a manual value; "Use automatic" removes the manual one. The entry
  page names the source of each automatic value and shows the source records
  verbatim ("Synced from").
- **Last played** (what pages, rows, In progress order and the CLI show; the
  `lastPlayed` field itself stays the layers above) for person P: the latest
  of the sources' dates, a person's date, and the end (finish or drop) or
  start of each of P's playthroughs (planned ones have no dates; without a
  person, every playthrough). A start counts because a run started that day
  was played that day, which the sources may not have synced yet (asked
  2026-12-12: "Just last played and the most recent playthrough start date
  (in case play time hasn't synced yet)"); a finish counts because a game
  finished on May 10 was played on May 10 even when Steam last saw it May 3
  (seen 2026-12-12 in a trial copy: Last played showed the source's earlier
  date). Before 2026-12-12 playthroughs counted only when no source or
  person had a date. The entry page says where it comes from: `<source> ·
  automatic`, `playthrough finished`, `playthrough dropped`, `playthrough
  started`, nothing for a person's own date (like every manual value). On a
  tie the source is named, then a finish, a drop, a start. The CLI gives
  `lastPlayedFrom` with the same names. One row of In progress or Ongoing
  stands for one run: there the starts of P's *other* running runs don't
  count, so a solo and a together run of one game each keep their own date
  (each is in its own group).
- **Whose play** (2026-12-26, when a second account began to report: her page
  showed her date beside his hours, and adding hers would have doubled his).
  Goal: each person sees their own hours and Last played of a game, and a
  game only one of them played doesn't look played by the other.
  - *A source says whose.* On anything but a film, show, season or episode,
    the people in a source's `watches` are whose play its `lastPlayed` and
    `playMinutes` are: `watches.<person>/<day>` with the day it reports (the
    last one only; the earlier key is taken back), or
    `watches.<person>/undated` when it knows hours and no day. It names them
    per game, so one source can carry a shared account. A source that names
    nobody counts for everyone, as all did before
    (`MediaEntry.playIsOf`). One source reports one sum: two people named by
    one source both see it.
  - *Played together on one account.* When every playthrough the named person
    has of the game (planned ones aside) has P in it too, playing or
    watching, the source is P's as well, unless a source of P's own reports
    the game: the sofa game on one console keeps its hours and date for
    both. One solo playthrough of the named person ends that, since a
    source's sum can't be split.
  - *Hours of P* (`playMinutesOf`): what P typed (`personMinutes`), else hours
    typed for everyone (`playMinutes` by hand, from before this rule or from
    `media edit --set playHours`), else the sum of the sources whose play is
    P's. *Last played* takes the same sources.
  - *By hand it is one's own.* Played today and a date typed on a game's page
    write `watches.<me>/<day>` by hand, one day at a time (`ownPlayedChange`);
    typed hours write `personMinutes`. A date for everyone that would hide
    the typed one goes, as do hours for everyone at "Use automatic"; the
    others of the household keep the value as their own. Films and shows keep
    their `lastPlayed` by hand: there a watch means "seen".
  - "Synced from", on the page and as the CLI's `syncedFrom`, leaves out a
    source that only says something of someone else's play.
  - *Nothing else reads a game's `watches`*: a game is done by a finish, never
    by a watch.
  - *Why this form:* sources already wrote these keys for dates, so history
    needs no conversion and an older install opens it (it shows everyone the
    sum of all sources). Rejected: a person on the source record, which stops
    every older install at once and can't describe a shared account. Hours by
    hand had no older form to use: `watches` holds no number.
  - CLI: `media auto <game> --source K --set playHours=24 --set
    lastPlayed=<day> --set watches.<person>/<day>=true`; `media edit --set
    playHours.<person>=3.5`, `--use-auto playHours.<person>`; `media played
    <game> --for <person>`; `playHours` and `lastPlayed` in `media show` and
    the views are those of `--for`.
- **Company** of a playthrough for viewing person P: Solo (who = [P], no
  watchers), Watched (P plays, household people watch: "I play, Dana
  watches"), Watching (P watches someone else's: "Kim plays, I watch"),
  Together (two or more household players, or `with` set: "Together with
  Dana"). One label function (`mediaCompanyLabel`) gives these words
  everywhere: In progress groups, entry headings and Company row, the Start
  and Plan a replay choosers, the playthrough editor's title and the CLI
  (UX review 2026-12-12 F1: "Dana watching" and "Watching Dana" were two
  opposite runs told apart only by word order).
- **Runs at the same time** (requested 2026-12-09 and 2026-12-12: a co-op
  game played together, and a solo run of it started later; the agreed
  model: "a solo run later is a second playthrough, even at the same time").
  P can have one active playthrough per **company key** of an entry at once:
  the company plus the other people in it (`solo`, `watched|<ids>`,
  `watching|<ids>`, `together|<ids>|<with text>`). So Kim can play a game
  solo and together with Dana at the same time, each run with its own
  start, goal, slots, hours, finish and verdict. Start with a company that
  already has an active run reuses it (no duplicate, from either person's
  side); with no company given (an open slot's Start, the entry page's
  Next playthrough, CLI without `--who`/`--watcher`/`--with`) P's planned
  playthrough starts unless its company is already running, else a solo
  run. Finish, Drop and Set a goal act on one run: the app passes it; the
  CLI refuses to guess when several are going (`--playthrough`). Two active
  playthroughs with the same key (two devices started it offline) show as
  one, the most recently started; Finish or Drop of that run deletes the
  other (it was the same run), so it doesn't come back. What sources report (last played, hours,
  objectives) is per game, so both runs show the same values; a run's own
  hours are the ones recorded on it (Finish, `playthrough edit --hours`).
- **In progress** for P: each of P's active runs (above), grouped by company
  (solo, watched, watching, together; empty groups hidden), so a game with a
  solo and a together run shows in both groups; most recent activity first:
  the run's Last played (above; it already counts that run's start, for
  play no source has reported yet, and is the date its row shows); notes
  never count, so adding or importing one doesn't move a game. An **Ongoing** playthrough (no finish
  line) is here while its displayed `objectives.open` is above 0, and in the
  **Ongoing** view otherwise. "Set a goal" makes it inProgress with a goal.
- **Queues.** Each person has a Solo queue; the household shares **one
  Together queue** (decided 2026-12-10: Together is the household's shared
  list, one order everyone in it sees and any of them reorders, not a copy
  per person). A Together queue is keyed by the people in it (`people`, sorted);
  a person's Together queue is the one that includes them (if several do,
  the one with the most people, then by ID). The first Together row anyone
  writes starts the queue for the household people (everyone known to the
  workspace); later writes go to the existing queue, so a person added later
  does not split it. Rows (entries or runs) are ordered by `position`; new
  rows go to the top; a move writes one row when a gap exists, else
  renumbers. A Solo row is hidden (not removed) while that person plays the
  entry solo or watched (a Together run, or watching someone else play it,
  leaves the row there, so the solo run can start beside the together one),
  and while it is finished by them (their last playthrough, `MediaEntry.lastPlay`:
  of a drop and a finish with only a year, a month or no day, which the drop
  falls into, the one said later). A Together row
  is hidden while any of the queue's people has an active playthrough of
  the entry (whatever its company: "a Together row hides while either of
  you is playing that game"; the together run can still start beside a solo
  one from the entry page), and
  while it is done by each of them, together or separately (Done, below).
  A row with a date (`since`) counts only finishes on or after it, as a
  run does (Counting from a date, below): adding a game that is already
  done there writes the row with today's date (or the day after they were last
  done with it, when that is later), so it waits for a new
  playthrough; a planned playthrough decides nothing. A row moved to a queue
  where its title is done counts from such a day too, or it would vanish. Drop makes a row reappear where it
  was, also a Together one when they dropped a game or book they played
  together again (`MediaState.rowDone`; 2026-12-28, until then it stood in
  nobody's backlog); a dropped game with no row goes to the top of the queue that fits its
  company. "Saved for watching" is a flag on a Solo row.
- **Done** for P: a finished playthrough involving P, all episodes watched by
  P (a film or an episode: any watch of it, so a source's watch
  makes it done: rc.8, a Jellyfin-watched film stayed in backlogs), or a
  remake marked "Counts for" it finished. **Done by several people** is one
  rule everywhere (decided 2026-12-21: "a Together run (any list) counts a
  member when each person finished it, together or separately"): a shared
  list (two or more owners), a Together run and a Together row count a
  title done when each of their people is done with it; one finish by all
  of them counts for all (`MediaState.doneBy`). A Solo row hides once P's
  last playthrough is finished, or P has none and has watched all of it
  (rc.7's Solo rule read only playthroughs, so fully watched shows stayed
  in the backlog).
- **Watching without a run** (rc.8, request 2026-12-14: "I would expect
  almost all of my plays to sync in automatically, so it would be cool if I
  could start something that's already had a few episodes synced in"): a
  show or season P has watched partway (some, not all episodes; synced or
  entered), with no run going and no finished or dropped playthrough of
  P's, needs no Start. It is derived, never stored
  (`MediaEntry.watchingOf`). Finish writes a finished playthrough, Drop a
  dropped one. When P's last viewing was dropped, an episode P watched on a day
  after that brings the show back the same way (within a drop day that is only
  a year or a month: not after it): the drop stays in its viewings, and In
  progress has the show again, not a season of it. Drop is stored on no day
  before the last episode watched, which a source may have on the next day.
  - *Going, or stopped* (request 2026-12-23: "A lot of that should probably
    move into my backlog or be dropped"; until then every show ever begun was
    In progress for good). It is **In progress** for P, in the Solo group,
    while P watched an episode of it in the last three months
    (`MediaState.watchingNow`; an episode of an unknown day doesn't count). A
    viewing somebody started is In progress however long ago. Else P stopped,
    and it stands where it waits: its Solo row shows again, a list's run can
    have it as Next. With no place anywhere (no row, shown or taken out; no
    run of P's or of the Together backlog with it left to watch) it is a row
    at the **end of the Solo backlog**, the last watched first
    (`MediaPersonView.stopped`), so a show never disappears. That row is
    worked out until someone moves it or marks it saved; Remove is stored and
    keeps it out. An episode watched puts the show back in progress. A row taken
    out, by Remove or by Drop, stays out while P watches nothing of the show on a
    day after the removal's own (its clock): what P went on with since and
    stopped again is a stopped show like any other (2026-12-27; until then it was
    in no list, and only a season of it, if it had an entry, stood there). Nothing
    new is stored for it.
  - *In the Together backlog*, itself or through a list's run (a season or an
    episode there counts for its show), a show is Solo In progress only by an
    episode P watched without the others (none of them has that episode on
    that day) in the three months. Its Together row hides only when every
    person of the queue is watching it so.
  - *Drop* of a show that is going brings its row back, as for a game; of one
    P stopped, which is in the backlog already, it takes the Solo row away. A
    viewing of P's own beside a Together row that is done gets a Solo row: the
    shared one doesn't wait for it. `Dropped` in the viewing's editor does the
    same as Drop.
  - *The show over* (2026-12-25): once P's last viewing of the show is finished
    or dropped, a season of it that P has seen partway is not In progress,
    unless P watched an episode of it after that day (or, finished, that day is
    unknown; on that day itself only a season seen to its last episode, or the one they got
    furthest in, is over).
    Someone whose older watches nobody recorded finishes with the
    others.
  - *Plan* stands on a show seen partway too, unless it is being watched
    together already.
  - *Drop on a season's page* (2026-12-24: a list's row opens the season, where
    P marks an episode and drops it; the show stayed In progress). Nobody
    starts a season by watching it: In progress shows its show, so Drop there
    drops the show, exactly as on the show's page, and the button says `Drop
    show` (`MediaState.watchedAsPartOf`). A season somebody started is a viewing
    of its own and is dropped alone. It counts for
    everyone in the viewing, as on the show's page. (Until 2026-12-26 it was P's
    alone when somebody had started the viewing with others: it moved the show to
    the other's Solo In progress and P's Solo backlog, which only Move to Solo
    does now, below.) Dropped with its show, a season has
    nothing going until it is watched again.
  - *Every Drop on a page* shows the notice marking has: `Dropped Kelp Street
    with Dana · Undo`, with what was dropped and for whom.
- **Move to Solo** (request 2026-12-26: "I'd like a way to intentionally move a
  show from the together in-progress or backlog to the solo variants").
  - *UX brief.* Question it answers: "I go on with this alone; how do I say so?"
    Scenes: one of two loses interest in a show in progress, the other goes on;
    a title waits in the Together backlog and one of them decides to take it
    alone; a wrong tap. Where: `Move to Solo` in the menu of the Together row (In
    progress and Backlog; of several shared runs the one of that row) and in the page's ⋮, the words the Backlog row had
    already. In In progress a line under it says what it means: `You go on
    without Dana`. No dialog: one action, one Undo, and on the page the notice
    `Moved Kelp Street to Solo · Undo`. Left out: a choice of whose Solo (it is
    the person's who taps; the other can do the same), "for both, separately", a
    button beside Drop (rare, and Drop's neighbour invites a wrong tap), a
    question about the other person. Next action: watch on.
  - *In progress* (`moveToSoloChanges`): the viewing or playthrough of the row
    that was held, and no other when that one is gone meanwhile, becomes the
    person's own, with its start, goal, slots, platform and notes, so it goes on
    at the episode they are at and marks count for them alone. Evenings a source
    recorded for the other only count in a shared viewing; they are written for
    the person too, or the count would fall. A finish from before new episodes
    came stays a finish of each. A rewatch that only a dated row or a list had
    them do becomes a viewing of theirs from that day.
  - *Backlog*: the row goes to the top of the person's Solo backlog; one that
    counts from a day still does there (either way between the queues; before,
    the day was lost and a title seen before vanished), and one the person has
    finished already, which waited for the other only, counts from today. What they had planned
    with the other is the person's plan.
  - *The others* get no row and no end they didn't choose: no `Dropped`, no
    `Finished`. What they watched stays on the show's page with its days. The
    show is in none of their lists until they watch an episode after that day. It
    stays in them for somebody who was watching it on their own, by an episode of
    the three months before that none of the others has within a day of it (two
    sources can have one evening on two days): In progress, and later, stopped, at
    the end of their Solo backlog, as any show (`MediaState.leftToOther`). What
    they saw alone years ago is no reason, with two exceptions, where it stays in
    their Solo backlog: another season than the one that moved, and a show none of
    the others had seen anything of by then (only the row was shared, perhaps by
    mistake). Who has seen a shared viewing to its
    end keeps that as a finish of their own, as when it is dropped. A game leaves no such trace: its playthrough is the
    person's now.
  - *How it is stored*: ordinary edits, no new field. The Together queue has the
    show's row as removed, also when it had none; that removal names a position,
    which Remove from Together never does, and the change's own clock says when.
    Remove works as before. An older version doesn't know the difference: there
    the show is among the other's Solo ones.
  - *Offered* when the person shares a running viewing or playthrough they
    haven't seen to its end, or its row shows in the Together backlog, and they
    have no run of their own going. On a
    season's page it can be its show (`Move show to Solo`). A title that stands in
    a Together list's run stays in that list. Of three or more people the others
    leave the viewing too.
  - *The way back*: Backlog row → Move to Together; of one in progress the pencil
    on its page → Who with.
- **What a viewing counts** (request 2026-12-24, of a show one of two had seen
  in part years before: "*we* aren't at 24 of 37", and "I haven't watched season
  2 since then; I'd expect some indication on the inside"; until then a viewing
  counted everything ever watched unless the show had been seen whole before).
  Goal: the row, the page's Progress, the ticks and the next episode all say
  where the people in the viewing are *in it*, and whoever goes on with a show
  after years isn't put back to its start. `MediaEntry.viewing`
  (`MediaViewing`) works it out; nothing is stored.
  - *Each person* counts what they watched since its start day, and of what they
    had seen before:
    - when it began with something new to them, everything. They are going on, or
      filling a gap: season 6 after years is 101 of 170. An old favourite later
      changes nothing.
    - when it began with something they had seen, what comes before the furthest
      they have got in it: they are watching again, and that lies behind. So the
      first season again is 9 of 37, with season 2 still to come. The first day
      decides; something old and something new on that day is watching again.
    - until they have watched something of it, everything.
    Specials, which have no place, count with everything only.
  - *A rewatch*, seen whole before (every episode, or a finish), counts from its
    start day only (rc.8). Going on with a new season isn't one: they have
    watched an episode later than all they had seen, and not begun at the first
    one on a day before.
  - *Of two or more* it counts what each of them has, and what lies before the
    furthest of those and one of them has seen: often only one's watch is
    recorded, of an evening or of the years before. Not what someone who had
    seen all of it saw then (they are showing it to the other), and not an
    episode somebody said they hadn't watched. Once somebody has begun, one
    nothing is recorded for, or who had seen all of it and hasn't begun, is
    left out. A person who is further on has a line of their own on the page:
    `Together 4 of 12`, `You 10 of 12` (UX review: `Progress` didn't say whose).
    In a rewatch, which has its own line, everything ever watched is `Ever
    seen`, not a second `Progress`, and left out when it is all of it.
  - Tried first (reviews of 12-25): where a viewing starts, by its first
    episode, and from there on only what is watched again. That start was worked
    out anew with each mark, and one mark, Not watched or a missing record moved
    everyone's count and finishes. Now watching more never takes anything away
    but once: with the first episode, when it starts again.
  - *Next* is the first episode without a tick after the one last watched; one
    before it only when nothing that is out follows. A watch that wasn't recorded for one of
    them, or an episode skipped, doesn't hold it back. So in every show, with a
    viewing or not.
  - *Finished* by its last episode (Watched out, below) once that count is full,
    on the first day it was.
  - *What was seen another time* has no tick, only the empty circle; its season
    says `seen 2021` (`7 seen 2016–2021`, `seen before` when a day isn't known),
    and the episode's menu the day: `Not watched on Mar 3, 2021`, so it is clear
    which watch that takes back. Tried on paper: ↻ on every such episode; twelve of them say what the
    season's line does, beside a circle to tap. An episode the viewer has seen in
    it without the others has a plain ✓ before the circle, not the filled one of
    what counts; its season says `you 2 of 4`.
  - *Not watched* takes back what was watched in it; what was before stays, and
    counts again when that one alone was watched again. While they watch it
    again from the start, or on an episode that counts only by an older watch or
    by someone else's, it is still to come: kept as no watch on the last day
    before the start on which they hadn't watched it (`missedChanges`, `MediaViewing.assumes`, `restarts`).
  - Marking offers no unknown day once somebody in it watches something again,
    where it would add nothing. `Watched up to here…` on a day, before anything
    of it was watched, is its beginning for each of them, also for who had seen
    those before.
  - *A season's own page* says what its show's page says of it (2026-12-25;
    before, it counted everything ever watched there, so a season seen before
    had no circles and no next episode while the show was watched again).
    `MediaState.showViewingOf` is the season's part of the viewing of its show
    that somebody started: count, ticks, next episode, `Who with`, and whom a
    mark or `Watched all of it` counts for. It has its own when it was started
    or planned as a viewing of its own. The season's row and unfolded episodes
    in a list follow too; one seen before and not yet whole this time has ↻
    there, as its Episode rows do. A season's own finish is still by
    everything watched of it.
  - *The others in a rewatch* have a line under `This rewatch` only when they
    are ahead of what counts (`Dana 3 of 12 episodes`): `Dana 12 of 12`, all
    she ever watched, read as if she were done. Someone not in it keeps that.
  - With two viewings going, each In progress row counts its own; the page
    follows the one started last, as its buttons do.
  - A viewing with no start day counts everything watched, of two what both
    have; so does a show nobody is watching, each person's own. A list's run
    counts by its own day; with none it shows what its people have watched in
    the viewing going, as its circles mark for them.
- **Who a mark counts for** (2026-12-25; until then a show in the Together
  backlog without a day or a plan counted for the one who tapped, and a plan of
  one's own beside a dated Together row said `Just me` and recorded both). Goal:
  exactly the people it is meant for, and the page names the same ones. One rule,
  `MediaState.marksFor`, first that applies:
  1. the people of the viewing P has going (a season's: its show's). One that
     only new episodes reopened counts here when it was watched together; alone,
     it says nothing of a row they share.
  2. P's own plan: P. It waits while P is in the middle of watching it again
     with others by a row: that goes on, and has the button.
  3. the people of a plan with others (below), else, on a show's page, those of
     the viewing P has going of that episode's season alone.
  4. the people of the row or list that counts it again from a day. While one of
     the others has a viewing of their own going, the row is hidden, and P's way
     through it again is P's alone: count, next episode and marks. So it is once
     one of the others has seen all the row holds since its day, until new
     episodes come, and while one planned the show for themselves and has seen
     nothing of it since that day.
  5. the people of the Together row it waits in (`MediaState.sharedRow`): its
     own, its show's, one of the season or episode marked, or a list's there.
     Not while anyone in the row has it as their own: a viewing going, a plan or
     a Solo row of it, or watching it alone now (one of the episodes they saw
     last, in the last three months, somebody else in the row hasn't seen in
     that time). It is the same whoever taps, so nobody who is further on by
     themselves is put back to the first episode. Nor once one of them is through
     it since the day the row counts from: what is left is the other's.
  6. P.
  - Marked for everyone in a show's or season's own row, on a day in the last
    three months and not before one of them last finished or dropped it, a viewing of them
    begins, as a planned one does: In progress has it under Together, the row
    comes back with Drop. Not for a row that has them watching it again from a day
    and begun, nor through a list, which show how far they are themselves.
  - The button offers the first episode they haven't both seen (ever: one of them
    may have seen it all years ago), not the tapper's
    own next, and stands under `Next viewing` with `Who with`. While they are
    watching by a row, `Watching now` says `Who with`.
- **A viewing planned with someone** (2026-12-25; until then the first episode
  marked was recorded for the one who tapped, the plan stayed a plan and the
  page went on saying 12 of 12). Goal: two people begin as one does, by
  marking the first episode. `MediaState.plannedViewingOf`, `plannedWith`:
  - A mark on the show's or a season's page, or in a list with no run shown,
    counts for the people of the plan, and its notice says `with Dana`. Not
    when P is watching it some other way now (`MediaState.watchingNow`): a
    viewing going, a list that has them watch it again and is begun, or the
    last episodes they watched, in the last three months, were without the
    others. Part of it seen alone years ago is none of these.
  - Marked on a day for everyone in it, whoever taps, the plan starts that day.
    So does a first viewing planned with someone. Marked for P alone (`Just me`
    in the dialog) it stays a plan. Nor does a watch from before one of them had
    last seen all of it start it: that is an older one, and would make the
    viewing begin before the finish it follows, or use the plan up.
  - A plan of P alone starts the same way, from a season's page too.
  - *Recorded by a source first*: a source writes watches, never a viewing. What
    they watched since the day they planned it counts ("The day of planning",
    below). Without that day, when the plan's people have a backlog row that counts all of it from a day (planning again
    what a row there has done sets it), the page counts their evenings by that,
    and the viewing begins on the first of them, not on the day of the first mark
    in the app (`MediaState.plannedSince`): what the page counted before the tap
    stays counted. With no such row either nothing says since
    when they planned it, and it begins with the mark.
    Evenings up to the last day one of them finished or dropped it aren't
    counted: that viewing is over. When no finish has a known day, a mark older
    than three months leaves the plan alone.
  - *The button* (2026-12-25; until then a planned rewatch had only the
    episode's menu): Next viewing offers `Watched S1E1`, the first episode that
    will count as not watched once it begins (`MediaState.nextViewingOf`): of a
    rewatch its first, of a first viewing with someone the first that not both
    have seen. The page of the season it is in says `Next viewing`, who with, and
    has the button too; the other seasons' pages don't. Who goes on alone while
    the plan waits has the button of their own next episode under Watching now,
    and none under Next viewing.
- **The day of planning** (2026-12-26; until then evenings a source recorded
  before the first mark in the app were missing from a planned viewing without
  a dated backlog row). Goal: two people plan a show and watch it; what they
  watch is of that viewing, whether or not anybody marks an episode.
  - *Stored* as the plan's own `started`, by Plan and by whatever else makes a
    viewing of a show or season a planned one. No format change: apps from before
    read such a plan, ignore the day, and begin the viewing on the day of the
    first mark. In memory it is `MediaPlaythrough.plannedOn` and `started` stays
    empty, so nothing takes a plan for something that has started. Planning again
    keeps the day; the viewing's editor shows and changes it (`Planned`).
  - Only a `started` written with the state `planned` or after it is a day of
    planning. An app from before that says of a viewing going that it is planned
    after all leaves the day it had started. In this one that is planning it
    today, or the day after one of them last watched some of it when that is
    later. Plan too is from the day after one of them saw the last of it (that
    day being today or later), and from the first
    evening their dated row already counts, when there is one.
  - *Begun without a mark*: once its people have watched an episode of it
    together since that day, the plan is shown as going since the first such
    evening (`MediaEntry._begunPlans`), with all that means: In progress, count,
    next episode, whom a mark counts for, finished by its last episode. Worked
    out, never stored: take the evening back and it is a plan again. The first
    mark for its people, or any change to the viewing, stores it
    (`playthroughChange`).
  - *Together*: the same episode for each of them, at most a day apart, since a
    source can have it past midnight for one. One who goes on alone doesn't
    begin it. A rewatch planned alone begins with what nobody else watched that
    evening; a first viewing planned alone needs none of this, everything
    watched counts.
  - *Not*: while one of them has a viewing of it going, as for a mark; days up to
    one on which one of them finished or dropped it, or had by a source seen all
    of it before the day they planned it. Days are all a source gives, so a first episode
    watched later on the evening of that finish isn't counted by itself.
  - *The first mark*, when it hasn't begun: from the first day since the plan
    that has an episode all of them have seen since, however far apart
    (`MediaEntry.plannedBeginning`), or their row's (above), if that is earlier.
- **Watching again in a list** (request 2026-12-24: seasons joined into
  shows, one of them again "from season 6", another "from the beginning").
  Goal: a person who watches a show again finds the episode they are on where
  they open the show, not only in the list that has them watch it. The list's
  run already says it: the show, its seasons or its episodes are members that
  count from a day (Counting from a date, below); so does a show's own backlog
  row with a day. `MediaState.passOf` reads it from there and stores nothing;
  no format change. The first row that counts part of the show from a day and
  has some of the show left decides, one already begun before others, Solo rows
  before Together ones.
  - *Where it starts*: the first season or episode that counts from a day. The
    count covers what comes from there on (`1 of 8` from season 2 of three
    seasons of 4), each episode from its member's day; a later season without
    a day counts whenever it is watched, and one that was already seen before
    is left out of both numbers. When the workspace doesn't know how many
    episodes the seasons before have, they are counted in. Its count can be
    full while the row has something else of the show left (specials, an older
    season never seen): it is over then.
  - *Only again*: something it counts from a day, or the whole show, was
    watched before that day. Else it is a first viewing like any other. So is
    one the person started, and, for a Together row, one they are on alone: an
    episode seen for the first time in the last three months without the
    others, until they watch one together from the day on. Marking on the page
    would otherwise record it for someone who hasn't seen it.
  - *A first time beside it* (2026-12-27; until then the show was In progress for
    the one who had seen it and nowhere for the other, evening after evening):
    whoever shares the row, sees the show for the first time and has watched an
    episode of it since the day with the one who watches it again (at most a day
    apart), has it In progress together with them, with their own count, and
    either one's Drop or Finish is for both (`MediaState._besideOf`). Not once
    their last evening, however long ago, had an episode the other hasn't seen:
    that is their own way on, which nobody else ends. Of a list nobody in it
    has seen before nothing is worked out; Start says it.
  - *What follows it*: the show's page (next episode, circles, `This rewatch
    N of M episodes`, with where it starts and since when), its In progress and
    backlog rows, and the season's own page. Episodes before the start keep
    their ✓. With an episode of it watched, it is in progress and stops by the
    three-month rule above, in the company of its row: of a Together row with
    everyone in the queue, and marking an episode on the page counts for them.
  - *One row*: a season nobody started stands under its show's row in In
    progress, also in a first viewing, and is gone from it with a dropped show.
  - *Its end*: nothing left of the show in that row. Its episodes' days and
    the list's tick are the record, however they were marked; only a person who
    had never watched all of the show gets a finished viewing with its last
    episode (tried first: a finish for all of a show watched once more; what
    is a part, whose finish it is and what takes it back had no clear answer).
    Not watched on an episode seen this time takes back only this time.
    Finish or Drop on or after the day ends it, until an episode is watched
    after that; of a Together row's people it ends for those who are watching
    it that way, not for someone on their own way through the show or who
    hasn't begun again. It writes a viewing of its own: what they had finished
    before stays (Watched out, below). Dropped, it is no longer In progress, but
    the list still waits for the rest, so the page keeps its count and offers
    the same next episode as the list's row (`MediaPass.dropped`); finished, the
    page counts everything ever watched.
  - *Who a tap counts for*: marking an episode counts for everyone in the row,
    and the notice names them. `Watched all of it` asks (With Dana chosen): it
    writes much more, and the other person may be behind. It and `Watched up
    to here…` give each what they lack as this row counts it
    (`MediaPass.lacks`), whatever a list of their own says and also when they
    aren't in the row: what they saw alone shortly before counts again, a
    season only one of them had seen is marked for the other. Without a list
    `Watched up to here…` leaves out what each has seen too. A viewing nobody
    started that new episodes brought back stands behind this: In progress,
    the company of a mark, Drop and Finish are the list's.
  - A rewatch planned on the show itself (`MediaState.rewatchOf`) counts from
    its own start and comes before this while it is going.
- **Watched out** (request 2026-12-23: "Does it make sense for [a show] to
  be in progress with 12 of 12?"): an In progress viewing of a show or season
  is shown as finished, on the day of its last episode, once everyone in it
  (players and watchers) has watched every episode in it. It is worked out
  (`MediaEntry._watchedOut`), never stored: when the catalogue's total grows
  (a new season, announced episodes with numbers) or a watch is taken back, it
  is In progress again. **Marking the last episode in the app, or "Watched all
  of it", is no finish somebody decided**: it leaves the viewing In progress,
  or records one so (level Watched, no start), and the episodes finish it, as
  with a source's (`_endedChanges`). Such a viewing nobody started
  (`MediaPlaythrough.recorded`) comes back by the rule for watching without a
  run: In progress when an episode was watched in the last three months, else
  in the backlog with its next season. A rating keeps it that way too. Only
  where the episodes can't tell is a finish stored: a rewatch since an unknown
  day, and Watched all of it while announced episodes are still to come. A
  rewatch counts from its start. Ongoing is a person's choice and stays
  Ongoing until the last episode is marked in the app. **A finish by hand
  stays finished**: the Finish button, State or the end date in the editor. So
  does one that another viewing of the title by one of its people follows
  (`settleWatchedOut`), so the first never reopens beside a rewatch. A viewing
  of other people is left as it is: new episodes still bring it back for them.
  Not covered: a next season that is announced without episodes isn't in the
  total, so the show is Finished until it has some.
  - *A finish is a record* (request 2026-12-24: nothing finished may be lost or
    made up by a tap). An In progress viewing of a show or season with a
    `finished` day (or recorded whole, day unknown) **had finished** then and
    was brought back by new episodes (`MediaPlaythrough.cameBack`). Going on
    and watching the rest moves its one finish to the new last episode, as
    above. Anything else that ends it leaves that finish: Drop, Finish and
    Dropped in the editor store the earlier viewing as finished on its day and
    write what ended now as a viewing of its own (`_keptFinishes`). Someone else
    who was in it, and isn't in what ends, goes on with their part. Watched all
    of it with days unknown does the same, since its day is only what was said.
  - *Where that day comes from*: marking the last episode stores the day the
    viewing was complete. One a source's episodes finished has none; the action
    that makes the show longer stores it (`settleWatchedOut`). A show whose
    episodes were announced a few at a time was finished each time it had no
    more, and dropping it keeps the last such day.
  - *Whose finish the last episode is*: of each person who has now watched all
    of it and hadn't before, also beside a viewing of the other one, and not of
    someone who is still behind. Seen whole before without a viewing (a source
    recorded it), watching an episode again records none; nor does watching the
    rest after a finish said by hand, unless they dropped it since. When that
    rest has no known day, the finish is of the day it was said, not of the
    earlier one's. `Watched all of it` for someone with a viewing of their own
    ends that one. In a rewatch each counts from its start.
  - *Dropped by one of two*: someone in the viewing who has seen all of it has
    finished it, on their last day; the drop is the others', with no start of
    its own when they went on from an earlier finish (it would pass for a
    rewatch of theirs alone). Dropped in the editor when everyone in it has
    seen it all, it is dropped for all of them.
  - *Its last episode after a drop* (2026-12-27; until then a show dropped at 10
    of 12 whose rest a source recorded stood in Solo at 12 of 12, last viewing
    Dropped): each person whose last viewing is that drop, and who has watched on
    to the last episode on a day after it, has finished it on that day, as when
    the episode is marked in the app. The drop stays what it was, and stays
    theirs who didn't go on. One finish for everyone in it when they got there
    within a day of each other. A dropped rewatch counts from its start. Worked
    out (`MediaEntry._afterDrops`), never stored, until somebody edits it or new
    episodes come; then it is written as marking it would have
    (`MediaPlaythrough.unwritten`). Its ID follows from the drop's and the
    people's, so two devices write the same one, and one deleted by hand stays
    deleted. Older apps go on showing the drop.
  - *Not watched* (`_unfinishedBy`; the show and its seasons): a finish goes
    when it needs an episode that isn't watched any more. One from before new
    episodes goes only with the watch of its own day. When the episode was also
    watched earlier the finish stays, on the day it is complete by then; that
    day isn't known when others have an unknown day, and then it stays as it
    was. A rating, details, company or notes keep the viewing, going on. A finish
    said by hand stays; one stored because another viewing followed goes with
    the watch of its day.
  - *The backlog after Drop*: a Together row of a show stays, or shows again,
    while one of its people dropped it last and hasn't seen all of it
    (`MediaState.rowDone`), whatever they had finished before; a rewatch of one
    alone leaves it hidden. A row that counts from a day loses the day when the
    finish Drop keeps is of that day or later (`_rowAfterDrop`). A list that waits for it is its place; one that counts the earlier
    finish isn't. Dropping what is shared
    gives nobody a Solo row, on any page, by the CLI or by the editor's `Dropped`
    (request 2026-12-26, of a row the other person got: "Let's not do that. I'd
    like a way to intentionally move a show"): it is dropped for everyone in it
    and stands where it stood, or, with no row anywhere, at the top of the
    Together backlog, as a dropped game does. A row one of them has in their own
    Solo backlog stays theirs; the other gets none. A viewing of one's own that
    is dropped still goes back to one's own Solo backlog.
  - *Watching an episode of an unknown day again* doesn't move the finish.
- **Lists.** Members = automatic (catalogue fill, `auto: true`) ∪ manual
  additions (`in: true`) − removals (`in: false`); excluded members form a
  group at the end. Series and Developer lists sort by displayed release
  date (a year before its months; unknown last), then manual placement
  (`after`) and `manualPosition`, then first appearance; Other lists by
  placement. Included add-ons follow their game: into the list, and out of a run
  that leaves it out, unless a run was told to take one by itself. **Hidden by filter**: a
  catalogue-filled member nobody added or touched (no playthrough, note,
  owned copy, manual value or queue row), released over two years ago with
  fewer than 20 ratings; bundles, packs, mods, updates and forks are
  never shown.
- **Runs.** A run is a list's row in one queue with its own goal and
  members (all, or chosen; per-member include/exclude): a Solo run belongs
  to its `person`, a Together run to the shared queue's `people` (moving a
  run between queues rewrites its owner). "N of M" counts the members done
  by the run's people (Done, above; a Together run by each of its people),
  from the day the member counts from in that run when it has one
  (Counting from a date, below). **Next** is the first member that is
  released, played now by none of the run's people as its queue counts it
  (the queue's hiding rule above: any run for a Together run; a solo or
  watched run for a Solo run, so a game being played together can still be
  a Solo run's Next) and not done as the run counts it.
- **Counting from a date** (rc.12; request 2026-12-21: "What if we just
  have the planned replay ignore plays before <current timestamp when
  they're planned>?" … "I was thinking of that 'don't count plays before
  <time>' being a per-run thing because I thought 'replay this' was part
  of the run"). Goal: which plays a run counts is said on the run, so a
  best-of list keeps a game done while its series run replays it, one new
  playthrough ticks every run that waits for it, and nothing is inferred.
  Method: a run has an optional day, `since` ("this pass started on…"): it
  counts only plays on or after it; with none, every play counts. A member
  can say otherwise in that run: its own day (replay this one here, in a
  run that otherwise counts everything) or `ever` (its earlier plays count
  whatever the run's day: a series from the start except the games just
  finished). The later of a member's own day and the run's holds, so
  starting a run over also waits for a game replayed before that day;
  `ever` stays. `MediaRun.sinceOf`, `MediaState.runDone`.
  - **A day, not a time.** Finishes are stored as days: a finish on the
    day counts; a finish with no full date (a year, a month, unknown) never
    counts, since nobody can say it was after. The day can be in the past
    (a pass that started last year counts the finishes since). A replay
    chosen on or before the day of the last finish counts from the day after
    it (`mediaReplayDay`, `MediaState.lastDone`), or that finish would tick it
    at once. On or before: a source in another time zone can date a late
    evening tomorrow (2026-12-28; until then it counted from tomorrow at the
    latest, and a film put back that evening never showed). Of a show the last
    finish is a finished viewing, the day it had first been seen whole, or the
    last time its last episode was watched, whoever recorded that; an earlier
    episode watched after that is the beginning of the next time. Since days
    are all there is, a next watch dated the same day as that finish doesn't
    count yet.
  - **Company** (decided 2026-12-21). A Solo run that counts from a day
    counts only games its person played without another household player
    (solo, or with someone watching): a co-op finish doesn't tick a solo
    replay run. A Together run counts each person's finish, together or
    separately, on or after the day. With no day a run credits anything
    its people ever finished. A film, show or episode counts whoever it
    was watched with, as a source's count does.
  - **Watched** titles count by the watches recorded for that person
    (Watches, below), with no Finish: a film or an episode watched on or
    after the day; a show or season once every episode was (specials aside,
    as in the episode total). Another person's rewatch ticks nothing. A
    dated finished viewing counts as before. A watch of an unknown day
    never counts from a day.
  - **Started or dropped** playthroughs don't count: a member the run
    waits for stays not done until it is finished again.
  - A member done before that the run waits for shows ↻
    (`MediaState.runReplay`).
  - A backlog row of one entry has the same optional day (Queues, above).
  The rc.7–rc.12-candidate rules this replaces (a planned replay makes a
  member not done; it counts in the run's company; it belongs to the run
  that reaches it; a plan can name its run) are gone with their format key
  (`playthrough.run` was never published).
- **Watches** (rc.12; request 2026-12-21: "I would have thought the …
  watched sync would record when each episode was watched and who watched
  it, so there wouldn't be any confusion about the date for each individual
  watch of an episode or the person who watched it"; rc.13, request
  2026-12-22: "I'd rather not even have [counts] as a feature and only have
  it track individual episodes instead of counts"). Goal: what a person has
  watched of a show is a set of episodes; every total is worked out from it,
  and no place takes, stores or shows a bare count. Method: the field
  `watches`, a map merged per key, one key per watch:
  `<person>/<YYYY-MM-DD>` on a film or an Episode entry,
  `<person>/<day>/s1e3` on a show or season. A day, as everywhere (two
  watches of one episode on one day are one); `undated` when nobody knows
  it, since a made-up date would tick a run that counts from a day.
  - *Who writes.* A source adds a key when it sees a new watch and leaves the
    earlier ones (value `true`; null takes it back), so the record grows by
    one small key a watch. A person writes `true` too, or `false` for "not
    this watch", which holds against every source; a watch on another day
    counts again.
  - *Totals.* `watched` of a show or season is its distinct regular episodes
    (`MediaEntry.watched`), set against `episodes`, how many it has. Specials
    (`s0`) are recorded and shown, and stay out of both. A person has watched
    all of it at the total; a film or an episode with any watch.
  - *One show, several entries.* A show, its seasons and its episodes can
    each be an entry. What was watched is one fact, so each shows what was
    recorded on any of them, matched by TMDB path (a finished viewing of an
    Episode entry counts as a watch of that episode); a `false` on any holds
    (`MediaProjection._link`). Each write goes to the entry acted on. Reading
    them together, rather than copying to each, gives an entry added later,
    or offline on another device, the whole history.
  - *Numbers* are TMDB's; a source that numbers a show otherwise maps them
    before it writes. A recorded episode TMDB no longer lists still counts
    and shows by its number.
  - *Last watched* is the viewer's own latest known day; a source that knows
    the day of no watch keeps its `lastPlayed` date for it.
  CLI: `media watched <show> --episode s1e3` (or `s1e1-s1e8`), `--date
  YYYY-MM-DD|undated`, `--not`; `media auto --set
  watches.<person>/<day>[/s1e3]=true`; `media show` gives `watched` (worked
  out), `lastWatched` and `watches[]`. Import plan: `watches` in an `auto`
  layer or `manual`, people by name; `watched` is refused. The counts
  (`watched`, a rewatch's playthrough `episodes`) existed only in prerelease
  test builds, so no reader keeps them (§2); an install that predates
  `undated` refuses the record whole with the update message.
- **Saved for last** (rc.11, request 2026-12-20: "a member that stays in a
  run but is skipped for Next": Japan-only releases the owner wants to be
  asked about when they come up, and a spin-off that belongs after a
  remastered collection though it was released before it). A run member saved for last stays in the run, in
  its place and in `N of M`; Next passes over it while any other member
  can be Next, then takes the saved ones in order. Format: a `run.edit`
  member `{entry, in?, last?}` changes `in`, `last` or both; `last: true`
  saves it, `last: null` puts it back in order. Import plan: a run's
  `last[]` (entry keys); CLI `media run edit --last/--in-order`.
- **Add-ons.** Offered once released, when rated 10+ times or released
  within a year; a decided add-on always stays. "Undecided" = offered with no
  decision and nobody has played or planned it. Including one writes its own
  entry (catalogue-derived ID) with `addonOf`; Leave off skips every undecided
  one.
  *Owning an add-on* (request 2026-12-26: "Seems a little weird to me make
  ownership just part of an arbitrary text field") is a separate fact from
  wanting to play it: an owned copy on the add-on's own entry, the same record
  as a game's copy, and no decision. Any add-on can have an entry, also one the
  catalogue never offers (a map pack) or doesn't know. `addonOf` alone puts an
  entry in no list, queue or "Owned, unplanned"; only the game's decision
  `included` lists it with its game. An entry that already is the add-on is
  used instead of making a second one: by catalogue id, or, for one typed by
  hand before the catalogue offered it, by name under the same game (Include or
  a new copy then links it). One that two games offer stays under the first,
  and both pages show it. One that is itself a member of a list isn't listed
  there twice. One level deep: an add-on has no
  add-ons. No new record shape: revision 2 had `addonOf` and `owned` on every
  entry, so versions before this read these records, they just don't show an
  add-on that isn't offered on its game's page. CLI: `media owned GAME --addon
  NAME`, `media add --addon-of GAME`, `media edit --addon-of GAME` (empty takes
  it out); import plan: `addonOf` on an entry.
- **Slots** belong to a person. A slot is open when none of the person's
  active playthroughs carries it. A planned game started in one slot keeps the
  others it was planned for: it fills them all. An open `tags` slot suggests the first
  Solo row (an entry, or a run's Next) whose planned playthrough carries the
  slot; an open `series` slot the Next game of the person's Solo run of the
  series it follows, or nothing when they have none (rc.11: a slot holds a
  game, so films, shows and books are passed over). A game that isn't out yet
  is passed over. The rows it picks from (`MediaPersonView.slotRows`), in
  backlog order, are also what the Backlog's Slot filter shows (§8), open
  slot or not, so the filter's first row is what the slot suggests.
- **A series slot always follows one series** (requests 2026-12-20: "I'd
  imagine a dedicated FF series slot rather than competing for the modern
  games slot", and 2026-12-22: "do we really need a generic \"Series\" slot
  rather than just ones pinned to particular series?"): `slot.edit` `list`
  names a Series list, and the app and CLI save no series slot without one.
  Two series sharing a slot hid each other: one in progress filled it, so
  finishing the other suggested nothing. Import plan: a slot's `list` (list
  key); CLI `media slot add/edit --series`.
  **An old series slot without `list`** (written before this) keeps its
  recorded meaning: it suggests from the first Series run in the Solo queue
  that has a next game, passing over every list another of the person's slots
  follows, and it stays visible, startable, movable and deletable. Its
  editor asks for the series (`Choose a series…`) before it saves; the same when the
  list a slot followed is gone. Import plans may still leave `list` out, so
  older plans rebuild as written. No format change.
  A `series` slot **names the series it follows** wherever it shows (row
  tag, open line, entry page, slot picker, CLI): `Series: Zelda`, the
  slot's name and the list's (request, 2026-12-12: "On the row it just says
  'Series', with no hint that it follows Zelda"); a slot named after the
  series it follows says it once (`Final Fantasy`, not `Final Fantasy:
  Final Fantasy`). For an open slot it is the
  list of the run its suggestion comes from; for a game, its Series list,
  the one with a run in the person's Solo queue first, else its first; a
  game in no Series list shows the plain slot name.
- **Dates of differing precision** sort a year before its months and a month
  before its days.
- **Incremental.** A new operation that is the newest of its subject is
  applied in place; an Undo or an earlier peer clock replays only that
  subject; dependants are rebuilt. Source order is compared within a
  subject only: a replay renumbers it canonically, an in-place operation
  gets a number above all handed out. Randomized tests
  (`media_incremental_fold_test.dart`: peers' log prefixes delivered in
  pieces, an offline device's earlier clocks arriving late) pin equality of
  the incremental projection with a whole fold.

## 4. Store and session

`MediaStore` (`lib/media/media_store.dart`) is opened by `WorkspaceSession`
after Food and attaches its projection stage to `UnifiedHistory`, so Media
publishes with Task and Food admission. Writes go through `apply(plan)`: the
plan runs on the freshly admitted state inside the profile queue, `canCommit`
is checked inside the append, an empty plan writes nothing. `undo(records)`
writes one `media.undo` per operation of an action (one Undo). Change
builders (`media_changes.dart`) write only fields that differ. Media effects
are never mixed with Task or Food effects in one action.

**Loading (request 2026-12-25: a start must not pay for Media).** Opening a
workspace reads no Media operation: the history store hands each live Media
action over as bytes with its identities
([history-store.md](history-store.md) "Media rows"). `MediaStore.load()`
decodes and projects them on another isolate (three in parallel were
0.14 s faster on a Pixel 6a, not worth their code); the app calls it after the first
list has shown, or during the open when Media is the section it opens in, and
an open screen shows `MediaLoadingPage` until then. `state`, `records` and
writes work before that too: the first of them reads everything on the spot,
so no caller (the agent CLI, an early write) ever plans against partial data.
A stored row that can't be read makes the load read the logs again, which
rewrites the rows; after a synchronous reader failed on one, the next refresh
or open does. The other isolate has no native text engine, so notes whose saves
diverged are merged when its result is taken over.

Paging rows out of SQLite instead was measured and set aside: a page of 40
takes 0.4 ms, but Backlog order, Next, run and list progress, group counts and
"released" need the whole library's current values, so the paged table would
be a second projection to keep right, for the same start.

## 5. Import plan

`tandemlog.media-import-plan` **version 2** (`lib/media/media_import.dart`;
version 1 is refused):

```
{format, version: 2, inputs: [{kind, path, sha256}],
 actions: [{label, sources, entries, lists, runs, queues, slots, edits}]}
```

Each plan action is **one** Tandemlog action and one Undo, with provenance
`media.import` (namespace UUIDv5 of plan hash and action index; plan hash =
SHA-256 of the plan bytes; `sourceSha256` = SHA-256 of the canonical
`inputs`). Readers admit every Media family but `media.undo` under that
provenance. People are **names** in the plan; the importer resolves each to
exactly one person of the workspace (unknown or ambiguous names refuse the
plan before anything is written).

- `sources[]`: `{id, name, description?, schedule?, notes?}` (source records).
- `entries[]`: `{key, type?, title, partOf?, added?, addonOf?, manual?,
  auto?, source?, addons?, owned[], notes?, playthroughs[]}`. `auto` is one
  layer from `source` (default `import`); with `source: "*"` it is keyed by
  source. Playthroughs `{key, state, who[], watchers?, with?, goal?,
  started?, finished?, level?, verdict?, hours?|minutes?, platform?,
  slots?, notes?}`. Owned copies `{platform, platformIgdb?, format?, via?,
  person?}` (`person` a name, rc.6: whose copy it is; none = shared).
  Layer hours (`hltbMainHours`, `hltb100Hours`, `playHours`)
  become whole minutes, numeric catalogue ids become text, `watches` keys
  start with a name. `notes` is the Markdown of the notes field (an
  entry's, or a playthrough's own).
- `lists[]`: `{key, name, kind, notes?, owners?, catalog?, members[{entry,
  auto?, excluded?, manualPosition?, after?}]}`.
- `runs[]`: `{key, list, queue, person (Solo) | people[] (Together), goal?,
  scope?, include?[], exclude?[], last?[], since?, replay?{entry: day},
  countEarlier?[]}` (`since` the run's day; `replay` members with a day of
  their own; `countEarlier` members whose earlier plays count; both
  must be in the run's list).
- `queues[]`: `{queue: "Solo", person, rows[…]}` or `{queue: "Together",
  people[], rows[…]}`; rows `{entry}|{run}` with `saved?` and, for an
  entry, `since?` (the day the row counts from), top first. A
  Together queue names every person who shares it (names, any order); a
  Solo queue with `people` or a Together queue with `person` is refused.
- `slots[]`: `{key, name, person?, position?, candidates?}`.
- `edits[]`: `{entry, manual?, addons?}` for entries already present (or in
  the same action, merged into its `entry.import`).

Entries, lists, runs and slots already present are skipped and source
records, queue rows and edits write only real changes, so a retried or
regenerated plan writes nothing; the plan's shape is checked in full. A
person's later changes stand: a queue row they removed is not written
again, and an entry they deleted counts as present while every edit, list
member and queue row naming it is skipped (the step lists its
`deletedEntryKeys`); a key that never named an entry is still refused.
Entry, list, run and slot keys are each unique across the plan (a repeat
is refused). Plan keys have no control characters; `"id:<uuid>"` keys
name existing items.
The agent runs it as a planned commit: `media import PLAN --dry-run` gives
the `planHash`, `media import PLAN --expect-plan HASH` writes.

## 6. Agent interface

See [agent-interface.md](agent-interface.md#media). Reads (per person,
default the profile's person): `media inprogress`, `ongoing`, `backlog`,
`finished`, `show`, `search`, `lists`, `list`, `sources`. Writes: `add`,
`edit`, `start`, `finish`, `drop`, `plan`, `goal`, `playthrough edit`,
`played`, `notes get`/`set`/`migrate`, `owned`, `addon`, `queue add`/`move`/`remove`/
`saved`, `run add`/`edit`, `list add`/`edit`/`member`, `slot add`, `source
set`, `auto --source`, `setting set`, `import` (planned), `undo`.

## 7. Performance

Media adds no idle work, and one background load after the start (§4). Writes and Undo refold only what they
touch (§3); person views are derived lazily once per published projection.
Coverage: [performance-gate.md](performance-gate.md#media-coverage-added-2026-12-09)
(family `media-tracker`, a synthetic r2 library of 600 games, 2,000 parts, 45
lists, a run, two queues and five slots).

## 8. UI: UX brief (r2 views, request 2026-12-10; written before building)

Section **Media** beside Tasks and Food (toolbar section menu, launcher
shortcut, remembered section `media`). Leaving Media (section menu, launcher
shortcut, workspace change) closes everything opened over it: its pages,
dialogs, sheets and menus; an open editor closes as Cancel, writing nothing
(review 2026-12-14: an entry's Edit dialog stayed over Tasks). Everything is per person: the device
opens as its person, and the identity menu switches person. Every change is
one action and one Undo; automatic catalogue writes are not actions (no Undo,
collapsed in Activity). No explanatory paragraphs anywhere: labels and empty
states only. Every row long-press menu in Media (views, list page, entry
page's Lists and add-on rows) also opens from the keyboard with the Task
rows' keys, Context Menu or Shift+F10 on the focused row
(product-behavior "Direct and bulk editing"; review 2026-12-14).

**Toolbar.** Media ▾ · Add · Undo · Filter ▾ · person, one row at every
phone width and text size (ux-principles 38). Above the rows there is the app
bar and the Search field, nothing else: no full-width toggles, chip rows,
banners or footers. The Search field's hint is the view's name (`Solo
backlog`, `In progress`; the magnifier says it searches), so the view shows
without a control of its own and still fits at 200% text on 360 dp. The Backlog queue is chosen in the Filter menu, not in the bar
(12-12: on a 384 dp phone the bar's Solo | Together switch pushed the
actions onto a second row).

**Filter menu.** Question: *which part of my media am I looking at?* Views,
one chosen (radio marks): In progress · Solo backlog `N` · Together backlog
`N` · Finished · Ongoing `N` · Owned, unplanned `N` (§13). Then Games | Shows & movies, one chosen (radio
marks). Then filters with their counts, each a checkbox that narrows the
current view and stacks with the others: Not owned (games), Unreleased,
Saved for watching (games, Backlog only), Choose match (a backlog has Show
unreleased instead of Unreleased, below); then All lists…
(opens the lists chooser) and Edit slots… (the person's slots, §12).
**Only what applies (rc.6, request 2026-12-13: "It looks like they're 0 for
everything; should we hide them if they're empty? And they also show up
when 'Shows & Movies' is selected? … I don't think the pop-up changes at
all between the games and TV views; should it?").** A filter whose count is
0 is left out unless it is checked (ux-principles 24; until rc.6 Choose
match showed a 0 "to say there is nothing to do"); Not owned and Saved for
watching are offered for Games only (owned copies are games'; Saved for
watching marks a Solo game someone watches). Ongoing and Owned, unplanned
show while they have rows of the chosen kind, or are the current view; In
progress, the two backlogs and Finished always show. So the menu follows the
kind from the data, with no per-kind list to keep. A checked filter that
isn't offered stays checked for where it is, neither shown nor applied. (rc.7:
nor counted: the Backlog keeps drag, the empty text and the Filter icon as
with no filter.) Radio items are
menu radio items to assistive tech, filters menu checkboxes (ux-principles
39). Left out: sort options (each view has one order), who/status filters
(views are per person and per state).

**Slot filter** (UX brief, request 2026-12-23: "Is there a way to filter by
slot in the backlog? I'm trying to see what's next in the Modern slot").
Question: *what comes after the game I'm playing in this slot?* Among the
filters of the Solo backlog (Games, and only for a person with slots) stands
`Slot…`, unchecked. It opens a dialog **Slot** with radio rows: `Any`, then the
person's slots in their order, each with `Next: <title>` under it, so the
dialog alone can answer; a slot with nothing says `Nothing planned`,
one whose games aren't out yet `Nothing released`. A tap
picks and closes. The backlog then shows the slot's rows (§3 "Slots") and
nothing else, in backlog order; the menu item is checked and reads `Slot:
Modern`, the Filter icon is marked, and the Search field's name says `Modern
· Solo backlog` (the slot first, as large text cuts the end), with an × that
takes the slot off. It stacks with the other
filters; leaving the Solo backlog takes it off, as Saved for watching (Shows & movies
only sets it aside). Empty:
`Nothing planned for Modern`, or `Nothing released for Modern` with how many Show
unreleased has. From a game that fills a slot, its row menu in In progress has
`Next in Modern`, with the next title under it: a tag slot opens this filtered
backlog, a series slot its run's list; left out when nothing waits. The menu's
last item, which makes and changes slots, is `Edit slots…`, so no two items
read alike. Left out: slot names as rows of the Filter menu (six slots made it
taller than a phone), counts, a slot filter in Together and in In progress (a
row there names its slot). Next action: open a game, or start it.

**In progress** (default view). Question: *what can I play or watch now, and
with whom?* Groups by company for the viewing person, in household order
(Kim: Solo, "I play, Dana watches", Together; Dana: "Kim plays, I watch",
Together, then hers): the games the household's first person plays (Solo,
then "I play, <name> watches" on their screen; "<name> plays, I watch" on
another's), then
Together, then the games the other people play; empty groups hidden. Within a
group the most recent activity first (last played or start; never a note). Each
run once: a game with a solo and a together run is a row in Solo and a row in
Together (§3 "Runs at the same time"); both open its entry page, and their
line 2 starts with the run's own `since <start>` (the rest is per game and
would read as a duplicate). An Ongoing game with open objectives (> 0) appears here in its
group.

*Empty slots* (UX brief, request 2026-12-22: "Why's Final Fantasy at the
bottom of the Together list?"; the rows used to follow all groups under no
heading, and `Final Fantasy · Open` over a cover read as a game). Question:
*which of my slots has nothing in it, and what goes in next?* A slot is one
person's, so its row is the last of their **Solo** group, after their games,
in slot order; Solo shows for them even with nothing in progress solo. Line 1
`Empty <slot> slot` (so a slot named as a game, "Final Fantasy", still reads as
a slot; wrapping once when long: at 200% text the name was
cut away), line 2 `Next: <title>` (no line 2 with nothing to suggest), an empty frame where a game has its cover (the next game's cover
made the row look like that game), the title in line 2's muted colour, with Start at the right
in its normal colour (fading the whole row left Start at 2.7:1 in light and
looking disabled). Tap opens
the next game, or the slot's editor when there is none; long-press edits the
slot. Left out: other people's slots; a filled slot, whose name is a tag on
its game; all of them under Shows & movies, a filter or a search. Next
action: Start.

Rows: see Entry row. Empty state: `Nothing in progress`. Next action: tap opens the entry page;
long-press offers Played today (Watched today for a film or show) and, of what
is shared, Move to Solo (§3). Every
Media row menu (In progress, Backlog, Owned, list members, the entry page's
list and add-on rows) is a popover anchored where it was asked for: long
press, right click, or the Context Menu / Shift+F10 keys at the row (rc.8,
request 2026-12-14; it was a bottom sheet, far from the row on a tall
window; `lib/media/ui/media_menu.dart`).

**Ongoing** view. Question: *which no-finish-line games do I keep up with?*
Ongoing playthroughs with no open objectives, most recent activity first, as
entry rows (line 2: objectives, last played, hours). No footer. Empty state:
`Nothing ongoing`. Next action: open the entry (Set a goal lives there).

**Backlog** view. Question: *what's waiting, in my order?* The queue chosen
in the Filter menu, top first: the viewer's Solo queue, or the household's one
shared Together queue (the same rows and order on every person's device;
either person's reorder moves it for both). A row is an entry or a **run**: run line 1 is the
list name, line 2 `2 of 17 · next: <title>` (only values that exist), its goal
on the line below (Entry row, "The goal").
A row whose entry is being played is hidden while it is (Drop brings it back
in place). **What isn't out yet is left out** (request 2026-12-22: "Didn't I
say something about hiding unreleased entries in the backlog by default?
Probably not in lists."): the backlog is where one looks for something to
start. That is an entry with a release date after today, and a run with only
such titles left; no date counts as out. Filter → **Show unreleased `N`**
puts them back in their places among the others, dimmed, until Media is
opened again; it narrows nothing, so rows still drag and the Filter icon
stays plain. A search finds them without it, and adding one turns it on, so
what was just added shows. The view's count is of the rows shown. A backlog
with nothing else says `Nothing released in Solo`. Lists always show them,
dimmed. Reorder: drag the handle for short moves; long-press → Move to top
/ Move to bottom / Move after… (search picker) / Move to <other queue> /
Saved for watching (Solo rows) / Remove from <queue> (the row goes; the
entry stays; a run's row ends the run). "Saved for watching" rows carry a small
eye mark; the filter of that name shows only them. Empty state:
`Nothing in Solo` / `Nothing in Together`. Next action: open the entry or
list; reorder.

**Finished** view. Question: *what did I finish, when, and what did I think?*
Finished playthroughs, newest finish first, under year headings (`2026`,
`Undated` last) with the year's count at the right. Row line 2:
`Oct 13 · 100% · verdict` (finish day, level, verdict; only existing
values). Dropped ones are one collapsed `Dropped (N)` group at the
end. Empty state: `Nothing finished`.

**Entry row** (every view; two lines, one more each for a goal and notes; at
enlarged text line 2 may wrap once so its end, e.g. `played Dec 5`, still shows). Cover
thumbnail (40×56; the title's initial while no cover is cached), line 1 the
title (↻ when a replay is planned). Line 2, only values that exist, in this
order: `5 of 12` (a show in In progress: episodes watched, of a rewatch its
own; request 2026-12-22; first, as a run's row counts in Backlog, so a phone
never cuts it) · `played Jun 13` (Last played, §3; the day shows within this year and for last
year's months still to come this year, so in January `Dec 31` but `Jan 2026`; older ones are
`Mar 2025`, request 2027-01-01) · `9½ h` · objectives
(`<label>: N objectives open`) · slot tags · `HLTB 28 h · MC 87`. The
played date leads: In progress is ordered by it, and a phone cuts the line
at the end, so long slot tags (`Series: The Long Saga Collection`) must not push it
off (seen 2026-12-12 at 384 dp, 90% text); then the first line of the notes as a dimmed
third line, as plain text (a Markdown link shows its label, no list or
heading markers; §11 "Notes as Markdown"). A Backlog entry row's line 2 is
`1993 · on PS3 · HLTB · MC`: release year and the platform it is meant to be
played on (§2 "Platform and why"; the reason only on the entry page), or the
only one it came out on (§13 "The only platform").
*A show watched partway* (UX brief, request 2026-12-23: a stopped show "shows
where it belongs, with its next season or episode"). Question: *where was I?*
In the Solo backlog its line 2 starts `24 of 36 · next: Season 3` (`next: S3E5`
inside a season; `next: Season 3 (Mar 2027)` before it is out), then the year
and scores: the first episode not watched, as the show's page offers it. The
seasons come from the device's episode guide (§11 "Unfolding a show"), read for
the rows drawn; without them the count stands alone. Left out: when it was last
watched (its page has it), and all of it in Together, where a count would be
one person's. Reuses the In progress count and a run's `next:`. Next action:
open it and mark the episode, or move or drop it.
*A list with shows* (UX brief, request 2026-12-24: a list said "0 of 2" with 24
of a show's 59 episodes watched). Question: *where are we in it?* Inside a show
or season the list's row says that first: `24 of 59 in Kelp Street · 0 of 2
titles`, the title without the list's name as on the list's page
(ux-principles 52), `24 of 59 episodes` when they are the same. The count leads,
so a phone never cuts it; the list's own count says what it counts, since two
bare "N of M" would read as one. That show is the one being watched, else Next
once it was begun; the run's day counts, and in Together only episodes everyone
in the run has seen (`MediaState.runShow`). Not begun yet: `2 of 17 · next: …`
as before. Left out: the next episode, which the show's page offers. Next
action: open the list, or the show from it.
*The goal* (UX brief, request 2026-12-23: a long goal pushed the count and the
next game out of the row; "a line of its own" "makes more sense"). Question:
*where am I, and what am I after?* The facts are short and compared from row to
row, so they keep line 2; a goal is free text, so it has the line below, dimmed
as notes are: `Goal: …` (not Credits), one line, on runs too. A row with a goal
and notes shows both, the goal first: they are different things, and either
alone would hide the other. The same in Solo, Together, In progress and
Ongoing. List pages show no goals. Left out: who (the group says it), genres, the catalogue's platforms, sources.

**Add.** Question: *is it already here, and if not, which exact game or
show?* Add turns the Search field into the Add field (focused) and the rows
into results: **In your media** (own matches with year and state, tap opens
the entry; the very title typed first, then titles that start with it; eight,
then `12 more in your media`), then **Add to <queue> from IGDB** (or TMDB in Shows & movies):
cover, title, line 2 `year · type (Remake, Remaster…) · platforms`, an Add
button; then `Add "<typed>" as typed`. Offline or without a key only own
matches and Add as typed show. The new row lands at the top of the queue the
Backlog shows (In progress/Finished/Ongoing: Solo); long-press Add offers the
other queue. To a screen reader Add is one button with its name (`Add to
Solo` at phone width), tap and the long press labelled `Add to Together`
(review 2026-12-14). Close (×) in the field leaves Add. Left out: the old title
dialog, a queue chip row, any footer hint.

**Search** (the field when not adding). Filters the current view's rows by
title, part of, note text (with the notes of playthroughs the person is in)
and developer, keeping its grouping.
Every Media search ignores case and accents, in the text and in what is
typed (`pokemon` finds Pokémon, `lodz` finds Łódź): this one, Add's own entries, a list page,
the lists chooser, the pickers and the CLI's `media search`
(`lib/media/search_text.dart`).

**A new search, filter or view starts at the top** (request 2026-12-24: the
rows kept the place of the list before, so its first results were out of
sight), as in Food and Tasks. Selecting, marking and what sync brings keep the
place.

**Pages opened from here** (entry page, list page, lists chooser, Settings)
are briefed with those pages.

**Lists chooser** (Filter → All lists…). Every list by name with a search
field; line 2 the list's kind, the person's `7 of 19` and `next: <title>`.
Tap opens the list page; **+** (New list) asks name and kind, creates the
list and opens it. Empty state: `No lists`.

**Settings** shows the catalogue keys (§11 "Settings: catalogue keys").

## 9. Not yet

Enrichment job (IGDB, HowLongToBeat, OpenCritic) on Vex's side; Pokémon
checklist and parts UI.

## 10. In-app catalogue (request, 2026-12-10)

Games link to IGDB inside the app; the same code runs `tandemlog-cli media
fetch`; shows and films link to TMDB the same way ("TMDB" below). Code:
`lib/media/catalog/` (`catalog_store.dart` is the seam to the store).

**Key.** The IGDB client id and secret are the synced settings
`igdb.clientId` / `igdb.clientSecret` (Settings → IGDB key, Replace /
Remove). With no key the app makes no request. The key goes only to Twitch
in a form body (never a URL); the minted token lives in memory. Cover images
come from IGDB's keyless image CDN. Android has the INTERNET permission for
this; requests go only to `id.twitch.tv`, `api.igdb.com`,
`images.igdb.com`, `api.themoviedb.org`, `image.tmdb.org` and, for
covers only, `archives.bulbagarden.net` (rc.12; a fixed host list in
`catalog_http.dart`).

**Beside the UI (request 2026-12-22, dropped frames).** A pass runs while
someone scrolls, so none of it may hold the UI isolate for a frame. The app's
transport runs in an isolate of its own (`catalog_http_aside.dart`: TLS and
reading answers; it ends after 30 s without a request), large answers are
parsed in another, and the IGDB pass's loops over the whole library work in
2 ms pieces with a pause after each (`catalog_slices.dart`). What is the same
for every list is worked out once a pass. A new loop over all entries here
needs the same. Still in one piece: the snapshot a pass starts from, and
TMDB's own loops. A pass that was stopped stays stopped, also when Media opens
again meanwhile: a partly read list must not count as the whole one.

**Linking.** Always by IGDB id (`ids.igdb`), never by title. An unlinked game
is matched once (exact name, year as a hint): one confident match links
itself (automatic `ids.igdb`; `X` and `10` are one numeral, but a main game of
the very name comes first); several write `matches` ("Choose match");
none is retried weekly. A person's pick (Add, Choose match, "Wrong game?")
is a manual `ids.igdb`. A port, remaster or edition picked in Add links its
original and records the pick as `version`. An add-on's title is compared only
with the DLC, expansions and packs IGDB files under its own game (with or
without the game's name in front): by bare title "Cold Storage" would link to a
game of that name. One match links; none or several leave it unlinked, retried
weekly; an add-on of an unlinked game waits for the game.

**What it writes.** Automatic values with source `igdb`, only on a real
change: `ids.igdb`, `released`, `platforms`, `genres`, `developers`,
`publishers`, `gameType`, `igdbRatings`, `cover` `{provider: igdb, id}`,
`remakeOf` `{provider: igdb, id}`, `versions`, `addons`, `matches`. A relink
replaces exactly these (other sources' values stay). These writes are
automatic actions: no Undo entry, collapsed in Activity.

- *Versions:* remasters, ports, expanded editions and IGDB version children
  fold into the game's `versions`. Remakes are their own entries with
  `remakeOf`.
- *Add-ons:* DLC goes into `addons` when it has at least 10 ratings, or came
  out within the last year. Unreleased DLC is not offered until it is out.
  Expansions and standalone expansions are ordinary entries (list rows), not
  add-ons. Bundles, packs, mods and updates are never offered.

**Lists.** A Series list follows one IGDB collection of the same name (else
the franchise of that name); a Developer list follows the company (games it
developed). A list that mixes media (a franchise with its films, shows and
books; rc.7, request 2026-12-13) keeps following for its games only: the
catalogue adds and drops game members, and never adds or drops a film, show
or book, which are the person's to manage (they sort among the games by
release date like any member). A list whose members are all films, shows or
books (a film series) is not followed: IGDB lists games only and would fill
it with games that don't belong (rc.6 skipped every list with a non-game
member). The `catalog` value `{provider: igdb, kind, id}` is written once
resolved. Each game of the source becomes an entry with the ID derived from
its IGDB id (`mediaCatalogEntryId('igdb', id)`), so two devices filling the
same list create the same entries, and an automatic member of the list. An
entry a person already has for that game is reused (of two, the
hand-added one, then the lower ID, the same on every device); so is an entry linked
to one of its re-releases (remaster, port or edition, as in *Versions*)
when there is no entry for the original: it takes the original's place
instead of a second entry being created beside it (imported entries can
link a re-release). Old, rarely rated games
are members too: the projection files them under "Hidden by filter".
Crossovers (below), sub-games and phone games that
are gone (below) are left out, and so are types the app never shows
(bundles, packs, mods, updates, forks) even when someone has an entry for
one (rc.6: such a member was hidden by the projection and written again on
every pass). Membership changes only the catalogue's own
member flags; a person's additions, exclusions and deletions stay. A
deleted entry (hand-added, imported or catalogue-made) keeps its game, and
the originals of a re-release it linked, out of the list: no new entry is
created in its place.

*Phone games* (rc.22, request 2026-12-24; before it, every phone- or
browser-only game was left out, though the household had only agreed to leave
out dead ones). A game made only for phones that can still be put on one
stands in its list like any other, by the same rules. One that is gone is
left out, unless a person has it (an entry of theirs, or its own place in the
list). Gone (`CatalogGame.goneFromPhones`) is any of:

- IGDB's status says offline or delisted. A delisted phone game can't be had
  any more by someone who doesn't have it; a console game can, so this rule is
  for phone and browser games only.
- Its release records end ("Offline" or "Cancelled") on every platform, from
  that day on. IGDB often leaves the status empty on such games. An end in one
  region closes that region only, a worldwide one all of them: IGDB's
  "worldwide" often leaves out Japan, so a game that runs on there alone counts
  as gone.
- None of its platforms is Android or iOS: Java phones, BlackBerry, Windows
  Phone and Windows Mobile have no store left, and browser-only games mostly
  went with Flash. IGDB marks few of them, so the platform is the sign.

An edition that can still be played (port, remaster, expanded edition) folds
into its original as usual, but takes the original's place when that is gone:
one edition per game, the one a person has, else the oldest that would be a row
itself; the others fold into it. Without one the game stays out. "Hidden by
filter" then judges it by the ratings of the gone games before it when those
are more (`igdbRatings` holds that number), since people rated the game under
its old name; the weekly check raises an entry filled before the original
closed. A game that shuts down later leaves the list at the next weekly check,
and its edition comes in. A game without any sign of its end still comes in;
what nobody rated is behind the filter.

*A person has* a game when an entry of theirs links it: added by hand, or
filled in and then used (a playthrough or a plan, a note, a copy or a value of
their own), or added to the list by hand. A row in a Solo or Together backlog
counts too, for this rule only: it brings no crossover or remaster into a list.

*Turned down stays turned down* (request 2026-12-24). Deleting a phone game,
removing it from a list or not counting it there holds for the game, whichever
edition it was done to: no other edition comes into that list in its place
(deleting: into any), not when the game shuts down and not when it runs again.
For a console game, deleting an edition keeps its originals out, every step up,
unless they have an entry of their own; an edition removed or not counted is
only that edition. All this only keeps things out: a row that is there already
stays, and so does an edition a person has. (One case takes a row out: another
device filled the edition in before the word on its original in this list
arrived.) Deleting one of two entries for a game turns nothing down. Taking it back (counting it again,
adding it) lets it in at the next check; once the game has left the list, that
is done by adding the edition.

Limits: editions are told by the original they name, so one whose original is
two steps away and not in the list's source isn't recognised, nor is a console
edition whose original isn't. The weekly check raises the ratings only in a
list that has the original. A deletion that arrives after another device filled
the edition in doesn't take it out, nor does a late word on an edition that has
itself been replaced since; removing the row that is there does. Leaving a game out of one run is about that run
only: the edition that comes later counts in it.

*Crossovers* (request 2026-12-26: Persona 3 left the Megami Tensei list). Only
a list that follows an IGDB franchise can get them; a collection holds the
series itself. IGDB tags a game with every name of its family and equally with
every series that makes an appearance in it, so counting tags (three or more,
until 2026.12.2) also threw out a series' own games. `catalogIsCrossover` goes
by what IGDB's franchises have in common:

- A game whose title carries the followed name, in the possessive too
  (`Kelpo's Woods`), is the series' own, however many
  tags it has (LEGO Dimensions).
- Another franchise is *family* when a third or more of its other games, and at
  least three, carry the followed franchise too, or the other way round. If it
  shares more with a third franchise of the same game, it belongs there: Wonder
  Woman in a Justice League game is DC's, not Batman's.
- Two franchises that aren't family make a crossover (Jump Force). One alone is
  a joint game and belongs to both, unless the game is named after that other
  series and hardly any of its other games (under 1 in 20) are in this one:
  SoulCalibur IV has Star Wars guests.

A crossover someone has stays out too, unless they put it in that list by hand.
The franchises' game lists cost one request per followed franchise.

Limits: it is only as good as IGDB's tags. A guest appearance with one other
tag in a game named after neither series counts as a joint game. An app from
before this rule still follows the old one, so until every device is updated
the two can take turns in adding and dropping such a game.

**When.** Only while Media is open: shortly after it opens or after a
change, then hourly while it stays open. Never at startup, never with Media
closed, never without a key, no refresh button. A per-device ledger (private
profile, not synced) remembers what was checked: unreleased and recent
(under a year) games and followed lists are re-read weekly, older games
never; a link that doesn't fill (no release date yet, or an id the
catalogue doesn't return) is tried again weekly too, not on every pass (a
new link fills at once). A fresh device re-reads only what is due and writes nothing new.
Closing Media stops a pass at the next request; offline stops it and keeps
what it has. IGDB's limit is 4 requests a second; the client keeps to 3.8,
retries 429/5xx with backoff and renews the token once on 401.

**Add.** Typing in Add searches own entries first, then the catalogue
(about two requests per pause in typing; a newer search supersedes an older
one): same-name games first, main games before versions, with cover, year,
platforms and a type label (Remake, Remaster, Port…). "Add as typed" saves
just the title; it links later.

**Covers.** The history holds only the image id: `{provider: igdb|tmdb,
id}`, or `{provider: bulbagarden, id: <file name>}` (rc.12, request
2026-12-20: Pokémon manga chapters had no picture; a Bulbagarden Archives
file name in its URL form, fetched as a 185 or 500 px thumbnail from
MediaWiki's `thumb.php` (the hashed thumbnail paths exist only for sizes
already rendered);
written by an import or source, as the agent's Bulbapedia cover pass, not by
the app's catalogue passes; review 12-21: the import and the agent's field
edits write the URL form from the wiki title with spaces, a `File:` prefix,
the percent form or a file page link, and refuse an id that can't name an
archived image instead of storing a cover that never shows). The new provider is a new choice in a closed
list: an install before rc.12 refuses a record carrying it with the update
message, and nothing it accepted changes meaning, so no revision change
(as `platformReason` above). Bytes are cached per
device in a size-capped (50 MB), least-recently-used folder; an uncached
cover shows the title's initial; a failed download is retried after ten
minutes. A cover that arrives rebuilds itself and nothing else
(`media_cover_images.dart`): the page around it can be a list of thousands of
rows, and a fling brings in a cover every few frames.

**`tandemlog-cli media fetch`.** One pass now: `--entry` / `--list` narrow
it, `--force` ignores the ledger, `--max-requests` caps it (default 600),
`--dry-run` reports the effects without writing or updating the ledger,
`--search TEXT` shows Add's results and writes nothing (`--kind show` for
shows and films). It runs the IGDB pass, then the TMDB pass, for whichever
keys are set. The ledger is per agent profile. Without synced keys it falls
back to `TANDEMLOG_IGDB_CLIENT_ID` / `TANDEMLOG_IGDB_CLIENT_SECRET` and
`TANDEMLOG_TMDB_TOKEN`.

**TMDB.** Shows and films mirror the above with TMDB: the key is the synced
setting `tmdb.apiKey` (a TMDB API Read Access Token, sent only as a bearer
header). Links are `ids.tmdb` = `tv:ID` or `movie:ID`; the path form
`tv/ID` / `movie/ID` that earlier import plans stored names the same title
everywhere the app reads a TMDB id (fill, Add's "already here", remakes),
`--set ids.tmdb=movie/ID` is stored as `movie:ID`. Agent and import-plan
values are written in that form whatever their case, and a themoviedb.org
link is read too (slug and query dropped); a bare number could be a film or
a show, so it and any other text are refused with the accepted forms. A
season or episode
path (`tv/ID/season/N`) or a season or episode entry carrying its show's id
stands for no title (rc.7); values carry source
`tmdb`: `released` (first air / release date), `genres`, `episodes` (shows),
`cover` `{provider: tmdb, id}` (poster). Matching is by same title and kind
(Show → tv, Movie → film), the year deciding between several, and one title
with at least 100 votes and ten times the next wins over obscure namesakes;
otherwise `matches` (Choose match). Films are re-read weekly within a year
of release, shows every 30 days (episode counts grow). Add's Shows & movies
search is one request. Entries added from TMDB get the ID derived from
`tmdb:<kind>:<id>`. **Seasons and episodes** (rc.8, request 2026-12-14:
"all of these … episodes don't have pictures? A lot of seasons are missing
pictures as well"): a Season or Episode entry linked by its TMDB path
(`tv/<id>/season/<n>[/episode/<m>]`) is filled from one request per season
(`tv/<id>/season/<n>`), every 30 days like shows: a season gets its poster,
air date and episode count, an episode its still and air date; an episode
with no still gets the season's poster, then the show's (`cover` written by
`tmdb`, so the row and page need no lookup). Entries with no TMDB path get
nothing (link them first). Moving a dropped row (reorder) holds the dropped
order until the store shows the move, so the row never snaps back (rc.8;
`lib/presentation/pending_order.dart`). The TMDB credit
shows next to the key setting, only while the key is set (request,
2026-12-10).

## 11. Media pages: UX briefs (request, 2026-12-10)

Written before building the list, entry and key pages (UX pass, AGENTS.md).
Above a list there is the app bar and at most one full-width control. No
explanatory paragraphs or captions anywhere: labels and empty states
explain. Code: `lib/media/ui/`.

**List page** (a Series, Developer or Other list; also a run's list).
Question: *what's in this list, in order, where am I and what's next?*
- Own app bar: back, list name, `3 of 31`, search, ⋮ (Edit list (name,
  kind, who shares it, notes) · Edit <queue> run (while a run is shown: its
  goal, which games, Delete) · Add to Solo / Add to Together (the list as a
  run, a row at the top of that queue; only for a queue it isn't in) ·
  Show N hidden by filter, only when N > 0 · Delete list (its runs go too; one
  Undo)).
- When the bar cuts the list name, the whole name sits wrapped above the
  notes and games (rc.9, ux-principles 49); a name that fits isn't repeated.
- The list's notes, when it has any, above the games, formatted like an
  entry's notes; tapping them opens Edit list. Notes longer than three lines
  show three, as plain text, with `More` / `Less` (rc.13: a long note pushed
  Next and the groups off a phone's first screen); like the folds, for this
  visit only. When the viewing person has two runs of the list
  (Solo and Together), the title's second line names the run and its count
  (`Together · 0 of 8 ▾`) and opens a Solo / Together menu; the page shows
  that run's members, count and Next. With only a Together run the second
  line names it too (`Together · 0 of 82`), since the ✓ marks are the
  viewing person's own (rc.13).
- Rows in list order (long-press drag to reorder; the projection keeps the
  manual placement): cover thumbnail; line 1 title (decided row by row:
  without the list's name in front when the name is followed by a subtitle
  separator, a colon or a spaced "-", "–" or "—": `Season 2` under "Is It
  Fine to Chase Comets from a Lighthouse?", `Ocarina of Time` under "The
  Legend of Zelda"; ignoring case and trademark signs, so `Batman™: Arkham
  Origins` reads `Arkham Origins` in "Batman" (rc.11, rc.10 review); every
  other row keeps its full title, so
  "Bayonetta 2" never becomes "2"; a row that would be empty keeps its full
  title; the entry page always shows the full title; requests 2026-12-19,
  ux-principles 52), the status mark on the
  right (✓ done, with `Next` beside it when a Together run still waits for
  someone else, ▶ playing, ↻ to replay in the run shown (rc.12; with no run: replay planned), `Next`, and `Last` on a
  member the run shown saves for last, in the muted colour, until it is
  Next); line 2 only values
  that exist: year (the full date while unreleased) · version chip `[DX]`
  · `Remake of X`. Unreleased rows are dimmed. At large text the marks
  stay whole and the title gives way; line 2 keeps its values in order and
  ellipsizes from the end, leaving out a value with no room for a few
  characters (review 2026-12-14).
- Under a game with undecided add-ons: one link line `N add-ons not
  decided ›` with their names; it opens the game's page at Add-ons. No
  buttons on the line.
- Included add-ons follow their game, indented, with their own mark.
- **Finished first, folded** (rc.12, request 2026-12-20 21:25: "the sheer
  number of completed entries in the list also makes it hard to find the
  next item. The website solves that by punting those to a separate page
  up until the first item that isn't complete"; 21:33 "Yes, please" to
  one expandable row). UX brief, written before building: the question is
  still *what's next?*, so Next is the first row under the notes. The
  leading rows done as the page counts them (the run shown, from the day
  each member counts from there; with no run, the list's own count) fold into one row, `183 finished`, when
  there are five or more: a ✓ in the cover column (the done mark), the
  count, a chevron at the end. Tap opens them in place, as ordinary rows
  (same marks, drag, menus) right under it; tap again folds them. It
  stops at the first row not done and at Next, and folds whole blocks (a
  game with its add-ons). Finished rows after the first open one stay
  where they are. Left out: a separate page (one tap away is enough and
  keeps drag in one list), a count of what's hidden in the app bar (the
  `N of M` already says it). Not folded while searching: a search shows
  every match. A drag dropped at the top of the open rows lands right
  after the folded ones, where it shows. Opened, a `Hide N finished` row
  under them folds them again and goes back to the top (UX review: 183
  opened rows had no end and no way back but scrolling up). The expand
  pattern of ux-principles 22, except that the opened rows stay ordinary
  rows, not smaller contents: they are the list's own rows, with their
  marks, drag and menus (ux-principles 13). The CLI's
  `finishedFirst` on a run and a list gives the same count.
  `MediaState.finishedHead`.
- **Groups in a list** (rc.13, request 2026-12-22: "it would be nice to be
  able to group a series within a list. I don't think we have lists in
  lists? … I also feel like it *might* be a bad idea?"; then "That could
  also be neat for runs of a show in a list that mixes shows? … having
  *every* episode expanded by default could make the list unusable. Maybe a
  "smart" default fold based on group size?"). UX brief, written before
  building. Question: *which series are in here, where am I, what's next?*
  Goal: a long mixed list reads as its series and shows, and one of them
  moves in one drag. Not lists in lists: a list of twelve games of which
  four belong here would make its progress and Next ambiguous. The list
  stays flat; its order, Next, counts and runs mean what they did, and
  groups are found when it is shown (`lib/media/list_groups.dart`), never
  stored.
  - *A drag that ends without a drop* (the system takes the touch, or a row
    comes or goes meanwhile) leaves everything as it was, and a drop never moves
    another row that has come to stand where the one picked up was
    (`ReorderLifetime`; the backlog too).
  - *What groups.* Neighbours only, three or more (a header over two rows
    makes a list longer); a series that comes back later is a second group;
    none when one group would hold every row. By `partOf`; else, except in
    a Series list, by a Series list that holds the title (of several, the
    one covering the most neighbours, on a tie the smaller); else by the
    name the titles share (`Gloamhold 2`, `Gloamhold: Mercenary`, `Gloamhold
    Part II`, `Gloamhold Vol. 2`, `Gloamhold 2 - Dusk`; case and accents
    aside), unless the list has that name, alone or as its first words.
  - *Episodes* group by show and season: `Harbor S1`, or with the episodes
    when the list splits the season (`Harbor S2E1–E7`). Where shows
    alternate episode by episode, the stretch is one group in watch order,
    named by its shows and seasons with its years (`Harbor S3 · Beacon
    S1`, `2014–2015`); it ends where a show in it starts its next season.
    (In a crossover list of 828 episodes, 669 of 699 same-show runs are one
    episode long: per-show groups would fold nothing.) A story arc in
    `partOf` names its group without season numbers.
  - *Header row.* The cover of its Next (else its first title not done), its
    name (two lines folded, whole when open), `3 of 7` as the page counts
    (✓ when all), a chevron; line 2 only a stretch's years and, folded,
    `Next: …` when the list's Next is inside. Its rows sit behind a thin
    line and drop the group's name in front of a subtitle (ux-principles
    52), an episode the show's (`E4 The Quiet Pier`). Ten or more end
    with `Fold <name>`.
  - *What opens.* A list of up to 20 rows shows every group open; a longer
    one only the group with Next. Folding by each group's own size was
    tried on paper: most series are 3–6 games, so nearly all would open and
    the overview be lost. A fold a person changes lasts until they leave
    the list (request 2026-12-22: "I'd rather it go back to the default
    state after I navigate away"); an entry opened over the list and Back
    is the same visit. When Next moves into a group during the visit, that
    group opens.
  - *Moving.* Long-press drag on a header moves the block, one action and
    one Undo; an open group folds under the finger first. A block never
    lands inside another group: dragged up into one it goes above it, down
    into one below it. A single row still goes anywhere. The header's menu
    (a long press let go in place, right click, the row-menu keys) has Move
    up / down / to top / to bottom. Moves pin the rows around the block, so
    the list ends up exactly as dropped (`placeMembersChange`; before, a
    row dropped after one that already had another placed after it could
    snap back).
  - *⋮* offers Fold all groups, Open all groups and the check item Group by
    series. Groups are on by default when they hold at least half of the
    rows: a few in a long list by release date only hide rows here and
    there.
  - *With Finished first:* the `N finished` row and its count are unchanged.
    A group it reaches into shows from its first row not folded away, and
    its header counts the whole group.
  - Left out: groups while searching (every match shows), nested groups,
    a stored fold, a per-group sort.
- **Unfolding a show** (rc.13, request 2026-12-22: "a lot of shows don't
  list episodes at all, and I'm not sure I'm a fan of that"). UX brief.
  Question: *which episodes does this have, and which have I watched?* A
  Show or Season row linked to TMDB has a chevron; it opens its seasons
  under the row (`Season 2 · 6 episodes`), a season its episodes (`E3 Name`,
  the air date while unaired); a show with one season goes straight to
  them, specials last. Nothing opens by itself in a list: each show read is
  a request. The show's own page has the same rows under `Episodes`, every
  season a row that folds, the one with the next episode open.
  - *Marking.* Every aired episode has a circle at its row's end, empty until
    watched, then the filled ✓. A tap on the empty circle marks it watched
    today, with the people of the viewing going, else just the viewer; a tap
    anywhere else on the row opens its menu there (request 2026-12-22:
    "Hold for context menu and tap to mark watched on episodes feels a
    little odd"). An empty circle can always be tapped and nothing else on
    the row writes, so a stray tap at worst opens a menu, whose first item
    is Watched today. A filled circle only says so, on every row that has
    one (a season's too); on an episode a tap on it is the row's, the menu.
    The circle's target is the row's height (40 at least) by 56, to the
    row's end; the rows stay slim. In a shared list each owner keeps a
    column and only the viewer's own has a circle, in place of the ✓; with
    enlarged text these columns narrow to a badge's width. An unaired
    episode has no circle, and no menu unless something is recorded for it.
    For a screen reader and the keyboard the row (Show menu) and the circle
    (`Mark E3 Name watched today`) are two controls. Left out: a ⋮ per row,
    compared 2026-12-22: it adds a second column of controls to every row
    and takes about 44 px from the title, for a menu a tap on the row opens
    anyway. One tap writes, so
    one tap takes it back where it happened: a brief notice (`Watched Kelp
    Street S2E4 · Undo`, as when a task is completed), then `Undo Watched …`
    first in the page's ⋮, or Ctrl+Z. Not a button in the app bar: one that
    appears there cuts the title, and the rows would move under the finger.
    Marking is taken back only from the menu (`Not watched` there says the
    day it was watched, and takes back a viewing the episode had finished).
    Long press, right click and the row-menu keys open the same menu:
    Watched today (again), Watched up to here…, Watched another day…,
    Not watched, Open (when the episode is an entry). The two with a "…" ask
    When (Today, Yesterday, Pick a day…, Day not known) and Who with.
    Catching up starts at Day not known, in a rewatch or a run that counts
    from a day at Today.
  - *Lists with single episodes* (an order across shows, or a special among
    seasons; request 2026-12-22: "Should it be so different?"). An episode
    that is an entry of the list keeps the list's row (cover, year, drag),
    and works as in its show's rows: the circle marks it, a tap on the row
    opens the menu, a long press let go in place too. It is marked on its
    show when the workspace has that, so it ends the viewing or starts the
    rewatch there as the show's rows do, and either place shows it (§3 "One
    show, several entries"). The menu has the same choices, the catching up
    one with the show's name (`Watched Kelp Street up to here…`: "here" would
    read as the list's order), Open for its page, then under a line what the
    list offers (Leave out of … run, Don't count in …, Remove from …).
    `Next`, `Last` and ↻ stand before the circle. Two differences stay
    because the list is an order: such rows drag, and one not out yet still
    has a menu.
  - *Films* have the circle in every list, for the same reason (watched in
    one go), so none looks unmarkable between episodes. It records a finished
    viewing, as Watched on the page does; a tap on the row still opens the
    page.
  - *Who a tap counts for:* the people of the run shown, else of the viewing
    going, else the viewer; the menu's "Who with" starts there too, and the
    notice names anyone else (`Watched Kelp Street S2E4 with Dana`). A
    viewing going or planned with someone the tap doesn't count for stays
    open; a plan it covers is finished, wherever the episode was marked.
  - *Until when:* the circle stays empty until the run shown counts the title.
    One the viewer has seen without the others of a Together run has a plain ✓
    and then the circle. In a shared list, whose columns are each person's
    own, the viewer's circle goes with their own watch. While a show is
    watched again, an episode of it not seen this time has ↻ and the circle.
  - *No circle where today can't count:* asked to watch again on the day it
    was watched, a title counts from tomorrow in that run.
  - *Rows marked on this visit stay put,* with their ✓: they join `N
    finished` the next time the list opens, so nothing moves under the
    finger.
  - *One folding style* (request 2026-12-22: "I'm not as sure on the two
    different show styles"): everything that folds looks the same, a shaded
    bold row with its count or ✓ and a chevron (a group, an unfolded show, a
    season, `N finished`), and what it holds sits behind a side line. One
    watched mark, the filled circle. Episodes are slim rows without a cover:
    they aren't entries. Two differences stay on purpose: a folded show is
    an ordinary row (it is one row of the list, a group is several), and a
    tap on a show's row opens its page, so only its chevron unfolds it (a
    group has no page).
  - *Not entries.* Seasons and episodes come from the catalogue when a
    person unfolds them (one request for the seasons, one per season
    opened), are kept per device for a week (`media-episodes/`, never
    synced; an old copy shows while offline) and never written to history,
    so a list of shows keeps its length and its count. Without a key only
    the Episode entries the workspace has show; when nothing can be read:
    `Couldn't load the episodes` and Try again.
  - *Marks* are the watches (§3): an episode is ticked when a watch of it is
    recorded, from the run's day when it counts from one, and as the viewing
    going counts it (§3 "What a viewing counts"). A finished viewing ticks no episode by itself.
    A show partly watched has `23 of 62` where a group has its count (a
    shared list has each owner's instead).
- Two groups at the end, two different things (UX review 2026-12-12 F18:
  one `Excluded` group offered "Exclude" on an excluded game and didn't
  say out of what): `Left out of <queue> run` (games the run shown leaves
  out; the list still counts them) and `Not counted in <list>` (the list's
  own exclusion: listed, no run includes it). A row there long-presses to
  only what changes something: Include in <queue> run or Count in <list>
  again, and Remove from <list> (rows above it long-press to drag, so
  leaving a game out of a run is on its entry page's Lists row). The
  sheet's first line names the game.
  - **Folded at the list's end** (request 2026-12-24, of a list that counts
    games up to 2027 with 73 uncounted ones under them: "looks like it ends
    in 2022"). UX brief, written before building. Question at the bottom of a
    list: *what are its newest entries?* So the last row a person flings to
    is the last one that counts, then one line for each of the two groups:
    `Not counted in <list>` and its number, in the one folding style, with
    the icon its menu action has. One tap opens it, one tap folds it; ten
    or more end with `Hide 73 not counted` (`Hide 12 left out`), as `N
    finished` does.
  - Opened from low on the screen, the list moves up until the line is in
    its upper half: its rows would open below the edge and the tap seem to
    do nothing.
  - One or two stay plain rows under a small heading: folding them would
    hide a row behind a row (as with groups, three or more fold). A group
    seen as plain rows, or still empty, doesn't fold when it grows during
    the visit, so a row taken out here is seen arriving. A list in which nothing counts shows
    its rows.
  - A search shows its matches there under the plain heading, never folded.
  - The opened rows are built as they scroll in, like the list's own; before,
    all of them were built each time the page opened.
  - Left out: a remembered fold, a place in ⋮ (Fold all groups is about the
    list's own rows), a menu on the line, dropping a row into it.
- **Shared list** (two or more owners): instead of one mark, each owner's
  progress on the right: initial badge with ✓, or `24/33` episodes for a
  show, each owner in a column as wide as its widest mark at the current
  text size (narrower in a
  list with no shows, which counts nothing). No source header, no per-row source lines. Where those
  columns would leave the title under about eight characters (large text
  on a phone), the title takes the row's width and wraps (up to three
  lines) and the type/year line shares the line below with the progress
  (rc.8, request 2026-12-14: "Neither seems great. Is there no better
  option?"). Where marks take the row's end, `Next` and `Last` start the
  line below the title.
- Left out: the list's kind, sources, any caption. A shared list of
  shows and films keeps each item's type on line 2 (`Movie · 2025`).
- Rows in those groups keep list order, carry no mark and are not dimmed.
- Empty states: `No members yet`; search with no match: `No match`.
- Next action: open an entry (tap), the add-ons link, drag.

**Films and shows** (rc.8, request 2026-12-14, approved proposal: "I
would either queue something up in the backlog to start watching later or
mark it as watched (or however many episodes of a show I just watched and
queue the rest for watching)"). Movie, Show, Season and Episode entries
(`mediaWatchType`) have no Start. A film or an Episode entry has
**Watched** (asks Just me / With X, beginning at With X for a film that waits in
the Together backlog or a Together list, as its circle there records it,
`MediaState.waitsWith`; records a finished viewing today, level
Watched; with a viewing planned it finishes that one). A show or season has
**Watched S1E4**, its next episode (once its list is read; today, for the
people of the viewing going, else the viewer), and **Watched all of it** (a
finished viewing today, asked who with; every aired episode is marked too,
its day not known; nothing is written when the episodes can't be
read); neither once it is done with no viewing going. The next episode's
button goes on into the next season, whose episodes are read before the last
one of a season. Any
other episode is marked where it is listed: the
Episodes section of the show's page and an unfolded show in a list
("Unfolding a show"). The last episode finishes the viewing. Company is Just
me / With X, never "I play, X watches". Words follow: Watching now, Next
viewing, Viewings, Last watched, Plan a rewatch. A **rewatch counts its own
episodes**: once a person has watched a show through, their planned or
running viewing of it is a rewatch (watched through *before* that viewing
started: one that has just reached the end is still the first), `This rewatch: N of M episodes` is the
distinct episodes watched on or after its start, and while it is going the
ticks are those (any other viewing: §3 "What a viewing counts"); marking an
episode of a planned one with a day starts it that day (with someone: §3 "A
viewing planned with someone"). Everything watched before stays. In progress groups made up only
of films and shows read in watch words: `Just me`, `With Dana`.

**Entry page.** Question: *where am I with this, what do I do next, and
where do its facts come from?*
- App bar: back, title, ⋮ (Edit · Move to Solo for what is shared (§3) · Add to / Remove from Solo · Add to /
  Remove from Together · Add to list… · Add owned copy · Wrong game?, only
  when a catalogue search is available). See §12.
- Header: cover, then the whole title wrapped when the app bar cuts it
  (rc.9, ux-principles 49), year · platforms, developers, genres (several
  values joined with " · ", ux-principles 51; at most 3 platforms, 2
  developers, 2 genres, then `+N` for the rest, ux-principles 17: rc.10
  review, the header read as the whole list and left out a platform the
  owner owns it on; Details shows them all), the first list
  as a link, `Ongoing` for a no-finish-line game.
- **Choose match** (only while the catalogue found several): candidates
  with poster, year · type (Film/Show for TMDB) · votes, and one line of
  overview, most voted first (rc.8, request 2026-12-14: "I'm not sure how
  I'm supposed to pick between the identical 2026 entries"; `matches`
  items carry `overview` and `ratings`, which rc.7 refuses with the update
  message); tap links one.
- **Link gone** (rc.8, Vex finding 2026-12-14: fills of a dead TMDB id
  were retried silently): when TMDB answers that the linked title doesn't
  exist, the TMDB source writes automatic `linkGone` = that id (rc.7
  refuses it with the update message). The entry page says `TMDB no longer
  has this title` with `Find it` (the relink search), and the entry counts
  in the Choose match view. Relinking clears it at once; a later
  successful fill removes it. Still retried on the fill schedule. Old
  path-form ids (`movie/N`, `tv/N`) are read as `movie:N` / `tv:N` (rc.7)
  and import plans and the CLI store the canonical form.
- **Your playthrough** (heading = its state: Playing now / Ongoing):
  Company (`I play, Dana watches`, `Dana plays, I watch`, `Together with
  Dana`, outside people: the same words as the Start chooser and In
  progress headings; "Company", since the editor's "Also with" is only the
  people outside the household),
  Since (start · platform), Goal, Slot, then the source-fed rows: objectives
  (`N objectives open` under the source's label; `None open` at 0), Last played, Hours,
  Watched (shows, per person); with nothing active these rows sit under
  `Played` / `Watched`. The heading's ✎ opens the playthrough editor (§12);
  tapping Last played or Hours sets a person's value. Each automatic value has `<source> ·
  automatic` under it; Last played says where it comes from (§3 Last
  played: `playthrough finished` when a finish is later than the sources). Actions: Finish, Drop, Played today (rc.8: moved here from the notes
  editor, request 2026-12-14 "Move it out"; Watched today for a film or
  show); Ongoing: Set a goal, Played today; nothing active: Start, and
  **Plan a replay** on a game the person has done (asks the company like
  Start; the plan shows as Next playthrough).
  Opened from an In progress, Ongoing or slot row, the page scrolls to that
  row's run when the game has several going.
  **Several runs going** (§3 "Runs at the same time"): one section per
  run, most recently started first, divided by a rule; each heading names
  the run's company (`Solo`, `Together with Dana`, `I play, Dana watches`;
  `· Ongoing` added for an Ongoing run) instead of Playing now,
  with no With row, so each Finish sits under the run it finishes (UX
  review 2026-12-12: two identical `Playing now` headings left only line 2
  to tell them apart). Each has its own Finish/Drop/Note/Set a goal; the
  source-fed rows (per game, not per run) appear once after them under
  `Played` / `Watched`. **+ Start another run** (text button on its own
  line after the runs, also with one run going) while some company isn't
  running yet.
- **Start** (and Start another run) asks who it's with when the household
  has anyone else: a dialog `Start <title>` listing Solo, then per other
  person `I play, <name> watches`, `Together with <name>`, `<name> plays,
  I watch` (the In progress group names) as full-height rows, and Cancel;
  companies already running are left out; one tap starts. With nobody else in the household it starts Solo
  directly. UX brief (2026-12-12): question *who am I playing this with?*,
  asked at the one moment it's decided (before this every app Start made a
  Solo run, so a Together backlog game started from the app landed in
  Solo). Left out: outside people (`with` text) and mixed companies of three
  or more (CLI), a default pick (a wrong default files the run in the wrong
  group silently). Reuses the verdict dialog pattern. Next action: the new
  run's section on the same page (Undo in the snackbar host).
- **Next playthrough** (a planned one, shown while its company isn't
  running): who, **Platform** (with why under it, muted; tap edits) and
  goal; Start (starts that plan), Remove; ✎ edits it. The playthrough
  editor's Platform says "The one you mean to use" on a plan, and **Why
  this platform** follows it (up to 4 lines, e.g. "the PC port is missing
  the DLC"). A running run with a reason shows the same Platform line under
  Since (without one the platform stays beside the start date); earlier
  playthroughs name their platform in their row. Nothing planned and
  nothing running: **Plan** beside Start (Plan a replay on a done game)
  makes the plan with the company asked like Start, so a platform can be
  kept before starting (rc.4; before, only a done game could be planned in
  the app).
- **Add-ons** `· N not decided`, **Leave off** beside the title: the offered
  add-ons with a switch each (play it with the game or not), then every other
  add-on that has an entry of its own (with a switch only when the game holds
  a decision for it, from before the catalogue stopped offering it). Line 2: `Owned on Xbox 360, PC` · year ·
  type · how far (`Finished 2012`) or, while undecided, `not decided`; someone
  else's copy says whose (`Dana's on Switch`). Titles leave out the game's name before
  a subtitle, as in lists. A tap opens the add-on's page, or, while it has
  none, its menu (also on long press): Add owned copy, Mark not decided. No
  caption. An add-on's own page links to its game under the title
  (`Add-on of …`).
  UX brief (2026-12-26, before building). Questions: *what do I have for this
  game, and where?* and *do I have this DLC, before I start?* Shown first on
  line 2 because it is what the section is opened for, whether or not the
  add-on is wanted. *I just bought one*: ⋮ → Add owned add-on, a dialog with
  the add-on's name (suggests what the catalogue lists and what is there
  already; any other name makes a new one), then the owned copy's own fields,
  with the platform filled in when the game is owned on one. Undo takes back
  the whole thing. The switch is a control of its own now: the whole row used
  to flip it, which would have made "I own this" and "I'll play this" the same
  tap (ux-principles 46). Left out: a switch on add-ons the catalogue doesn't
  offer (Start and Add to Solo are on their page), an "owned" switch (a copy
  has a platform), a count of owned add-ons, a filter. Next action: the
  add-on's page, for its copies, Start or Delete.
- **Playthrough notes** (§2; `Viewing notes` for films and shows). UX brief
  (2026-12-23, before building). Question: *where was this run, and what did I
  want to do next?* Seen without looking for it: line 3 of the run's In
  progress row (and of a Backlog row whose plan has notes; a run without its
  own shows the entry's, which says `Game notes:` when several runs are going), and in the run's own section after its facts, under
  a small label. More than six lines fold to six with `More`, line breaks
  kept, so Finish stays in reach. None yet: `Add playthrough notes` on a run
  that is going. Next playthrough shows them when it has any; an earlier one
  under its row. Tap opens the notes editor, titled with the game and the
  run's company; the playthrough editor has the same field, which is how a
  planned or earlier run gets notes. *Which field?* is answered by names, not
  by a question: the two are never both called `Notes` (request 2026-12-14,
  about a Notes button under a run that wrote the entry's: "that seems a
  little confusing"). Left out: dates, several notes per run, moving a note
  between the two, a row on a show being watched with no viewing of its own
  (nothing to attach it to). Next action: Undo, or back to the game.
- **Game notes** (`Show notes`, `Film notes`, …; rc.7: one undated field, §2 "Notes"): the text across the
  full width, formatted as Markdown ("Notes as Markdown" below); when
  empty an "Add game notes" row. Tapping a link opens it in
  the browser; tapping anywhere else opens the notes editor: the raw
  Markdown, Cancel, Save (one Undo; clearing the text empties the field).
  A link pasted into entry or list notes loses its tracking parameters
  (`utm_*`, click ids like `fbclid`/`gclid`, YouTube/Spotify `si`; rc.8,
  `lib/presentation/tracking_links.dart`); typing and text already there
  are left alone. Before rc.7 each note was a dated row with its own editor.
- **Lists**: each list with `N of M`, the same count as the list page:
  the person's first run of it (Solo before Together) when they have one,
  else the list's (`MediaState.progressFor`; the lists chooser too, and
  Next skips games that run leaves out). Tap opens it; long-press (sheet
  titled `<game> in <list>`): Leave out of / Include in <queue> run (each
  of the person's runs of that list), Save for last in <queue> run
  ("Stays in the run; Next comes to it once the rest is done") / Back in
  order in <queue> run (each run the game is in; rc.11), Don't count in
  <list> ("Stays listed; no run includes it") / Count in <list> again,
  Remove from <list>.
  UX brief (rc.11, written before building). Question: *which games in
  this run should wait until the rest is done?* Shown: one line per run
  the game is in, worded by what it does, the subtitle saying it stays
  counted. Left out: any ordering control (release order stays the list's
  own), a reason field (list notes hold the reason). Next action: the
  sheet closes, the list page shows `Last` on the row and Next moves on;
  Undo "Save <game> for last in <queue> run" / "Put <game> back in order
  in <queue> run".
  An included add-on isn't a member of the list, so its row has neither Don't
  count in … nor Remove from …, but `Don't include with <game>`, the switch on
  the game's page. Left out of the run by itself it stands under `Left out of …
  run`; left out with its game, only the game does.
- **Owned**: platform · format · store; tap edits or deletes the copy.
- **Earlier playthroughs**: finished/dropped, newest first: date · level
  · goal · verdict · hours · company; tap opens the playthrough editor. The
  goal shows when it differs from the level (rc.7: notes that described one
  playthrough, like "Heroic co-op", became its goal in the notes migration,
  so they stay visible without dates in the notes field).
- **Details**: HLTB main story (HLTB ↗) / HLTB 100%, Critic score (MC ↗), Released,
  Developer, Publisher, Genres, Platforms (several values on one line,
  joined with " · ": `Lampwick Co., Ltd. · Brightmoth Works`; request
  2026-12-19, ux-principles 51), Version; each automatic value
  `<source> · automatic`; tapping a value sets a person's own (it wins over
  every source); a person's override shows **Use automatic**. A value no
  source has (an unmatched entry, a game the critics skipped) is named on
  one `Not set` line, each name a button opening its editor (games: Last
  played, Hours, HLTB main story, HLTB 100%, Critic score, Released,
  Developer, Publisher, Genres, Platforms; shows and films: Critic score,
  Released, Genres). Every name says what it is on its own (rc.9: a bare
  `100%` read as a button).
- **Synced from**: one card per outside source feeding this entry, its
  record verbatim (name, last run / last change, description, schedule,
  notes, status). Tandemlog writes none of that text.
- Left out: IDs, rating counts, cards for the app's own sources, captions,
  a manual "Watched together" button (together comes from both people's
  watched state).
- Next action: Finish / Drop / Notes, an add-on switch, open a list, the
  link-outs.

**Notes as Markdown** (request 2026-12-12: a note that is a Markdown list
of guide links showed as raw text, every URL wrapping over ~30 lines, in the
right half of the row beside a half-width date column). Question: *what did
I write down for this game, and can I get to the guide I linked?*
- The notes: the formatted text across the row (rc.7: one field, no date
  line, no dividers). Links show their label
  (link colour, underlined); a bare URL shows as its site name
  (`myanimelist.net`; a trailing `/…` added nothing, 2026-12-12). A list item that is
  only a link opens it from the whole line, at least 40 px tall (a guide
  list is a column of targets). Lists with bullets drawn per level (dot,
  ring, square) and numbers in the same column, renumbered (`1.` `1.` `1.`
  → 1, 2, 3), a wider gap between items when any item has several lines,
  task boxes (read-only, drawn as list markers: a tick for done, a small
  hollow square for open, so they don't look like checkboxes to tap),
  headings (bold at the note's text size, `#` one step up: they head part
  of the note, not the page), fenced code (monospace on a tinted
  block; long lines scroll sideways rather than wrap, so a config line
  stays one line), quotes, emphasis, strikethrough, inline code; tables as
  one line per row, cells joined by ` · `. A single
  line break stays a line break (as in Obsidian, where the imported backlog
  notes came from); a blank line starts a new paragraph.
- Safety: only http, https and mailto links open (through the host's
  link opener, the same one the Details link-outs use); any other scheme or
  a relative link shows as plain text and a tap there opens the note. Raw
  HTML is never interpreted (shown as written). Images never load: the alt
  text, after an image icon, links to the image. Unparseable text shows as
  written.
- Left out: link previews, selecting text on the page (the editor has the
  raw text), ticking task boxes in place (edit the note), footnotes, emoji
  shortcodes.
- Reuses: the link-label rule (ux-principles 28), the entry page's heading
  and row insets, the existing note editor (unchanged).
- Next action: open a link; tap the note to edit it.
- Built on the dart-lang `markdown` parser (CommonMark plus the GitHub task
  lists, tables, strikethrough and bare-URL autolinks; review in
  [dependencies.md](dependencies.md#markdown-740--2026-12-12)) with this
  app's own small widget mapping (`lib/media/ui/media_note_markdown.dart`).
  Rejected: `flutter_markdown` (discontinued by the Flutter team in 2025);
  its community fork `flutter_markdown_plus` (adds a large general renderer
  and loads network images unless every image builder is overridden, for
  the same parser underneath); `markdown_widget`/`gpt_markdown` (bring
  highlighting, SVG, HTTP and LaTeX packages); a hand-written parser (the
  imported notes already use nested lists with fenced code inside them,
  escaped parentheses in link targets and backslash line breaks, which a
  small parser gets wrong). Rendering parses once per note text and theme;
  no idle or background work.
- UX review 2026-12-12 (widget captures, not native): fixed: link lines
  too small to hit (whole line, 40 px), wrapped code lines, notes running
  together (divider), multi-line list items blurring, long bare-URL labels,
  numbers indented past bullets. Settled 2026-12-12: a note's lines stop at
  640 px (about 75 characters) in a wide window (full width on a phone);
  every heading level inside a note is the size of the page's own section
  headings (bold, text colour), never larger; no edit hint (tapping a note
  is already what people expect to edit it).

**Settings: catalogue keys.** Question: *is the catalogue connected, and
how do I change or remove a key?* Two rows, `IGDB key` and `TMDB key`,
value `Set` or `Not set` (never the key). Not set: tap asks for the key
(IGDB: client ID and secret; TMDB: read access token), Save. Set: Replace /
Remove. The provider's credit shows under its row only while its key is
set. Writes go through one function (`writeMediaKey`), so where the value
is stored can change in one place.

## 12. Editing in the app (request, 2026-12-12)

Goal (request, 2026-12-12): check what else should be editable in the app
but isn't (notes, add-only until then, were the obvious miss); the app is
used directly, not only through the agent (2026-12-09). Rule:
whatever the format and the agent CLI let a person change about their own
media, the app lets them change too, through the same change builders
(`media_changes.dart`, one action and one Undo each). Left to the agent: bulk
imports, outside sources' records and automatic values, catalogue keys'
storage, anything a person would only do in bulk.

**UX brief (written before building).** Question: *this is wrong or
missing; how do I fix it here?* Reuses the note editor's pattern: tap the
thing to edit it, a centered dialog titled with the thing (the entry's
title), fields with the app's own labels, Delete at the left, Cancel, Save;
errors beside the field and Save disabled while one shows; Cancel writes
nothing. No new screens, no explanatory text.

Shared by every editor (UX review 2026-12-12 F5/F6/F25): the title is one
line, ellipsized, its text at most 130% (a run's editor adds the company on
a small second line); Delete (in the error colour) or a side action (Use
automatic, Played today, New slot) sits at the left edge, Cancel and Save
at the right; when they don't fit one row (large text) the left button
gets its own row above, so Delete never sits next to or over Cancel. A
two-way choice is a pair of radio rows (they wrap at any text size; a
dropdown cut its value at 200%). Radio and menu marks grow with text up to
160%; Details labels up to 140% (two lines for a long label).

- **Playthrough editor** (✎ on each running playthrough's heading and on Next playthrough;
  tap an earlier playthrough): State (Next · In progress · Ongoing ·
  Finished · Dropped), Plays and Watches (a chip per household person; one
  person is in one of them), Also with (people outside the household),
  Platform, Goal, Started, Finished/Dropped date, Level and Verdict (only
  for an ended one), Hours, Slot (the person's slots, labelled as above).
  Dates take `2015`, `2015-06` or `2015-06-21` typed, or a day picked.
  Changing a finish back to In progress clears its end date (undoing a
  finish or a drop), except for a show or season watched to its last episode,
  which stays finished (§3 "Watched out"): take back an episode instead.
  Delete removes the playthrough.
- **Entry** (⋮ Edit): Title, Type, Released (a person's date over the
  catalogue's; emptying it goes back to the catalogue's), Part of (text that
  groups neighbours in lists; until 2026-12-26 its hint wrongly said "the game
  this is DLC or an add-on of", which is `addonOf`); Delete deletes the entry
  and goes back
  (Undo restores it).
- **A person's value over a source**: tap Last played, Hours, HLTB main story,
  HLTB 100%, Critic score, Released, Developer, Publisher, Genres or Platforms;
  Save sets the manual value, Use automatic (or emptying it) removes it.
  Developer, Publisher, Genres and Platforms hold several values: each is
  a chip of its own (the shared tag input), removable on its own and kept
  in order; typing offers the values the library already has, most used
  first (Platforms adds the platform picker's names); Enter or Save adds
  the typed name as one value, commas and all (`Lampwick Co., Ltd.`), and
  the arrow keys or a tap pick a suggestion (rc.9; rc.8 split one
  comma-separated text).
  Last played still shows the latest of the sources, the person's date and
  their playthroughs (§3), so a person's date only moves it later. Its
  editor says so before saving, naming the latest date without the person's
  own: under the field `<source> shows Sep 25. Only a later date changes
  it.` (or `A playthrough finished May 10.`, `A playthrough was dropped …`,
  `A playthrough started …` when that is later), and an earlier date is an
  error (`… An earlier date wouldn't change Last played.`) with Save off;
  before 2026-12-12 it saved and the page showed no change. Use automatic
  is offered whenever a source or playthrough has a date to go back to. Episode counts and watched
  episodes are not offered: they come from their sources (decided
  2026-12-10: no manual watch entry).
- **Queues from the entry**: ⋮ Add to Solo / Add to Together puts it at the
  top; for a game already done there (Solo: finished by the person;
  Together: by each of the queue's people) that row would stay hidden, so
  the row counts from today (§3 "Queues"; rc.12, no planned playthrough is
  written). `media queue add`, Add's "In your media" and a
  catalogue result that names an entry already there (and Owned's Add to
  <queue> backlog) do the same. ⋮ Remove from
  <queue>; the Backlog row's long-press has Remove from <queue> too.
- **Lists from the entry**: ⋮ Add to list… (search; first item New list…),
  long-press a list: Don't count in / Count in <list> again, Remove from
  <list> (and each run, above).
- **Owned copies**: ⋮ Add owned copy; tap a copy to edit or delete it
  (Platform, Format physical/digital/unknown, Store, Owner: §13 "Whose
  copy").
- **Lists**: New list (lists chooser +, Add to list… → New list…), Edit
  list: name, kind, notes, **Shared by** (a chip per household person; two
  or more make it a shared list; "Pick two or more to share it"; New list
  starts with the person creating it picked), Add to a queue as a run,
  Delete list (list page ⋮).
- **Runs**: Edit run (list page ⋮ while the run is shown, Backlog run row
  long-press): Goal, Games (The list's games, "Games added later join ·
  N left out" / Only games I pick, "Games added later stay out"), Delete
  run (the run and its row; the list stays, Undo "Delete <list> run (list
  kept)"), and **Start over from** (rc.12): a day, typed or picked; the run
  counts only plays on or after it, and empty counts every play again. A game in or out of a run: the entry page's Lists row
  long-press, or a `Left out of <queue> run` row on the list page. The
  Backlog run row's sheet is titled `<list> · <queue> run`; its Remove is
  "Delete run · <list> stays", and it has no Saved for watching (a game's).
- **Plan a replay** (entry page, a done game with nothing planned; **Plan**
  on a game not done yet): the company asked like Start; `media plan` does
  the same, and takes `--platform` / `--platform-reason`. It holds the
  next playthrough's details and changes no run's count (rc.12); the
  game's own backlog row in the queue that fits the company, when hidden
  as done, waits again from today (same action).
- **Which plays a run counts** (rc.12, §3 "Counting from a date"). UX
  brief: the question is "does this run still wait for this game?". The
  answer is the member's mark on the list page (✓ done, ↻ done before and
  waited for again, with Next beside it when it is next; a shared list's
  person marks count from the run's day too); the controls sit where the run's other member choices
  are (right-click or the menu key on a member of the list page while the
  run is shown, where a long press drags the row; long-press the entry
  page's Lists row, one item per run it is in), and only
  the one that changes something is offered (principle 24), so a run has at most one item per member: **Replay in
  <queue> run** ("Not done until finished again") on a member the run
  counts done, a finished replay too;
  **Count earlier play in <queue> run** ("Done without
  playing it again") on a ↻ member of a run that started over (films and shows say
  watch and Rewatch); **Don't replay in
  <queue> run** ("Done by the earlier play") or **Replay with the <queue>
  run** to take either back. Left out: a per-member date picker (the CLI's
  `--replay ENTRY=DAY` covers a back-dated one) and any wording on backlog
  rows beyond the count. CLI: `media run edit --since DAY|today|none
  --replay ENTRY[=DAY] --count-earlier ENTRY --as-run ENTRY`; `media run`
  output carries `since`, `replay[]`, `countEarlier[]` and `toReplay`.
- **Counts for** (⋮ Edit, only on a game the catalogue says is a remake):
  "Finishing it counts for <original> (<year>)" (the year tells it from a
  remake of the same name); off removes the choice.
- **Add-on back to not decided**: long-press a decided add-on → Mark not
  decided.
- **Slots** (Filter → Edit slots…, or long-press an open slot's row): New slot,
  then name and "When empty, suggest" (Next game of a series / A game
  planned for this slot, as radio rows); Delete; drag a slot's handle to
  reorder.
  UX brief for the series (rc.11; one series row since 2026-12-22). Question:
  *which series does this slot keep me going in?* The series is the second
  line of its radio row, `Choose a series…` until picked. Picking that row opens the
  searchable picker of Series lists (by name) right away; tapping the line
  opens it again. Save stays disabled until a series is picked. A slot whose
  name is empty, still the old generic `Series`, or the name of the series it
  followed until now, takes the series's name. Left out:
  lists of other kinds (only a Series list has release order to follow), the
  run's details, a series slot for no series in particular. Next action:
  Save; the open slot's row reads `Empty <slot> slot`, `Next: <game>`.
  `media slot edit` is the CLI's.
- **Values no source has**: one `Not set` line at the end of Details names
  them all, each name a button that opens the same editor as a filled
  line (UX review 2026-12-12 F22: a `—` line per value was a wall of
  dashes on unmatched entries and broke "lines that don't apply
  disappear"; every empty value stays settable, with no special case for
  values a source already gave). Last played with no source or person date
  shows the latest playthrough's end (or start), `playthrough finished`
  etc. (§3), and isn't listed as not set. The value editor is titled with the entry, the
  field carries the value's name (`Critic score`, `/ 100`).
- Left out (deliberately): editing a source record or an automatic value
  directly, the catalogue's matches/versions/add-on offers (they have their
  own pickers), setting values.

**Inventory (2026-12-12).** What a person can change and where. Every
row the format or CLI lets a person change about their own media is in the
app now; the "no" rows are by design.

| Thing | App | Notes |
|---|---|---|
| Playthrough: start, finish (verdict), drop, set a goal | yes | |
| Playthrough: every field, state, delete | yes (12-12) | editor |
| Planned (next) playthrough: create | yes (rc.3; any game rc.4) | Plan / Plan a replay |
| Run: start over from a day; member replay / count earlier play | yes (rc.12) | Edit run "Start over from"; member long-press |
| Platform meant to be used, and why | yes (rc.4) | playthrough editor; Next playthrough's Platform line |
| Notes: the entry's, a list's, a playthrough's | yes (12-12; one undated merging field each, rc.7; playthroughs 12-23) | Markdown |
| Entry title, type, released, part of, delete | yes (12-12) | |
| Manual values over sources | yes (12-12) | empty values too (rc.3) |
| Watched episodes per person | no, by design | decided 12-10 |
| Version pick, Choose match, Wrong game? | yes | |
| "Counts for" (a remake counts for its original) | yes (rc.3) | Edit, remakes only |
| Add-on decisions, back to not decided | yes (undecided: rc.3) | |
| Owned copies | yes (12-12) | Owner: rc.6 |
| Queue rows: add, move, other queue, saved, remove | yes (12-12) | |
| Lists: create, rename, kind, notes, owners, delete, members, order | yes (notes, owners: rc.3) | |
| Runs: create, goal, scope, per-member include, delete | yes (goal, scope, members: rc.3) | |
| Slots: assign, create, rename, kind, order, delete | yes (create…delete: rc.3) | CLI `media slot edit` added |
| Source records, automatic values | no, by design | outside sources write them |
| Catalogue keys | yes | |
| Import | no, by design | agent, planned commit |

## 13. Platforms from IGDB, ownership from sources, Owned, unplanned (request, 2026-12-12; rc.5)

Request (12-12): "I hadn't really intended for the platform to be a freeform
text field. Can we pull a list of platforms from IGDB or something? … I
know in this particular case [a plan 'on Console'], we'd need to pick the
particular console, and that's fine." "I noticed that [a game] is 'Not
owned'? It's in my Steam library. Where are you getting ownership data?
Also, I own games that I've never played and probably aren't in my backlog;
is there somewhere to store that?" Reviewed design and review: the rc.5
design notes (r2) in the private trial records.

**Platform from a list.** Goal: a platform is a specific one from IGDB's
list, the same in the app, the CLI and imports; one IGDB lacks still works.
- Format: optional `platformIgdb` (IGDB platform id, decimal text, at most
  10 digits) beside `platform` on a playthrough and an owned copy (also in
  the import plan). `platform` stays the name shown (IGDB's name when
  picked). It is accepted only in the same object as a non-empty
  `platform`; written only when the platform was picked from the list.
  Older r2 installs (rc.1–rc.4 test builds) refuse a record carrying it by
  their closed key set, with the update message (§2); revision stays 2.
- **The pair is atomic**: the projection honours `platformIgdb` only when
  the operation that wrote the winning `platform` also wrote it. A typed
  name after a picked one, a concurrent edit on another device, or an Undo
  can never leave a name beside another platform's id (tests in
  `test/media_platforms_owned_test.dart`). Writers send the id with the
  name; a typed name carries no id key, so records without ids stay byte
  for byte what rc.4 wrote.
- No reason without a platform: `platformReason` needs a platform (the CLI
  and the importer refuse one alone); clearing the platform clears it; the
  editor shows "Why this platform" only while a platform is chosen. Data
  from before with a reason and no platform shows `Platform  Not set`
  (muted) with the reason under it.
- The list is bundled: `lib/media/media_platform_data.dart` (IGDB
  `/platforms`, 220 rows, snapshot 2026-12-12), regenerated by
  `tool/media/igdb_platforms.py` in a release. It works offline and with no
  key; platforms change a few times a year. `MediaPlatforms` (pure Dart)
  looks up by id, by name, short label, abbreviation, alternative name,
  either half of a name IGDB joins with "/" (`Genesis` or `Mega Drive` for
  "Sega Mega Drive/Genesis": each part, with or without a maker, a first word
  that begins several platform names; only when every part has a letter, so
  "Commodore Plus/4" stays one name) or a checked-in alias (`DS`,
  `GameCube`, `Windows`), and searches.
- **Short labels** for rows come from the checked-in list (`PC`, `PS3`,
  `GameCube`, `DS`, `Xbox 360`, `Switch`, `GB`, `GBC`, `Wii U`, `Switch 2`,
  `FDS` …), checked against every platform in the household's data; IGDB's
  abbreviation (`NGC`, `NDS`, `X360`) only as a fallback. Entry page and
  editors show the name; rows (Backlog `on …`, Since, earlier playthroughs,
  Owned lines, the entry header's catalogue platforms) the short label; a
  typed platform as typed.

UX brief, **Platform chooser** (playthrough editor and owned-copy dialog;
the Platform field shows the name and opens it). Question: *which platform,
exactly?* Full screen, titled `Platform · <game>`; a search field on top;
then **None**, **<game>'s platforms** (the entry's catalogue platforms that
IGDB's list knows, in its order), **Used in your media** (platforms on the
household's playthroughs and copies, most used first; typed ones too), and
**All platforms** (A–Z; grouped by IGDB's platform type the 220 rows read
as unordered, since the types aren't shown). The game's platforms are not
repeated under Used in your media.
Each row is a radio row: the name, and the short label muted after it when
it differs (`PlayStation 3  PS3`); the current value is marked. The search
filters every section (name, short label, abbreviation, alternative names).
When it matches no platform exactly, the last row is `Use "<typed>"` (Not
in IGDB's list): stored as text with no id. Picking closes the chooser.
Reuses the radio rows of ux-principles 39/41. Left out: families and
generations, icons, a separate "recent" list. Next action: back in the
editor, Save.

**Ownership from sources.** Goal: games in a person's Steam library show as owned
without manual entry; matching never guesses and never makes a duplicate;
nothing a person entered changes.
- Format: automatic-only layer field `owned`, 1–20 copies
  `{platform, platformIgdb?, format, via?, person?}` per source (e.g.
  `steam`); `person` (a person ID, optional) is whose account the copy is.
  Layer rules: each source owns its value; null removes it; `replace`
  relinks. It is the third layer exception (§3): a union across sources,
  never newest-wins, no manual value, no Use automatic.
- Reading: `MediaEntry.ownedCopies` = people's copies, then the sources'
  copies a person's copy doesn't already stand for (same platform: the same
  IGDB id, else the same name; format the same or unknown; store empty or
  the same): one copy, the person's line, with the source's store appended
  muted (`PC · digital · Steam`). `owns` (Not owned filter) = any copy.
  **`personal` counts only people's copies** (one definition, used by the
  projection and the catalogue snapshot), so a copy Steam reports doesn't
  unhide catalogue-filled list members or change a run's `N of M` or Next.
- Entry page **Owned**: each copy `platform · format · store`; a source's
  copy is `platform · format` with `<source> · automatic` under it (the
  store isn't repeated) and opens nothing; people's
  copies open their editor; ⋮ Add owned copy stays for people's own.
  "Synced from" shows the source's record.
- Sources write it with `media auto --set owned=…` / `--clear owned`
  (agent-interface.md). Which source, how it reads ownership and when it
  clears are the sync's (Steam: the owned list Steam reports; the app names
  no source). The sync creates entries for owned games with none through
  `media auto create` (below), never by title.

**Whose copy (rc.6).** Request 2026-12-13: Owned, unplanned listed copies
no one had said were whose (shared by the household), so one person's
games showed in the other's view ("[they don't] own most of those"); only
source copies could have an owner, and those can't be edited in the app.
Goal: any copy a person entered can belong to one person and stays
editable; source copies (Steam) stay the sync's.
- Format: `owned.edit` and an import's `owned[]` item take an optional
  `person` (a person ID; null or absent = shared), the same meaning as a
  source copy's `person`. Optional and written only when set, as
  `platformReason` (§2): earlier copies and plans read and import exactly
  as before; an install from before rc.6 refuses a record carrying it by
  its closed key set, with the update message. No revision change.
- Reading: `MediaOwned.person` for both kinds; `ownsFor(P)` counts a copy
  whose `person` is P or unset. A person's copy stands for a source's copy
  (one line, §13 above) only when their people don't differ (one person's
  copy never absorbs another person's Steam account). `owns` and
  `personal` are unchanged (any copy; any person's copy).
- New copies (app Add owned copy, CLI `media owned` without `--owner` /
  `--shared`) are the adding person's: the device's person in the app, the
  profile's person in the CLI (shared when the profile opens as no one).

UX brief, **Owner** (owned-copy dialog and Owned line). Question: *whose
copy is this?* The dialog gets one more field under Store: `Owner`, radio
rows (ux-principles 41) for the device's person first, then the other
household people, then `Shared`; a new copy starts on the device's person.
Shown only when the household has two or more people. The entry page's
Owned line ends with whose it is only when it is someone else's
(`PS3 · physical · Dana's`); the viewer's own and shared copies add
nothing (most copies are the viewer's or shared, so a name on every line
would repeat). Source copies (`Steam · automatic`) follow the same line
rule and stay uneditable. Left out: an owner filter, bulk reassign (the
agent CLI does bulk), per-person counts. Next action: Save; Undo
reverses it.

**The only platform** (UX brief, request 2026-12-23: "I imagine a lot of those
games are only on a single platform. Does that not set automatically?").
Question: *what do I play this on?*, for a game where there is nothing to
choose. Goal: nobody picks a platform that isn't a choice, and a wrong one is
never stated.
- `MediaState.onlyPlatform`: the catalogue lists exactly one platform, and
  nothing says there is another version. IGDB files ports, remasters and
  remakes as games of their own (a game's Wii port lists only the Wii), so a
  game that is one, or has one (its versions, or another entry that remakes
  it), is a choice. Editions of the same game are not, unless one is out on
  another platform. Nor is it the only one when someone's copy or playthrough
  is on another platform: the catalogue missed that release.
- **Worked out, never stored**, so a later port just makes it a choice. The
  Backlog row (`on PS3`), the entry page's planned and running playthroughs
  and the agent's `onlyPlatform` show it where no platform is recorded; past
  playthroughs show only what was recorded.
- **Start records it** with the playthrough, as if picked; Finish and Drop do
  for a run that was going without one, so it doesn't vanish from the past. A
  planned or given platform always wins; the playthrough's editor changes it.
- **A suggestion, not a record:** when the platform is a choice, but all copies
  the person has are for one platform and there is no other version
  (`MediaState.copyPlatform`), only the editor offers that one. Start doesn't
  record it: people plan games on another platform than their copy.
- The editor's Platform field shows either one dimmed, with why under it (`The
  only one it came out on`, `Where you own it`) and a button that picks it
  (ux-principles 37); saving something else doesn't record it.
Left out: a mark on the row that the platform is worked out (it reads the same
and means the same), a question at Start, filling in past playthroughs.

**Owned, unplanned.** Goal (request): owned games with no plan get a place:
in no backlog or queue, changing no view's order, findable, one action
puts one on a backlog.
- Entries for owned games with none: `media auto create --igdb <id>` creates
  the entry the way catalogue fill does (automatic, no Undo, collapsed in
  Activity), keyed `catalog:igdb:<id>` so a later fill or Add converges on
  it, with the source's `owned` (and `ids.<source>`). A derived entry that
  a person deleted is never recreated: **Delete is how a game leaves the
  view.** `media catalog resolve` gives the original game by the app's own
  version rule (a remaster, port or edition counts for its original) and
  whether the type is never shown, so the sync doesn't create a duplicate
  beside a finished original or an entry for a bundle.
- Which games, for person P: an entry with a copy P owns (a copy, a
  person's or a source's, counts when its `person` is P or unset: shared
  by the household), that P hasn't done or dropped, with no running or planned
  playthrough involving P, no row (shown or hidden) in P's Solo queue or the
  Together queue P is in, not counted by one of P's runs, not an add-on,
  not a never-shown type. So one person's view doesn't list another's
  Steam library; Not owned (the filter) stays household-wide.

UX brief, **Owned, unplanned** view (6th view in the Filter menu, after
Ongoing, with its count; named so the Search hint, which is the view's name,
fits one line at 384 dp and 200% text: "Owned, not planned" was cut there;
the CLI read is `media owned-unplanned`, the same words). Question: *what do I own that isn't on any of my
plans?* Rows A–Z by title, ignoring a leading "The". Line 2 in the Backlog
row's order: `2019 · played Mar 2024 · 3 h · HLTB 12 h · MC 80` (only
values that exist; no platform: on most rows it would say `PC`).
Unreleased rows are dimmed as in Backlog. Games | Shows & movies and the
Unreleased and Choose match filters apply; Not owned and Saved for watching
are not offered here (a checked one stays checked for the other views but
is neither shown nor applied). Search filters the rows; its hint is the
view's name. Tap opens the entry page. **Long-press → Add to Solo backlog /
Add to Together backlog**: one action, Undo; the row leaves the view and is
at the top of that queue (the same as the entry page ⋮). Empty state:
`Nothing owned without a plan`. Left out: grouping by platform or store,
counts per store, bulk add, sort options.

**Add** finds these games under **In your media** (it searches every
entry): an own match in none of the person's queues gets an **Add** button
(one tap puts it at the top of the queue Add targets), and its state word is
`Owned` when it is in this view (`In progress`, `Finished` as before).
Catalogue results still leave out games that already have an entry.

**Left as-is, open questions**: Xbox ownership (the played-games source lists Game
Pass titles, not ownership); per-store grouping.
