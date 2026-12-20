# ADR 0039: History format v6 (slim records)

Status: approved direction (owner, 2026-12-18); implemented on branch `vex/slim-history-v6`, unreleased. The live conversion needs the owner's separate approval, after an RC.

## Owner decisions (2026-12-18, 2026-12-19)

These are the owner's. Changing them needs the owner's approval.

- **Goal:** history records close to the size of the change they carry. A 1,405-byte record for a 58-byte edit "seems like not enough. What else can we cut? Be aggressive, and let's reconsider past decisions rather than blindly stand by them."
- **Plain JSON:** yes, with readable field names ("If we want to save bytes like that, we should probably move away from JSON. I don't think I'm there yet").
- **Hashes and IDs packed on the line** (2026-12-19; replaces reading the 12-18 answer as "keep full UUIDs"): "For hashes and IDs, they're already fairly unreadable; I'm not going to remember them either way, and I'd just look for exact matches, which shouldn't be affected by packing them tighter." File names, the manifest and everything shown to people keep standard UUIDs and hex; the agent CLI accepts either spelling of a full ID.
- **Rewrite existing files** in the new format, in one coordinated cutover that includes writers with no active owner ("I'm fine with both; let's proceed"; "I don't see why the original writer can't safely rewrite them in a newer format").
- **Observed frontier:** keep it, as changed writers only. **Clocks:** milliseconds.
- **Per-file cap:** "If you don't find a good reason for the cap, please remove it."

## Decision

