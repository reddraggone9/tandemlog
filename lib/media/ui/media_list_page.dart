import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show kLongPressTimeout, kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../presentation/pending_order.dart';
import '../../presentation/row_menu_keys.dart';
import '../../presentation/section_chrome.dart';
import '../../text/native_text_engine.dart';
import '../catalog/catalog.dart' show TmdbRef, tmdbSeasonPath;
import '../list_groups.dart';
import '../media_changes.dart';
import '../media_episode_guide.dart';
import '../member_titles.dart';
import '../media_notes.dart';
import '../media_record.dart';
import '../media_state.dart';
import 'media_edit_dialogs.dart';
import 'media_list_group_rows.dart';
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
    this.episodes,
  });
  final MediaState state;
  final String listId;

  /// Where an unfolded show's seasons and episodes come from (null: only
  /// the Episode entries the workspace has).
  final MediaEpisodeSource? episodes;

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
  String get id => member.entry.id;
}

/// One item of the list: a row, a group's header, or a line that belongs to
/// the row before it.
class _Item {
  _Item.row(this.at, this.child, {required this.key, this.group})
    : header = false,
      drags = true,
      open = true;
  _Item.header(MediaListGroup this.group, this.child, {required this.open})
    : key = 'media-group-${group.key}',
      at = group.start,
      header = true,
      drags = true;
  _Item.line(this.at, this.child, {required this.key, this.group})
    : header = false,
      drags = false,
      open = true;
  final String key;

  /// The row it is, starts with or belongs to, in the full order (-1: the
  /// `Hide N finished` line).
  final int at;
  final MediaListGroup? group;
  final bool header, drags, open;
  final Widget Function() child;
}

/// Read in this visit for an unfolded show: null while reading, `value` null
/// when it couldn't be.
class _Read<T> {
  T? value;
  bool done = false;
}

/// At most this many rows show with every group open; a longer list opens
/// only the group that holds Next.
const _shortList = 20;

/// An open group with this many rows also folds from under them.
const _groupEndAtLeast = 10;

class _MediaListPageState extends State<MediaListPage> {
  String? _runId;
  bool _searching = false;

  /// The leading finished rows are shown (the `N finished` row opened).
  bool _showFinished = false;

  /// The whole of long notes is shown (for this visit, as the folds).
  bool _notesOpen = false;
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

  // Groups (design/media.md §11 "Groups in a list"). Everything a person
  // folds or opens lasts for this visit: the page's state goes when they
  // leave the list (request 2026-12-22: "go back to the default state after
  // I navigate away"), and stays while an entry is open over it.
  final _groupOpen = <String, bool>{};
  final _heldNext = <String>{};
  bool? _grouped, _short;
  MediaState? _groupsState;
  List<String> _groupsRows = const [];
  List<MediaListGroup> _groups = const [];
  Map<String, String> _groupTitles = const {};
  List<_Item> _items = const [];

  /// The open group a long press is picking up: it shows folded meanwhile,
  /// so the whole block moves under the finger.
  String? _picked;
  Timer? _pick;
  Offset? _down;
  bool _moved = false;
  int? _dragFrom;
  final _headerKeys = <String, GlobalKey>{};

  // Shows unfolded in this visit, by entry (a season: `entry/season`).
  final _unfolded = <String>{};
  final _seasons = <int, _Read<List<MediaGuideSeason>>>{};
  final _episodes = <(int, int), _Read<List<MediaGuideEpisode>>>{};

  void _groupRows(MediaState state, MediaList list, List<_Block> rows) {
    final ids = [for (final b in rows) b.id];
    if (identical(state, _groupsState) && listEquals(ids, _groupsRows)) return;
    _groupsState = state;
    _groupsRows = ids;
    final entries = [for (final b in rows) b.member.entry];
    _groups = mediaListGroups(state, list, entries);
    _groupTitles = {};
    for (final g in _groups) {
      final of = entries.sublist(g.start, g.end);
      if (g.show != null) {
        for (final e in of) {
          final u = mediaEpisodeUnit(state, e);
          if (u != null && u.named && u.rest != null) {
            _groupTitles[e.id] = 'E${u.episode} ${u.rest}';
          }
        }
      } else if (g.years == null) {
        final short = memberRowTitles(g.title, [for (final e in of) e.title]);
        for (final (i, e) in of.indexed) {
          if (short[i] != e.title) _groupTitles[e.id] = short[i];
        }
      }
    }
  }

