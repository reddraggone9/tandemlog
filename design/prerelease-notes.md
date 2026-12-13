# 2026.12.1-rc.5

rc.4 was not published, so its changes are listed here too.

- Pick a platform from IGDB's list, with search, in the playthrough editor and the owned-copy dialog.
- A platform that isn't in IGDB's list can still be typed in.
- Rows show short platform names, such as PS3 or Switch.
- Games in your Steam library show as owned, with Steam after the copy, such as PC · digital · Steam.
- The new Owned, unplanned view in the Filter menu lists the games you own that aren't on any of your plans.
- Long-press a game in Owned, unplanned to add it to your Solo or Together backlog.
- Add shows an Add button for a game you already have that isn't in any of your queues.
- A playthrough with no platform shows Platform as Not set.
- A planned playthrough can say which platform you mean to play it on.
- Record why you picked a platform, such as a weak PC port, in the playthrough editor.
- The entry page shows a planned or running playthrough's platform on its own line, with why you picked it underneath.
- Plan a playthrough of any game from its entry page with Plan, not only a finished one with Plan a replay.
- Backlog rows show the platform a game is planned for, such as on PS3.
- Earlier playthroughs show the platform they were played on.
- Last played counts when your playthroughs finished, were dropped or started.
- The entry page says whether Last played comes from a source or from a playthrough finishing, being dropped or starting.
- The Last played editor shows the date that counts and what it comes from, and won't save an earlier date.
- In progress and Ongoing rows show the played date at the start of their second line, so a long slot name no longer hides it.
- A bare link in a note shows just the site's name.
- Agent `tandemlog-cli media plan` takes `--platform` and `--platform-reason`.
- Agent `tandemlog-cli media playthrough edit` takes `--platform-reason`.
- Agent `tandemlog-cli media show` reports Last played as the app shows it, counting playthroughs.
- Agent `tandemlog-cli media show` reports where Last played comes from in `lastPlayedFrom`.
- Agent `tandemlog-cli` `--platform` takes an IGDB platform (`igdb:<id>` or a name); `--platform-text` stores one IGDB lacks.
- Agent `tandemlog-cli media platforms` lists IGDB platforms.
- Agent `tandemlog-cli media owned-unplanned` lists Owned, unplanned.
- Agent `tandemlog-cli media auto create` and `media catalog resolve` let a sync add owned games without duplicates.
