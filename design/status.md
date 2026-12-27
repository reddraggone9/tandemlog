# Development status

Current state only (checked 2026-12-26 against release receipts and source).
The dated log of every earlier build, trial and checkpoint is in
[archive/status-history.md](archive/status-history.md), the prereleases of 2026.12.1 in
[archive/status-2026.12.1-prereleases.md](archive/status-2026.12.1-prereleases.md); per-release receipts are in
[releases.md](releases.md) and `evidence/`.

## Released

Stable **2026.12.1 / build 158** is Latest, published 2026-12-26 from `85f483cb`
(promotion of the accepted 2026.12.1-rc.26/build157). [Receipts](../evidence/stable-2026.12.1/README.md).
It contains, at feature level (first stable release in brackets):

- **Tasks:** quick capture into Inbox, one or several at a time; tags; separate
  start/due date rows with optional times; recurring schedules matched against
  Obsidian Tasks; one-level checklists with item notes and ordering;
  collaborative title/notes editing across devices; assignees, Search and Filter;
  Completed view and reopen; bulk selection and editing, kept across Search
  changes (2026.11.3); session Undo;
  exact completion instants ([ADR0035](decisions/0035-exact-completion-instants.md), 2026.10.7).
- **Food** (2026.10.4): physical containers with expiration, location and contents;
  product Keeps for and expiration/location suggestions (2026.11.2), Keeps for in years (2026.11.4);
  Stock/Inbox, Retained and Deleted views, undated food first (2026.11.3);
  responsive editor pane (2026.10.6);
  products and purchases, keep-in-stock minimums and Running low, receipt import
  into the Inbox (2026.10.9, [food-products.md](food-products.md)); row selection,
  bulk editing and Move some (2026.10.10, [batch-selection.md](batch-selection.md));
  tags with levels, in the editor, the filter and Search (2026.12.1).
- **Media** (2026.12.1): games, films, shows and books with playthroughs and viewings
  per person or together, In progress, Backlog and Finished, Slots, Lists, episodes,
  owned copies, notes, and the IGDB/TMDB catalogue ([media.md](media.md)).
