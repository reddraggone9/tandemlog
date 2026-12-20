# 2026.12.1

## Media

- New Media section beside Tasks and Food for games, shows, films and books.
- In progress shows what you are playing or watching, grouped into games you play alone, games you watch someone else play and games you play together.
- In progress orders games by when you last played them or started the run.
- A game can have more than one run at once, such as a solo run and a run together, each with its own row.
- Start asks who you are playing with; runs are named the same way everywhere, such as Solo, I play, Dana watches, or Together with Dana.
- Filter > Slots… sets up rotation slots and what each suggests when empty; an empty slot shows its next game in In progress with a Start button.
- Ongoing lists games without a finish line that you keep up with.
- The Solo and Together backlogs are in the Filter menu; the Together backlog is shared, shows the same order for both of you, and either of you can reorder it.
- Drag a backlog row to reorder it, or select several with Ctrl-click, Shift-click or Select and drag them together with one Undo.
- Long-press, right-click or press the Menu key on a backlog row to move it to the top, the bottom, after another game or to the other backlog, or to remove it.
- A game you are playing leaves the backlog while you play it, and dropping it puts it back where it was.
- A whole series or list can sit in a backlog as one row, with its goal, progress and next game.
- Backlog rows show the platform a game is planned for.
- Mark Solo backlog games Saved for watching; they show an eye mark.
- Finished lists finished games under year headings with the finish date, completion level and verdict, and dropped games at the end.
- Owned, unplanned lists games you own, or that are Shared, that aren't on any of your plans; long-press one to add it to a backlog.
- The Filter menu switches views and between Games and Shows & movies, shows each view's count, and offers Not owned, Unreleased, Saved for watching and Choose match filters when they have something to show.
- All lists… shows every list with your progress and next game.
- Series and developer lists keep their games in release order and get new games from IGDB.
- A list page shows its games in order with your progress, Next, and at the end the games left out of a run or not counted in the list; a shared list shows each person's progress.
- In a list, a row leaves out the list's name when a subtitle follows it: in "The Legend of Zelda", "The Legend of Zelda: Ocarina of Time" shows as "Ocarina of Time".
- Create, edit and delete lists, with notes shown above their games.
- Put a list in your Solo or Together backlog as a run, set its goal, and choose whether it covers all the list's games or only ones you pick.
- Add looks in your own media first, then searches IGDB for games or TMDB for shows and films, showing cover, year, type and platforms.
- Search Media from any view.
- An entry's page shows the current playthrough with its objectives, hours and last played, and Start, Finish, Drop and Played today.
- An entry's page also lists its notes, lists, owned copies, earlier playthroughs and add-ons.
- Entry details include release date, developer, publisher, genres, platforms, How Long to Beat times and Metacritic score, with links to How Long to Beat and Metacritic.
- Tap a detail such as Last played, Hours or Critic score to set your own; Use automatic goes back to the catalogue's or source's value.
- Last played counts a source's date and the dates a playthrough started, finished or was dropped, and the page says where it comes from.
- Plan a playthrough or a replay, with the platform you mean to play it on and why.
- Edit or delete any playthrough; its dates can be just a year or a month.
- Pick a platform from IGDB's list, with search; your game's own platforms come first, and a platform IGDB lacks can be typed in.
- Rows show short platform names, such as PS3 or Switch.
- Record owned copies with their platform, format and owner: one person or Shared.
- Games in your Steam library show as owned.
- Films and shows are watched, not played: a film or episode has Watched, and a show or season has Watched up to…, with who you watched with.
- Films and episodes that Jellyfin reports as watched count as done and leave your backlog.
- Choose match and Wrong game? link an entry to the right catalogue title; film and show results show the poster, vote count and a line of overview.
- An entry whose TMDB link no longer exists says so, with Find it to link it again.
- Each entry has one notes field that shows Markdown: headings, lists, task lists, links and code.
- Links in notes open in your browser, pasted links lose their tracking parameters, and a bare link shows just the site's name.
- Developer, Publisher, Genres and Platforms are edited as separate values, with suggestions from your library.
- Edit an entry's title, type, release date and the game it belongs to, or delete it.
- A remake can count finishing it for the original.
- Mark an add-on included, skipped or not decided.
- Settings has IGDB and TMDB catalogue keys.
- Media changes can be undone and show in Activity by name.
- An Android launcher shortcut opens Media directly.

## Tasks, Food and Activity

- The toolbar at the top of Tasks, Food and Media lays out the same way in all three, so switching sections no longer moves its buttons or your name.
- With enlarged text, the toolbar's Add, Undo and Filter buttons switch to icons when their labels don't fit, instead of running off the edge of the window.
- Empty Food lists look like the ones in Tasks: an icon, a bold line and a hint.
- Dragging a task lifts the whole row, which follows the pointer while the list opens a space where it will land.
- A dropped task stays where you let go instead of jumping back or sliding in again.
- Letting go of a dragged task near where it started no longer shows a "Reorder canceled" message.
- Activity separates several store links or tags with " · " instead of commas.
- Food purchase suggestions list foods that share only a size or a joining word, such as "con", after the real matches.
- Food treats a hyphenated size such as "2-Liter" as a size, not part of the food's name.
- Saving rarely pauses any more: the app does its database upkeep while it is idle.

## Agents

- Agent `tandemlog-cli media` reads and edits Media, including playthroughs, backlogs, lists, slots, notes, owned copies and watched episodes, and imports a whole collection in one undoable step.
- MCP tools cover Media too, and mark the ones that replace or delete data as destructive.
- Agent tools over MCP answer much faster, and `tandemlog-cli` commands start faster, on a large history.
- Agent `tasks edit` and `tasks bulk-edit` take `--due-min-days` and `--due-max-days`, and `tasks show` and `tasks list` show these Sort-date bounds.
- Agent `tasks bulk-edit` takes `--repeat`, `--zone`, `--occurrence` and `--occurrence-time`, as the bulk editor does.
- Agent `tasks bulk-edit` reports an invalid schedule as a validation error naming its fields.
