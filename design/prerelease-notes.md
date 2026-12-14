# 2026.12.1-rc.7

- A Series list with films, shows or books in it keeps getting new games from IGDB; the films, shows and books stay as you put them.
- Agent `tandemlog-cli media list --full` gives every member with its ids, notes and playthroughs, as `media show` does.
- A game, show or book now has one notes field instead of dated notes, like a task's notes. Your existing notes appear in it, and two people editing it at once both keep their changes.
- List notes merge changes made at the same time on two devices, as task notes do.
- Agent `tandemlog-cli media notes get` and `media notes set` read and write the notes field; `media notes migrate` moves older dated notes into it.
- Imported shows and films with a TMDB link now get their release date, genres and poster filled, and Add from TMDB recognises them instead of adding them again.
- A run counts a finished game or show that someone plans to play or watch again as not done, so the run starts from it.
- Deleting a game or film that a followed list added no longer brings it back the next time the list updates.
- Adding a game you already finished, from Add or from Owned, plans a replay of it instead of doing nothing.
- Backlog's Filter only applies filters it offers, so a filter left over from another view no longer hides rows.
- The owned-copy and catalogue-link dialogs scroll when the keyboard is up.
- List rows keep their progress count whole at large text sizes.
- Media rows open their menu with the Menu key or Shift+F10, as task rows do.
- Leaving Media closes any menu or dialog that was open there.
- Earlier playthroughs show their goal, such as a difficulty or challenge.
- Food no longer suggests two foods as the same when they share only a middle word.
- Loose Markdown task lists in notes keep their checkboxes.
- Agent tools over MCP answer much faster on a large history.