- **Agent interface** (2026.10.10): desktop `tandemlog-cli` and its MCP server for
  Tasks and Food, and Media (2026.12.1); `refresh` and copy-free reads (2026.12.0) ([agent-interface.md](agent-interface.md), install in
  [packaging/README.md](../packaging/README.md#agent-cli-tandemlog-cli)).
- **Activity log** (2026.10.11, redesigned in 2026.11.0): read-only cross-device
  history with values, day headings and details; 2026.11.1 groups multi-item
  changes into one expandable entry and names store links ([activity-log.md](activity-log.md)).
- **Storage:** unified per-installation action history (coordinated cutover,
  2026.10.7, [ADR0031](decisions/0031-coordinated-unified-cutover.md));
  history format v6, slim records (2026.12.1, [ADR0039](decisions/0039-slim-history-format-v6.md));
  one app-wide local database; 2026.11.1 keeps the decoded history in SQLite for
  fast start ([history-store.md](history-store.md)) and shows an Update screen
  when another device wrote with a newer version.
- **Platforms:** owner-signed Android APK; Windows installer and portable ZIP;
  Linux Flatpak bundle ([packaging/README.md](../packaging/README.md)).

## Current prerelease

**2026.12.2-rc.4 / build 162**, published 2026-12-27 from `5d693281`. [Evidence](../evidence/prerelease-2026.12.2-rc.4/README.md).

2026.12.2 (build 163, in preparation, not published): the rc.4 app with only
version, metainfo and notes changed.

## Current release line

2026.12.1 promotes accepted rc.26 without application changes; builds 155 and 156 were
never published. Since 2026.12.0: the Media module, food tags, history format v6, faster
starts, fewer pauses while saving, and the agent commands for them. It is the first stable that reads
format v6, and the live workspace was converted on the day of publication. Signed
candidate, scripted exact Android and Linux upgrades from 2026.12.0 and rc.26 and
anonymous public checks passed. [Evidence](../evidence/stable-2026.12.1/README.md).

## Unreleased since 2026.12.1

In the prerelease 2026.12.2-rc.1: a show watched on after
a drop is In progress again; a planned show counts what its people watched from
the day they planned it ([media.md](media.md) "The day of planning"); when one drops
a show shared with someone, it waits in the other's Solo backlog too (taken back
in the next version, below); a save no
longer copies the large Food indexes or walks this installation's whole chain; the proof
that stored Task rows are right is written with each change instead of after it, so
a start without new records writes nothing and a kill right after a change costs no
rebuild ([history-store.md](history-store.md) "Task projection proof").

In the prerelease 2026.12.2-rc.2: a drop of what is shared leaves nobody a Solo
row, and Move to Solo is a menu entry ([media.md](media.md) "Move to Solo"); owned
DLC has entries of its own, shown on the game's page; a followed series keeps its own
games and leaves out guest appearances ([media.md](media.md) "Crossovers"); the first
action on an untouched repeating occurrence no longer checks the whole history
([task-latency-repair.md](task-latency-repair.md)).

In the prerelease 2026.12.2-rc.3: hours and Last played of a game are each
person's own ([media.md](media.md) "Whose play"); Move to Solo moves only what was
held, and a show only the other had begun stays in their Solo backlog
([media.md](media.md) "Move to Solo"). One new optional key, `personMinutes`: once
somebody sets hours by hand, an older install stops with the update message. No
conversion.

In the prerelease 2026.12.2-rc.4: the last episode after a drop finishes the
show for whoever watched it, also when only a source recorded it, and a show gone on
with after its Solo row was taken out is in the backlog again once it is stopped,
and a shared list's show is In progress also for the one who sees it for the first time
([media.md](media.md) "Watched out", "Watching without a run"); a tick of a repeating
task no longer indexes the task's history once per earlier occurrence
([task-latency-repair.md](task-latency-repair.md)). The history format is unchanged.

## Commands

The build needs Flutter 3.47.5 (pinned in `.github/actions/setup-flutter`) and the
Rust text engine (`.github/actions/setup-text-engine`, `tool/bootstrap_text_engine.py`).
These are the commands CI runs (`.github/workflows/validate.yml`), from the repo root:

```sh
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test integration_test tool bin
flutter analyze

# Unit tests and native workflows load the production text library by path.
python3 tool/build_text_engine.py --platform linux --output-dir /tmp/tl-native
export TANDEMLOG_TEXT_LIBRARY=/tmp/tl-native/libtandemlog_text.so
flutter test
python3 -m unittest discover -s tool -p 'test_*.py'

# Native Linux workflows (CI runs them as 4 shards).
xvfb-run -a dbus-run-session -- flutter test integration_test/task_flow_test.dart -d linux

flutter build linux --release
xvfb-run -a dbus-run-session -- python3 tool/measure_startup.py --workspace /tmp/tl-perf
python3 tool/build_agent_cli.py --platform linux --text-library build/linux/x64/release/bundle/lib/libtandemlog_text.so --output build/agent-cli
GRADLE_USER_HOME=/tmp/tl-gradle python3 tool/gradle_repository_policy.py install
GRADLE_USER_HOME=/tmp/tl-gradle flutter build apk --debug
flutter build windows --release   # on Windows
```

Run Linux integration tests and the Linux release build one after the other in a
checkout: they share `linux/flutter/ephemeral`. Release candidates, signing and
publication are workflow dispatches described in [releases.md](releases.md);
performance qualification is in [performance-gate.md](performance-gate.md) and
[performance-reference-qualification.md](performance-reference-qualification.md).

## Known limitations

- Workspaces last written by 2026.10.6 or earlier need the offline coordinated
  conversion before 2026.10.7+ opens them; the app cannot convert them. The same
  holds for workspaces last written by 2026.10.7 to 2026.12.0 (format v5) and 2026.12.1.
  Installations older than the newest writer's format stop with "Update the app".
- Canonical history records the writing installation, not the active person:
  the Activity log shows the device only, and names are advisory, not
  authenticated. Undo covers only this session's own actions.
- Unsaved drafts and unfinished Save/import intent live in memory only; they do
  not survive the app being closed ([ADR0031](decisions/0031-coordinated-unified-cutover.md)).
- One shared household space; private spaces, games and nutrition logging are
  deferred ([future-modules.md](future-modules.md)); time tracking was dropped.
- Platform evidence limits: Android acceptance runs on an API 30 x86_64 emulator;
  physical-device RC handoff coverage is recorded separately per release; Windows has hosted builds/tests and
  installer lifecycle checks, not a manual GUI pass; broader real-phone/provider
  and permission-revocation coverage is not done ([runtime-qa.md](runtime-qa.md)).
- UX items deferred on 2026-10-31 (task selection checkbox meaning, raw provider URI in Settings, tooltip linger on section
  switch) are listed in [archive/followon-20261031.md](archive/followon-20261031.md#exact-deferred-list-ranked-owner-tandemlog-writer-revisit-next-ux-milestone);
  not re-checked since.
