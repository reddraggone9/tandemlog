# 2026.12.1

**Before updating:** this release uses a new history format. An existing synced folder must be converted once, and the app can't do that itself.

- Keep 2026.12.0 until the folder has been converted. This version doesn't open an unconverted folder and changes nothing in it.
- Before the conversion, let every device finish syncing, then close Tandemlog on all of them. Changes made on a device after that aren't carried over.
- After the conversion, update every device. Older versions can't open the converted folder.
- A new folder needs no conversion.

## Media

A new section beside Tasks and Food for games, films and shows. Books can be on your lists too.

![Media: what is in progress alone and together, with an empty slot that offers the next game; a backlog in its own order; and a list with a show unfolded to its episodes](https://raw.githubusercontent.com/reddraggone9/tandemlog/85f483cb9969d83dfef55093d70457f2f69d9450/design/media/stable-2026.12.1/media.png)

- The Filter menu switches between In progress, the backlogs, Finished and your lists, and between games and shows.
- In progress shows what you're playing or watching: alone, together, or with one of you playing while the other watches.
- Each of you has a Solo backlog, and you share a Together backlog. Drag the rows into the order you want.
- Lists keep a series or a watch order together, say how far you are, and offer what comes next.
- Slots, such as one for a long series, offer the next game when they are empty.
- Shows keep which episodes each of you has watched. Tap an episode's circle to mark it.
- When you watch a show together, the next episode is the first one you haven't both seen.
- Watching a show again has its own episode count.
- Finishing something again keeps the earlier finish.
- Finished lists what you've finished by year.
- Every title has notes, and so does each playthrough or viewing.
- Record the copies you own, and see what you own but haven't planned.
- Covers, release dates and other details come from IGDB for games and TMDB for films and shows. Add your IGDB key and TMDB key in Settings.
- On Android, hold the app's icon to open Media directly.

## Food

- Foods can have tags, with levels such as Snacks > Candy. Add them to one food, or to several at once.
- More filters… finds foods by tag, and Search finds tags too.

  ![Tags on foods: choosing tags while editing a food, filtering by Snacks and Dairy-free, and the foods that are both](https://raw.githubusercontent.com/reddraggone9/tandemlog/85f483cb9969d83dfef55093d70457f2f69d9450/design/media/rc17-20261223/food-tags.png)

- Rename tag… in More filters… renames a tag on every food.
- When a filter leaves no food, the list says that a filter is on.

## Everywhere

- Dragging a task lifts its whole row, and the list opens a gap where it will land.
- A dropped task no longer jumps back to its old place for a moment.
- A new search or filter in Tasks and Food shows its results from the top.
- The buttons at the top sit in the same places in Tasks, Food and Media.
- With enlarged text, those buttons turn into icons instead of running off the edge of the window.
- Saving rarely pauses any more.
- Tandemlog starts fast after your phone has closed it while it was open. With a long history, that start could take many seconds.
- Opening a folder on a device for the first time is faster with a long history.
- After the conversion, the history in your synced folder takes about a third of the space.
- On Windows, a click sometimes selected a row instead of opening it after the Windows key had been used. It now opens the row.

## Agents

- `tandemlog-cli media` reads and edits Media, and imports a whole collection in one undoable step.
- `products set`, `products tag` and `products rename-tag` change food tags.
- `tasks edit` and `tasks bulk-edit` set the Sort-date bounds with `--due-min-days` and `--due-max-days`.
- `tasks bulk-edit` also takes `--repeat`, `--zone`, `--occurrence` and `--occurrence-time`.
- `purchases plan` treats hyphenated sizes such as "2-Liter" as sizes.
- `purchases plan` lists foods that share only a size or a joining word last, instead of leaving them out.
- Commands start faster on a large history.
- MCP tools answer faster on a large history.