  bool _isOpen(MediaListGroup g) =>
      _picked != g.key &&
      (_groupOpen[g.key] ?? (_short! || _heldNext.contains(g.key)));

  void _toggleGroup(MediaListGroup g) =>
      setState(() => _groupOpen[g.key] = !_isOpen(g));

  /// Folds [g] from the row under it and brings its header into view.
  void _foldGroupFromBelow(MediaListGroup g, int rows) {
    final position = _scroll.position;
    setState(() => _groupOpen[g.key] = false);
    position.jumpTo(
      math.max(
        position.minScrollExtent,
        position.pixels - rows * _rowHeight(context),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final header = _headerKeys[g.key]?.currentContext;
      if (header != null && header.mounted) {
        unawaited(Scrollable.ensureVisible(header, alignment: 0.1));
      }
    });
  }

  double _rowHeight(BuildContext context) => math.max(
    64,
    16 + MediaQuery.textScalerOf(context).scale(16 * 1.5 + 12 * 1.34),
  );

  void _pointerDown(PointerDownEvent event) {
    _down = event.position;
    _moved = false;
  }

  void _pointerMove(PointerMoveEvent event) {
    final from = _down;
    if (from != null && (event.position - from).distance > kTouchSlop) {
      _moved = true;
      if (_dragFrom == null) _pick?.cancel();
    }
  }

  void _pointerEnd() {
    _pick?.cancel();
    if (_picked != null && _dragFrom == null) setState(() => _picked = null);
  }

  /// Folds an open group just before the long press picks it up.
  void _pickUp(MediaListGroup g) {
    if (!_isOpen(g)) return;
    _pick?.cancel();
    _pick = Timer(kLongPressTimeout - const Duration(milliseconds: 80), () {
      if (mounted && !_moved) setState(() => _picked = g.key);
    });
  }

  void _dragEnded(MediaList list, int index) {
    final item = _dragFrom == null || _dragFrom! >= _items.length
        ? null
        : _items[_dragFrom!];
    final still = !_moved && index == _dragFrom;
    _dragFrom = null;
    if (_picked != null) {
      // After the drop has settled: the rows return with the new order.
      _pick?.cancel();
      _pick = Timer(const Duration(milliseconds: 600), () {
        if (mounted && _picked != null) setState(() => _picked = null);
      });
    }
    // A long press let go in place asks for the group's menu.
    if (still && item != null && item.header) {
      if (_down != null) MediaMenuAnchor.set(_down!);
      unawaited(_groupMenu(list, item.group!));
    }
  }

  @override
  void initState() {
    super.initState();
    _runId = widget.runId;
  }

  @override
  void dispose() {
    _pick?.cancel();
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
    final first = _showFinished ? 0 : folded;
    if (q.isEmpty) {
      _groupRows(state, list, shown);
      _short ??= shown.length - first <= _shortList;
    }
    final canGroup = q.isEmpty && _groups.isNotEmpty;
    final grouped =
        canGroup && (_grouped ??= mediaGroupsByDefault(_groups, shown.length));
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
      onFold: _foldFor(state),
    );

