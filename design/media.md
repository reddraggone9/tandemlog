# Media tracker

Status: **core and UI on branch `vex/media-tracker` (unreleased)**: format, projection, store, import, agent CLI/MCP, fixtures, tests. The
Media section UI (Slots, Lists, All, entry editor) is a separate step with its
own UX brief and review (AGENTS.md). Nothing here is released; the format is
frozen as v1 only when the release that carries it is accepted.

## 1. Goal (Lee, 2026-12-09)

A list in Tandemlog to "play entire series of video games and keep track of
which ones I have and haven't played and beaten", as "a media backlog or a
media tracker rather than a game tracker that also happens to have media". It
replaces Grouvee and an old Pokémon checklist. Lee uses it directly; Vex reads
it through `tandemlog-cli` for picks when he asks.

Agreed requirements (Lee's spec walk-through, 2026-12-09): statuses Backlog /
In progress / Parked (with reason) / Finished / Dropped; playthrough history
with dates, completion level and notes, several per entry; ordered Series
lists (release order) and Developer lists with exclusions, where any entry can
be pulled out and stays in its lists through every status; ownership
(platform, physical/digital, several); metadata (genre, developer, publisher,
release date, platforms; IGDB for games, TheTVDB for shows) filled
automatically; HowLongToBeat main/100% and an OpenCritic score for games; a
Credits/100% target set automatically and overridable by Lee; per-entry notes
including on unreleased entries; a Slots view showing each rotation slot's
games and, for an empty slot, the app's own model-free next candidate, with no
warnings; a finish verdict of Loved it / Glad I played it / Wish I'd spent the
time elsewhere instead of star ratings; Grouvee and his Obsidian backlog note
imported. The rest of this document is method and can change.

## 2. Format (module `media`)

A third module beside `tasks` and `food`, in the existing unified action
([schema.md](schema.md)): each Media operation is a `tandemlog.operation`
v1 envelope with `module: "media"`, carried by a new effect kind `media` in
the same v5 action. Same per-writer chain, logical sequence, frontier,
admission, size limits and provenance; one user action is one record and one
Undo. No manifest change, epoch or conversion (the Food-products path).

**Older installs fail closed.** A release before Media does not know the
`media` effect kind; its decoder raises "Unknown app event media. Update the
app; history was preserved." and the unified admission stops Tasks and Food
at the last good state without writing. `test/media_old_reader_test.dart`
runs the published stable 2026.12.0 `lib/` (f4be8389) in its own process
against an app Add and an import action: refused whole, own and peer, running
and on reopen, every byte kept. Within Media every family is required
revision 1 and every value object has a closed key set, so a later Media
revision or field also stops a Media-aware install with the update message.
So does any value outside what the install knows (a choice, bound or date
shape): the record passed its content hash, so it was written on purpose by
a later app, and only a hash or chain failure reads as damage.
**Revision rule:** a new choice (status, type, level, verdict, ended, list
kind, owned format, slot candidates), a wider bound or a new date shape is
revision 2 of every family that can carry it, as Tasks did
(`current_operation.dart`), so installs that predate it refuse it by
revision rather than by value.

Families (`subject` is the entry, list or slot ID; the space for Undo):

| Family | Value |
|---|---|
| `entry.import` | one complete entry: `values` (type, title, partOf, status, parkedReason, who, added), `manual`, `auto`, `slots` (manual on/off overrides), `autoSlots`, `owned[]`, `notes[]`, `playthroughs[]` |
| `entry.edit` | manual layer and base fields, fieldwise: `values`, `manual`, `useAuto` (fields whose manual value is removed), `slots` (slot → true/false, or null to remove the override); the first edit creates an entry |
| `entry.auto` | automatic layer only: `auto`, `autoSlots` (the whole automatic slot set) |
| `entry.status` | `status`, `parkedReason` and at most one playthrough change, in one effect |
| `playthrough.edit`, `note.edit`, `owned.edit` | one item `{id, …fields, deleted?}` |
| `list.edit` | `values` (name, kind, notes, position, deleted) and `members[]` `{entry, in?, excluded?, manualPosition?}` |
| `slot.edit` | `values` (name, position, candidates `tags`/`series`, deleted) |
| `media.undo` | `retracts: writer:sequence` |

Layer fields: `target` (Credits / 100% / null), `released` (YYYY, YYYY-MM or
YYYY-MM-DD), `genres`, `developers`, `publishers`, `platforms` (text lists),
`hltbMainMinutes`, `hltb100Minutes` (whole minutes; canonical JSON has no
fractions), `opencritic` (0–100), `ids` (igdb, giantbomb, hltb, opencritic,
tvdb, tmdb; merged per source). Playthrough: started, finished, level
(Credits, Credits + extras, 100%, Watched, Read, unknown), verdict, ended
(finished, dropped, unfinished, open), minutes, platform; started and
finished are YYYY, YYYY-MM or YYYY-MM-DD ("beat it in 2015"). Bounds: title
500 characters, other text 200, notes and list notes 20,000; 1,000 items per
imported collection, 10,000 members per list operation, 1 MiB per
operation. **Soft limits** (checked by this app before it appends, not by
readers, so a peer or later app can exceed them and the history still
reads): at most 200,000 entries, 10,000 lists and 100 slots per space; the
playthroughs, notes and owned copies of an entry and the members of a list
grow one operation at a time with no total cap (the 1 MiB operation and
the writer's history budget bound them in practice).

Derived IDs are UUIDv5 under the fixed namespace
`8f3c2d1e-6a4b-4c7d-9e2f-1b5a7c3d9e40` of `tandemlog:<kind>:v1\n<key>`
(`media-entry`, `media-list`, `media-slot`, `media-import`; child items
`media-note`/`media-playthrough`/`media-owned` of `<entryKey>\n<childKey>`).

Frozen synthetic bytes for every family, their projection and one complete
action are in `test/fixtures/media/` (README there; never regenerated).

## 3. Projection and merge rules

`lib/media/media_state.dart`, pure and rebuildable; no private tables.

- **Field writes, last writer wins.** Every operation writes fields of exactly
  one subject; canonical order (clock, writer, sequence) decides. Collections
  (playthroughs, notes, owned copies, list members, slot overrides) are sets
  of individually identified items, so concurrent adds survive.
- **Undo** retracts every write of its operation; each field falls back to its
  previous write. Undo of an Undo is never written and would be ignored.
- **An entry exists** while a non-retracted `entry.import`, or an
  `entry.edit` whose `values` set the title (app Add, rename), is among its
  writes. Undo of its creation removes it even when someone else wrote to it
  since (enrichment, a note): no "Untitled" ghost in All, lists or slot
  suggestions, and an import with its key writes it afresh.
- **Layers.** Display = manual value if present, else automatic. "Set to
  empty" is a manual value; "Use automatic" removes it. Nothing in the
  automatic layer can change a manual value. Shown slot tags = automatic set,
  minus manual off, plus manual on.
- **Lists.** Series and Developer lists sort by the displayed release date
  (a year sorts before its months; unknown dates last), ties by
  `manualPosition`, then first appearance; Other lists by `manualPosition`.
  Excluded members form a group at the end. **Next** = the next unplayed
  entry (Lee's spec): the first non-excluded member whose status is Backlog,
  that is not a replay, and that is released (a known future date holds it;
  an unknown date counts as released). In progress, Parked, Finished and
  Dropped members and replays are never Next. "7 of 19" counts **done**
  members: Finished or replay. Lists are ordered by `position` (priority).
  A member added back (`in: true`) is written with `excluded: false`.
- **Replay** = a Backlog entry with a finished playthrough: played, waiting
  to be played again. It sorts and filters as Backlog.
- **Dates of differing precision** (releases, playthroughs) sort a year
  before its months and a month before its days. Playthroughs sort oldest
  first by start, else finish.
- **Notes** show newest date first, undated last; notes of the same day by
  first write in canonical order, newest first (never by random ID).
- **Slots.** An entry fills a slot when it is In progress and its shown tags
  include the slot. For an empty slot only: a `series` slot suggests the Next
  of the highest-priority Series list that has one; a `tags` slot suggests the
  first list Next (by list priority) tagged with the slot, else the
  oldest-`added` Backlog entry tagged with it, else nothing.
- **Status commands** write status and the playthrough change together: Start
  opens one (unless one is already open, as after Park), Finish/Drop close the
  open one (or record a dated one), Back to backlog closes an open one as
  `unfinished`. When more than one is open (after an Undo or concurrent
  edits), Finish, Drop and Back to backlog also close the others as
  `unfinished` with `playthrough.edit` in the same action. **Repair rule (projection only, writes nothing):** after
  concurrent status edits, an open playthrough on an entry that is not In
  progress/Parked displays as `unfinished` with no end date, and an In
  progress entry with no open playthrough displays one with unknown start; the
  next status command writes real values.
- **Incremental.** A new operation that is the newest of its subject is
  applied in place; an Undo or an earlier peer clock replays only that
  subject. Entries and lists that depend on a changed subject are rebuilt;
  slots and the list index are derived anew. A randomized test pins equality
  with a whole fold; if a staged admission never published, the next update
  starts over.

## 4. Store and session

`MediaStore` (`lib/media/media_store.dart`) is opened by `WorkspaceSession`
after Food and attaches its projection stage to `UnifiedHistory`, so Media
publishes with Task and Food admission. Writes go through
`apply(plan)`: the plan runs on the freshly admitted state inside the profile
queue, `canCommit` is checked inside the append, an empty plan writes nothing.
`undo(records)` writes one `media.undo` per operation of an action (one Undo).
Change builders (`media_changes.dart`) write only fields that differ.
Media effects are never mixed with Task or Food effects in one action. The
history store keeps typed Media fields like Task/Food, so a warm start does
not re-hash them.

## 5. Import plan

`tandemlog.media-import-plan` version 1 (format agreed with the generator in
Vex's build log; `lib/media/media_import.dart`):
`{format, version, sources:[{kind,path,sha256}], actions:[{label, entries,
lists, slots, edits}]}`. Each plan action is **one** Tandemlog action and one
Undo, with provenance `media.import` (namespace UUIDv5 of plan hash and
action index, plan hash = SHA-256 of the plan bytes, source hash = SHA-256 of
the canonical sources). Readers admit every Media family but `media.undo`
under that provenance, so a later import (notes, playthroughs, owned copies,
enrichment) needs no format change. One `entry.import` effect per imported entry; edits
to an entry imported in the same action merge into that effect. Entries,
lists and slots already present are skipped and edits write only real
changes, so a retried or regenerated plan writes nothing; the plan's shape is
still checked in full. Plan hours become whole minutes; numeric source IDs
become text; `"id:<uuid>"` keys name existing items; an edit may carry
`manual` (incl. `slots`), `status`, `parkedReason`, `who` and `date`; a slot
may carry `candidates` (default `series` for a slot named Series, else
`tags`). A status edit on an existing entry is the app's status command,
dated with the edit's `date` (YYYY, YYYY-MM or YYYY-MM-DD; null = unknown),
else the import's local day; a playthrough it opens has an ID of the plan
hash, action index and status, so a later plan never writes into an earlier
plan's playthrough. A same-action edit merges into the entry's import
effect, source IDs per source. Plan keys have no control characters (they
are joined with newlines into child identities).

## 6. Agent interface

See [agent-interface.md](agent-interface.md#media). Reads: `media slots`,
`media lists`, `media list`, `media show`, `media search`. Writes: `media
add`, `edit`, `status`, `note add`/`note edit`, `playthrough edit`, `owned`,
`list add`/`list edit`/`list member`, `slot add`, `auto` (enrichment),
`import` (planned), `undo`.

## 7. Performance

Media adds no idle or background work. Status changes and Undo refold only
what they touch (§3). Coverage: [performance-gate.md](performance-gate.md#media-coverage-added-2026-12-09).

## 8. UI: UX brief (written before building, 2026-12-09)

Section **Media** beside Tasks and Food: the toolbar section menu, an Android
launcher shortcut, and the remembered section (`media`). It reuses Food's
pieces: `TaskToolbar` (section menu, Add, Undo, Filter, identity), the Filter
menu as the view chooser, the Search field above the rows, `ListRowSurface`
rows with sticky group headings, `EditorSurface` (a side pane from 900 px, a
centered dialog below) and a session Undo stack of 50 actions. Every change
is one action and one Undo; there is no Save button because each control
writes when used (a title or note is written when its dialog's button is
pressed).

**Toolbar.** Media ▾ · Add · Undo · Filter ▾ · person. Filter lists the views
(Slots, Lists, All; Slots only when the workspace has slots) and, in All,
More filters… (who, type, status). A badge on Filter only when a filter
narrows All.

**Slots** (default when slots exist). Question: *what am I playing in each
slot, and what's next for an empty one?* One sticky heading per slot in slot
order; under it that slot's In progress entries as entry rows. An empty slot
shows one dimmed row: `Open · next: Twilight Princess`, its list's name as
line 2 when the suggestion came from a list, and a Start button; with no
candidate the row is just `Open`. An over-full slot lists everything, no
badge. Last group: **Other in progress** (In progress entries in no slot),
only when there are any. Left out: Parked, counts, warnings, hints.
Next action: open an entry (tap), Start the suggestion.

**Lists.** Question: *which series am I working through, how far along, what's
next?* One row per list in priority order: line 1 the name; line 2
`7 of 19 · Next: Twilight Princess` (Next omitted when there is
none; the count is done members, Finished or replay). Tap opens the list. Reorder by dragging the handle (one Undo). Left
out: kind (the name says it), member previews.

**List.** Question: *what's in this series, in order, and where am I?* A back
row with the list name heads the rows (one line: ← name · `7 of 19`); a
Notes row under it when the list has notes (opens them). Members in list order
as entry rows with a status mark; the Next row says `Next` and is scrolled
into view on open. Consecutive members with the same part-of collapse into
one group row (`Pokémon Red`, `12 of 151 · Next: Pikachu`) that expands in
place; the group holding Next starts open with its group row pinned above its
members. The list opens with Next two rows from the top, whole rows only.
Excluded members are a group at the end under an `Excluded` heading.
Next action: open an entry, Start the Next.

**All.** Question: *what do I have, by status?* Every entry matching the
filters, grouped In progress, Parked, Backlog, Finished, Dropped (heading with
count; empty groups hidden). Backlog by `added`, oldest first (as slot
candidates use); Finished by finish date, newest first; others by title.
Search works from every view and shows matches grouped the same way, ending
with `Add "query"` when no title matches exactly.

**Entry row** (two lines at most). Line 1: title, then a status mark only
where rows aren't already grouped by status (List view): an icon with a
spoken label (In progress, Parked, Finished, Dropped; Backlog has none), or
`Next`. Line 2 only values that exist, in this order: part of (outside its
group) · year · owned platforms · `HLTB 28 h / 52 h` · `OC 87` · `Target 100%` (only that target: Credits is the usual one and
would repeat on almost every row). Left out: who, genres, developer (in the
editor).

**Entry editor** (pane or dialog; the title is its heading; tap it to rename;
Close beside it). Row titles and details are one line each, ellipsized; row
icons grow with the text size.
In order: status line (`In progress since 2026-11-02`, or the parked reason)
with only the status actions that apply; Type; Who; Target; Slots (chips,
the shown tags; tapping one overrides, tapping back returns to automatic);
Lists (chips; tap opens the list; Add to list…); Owned (chips; Add copy…);
Released; Notes (newest first; Add note); Playthroughs
(`2023-02 → 2023-04 · 100% · 31 h · Loved it`; tap to edit); Details
(developers, publishers, genres, platforms, HLTB, OpenCritic, links by site
name). An automatic value looks like any value; a person's override of an
automatic value shows **Use automatic** beside it. Delete is at the end.

**Status actions.** Backlog: Start, Finish, Drop. In progress: Park, Finish,
Drop, Back to backlog. Parked: Resume (Start), Finish, Drop, Back to backlog.
Finished/Dropped: Start again, Back to backlog. Start, Drop and Back to
backlog act at once (Undo reverses); Park asks for an optional reason; Finish
asks for the date (today; a year or month also works), level (the target, else Credits/Watched/Read) and
an optional verdict and hours.

**Add.** Add (or `Add "query"` from Search) asks for a title, type Game by
default, and opens the new entry's editor. Details fill in later from Vex's
enrichment job; no catalog picker in v1.

**Not in v1:** list create/rename/delete and membership reordering in the app
(the CLI does it; Add to list and Exclude are in the editor), slot
add/rename, selection and bulk edit, a parts editor.

## 9. Not yet

Enrichment job (IGDB, HowLongToBeat, OpenCritic) on Vex's side; Pokémon
checklist and parts UI; list fills from IGDB.
