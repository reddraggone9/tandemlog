# 2026.12.1-rc.7

- A Series list with films, shows or books in it keeps getting new games from IGDB; the films, shows and books stay as you put them.
- Agent `tandemlog-cli media list --full` gives every member with its ids, notes and playthroughs, as `media show` does.
- A game, show or book now has one notes field instead of dated notes, like a task's notes. Your existing notes appear in it, and two people editing it at once both keep their changes.
- List notes merge changes made at the same time on two devices, as task notes do.
- Agent `tandemlog-cli media notes get` and `media notes set` read and write the notes field; `media notes migrate` moves older dated notes into it.
- Imported shows and films with a TMDB link now get their release date, genres and poster filled, and Add from TMDB recognises them instead of adding them again.