    Widget blockWidget(_Block b, {String? title}) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MemberRow(ctx, b.member, title: title),
        for (final a in b.addons) _MemberRow(ctx, a, indent: true),
      ],
    );

    bool counted(MediaEntry e) => run != null
        ? state.runDone(run, e)
        : state.doneBy(e, list.shared ? list.owners : [widget.person]);
    final items = <_Item>[];
    void addRow(int at, [MediaListGroup? g]) {
      final b = shown[at];
      final title = g == null ? null : _groupTitles[b.id];
      Widget wrap(Widget child) =>
          g == null ? child : MediaGroupRail(child: child);
      items.add(
        _Item.row(
          at,
          () => wrap(blockWidget(b, title: title)),
          key: 'media-member-${b.id}',
          group: g,
        ),
      );
      if (!_unfolded.contains(b.id)) return;
      for (final (key, line) in _episodeLines(ctx, b.member.entry)) {
        items.add(
          _Item.line(
            at,
            () => wrap(MediaGroupRail(child: line())),
            key: 'media-episodes-${b.id}-$key',
            group: g,
          ),
        );
      }
    }

    void addHide() => items.add(
      _Item.line(
        -1,
        () => _FinishedRow(
          count: foldedRows,
          open: true,
          end: true,
          onTap: _foldFromBelow,
        ),
        key: 'media-list-finished-end',
      ),
    );
    // Where `Hide N finished` goes: under the finished rows, or above the
    // group they reach into.
    var hideAt = folded > 0 && _showFinished ? folded : -1;
    var at = first;
    for (final g in grouped ? _groups : const <MediaListGroup>[]) {
      if (g.end <= first) continue;
      while (at < g.start) {
        if (at == hideAt) addHide();
        addRow(at++);
      }
      if (hideAt >= g.start && hideAt < g.end) {
        addHide();
        hideAt = -1;
      }
      final members = [
        for (final b in shown.getRange(g.start, g.end)) ...[
          b.member.entry,
          for (final a in b.addons) a.entry,
        ],
      ];
      final next = progress.next;
      final holdsNext = next != null && members.any((e) => identical(e, next));
      if (holdsNext) _heldNext.add(g.key);
      final open = _isOpen(g);
      final done = members.where(counted).length;
      items.add(
        _Item.header(
          g,
          () => Listener(
            onPointerDown: (_) => _pickUp(g),
            child: MediaGroupHeader(
              key: _headerKeys[g.key] ??= GlobalKey(),
              title: g.title,
              cover: MediaCover(
                entry: holdsNext
                    ? next
                    : members.where((e) => !counted(e)).firstOrNull ??
                          members.first,
                coverImage: widget.coverImage,
              ),
              open: open,
              done: done,
              total: members.length,
              details: [
                ?g.years,
                if (holdsNext && !open)
                  'Next: ${_groupTitles[next.id] ?? ctx.titleOf(next)}',
              ].join(' · ').nullIfEmpty,
              onTap: () => _toggleGroup(g),
              onMenu: () => _groupMenu(list, g),
            ),
          ),
          open: open,
        ),
      );
      final from = math.max(g.start, first);
      if (open) {
        for (var i = from; i < g.end; i++) {
          addRow(i, g);
        }
        if (g.end - from >= _groupEndAtLeast) {
          items.add(
            _Item.line(
              g.end - 1,
              () => MediaGroupRail(
                child: MediaGroupEnd(
                  title: g.title,
                  onTap: () => _foldGroupFromBelow(g, g.end - from),
                ),
              ),
              key: 'media-group-end-${g.key}',
              group: g,
            ),
          );
        }
      }
      at = g.end;
    }
    while (at < shown.length) {
      if (at == hideAt) addHide();
      addRow(at++);
    }
    if (hideAt == shown.length) addHide();
    _items = items;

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
                open: _notesOpen,
                onMore: () => setState(() => _notesOpen = !_notesOpen),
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
        children: [
          for (final b in shown) ...[
            blockWidget(b),
            if (_unfolded.contains(b.id))
              for (final (_, line) in _episodeLines(ctx, b.member.entry))
                MediaGroupRail(child: line()),
          ],
          ...footer,
        ],
      );
    } else {
      body = Listener(
        onPointerDown: _pointerDown,
        onPointerMove: _pointerMove,
        onPointerUp: (_) => _pointerEnd(),
        onPointerCancel: (_) => _pointerEnd(),
        child: ReorderableListView.builder(
          key: const ValueKey('media-list-rows'),
          header: header,
          scrollController: _scroll,
          buildDefaultDragHandles: false,
          itemCount: items.length,
          footer: footer.isEmpty
              ? null
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: footer,
                ),
          itemBuilder: (context, i) {
            final item = items[i];
            final child = Material(
              type: MaterialType.transparency,
              child: item.child(),
            );
            final key = ValueKey(item.key);
            return item.drags
                ? ReorderableDelayedDragStartListener(
                    key: key,
                    index: i,
                    child: child,
                  )
                : KeyedSubtree(key: key, child: child);
          },
          onReorderStart: (i) => _dragFrom = i,
          onReorderEnd: (i) => _dragEnded(list, i),
          onReorderItem: (from, to) =>
              _drop(list, shown, items, from, to, first),
        ),
      );
    }

    // A Together run counts what everyone in it has done, beside marks that
    // are this person's: the count says so (rc.13 review), under the name as
    // with two runs.
    final countBelow = runs.length >= 2 || run?.queue == 'Together';
    Widget runCount() => Text(
      '${run!.queue} · ${progress.done} of ${progress.total}',
      key: const ValueKey('media-list-count'),
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );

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
                        runCount(),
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
            : countBelow && !nothing
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  MediaBarTitle(list.name, onCut: _setTitleCut),
                  runCount(),
                ],
              )
            : MediaBarTitle(list.name, onCut: _setTitleCut),
        actions: [
          // An empty list has nothing to count or search (rc.9 review).
          if (!_searching && !countBelow && !nothing)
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
                if (grouped && _groups.any(_isOpen))
                  ('fold-all', 'Fold all groups'),
                if (grouped && !_groups.every(_isOpen))
                  ('open-all', 'Open all groups'),
                if (canGroup) ('group', 'Group by series'),
                ('delete', 'Delete list'),
              ])
                if (value == 'group')
                  CheckedPopupMenuItem(
                    key: const ValueKey('media-list-menu-group'),
                    value: value,
                    checked: grouped,
                    child: Text(label),
                  )
                else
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

  /// A drop in the list: item [from] of [items] now stands at [to]. A row
  /// goes right after the row above it (after a folded group's last row). A
  /// group never lands inside another: dragged up into one it goes before
  /// it, dragged down after it.
  Future<void> _drop(
    MediaList list,
    List<_Block> shown,
    List<_Item> items,
    int from,
    int to,
    int first,
  ) async {
    if (from == to) return;
    final moved = items[from];
    final above = to == 0 ? null : items[to > from ? to : to - 1];
    final down = to > from;
    final g = moved.group;
    var at = above == null
        ? first
        : above.at < 0
        ? first
        : !above.header
        ? above.at + 1
        : above.open && !(moved.header && down)
        ? math.max(above.at, first)
        : above.group!.end;
    if (above != null && above.at < 0) {
      // Under `Hide N finished`: before the row below that line.
      final below = to > from ? to + 1 : to;
      at = below < items.length ? items[below].at : shown.length;
    }
    if (moved.header) {
      await _moveBlock(list, shown, g!.start, g.end, _outside(at, g, down));
    } else {
      // The place just under an open group's header is the place above it:
      // one step down goes past the group's first row.
      if (down && above!.header && at == moved.at + 1) at++;
      await _moveBlock(
        list,
        shown,
        moved.at,
        moved.at + 1,
        math.min(at, shown.length),
      );
    }
  }

  /// [at], or the edge of the group it falls inside (never [moving]'s own).
  int _outside(int at, MediaListGroup moving, bool down) {
    if (!(_grouped ?? false)) return at;
    for (final h in _groups) {
      if (h.key != moving.key && h.start < at && at < h.end) {
        return down ? h.end : h.start;
      }
    }
    return at;
  }

  /// Moves rows [start] to [end] of [shown] to before row [at], one action.
  Future<void> _moveBlock(
    MediaList list,
    List<_Block> shown,
    int start,
    int end,
    int at,
  ) async {
    if (at >= start && at <= end) return;
    final block = shown.sublist(start, end);
    final order = [...shown.take(start), ...shown.skip(end)];
    final to = at > end ? at - block.length : at;
    order.insertAll(to, block);
    final after = to == 0 ? null : order[to - 1].id;
    final group = _groups
        .where((g) => g.start == start && g.end == end)
        .firstOrNull;
    // A group picked up open shows its rows again where it landed.
    _picked = null;
    // The dropped order shows until the store does (no snap back, rc.8).
    await _pendingOrder.hold(
      [for (final b in order) b.id],
      widget.onApply(
        'Move ${group?.title ?? block.first.member.entry.title}',
        (s) => [
          placeMembersChange(s, list.id, [
            for (final b in block) b.id,
          ], after: after),
        ],
      ),
      (fn) {
        if (mounted) setState(fn);
      },
    );
  }

  /// A group's menu: the moves a drag does, for the keyboard and for places
  /// too far to drag to.
  Future<void> _groupMenu(MediaList list, MediaListGroup g) async {
    final rows = _groupsRows.length;
    final top = _items.where((i) => i.at >= 0).firstOrNull?.at ?? 0;
    final choice = await showMediaMenu<String>(
      context,
      items: [
        if (g.start > top) ...[
          const MediaMenuItem(
            'up',
            'Move up',
            icon: Icons.arrow_upward,
            key: ValueKey('media-group-up'),
          ),
          const MediaMenuItem(
            'top',
            'Move to top',
            icon: Icons.vertical_align_top,
            key: ValueKey('media-group-top'),
          ),
        ],
        if (g.end < rows) ...[
          const MediaMenuItem(
            'down',
            'Move down',
            icon: Icons.arrow_downward,
            key: ValueKey('media-group-down'),
          ),
          const MediaMenuItem(
            'bottom',
            'Move to bottom',
            icon: Icons.vertical_align_bottom,
            key: ValueKey('media-group-bottom'),
          ),
        ],
      ],
    );
    if (choice == null || !mounted) return;
    // The list may have changed while the menu was open.
    final now = _groups.where((x) => x.key == g.key).firstOrNull;
    final l = widget.state.list(list.id);
    if (now == null || l == null) return;
    int startOf(int row) =>
        _groups
            .where((h) => h.start <= row && row < h.end)
            .firstOrNull
            ?.start ??
        row;
    int endOf(int row) =>
        _groups.where((h) => h.start <= row && row < h.end).firstOrNull?.end ??
        row + 1;
    final at = switch (choice) {
      'up' => startOf(now.start - 1),
      'down' => endOf(now.end),
      'top' => startOf(top),
      _ => _groupsRows.length,
    };
    final byId = {
      for (final m in l.members)
        if (!m.addon) m.entry.id: _Block(m),
    };
    await _moveBlock(
      l,
      [for (final id in _groupsRows) ?byId[id]],
      now.start,
      now.end,
      at,
    );
  }

  /// The TMDB show, and season for a Season entry, whose episodes [e] can
  /// unfold.
  static ({int show, int? season})? _showOf(MediaEntry e) {
    final id = e.ids['tmdb'];
    if (e.type == 'Show') {
      final ref = TmdbRef.parse(id);
      return ref == null || !ref.isShow ? null : (show: ref.id, season: null);
    }
    if (e.type != 'Season') return null;
    final path = tmdbSeasonPath(id);
    return path == null || path.episode != null
        ? null
        : (show: path.show, season: path.season);
  }

  /// The chevron's action for a row, or null when it has nothing to unfold.
  ({bool open, VoidCallback toggle})? Function(MediaEntry) _foldFor(
    MediaState state,
  ) => (e) {
    final of = _showOf(e);
    if (of == null) return null;
    if (!(widget.episodes?.canLoad ?? false) &&
        state.episodeEntriesOf(e).isEmpty) {
      return null;
    }
    return (
      open: _unfolded.contains(e.id),
      toggle: () => setState(() {
        if (!_unfolded.remove(e.id)) _unfolded.add(e.id);
      }),
    );
  };

  void _read<K, T>(
    Map<K, _Read<T>> into,
    K key,
    Future<T?> Function(MediaEpisodeSource) from,
  ) {
    final source = widget.episodes;
    if (source == null || into.containsKey(key)) return;
    final read = into[key] = _Read<T>();
    unawaited(
      from(source).then<T?>((v) => v, onError: (Object _) => null).then((
        value,
      ) {
        read
          ..value = value
          ..done = true;
        if (mounted) setState(() {});
      }),
    );
  }

  /// The lines under unfolded show or season [e]: its seasons, each opening
  /// to its episodes; a show with one season goes straight to them. Read
  /// from the catalogue when a person unfolds it, never written.
  List<(String, Widget Function())> _episodeLines(
    _RowContext ctx,
    MediaEntry e,
  ) {
    final of = _showOf(e);
    if (of == null) return const [];
    final state = ctx.state;
    final entries = <(int, int), MediaEntry>{
      for (final x in state.episodeEntriesOf(e))
        if (tmdbSeasonPath(x.ids['tmdb']) case final p?)
          if (p.episode != null) (p.season, p.episode!): x,
    };
    _read(_seasons, of.show, (s) => s.seasons(of.show));
    final read = _seasons[of.show];
    if (read != null && !read.done) {
      return [('loading', () => const MediaEpisodeStatus())];
    }
    (String, Widget Function()) failed(VoidCallback retry) =>
        ('failed', () => MediaEpisodeStatus(onRetry: () => setState(retry)));
    var seasons = read?.value;
    if (seasons == null) {
      // Only the episodes the workspace has.
      if (entries.isEmpty) return [failed(() => _seasons.remove(of.show))];
      final counts = <int, int>{};
      for (final (s, _) in entries.keys) {
        counts[s] = (counts[s] ?? 0) + 1;
      }
      seasons = [
        for (final s in counts.keys.toList()..sort())
          MediaGuideSeason(s, counts[s]!),
      ];
    }
    final seen = _Watched(ctx, e, seasons, of.season);
    final out = <(String, Widget Function())>[];
    // The episodes of a season row sit behind a line of their own.
    void episodes(MediaGuideSeason season, {required bool deep}) {
      Widget wrap(Widget child) => deep ? MediaGroupRail(child: child) : child;
      final key = (of.show, season.number);
      _read(_episodes, key, (s) => s.episodes(of.show, season.number));
      final read = _episodes[key];
      if (read != null && !read.done) {
        out.add(('loading-${season.number}', () => const MediaEpisodeStatus()));
        return;
      }
      final own = [
        for (final x in entries.entries)
          if (x.key.$1 == season.number)
            MediaGuideEpisode(
              x.key.$2,
              name: mediaEpisodeUnit(state, x.value)?.rest ?? x.value.title,
              released: x.value.released,
            ),
      ]..sort((a, b) => a.number.compareTo(b.number));
      final rows = read?.value ?? own;
      if (rows.isEmpty) {
        out.add(failed(() => _episodes.remove(key)));
        return;
      }
      for (final (i, x) in rows.indexed) {
        final released =
            x.released == null || mediaReleased(x.released!, state.today);
        out.add((
          's${season.number}e${x.number}',
          () => wrap(
            MediaEpisodeLine(
              title: 'E${x.number}${x.name == null ? '' : ' ${x.name}'}',
              details: released ? null : mediaDate(x.released!),
              dimmed: !released,
              marks: seen.marks(season.number, x.number, i),
              onTap: () => widget.onOpenEntry(
                entries[(season.number, x.number)]?.id ?? e.id,
              ),
            ),
          ),
        ));
      }
    }

    if (of.season != null) {
      episodes(
        seasons.where((s) => s.number == of.season).firstOrNull ??
            MediaGuideSeason(of.season!, e.episodes ?? 0),
        deep: false,
      );
      return out;
    }
    // One season goes straight to its episodes; specials keep a line.
    final regular = seasons.where((s) => s.number != 0);
    final only = seasons.length == 1 || regular.length == 1
        ? (regular.firstOrNull ?? seasons.single)
        : null;
    if (only != null) episodes(only, deep: false);
    for (final s in seasons) {
      if (s == only) continue;
      final key = '${e.id}/${s.number}';
      final open = _unfolded.contains(key);
      out.add((
        's${s.number}',
        () => MediaEpisodeLine(
          title: s.number == 0 ? 'Specials' : 'Season ${s.number}',
          details: s.episodes == 1 ? '1 episode' : '${s.episodes} episodes',
          marks: seen.season(s),
          open: open,
          onTap: () => setState(() {
            if (!_unfolded.remove(key)) _unfolded.add(key);
          }),
        ),
      ));
      if (open) episodes(s, deep: true);
    }
    return out;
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
      case 'group':
        setState(() => _grouped = !(_grouped ?? false));
      case 'fold-all' || 'open-all':
        setState(() {
          for (final g in _groups) {
            _groupOpen[g.key] = v == 'open-all';
          }
        });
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
    required this.onFold,
    required this.markWidth,
  });
  final MediaState state;
  final String person;
  final MediaList list;
  final MediaEntry? next;

  /// The chevron of a show that can unfold its episodes (else null).
  final ({bool open, VoidCallback toggle})? Function(MediaEntry) onFold;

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

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}

