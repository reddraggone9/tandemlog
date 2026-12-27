# Tandemlog

Shared household tasks, food inventory and media tracking for Android, Windows and Linux. Work offline and keep your devices in sync through a folder you choose.

- Capture tasks quickly, one at a time or several together.
- Track food containers, expiration dates and locations.
- Remember how long products keep and use expiration and location suggestions for new containers.
- Share product details across containers and see which products are running low.
- Tag foods, with levels such as Snacks > Candy, and filter by them.
- Select Food rows to edit them together or move some containers to another location.
- Track games, films and shows: what you play or watch alone or together, what comes next, and what you finished.
- Keep backlogs, series lists and the episodes each person has watched.
- Give agents Tasks, Food and Media access through the desktop CLI and MCP tools.
- See what changed on every device in the Activity log, with grouped changes, item details and store links.
- Organize tasks with tags, dates, times and recurring schedules.
- Keep smaller steps in inline checklists with item notes and ordering.
- Edit task titles and notes collaboratively across devices.
- Assign tasks to household members, then search and filter what you need.
- View completed tasks, reopen them and undo recent task actions.

## Sync your way

Sync between devices using tools like Syncthing or Dropbox. Each device records its own changes. Tandemlog combines them as files arrive through the synced folder.

## Get started

Download the [latest stable release](https://github.com/reddraggone9/tandemlog/releases/latest) and see the [installation instructions](packaging/README.md) for platform requirements. Experimental previews are available separately on [Releases](https://github.com/reddraggone9/tandemlog/releases).

**Upgrading from 2026.10.6 or earlier:** existing workspaces need an offline, coordinated conversion before 2026.10.7 or later is opened. Keep the previous version until conversion is complete with every writing installation included, then update all writing devices. These releases cannot convert an older workspace in the app. Updating from 2026.10.7 or 2026.10.8 to a version before 2026.12.1 needs no manual conversion. 2026.10.9 introduces a one-release workspace format change: older installs stop with “Update the app” until updated.

**Upgrading from 2026.12.0 or earlier:** 2026.12.1 introduced a new history format. An existing workspace must be converted once, offline, while every device is closed and fully synced. The app can't convert it, and won't open it until that is done. After that, every device needs 2026.12.1 or later.

[Development documentation](design/README.md).
