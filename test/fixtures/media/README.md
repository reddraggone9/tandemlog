# Frozen synthetic Media fixtures

Invented data only (people Kim and Dana by fixed test IDs). Written once by
`media_r2_fixture_freeze_test.dart`; the fixture test reads only these bytes.

Re-frozen 2026-12-21 (rc.12) when the formats only prerelease test builds
wrote were removed (revision 1, dated notes, whole-value list notes): allowed
only because no stable release had written Media (decided 2026-12-21). Once
one has, never regenerate these bytes to make a later reader pass; add a
separately attributed fixture instead.

- `families-r2.operations` — SHA-256
  `4bce339c30d31e2051bd2e19c203f1c410849e0d124df9c0ca4409e7649db47a`.
  One operation or more of every family except the notes fields: an
  entry.import from a v2 plan, slot, app Add with its Solo row, source,
  entry.auto, a peer's entry.edit, an Ongoing playthrough, owned copy, a
  shared Series list, a Together run and queue, a setting and media.undo.
- `families-r2.projection.json` — SHA-256
  `dfcb889c85aea075259cf046dc50501235713ef706b46452d67114e76354bddc`.
- `import-action-r2.applog` — SHA-256
  `4343c15949ba1e5277993a68329c454b32d457e2c08c7f3c109760bb70209b29`.
  Line 1: the space, epoch and writer of the chain; line 2: one complete
  history-format-v6 action as the store wrote it, with `media.import`
  provenance.
- `notes-r2.operations` — SHA-256
  `ef22032d06cc299af7767bf9dd9b46a068c6c749e4664ea92b57a03630703bc6`.
  Notes saves: a chain, a concurrent pair, an Undo of an earlier save, a
  list created with notes and a later list save.
- `notes-r2.projection.json` — SHA-256
  `ef29ec963456d8d51873dd93540b2ca64cdad067eaf01661505bcb1be9d57459`.
- `watches-r2.operations` — SHA-256
  `719f46711e617b6f8eb292b0fab3dd9420257ef2d409b671d6c585c0444bcc01`.
  rc.12: watches of two people, one taken back, a run counting from a date
  with a member counting earlier plays, a Solo row with a date.
- `watches-r2.projection.json` — SHA-256
  `da88122f29a35883047ba7e20a308b605af3165a7725c76198ddac9f2d339783`.

## A rewatch and its episodes (2026-12-22)

Re-frozen for rc.13, which removed the watched counts (`watched`, playthrough
`episodes`): only prerelease test builds wrote them, and no stable release had
written Media.

- `rewatch-r2.operations` — SHA-256
  `8a77d98b4e12b7c1eb6f14ff25fb78649d440961086c18d189ed458f34c9a82c`.
  Eight r2 effects: a show whose eight episodes were watched on days nobody
  knows (`tv:41`), an Episode entry by its TMDB path, a planned rewatch,
  episodes 1-3 marked (the plan starts), the first one recorded by a source
  on its own entry, the rest marked (the rewatch is finished).
- `rewatch-r2.projection.json` — SHA-256
  `5edab75ee6126000cf999462abd5eb1b405d694c20be30ac3868a024c07d8af2`.
  Lifetime count unchanged (8), the finished rewatch with its own count.
- `playthrough-notes-r2.operations` — SHA-256
  `b17c4d19bc438422002d87b2ad6dee4be1ff302a6812f70225337858a4ed2973`.
  Added 2026-12-23: a playthrough's own notes (`playthrough.notes`) beside the
  entry's: a chain, a concurrent pair, an Undo; a second run without any.
- `playthrough-notes-r2.projection.json` — SHA-256
  `8750815dfce962886f0168d1a2075fe142ecd285101bebcb0315c9faf03ac2f2`.
- `matches-r2.operations` — SHA-256
  `fa3edb42626380ab5ba54e0b39ae3be56ca7cbd043d6ed0a5fa7480a8723dd6b`.
  An Add and a TMDB `entry.auto` whose `matches` carry `overview` and
  `ratings` (votes) beside a candidate without them (rc.8 Choose match).
- `linkgone-r2.operations` — SHA-256
  `e910df2eceff402ea971809987412928cefdbd852aafc3e22b1d887adb9a9773`.
  An import link `movie:796` and the TMDB source's automatic `linkGone`
  naming it (rc.8: a link the catalogue no longer has).
