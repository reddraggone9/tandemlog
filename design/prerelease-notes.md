# 2026.12.1-rc.4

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
