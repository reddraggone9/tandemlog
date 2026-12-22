import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../presentation/pending_order.dart';
import '../../presentation/row_menu_keys.dart';
import '../../presentation/section_chrome.dart';
import '../../text/native_text_engine.dart';
import '../media_changes.dart';
import '../member_titles.dart';
import '../media_notes.dart';
import '../media_record.dart';
import '../media_state.dart';
import 'media_edit_dialogs.dart';
import 'media_menu.dart';
import 'media_note_markdown.dart';
import 'media_ui_common.dart';

/// A list's own page (design/media.md §11 "List page"): members in order
/// with year, version chip and status mark, the add-ons link, included
/// add-ons indented, Excluded at the end. Shared lists show each owner's
/// progress per row. With two runs of the list for [person], a Solo |
/// Together switch picks the run.
///
/// Rebuild it with each published state (e.g. inside `MediaStoreBuilder`).
class MediaListPage extends StatefulWidget {
  const MediaListPage({
    super.key,
    required this.state,
    required this.listId,
    required this.person,
    required this.people,
    required this.onApply,
    required this.onOpenEntry,
    this.runId,
    this.coverImage,
    this.onOpenLink,
    this.onBack,
    this.textEngine,
  });
  final MediaState state;
  final String listId;

  /// Opens a link in the list's notes outside the app.
  final void Function(Uri)? onOpenLink;

  /// The run to show first (from a backlog row); else the list's first run
  /// of [person], else the whole list.
  final String? runId;

  /// The person this device opens as.
  final String person;

  /// Household people by ID (names for shared-list badges).
  final Map<String, String> people;
  final MediaWrite onApply;
  final MediaOpenEntry onOpenEntry;
  final MediaCoverImage? coverImage;

  /// Back; default pops the route.
  final VoidCallback? onBack;

  /// The shared text engine notes saves use (design/media.md §2 "Notes").
  final NativeTextEngine? textEngine;

  @override
  State<MediaListPage> createState() => _MediaListPageState();
}

class _Block {
  _Block(this.member);
  final MediaMember member;
  final addons = <MediaMember>[];
}

class _MediaListPageState extends State<MediaListPage> {
  String? _runId;
  bool _searching = false;

  /// The leading finished rows are shown (the `N finished` row opened).
  bool _showFinished = false;
  final _scroll = ScrollController();