/// Which episodes of a show or season its unfolded lines mark watched, for
/// the page's person or each owner of a shared list. Only what is known: all
/// of them once the title is done; the watches recorded for the person; and
/// the first N when they entered "Watched up to N". A count that only a
/// source reports doesn't say which episodes, so it marks none (the show's
/// row says `23 of 62`).
class _Watched {
  _Watched(this.ctx, this.entry, List<MediaGuideSeason> seasons, int? only)
    : people = ctx.list.shared ? ctx.list.owners : [ctx.person] {
    var n = 0;
    for (final s in seasons) {
      if (s.number == 0 || (only != null && s.number != only)) continue;
      _before[s.number] = n;
      n += s.episodes;
    }
    final since = ctx.run?.sinceOf(entry.id);
    final state = ctx.state;
    for (final p in people) {
      _done[p] = since == null
          ? state.doneFor(entry, p)
          : state.doneSince(
              entry,
              p,
              since,
              company: ctx.run!.queue != 'Together',
            );
      _known[p] = state.knownEpisodes(entry, p, since: since);
      final own = (entry.manual['watched'] as Map?)?[p];
      _upTo[p] = since == null && own is int ? own : 0;
    }
  }
  final _RowContext ctx;
  final MediaEntry entry;
  final List<String> people;
  final _before = <int, int>{};
  final _done = <String, bool>{};
  final _known = <String, Set<String>>{};
  final _upTo = <String, int>{};

