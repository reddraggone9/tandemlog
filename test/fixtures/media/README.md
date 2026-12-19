# Frozen synthetic Media fixtures

Frozen on 2026-12-09 with the first Media build (branch `vex/media-tracker`,
design/media.md). Synthetic data only. Do not regenerate these bytes to make a
later reader pass; add a separately attributed fixture instead.

- `families-v1.operations` — SHA-256
  `d3eae54740912ac3759894a6cbb3d43c1bbe33a9df9c4bf0cb9edbb1308c82fe`.
  Twelve canonical Media effects (module `media`, `tandemlog.operation` v1,
  revision 1) from two synthetic writers, covering all ten families:
  slot.edit (tags and series candidates), entry.import (every layer field,
  slot override, automatic slots, owned, a note linked to a playthrough, a
  finished playthrough with verdict), a second entry.import, entry.edit
  (values, manual incl. partial `ids`, `useAuto`, slot on/remove),
  entry.auto, entry.status (Start with an open playthrough),
  playthrough.edit, note.edit, owned.edit, list.edit (Developer list with
  members) and media.undo (retracting the playthrough.edit). These are Media
  effect payloads, not a physical log.
- `families-v1.projection.json` — SHA-256
  `5e07150ed422ed109b000b370667f22e18a03371a50f468d494725a00042d2f7`.
  The projection of the operations above as of 2026-12-09 (display and both
  layers, slots, replay, list order/Next, slot fill/candidates, Undo).
- `import-action-v1.applog` — SHA-256
  `eb39efa701f517afa8af1c9abbde94932e1059b8a3fed12f34aa39f2d0822fe5`.
  One complete v5 action whose single effect has kind `media`
  (`entry.import`) with `media.import` provenance.

Added with the r1 format review (2026-12-09, before any release carried
Media; the files above are unchanged):

- `families-v1.projection-r1.json` — SHA-256
  `8d7346763af0c11e41e60175ada19adf1d062abe8768f4e1c88b897d775b3db1`.
  The projection of `families-v1.operations` under the reviewed rules. It
  differs from `families-v1.projection.json` only in the list: a replay is
  never a list's Next (the replay Bastion was Next before) and the list
  counts `done` (Finished or replay) instead of `finished`.
- `review-r1.operations` — SHA-256
  `2e1abecb8ebf64ee97896375a20323ee77408fc0ca68a66a7de4e8969323a40b`.
  Ten effects: an import with partial playthrough dates (`2015`,
  `2014-12`), a peer's entry.auto, an app Add (`entry.edit` with a title)
  that a peer then writes a note to, a list naming all three, Undo of the
  Add, and two same-day notes whose IDs sort opposite to their write order.
- `review-r1.projection.json` — SHA-256
  `0925132326f05107a796abc5001e0f17c48527918b4114e6d9911833969e7144`.
  Its projection: no ghost entry for the undone Add, the replay not Next,
  playthroughs in date order with a year before its days, same-day notes by
  first write (newest first).
- `import-families-v1.applog` — SHA-256
  `01788b3ddd7ab1b263680ff0dd99885a02ed7b751f8ffe7550ca30a490c7408f`.
  One v5 action with `media.import` provenance carrying note.edit,
  playthrough.edit (finished `2021-02`), owned.edit and entry.auto: every
  Media family but media.undo may arrive by import.

## Format r1 is retired (2026-12-10)

Format r1 (Media operations at revision 1) was replaced by r2 before any
stable release carried Media (request, 2026-12-10). The r1 files above stay
byte-for-byte as they were; they now prove that every r1 record and action
is refused whole with the r1 message (`mediaRetiredR1Message`), never read
with r2 meaning. Their projections are no longer replayed.

## Format r2 (frozen 2026-12-10, re-frozen the same day)

Re-frozen on 2026-12-10, before any release carried r2, when the Together
queue became one queue shared by the household people in it (`queue.edit`
and Together `run.edit` carry `people[]`; design/media.md §2–§3). This was
allowed only because no release had carried r2 (stable refuses it whole).

Invented data only (people Kim and Dana by fixed test IDs, invented titles,
an invented setting value). Written once by
`media_r2_fixture_freeze_test.dart` with `TANDEMLOG_FREEZE_MEDIA_R2=1`; the
fixture test reads only these bytes.

- `families-r2.operations` — SHA-256
  `3f286a9f753220a450895b925ddc126b34d3e6f552f53860059976645c6bf23b`.
  Seventeen Media effects (revision 2) from two writers covering all thirteen
  families: an entry.import from a v2 plan (people, playthrough with two
  players, owned copy, note, automatic facts from `import`), slot.edit with a
  person, an app Add with its Solo queue row, source.edit, entry.auto from an
  outside source (objectives, last played, play time), entry.edit (manual
  value) from the other writer, an Ongoing playthrough with a slot tag,
  note.edit, owned.edit, a shared Series list (list.edit), a Together run
  of Kim and Dana with its row in their one shared Together queue (run.edit +
  queue.edit with `people`), setting.edit, and media.undo
  retracting a title edit.
