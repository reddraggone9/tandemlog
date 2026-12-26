# Development status

Current state only (checked 2026-12-07 against release receipts and source).
The dated log of every earlier build, trial and checkpoint is in
[archive/status-history.md](archive/status-history.md); per-release receipts are in
[releases.md](releases.md) and `evidence/`.

## Released

Stable **2026.12.0 / build 129** is Latest, published 2026-12-07 from `f4be8389`
(promotion of the accepted 2026.12.0-rc.1/build128). [Receipts](../evidence/stable-2026.12.0/README.md).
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
  bulk editing and Move some (2026.10.10, [batch-selection.md](batch-selection.md)).
- **Agent interface** (2026.10.10): desktop `tandemlog-cli` and its MCP server for
  Tasks and Food; `refresh` and copy-free reads (2026.12.0) ([agent-interface.md](agent-interface.md), install in
  [packaging/README.md](../packaging/README.md#agent-cli-tandemlog-cli)).
- **Activity log** (2026.10.11, redesigned in 2026.11.0): read-only cross-device
  history with values, day headings and details; 2026.11.1 groups multi-item
  changes into one expandable entry and names store links ([activity-log.md](activity-log.md)).
- **Storage:** unified per-installation action history (coordinated cutover,
  2026.10.7, [ADR0031](decisions/0031-coordinated-unified-cutover.md));
  one app-wide local database; 2026.11.1 keeps the decoded history in SQLite for
  fast start ([history-store.md](history-store.md)) and shows an Update screen
  when another device wrote with a newer version.
- **Platforms:** owner-signed Android APK; Windows installer and portable ZIP;
  Linux Flatpak bundle ([packaging/README.md](../packaging/README.md)).

## Current prerelease

None open. 2026.12.0-rc.1/build128 was promoted to stable 2026.12.0 and remains an unchanged prerelease.

## Current release line

2026.12.0 promotes accepted RC128 without application changes. Since stable127:
saves held for a peer's not-yet-synced change say to wait for sync; agent `tasks add`
no longer reports unsaved tasks; agent reads and dry runs no longer copy the profile;
new `tandemlog-cli refresh`; agent `purchases plan` suggestion fixes; `food show` JSON
contents and product text `rev`; serde_json, KGP/AGP/Gradle updates. Signed candidate,
scripted exact Android/GTK upgrades from RC128 and stable127 and anonymous public
checks passed. [Evidence](../evidence/stable-2026.12.0/README.md).

## Unreleased since 2026.12.0

[2026.12.1-rc.1](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.1)
(build 130, prerelease 2026-12-09, in a household trial): the Media module
([media.md](media.md)): format (new `media` effect kind, ten required
families; stable 2026.12.0 refuses it with the update message), incremental
projection, store, import plans, `tandemlog-cli media …`/MCP, frozen fixtures;
and the Media section UI (Slots, Lists, a list, All, Search, entry editor,
session Undo, remembered section and Android launcher shortcut, Activity
labels). [Evidence](../evidence/prerelease-2026.12.1-rc.1/README.md).

[2026.12.1-rc.2](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.2)
(build 131, prerelease 2026-12-12, in the owner's trial): Media format r2
and the reworked screens ([media.md](media.md) §2, §8, §10, §11): per-playthrough
states without Parked, In progress / Ongoing / Backlog (Solo and the shared
Together queue) / Finished views, Filter menu, Add with the IGDB/TMDB
catalogue, covers, entry, list and lists pages, catalogue keys in Settings.
r1 Media records from rc.1 are refused with the update-style message.
[Evidence](../evidence/prerelease-2026.12.1-rc.2/README.md).

[2026.12.1-rc.3](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.3)
(build 132, prerelease 2026-12-12, in the owner's trial): Media r2
unchanged (rc.2 data reads as is); runs at the same time per company,
editing in the app for everything the CLI can change ([media.md](media.md)
§3, §8, §11, §12), Markdown notes (dependency `markdown` 7.4.0), one-row
top bar with the views in the Filter menu, In progress order without notes,
`media slot edit`.
[Evidence](../evidence/prerelease-2026.12.1-rc.3/README.md).

[2026.12.1-rc.5](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.5)
(build 134, prerelease 2026-12-13, in the owner's trial; rc.4 unpublished, folded
in): platforms picked from IGDB's list (`platformIgdb` beside `platform`;
records that carry it stop rc.1-rc.4 installs with the update message);
owned copies reported by sources (automatic `owned`, with person); the
Owned, unplanned view; CLI `media platforms`, `media owned-unplanned`,
`media auto create`, `media catalog resolve`. Design: media.md section 13.
[Evidence](../evidence/prerelease-2026.12.1-rc.5/README.md).

[2026.12.1-rc.6](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.6)
(build 135, prerelease 2026-12-13, in the owner's trial): a copy a person
entered can belong to one person or be shared (optional `owned.person`;
records that carry it stop rc.2-rc.5 installs with the update message), Owner
in the owned-copy dialog, Owned, unplanned counts only the person's and
shared copies (media.md section 13 "Whose copy"); agent CLI parity with the
app's editors: task Sort-date bounds on `tasks edit`, every schedule field on
`tasks bulk-edit`, `media queue move --to-queue`, `media owned --owner/--shared`.
[Evidence](../evidence/prerelease-2026.12.1-rc.6/README.md).

[2026.12.1-rc.7](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.7)
(build 136, prerelease 2026-12-14, in the owner's trial): a
Series list that mixes games with films, shows or books keeps following IGDB
for its games and never adds or drops the other members; a list of only
films or shows is still not followed (media.md section 10 "Lists");
`media list --full` (members as `media show` gives them, for exports);
one undated notes field per Media entry and per list, the collaborative text
task notes use (new families `entry.notes`/`list.notes`; older dated notes
and list notes shown after the field until a save or `media notes migrate`
takes them in; `media note add/edit` replaced by `media notes get/set/
migrate`; media.md section 2 "Notes"); TMDB ids in the stored path form
(`movie/ID`, `tv/ID`) are read as `movie:ID` / `tv:ID`, so imported shows and
films get filled and Add doesn't duplicate them; a run counts a done member
with a replay planned as not done (media.md "Runs"); 12-14 review fixes
(followed lists don't recreate deleted entries, Add plans a replay of a done
game, notes take-in is its own deterministic op, row menus by keyboard);
MCP keeps the decoded history between calls (history-store.md "Repeated
opens in one process").
[Evidence](../evidence/prerelease-2026.12.1-rc.7/README.md).

[2026.12.1-rc.8](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.8)
(build 137, prerelease 2026-12-18, in the owner's trial): the owner's
2026-12-14 UI round. Films and shows are watched, not started (Watched / Watched up to…,
Just me / With X; a show watched partway is in progress by itself; a rewatch
counts its own episodes; CLI `media watched`); Played today on the run card
and notes at entry level; tracking parameters stripped from pasted links;
Food suggestions ranked by match instead of filtered; TMDB season/episode
pictures, Choose match with poster, kind, votes and overview, a gone TMDB
link flagged on the entry (auto `linkGone`); view-menu counts for In progress
and Finished; one height for action rows; stacked shared-list rows at large
text; popover row menus; Media backlog selection and multi-row drag; Tasks
drag opens a gap and lifts the whole row, with no snap back after a drop in
Tasks or Media (`presentation/list_reorder.dart`); SQLite WAL checkpoints
while the app is idle (ADR 0038).
[Evidence](../evidence/prerelease-2026.12.1-rc.8/README.md).

[2026.12.1-rc.9](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.9)
(build 138, prerelease 2026-12-19): the owner's
2026-12-18 RC137 round. Tasks, Food and Media share the Add button, search
field and empty-list look (`presentation/section_chrome.dart`,
`toolbarAction`; Media keeps Add's long press), including Media list pages;
a title the app bar cuts shows in full at the top of its entry or list page;
Developer, Publisher, Genres and Platforms edit as separate values with
library suggestions (shared tag input); entry action rows keep one 48 dp
height at desktop density; empty HLTB fields are named; Tasks drag draws one
row, makes room once the lifted row covers half of the next, and a drop
doesn't slide in again.
[Evidence](../evidence/prerelease-2026.12.1-rc.9/README.md).

[2026.12.1-rc.10](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.10)
(build 139, prerelease 2026-12-20, in the owner's trial): the owner's
2026-12-19 rc.9 round. Tasks, Food and Media lay the toolbar out by width,
text size and the person's name only, so the same controls sit in the same
places at every width (`TaskToolbar`); fields with several values show on
one line joined with " · " (`joinValues`); Media list rows drop the list's
name only where a subtitle separator follows it, decided row by row
(`memberRowTitles`).
[Evidence](../evidence/prerelease-2026.12.1-rc.10/README.md).

[2026.12.1-rc.11](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.11)
(build 140, prerelease 2026-12-20, in the owner's trial): the slim history format
v6 (ADR0039: packed lines, derived successors with a digest and a keyframe
every 64 links, store generation 3, no 32 MiB per-file cap; existing
workspaces convert offline with the conversion record in the manifest) and
the owner's 2026-12-20 Media Next rules: a Series slot suggests games only
(`runNextGame`), a planned replay counts in the run's company
(`plannedFor`), run members saved for last (`run.edit` member `last`), a
series slot that follows one Series list (`slot.edit` `list`); the entry
header's cut value lists end with `+N`; trademark signs don't stop list
row shortening. Build 140 was first written for a stable promotion of rc.10
that was stopped before any candidate finished (8a61a69c, reverted by
1a064d6c); nothing with build 140 was published before this RC.
[Evidence](../evidence/prerelease-2026.12.1-rc.11/README.md).

[2026.12.1-rc.12](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.12)
(build 141, prerelease 2026-12-22, in the owner's trial): Media covers from the
Bulbagarden Archives (`cover.provider` `bulbagarden`, a new choice in a closed
list: rc.11 and earlier refuse such a record with the update message; ids
written in URL form, review 12-21); a list page folds its leading finished
rows into `N finished`; which plays a run counts is said on the run
(media.md §3 "Counting from a date": a run's `since` day, a member's own day
or `ever`, a row's `since`; a planned playthrough decides no count; the
reach rule and the unpublished playthrough `run` key are gone); done by
several people is one rule (each finished it, together or separately).
[Evidence](../evidence/prerelease-2026.12.1-rc.12/README.md).

[2026.12.1-rc.13](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.13)
(build 142, prerelease 2026-12-22, in the owner's trial): what was watched is episodes,
never a count (`watched` is gone from the Media format; rc.12 refuses this
data and this version refuses rc.12's, both earlier test formats); a list page
shows its series and shows as groups that fold and move as one block, and a
show unfolds to its seasons and episodes there and on its own page; an episode
marked by one tap is taken back by one tap on the same page (notice, ⋮,
Ctrl+Z); a film's or show's viewing has no Platform, Goal or Hours to edit;
season and episode numbers have no leading zeros. Design and release tooling
name roles instead of people.
[Evidence](../evidence/prerelease-2026.12.1-rc.13/README.md).

[2026.12.1-rc.14](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.14)
(build 143, prerelease 2026-12-22, in the owner's trial): empty slots end their
person's Solo group and read as empty slots; a series slot always follows one
series; Media searches ignore accents; a list's search takes typing at once;
sqlite3 3.9.3 and uuid 4.7.0.
[Evidence](../evidence/prerelease-2026.12.1-rc.14/README.md).

[2026.12.1-rc.15](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.15)
(build 144, prerelease 2026-12-23, in the owner's trial): an episode's empty
circle marks it watched today and the rest of its row opens the menu, in a
show's rows and in lists with single episodes alike; films in lists have the
circle; In progress says `5 of 12` for shows; the backlogs leave out what
isn't released unless Show unreleased is on.
[Evidence](../evidence/prerelease-2026.12.1-rc.15/README.md).

[2026.12.1-rc.16](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.16)
(build 145, prerelease 2026-12-23, in the owner's trial): long lists drop far
fewer frames while covers and the catalogue's answers arrive; covers on the
Hidden by filter page appear when they arrive.
[Evidence](../evidence/prerelease-2026.12.1-rc.16/README.md).

[2026.12.1-rc.17](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.17)
(build 146, prerelease 2026-12-23, in the owner's trial): foods have tags with
levels, in the editor, the filter, Search and the CLI, and a tag can be renamed
on every food at once; a playthrough or viewing can have its own notes beside
the entry's. Format change (product.edit revision 3, playthrough.notes).
[Evidence](../evidence/prerelease-2026.12.1-rc.17/README.md).

[2026.12.1-rc.18](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.18)
(build 147, prerelease 2026-12-23, in the owner's trial): a viewing of a show or
season is finished on the day everyone in it has seen the last episode; an open
Series slot suggests games only; the food filter follows Undo of a tag rename,
an empty filtered list says so, results start at the top, and More filters…
always shows Tags. No format change.
[Evidence](../evidence/prerelease-2026.12.1-rc.18/README.md).

[2026.12.1-rc.19](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.19)
(build 148, prerelease 2026-12-24, in the owner's trial): a show watched partway
is in progress for three months after its last episode, then in the backlog with
what comes next; a show the app finished comes back with new episodes; a Slot
filter for the Solo backlog; goals on their own line; the only platform of a
game needs no choice. No format change.
[Evidence](../evidence/prerelease-2026.12.1-rc.19/README.md).

[2026.12.1-rc.20](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.20)
(build 149, prerelease 2026-12-24, in the owner's trial): what doesn't count in
a list folds into one line at its end; a show that a list has you watch again
goes on and counts from there on its page, in In progress and in the backlog;
a list says how far you are in its show; a new search or filter starts at the
top. No format change.
[Evidence](../evidence/prerelease-2026.12.1-rc.20/README.md).

[2026.12.1-rc.21](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.21)
(build 150, prerelease 2026-12-24, in the owner's trial): Drop, Finish and Not
watched keep the finishes a show had before, with their days; when one of two
people drops a show the other has seen whole, the other gets the finish; a
dropped show stands once in the backlog. No format change.
[Evidence](../evidence/prerelease-2026.12.1-rc.21/README.md).

[2026.12.1-rc.22](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.22)
(build 151, prerelease 2026-12-25, in the owner's trial): a viewing of a show
counts what was watched in it, a shared one what both have; Drop on a season's
page drops the show; phone games that can still be played stand in their
series; a click opens a row again after the Windows key was used. No format
change. [Evidence](../evidence/prerelease-2026.12.1-rc.22/README.md).

[2026.12.1-rc.23](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.23)
(build 152, prerelease 2026-12-25, in the owner's trial): a viewing planned with someone
begins for both with the first episode marked, whoever marks it; a planned
viewing has a button for its first episode; a season's page follows its show's
viewing. No format change.
[Evidence](../evidence/prerelease-2026.12.1-rc.23/README.md).

[2026.12.1-rc.24](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.24)
(build 153, prerelease 2026-12-25, in the owner's trial): a mark counts for the people it is
meant for: those of the Together row a show waits in, whose viewing it begins;
a plan of one's own beside such a row is that person's alone. No format change.
[Evidence](../evidence/prerelease-2026.12.1-rc.24/README.md).

[2026.12.1-rc.25](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.12.1-rc.25)
(build 154, prerelease 2026-12-25, in the owner's trial): a show seen partway offers Plan;
what is finished or dropped leaves no season In progress and stands in a
backlog; a row counts only for whom it still waits. No format change.
[Evidence](../evidence/prerelease-2026.12.1-rc.25/README.md).

2026.12.1-rc.26 (build 157): Media no longer slows the start, and being closed by
Android no longer makes the next start replay all Tasks. History store generation
4: the first start after the update reads the logs once. The history format is
unchanged. [Evidence](../evidence/prerelease-2026.12.1-rc.26/README.md).

2026.12.1 (build 158, in preparation, not published): the rc.26 app with only
version, metainfo and notes changed. Builds 155 and 156 were never published. The
first stable with history format v6 and Media.

2026.12.1-rc.4 (build 133, branch `vex/media-rc4-fixes`; not published, its
changes ship in rc.5): Media r2 with one
optional playthrough field, `platformReason` (why a platform; records that
carry it stop rc.2/rc.3 installs with the update message); Plan on any game,
the planned platform on Backlog rows and the entry page; Last played counts
playthrough ends and starts; row line 2 leads with the played date; Last
played editor refuses a date a source or playthrough already beats.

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
  conversion before 2026.10.7+ opens them; the app cannot convert them.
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
