# Frozen synthetic Media fixtures (format v1)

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

`media_format_fixture_test.dart` pins the bytes, decodes and re-encodes each
record byte-for-byte, checks family coverage and replays the projection in
canonical, reversed and shuffled order.
