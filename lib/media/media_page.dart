import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';

import '../presentation/editor_surface.dart';
import '../presentation/failure_message.dart';
import '../presentation/list_row_surface.dart';
import '../presentation/section_content.dart';
import '../presentation/sticky_task_group.dart';
import '../presentation/task_toolbar.dart';
import '../presentation/toolbar_action.dart';
import 'media_changes.dart';
import 'media_editor.dart';
import 'media_rows.dart';
import 'media_state.dart';
import 'media_store.dart';

/// Writes one action built from the freshly admitted state; [label] names it
/// for Undo (`Start Twilight Princess`).
typedef MediaApply =
    Future<void> Function(
      String label,
      List<MediaChange> Function(MediaState) plan,
    );

/// The Media section (design/media.md §8): Slots, Lists, a List, All, Search,
/// and the entry editor as a side pane (wide) or a centered dialog (narrow).
/// The host owns writes and Undo; the page owns view choices.
class MediaPage extends StatefulWidget {
  const MediaPage({
    super.key,
    required this.state,
    required this.today,
    required this.onApply,
    this.onUndo,
    this.undoLabel = 'Undo',
    this.sectionMenu,
    this.userName,
    this.identityMenu,
    this.progress,
    this.busy = false,
    this.error,
    this.people = const ['Lee'],
    this.workspaceIdentity,
  });
  final MediaState state;
  final String Function() today;
  final MediaApply onApply;
  final FutureOr<void> Function()? onUndo;
  final String undoLabel;
  final Widget Function(bool compact)? sectionMenu;
  final String? userName;
  final Widget Function(Widget?)? identityMenu;
  final Widget? progress;
  final bool busy;
  final String? error;

  /// Household people offered for Who.
  final List<String> people;
  final Object? workspaceIdentity;

  @override
  State<MediaPage> createState() => MediaPageState();
}

class MediaPageState extends State<MediaPage> {
  MediaView? _view;
  String? _openList;
  final search = TextEditingController();
  MediaFilters filters = const MediaFilters();
  final _expanded = <String>{};
  String? _editing;
  final _scroll = ScrollController();
  String? _actionError;
  bool _wide = false;
  List<String>? _localOrder;
  MediaState? _orderState;

  /// Rows built for the current inputs; reused by rebuilds that change none.
  ({
    MediaState state,
    MediaView view,
    String? list,
    String query,
    MediaFilters filters,
    int expanded,
    List<MediaSection> sections,
  })?
  _memo;
  int _expandedRevision = 0;

  MediaView get view {
    final v = _view;
    if (v == MediaView.slots && widget.state.slots.isEmpty) {
      return MediaView.lists;
    }
    return v ??
        (widget.state.slots.isNotEmpty ? MediaView.slots : MediaView.lists);
  }

  String? get editing => _editing;
  String? get shownList => _openList;
  bool get closeBusy => false;

  /// Opens [entry]'s editor, as a tap on its row would.
  bool openEntry(String entry) {
    final e = widget.state.entries[entry];
    if (e == null || e.deleted) return false;
    setState(() => _editing = entry);
    return true;
  }

  /// Types [query] into Search, as the keyboard would.
  void searchFor(String query) => setState(() => search.text = query);

  /// Shows list [id], as a tap on its row would.
  void openList(String id) => _showList(id);

  Future<bool> requestCloseEditor() async {
    if (_editing != null && mounted) setState(() => _editing = null);
    return true;
  }

