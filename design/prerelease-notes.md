# 2026.12.1-rc.8

- Films and shows are watched, not started: a film or episode has Watched, and a show or season has Watched up to…, where you pick the last episode you saw.

![A film page before and after: Start, Plan and Notes buttons of mixed heights become Watched and Plan at one height, with Add notes in its own Notes section](media/rc8-20261217/entry-actions-before-after.png)

- Films and shows ask and show who you watched with as Just me or With and the other person's name, instead of who plays and who watches.
- Film and show pages use watch words, such as Watching now, Viewings, Last watched and Plan a rewatch.
- A show or season you have watched partway, synced or entered, is In progress by itself until you Drop or Finish it.
- A rewatch counts its own episodes, from the episodes you enter or the ones Jellyfin played since it started.
- A film or episode that Jellyfin reports as watched now counts as done and leaves your backlog.
- A show you have watched all of, synced or entered, now leaves your Solo backlog.
- A film or show that everyone in a Together queue has watched all of now counts as done for that queue.
- Seasons and episodes linked to TMDB show their poster or picture, and an episode without one shows the season's or show's poster.
- Choose match shows each result's poster, whether it is a film or a show, its vote count and a line of its overview, most voted first.

![Choose match before and after for three results with the same title and year: names and years only become a poster tile, film or show, and, where known, the vote count and a line of overview, most voted first](media/rc8-20261217/choose-match-before-after.png)

- An entry whose TMDB link no longer exists says so on its page, with Find it to link it again.
- In progress and Finished show their counts in the view menu, like the other views.
- Buttons in a row on an entry page all have the same height and shape.
- Played today is on the playthrough card, beside Finish and Drop, instead of in the notes editor.
- Notes open from the entry's Notes section, with Add notes when there are none, instead of from a playthrough.
- Links pasted into notes lose their tracking parameters, such as utm_source.
- Shared list rows at large text sizes give the title the whole width and put type, year and progress on the line below.

![A shared list at 200% text on a narrow phone before and after: cut-off titles become full titles, with type, year and progress on the line below](media/rc8-20261217/shared-rows-360-200-before-after.png)

- Media row menus open where you long-press, right-click or press the Menu key, as in Tasks and Food, instead of at the bottom of the window.
- The Media backlog can select several rows with Ctrl-click, Shift-click or Select in the row menu, and dragging one of them moves them all together, with one Undo.
- Dragging tasks now looks like the Media backlog: the whole row lifts and follows the pointer while the list opens a space where it will land.
- A dragged row no longer jumps back to where it was for a moment after you let go, in Tasks or Media.
- Food purchase suggestions list foods that only share a size or a joining word after the real matches, instead of leaving them out.
- Saving rarely pauses any more: the app does its database upkeep while it is idle.
- Agent `tandemlog-cli media watched` marks a film or episode watched, or a show or season watched up to an episode.
- Agent `media fetch` reports titles whose TMDB link no longer exists, and entry output marks them with `linkGone`.
