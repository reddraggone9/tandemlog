# Local history store and fast start

Status: accepted direction (request, 2026-11-05); released in 2026.11.1-rc.1 (build 115), stable 2026.11.1 (build 116).

## Household decisions

These are the household's. Changing them needs the household's approval.

- **Startup (request, 2026-11-05):** a warm start trusts the sealed state. Per writer: the file size is at least the sealed offset, and the hash of the last record at that offset matches. Then only the records after the offset are read, validated and applied. No periodic or background full audits ("not worth the cost"). A strict full open happens only when there is no valid seal or the fast check fails, and then the store is rebuilt from the logs.
- **Lists during catch-up (request, 2026-11-05):** lists are usable immediately from the stored state while new records are applied, edits included. That is no different from editing before another device's offline or in-flight changes arrive. Other writers' new records merge under the existing rules; this device's own writes append after its own sealed head. A first open with no store loads strictly first.
- **History store (request, 2026-11-05 11:04):** the local SQLite database holds the whole decoded history as persistent rows, so the app never has to parse the full logs again (for example to replay after an older event syncs in). It is not an optional, size-capped cache. It is appended incrementally, with a per-writer sealed offset and last-record hash, and rebuilt from the logs only when the fast check fails or the store's schema generation changes.
- **Release scope (request, 2026-11-05 10:38):** this ships in the next release; startup time is its main goal. Moving the open off the UI isolate (only keeps the spinner animating) waits for the release after.
- **Local state (request, earlier):** one local SQLite database, no downgrade path, no permanent legacy backups. A rebuild from the logs is acceptable.

These supersede the earlier [storage](storage-and-sync.md) rule that every startup re-reads and re-verifies all canonical bytes. The store replaces the decoded-history blob (`UnifiedDecodedCache` in `profile_metadata`), which was rewritten whole at each seal and fully re-verified (SHA-256 plus JSON of every record) on every start.

## Store layout

Per workspace location, in the profile database (the same precedent as the per-location `tasks_<key>_*` projection tables), with `<key>` = SHA-256 of the folder location:

- `history_<key>_records(writer, seq, start_offset, length, hash, raw, typed)`: one row per complete, chain-validated record. `start_offset`/`length` are its byte range in the writer file (without the LF), `hash` its chain hash, `raw` the record's line, `typed` the record header and the pre-decoded Task/Food fields. The header (generation 3) is the in-memory record without its operation envelopes (space, epoch, writer, sequence, clock, previous hash, full frontier, provenance, sealed flag, hash) plus each operation's content hash and id; a restore rebuilds every envelope from the line with those, without hashing, so a line's chain context never has to be walked. Each row stands alone, so rows can still be decoded in parallel slices that start mid-writer. Generation 2 stored the whole expanded record; on the trial copy (14,000 records) the profile database went from 90.5 MB to 45.3 MB (v5 main: 68.2 MB) and the warm open stayed within a few percent (ADR0039).
- `history_<key>_seals(writer, sequence, end_offset, hash, last_start)`: per writer, the number of stored records, the offset just after the last one's LF, its hash and its start. Writers with no records have a sequence-0 seal, like their `protected_app_heads` row.
- **Media rows (generation 4).** For a live action of Media operations only, `typed` is `M`, the record header as JSON with the first operation's id and their number, LF, and the operations' content hashes. An open restores such a row as a `StoredMediaAction`: identities, order, clocks and hashes are known, its line stays bytes, and the operations are decoded when something first reads them. An action that mixes Media with anything else keeps the full form. A store of another generation is rebuilt from the logs, once.
- `profile_metadata['app5.store.<key>']`: the binding: store generation, typed layout, space, epoch, manifest digest, installation writer and native-text flag.

Both tables must have exactly their frozen `CREATE` statements, or the store counts as absent. The profile schema version stays 6: `_verifyOwnedSchema` checks only the four core tables, and the old-profile reset drops every table, these included.

Rows are written inside the same SQL transaction that advances `protected_app_heads`. There are exactly two: the admission commit (`_refreshObserved`, for peer, catch-up and strict-open records) and the own-action confirmation (`_confirmPreparedAction`). So the store always equals the protected heads. There is no separate seal step, no whole-blob rewrite, and no size cap beyond the per-workspace (256 MiB) log limit. If a store write fails, the store is dropped inside that transaction; admission itself is unaffected and the next open is strict.