  @override
  void didUpdateWidget(covariant MediaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspaceIdentity != widget.workspaceIdentity) {
      _editing = null;
      _openList = null;
      _expanded.clear();
      _memo = null;
    }
    final e = _editing == null ? null : widget.state.entries[_editing];
    if (_editing != null && (e == null || e.deleted)) _editing = null;
    if (_openList != null &&
        !widget.state.lists.any((l) => l.id == _openList)) {
      _openList = null;
    }
    if (!identical(oldWidget.state, widget.state)) {
      _localOrder = null;
    }
  }

  @override
  void dispose() {
    search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  MediaList? get _list => _openList == null
      ? null
      : widget.state.lists.where((l) => l.id == _openList).firstOrNull;

  List<MediaSection> _sections() {
    final state = widget.state, query = search.text.trim();
    final memo = _memo;
    if (memo != null &&
        identical(memo.state, state) &&
        memo.view == view &&
        memo.list == _openList &&
        memo.query == query &&
        memo.filters == filters &&
        memo.expanded == _expandedRevision) {
      return memo.sections;
    }
    final list = _list;
    final sections = query.isNotEmpty
        ? mediaSearchSections(
            state,
            query,
            filters: view == MediaView.all ? filters : const MediaFilters(),
          )
        : switch (view) {
            MediaView.slots => mediaSlotSections(state),
            MediaView.lists when list != null => mediaMemberSections(
              list,
              toggled: _expanded,
            ),
            MediaView.lists => mediaListSections(state),
            MediaView.all => mediaAllSections(state, filters: filters),
          };
    _memo = (
      state: state,
      view: view,
      list: _openList,
      query: query,
      filters: filters,
      expanded: _expandedRevision,
      sections: sections,
    );
    return sections;
  }

  Future<void> _apply(
    String label,
    List<MediaChange> Function(MediaState) plan,
  ) async {
    try {
      await widget.onApply(label, plan);
      if (mounted && _actionError != null) {
        setState(() => _actionError = null);
      }
    } catch (e) {
      if (mounted) setState(() => _actionError = failureMessage(e));
      rethrow;
    }
  }

  Future<void> _start(MediaEntry entry, {MediaSlot? slot}) async {
    final today = widget.today();
    try {
      await _apply('Start ${entry.title}', (s) {
        final current = s.entries[entry.id];
        return [
          statusChange(s, entry.id, MediaStatusAction.start, date: today),
          // Starting a slot's suggestion puts it in that slot.
          if (slot != null &&
              current != null &&
              !current.slots.contains(slot.id))
            ?editEntryChange(s, entry.id, slots: {slot.id: true}),
        ];
      });
    } catch (_) {}
  }

  void _setView(MediaView next) {
    setState(() {
      _view = next;
      _openList = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _showList(String id) {
    final narrowEditor = !_wide && _editing != null;
    setState(() {
      _view = MediaView.lists;
      _openList = id;
      if (narrowEditor) _editing = null;
      if (search.text.isNotEmpty) search.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealNext());
  }

  void _closeList() {
    setState(() {
      _openList = null;
      _anchor = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// The row that lands at the top when a list opens: two rows above Next,
  /// so Next shows with what came before it and the top row is whole.
  MediaRow? _anchor;
  final _anchorKey = GlobalKey(debugLabel: 'media-list-anchor');
  final _pinnedKey = GlobalKey(debugLabel: 'media-pinned-group');

  /// Scrolls the open list so Next is in view: its anchor row at the top
  /// (below an open group's pinned row). Rows are lazy, so jump by an
  /// estimate first and correct once the anchor is built.
  Future<void> _revealNext([int attempt = 0]) async {
    if (!mounted || _openList == null || attempt > 8) return;
    final sections = _sections();
    var before = 0;
    MediaSection? found;
    var at = -1;
    for (final section in sections) {
      at = section.rows.indexWhere(
        (r) =>
            (r is MediaEntryRow && r.mark == 'Next') ||
            (r is MediaPartGroupRow && r.next != null && !r.expanded),
      );
      if (at >= 0) {
        found = section;
        break;
      }
      before +=
          section.rows.length +
          (section.heading == null ? 0 : 1) +
          (section.pinned == null ? 0 : 1);
    }
    if (found == null || !_scroll.hasClients) return;
    final anchorIndex = at < 2 ? 0 : at - 2;
    final anchor = found.rows[anchorIndex];
    if (!identical(_anchor, anchor)) setState(() => _anchor = anchor);
    if (anchorIndex == 0 && before == 0 && found.pinned == null) {
      _scroll.jumpTo(0);
      return;
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final context = _anchorKey.currentContext;
    if (context != null && context.mounted) {
      await Scrollable.ensureVisible(context);
      if (!mounted) return;
      if (found.pinned != null) {
        // The pinned group row covers the top; move the anchor below it.
        final header = _pinnedKey.currentContext?.size?.height ?? 0;
        final position = _scroll.position;
        _scroll.jumpTo(
          (position.pixels - header).clamp(
            position.minScrollExtent,
            position.maxScrollExtent,
          ),
        );
      }
      return;
    }
    final index = before + anchorIndex + (found.pinned == null ? 0 : 1);
    final position = _scroll.position;
    final total = sections.fold<int>(
      0,
      (n, s) =>
          n +
          s.rows.length +
          (s.heading == null ? 0 : 1) +
          (s.pinned == null ? 0 : 1),
    );
    final average =
        (position.maxScrollExtent + position.viewportDimension) / total;
    _scroll.jumpTo(
      (index * average).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
    await WidgetsBinding.instance.endOfFrame;
    return _revealNext(attempt + 1);
  }

  @override
  Widget build(BuildContext context) {
    final sections = _sections();
    final querying = search.text.trim().isNotEmpty;
    final list = _list;
    return Scaffold(
      resizeToAvoidBottomInset: ModalRoute.isCurrentOf(context) ?? true,
      body: Actions(
        actions: {
          if (_editing != null)
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (_) {
                unawaited(requestCloseEditor());
                return null;
              },
            ),
        },
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: sectionContentConstraints,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _wide = constraints.maxWidth >= EditorSurface.breakpoint;
                  final editor = _editing == null ? null : _editor(_wide);
                  final body = Column(
                    children: [
                      _toolbar(),
                      ?widget.progress,
                      Expanded(
                        child: EditorSurface(
                          panel: true,
                          editor: _wide ? editor : null,
                          list: LayoutBuilder(
                            builder: (context, box) {
                              final inset = box.maxWidth < 600 ? 0.0 : 16.0;
                              final error = widget.error ?? _actionError;
                              return Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      4,
                                      16,
                                      8,
                                    ),
                                    child: TextField(
                                      key: const ValueKey('media-search'),
                                      controller: search,
                                      onChanged: (_) => setState(() {}),
                                      decoration: InputDecoration(
                                        labelText: 'Search media',
                                        prefixIcon: Icon(
                                          Icons.search,
                                          size: _icon(24),
                                        ),
                                        suffixIcon: search.text.isEmpty
                                            ? null
                                            : IconButton(
                                                tooltip: 'Clear media search',
                                                onPressed: () =>
                                                    setState(search.clear),
                                                icon: const Icon(Icons.close),
                                              ),
                                      ),
                                    ),
                                  ),
                                  if (list != null && !querying)
                                    _listHeader(list),
                                  if (error != null)
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxHeight: box.maxHeight / 3,
                                      ),
                                      child: SingleChildScrollView(
                                        child: Padding(
                                          padding: const EdgeInsets.all(12),
                                          child: Text(
                                            error,
                                            style: TextStyle(
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.error,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  Expanded(
                                    child: _rows(sections, inset, querying),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  );
                  return _wide || editor == null
                      ? body
                      : EditorSurface(panel: false, list: body, editor: editor);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _toolbar() => TaskToolbar(
    userName: widget.userName,
    identityMenu: widget.identityMenu ?? (_) => const SizedBox.shrink(),
    sectionName: 'Media',
    sectionIcon: Icons.video_library_outlined,
    sectionMenu: widget.sectionMenu,
    filter: _filterControl,
    inputModeAction: (compact) => toolbarAction(
      compact: compact,
      key: const ValueKey('media-add'),
      tooltip: 'Add media',
      icon: const Icon(Icons.add),
      label: 'Add',
      onPressed: widget.busy ? null : () => _add(search.text.trim()),
    ),
    undo: const SizedBox.shrink(),
    undoAction: (compact) => toolbarAction(
      compact: compact,
      label: 'Undo',
      iconSize: 24,
      key: const ValueKey('undo-media-action'),
      tooltip: widget.undoLabel,
      onPressed: widget.busy || widget.onUndo == null
          ? null
          : () async {
              try {
                await widget.onUndo!();
                if (mounted) setState(() => _actionError = null);
              } catch (e) {
                if (mounted) setState(() => _actionError = failureMessage(e));
              }
            },
      icon: const Icon(Icons.undo),
    ),
  );

  Widget _filterControl(bool compact) {
    final label = switch (view) {
      MediaView.slots => 'Slots',
      MediaView.lists => 'Lists',
      MediaView.all => 'All',
    };
    final narrowed = view == MediaView.all && filters.active;
    return toolbarMenuAction<Object>(
      context: context,
      compact: compact,
      label: 'Filter',
      icon: toolbarFilterIcon(active: narrowed),
      key: const ValueKey('media-filter'),
      tooltip: 'Filter media: $label${narrowed ? ' · active filters' : ''}',
      enabled: !widget.busy,
      onSelected: (next) {
        if (next is MediaView) _setView(next);
      },
      itemBuilder: (_) => [
        for (final mode in [
          if (widget.state.slots.isNotEmpty) MediaView.slots,
          MediaView.lists,
          MediaView.all,
        ])
          PopupMenuItem<Object>(
            key: ValueKey('media-view-${mode.name}'),
            value: mode,
            child: Semantics(
              selected: mode == view,
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: mode == view ? const Icon(Icons.check) : null,
                  ),
                  Text(switch (mode) {
                    MediaView.slots => 'Slots',
                    MediaView.lists => 'Lists',
                    MediaView.all => 'All',
                  }),
                ],
              ),
            ),
          ),
        if (view == MediaView.all) ...[
          const PopupMenuDivider(),
          PopupMenuItem<Object>(
            key: const ValueKey('media-more-filters'),
            onTap: () => WidgetsBinding.instance.addPostFrameCallback(
              (_) => unawaited(_moreFilters()),
            ),
            child: const Text('More filters…'),
          ),
        ],
      ],
    );
  }

  Future<void> _moreFilters() async {
    if (!mounted) return;
    final state = widget.state;
    final who = <String>{
      ...widget.people,
      for (final e in state.visible) ...e.who,
    }.toList()..sort();
    final types = <String>{for (final e in state.visible) e.type}.toList()
      ..sort();
    var draft = filters;
    final result = await showDialog<MediaFilters>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) {
          Widget group(
            String title,
            List<String> options,
            Set<String> chosen,
            MediaFilters Function(Set<String>) update,
          ) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final o in options)
                    FilterChip(
                      label: Text(o),
                      selected: chosen.contains(o),
                      onSelected: (on) => setDialog(
                        () => draft = update(
                          on ? {...chosen, o} : ({...chosen}..remove(o)),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
          return AlertDialog(
            title: const Text('Filter media'),
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                group(
                  'Who',
                  who,
                  draft.who,
                  (s) => MediaFilters(
                    who: s,
                    types: draft.types,
                    statuses: draft.statuses,
                  ),
                ),
                const SizedBox(height: 16),
                if (types.length > 1) ...[
                  group(
                    'Type',
                    types,
                    draft.types,
                    (s) => MediaFilters(
                      who: draft.who,
                      types: s,
                      statuses: draft.statuses,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                group(
                  'Status',
                  const [
                    'In progress',
                    'Parked',
                    'Backlog',
                    'Finished',
                    'Dropped',
                  ],
                  draft.statuses,
                  (s) => MediaFilters(
                    who: draft.who,
                    types: draft.types,
                    statuses: s,
                  ),
                ),
              ],
            ),
            actions: [
              if (draft.active)
                TextButton(
                  onPressed: () => Navigator.pop(context, const MediaFilters()),
                  child: const Text('Clear'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context, draft),
                child: const Text('Done'),
              ),
            ],
          );
        },
      ),
    );
    if (result != null && mounted) setState(() => filters = result);
  }

  Future<void> _add(String initial) async {
    final created = await showDialog<({String title, String type})>(
      context: context,
      builder: (context) => _AddDialog(initial: initial),
    );
    if (created == null || !mounted) return;
    final id = newMediaId(), today = widget.today();
    final who = widget.people.contains(widget.userName)
        ? [widget.userName!]
        : const ['Lee'];
    try {
      await _apply(
        'Add ${created.title}',
        (_) => [
          addEntryChange(
            id: id,
            title: created.title,
            type: created.type,
            who: who,
            added: today,
          ),
        ],
      );
    } catch (_) {
      return;
    }
    if (!mounted) return;
    setState(() {
      search.clear();
      _editing = id;
    });
  }

  Widget _listHeader(MediaList list) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 16, 4),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('media-list-back'),
            tooltip: 'All lists',
            onPressed: _closeList,
            iconSize: _icon(24),
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              list.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
          ),
          if (list.total > 0) ...[
            const SizedBox(width: 8),
            Text(
              '${list.finished} of ${list.total}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _rows(List<MediaSection> sections, double inset, bool querying) {
    final empty = sections.every((s) => s.rows.isEmpty);
    if (empty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _list != null
                ? 'No entries in this list'
                : switch (view) {
                    MediaView.lists => 'No lists yet',
                    _ =>
                      filters.active && view == MediaView.all
                          ? 'No matching media'
                          : 'No media yet',
                  },
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final reorderable =
        !querying && view == MediaView.lists && _openList == null;
    return CustomScrollView(
      key: ValueKey('media-rows-${view.name}-${_openList ?? ''}'),
      controller: _scroll,
      slivers: [
        for (final (index, section) in sections.indexed)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              inset,
              0,
              inset,
              index == sections.length - 1 ? 16 : 0,
            ),
            sliver: SliverMainAxisGroup(
              slivers: [
                if (section.pinned != null)
                  PinnedHeaderSliver(
                    child: KeyedSubtree(
                      key: _pinnedKey,
                      child: _partGroupRow(section.pinned!),
                    ),
                  ),
                if (section.heading != null)
                  StickyTaskGroupHeading(
                    title: section.heading!,
                    headingKey: ValueKey('media-heading-${section.key}'),
                    inset: inset == 0 ? 16 : 0,
                  ),
                if (reorderable)
                  _reorderableLists(section)
                else
                  SliverList.builder(
                    itemCount: section.rows.length,
                    itemBuilder: (_, i) => _row(section.rows[i]),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _reorderableLists(MediaSection section) {
    final lists = [
      for (final r in section.rows)
        if (r is MediaListRow) r.list,
    ];
    final order = _localOrder != null && identical(_orderState, widget.state)
        ? [
            for (final id in _localOrder!)
              ?lists.where((l) => l.id == id).firstOrNull,
          ]
        : lists;
    return SliverReorderableList(
      itemCount: order.length,
      onReorderItem: (from, to) {
        if (to == from) return;
        final moved = order[from];
        final next = [...order]..removeAt(from);
        next.insert(to, moved);
        setState(() {
          _localOrder = [for (final l in next) l.id];
          _orderState = widget.state;
        });
        unawaited(
          _apply(
            'Move ${moved.name}',
            (s) => moveListChanges(s, moved.id, to),
          ).catchError((Object _) {
            if (mounted) setState(() => _localOrder = null);
          }),
        );
      },
      itemBuilder: (_, i) => _listRow(order[i], i, order),
    );
  }

  Widget _row(MediaRow row) => identical(row, _anchor)
      ? KeyedSubtree(key: _anchorKey, child: _rowContent(row))
      : _rowContent(row);

  Widget _rowContent(MediaRow row) => switch (row) {
    MediaEntryRow() => _entryRow(row),
    MediaOpenSlotRow() => _openSlotRow(row.slot),
    MediaListRow() => _listRow(row.list, null, const []),
    MediaPartGroupRow() => _partGroupRow(row),
    MediaListNotesRow() => _notesRow(row.list),
    MediaAddRow() => _addRow(row.title),
  };

  /// Icons grow with the text size, like the text beside them.
  double _icon(double size) => MediaQuery.textScalerOf(context).scale(size);

  TextStyle? _secondary(BuildContext context) => Theme.of(context)
      .textTheme
      .bodySmall
      ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

  Widget _twoLines(
    BuildContext context, {
    required String title,
    String? detail,
    bool nested = false,
    Color? titleColor,
    int titleLines = 1,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: titleLines,
          overflow: TextOverflow.ellipsis,
          style:
              (nested ? theme.textTheme.bodyMedium : theme.textTheme.bodyLarge)
                  ?.copyWith(color: titleColor),
        ),
        if (detail != null && detail.isNotEmpty)
          Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _secondary(context),
          ),
      ],
    );
  }

  Widget _entryRow(MediaEntryRow row) {
    final e = row.entry;
    final theme = Theme.of(context);
    final mark = row.mark;
    final isNext = mark == 'Next';
    Widget? trailing;
    if (isNext) {
      trailing = Text(
        'Next',
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      );
    } else if (mark != null) {
      final icon = switch (mark) {
        'In progress' => Icons.play_circle_outline,
        'Parked' => Icons.pause_circle_outline,
        'Finished' => Icons.check_circle,
        'Dropped' => Icons.do_not_disturb_on_outlined,
        _ => null,
      };
      if (icon != null) {
        trailing = Tooltip(
          message: mark,
          child: Icon(
            icon,
            size: _icon(20),
            semanticLabel: mark,
            color: mark == 'Finished'
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
          ),
        );
      }
    }
    final selected = _editing == e.id;
    return ListRowSurface(
      key: ValueKey('media-row-${e.id}'),
      color: selected ? theme.colorScheme.secondaryContainer : null,
      child: ListRowBodyInkWell(
        onTap: () => openEntry(e.id),
        overlayColor: listRowInkOverlay(theme.colorScheme),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: EdgeInsets.fromLTRB(row.nested ? 32 : 16, 8, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: _twoLines(
                    context,
                    title: e.title,
                    detail: mediaDetailLine(e, showPartOf: row.showPartOf),
                    nested: row.nested,
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 12), trailing],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _openSlotRow(MediaSlot slot) {
    final theme = Theme.of(context);
    final candidate = slot.candidate;
    final dim = theme.colorScheme.onSurfaceVariant.withValues(
      alpha: theme.brightness == Brightness.dark ? .75 : 1,
    );
    return ListRowSurface(
      key: ValueKey('media-open-slot-${slot.id}'),
      interactive: candidate != null,
      child: ListRowBodyInkWell(
        onTap: candidate == null ? null : () => openEntry(candidate.id),
        overlayColor: listRowInkOverlay(theme.colorScheme),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: _twoLines(
                    context,
                    title: candidate == null
                        ? 'Open'
                        : 'Open · next: ${candidate.title}',
                    detail: slot.candidateList?.name,
                    titleColor: dim,
                  ),
                ),
                if (candidate != null) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    key: ValueKey('media-slot-start-${slot.id}'),
                    onPressed: widget.busy
                        ? null
                        : () => _start(candidate, slot: slot),
                    child: const Text('Start'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _listRow(MediaList list, int? index, List<MediaList> order) {
    final theme = Theme.of(context);
    final detail = list.total == 0
        ? null
        : '${list.finished} of ${list.total}'
              '${list.next == null ? '' : ' · Next: ${list.next!.title}'}';
    final moves = <CustomSemanticsAction, VoidCallback>{
      if (index != null && index > 0)
        const CustomSemanticsAction(label: 'Move up'): () =>
            _moveList(list, index - 1),
      if (index != null && index < order.length - 1)
        const CustomSemanticsAction(label: 'Move down'): () =>
            _moveList(list, index + 1),
    };
    return Semantics(
      key: ValueKey('media-list-${list.id}'),
      customSemanticsActions: moves,
      child: ListRowSurface(
        child: ListRowBodyInkWell(
          onTap: () => _showList(list.id),
          overlayColor: listRowInkOverlay(theme.colorScheme),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 8, index == null ? 16 : 0, 8),
              child: Row(
                children: [
                  Expanded(
                    child: _twoLines(context, title: list.name, detail: detail),
                  ),
                  if (index != null)
                    ReorderableDragStartListener(
                      index: index,
                      child: Tooltip(
                        message: 'Drag to change priority',
                        child: SizedBox(
                          width: _icon(24) + 24,
                          height: _icon(24) + 24,
                          child: Icon(
                            Icons.drag_handle,
                            size: _icon(24),
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _moveList(MediaList list, int to) => unawaited(
    _apply(
      'Move ${list.name}',
      (s) => moveListChanges(s, list.id, to),
    ).catchError((Object _) {}),
  );

  Widget _partGroupRow(MediaPartGroupRow row) {
    final theme = Theme.of(context);
    final detail =
        '${row.finished} of ${row.members.length}'
        '${row.next == null ? '' : ' · Next: ${row.next!.title}'}';
    return ListRowSurface(
      key: ValueKey('media-part-${row.key}'),
      child: ListRowBodyInkWell(
        onTap: () => setState(() {
          if (!_expanded.remove(row.key)) _expanded.add(row.key);
          _expandedRevision++;
        }),
        overlayColor: listRowInkOverlay(theme.colorScheme),
        child: Semantics(
          expanded: row.expanded,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: _twoLines(
                      context,
                      title: row.partOf,
                      detail: detail,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    row.expanded ? Icons.expand_less : Icons.expand_more,
                    size: _icon(24),
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _notesRow(MediaList list) {
    final theme = Theme.of(context);
    final first = list.notes.trim().split('\n').first;
    return ListRowSurface(
      key: const ValueKey('media-list-notes'),
      child: ListRowBodyInkWell(
        onTap: () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(list.name),
            scrollable: true,
            content: SelectableText(list.notes),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
        overlayColor: listRowInkOverlay(theme.colorScheme),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Icon(
                  Icons.notes_outlined,
                  size: _icon(20),
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _twoLines(
                    context,
                    title: 'Notes',
                    detail: first,
                    titleLines: 1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _addRow(String title) {
    final theme = Theme.of(context);
    return ListRowSurface(
      key: const ValueKey('media-search-add'),
      divider: false,
      child: ListRowBodyInkWell(
        onTap: widget.busy ? null : () => _add(title),
        overlayColor: listRowInkOverlay(theme.colorScheme),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Icon(
                  Icons.add,
                  size: _icon(24),
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Add "$title"',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _editor(bool panel) => MediaEditor(
    key: ValueKey('media-editor-$_editing'),
    entryId: _editing!,
    state: widget.state,
    panel: panel,
    busy: widget.busy,
    people: widget.people,
    today: widget.today,
    onApply: _apply,
    onClose: () => requestCloseEditor(),
    onOpenList: _showList,
    onStart: (e) => _start(e),
  );
}

class _AddDialog extends StatefulWidget {
  const _AddDialog({required this.initial});
  final String initial;
  @override
  State<_AddDialog> createState() => _AddDialogState();
}

class _AddDialogState extends State<_AddDialog> {
  late final title = TextEditingController(text: widget.initial);
  String type = 'Game';

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  void _submit() {
    final t = title.text.trim();
    if (t.isEmpty || t.length > 500) return;
    Navigator.pop(context, (title: t, type: type));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add media'),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const ValueKey('media-add-title'),
            controller: title,
            autofocus: true,
            maxLength: 500,
            buildCounter:
                (_, {required currentLength, required isFocused, maxLength}) =>
                    null,
            decoration: const InputDecoration(labelText: 'Title'),
            textInputAction: TextInputAction.done,
            inputFormatters: [FilteringTextInputFormatter.deny('\n')],
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 12),
          DropdownMenu<String>(
            key: const ValueKey('media-add-type'),
            label: const Text('Type'),
            initialSelection: type,
            onSelected: (v) => setState(() => type = v ?? 'Game'),
            dropdownMenuEntries: [
              for (final t in const [
                'Game',
                'Show',
                'Episode',
                'Movie',
                'Book',
                'Comic',
                'Other',
              ])
                DropdownMenuEntry(value: t, label: t),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('media-add-confirm'),
        onPressed: title.text.trim().isEmpty ? null : _submit,
        child: const Text('Add'),
      ),
    ],
  );
}

/// Rebuilds [builder] with each published Media projection, and recomputes
/// day-dependent values (released Nexts) at local midnight.
class MediaStoreBuilder extends StatefulWidget {
  const MediaStoreBuilder({
    super.key,
    required this.store,
    required this.builder,
  });
  final MediaStore store;
  final Widget Function(BuildContext, MediaState) builder;
  @override
  State<MediaStoreBuilder> createState() => _MediaStoreBuilderState();
}

class _MediaStoreBuilderState extends State<MediaStoreBuilder> {
  void Function()? _unsubscribe;
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(covariant MediaStoreBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.store, widget.store)) _bind();
  }

  void _bind() {
    _unsubscribe?.call();
    _unsubscribe = widget.store.listen(() {
      if (mounted) setState(() {});
    });
    _schedule();
  }

  void _schedule() {
    _midnight?.cancel();
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day + 1, 0, 0, 5);
    _midnight = Timer(next.difference(now), () {
      if (!mounted) return;
      widget.store.refoldForToday();
      _schedule();
    });
  }

  @override
  void dispose() {
    _unsubscribe?.call();
    _midnight?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.store.state);
}
