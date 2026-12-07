# 2026.12.0-rc.1

- Saving while another device's change is still waiting for a related change to sync now says to wait for it, instead of asking you to retry an earlier Save or recover app history.
- Agent `tasks add` no longer reports tasks as added when they weren't saved.
- Agent reads and dry runs no longer copy the agent's profile to a temporary folder, so they write much less and leave nothing behind when interrupted.
- New `tandemlog-cli refresh` command brings an agent's cache up to date ahead of time, so later reads start faster.
- Agent `purchases plan` suggestions now find short names (7 Up, V8), unaccented spellings and "-ves" plurals, and no longer match on joining words or pack sizes alone.
- Agent `food show --format json` now includes container contents.
- Agent product text output now includes the product revision that edits need.