## Open

1. Manifest, protected inventory, location binding and directory listing are checked exactly as before. Sync-conflict, legacy and unknown files still refuse the open, and a changed manifest or epoch at a bound location still refuses it.
2. **Store usable** only if the binding matches and the set of seals equals the set of `protected_app_heads` rows for the space and epoch, each with the same sequence, hash and end offset.
3. **Fast check**, per writer with stored records: the file is listed, is a regular file (local folders), is at least `end` bytes long when the provider reports a size, and the bytes read from `last_start` begin with exactly the stored last record followed by LF. One bounded seek read from `last_start` to the end of the file. A provider that cannot seek takes the strict path.
4. **Pass:** each writer's records come from its rows, decoded on short-lived worker isolates without SHA-256 or JSON re-validation of the record envelope, and without a chain walk. The rows are split in order into parts of about 4 M characters, at most four and no more than processors (one worker per 400 rows had multiplied isolate startup under the two-CPU reference quota). The physical prefix is rebuilt from the stored canonical text (exactly `end` bytes). The existing admission then runs over the whole set: semantic validation, publication, pending effects (records beyond `published` stay invisible), Food admission and the Task projection proof, so visibility is computed by the same code as a strict open.
5. **This device's own file**, and any writer with no stored records (a newly joined peer, or this device before its header was confirmed), is read and verified in full during the open. So the open never auto-joins on a stale view of the own log.
6. **Catch-up:** the app opens with peer catch-up deferred. A peer's bytes after its seal are not read during the open; the lists show the stored state, and the first refresh after the first list frame applies them through the normal incremental path (read from the seal, chain-checked from the sealed head, semantically validated as a delta against the open's key). Any edit refreshes first on the same profile queue, so it waits for catch-up and then appends after the own head. If catch-up finds invalid bytes or exceeds a limit, the result is the same as a failed in-session refresh today: the safety error is shown, writes are refused, and the stored lists stay visible. Other callers (agent CLI, tests) catch up inside the open.
7. **Fail or no store:** strict full open (every byte read, decoded and verified), then the store is rebuilt from that result in the commit transaction.

Forced full audits (Settings → Verify Logs, `refresh(forceFullAudit: true)`) ignore the store, re-read every byte, and rewrite the rows of every writer they re-read. So Verify Logs also repairs a damaged store.

## Repeated opens in one process

A long-lived agent process (the MCP server, [agent interface](agent-interface.md)) opens the workspace afresh for every tool call. It keeps what it decoded at its last open of the store (`StoreDecodeMemo`, per profile, location and binding; only the last one), and the next open reads and decodes only the rows stored since: a remembered writer prefix stands for rows 1..N while the stored row N still has its chain hash, which commits to every earlier record. Everything else is unchanged per call: the binding, seal and fast checks, catch-up and the whole admission run as on any open, and a remembered prefix whose row N differs, or a seal below N, is ignored (full decode). The memo holds the decoded history between calls (about what one call already holds while it runs). The app and one-shot CLI calls do not use it: the app opens once, and a CLI process ends after its call. On the 12k-record trial history (Bender, 12-14) an MCP read after the first call went from about 1.7 s to 0.3 s; what remains is mostly the Media projection (about 0.2 s).

## Task projection proof

The rows of the Task projection stay in the profile between starts. The proof (`app5.task.cache.<key>`, generation 7) says they may be used as they are: generation, manifest digest, native-text flag, the number of events, and the ids still waiting for other records (normally none). At open its events must be exactly that many and each byte-identical to the record in the history store; rows are not re-hashed (request, 2026-11-05: no full re-verification at start).

**It is written with the change (2026-12-26).** One SQLite transaction holds the change's records, protected heads, projected rows and the new proof. So there is no moment in which a stopped process leaves changed rows without a proof, nothing runs afterwards, and an open with nothing new writes nothing. Before this, every row change deleted the proof, the app compared all rows and wrote a new one 0.3 s after the last change, and each open marked the proof until its first list: a kill in between cost a rebuild of all Tasks (10 s on a Pixel 6a).

**What it still protects against.** SQLite's transactions keep the database consistent with itself, not with the log or the code:

