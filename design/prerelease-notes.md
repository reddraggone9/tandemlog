# 2026.12.1-rc.6

- Agent `tandemlog-cli tasks edit` takes `--due-min-days` and `--due-max-days`, the task editor's Sort-date bounds.
- Agent `tandemlog-cli tasks show` and `tasks list` show a task's Sort-date bounds.
- Agent `tandemlog-cli tasks bulk-edit` takes `--repeat`, `--zone`, `--occurrence` and `--occurrence-time`, as the bulk editor does.
- Agent `tandemlog-cli tasks bulk-edit` takes `--due-min-days` and `--due-max-days`.
- Agent `tandemlog-cli media queue move --to-queue` moves a row to the other queue, as Move to Solo / Move to Together does.

# 2026.12.1-rc.5

rc.4 was not published, so its changes are listed here too.

- Pick a platform from IGDB's list, with search, in the playthrough editor and the owned-copy dialog.
- The platform list shows the game's own platforms first, then ones you've used, then all platforms A–Z.
- A platform that isn't in IGDB's list can still be typed in.
- Rows show short platform names, such as PS3 or Switch.
- Games in your Steam library show as owned.
- If you already listed a copy that Steam also reports, Steam is added after it, such as PC · digital · Steam.
- On a game's page, a copy from Steam is marked Steam · automatic and can't be edited.
- The new Owned, unplanned view in the Filter menu lists the games you own that aren't on any of your plans.
- Long-press a game in Owned, unplanned to add it to your Solo or Together backlog.
- Add shows an Add button for a game already in your media that isn't in any of your queues.
- Add marks a game you own that isn't on any of your plans as Owned.
- A playthrough with no platform shows Platform as Not set.
- A planned playthrough can say which platform you mean to play it on.
- Record why you picked a platform, such as a weak PC port, in the playthrough editor.
- The entry page shows a planned or running playthrough's platform on its own line, with why you picked it underneath.
- Plan a playthrough of any game from its entry page with Plan, not only a finished one with Plan a replay.
- Backlog rows show the platform a game is planned for, such as on PS3.
- Earlier playthroughs show the platform they were played on.
- Last played now counts the date a playthrough finished, was dropped or started.
- The entry page says whether Last played comes from a source or from a playthrough finishing, being dropped or starting.
- The Last played editor shows the date that counts and where it comes from.
- The Last played editor won't save a date earlier than the one that counts.
- In progress and Ongoing rows show the played date at the start of their second line, so a long slot name no longer hides it.
- A bare link in a note shows just the site's name.
- Agent `tandemlog-cli` `--platform` takes an IGDB platform (`igdb:<id>` or a name).
- Agent `tandemlog-cli` `--platform-text` stores a platform IGDB lacks.
- Agent `tandemlog-cli media platforms` lists IGDB platforms.
- Agent `tandemlog-cli media owned-unplanned` lists Owned, unplanned.
- Agent `tandemlog-cli media auto --set owned=…` and `--clear owned` record the copies a source like Steam reports.
- Agent `tandemlog-cli media auto create` adds an owned game from a source without making a duplicate.
- Agent `tandemlog-cli media catalog resolve` gives the original game for a remaster, port or edition.
- Agent `tandemlog-cli media owned` takes the copy's format as `--copy-format`; `--format` is only the output format, and giving it twice is refused.
- Agent `tandemlog-cli media plan` takes `--platform` and `--platform-reason`.
- Agent `tandemlog-cli media playthrough edit` takes `--platform-reason`.
- Agent `tandemlog-cli media show` reports Last played as the app shows it, counting playthroughs.
- Agent `tandemlog-cli media show` reports where Last played comes from in `lastPlayedFrom`.