A record line holds only what cannot be derived from the earlier lines of its file, the file name and the manifest ([schema](../schema.md#history-format-v6)). The reader rebuilds the exact operation envelopes (format, version, space, author, id, clock, predecessor, content and reference hash), the complete observed frontier and the full chained hash, so the in-memory history, every operation hash, text proof, Undo reference and replay rule stay exactly as in v5. Only the file bytes change.

- Each line: `clock` (ms), `hash` (first 128 bits of SHA-256 over the previous record's full hash and this line without `hash`), `observed` (only writers whose count changed; omitted when none), `ops`, optional `provenance`. No per-line version, space, epoch, writer, sequence, previous hash or per-op hash.
- Op: `type` (`module.family/revision`, `history.` prefix for converted historical ops), `subject` (omitted when it is the space), `value`.
- Converted records keep the anchors their original operation hashes depend on: `clock` (ns) on every op, the first op's `predecessor`, and `id`, `author`, `referenceHash` where they differ from what would be derived. New records may not carry anchors.
- No header line: the header (`format`, `version`, `space`, `epoch`, `writer`) is the preimage of the genesis hash record 1 chains from; every field is already known from the manifest and file name. Line numbers stay record numbers.
- Live op ids continue the writer's own id sequence in its own file; the converter and the writer refuse if an active writer's ids ever appear in another file.
- Clocks: op `i` of a record is `ms·10⁶ + i` ns in memory; a new record's ms is after every clock seen (bumped by 1 ms if needed), so per-writer and observer order stay strict without ns on disk.

## Conversion and cutover

A one-time converter outside the repository (ADR0031 pattern) rewrites every writer file of a frozen copy, abandoned writers included, under a new epoch. It verifies the v5 chain itself, re-decodes every new line with the app's v6 reader and requires every operation to rebuild byte-identical; it stops on anything it cannot prove. Then it proves the conversion in reverse (review 12-19 #5): a separate private tool rebuilds every v5 writer file and the v5 manifest from the v6 files and manifest alone (v5 epoch from `conversions`, v5 hashes and frontier hashes recomputed in causal order) and requires them to equal the frozen copy byte for byte, and each writer's rebuilt head to equal its conversion source. That is the direct proof that the slim lines dropped nothing; it is why a converted record without data ops keeps its sub-millisecond clock (schema). The frozen v5 copy is kept regardless. The manifest records, per converted writer, its anchored prefix `anchored: {count, head}` (the records that keep their original anchors), and a list `conversions: [{from, sources}]`, oldest first: the epoch converted from and, per writer, the `{count, head}` of its history there. The two are separate so a later conversion (a v7) appends an entry instead of overloading one field (review 12-19 #4); a profile bound to any listed epoch is checked against that entry.

On each device's first open the app compares its protected head for its own writer (old epoch) with `source`. Equal and no unfinished save: it drops the old binding, heads and history store and opens strictly. Different (writes made after the freeze, offline edits): it stops, changes nothing and asks to keep the profile and a copy of the folder. Old apps stop at the v6 manifest ("Use the coordinated offline conversion") and at any v6 line ("Unknown app history version. Update the app").

## Caps

- 16 MiB per record: kept (one line is decoded in memory; bounds the missing-newline scan).
- 32 MiB per file: removed. It existed because Android read a whole file into one heap buffer per method-channel call. Files are now read in 8 MiB transfers (re-read once if the file was replaced between transfers); owned-tail cleanup sends only the discarded tail and a streamed SHA-256 of the kept prefix. Two whole-file paths remain on Android: providers without seek (one streamed transfer, up to the workspace bound) and Rebuild own log (atomic replacement; 32 MiB).
- 256 MiB per workspace: kept (every file's bytes stay in memory in the snapshot). The agent CLI warns past 192 MiB; `media import` refuses up front when the plan cannot fit.

## Consequences

- Trial copy 40.9 → 13.2 MB, live copy 9.4 → 4.4 MB; one new Media edit 1,405 → 221 B. Converted history stays larger than new history because of its anchors (about 2 MB on the trial copy).
- The biggest remaining cost in live history is inside op values (text-inheritance proofs in completions, null fields). Cutting those changes operation revisions and is separate work.
- History store generation 3: every profile rebuilds its store strictly once. Its rows hold the line, a header and per-operation content hashes and ids instead of the expanded record, and the envelopes are rebuilt from the line on restore (review 12-19 #3). Rows stay self-contained (previous hash and full frontier kept per row) rather than derived from the row before, because restore decodes rows in parallel slices that start mid-writer; deriving would save about 3 MB more on the trial copy. Trial copy profile database: 90.5 MB at generation 2, 45.3 MB now (v5: 68.2 MB).

## Addendum: value-level spelling (same unreleased format)

The owner asked for the format to shrink as far as is safe, in one release. The value-level spelling is part of v6, not a later version:

- Registered defaults are left out of op values per type and position, restored on read; an op whose value is not restored exactly is stored verbatim (`exact`). Rules are frozen per op revision.
- Identifiers are packed (owner 2026-12-19, above): a lowercase hyphenated UUID is written as `#` + 22 base64url characters and a 64-character lowercase hex hash as `#` + 43, in values (object keys too), `subject`, anchors and `observed` keys. A string that starts with `#` gets one more `#`, so every string reads back exactly, including a title that is itself a UUID, a hash or 22 base64url characters; uppercase or other spellings are not packed. The stored record hash is its first 128 bits as 22 base64url characters. Only the line changes: in-memory operations keep hyphenated UUIDs and hex, so every operation hash, proof and reference is unchanged. (Round 3 drafts unpacked both under the 12-18 reading; the 12-19 words reverse that before any release wrote v6.)
- Converted op clocks are integer ns steps.

The in-memory operations and their hashes are unchanged, so proofs, references and replay are unchanged; conversion still requires every op to rebuild byte-identical. Measured on copies: trial 13.2 → 10.7 MB, live 4.36 → 3.24 MB (v5: 40.9 and 9.39 MB).

## Addendum: derived successor (task.complete/5)

The owner asked to reconsider earlier decisions rather than keep them. A new completion of a task with native text or a checklist no longer stores its successor snapshot (review §7):

- The op stores `next`: the successor schedule fields that differ from the parent's (in practice the new dates). Dates are never recomputed on read, so the viewer's zone, tzdb and recurrence code cannot change them.
- The op also stores `successorDigest`, 128 bits of SHA-256 over the canonical rebuilt snapshot (22 base64url characters, about 40 B with its key). A reader that has admitted every frontier head compares its rebuild with it and stops on a difference. Title and notes are already pinned by the text proof; the digest pins the rest (assignee, tags, schedule), which the lean proof (revision 6) identifies by position only, and it catches a later app version whose projection rebuilds old completions differently, before the difference spreads down a recurring chain (review 12-19, must-fix 1).
- Title, notes, assignee, tags and the rest of the schedule come from the parent's history inside the completion's own frontier (the frontiers its text or checklist proof already holds): the parent's own events and its one creating completion, projected. That is exactly what the completing writer saw; an edit it had not seen stays out of the successor even when it is ordered earlier.
- The writer stores revision 5 only when that rebuild equals, byte for byte, the snapshot it would otherwise store; otherwise it writes revision 3 with the snapshot, as before. So every reader with the same frontier rebuilds the same snapshot. Revision 3 completions are read as before, and converted history keeps them (their op hashes feed stored text proofs).
- **Keyframes (review 12-19 #7):** each derived link is rebuilt from the previous one, so without a bound a daily task's current state would depend on every completion since its last stored snapshot. The writer counts the derived completions back along the chain (one indexed lookup per link) and stores the full snapshot (revision 3/4) as every 64th link. Rebuild cost and the reach of any derivation bug stay within 63 links; this costs one full snapshot (~1.5 KB) per 64 completions. Readers need nothing new: both forms are already read.
- In memory a revision-5 completion holds its successor as `{id}` plus `next`; the task store rebuilds the full snapshot where one is needed (successor creation, tag references, the unchanged-recurrence check) and remembers it per op. The text-inheritance proof is unchanged and still checked; only its comparison of stored successor text is skipped, because none is stored.

Falls back to revision 3: plain completions (no frontier), a parent whose plain title or notes differ from its text (after a rename in the text editor; the next completion derives again), a parent with more than one creating completion (after undo and recompletion), a changed recurrence rule.

## Addendum: lean completion proofs (task.complete/6)

With hashes in hex (as in the round 3 drafts), the text-inheritance proof was about 70% of a new text completion: 7 frontier entries of `{"hash": <64 hex>, "seq": n}` (one per op namespace with task history) and, per field, `parentContext`, `seedHash` and `historyHash`. Revision 6 is revision 5 (derived successor) with a lean proof:

- **Stored:** in `inheritance` and in a checklist copy, `frontiers` maps each namespace to its sequence only (`{"<uuid>": 230}`, at least 1). Each field proof (`inheritance.fields.title/description`, and each copied checklist item's fields) holds only `historyHash`. Everything else is unchanged.
- **What readers rebuild:** the frontier still means exactly what it meant: the task operations the completing writer had admitted, namespace by namespace. A reader takes the operation at each `namespace:seq` from its own verified files instead of comparing a stored hash; if it has not admitted that operation yet, the completion waits (pending), as it does today. The forward-clock checks are unchanged. A field's `parentContext` and `seedHash` are the reader's own resolution of the parent; the stored `historyHash` must equal the reader's.
- **Why nothing is lost for text:** a history-reference hash covers `rootContext` (the parent field's context hash, which covers its `seedHash`) and the seed's hash in every node, and every text operation's hash: the same `historyHash` cannot come out of a different context, seed or text history. The frontier hashes only checked that the operation at `namespace:seq` is the one the completer had. In v6 that operation is fixed by the writer's own hash-chained file, which is the trust the record's `observed` frontier already relies on (counts only, review §5): a different operation at the same position would mean two different files for one writer in one epoch, which protected heads stop on every device that saw the first one; any text operation of the field in it would also change `historyHash`. **The gap, and what closes it:** the non-text part of a derived successor (assignee, tags, schedule) comes from operations the lean frontier names by position only, and no text proof covers them. A device with no protected heads (fresh install, reset profile, just after adoption) that reads a peer file with other operations at the same positions, or an app version whose projection changed, would rebuild a different successor silently. The stored `successorDigest` (derived-successor addendum) is what checks it: such a reader stops instead.
- **Writer rule:** the writer forms revision 6 only from a revision 5 completion it was going to store, and only when rebuilding the full proof from the lean one (frontier hashes from its own admitted operations, field contexts from its own resolution) gives the revision 5 proof byte for byte; otherwise it stores revision 5 (or 3) as before.
- **Failure modes:** a lean proof whose operation is missing waits; a `historyHash` that differs from the reader's stops admission as before ("Observed parent text proof differs"); a lean proof under revision 3/5 or a full proof under revision 6 is refused (one spelling per revision). Old apps stop at revision 6 with "Update the app; history was preserved", as at any unknown revision.
- **The revision decides the spelling (review 12-19 #6):** admission passes `revision == 6` to the proof validators, which check every frontier entry and field proof in that spelling; nothing is inferred from a proof's first entry, so an empty or mixed frontier cannot read as the other spelling. The writer picks revision 6 only when every proof it stores is lean and its own admission accepts the candidate; otherwise it writes revision 5.
- **Old proofs stay valid:** revision 3 and 5 proofs are read and checked exactly as before, hashes included; nothing converted changes (their operation hashes feed later proofs).

Considered and not done: deriving the frontier from the record's `observed` frontier (round 2b's suggestion) would also drop the namespace list (about 300 more bytes per completion). The record frontier counts records per file, while the proof needs operations per namespace, and the parts that check proofs (admission validation, the task store and the canonical text resolver) work from operation bytes alone by design; carrying record context through all three is a larger change to the most safety-critical path for the last third of the saving. Dropping `historyHash` as well would remove the only cross-device check of text state, so it stays.