  /// [index]: the episode's place in its season.
  bool _saw(String p, int season, int episode, int index) =>
      (season != 0 && _done[p]!) ||
      _known[p]!.contains('s${season}e$episode') ||
      (_before.containsKey(season) && _before[season]! + index < _upTo[p]!);

  Widget? marks(int season, int episode, int index) => _row([
    for (final p in people) _saw(p, season, episode, index) ? (1, 1) : (0, 1),
  ]);

  Widget? season(MediaGuideSeason s) => _row([
    for (final p in people)
      (
        [
          for (var i = 0; i < s.episodes; i++)
            if (_saw(p, s.number, i + 1, i)) i,
        ].length,
        s.episodes,
      ),
  ]);

  Widget? _row(List<(int, int)> counts) {
    if (counts.every((c) => c.$1 == 0)) return null;
    if (!ctx.list.shared) {
      final (n, of) = counts.single;
      return n >= of
          ? Builder(
              builder: (context) => Icon(
                Icons.check_circle,
                color: Theme.of(context).colorScheme.primary,
                semanticLabel: 'Watched',
              ),
            )
          : Builder(
              builder: (context) => Text(
                '$n of $of',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, (n, of)) in counts.indexed)
          SizedBox(
            width: ctx.markWidth,
            child: n == 0
                ? null
                : Align(
                    alignment: Alignment.centerRight,
                    child: MediaPersonMark(
                      name: ctx.people[people[i]] ?? '?',
                      index: i,
                      done: n >= of,
                      watched: n,
                      episodes: of,
                    ),
                  ),
          ),
      ],
    );
  }
}