- *Two projections must agree.* The live rows and the validator's in-memory rows are projected apart. Both sides note, through temporary triggers, the primary keys they write; before the commit those rows (and all positions, when the order was rebuilt) are compared. A difference means no proof, now or after later changes, and the next open rebuilds. Everything is compared only when the live rows were built whole on their own; rows copied from the validator's need no comparison. Only the order of keys within a JSON object may differ.
- *Any other writer.* Permanent triggers on the nine tables (27, all required at open) delete the proof with any row change; only the step above writes a new one.
- *Rows that fail.* If an open fails before its Task part is done, or the task list cannot be built, after stored rows were taken over, the proof is deleted then and this session writes no other (`distrustStoredRows`), so the next open rebuilds. This replaces the mark every open used to write. A process that merely stops is no evidence against the rows; a crash of the process itself on them (none is known) would no longer lead to a rebuild.
- *Other code.* Bump `TaskSemanticValidator._proofGeneration` when a change makes the same records project to different rows. Generation 6 (2026.12.1 and earlier) is still accepted, because it proves the same rows; drop that when no such device is left.

Reading a task must not write its rows. Text checkpoints and views are written only when they differ, or opening an editor would delete the proof.

Pause and close write a proof only if there is none. What still takes the strict path: the first open of a folder, a changed generation, an open whose Task part failed or whose task list could not be built, and a kill while an own action whose write to the log failed is still unconfirmed and other records arrived meanwhile. Not new, and not solved here: while a record refers to another device's file that has not arrived yet, every open rebuilds until it does, although a proof is there.

## What each check catches and misses

| Check | Catches | Misses |
|---|---|---|
| Binding (generation, layout, space, epoch, manifest, writer, native flag) | A different installation identity, a decoder or layout change between app versions (generation bump), a store left from a different workspace | Nothing about file contents. A changed manifest or epoch at a bound location already refuses the open before this |
| Seals equal `protected_app_heads` (same writers both ways, same sequence, hash, end) | A store left behind while an older app version kept admitting; a store whose transaction was lost | Rows edited consistently with both tables (not a malicious-rewrite defence) |
| `size >= end` | Truncation below the sealed offset; a shorter replacement | A same-length or longer replacement |
| Exact last-record bytes at `[last_start, end)` | Replacement or rewrite that changes the last sealed record; any length change earlier in the file (the record no longer sits at that offset) | A same-length change strictly inside the prefix that leaves the last record byte-identical (bit rot, a hand edit keeping its length). The household accepted this; Verify Logs and any strict open read every byte |
| Stored row contents other than the last record | — | Damage to other `raw` or `typed` values inside the store (SQLite page damage, a bug). They are served as stored until Verify Logs rewrites them or a generation bump rebuilds the store |
| Directory listing (every open) | Sync-conflict copies, unknown or legacy files, a missing expected writer file; symlinks and non-regular files on local folders (the listing does not follow links, and only an entry it saw as a regular file skips the per-writer no-follow check before reuse) | — |
| Catch-up and own-file validation | Everything for new bytes: UTF-8, canonical JSON, record hash, chain continuity from the sealed head, sequence/clock order, semantic rules | — |
| Task proof triggers | Any change to a projection row that the app's own change did not make and compare | Changes made with triggers disabled or by another program |
| Comparison before the commit | A row the live and the validating projection computed differently | The same wrong row computed on both sides (a code fault: bump the generation) |

## Consequences

- An older app can still open the profile (schema 6). If it keeps admitting, its heads move past the store seals and the next open of this version is strict and rebuilds the store.
- Bump `HistoryStore.generation` whenever record decoding, the typed layout or admission rules change so that stored rows are no longer equivalent to a strict decode.
- A strict open or rebuild inserts every row in one synchronous transaction on the UI isolate (about 100 ms more than the old strict open on a real 2,055-record household history). The profile grows by roughly 1-2x the log bytes, and agent read and dry-run commands, which copy the profile, copy that too.
- Each distinct folder location spelling keeps its own store, like the Task projection tables. Stores for locations that are no longer used are not cleaned up yet.
- Without a valid Task proof the history still comes from the store, but the Task projection is rebuilt strictly. That must stay close to linear in the history: by 2026-12 it took 16 s on a real 3,800-record history (Bender), because every old recurring task read all records again through a decode memo that had become too small for them. With an indexed lookup it takes 5.5 s; most of the rest is checking each recurring task's text against its whole causal prefix.
