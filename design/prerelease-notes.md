# 2026.12.0-rc.1

- Saving a task while another device's change is still waiting for a related change to sync now says to wait for it, instead of asking you to retry an earlier Save.
- Agent `tasks add` no longer reports a task as added when nothing was saved.
- Agent reads no longer copy the whole profile each time, and the new `tandemlog-cli refresh` command catches the agent's cache up in advance.
- Agent `purchases plan` suggestions now find short names (7 Up, V8), unaccented spellings and "-ves" plurals, and no longer match on joining words or pack sizes alone.
- Agent `food show --format json` now includes container contents.
- Agent product text output now includes the product revision that edits need.
