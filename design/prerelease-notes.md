# 2026.12.1-rc.6

- An owned copy you entered can belong to one person or be Shared: pick its Owner when you add or edit it.
- A new owned copy belongs to the person adding it.
- A copy that belongs to someone else says whose it is on the game's page.
- Owned, unplanned lists only games with a copy that is yours or Shared.
- Picking a platform no longer makes the dialog taller.
- Delete keeps a clear gap from Cancel and Save in Media dialogs.
- The Filter menu leaves out a filter with nothing to show, unless it's checked.
- Not owned and Saved for watching are offered for Games only.
- Ongoing and Owned, unplanned are in the Filter menu only when they have something of the chosen kind.
- Media's drag handles look like the ones in Tasks.
- Agent `tandemlog-cli media owned` takes `--owner <person>` and `--shared`; a new copy without either is the profile's person's.
- Agent `tandemlog-cli media show` names a copy's owner.
- Agent import plans can say whose an owned copy is.
- Agent `tandemlog-cli tasks edit` takes `--due-min-days` and `--due-max-days`, the task editor's Sort-date bounds.
- Agent `tandemlog-cli tasks show` and `tasks list` show a task's Sort-date bounds.
- Agent `tandemlog-cli tasks bulk-edit` takes `--repeat`, `--zone`, `--occurrence` and `--occurrence-time`, as the bulk editor does.
- Agent `tandemlog-cli tasks bulk-edit` takes `--due-min-days` and `--due-max-days`.
- Agent `tandemlog-cli media queue move --to-queue` moves a row to the top of the other queue, as Move to Solo / Move to Together does.
