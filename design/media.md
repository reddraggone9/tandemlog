# Media tracker

Status: **core implemented on branch `vex/media-tracker` (unreleased; no UI
yet)**: format, projection, store, import, agent CLI/MCP, fixtures, tests. The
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
(finished, dropped, unfinished, open), minutes, platform. Bounds: title 500
characters, other text 200, notes and list notes 20,000; at most 200,000
entries, 10,000 lists and 100 slots per space (checked before append), 1,000
items per imported collection, 10,000 members per list operation, 1 MiB per
operation.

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
- **Layers.** Display = manual value if present, else automatic. "Set to
  empty" is a manual value; "Use automatic" removes it. Nothing in the
  automatic layer can change a manual value. Shown slot tags = automatic set,
  minus manual off, plus manual on.
- **Lists.** Series and Developer lists sort by the displayed release date
  (a year sorts before its months; unknown dates last), ties by
  `manualPosition`, then first appearance; Other lists by `manualPosition`.
  Excluded members form a group at the end. **Next** = the first non-excluded
  member whose status is Backlog and that is released (a known future date
  holds it; an unknown date counts as released). In progress, Parked,
  Finished and Dropped members are never Next. Lists are ordered by
  `position` (priority).
- **Replay** = a Backlog entry with a finished playthrough; ordinary Backlog.
- **Slots.** An entry fills a slot when it is In progress and its shown tags
  include the slot. For an empty slot only: a `series` slot suggests the Next
  of the highest-priority Series list that has one; a `tags` slot suggests the
  first list Next (by list priority) tagged with the slot, else the
  oldest-`added` Backlog entry tagged with it, else nothing.
- **Status commands** write status and the playthrough change together: Start
  opens one (unless one is already open, as after Park), Finish/Drop close the
  open one (or record a dated one), Back to backlog closes an open one as
  `unfinished`. **Repair rule (projection only, writes nothing):** after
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
the canonical sources). One `entry.import` effect per imported entry; edits
to an entry imported in the same action merge into that effect. Entries,
lists and slots already present are skipped and edits write only real
changes, so a retried or regenerated plan writes nothing; the plan's shape is
still checked in full. Plan hours become whole minutes; numeric source IDs
become text; `"id:<uuid>"` keys name existing items; an edit may carry
`manual` (incl. `slots`), `status`, `parkedReason` and `who`; a slot may carry
`candidates` (default `series` for a slot named Series, else `tags`).

## 6. Agent interface

See [agent-interface.md](agent-interface.md#media). Reads: `media slots`,
`media lists`, `media list`, `media show`, `media search`. Writes: `media
add`, `edit`, `status`, `note add`/`note edit`, `playthrough edit`, `owned`,
`list add`/`list edit`/`list member`, `slot add`, `auto` (enrichment),
`import` (planned), `undo`.

## 7. Performance

Media adds no idle or background work. Status changes and Undo refold only
what they touch (§3). Coverage: [performance-gate.md](performance-gate.md#media-coverage-added-2026-12-09).

## 8. Not yet

UI (Slots/Lists/All, editor, Add, status actions) with its UX brief; enrichment
job (IGDB, HowLongToBeat, OpenCritic) on Vex's side; Pokémon checklist and
parts UI; list fills from IGDB.
