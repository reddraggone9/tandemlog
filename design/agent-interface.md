# Agent interface

Status: **Accepted (request, 2026-10-28 22:10 CDT); released in stable
2026.10.10.** The request: “For the separate binaries/logs for
agentic access, I think you've convinced me. Do what you think is best.”
[ADR0036](decisions/0036-agent-interface.md) records the choice and
alternatives. Section 11 records how the implementation answered section 9 and
where it differs from this text; the [feasibility record](archive/agent-interface-feasibility.md)
holds the evidence.

## 1. Goal (request, 2026-10-28)

Make it easy for an LLM agent (mainly Vex, but not tied to OpenClaw) to read and
change Tandemlog data, with minimal configuration:

- LLM-friendly list and search output.
- Every user-facing write action, plus specific ones such as the YNAB
  receipt/purchase import ([Food products](food-products.md#5-method-prices-and-receipt-import))
  and product store links.

Constraints carried over unchanged: serverless file sync, attribution to the
writing installation, the one-release format rule, fail closed on unknown data,
no direct canonical-file writers ([food import contract](food-import-contract.md)),
and the performance contract.

## 2. Accepted direction in one paragraph

Ship one headless Dart executable, `tandemlog-cli`, built from the same source and
version as the app. It links the app's pure-Dart domain/storage/Food code and the
same native text engine, but not Flutter. Every command has terse text output and
compact JSON output. `tandemlog-cli mcp` serves the same command registry as MCP
tools over stdio. There is no network listener or separate service credential;
local account/profile permissions govern access. The GUI and CLI ship together
in the existing Flatpak, Windows installer and
Windows ZIP; there is no separate CLI download. Each agent identity has its own
installation, private profile and writer log, separate from the GUI and from
other agents. The profile joins the ordinary synced workspace. Identity is not
per machine, and there is no agent-count cap. Its writes are ordinary actions
attributed to that installation. The design targets **no canonical format
change**; that remains a feasibility constraint, not a proven result, especially
for whole-action text Undo across process restarts (sections 6 and 9).

## 3. Implementation feasibility (inspection at the design baseline)

1. **A headless binary is feasible.** `lib/domain`, `lib/application`,
   `lib/storage`, `food_store.dart`, `inventory.dart`, `food_products.dart` and
   `food_purchase_import.dart` import no Flutter. Flutter is limited to widgets and
   `lib/platform` (Android SAF and view-time plumbing). A Dart CLI build (`dart
   build cli` with native-asset hooks, or `dart compile exe` plus bundled
   libraries; verify in a spike against the pinned Dart 3.13.7) can ship sqlite3
   and `libtandemlog_text`. `_defaultLibrary()` currently resolves the
   library relative to the Flutter executable; the CLI injects its own path.
2. **A refactor is required first.** Workspace opening and command sequencing live
   in `lib/main.dart` (6,200 lines). That includes the open sequence
   (`UnifiedHistory.create/open` → `TaskStore.openUnified` → shared-text
   initialization → the `BoundedLogFolder` check → `FoodStore.openUnified` →
   occurrence migration), the pending-command retry and fingerprint guard
   (`_foodCommand`), and part of the Food view composition (Running low above
   Inbox, Search including Deleted, in `food_page.dart`). Move these into
   `lib/application/` (a `WorkspaceSession` plus pure view builders), and make
   both the app and the CLI use them. Otherwise the two will drift. This touches
   the app's hot paths, so it gets a normal reference qualification.
3. **Undo already works below the UI, with one exception.** `TaskStore.undoOperations(ids)`
   and `FoodStore.undoOperations(records)` retract canonical operations by ID, so
   a later process can undo an earlier one. Food only lets a writer retract its own
   operations. The exception is title/notes text: native text Undo is refused
   outside "its retained editing session". Section 6 covers this.
4. **Reusing the home server's installation (Bender; called Farnsworth until 2026-11-08) e52144b5 isn't recommended.** Its profile
   is a 32 KB `local.sqlite` in **another household member's** Flatpak data
   (`~/.var/app/com.reddraggone9.tandemlog/data/...` in their account, mode 0600,
   owned by them), last written 10-21, before the cutover. Reusing it would mean:
   running as that person or copying their account's profile; a one-way upgrade of a
   profile the cutover deliberately preserved; mixing agent writes into the history
   that holds the historical importer and initial task import; and, if a GUI is
   ever installed for that person on Bender, Vex and that GUI fighting over one
   profile lock. The only gain is avoiding one more `.applog`. Purchase-import
   idempotency comes from source-derived purchase IDs in canonical history, not
   from a private ledger, so nothing ties imports to e52144b5. It would be safe
   only with exclusive ownership forever. The accepted direction is a fresh agent
   installation; do not reuse it.
5. **"A local copy" is the device's synced folder itself.** On Bender that is
   the Syncthing hub folder on the home server, which is owned by a household member's account (ACL
   grants both household accounts rwx), so Vex can append to its own file there. The CLI never writes
   any other writer's file, and staging names like `.syncthing.*.tmp` are already
   skipped.

## 4. Architecture

```
tandemlog-cli (dart build cli; no Flutter)
  ├─ command registry: name, JSON Schema args, read|write, renderer
  │     ├─ CLI front end: argv → registry; text | json | jsonl output
  │     └─ MCP front end (`mcp`): stdio JSON-RPC; tools/list from the registry
  └─ lib/application/WorkspaceSession (shared with the app)
        UnifiedHistory → TaskStore / FoodStore → pure view builders
```

- **One registry.** It produces argv parsing, `--help`, `tandemlog-cli schema`
  (machine-readable list of commands with JSON Schemas) and MCP `tools/list`.
  The app and the CLI cannot expose different action sets without a test noticing
  (section 8).
- **Configuration once per agent identity.** `tandemlog-cli init --workspace
  <folder> --name "Vex"` creates that agent's private profile in a platform data
  directory and records the folder. `TANDEMLOG_CLI_PROFILE` selects the profile;
  each additional agent gets a distinct profile, installation UUID and log, even
  on the same host. Exact default paths and profile selection are implementation
  questions (section 9). The host name may be descriptive, not the identity key.
  Never copy one live identity/profile to concurrent hosts; a separate concurrent
  writer needs a distinct installation. There is no fixed limit on agents.
  After setup, commands need no workspace flags. Windows MCP clients launch the
  installed `tandemlog-cli.exe` with `["mcp"]`; Flatpak clients launch `flatpak`
  with `["run","--command=tandemlog-cli","com.reddraggone9.tandemlog","mcp"]`.
- **No idle work.** CLI processes exit after each command. The MCP server opens
  the workspace on the first call, refreshes before each call (the stores already
  admit arriving peer bytes in the fresh-input callback), and closes the workspace
  after 60 s idle. It runs no timers while the workspace is closed.
- **Time and people.** Dates render the way the app shows them, in the host's
  zone (`--tz` overrides). Capture needs an assignee, as in the app, because the
  app uses its active user: `--for <person>`, defaulting to the profile's person
  setting if one is set. Attribution stays with the installation.

## 5. Read interface

Commands: `context`, `tasks list|search|show`, `food list|search|show`,
`products list|show|search`, `purchases list`, `history <id>` (operations on one
task, food container, product or Media entry/list/slot, with writer names; a
Media Undo is listed under the item it reverted), and `verify` (the Settings integrity audit, read-only).

- **Same semantics as the app.** Task views use `projectTaskView` and the app's
  filters (assignee, Open/Completed, upcoming, tags). Search covers titles and
  notes, ignores filters, and puts completed matches last. Food views are
  Stock/Retained/Deleted with the Inbox and Running low partitions; filters
  combine with OR within a field and AND across fields; search includes Deleted
  last. Rows are the app's groups: a Food row is a product with the same expiry,
  retention and location, with a count and its container IDs.
- **`context`** gives the agent its vocabulary in one small call: people, tags,
  locations, brands, counts per view, Running low, writer names, and versions.
- **Stable IDs.** JSON carries full UUIDs. Text output shows 8-character
  prefixes, and input accepts any unique prefix of 8 or more characters, or
  a full ID as a history line spells it (`#` + 22 base64url characters, the
  `#` optional); ambiguity is an error, never a guess. Each entity also carries `rev`, a short
  hash of its admitted operation set, for preconditions (section 6).
- **Bounded output.** Default `--limit 50`, an opaque `--cursor`, `total`
  always, and a 32 KB output cap with an explicit `truncated` marker. Notes and
  long fields are truncated in lists (`show` returns them whole). `--format
  jsonl` streams everything without the cap, for scripts and analysis.
- **Example (text):**
  `3f9a1c20 Pay water bill · Due Oct 30 · ↻ monthly · @Alex #bills · rev 7c1e`
  and `9b2d40aa Milk · Great Value · 1 gal ×2 · exp Nov 3 · Fridge`. The first
  line states the view, filters and count; the last line gives `next:` when more
  rows exist.
- **Reads never write to the workspace.** `init` is the only command that joins the workspace (one
  standalone installation record). `WorkspaceSession` needs a read-only open
  mode (new): reads skip open-time maintenance writes such as the occurrence-date
  migration, and the next write performs them, as the app's open would.
  `purchases plan` opens the workspace read-only but writes its external plan
  file (and can replace it with `--force`), so MCP does not mark it read-only.
- **Container contents.** `food show --format json` reports `contents` as
  `{numerator, denominator, unit}`, with a reduced fraction and a null unit
  for a fraction of the container.

## 6. Write interface

**Coverage: every user-facing action.**
- Tasks: capture (multi-line), edit (title, notes, Start/Due with optional time
  and zone, This occurrence, Repeat, Sort-date bounds, tags, assignee), complete, reopen, delete,
  move/reorder (same-date rule), bulk edit (any schedule field, assignee, tag deltas), bulk
  delete, and checklist add/edit/check/uncheck/delete/reorder.
- Food: add (count; expiry required as in the app, or `--inbox`), add another
  (as the row menu: expiry defaults to today + the product's Keeps for, else
  none, and retention starts blank),
  edit (expiry, location, retention reason; name/brand/size edit the product, with
  the same "Also changes N other containers" scope report), remove one/remove,
  restore, move some (`food move-some <id> --count N --location L`, the row
  menu's Move some…), and bulk edit, including unify-by-rename. Products: set store link,
  minimum and Keeps for (`products set <id> --link URL --min 2 --keeps-for "2 weeks"`),
  apply a reviewed shelf-life list as one action (`products keeps-for <file>`, with
  `--dry-run` then `--expect-plan`; it can create a product that has no containers
  yet), tags (`food add --tag`, `products set <id> --tag "Snacks > Candy"`, `products tag <file>` for a
  reviewed list, `products rename-tag <tag> --to <tag>`; [food-tags.md](food-tags.md)),
  and `products merge <src>
  --into <dst> [--keep source|target]`.
- Undo (see below). Excluded: device-local settings (folder, appearance, device
  name).

**Same rules as the app.** Commands call the same store methods, so validation,
bulk-as-one-action, merge-on-rename and scope rules are identical. Field
validation errors come back per field (`{"field":"due","error":"Start must be on
or before Due"}`), matching the app's beside-the-field errors.

**Dry run and preconditions.**
- Every write accepts `--dry-run`. A dry run prints the exact typed effects
  (entities, fields before→after, merges, counts) and a `planHash`, and appends
  nothing. CLI boolean flags accept a bare `--flag` (true) or explicit
  lowercase `--flag=true` / `--flag=false`. Other text, including empty values,
  is rejected before opening a workspace; MCP still requires JSON booleans.
- `--expect-plan <hash>` is **required for bulk actions, merges and imports** in
  both CLI and MCP commit calls. Dry runs can discover targets and supply the
  required revision map/plan hash without committing. Recompute under the write
  lock after fresh admission; reject
  a changed plan before appending. A dry run provides the hash, including exact
  target IDs, revisions and effects. A missing precondition is a validation error.
- **`rev` is required for every write changing an existing item**, not just
  complete/delete/merge. CLI uses `--if-rev <rev>` for one item; MCP requires
  `rev`. Multi-item writes carry an ID→revision map in the input/plan, including
  affected products, containers, checklist parents and ordering neighbors as
  applicable. Undo also supplies current revisions for its affected existing
  items. Create-only writes have no prior-item revision; creating something that
  also changes an existing item still requires that item's revision. Reject
  missing or stale revisions before any append. This prevents stale phone edits
  being overwritten and repeated completion advancing recurrence twice.
- Write output gives the action ID, affected IDs with their new `rev`, and the
  undo command.

**Retries.** Capture and Add accept `--request-id <uuid>`, and new entity IDs
derive from it. `createTasks` already treats a present ID as done, so a retried
capture after a timeout doesn't duplicate. Edits are set-to-value. Complete and
delete rely on `--if-rev`. A crash mid-append leaves an unterminated suffix that
the CLI's own next start compares and cleans, as the app does.

**Purchase import (Food products decision 7).** Receipt/itemization workflows
(including Vex's YNAB workflow) produce a plan, using the existing
`dryRunPurchaseImport` / `commitPurchaseImport` contract:
1. `purchases plan <lines.json>` takes loose lines (date, store, amount,
   currency, quantity, and either a product ID or name/brand/size/link), fills in
   `space`, `importId` and `sourceSha256`, and writes the canonical immutable plan
   v1. For lines without a product ID, it lists likely existing products, so the
   agent links "GV Whole Milk 1 gal" to the existing Milk product instead of
   minting a near-duplicate. Up to three, best first; a product qualifies only
   by a shared meaningful name word (ignoring case and common Latin accents,
   with common singular/plural forms treated alike), or, for names without
   one such as "7 Up", "V8" or "M&M's", by the line containing the whole name
   ("7up", "7 Up 12 pk"). Connectors, pack numbers, units and brand alone do
   not qualify: a word directly after a number ("2 Liter", "2-Liter", "1
   Dozen") is a size, a lower-case word between capitalized ones ("Chile con
   Queso") joins the name, and in any case a word with a word on each side in
   both names, when it is all they share ("Arroz Con Pollo" and "CHILE CON
   QUESO"), only joins different names. Those weak overlaps are still
   offered, ranked after every real match (rc.8: the agent gets the top
   matches ordered by how much they match, not a filtered list). More
   shared name words rank first, then more weak words, then a product name the
   line covers more closely (an exact word over a plural that rewrites the
   stem, so "Pecan Halves" prefers Pecans to Half and Half), then a matching
   brand, then more containers, then name.
2. `purchases import plan.json --dry-run` gives the per-line report: product,
   purchase new or present, hand entries matched, Inbox containers to create.
3. `purchases import plan.json --expect-plan <hash>` commits one action with
   `food.purchase-import` provenance.

Idempotency uses a **generic source key `{kind, key}`**, with a stable provider
namespace and opaque per-line key. For example, a YNAB adapter may emit
`{kind:"ynab", key:"<transaction id>#<stable receipt-line id>"}`; other receipt
sources use their own kind and key without changing the interface. Line identity
must survive reordering/re-itemization, rather than being recomputed from mutable
values. A purchase is one line, not one transaction. Changed values under the
same source identity fail the dry run instead of duplicating. Retrying after an
Undo is a no-op, as designed.

**Undo: only `undo <actionId>`.** Retract one whole earlier action by this
agent installation, with current item revisions as above. Bulk edits and imports
undo as one unit across process restarts and preserve independent later
contributions (ADR0018 semantics). No partial field Undo, MCP per-session text
Undo stack, compensating text-revert option or snapshot overwrite is exposed.
Repeated Undo is an explicit already-undone/no-op result, not another retraction.

Whole-action Undo includes title/notes contributions when present. **This is a
required interface outcome, not functionality the current stores already
provide.** Native text Undo currently needs retained editor ownership and stack
order. Implementation must prove durable action-to-operation ownership and safe
selective text retraction across short-lived CLI processes using supported
mechanisms. It must preflight the entire action and append nothing if any part
cannot be undone (`undo_unavailable`), rather than silently undoing only non-text
fields. This limitation blocks claiming full action parity until resolved; it
must not be hidden by keeping an MCP session alive (section 9).

The agent cannot undo another writer's actions (Food already enforces same-writer
retraction; apply the same restriction to Tasks). The GUI's session toolbar Undo
does not gain ownership of agent actions. People can edit them or ask the agent
to undo them; browsable cross-writer audit was outside the agent-interface release.
The separately commissioned read-only [Activity log](activity-log.md) supersedes
that audit exclusion only; cross-writer Undo remains excluded.

## 7. Concurrency, versions, packaging

- **Same machine as a GUI.** Each has its own profile and installation, so there
  is no shared lock. Each appends only to its own `.applog`, and each sees the
  other's writes through ordinary admission (the GUI's folder watcher picks them
  up within the debounce or the 15 s fallback poll). Sharing a package does not
  share the writer identity: independent processes sharing one log could race its
  own-writer append sequence/hash-chain head and private recovery state; a lock
  alone would not supply native text-actor/Undo ownership. Use the existing text
  actor allocation rules per installation and editing allocation, never a cloned
  actor or GUI session. Profile locks serialize same-identity calls while
  distinct identities admit each other's writes normally.
- **Same agent profile.** `ProfileLock` is exclusive and non-blocking. The CLI
  retries for up to `--wait 30s` (agents run calls in parallel), then exits with
  `profile_in_use`. A CLI must never point at a GUI's profile.
- **Versions.** The CLI is built and released with the app. It reads with the
  current decoders, so newer history (an unknown family or revision) stops it with
  exit code 3 / `update_required` and no write, exactly like the app. Its private
  profile follows the app's rules: no downgrade, and future schemas fail closed.
  The CLI's own output is versioned separately (`"v":1`). Within v1 it changes
  additively; renames and removals bump it.
- **Errors.** Stable JSON error kinds and exit codes: `not_found`, `ambiguous_id`,
  `validation`, `stale`, `plan_changed`, `update_required`, `profile_in_use`,
  `history_damaged`, `undo_unavailable`, `write_pending` (retry the same command).
- **Packaging (accepted).**
  - Linux: GUI and headless executable in the **same existing Flatpak**.
    Invoke `flatpak run --command=tandemlog-cli com.reddraggone9.tandemlog` with
    CLI arguments appended. The default app command still opens the GUI.
    Package sqlite3 and the text engine for both entry points; do not require
    GTK/display initialization for CLI calls.
  - Windows: `tandemlog-cli.exe` inside **both the existing installer and ZIP**,
    alongside its native libraries, with the same release version as the GUI.
  - **No additional tarball, download, package or independently updated CLI.**
    Android has no CLI entry point.
- **Install on Bender.** Install/update the ordinary Flatpak once, run its
  second command headlessly, select Vex's private profile and `init` it against
  the synced workspace. This does not initialize or reuse a GUI profile. Verify
  sandbox workspace access and native-library loading during implementation;
  neither requires a separate archive or a running GUI. Updates deliver both
  executables together; newer unsupported history still fails closed.

## 8. Testing and the performance gate

- **Parity test.** A test enumerates the app's user-facing action set (store
  command entry points used by the UI) and fails if any lacks a registry command.
  This keeps "every user-facing write" true as the app grows.
- **Golden outputs.** Text and JSON for list, search, show and context on the
  synthetic fixtures (including `test/fixtures/food-products/`), with limits,
  cursors and truncation.
- **Process tests.** These run the built executable against temporary
  workspaces:
  - The CLI and a second installation (a stand-in for a GUI) write
    concurrently, and each sees the other's writes.
  - `--dry-run` appends no bytes; all existing-item writes reject missing/stale
    revisions; bulk/merge/import reject missing or changed plan hashes.
  - Request-ID retry doesn't duplicate.
  - Whole-action Undo (including mixed text/non-text) works across a restart,
    preserves peer contributions and repeated Undo is a no-op. An unavailable
    text retraction refuses the whole action with unchanged canonical bytes.
  - Several agent identities on one host use distinct profiles/logs; same-profile
    parallel calls serialize or fail without chain/text-actor collisions.
  - A newer-format fixture gives `update_required` with unchanged bytes.
  - A crash mid-append recovers.
  - Reads leave the workspace and the profile byte-identical, open the real
    profile (no copy) and keep no file.
  - An MCP `initialize` / `tools/list` / `tools/call` smoke test.
- **Future CI/native acceptance.** Build and smoke-test on hosted Linux and
  Windows runners (mandatory correctness). Exercise the packaged Flatpak second
  command without a display, Windows installer and ZIP, per-agent profile
  selection, sandbox workspace access and native-library loading. These are
  future implementation gates; no CI or benchmarks run for this design change.
- **Performance.** The CLI reuses already-budgeted store paths. The
  `WorkspaceSession` extraction changes the app's open/command path, so the RC
  gets the normal reference qualification under unchanged budgets. Before
  implementation acceptance, register new CLI/MCP actions and intended
  responsiveness budgets under the existing performance coverage contract.
  Cold-open+list and purchase-import apply need measurement coverage; whether
  additional CLI-specific timings are advisory or mandatory is an implementation
  gate question, not permission to waive existing budgets.

## 9. Settled requirements and implementation questions

**Settled (the household's accepted direction, 2026-10-28):** separate headless Dart
`tandemlog-cli`, CLI and stdio MCP using shared domain commands, shipped together
with the GUI in Flatpak/Windows installer/Windows ZIP; no extra download. One
installation/private profile/log per agent identity, not per host, without an
agent-count cap or GUI log sharing. Whole-action `undo <actionId>` only; required
revisions for every existing-item mutation; required plan hashes for
bulk/merge/import; generic `{kind, key}` source identity. Implement on a separate
release line only after Food products is stable, not during RC.2 qualification.

**Implementation questions to resolve on that later line (not requests to
re-approve the direction):**

1. Prove the pinned Dart/native-assets build and library path injection on both
   platforms, including headless Flatpak launch and sandbox folder access.
2. Choose per-agent profile paths/selection in Flatpak and Windows, with explicit
   isolation from the GUI, no accidental identity cloning and profile locks.
3. Extract shared workspace sequencing/read-only open without changing GUI
   semantics. Determine how private disposable caches can refresh while reads
   keep durable workspace/profile state unchanged; qualify changed hot paths.
4. Prove whole-action text Undo across process restarts and after intervening
   peer edits, including crash-safe all-or-nothing preflight. Current native
   session-bound Undo is insufficient. If this cannot be achieved under the
   existing canonical semantics, stop and record the blocker: do not weaken Undo,
   fabricate a compensation or introduce a format change under this acceptance.
   Any necessary durable-format change needs its own compatibility design and
   explicit decision under the one-release format rule.
5. Finalize canonical revision/plan hashing, multi-item dependency scope, action
   receipt persistence and retry behavior (including already-undone actions).
   Admission plus validation must be serialized with the append; peer arrivals
   after that boundary remain ordinary concurrent contributions, not a promise
   of distributed locking.
6. Set CLI-specific timing coverage/budgets under the performance contract before
   accepting implementation. Existing mandatory GUI/store budgets stay intact.

Rejected alternatives: an HTTP server inside the GUI (running app and network
access/auth needed); a Python canonical writer (duplicates semantics and violates
no-direct-writers); a headless Flutter mode (unneeded GUI dependency); shared
GUI/agent writer state (chain/recovery/text ownership coupling); and a separate
Linux tarball (extra installation/update path). Revisit only if implementation
evidence invalidates the accepted approach, documenting the tradeoff first.

## 10. Not in scope

Notifications or background alerts (Running low stays in the app; Vex can run
`products list --running-low` on its own schedule); a network API; signing agent
writes; settings changes; any canonical format change.

## 11. Implementation (2026-10-29)

Code: `lib/agent/` (registry, CLI, MCP, commands), `bin/tandemlog_cli.dart`,
`lib/application/workspace_session.dart` (the app's open sequence, now shared),
`lib/food/food_rows.dart`, `lib/platform/host_zone.dart`, `tool/build_agent_cli.py`.

**Section 9 answers.**
1. *Build and packaging.* `dart build cli` with the pinned SDK; the tool lays out
   `bin/tandemlog-cli[.exe]` beside `lib/` (SQLite native asset plus the app's own
   text library, copied byte-for-byte) and loads the text library by explicit
   path. Flatpak: `/app/tandemlog-cli`, command `tandemlog-cli`. Windows: `cli\`
   inside the Release bundle, so the installer and ZIP carry it unchanged.
   Hosted CI (`validate.yml`) builds and smokes it headlessly on both
   platforms on every push, including one Windows call without `--tz` and a
   Flatpak call against a host folder granted with `flatpak override
   --filesystem`; it shipped in the Flatpak, installer and ZIP of 2026.10.10. Windows reads the
   zone through `GetDynamicTimeZoneInformation` and the system ICU, as the app
   runner does.
2. *Profiles.* `TANDEMLOG_CLI_PROFILE` (or `--profile`) names a profile under
   `<XDG_DATA_HOME>/com.reddraggone9.tandemlog-agents/` (Flatpak: the app's
   sandbox data directory; Windows: `%APPDATA%\com.reddraggone9\tandemlog-agents`)
   or gives a path; default `default`. `TANDEMLOG_PROFILE` is never read. A
   profile is accepted only with its agent marker file, so the CLI cannot
   open an app profile. `init` holds the identity lock throughout and refuses a
   non-empty directory, so concurrent inits of one profile yield exactly one
   identity; if it fails before its join is written it removes only the files
   it created, and once joined the profile is kept.
   An OS lock (`agent.lock`) serializes one identity; `--wait` (default 30 s).
3. *Read-only open.* Reads open the real private profile in scratch mode under
   the identity lock, held until the read closes, and open the workspace
   through a folder that refuses every write; anything that would need to write
   fails as `write_pending`. Reads leave the workspace and the profile
   byte-identical (tested), make no copy of the profile and keep no file
   (SQLite's empty `-wal` is removed at close; one a killed read leaves is
   removed by the next open). Reads skip shared-text initialization
   and the occurrence migration; the next write runs them, as the app's open
   does. Refused writes leave canonical bytes unchanged.

   A read cannot simply open the profile's SQLite file read-only: the profile
   is the agent's warm projection cache, and opening a session refreshes it
   (observed workspace heads, history records and Task/Food projections
   admitted since the last write, clean-cache markers) and then queries those
   tables. Scratch mode (`LocalProfileDatabase.open(scratch: true)`) lets the
   refresh happen without persisting it: the file is opened without create,
   one outer transaction holds every change, dirty pages stay in memory
   (`cache_spill=OFF`, in-memory temp storage), the connection's commit hook
   refuses every commit as a backstop, and close rolls everything back. A
   non-empty WAL left by an interrupted writer is left as found (no checkpoint
   at close); the empty WAL a killed read leaves is removed by the next open. A
   profile still in rollback-journal mode is refused as `write_pending`. The
   stores' own `BEGIN`/`COMMIT` become bookkeeping inside the outer transaction
   (`ScratchDatabase`): a `ROLLBACK` with nothing to undo is exact, and one that
   would have to undo changes stops the session (every later statement fails)
   rather than continue on a half-rolled-back view. SQLite savepoints per store
   transaction were tried and rejected: every statement walks the in-memory
   journal of pages changed so far, which made a large refresh about 2.4 times
   slower than the copy. Transactions whose body can only throw (the text
   validation that is always rolled back) and the stores' named savepoints are
   real savepoints; both are short.

   *Refresh.* Because a read keeps nothing, it re-admits everything that
   arrived since the agent's profile was last written: on Vex's profile two
   days after its last write a `tasks list` took about 2.8 s against 0.5 s on
   a fresh cache (most of it the refresh of history and projections), and
   same-identity calls wait for each other meanwhile. `refresh` (a setup
   command, not an MCP tool) opens the workspace read-only exactly as a read
   does, but opens the profile normally, so the refreshed cache is committed
   and sealed at close; it writes only the agent's own profile and reports the
   record count and its time. On that profile: refresh 2.6 s once, then reads
   about 0.53 s; a refresh of an already fresh cache about 0.5 s and 0.24 MB
   written. Hosts run it on a timer (Vex on Bender: every 15 minutes, skipped
   when no workspace file changed since the last refresh).
4. *Text Undo.* As proven: one deterministic Undo allocation per agent writer
   and field context; the native document is rebuilt from the canonical lineage
   with own edits as owned receipts, peer packets as remote updates and own
   earlier Undos regenerated and byte-compared. The compensation is one
   `task.textEditUndone`. Inherited (recurring-successor) multi-context lineages
   and creations are refused whole as `undo_unavailable`. Tested across fresh
   opens with another agent's concurrent edit.
5. *Revisions and plans.* A task's or checklist item's `rev` hashes its sorted
   admitted event IDs. Food revisions hash projected state: a container's
   projection; a product's name, brand, size, links and minimum; a merged-away
   product's alias and root; a purchase's values. This is a recorded deviation
   from the feasibility note (see below). Each write checks the revisions
   before it starts and again inside the store's serialized append, after fresh
   admission (`canCommit` on Task `complete`/`reopen`/`command`/bulk/move,
   `addChecklistItem` (parent and anchor), Task and Food `undoOperations`, and
   Food `remove`/`restore`/`changeDetails`). A dry run executes the command
   against the profile opened in scratch mode (item 3) and a copy-on-write view
   of the workspace (only the files the command writes are copied, into a
   private folder inside the agent profile, `dry-run/`) and reports the
   effects: changed fields, task moves (with the task each now precedes),
   product changes including merges (`mergedInto`), and purchases.
   Only the holder of the identity lock uses `dry-run/`, and taking the lock
   removes one a killed dry run left, so its copies never outlive the next
   call; it is removed before the lock is released.
   `planHash` binds command, arguments and effects without clock readings; purchase imports also bind exact plan-file bytes, read once for the preview and commit.
   Bulk edit/move/delete, multi-container Food edit/remove/restore,
   product-changing Food edits, merges and purchase imports re-run the dry run
   under the held identity lock and commit only on a matching `--expect-plan`.
   That re-run plans on a worker isolate beside the real open (see the
   performance gate's planned-commit note); two connections cannot share the
   profile's exclusive lease, so the worker plans on a private in-memory
   snapshot of the profile (SQLite backup API, no file; about 15–40 ms for a
   26 MB profile) and the real open starts as soon as the snapshot has released
   the file. This is the one remaining copy of the profile, in memory and only
   for planned commits; nothing outlives the process.
   The commit then appends only while the workspace still has exactly the
   observed state the plan was computed from (tasks, order, containers,
   products, purchases, manifest, writer and canonical history heads), checked again inside the append; any change in
   between gives `plan_changed` and a retry re-plans. Undo takes `--rev` for
   every task, checklist item, container, product and purchase the action
   changed (`none` for a target that no longer exists); each write result
   prints the complete Undo command with current revisions.
6. *Performance.* Registered (merged from `vex/agent-perf-coverage-20261029`):
   eight `agent.*` labels with budgets declared before measurement — reads
   400ms median/600ms maximum, single writes and whole-action Undo 500/750,
   dry runs and the two-line purchase import 700/1000 — on all three shapes,
   with startup-class growth rules
   ([performance gate](performance-gate.md#agent-cli-prospective-coverage-2026-10-29)).
   After the fixes recorded there, every label meets its budget on dense-1
   and dense-2; on dense-food single writes (complete, text edit, its Undo)
   miss their 500ms median by 3–17ms and the planned purchase import its
   700ms median by about 100ms (warm history open plus close-time seal; the
   import opens twice). The ~300-writer refresh case from the writer-cap review
   is not registered yet. The `WorkspaceSession` change to the app's open
   path and these storage changes passed the normal reference qualification
   (`50a8ca56`) before 2026.10.10 shipped.

**Differences from sections 4–7.**
- MCP opens the workspace for each tool call and closes it, instead of keeping
  it open for 60 s: simpler, no idle work, peer arrivals admitted per call.
  The server keeps only the decoded history between calls, so a call decodes
  just the rows stored since the previous one
  ([history store](history-store.md#repeated-opens-in-one-process)); a
  one-shot CLI call decodes the whole stored history (split across up to four
  workers). Scripts that make many calls in a row are cheaper through MCP.
- `tasks bulk-move`, `people add`, `products search` and `refresh` (item 3)
  exist in addition to the listed commands; device name stays a device setting (`init --name`).
- `food move-some` names the row by any of its containers (`--if-rev` of that
  container) and moves the row's first `--count` current containers, as the
  page does at Move time. It always needs `--expect-plan`, because the command
  rather than the agent picks the containers; the dry run lists them. One
  Location `changeDetails`, one action, one Undo.
- Undo of a creation is refused; delete the item instead. Undo of an Undo is
  refused (`undo_unavailable`); repeat the change instead. Neither is
  advertised in write results.
- `purchases import` follows the general plan contract: its dry run runs on the
  copy-on-write view, a missing `--expect-plan` is `validation`, and `planHash`
  binds the import's effects (the plan file's own hash is `importPlanHash`).
  `purchases plan` never overwrites a file without `--force` and never writes
  inside the workspace folder.
- Food revisions are projected-state hashes, not admitted operation IDs (the
  feasibility note asked for operation IDs). Consequence: a change that
  restores an identical projected state keeps the old rev (ABA), so a write
  holding that rev proceeds. Tasks and checklist items use operation IDs; a
  task's rev also covers its checklist items' operations, because completion
  reads the checklist (a peer checklist change makes `--if-rev` stale). That
  includes items a recurring successor inherited from its predecessor's
  completion, and that completion itself. An inherited item's own rev also
  covers the completion that seeded it: after Undo of a completion, an edit of
  the predecessor's item and a new completion, the copy keeps its deterministic
  ID but gets a new rev, so a write holding the old one is `stale`. Consequence: any checklist change,
  including the agent's own tick or one made in the app, makes earlier task
  revs stale for edit/move/delete/complete and for task-level Undo commands
  issued before it; checklist writes return the parent's new rev in
  `affected`.
- Output is capped at 32 KB of UTF-8 in text, JSON and MCP; dropped rows are
  reported (`truncated`, `shown`) and `next` resumes at the first dropped row.
  A dry run's rows are its `effects` (`planHash` still covers all of them;
  `--format jsonl` lists every one). `media list`'s rows are its `members`
  (JSON truncates them, jsonl streams them; `owners`, `excluded` and the
  rest come on every JSON page).
  A Food row too large on its own (many containers) is returned with its
  container list cut (`membersShown`); `next` resumes inside that row and the
  following page says `containersFrom`. That cursor is bound to the row; if
  rows before it changed so another row now sits there, that row starts from
  its first container (container changes inside the same row can still shift
  members, as rows shift between pages). In text a row lists at most 500
  container IDs (`+N more; --format json pages them`), so a text row always
  fits and its cursor advances. Oversized non-list envelopes (for example a
  very long `runningLow`) are not yet bounded: if even one container does not
  fit beside them, the cursor restarts the row instead of advancing (rare;
  tracked). If rows before a bound row are removed so it moves earlier, the
  cursor's offset lands on the following row, which restarts at its first
  container; the moved row's remaining containers are not shown in that
  pagination (the same class as row-offset skips; read again to see them).
  A cursor that is not valid for this command says so (`validation`); start
  again without `--cursor`.
- `planHash` and `rev` are 8 hex characters of sha256 (32 bits). The commit's
  real state binding is the full-length input hash checked inside the append;
  a full-length planHash is a candidate for a later output version.
- A partial `tasks bulk-edit` or `tasks add` (some tasks committed) returns its
  actions with `partial: true` and the failure, and exits with that failure's
  code; a capture that wrote nothing fails with its error.
- MCP marks deletes, removes and merges `destructiveHint` (also `food edit`,
  which may merge products, and `undo`, which may remove what it added); malformed JSON-RPC
  messages (batches, non-object params) get errors and the server keeps going.
  Unexpected failures use kind `internal` (exit 2), outside the section 7 list.
- `init --person` sets the default assignee; captures otherwise need `--for`.
- Schedule arguments are declared once (`scheduleArgs`, one per
  `TaskSchedule` field the task editor sets) and both `tasks edit` and
  `tasks bulk-edit` take all of them, as the single and bulk editors do
  (before rc.6 bulk-edit had only Start/Due dates and times). Sort-date bounds are
  `--due-min-days` / `--due-max-days` (whole days 0–365000, or `none`),
  and the text task line shows them (`Sort-date bounds min 0 max 7 days`).
- Exit codes: 2 validation/undo_unavailable/other, 3 update_required,
  4 profile_in_use, 5 history_damaged, 6 stale/plan_changed, 7 write_pending
  (also a peer's write arriving mid-command, or a peer's action waiting for a
  record it depends on to arrive by folder sync: retry the same command),
  8 not_found/ambiguous_id.
- The registry is checked against the app's store calls by
  `test/agent_parity_test.dart`, and field by field against the editors:
  every `TaskSchedule` field on `tasks edit` and `tasks bulk-edit`, the Food
  row editor's fields on `food edit`, the product fields on `products set`.
- Count-only writer ceilings were removed (feasibility record); workspaces with
  more than 256 installations need every device on this release or newer.


## Media

Released in stable 2026.12.1 (format r2, [media.md](media.md)). An
agent's use: read a person's In progress, Ongoing, Backlog and Finished,
list and run progress, HowLongToBeat, goals, verdicts and notes for picks;
write imports, outside-source facts and edits. Command names may have three
words (`media list add` is tried before `media list <name>`; a list literally
named "add", "edit" or "member" is addressed by ID). Entries, lists, runs and
slots resolve by ID, unique 8+ character prefix or whole title or name (a run
as `<list name> <queue>`), ignoring case; when nothing has that exact name,
accents are ignored too (`--series pokemon` finds Pokémon). Ambiguity is
`ambiguous_id`.

**People.** `--for <person>` (name or ID) chooses whose view or playthrough a
command means; without it the person this profile opens as (`init
--person`). With neither, commands that need a person fail with
`validation` naming `--for`; there is no built-in person. `--who`,
`--watcher` and `--owner` take people the same way; `--with` is free text
for people outside the household.

Reads (MCP `readOnlyHint`), all with `--format json`:
- `media inprogress [--for]`: company `groups` (`company`, `title` such as
  "Solo", "I play, <name> watches", "<name> plays, I watch", "Together",
  the app's words, `rows` with the
  playthrough and `activity`), Ongoing games with open objectives included;
  `openSlots` with `candidate` and `run`.
- `media ongoing [--for]`: Ongoing games with no open objectives.
- `media backlog [--for] [--queue Solo|Together] [--limit] [--cursor]`: the
  queue's visible rows top first: `entry` or `run` (with `done`, `total`,
  `nextEntry`), `saved`, `position`.
- `media finished [--for] [--dropped] [--limit] [--cursor]`: finished (or
  dropped) playthroughs newest first.
- `media show <entry> [--for]`: compact facts plus `display`, `manual`,
  `auto` (by source), `sources` (which source shows each field), `syncedFrom`
  (source records verbatim), playthroughs (with names and hours), add-ons with
  decisions, versions, matches, notes, owned copies and list positions.
- `media search [query] [--type] [--max] [--for]`: title, part-of, notes (its
  playthroughs' too, whoever plays) and developer.
- `media lists [--for]`, `media list <list> [--for] [--limit] [--cursor]`:
  progress for the person (`done`, `total`, `nextEntry`; shared lists count a
  member done when finished together or by each owner, with per-owner
  `progress` on each member), members in order (paged), excluded (every
  page), `hiddenByFilter`, notes and the list's runs. The Next is
  `nextEntry` because `next` is the paging cursor in every agent output.
  `--full` (rc.7) gives each member as `media show` does (ids, both layers,
  notes, playthroughs), so an export of a whole list is one read
  (`--format jsonl --limit N` streams the members) instead of one
  `media show` per member.
- `media sources`: source records, and which settings are set (true/false;
  never a value).
- `media owned-unplanned [--for] [--limit] [--cursor]`: the app's **Owned,
  unplanned** view (design/media.md §13): entries the person owns (a
  person's copy, or a source's copy of their account or of no one's) that
  are on none of their plans, A–Z ignoring a leading "The"; entry rows.
- `media platforms [query] [--limit] [--cursor]`: IGDB's platforms as the
  app bundles them (`snapshot` date; rows `id` `igdb:<n>`, `name`, `short`,
  `abbreviation`, `alternatives`); a query matches any of those names.
- `media catalog resolve --igdb <id>[,<id>…] …`: for IGDB game ids (up to
  2,000), what the app counts each as, by its own version rule (a remaster,
  port or edition folds into its original): `found`, `name`, `gameType`,
  `original` (id), `originalName`, `originalType`, `version` (original ≠ the
  id), `neverShown` (bundle, pack, mod, update, fork), `addon` (DLC,
  expansion), `key` (`catalog:igdb:<original>`) and `entry` (that derived
  entry ID). Uses the synced IGDB key (or the `media fetch` environment
  variables); writes nothing.

Entry rows carry `rev` (8 hex), and for a person `state`, `playthrough`,
`goal`, `slots`, `planned` (a planned playthrough of theirs) and
`replayPlanned` (one of something they already did; rc.12: a planned first
playthrough read as a replay), `activity`; plus released, target,
version, `hltbMainHours`/`hltb100Hours`, `metacritic`, `lastPlayed` (as
the app shows it: the latest of the sources, a person's date and the
person's playthroughs' ends and starts, everyone's without `--for`) with
`lastPlayedFrom` (`source`, `finished`, `dropped`, `started`, `person`) and,
for a source, `lastPlayedSources`, `playHours`, `objectives`, `episodes`, `watched` (by name, worked out from the episodes watched), `owned` (people's
copies, `Wii (physical, <name>)` when one person's), `ownedAuto` (the copies each source reports: `{source: [{platform,
platformIgdb?, format, via?, person?}]}`, person by name), `owns` (any
copy), lists, `undecidedAddons`, `needsMatch`. Playthroughs and
`ownedItems` carry `platformIgdb` when the platform was picked from IGDB's
list, and `person` (ID) with `owner` (name) when the copy is one person's.

Writes (dry run, one action, result with `actions`, `affected` revs and
`tandemlog-cli media undo <action>`):
- `media add <title> [--type] [--part-of] [--addon-of <game>] [--added] [--for] [--queue
  Solo|Together|none] [--bottom] [--list …] [--set field=JSON …]
  [--request-id UUID]`: lands at the top of the person's Solo queue unless
  `--queue` says otherwise; with `--addon-of` (the game it is DLC of) in no
  queue. With `--set ids.igdb=…` too it gets the entry `media addon` would
  make, and is refused when an entry has that id.
- `media edit <entry> [--title] [--type] [--part-of] [--addon-of <game>|'']
  [--added] [--set …]
  [--use-auto field …] [--version <id>|none] [--counts-for true|false]
  [--delete] [--if-rev]`: manual layer; `--use-auto` removes a manual value
  (`ids.<key>`, `watches.<person>/<day>[/s1e3]`, `playHours.<person>` for one
  key). `--set playHours.<person>=3.5` is one person's hours, `--set
  playHours=3.5` everyone's (design/media.md §3 "Whose play").
- `media start <entry> [--for] [--who …] [--watcher …] [--with] [--goal]
  [--date] [--platform] [--slot …] [--ongoing] [--if-rev]`: one run per
  company can be going at once (a solo and a together run of one game,
  design/media.md §3 "Runs at the same time"); a start with a company that
  is already running reuses it; with no `--who`/`--watcher`/`--with` the
  planned playthrough starts (unless its company is running), else a solo
  run; `media finish <entry> [--for]
  [--date] [--level] [--verdict] [--hours] [--platform] [--playthrough]`
  (with none active, records a dated finished one); `media watched <entry>
  [--for] [--who …] [--episode s1e3|s1e1-s1e8 …] [--not] [--date D|undated]`
  (films and shows have no Start, rc.8: a film or Episode entry is a finished
  viewing, finishing a planned one; a show or season takes the episodes
  themselves, rc.13, never a count, `--not` takes them back, and the last one
  also finishes the viewing); `media drop <entry>
  [--for] [--date] [--playthrough]` (a season watched as part of its show drops
  the show, and the answer names it); `media plan <entry> [--for] [--who …]
  [--watcher …] [--with] [--goal] [--slot …] [--platform]
  [--platform-reason] [--run]` (the next playthrough: a replay or a first go;
  planning again keeps platform, reason and run unless given, empty clears;
  `--run` names the run a replay is for, rc.12); `media goal <entry> <goal> [--for] [--playthrough]` (an Ongoing
  game gets a finish line). Finish, drop and goal refuse without
  `--playthrough` while the person has several runs going (`media show`
  lists them under `runsInProgress`; `media inprogress` has a row per
  run); `media played <entry> [--for] [--date]` (manual last played; of a game that
  person's own). Dates take
  YYYY, YYYY-MM or YYYY-MM-DD.
- `media playthrough edit <entry> <id|new> [--state] [--who …] [--watcher …]
  [--with] [--goal] [--started] [--finished] [--level] [--verdict] [--hours]
  [--platform] [--platform-reason] [--slot … | --no-slots] [--delete]`;
  `--hours unknown` clears the hours, as `unknown` clears a date;
  `--platform-reason ""` clears the reason. `media show` lists a
  playthrough's `platformReason` only when it has one. A reason needs a
  platform (refused without one); clearing the platform clears it.
- **Platforms** (design/media.md §2): `--platform` (start, finish, plan,
  playthrough edit, owned) takes `igdb:<id>` or a name, short label,
  abbreviation, alternative name, half of a "/"-joined name (`Genesis`) or
  alias of exactly one IGDB platform (case-insensitive; precedence id >
  name > short label/abbreviation > alternative name > joined-name half >
  alias, refused only on a tie within a tier) and
  stores the IGDB name with its id; anything else is refused (`validation`,
  `details.candidates`: up to 5 nearest). `--platform-text "<text>"`
  stores a platform IGDB lacks, as typed, with no id (not with
  `--platform`). `--platform ""` clears.
- Notes (rc.7; design/media.md §2 "Notes": one undated Markdown field per
  entry, per list and per playthrough, merging concurrent edits like task
  notes): `media notes get <entry> [--playthrough <id>] | --list <list>`,
  `media notes set <entry> [--playthrough <id>] | --list <list> (--text
  <whole text> | --append <text>)` (`--append` adds after a blank line).
  What is about one run goes on that playthrough, what is about the game on
  the entry. `media show` gives `notes` as the entry's text, and each
  playthrough its own `notes` when it has any. `media owned <entry> [--id]
  [--platform] [--copy-format physical|digital] [--via] [--owner <person> |
  --shared] [--delete]`. `--owner` / `--shared` say whose copy it is
  (design/media.md §13 "Whose copy"); a new copy without either is the
  profile's person's (shared when the profile opens as no one); an edit
  without either keeps it. Both at once is refused. `--addon <name or
  catalogue id>` puts a new copy on that add-on of the game, making its entry
  when it has none (any name; design/media.md §3 "Add-ons"); `media show`
  lists a game's as `addonEntries`.
- `media addon <entry> [--decide <add-on>=included|skipped|undecided …]
  [--leave-off]`: one action; including an add-on creates its entry.
- Queue commands act on the person's Solo queue or on the household's one
  shared Together queue (design/media.md §3 "Queues"): `--for` only names
  whose view it is, and the first Together row starts the queue for all
  workspace people. Run JSON names `people` (the Solo person, or the
  Together queue's people).
- `media queue add <entry|run> [--queue] [--for] [--bottom] [--saved]`,
  `media queue move <row> [--queue] [--for] (--to top|bottom | --after <row>
  | --before <row> | --to-queue Solo|Together)` (`--to-queue`: the row menu's
  Move to Solo / Move to Together, to the top of the other queue as one
  action; a run moves with it and changes owner; `--queue Together --to-queue
  Solo` also takes a viewing or playthrough in progress that is shared, with or
  without a row: it becomes `--for`'s own), `media queue remove <row> [--queue] [--for]`, `media
  queue saved <row> on|off [--for]`. `queue add` of an entry already done
  in that queue (whose row would stay hidden) also plans its replay, as the
  app's Add to Solo / Add to Together do (design/media.md §12).
- `media run add <list> [--queue] [--for] [--goal] [--include …] [--exclude
  …] [--key]` (row at the top of the queue), `media run edit <run> [--goal]
  [--scope all|chosen] [--include …] [--exclude …] [--last …] [--in-order …]
  [--delete]` (`--last` saves a member for last: it stays in the run and its
  count, and Next passes over it until nothing else is left; `--in-order`
  puts it back; rc.11, design/media.md §3).
- `media list add <name> [--kind] [--notes] [--owner …] [--key]`, `media list
  edit <list> [--name] [--kind] [--notes] [--owner … | --no-owners]
  [--delete]` (deleting removes its runs; `--notes` sets the list's notes
  field, merged like `media notes set --list`), `media list member <list> <entry>
  [--remove] [--excluded true|false] [--after <entry> | --top]`.
- `media slot add <name> [--for] [--position] [--candidates tags|series]
  [--series <list>] [--key]` (`--key` derives the ID, so a retry is a no-op;
  `--series` makes a series slot that follows that Series list; a series
  slot is refused without one);
  `media slot edit <slot> [--name] [--position] [--candidates tags|series]
  [--series <list>] [--delete]` (a series slot from before the series was
  required can be renamed, moved or deleted as it is; `--candidates` or
  `--series` must leave it with a series). `media inprogress` gives an open
  slot's `follows` list ID (absent for such an old slot) and prints open
  slots at the end of Solo, as the app does.
- `media source set <key> [--name] [--description] [--schedule] [--notes]
  [--last-run ISO] [--last-change ISO] [--status]`: an outside source
  registers and updates its own record (shown verbatim on the entry page);
  writes only fields that differ; `igdb`, `tmdb` and `import` are the app's.
- `media auto <entry> --source <key> [--set field=JSON …] [--clear field …]
  [--replace]`: automatic facts from one source; never changes a manual
  value; writes only real changes (`(nothing to change)` and no action
  otherwise). **Owned copies a source reports**: `--set
  owned='[{"platform":"PC","format":"digital","via":"Steam","person":"<name>"}]'`
  (1–20 copies; `platform` resolved like `--platform` into name +
  `platformIgdb` when it names one IGDB platform, or `igdb:<id>`; `format`
  physical/digital/unknown, default unknown; `person` whose account it is,
  a name or ID, optional); `--clear owned` removes this source's copies.
  They never change the copies people entered (`media owned`).
- `media auto create --igdb <id> --title <name> --source <key> [--type]
  [--set field=JSON …]`: creates the entry for an IGDB game the way
  catalogue fill does: automatically (no Undo; in the app's Activity as an
  automatic change), ID derived from `catalog:igdb:<id>` (so a later fill
  or another device's Add converges on it), `ids.igdb` as the catalogue's
  link, and this source's `--set` values. Results carry `status`:
  `created`; `exists` (only the values are written, if they differ); or
  `deleted` (that entry was deleted by a person: nothing is written, it is
  never recreated). Give it the original game (`media catalog resolve`);
  run `media fetch` afterwards to fill cover, dates and platforms.
- `media setting set <name> (--value-file <path>|- | --remove)`: a synced
  setting (`igdb.clientId`, `igdb.clientSecret`, `tmdb.apiKey`). The value is
  read from a file or stdin, never from the command line, and never appears
  in any output: results, dry runs (which show `set` and a digest), `media
  sources` and history name only the setting.
- `media import <plan> --dry-run`, then `--expect-plan <planHash>`: a
  [Media import plan](media.md#5-import-plan) version 2; each plan action is
  one action (and one Undo) with `media.import` provenance; people in the
  plan are names that must each match one person here; the result lists
  every step as `written` or `present`. The plan bytes are read once per
  command; the plan check binds the state before the first action.
- `media undo <action>`; the generic `undo` routes Media actions here.

`--set` takes layer fields as JSON (`target="100%"`, `released="2006-11"`,
`genres=["RPG"]`, `hltbMainHours=28.5`, `playHours=12`, `metacritic=87`,
`objectives={"open":3,"label":"Plan"}`, `lastPlayed="2026-12-01"`,
`ids.igdb=1036`, `watches.<person>/2026-12-21/s1e3=true`, `owned=[…]`); hours become whole minutes. MCP marks
every Media tool that can delete, remove, clear or replace what a person
entered destructive: `media edit`, `notes set` (replaces or clears the
notes), `playthrough edit`, `owned`,
`queue remove`, `run edit`, `slot edit`, `list edit`, `list member`
(`--remove`), `auto` (`--clear`, `--replace`), `setting set` and `media
undo`.