  /// Folds the finished rows from the row under them (UX review rc.12: 183
  /// opened rows left no way back but scrolling up): the list goes back to
  /// its top, where Next now follows the `N finished` row.
  void _foldFromBelow() {
    setState(() => _showFinished = false);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// The app bar cuts the list's name: the page shows it whole on top.
  bool _titleCut = false;
  void _setTitleCut(bool cut) {
    if (mounted && cut != _titleCut) setState(() => _titleCut = cut);
  }

  final _query = TextEditingController();

  @override
  void initState() {
    super.initState();
    _runId = widget.runId;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _query.dispose();
    super.dispose();
  }

  List<MediaRun> _runs() => [
    for (final r in widget.state.runsOf(widget.listId))
      if (r.people.contains(widget.person)) r,
  ]..sort((a, b) => a.queue.compareTo(b.queue));

  MediaRun? _run(List<MediaRun> runs) {
    if (runs.isEmpty) return null;
    return runs.where((r) => r.id == _runId).firstOrNull ?? runs.first;
  }

  void _back() =>
      widget.onBack != null ? widget.onBack!() : Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final list = state.list(widget.listId);
    if (list == null) {
      return Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: _back),
          title: const Text('List'),
        ),
        body: const Center(child: Text('This list was deleted')),
      );
    }
    final runs = _runs();
    final run = _run(runs);
    final progress = run == null
        ? state.listProgress(list, widget.person)
        : state.runProgress(run);
    final members = run?.members ?? list.members;
    final inRun = {for (final m in members) m.entry.id};
    // Two different things, two groups: games the run shown leaves out
    // (still counted in the list), and games the list doesn't count.
    final leftOut = [
      if (run != null)
        for (final m in list.members)
          if (!inRun.contains(m.entry.id) && !m.addon) m,
    ];
    final excluded = [...leftOut, ...list.excluded];
    final blocks = <_Block>[];
    for (final m in members) {
      if (m.addon && blocks.isNotEmpty) {
        blocks.last.addons.add(m);
      } else {
        blocks.add(_Block(m));
      }
    }
    final q = _query.text.trim().toLowerCase();
    bool matches(MediaMember m) => m.entry.title.toLowerCase().contains(q);
    final shown = q.isEmpty
        ? _pendingOrder.show(blocks, (b) => b.member.entry.id)
        : [
            for (final b in blocks)
              if (matches(b.member) || b.addons.any(matches)) b,
          ];
    List<MediaMember> filter(List<MediaMember> ms) => q.isEmpty
        ? ms
        : [
            for (final m in ms)
              if (matches(m)) m,
          ];
    // The leading finished rows fold into one `N finished` row (rc.12,
    // request 2026-12-20: "the sheer number of completed entries in the list
    // also makes it hard to find the next item"), five or more, so Next
    // comes first. Whole blocks only (a game with its add-ons); a search
    // shows every match.
    final head = q.isEmpty
        ? {
            for (final m in state.finishedHead(list, widget.person, run: run))
              m.entry.id,
          }
        : const <String>{};
    var folded = 0, foldedRows = 0;
    for (final b in shown) {
      if (!head.contains(b.member.entry.id) ||
          !b.addons.every((a) => head.contains(a.entry.id))) {
        break;
      }
      folded++;
      foldedRows += 1 + b.addons.length;
    }
    if (foldedRows < _foldAtLeast) folded = foldedRows = 0;
    final visible = folded == 0 || _showFinished
        ? shown
        : shown.sublist(folded);
    final shownLeftOut = filter(leftOut);
    final shownNotCounted = filter(list.excluded);
    final shownExcluded = [...shownLeftOut, ...shownNotCounted];
    // Each owner's marks sit in one column, as wide as its widest mark at
    // the current text scale (never narrower than at 100%), so `24/33` is
    // never cut and the title gives way instead.
    var markWidth = 72.0;
    if (list.shared) {
      final together = <String>{
        for (final m in list.members)
          if (state.doneBy(m.entry, list.owners)) m.entry.id,
      };
      for (final m in [...list.members, ...list.excluded]) {
        final e = m.entry;
        for (final owner in list.owners) {
          final done = together.contains(e.id) || state.doneFor(e, owner);
          final watched = e.watched[owner];
          if (!done &&
              (watched == null || watched == 0 || e.episodes == null)) {
            continue;
          }
          final w = MediaPersonMark.widthFor(
            context,
            done: done,
            watched: watched,
            episodes: e.episodes,
          );
          if (w > markWidth) markWidth = w;
        }
      }
    }
    final ctx = _RowContext(
      titles: _rowTitles(list),
      markWidth: markWidth,
      state: state,
      person: widget.person,
      list: list,
      next: progress.next,
      run: run,
      people: widget.people,
      coverImage: widget.coverImage,
      onOpenEntry: widget.onOpenEntry,
      onLongPress: (e) => _memberMenu(list, run, e),
    );

    Widget blockWidget(_Block b) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MemberRow(ctx, b.member),
        for (final a in b.addons) _MemberRow(ctx, a, indent: true),
      ],
    );

    final footer = <Widget>[
      if (shownLeftOut.isNotEmpty) ...[
        _Heading('Left out of ${run!.queue} run'),
        for (final m in shownLeftOut) _MemberRow(ctx, m, excluded: true),
      ],
      if (shownNotCounted.isNotEmpty) ...[
        _Heading('Not counted in ${list.name}'),
        for (final m in shownNotCounted) _MemberRow(ctx, m, excluded: true),
      ],
    ];
    // The whole name when the app bar cuts it (rc.9), then the list's notes
    // (Markdown, as an entry's), above the games; tap edits the notes.
    final fullName = _titleCut && !_searching
        ? MediaFullTitle(
            list.name,
            key: const ValueKey('media-list-full-title'),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          )
        : null;
    final notes = list.notes.trim().isEmpty
        ? fullName
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?fullName,
              MediaNoteTile(
                key: const ValueKey('media-list-notes'),
                text: list.notes,
                onTap: () => _editList(list),
                onOpenLink: widget.onOpenLink,
              ),
              const Divider(height: 1),
            ],
          );
    // An empty list or a search that leaves nothing looks like every
    // section's empty list (rc.9, ux-principles 43): icon, bold line, hint.
    final nothing = blocks.isEmpty && excluded.isEmpty;
    final Widget? empty = nothing
        ? const SectionEmptyState(
            key: ValueKey('media-list-empty'),
            top: sectionListTopInset,
            icon: Icons.format_list_bulleted,
            title: 'Nothing in this list yet',
            hint:
                'Open a game, show or movie and choose Add to list… in its menu.',
          )
        : (shown.isEmpty && shownExcluded.isEmpty
              ? const SectionEmptyState(
                  key: ValueKey('media-list-empty'),
                  top: sectionListTopInset,
                  icon: Icons.search_off,
                  title: 'Nothing matches',
                  hint: 'Change the search to see more.',
                )
              : null);

    final finishedRow = folded == 0
        ? null
        : _FinishedRow(
            count: foldedRows,
            open: _showFinished,
            onTap: () => setState(() => _showFinished = !_showFinished),
          );
    final header = finishedRow == null
        ? notes
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [?notes, finishedRow],
          );
    final Widget body;
    if (empty != null) {
      body = ListView(children: [?notes, empty]);
    } else if (q.isNotEmpty) {
      body = ListView(
        key: const ValueKey('media-list-rows'),
        children: [for (final b in shown) blockWidget(b), ...footer],
      );
    } else {
      body = ReorderableListView.builder(
        key: const ValueKey('media-list-rows'),
        header: header,
        scrollController: _scroll,
        buildDefaultDragHandles: false,
        itemCount: visible.length,
        footer: footer.isEmpty
            ? null
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: footer,
              ),
        itemBuilder: (context, i) => ReorderableDelayedDragStartListener(
          key: ValueKey('media-member-${visible[i].member.entry.id}'),
          index: i,
          child: Material(
            type: MaterialType.transparency,
            child: folded > 0 && _showFinished && i == folded - 1
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      blockWidget(visible[i]),
                      _FinishedRow(
                        key: const ValueKey('media-list-finished-end'),
                        count: foldedRows,
                        open: true,
                        end: true,
                        onTap: _foldFromBelow,
                      ),
                    ],
                  )
                : blockWidget(visible[i]),
          ),
        ),
        onReorderItem: (from, to) => _reorder(
          list,
          visible,
          from,
          to,
          above: identical(visible, shown)
              ? const []
              : shown.sublist(0, folded),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _back),
        titleSpacing: 0,
        title: _searching
            ? TextField(
                key: const ValueKey('media-list-search'),
                controller: _query,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Search ${list.name}',
                  border: InputBorder.none,
                ),
                onChanged: (_) => setState(() {}),
              )
            : runs.length >= 2
            ? PopupMenuButton<String>(
                key: const ValueKey('media-run-switch'),
                tooltip: 'Solo or Together',
                initialValue: run!.id,
                onSelected: (id) => setState(() => _runId = id),
                itemBuilder: (_) => [
                  for (final r in runs.take(2))
                    CheckedPopupMenuItem(
                      value: r.id,
                      checked: r.id == run.id,
                      child: Text(r.queue),
                    ),
                ],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MediaBarTitle(list.name, onCut: _setTitleCut),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${run.queue} · ${progress.done} of ${progress.total}',
                          key: const ValueKey('media-list-count'),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                        Icon(
                          Icons.arrow_drop_down,
                          size: 18,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ],
                ),
              )
            : MediaBarTitle(list.name, onCut: _setTitleCut),
        actions: [
          // An empty list has nothing to count or search (rc.9 review).
          if (!_searching && runs.length < 2 && !nothing)
            Padding(
              padding: const EdgeInsets.only(left: 8, right: 4),
              child: Center(
                child: Text(
                  '${progress.done} of ${progress.total}',
                  key: const ValueKey('media-list-count'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          if (_searching || !nothing)
            IconButton(
              key: const ValueKey('media-list-search-toggle'),
              tooltip: _searching ? 'Close search' : 'Search',
              icon: Icon(_searching ? Icons.close : Icons.search),
              onPressed: () => setState(() {
                _searching = !_searching;
                if (!_searching) _query.clear();
              }),
            ),
          PopupMenuButton<String>(
            key: const ValueKey('media-list-menu'),
            tooltip: 'More',
            onSelected: (v) => _menu(list, run, v),
            itemBuilder: (_) => [
              for (final (value, label) in [
                ('rename', 'Edit list'),
                if (run != null) ('edit-run', 'Edit ${run.queue} run'),
                for (final q in mediaQueues)
                  if (!runs.any((r) => r.queue == q)) ('run-$q', 'Add to $q'),
                if (list.hidden.isNotEmpty)
                  ('hidden', 'Show ${list.hidden.length} hidden by filter'),
                ('delete', 'Delete list'),
              ])
                PopupMenuItem(
                  key: ValueKey('media-list-menu-$value'),
                  value: value,
                  child: Text(label),
                ),
            ],
          ),
        ],
      ),
      body: body,
    );
  }

  /// Moves a row of [shown]; [above] are the folded finished rows before
  /// them (a drop at the top lands right after those, where it shows).
  Future<void> _reorder(
    MediaList list,
    List<_Block> shown,
    int from,
    int to, {
    List<_Block> above = const [],
  }) async {
    if (to == from) return;
    final order = [...above, ...shown];
    from += above.length;
    to += above.length;
    final moved = order.removeAt(from);
    order.insert(to, moved);
    final before = to == 0 ? null : order[to - 1];
    // Anchor after the last row of the block above (its game).
    final after = before?.member.entry.id;
    final entry = moved.member.entry;
    // The dropped order shows until the store does (no snap back, rc.8).
    await _pendingOrder.hold(
      [for (final b in order) b.member.entry.id],
      widget.onApply(
        'Move ${entry.title}',
        (s) => [placeMemberChange(s, list.id, entry.id, after: after)],
      ),
      (fn) {
        if (mounted) setState(fn);
      },
    );
  }

  final _pendingOrder = PendingOrder<String>();

  /// Name, kind, notes and who shares the list (one action).
  Future<void> _editList(MediaList list) async {
    final base = MediaNotesBase.list(widget.state, list.id);
    final r = await showDialog<MediaListValues>(
      context: context,
      builder: (c) => MediaListDialog(
        name: list.name,
        kind: list.kind,
        notes: list.notes,
        owners: list.owners,
        people: widget.people,
      ),
    );
    if (r == null) return;
    final values = {
      if (r.name != list.name) 'name': r.name,
      if (r.kind != list.kind) 'kind': r.kind,
      if (r.owners.join(',') != ([...list.owners]..sort()).join(','))
        'owners': r.owners,
    };
    final engine = widget.textEngine;
    final notes = r.notes != base.text && engine != null;
    if (values.isEmpty && !notes) return;
    await widget.onApply(
      'Edit ${list.name}',
      (s) => [
        if (values.isNotEmpty) listChange(list.id, values: values),
        // List notes merge concurrent edits as task notes do.
        if (notes) ...mediaNotesChanges(engine, base, r.notes, list: true),
      ],
    );
  }

  /// The run's goal and which games it takes, or Delete (its row goes too).
  Future<void> _editRun(MediaList list, MediaRun run) async {
    final r = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (c) => MediaRunDialog(
        title: '${list.name} · ${run.queue}',
        goal: run.goal,
        scope: run.scope,
        since: run.since,
        today: widget.state.today,
        leftOut: mediaRunLeftOut(run),
      ),
    );
    if (r == null || r.isEmpty) return;
    if (r['deleted'] == true) {
      await widget.onApply(
        'Delete ${list.name} run (list kept)',
        (s) => runDeleteChanges(s, run),
      );
      if (mounted) setState(() => _runId = null);
      return;
    }
    await widget.onApply(
      'Edit ${list.name} run',
      (s) => [runChange(run.id, values: r)],
    );
  }

  /// Long-press a game: only the actions that change something (rule 24).
  /// A game left out of the run shown: include it again. A game the list
  /// doesn't count: count it again. A counted game: leave it out of the run
  /// shown or stop counting it in the list. Always: remove from the list.
  Future<void> _memberMenu(MediaList list, MediaRun? run, MediaEntry e) async {
    final inList = list.members.any((m) => m.entry.id == e.id);
    final listExcluded = list.excluded.any((m) => m.entry.id == e.id);
    final inRun = run?.members.any((m) => m.entry.id == e.id) ?? false;
    final leftOut = run != null && inList && !inRun;
    final choice = await showMediaMenu<String>(
      context,
      items: [
        // Which plays of this game the run shown counts (rc.12).
        if (run != null) ...mediaMemberSinceItems(widget.state, run, e),
        if (run != null && inList)
          MediaMenuItem(
            'run',
            inRun
                ? 'Leave out of ${run.queue} run'
                : 'Include in ${run.queue} run',
            icon: inRun
                ? Icons.remove_circle_outline
                : Icons.add_circle_outline,
            key: const ValueKey('media-member-run'),
          ),
        if (!leftOut)
          MediaMenuItem(
            'exclude',
            listExcluded
                ? 'Count in ${list.name} again'
                : "Don't count in ${list.name}",
            icon: listExcluded
                ? Icons.playlist_add_check
                : Icons.playlist_remove,
            subtitle: listExcluded ? null : 'Stays listed; no run includes it',
            key: const ValueKey('media-member-exclude'),
          ),
        MediaMenuItem(
          'remove',
          'Remove from ${list.name}',
          icon: Icons.delete_outline,
          key: const ValueKey('media-member-remove'),
        ),
      ],
    );
    if (mediaMemberSinceAction(widget.state, e, choice) case final a?) {
      await widget.onApply(a.label, a.changes);
      return;
    }
    switch (choice) {
      case 'run':
        await widget.onApply(
          inRun
              ? 'Leave ${e.title} out of ${run!.queue} run'
              : 'Include ${e.title} in ${run!.queue} run',
          (s) => [
            runChange(
              run.id,
              members: [
                {'entry': e.id, 'in': !inRun},
              ],
            ),
          ],
        );
      case 'exclude':
        await widget.onApply(
          listExcluded
              ? 'Count ${e.title} in ${list.name} again'
              : 'Stop counting ${e.title} in ${list.name}',
          (s) => [
            listChange(
              list.id,
              members: [
                {'entry': e.id, 'excluded': !listExcluded},
              ],
            ),
          ],
        );
      case 'remove':
        await widget.onApply(
          'Remove ${e.title} from ${list.name}',
          (s) => [
            listChange(
              list.id,
              members: [
                {'entry': e.id, 'in': false},
              ],
            ),
          ],
        );
    }
  }

  Future<void> _menu(MediaList list, MediaRun? run, String v) async {
    switch (v) {
      case 'hidden':
        _showHidden(list);
      case 'rename':
        await _editList(list);
      case 'edit-run':
        await _editRun(list, run!);
      case 'delete':
        await widget.onApply(
          'Delete ${list.name}',
          (s) => deleteListChanges(s, list.id),
        );
        if (mounted) _back();
      case final v when v.startsWith('run-'):
        // The list as a row of that queue, at the top (one action).
        final q = v.substring(4);
        final id = newMediaId();
        await widget.onApply(
          'Add ${list.name} to $q',
          (s) => createRunChanges(
            s,
            id: id,
            list: list.id,
            person: widget.person,
            queue: q,
            household: widget.people.keys,
          ),
        );
        if (mounted) setState(() => _runId = id);
    }
  }

  void _showHidden(MediaList list) {
    final titles = _rowTitles(list);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: Text('Hidden by filter (${list.hidden.length})'),
          ),
          body: ListView(
            key: const ValueKey('media-hidden-rows'),
            children: [
              for (final m in list.hidden)
                ListTile(
                  key: ValueKey('media-hidden-${m.entry.id}'),
                  leading: MediaCover(
                    entry: m.entry,
                    coverImage: widget.coverImage,
                  ),
                  title: Text(
                    titles[m.entry.id] ?? m.entry.title,
                    semanticsLabel: m.entry.title,
                  ),
                  subtitle: m.entry.released == null
                      ? null
                      : Text(m.entry.released!.substring(0, 4)),
                  onTap: () => widget.onOpenEntry(m.entry.id),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Each member's row title: without the list's name in front where a
/// subtitle follows it, decided row by row (see [memberRowTitles]). Every
/// row the list shows: members, excluded and hidden by filter.
Map<String, String> _rowTitles(MediaList list) {
  final entries = [
    for (final m in [...list.members, ...list.excluded, ...list.hidden])
      m.entry,
  ];
  final short = memberRowTitles(list.name, [for (final e in entries) e.title]);
  return {for (final (i, e) in entries.indexed) e.id: short[i]};
}

class _RowContext {
  const _RowContext({
    required this.titles,
    required this.state,
    required this.person,
    required this.list,
    required this.next,
    required this.run,
    required this.people,
    required this.coverImage,
    required this.onOpenEntry,
    required this.onLongPress,
    required this.markWidth,
  });
  final MediaState state;
  final String person;
  final MediaList list;
  final MediaEntry? next;

  /// The run shown, if any: its company decides which planned replay
  /// counts, and it marks members saved for last (rc.11).
  final MediaRun? run;
  final Map<String, String> people;
  final MediaCoverImage? coverImage;
  final MediaOpenEntry onOpenEntry;
  final void Function(MediaEntry) onLongPress;
  final double markWidth;

  /// Entry id to row title ([_rowTitles]).
  final Map<String, String> titles;
  String titleOf(MediaEntry e) => titles[e.id] ?? e.title;
}

/// Folding starts at this many leading finished rows (request 2026-12-20).
const _foldAtLeast = 5;

/// `N finished`: the list's leading finished rows, folded (rc.12). Tap
/// opens them in place, as ordinary rows below it; tap again folds them.
class _FinishedRow extends StatelessWidget {
  const _FinishedRow({
    super.key,
    required this.count,
    required this.open,
    required this.onTap,
    this.end = false,
  });
  final int count;
  final bool open;
  final VoidCallback onTap;

  /// The row after the opened rows: `Hide N finished`, a divider above.
  final bool end;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final row = Semantics(
      button: true,
      expanded: open,
      child: InkWell(
        key: end ? null : const ValueKey('media-list-finished'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              SizedBox(
                width: 36,
                child: Icon(
                  Icons.check_circle,
                  color: scheme.primary,
                  semanticLabel: null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  end ? 'Hide $count finished' : '$count finished',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              Icon(
                open ? Icons.expand_less : Icons.expand_more,
                color: scheme.onSurfaceVariant,
                semanticLabel: open ? 'Hide' : 'Show',
              ),
            ],
          ),
        ),
      ),
    );
    return end
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [const Divider(height: 1), row],
          )
        : row;
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

class _MemberRow extends StatelessWidget {
  const _MemberRow(
    this.ctx,
    this.member, {
    this.indent = false,
    this.excluded = false,
  });
  final _RowContext ctx;
  final MediaMember member;
  final bool indent, excluded;

  Widget? _mark(BuildContext context, MediaEntry e) {
    final scheme = Theme.of(context).colorScheme;
    final s = ctx.state;
    final list = ctx.list;
    if (excluded) return null;
    if (list.shared) {
      final marks = <Widget>[];
      var any = false;
      // From the day the run shown counts this member, if any (rc.12).
      final since = ctx.run?.sinceOf(e.id);
      final together = since == null && s.doneBy(e, list.owners);
      for (final (i, owner) in list.owners.indexed) {
        final done =
            together ||
            (since == null
                ? s.doneFor(e, owner)
                : s.doneSince(
                    e,
                    owner,
                    since,
                    company: ctx.run!.queue != 'Together',
                  ));
        final watched = since == null
            ? e.watched[owner]
            : s.episodesSince(e, owner, since).length;
        if (!done && (watched == null || watched == 0 || e.episodes == null)) {
          marks.add(SizedBox(width: ctx.markWidth));
          continue;
        }
        any = true;
        marks.add(
          SizedBox(
            width: ctx.markWidth,
            child: Align(
              alignment: Alignment.centerRight,
              child: MediaPersonMark(
                name: ctx.people[owner] ?? '?',
                index: i,
                done: done,
                watched: watched,
                episodes: e.episodes,
              ),
            ),
          ),
        );
      }
      if (!any) {
        return identical(e, ctx.next) ? _nextLabel(context) : null;
      }
      return Row(mainAxisSize: MainAxisSize.min, children: marks);
    }
    final p = ctx.person;
    if (e.activeOf(p) != null) {
      return Icon(
        Icons.play_circle_outline,
        color: scheme.primary,
        semanticLabel: 'Playing',
      );
    }
    final done = s.doneFor(e, p);
    final run = ctx.run;
    // A run shows ↻ for a member it waits to see played again (rc.12,
    // [MediaState.runReplay]; also when only this person has); a list with
    // no run, for a planned replay.
    final replay = run == null
        ? e.plannedOf(p) != null
        : run.sinceOf(e.id) != null && !s.runDone(run, e);
    if (done && replay) {
      final icon = Icon(
        Icons.replay,
        color: scheme.primary,
        semanticLabel: run == null ? 'Replay planned' : 'To replay',
      );
      return run != null && identical(e, ctx.next)
          ? Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [_nextLabel(context), icon],
            )
          : icon;
    }
    if (done) {
      return Icon(
        Icons.check_circle,
        color: scheme.primary,
        semanticLabel: 'Done',
      );
    }
    if (identical(e, ctx.next)) return _nextLabel(context);
    if (run != null && run.last.contains(e.id)) return _lastLabel(context);
    return null;
  }

  Widget _nextLabel(BuildContext context) => Text(
    'Next',
    style: Theme.of(context).textTheme.labelLarge?.copyWith(
      color: Theme.of(context).colorScheme.primary,
    ),
  );

  /// A member the run shown saves for last (rc.11), until it is Next.
  Widget _lastLabel(BuildContext context) => Text(
    'Last',
    key: const ValueKey('media-member-last'),
    semanticsLabel: 'Saved for last',
    style: Theme.of(context).textTheme.labelLarge?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final e = member.entry;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = ctx.state.today;
    final released = e.released;
    final unreleased = released != null && !mediaReleased(released, today);
    final remake = e.remakeOf == null ? null : ctx.state.remakeTarget(e);
    final version = e.versionPick;
    final line2 = <Widget>[];
    void add(Widget w) => line2.add(w);

    final small = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    if (ctx.list.shared && e.type != 'Game') add(Text(e.type));
    if (released != null) {
      add(Text(unreleased ? mediaDate(released) : released.substring(0, 4)));
    }
    if (version != null) {
      add(MediaInlineChip(version.label ?? version.name));
    }
    if (remake != null) {
      add(Text('Remake of ${remake.title}'));
    }
    final undecided = indent || excluded
        ? const <MediaCatalogItem>[]
        : e.undecidedAddons(today);
    final mark = _mark(context, e);
    // Rows in order reorder by long-press drag; a row in Excluded (not
    // draggable) long-presses to its menu, to take it back in. The menu
    // opens from the keyboard too, as on Task rows.
    final menu = excluded ? () => ctx.onLongPress(e) : null;
    // A right click opens the menu on any row, anchored there (rc.8).
    final row0 = InkWell(
      key: ValueKey('media-member-row-${e.id}'),
      onTap: () => ctx.onOpenEntry(e.id),
      onLongPress: menu,
      child: Padding(
        padding: EdgeInsets.fromLTRB(indent ? 40 : 16, 8, 16, 8),
        child: Row(
          children: [
            MediaCover(
              entry: e,
              coverImage: ctx.coverImage,
              width: indent ? 28 : 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  // A shared list's owner columns beside a large-text title
                  // leave it a few letters (rc.8 item 5, request 2026-12-14:
                  // "Neither seems great. Is there no better option?"): the
                  // title then takes the whole width and wraps, and year and
                  // progress share the line below it.
                  final scaler = MediaQuery.textScalerOf(context);
                  final markSpace = ctx.list.shared && mark != null
                      ? 12 + ctx.list.owners.length * ctx.markWidth
                      : 0.0;
                  final stacked =
                      markSpace > 0 &&
                      box.maxWidth - markSpace < scaler.scale(14) * 8;
                  final details = line2.isEmpty
                      ? null
                      : DefaultTextStyle.merge(
                          style: small,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          child: _InOrderLine(items: line2),
                        );
                  if (stacked) {
                    return Column(
                      key: ValueKey('media-member-stacked-${e.id}'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          ctx.titleOf(e),
                          semanticsLabel: e.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge,
                        ),
                        // Type, year and progress get the full width (rc.8
                        // review: beside the marks the year was cut off),
                        // the people's marks under them, at the row's end
                        // so they line up row to row.
                        ?details,
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: mark!,
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              ctx.titleOf(e),
                              semanticsLabel: e.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge,
                            ),
                            ?details,
                          ],
                        ),
                      ),
                      if (mark != null) ...[const SizedBox(width: 12), mark],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    final row = Listener(
      onPointerDown: (p) => MediaMenuAnchor.set(p.position),
      child: GestureDetector(
        // Right click only; the row's own node keeps the actions.
        excludeFromSemantics: true,
        onSecondaryTapUp: (d) {
          MediaMenuAnchor.set(d.globalPosition);
          ctx.onLongPress(e);
        },
        child: row0,
      ),
    );
    final children = <Widget>[
      Opacity(
        opacity: unreleased ? 0.55 : 1,
        child: Builder(
          builder: (context) => RowMenuKeys(
            onMenu: menu == null
                ? null
                : () {
                    MediaMenuAnchor.setFrom(context);
                    menu();
                  },
            child: row,
          ),
        ),
      ),
      if (undecided.isNotEmpty)
        InkWell(
          key: ValueKey('media-addons-link-${e.id}'),
          onTap: () => ctx.onOpenEntry(e.id, section: MediaEntrySection.addons),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(64, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        undecided.length == 1
                            ? '1 add-on not decided'
                            : '${undecided.length} add-ons not decided',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.primary,
                        ),
                      ),
                      Text(
                        undecided.map((a) => a.name).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: small,
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
    ];
    return Column(mainAxisSize: MainAxisSize.min, children: children);
  }
}

/// A row's line 2 (type · year · version chip · remake): items keep their
/// natural width in order and later ones shrink (ellipsize) first, so the
/// line never overflows at large text, however narrow the title column is;
/// an item without room for about four characters is left out.
/// A `Row` of `Flexible`s would split the space evenly and cut a long chip
/// even when the line fits.
/// Items are joined with ` · `; a separator shows only if the item after it
/// gets some room.
class _InOrderLine extends MultiChildRenderObjectWidget {
  _InOrderLine({required List<Widget> items})
    : super(
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) const Text(' · '),
            item,
          ],
        ],
      );

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderInOrderLine(_minItem(context));

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderInOrderLine renderObject,
  ) => renderObject.minItem = _minItem(context);

  static double _minItem(BuildContext context) => MediaQuery.textScalerOf(
    context,
  ).scale(4 * (DefaultTextStyle.of(context).style.fontSize ?? 14));
}

class _InOrderParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderInOrderLine extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _InOrderParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _InOrderParentData> {
  _RenderInOrderLine(this._minItem);

  double _minItem;
  double get minItem => _minItem;
  set minItem(double value) {
    if (value == _minItem) return;
    _minItem = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _InOrderParentData) {
      child.parentData = _InOrderParentData();
    }
  }

  Size _layout(BoxConstraints constraints, {required bool dry}) {
    var x = 0.0;
    final sizes = <Size>[];
    Size place(RenderBox child, BoxConstraints c) => dry
        ? child.getDryLayout(c)
        : (child..layout(c, parentUsesSize: true)).size;
    final none = BoxConstraints.tight(Size.zero);
    var i = 0;
    var full = false;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final left = constraints.maxWidth - x;
      // An item shows whole or with at least [minItem] of it before the
      // ellipsis; once one is left out, so is the rest of the line.
      final fits =
          !full &&
          left > 0 &&
          left >=
              math.min(child.getMaxIntrinsicWidth(double.infinity), minItem);
      if (!fits) full = true;
      final size = place(
        child,
        fits
            ? BoxConstraints(maxWidth: left, maxHeight: constraints.maxHeight)
            : none,
      );
      // Children alternate item, separator, item…: a separator whose item
      // got no room goes too.
      if (i.isEven && i > 0 && size.width <= 0 && sizes.last.width > 0) {
        final separator = childBefore(child)!;
        x -= sizes.last.width;
        sizes.last = place(separator, none);
      }
      sizes.add(size);
      x += size.width;
      i++;
    }
    var height = 0.0;
    for (final size in sizes) {
      if (size.height > height) height = size.height;
    }
    if (!dry) {
      x = 0;
      var i = 0;
      for (var child = firstChild; child != null; child = childAfter(child)) {
        final size = sizes[i++];
        (child.parentData! as _InOrderParentData).offset = Offset(
          x,
          (height - size.height) / 2,
        );
        x += size.width;
      }
    }
    return constraints.constrain(Size(x, height));
  }

  @override
  void performLayout() => size = _layout(constraints, dry: false);

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _layout(constraints, dry: true);

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) {
    var w = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      w += child.getMaxIntrinsicWidth(height);
    }
    return w;
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      computeMaxIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) {
    var h = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final c = child.getMaxIntrinsicHeight(double.infinity);
      if (c > h) h = c;
    }
    return h;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (child.size.width <= 0) continue;
      final data = child.parentData! as _InOrderParentData;
      context.paintChild(child, data.offset + offset);
    }
  }
}