- `families-r2.projection.json` — SHA-256
  `ac9a701c2052cde631f00d6f7dbf829c939541f9be2a7832dee687b33797e265`.
  Their projection as of 2026-12-10: entries, lists, runs, queues, slots,
  sources, which settings are set (never values), and each person's views.
- `import-action-r2.applog` — SHA-256
  `387f3a7867efd3f54f2a3a588dfbca46119dff453307824ff5a5451ff364ff18`.
  One complete action written by the real store: the plan's entry.import with
  `media.import` provenance.

`media_format_fixture_test.dart` pins every file, refuses r1, decodes and
re-encodes each r2 record byte-for-byte, checks family coverage, replays the
r2 projection in canonical, reversed and shuffled order, and restores the
action from the history-store cache without re-hashing.

## Notes fields (rc.7, frozen 2026-12-13)

Added when an entry's and a list's notes became one undated collaborative
field (design/media.md §2 "Notes"); the files above are unchanged. Written
once by `media_r2_fixture_freeze_test.dart` with
`TANDEMLOG_FREEZE_MEDIA_NOTES=1` (needs `TANDEMLOG_TEXT_LIBRARY`).

- `notes-r2.operations` — SHA-256
  `41350924d874794a79d896d0bb5181b37d51d5a3ad828ebffd83a77c7d5773fd`.
  Thirteen effects (revision 2) from two writers: two app Adds, a chain of
  two `entry.notes` saves, two concurrent saves from the same base (one per
  writer), an Undo of the second chained save (`undoes`, keeping the later
  edits), an older dated `note.edit` taken into the other entry's field by
  a save (the same action deletes it), a list created with older whole-value
  notes and a `list.notes` save that takes them in.
- `notes-r2.projection.json` — SHA-256
  `c669366c1c16040ce14104489aa150e87f3427aa21cb8996967ecd01fd5568ce`.
  Each entry's and list's shown notes, field and remaining older notes, the
  concurrent pair merged natively.

## rc.8: a rewatch's own count (2026-12-16)

- `rewatch-r2.operations` — SHA-256
  `b8e2f9678debcd34b755600a652e0da2f760724582a8e383f984dcfc46c9be7d`.
  Eight r2 effects: a show watched through by sync (`tv:41`), an Episode
  entry by its TMDB path, a planned rewatch, Watched up to 3 (the plan
  starts with playthrough `episodes` 3), the episode synced after the
  start, the last episode (finished, `episodes` 8).
- `rewatch-r2.projection.json` — SHA-256
  `327e2c48ccc846b78300a6d826a422aa678bb16aca4c07e4c677befb152095c0`.
  Lifetime count unchanged (8), the finished rewatch with its own count.
- `matches-r2.operations` — SHA-256
  `fa3edb42626380ab5ba54e0b39ae3be56ca7cbd043d6ed0a5fa7480a8723dd6b`.
  An Add and a TMDB `entry.auto` whose `matches` carry `overview` and
  `ratings` (votes) beside a candidate without them (rc.8 Choose match).
- `linkgone-r2.operations` — SHA-256
  `e910df2eceff402ea971809987412928cefdbd852aafc3e22b1d887adb9a9773`.
  An import link `movie:796` and the TMDB source's automatic `linkGone`
  naming it (rc.8: a link the catalogue no longer has).

Added with history format v6 (2026-12-19, ADR0039; the files above are
unchanged). `tool/normalization/media_fixtures_v6.py` re-expresses each
frozen v5 action as record 1 of a converted (sealed) v6 prefix of the same
space, epoch and writer:

- `import-action-v1.v6.applog` — SHA-256
  `71bdd55ffe79efd16d73ab397510b88b29e5bbc6b4b9dd0089ff4753fa0addd8`.
  The r1 import action; refused whole with the r1 message. Person names in
  its value are the neutral test names.
- `import-families-v1.v6.applog` — SHA-256
  `35f9449e6e5d45f2ace502d4d6be90b49eee01ffc5fbf1e366cc69b47372033c`.
  The four-effect r1 import action; refused whole with the r1 message.
- `import-action-r2.v6.applog` — SHA-256
  `29a40d5da755882856ed9839287455f5190d2b109c23459b3f61fe752b228318`.
  The r2 import action with `media.import` provenance; its operation is
  byte-identical to the one in `import-action-r2.applog`.
