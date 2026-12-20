# 2026.12.1-rc.11

- Before updating: this release uses a new history format. An existing synced folder must be converted once, with the offline conversion, while every device is closed and fully synced; until then this version shows "Unsupported workspace. Use the coordinated offline conversion before opening it." After the conversion every device needs this version: older versions can't open the folder (they show "Can’t open your data folder"). A device with edits made after the conversion started doesn't carry them over: it stops, changes nothing and asks you to keep a copy.
- After conversion, Tandemlog's history in your synced folder takes about a third of the space it did, and the app's own storage on each device about half.
- A device's history file is no longer limited to 32 MiB.
- A Series slot now only suggests games: a series of films or shows is passed over.
- A slot can now follow one series: in Slots, choose "Next game of a chosen Series" and pick the series.
- The slot that follows the top Series run now leaves a series that another slot follows to that slot.
- A game in a run can be saved for last: it stays in the run and its count, the list marks it "Last", and Next comes to it once the rest is done. Long-press the list on the game's page and choose "Save for last in … run".
- Choose "Put back in order in … run" to undo it.
- A replay planned with someone else no longer becomes the Next game of your solo run.
- A replay planned alone no longer brings a game back to the Together queue.
- A game page's header now ends a shortened list of platforms, developers or genres with "+N".
- A list row now drops the list's name even when the title has a ™ or ® after it: in the list "Harbor", "Harbor™: Origins" shows as "Origins".