/// Folding starts at this many leading finished rows (request 2026-12-20).
const _foldAtLeast = 5;

/// `N finished`: the list's leading finished rows, folded (rc.12). Tap
/// opens them in place, as ordinary rows below it; tap again folds them.
class _FinishedRow extends StatelessWidget {
  const _FinishedRow({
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
      child: Material(
        color: end ? Colors.transparent : mediaFoldColor(context),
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
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: end ? null : FontWeight.w600,
                    ),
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
    this.title,
  });
  final _RowContext ctx;
  final MediaMember member;

  /// Its title inside a group, without the group's name in front.
  final String? title;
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
      final icon = Icon(
        Icons.check_circle,
        color: scheme.primary,
        semanticLabel: 'Done',
      );
      // Done by this person and still the run's Next: a Together run waits
      // for the others (rc.13 review: a list whose first films one person
      // had seen showed no Next at all).
      return identical(e, ctx.next)
          ? Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [_nextLabel(context), icon],
            )
          : icon;
    }
    if (identical(e, ctx.next)) return _nextLabel(context);
    if (run != null && run.last.contains(e.id)) return _lastLabel(context);
    return null;
  }

  /// How many episodes of a show or season partly watched (a shared list
  /// has each owner's count beside the title instead).
  int? _partlyWatched(MediaEntry e) {
    if (ctx.list.shared || (e.type != 'Show' && e.type != 'Season')) {
      return null;
    }
    final total = e.episodes;
    final since = ctx.run?.sinceOf(e.id);
    final n = since == null
        ? e.watched[ctx.person]
        : ctx.state.episodesSince(e, ctx.person, since).length;
    return n == null || n == 0 || total == null || n >= total ? null : n;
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
    final fold = indent || excluded ? null : ctx.onFold(e);
    final shownTitle = title ?? ctx.titleOf(e);
    final undecided = indent || excluded
        ? const <MediaCatalogItem>[]
        : e.undecidedAddons(today);
    // A show partly watched counts its episodes where a group counts its
    // rows.
    final part = excluded ? null : _partlyWatched(e);
    final status = _mark(context, e);
    final mark = part == null
        ? status
        : Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              ?status,
              Text(
                '$part of ${e.episodes}',
                semanticsLabel: '$part of ${e.episodes} episodes watched',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          );
    // Rows in order reorder by long-press drag; a row in Excluded (not
    // draggable) long-presses to its menu, to take it back in. The menu
    // opens from the keyboard too, as on Task rows.
    final menu = excluded ? () => ctx.onLongPress(e) : null;
    // A right click opens the menu on any row, anchored there (rc.8).
    final row0 = Material(
      color: fold?.open ?? false ? mediaFoldColor(context) : Colors.transparent,
      child: InkWell(
        key: ValueKey('media-member-row-${e.id}'),
        onTap: () => ctx.onOpenEntry(e.id),
        onLongPress: menu,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            indent ? 40 : 16,
            8,
            fold == null ? 16 : 4,
            8,
          ),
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
                            shownTitle,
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
                                shownTitle,
                                semanticsLabel: e.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  fontWeight: fold?.open ?? false
                                      ? FontWeight.w600
                                      : null,
                                ),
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
              if (fold != null)
                MediaShowFold(
                  key: ValueKey('media-show-fold-${e.id}'),
                  title: e.title,
                  open: fold.open,
                  onTap: fold.toggle,
                ),
            ],
          ),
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
