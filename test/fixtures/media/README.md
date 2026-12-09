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

`media_format_fixture_test.dart` pins the bytes, decodes and re-encodes each
record byte-for-byte, checks family coverage and replays the projection in
canonical, reversed and shuffled order.
