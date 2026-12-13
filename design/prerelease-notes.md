# 2026.12.1-rc.4

- A planned playthrough can say which platform you mean to play it on.
- Record why you picked a platform, such as a weak PC port, in the playthrough editor.
- The entry page shows why you picked a platform under the platform.
- Plan a playthrough of any game from its entry page, not only a finished one.
- Backlog rows show the platform a game is planned for, such as on PS3.
- Earlier playthroughs show the platform they were played on.
- Last played counts when your playthroughs finished, were dropped or started.
- The entry page says whether Last played comes from a source or from a playthrough finishing, being dropped or starting.
- Setting Last played to a date earlier than a source or playthrough already shows is refused, with the date that wins.
- In progress rows show the played date first on their second line, so a long slot name no longer hides it.
- A bare link in a note shows just the site's name.
- Agent `tandemlog-cli media plan` takes `--platform` and `--platform-reason`.
- Agent `tandemlog-cli media playthrough edit` takes `--platform-reason`.
- Agent `tandemlog-cli media show` reports where Last played comes from in `lastPlayedFrom`.
