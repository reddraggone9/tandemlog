import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsRole;

import 'package:flutter/services.dart' show LogicalKeyboardKey;

import '../domain/value_list.dart';
import '../presentation/failure_message.dart';
import '../presentation/list_reorder.dart';
import '../presentation/list_selection.dart';
import '../presentation/pending_order.dart';
import '../presentation/section_content.dart';
import '../presentation/task_toolbar.dart';
import '../presentation/toolbar_action.dart';
import '../presentation/section_chrome.dart';
import 'media_catalog_access.dart';
import 'media_episode_guide.dart';
import 'media_changes.dart';
import 'media_record.dart' show mediaQueues;
import 'media_rows.dart';
import 'media_state.dart';
import 'media_store.dart';
import 'search_text.dart';
import 'ui/media_edit_dialogs.dart';
import 'ui/media_menu.dart';
import 'ui/media_ui_common.dart';

/// Writes one action built from the freshly admitted state; [label] names it
/// for Undo (`Start Starfall Saga`).
typedef MediaApply =
    Future<void> Function(
      String label,
      List<MediaChange> Function(MediaState) plan,
    );

/// The views of the Media section (design/media.md §8).
enum MediaView { inProgress, backlog, finished, ongoing, ownedNotPlanned }

/// Filters of the Filter menu; each narrows the current view.
enum MediaFilter { notOwned, unreleased, saved, chooseMatch }

const _showTypes = {'Show', 'Season', 'Movie', 'Episode'};

/// The Media section on the r2 model (design/media.md §8): In progress,
/// Backlog (Solo | Together), Finished and Ongoing for the person this device
/// opens as; Add with catalogue search. The host owns writes and Undo; the
/// page owns view choices. Entry and list pages are opened through
/// [onOpenEntry] / [onOpenList] / [onOpenLists].
class MediaPage extends StatefulWidget {
  const MediaPage({
    super.key,
    required this.state,
    required this.today,
    required this.onApply,
    required this.person,
    this.onUndo,
    this.undoLabel = 'Undo',
    this.sectionMenu,
    this.userName,
    this.identityMenu,
    this.progress,
    this.busy = false,
    this.error,
    this.people = const {},
    this.workspaceIdentity,
    this.catalog,
    this.onOpenEntry,
    this.onOpenList,
    this.onOpenLists,
    this.episodes,
  });
  final MediaState state;
  final String Function() today;
  final MediaApply onApply;

  /// The person ID this device opens as (null: none chosen yet).
  final String? person;
  final FutureOr<void> Function()? onUndo;
  final String undoLabel;
  final Widget Function(bool compact)? sectionMenu;
  final String? userName;
  final Widget Function(Widget?)? identityMenu;
  final Widget? progress;
  final bool busy;
  final String? error;

  /// Household people by ID (names for company groups).
  final Map<String, String> people;
  final Object? workspaceIdentity;

  /// Covers, Add search and the refresh schedule (null: none; rows show
  /// initials and Add offers own matches and "as typed" only).
  final MediaCatalogAccess? catalog;

  /// Opens an entry's page (scrolled to [playthrough] when a row of one of
  /// several runs was tapped). Null until the entry page exists: the page
  /// then offers the entry's actions in a dialog.
  final void Function(String entry, {String? playthrough})? onOpenEntry;

  /// Opens a list's page, on [run] when the tap came from a run row.
  final void Function(String list, {String? run})? onOpenList;

  /// Opens the lists chooser (Filter → All lists…). Hidden while null.
  final VoidCallback? onOpenLists;

  /// Where the seasons of a show watched partway come from, to say which is
  /// next in its backlog row (null: the row leaves that out).
  final MediaEpisodeSource? episodes;

  @override
  State<MediaPage> createState() => MediaPageState();
}

class MediaPageState extends State<MediaPage> {
  var view = MediaView.inProgress;

  /// The queue the Backlog switch shows (Solo or Together).
  var queue = 'Solo';

  /// Games, or Shows & movies.
  var games = true;
  final filters = <MediaFilter>{};

  /// The backlogs show what isn't out yet too (design/media.md §8: hidden
  /// unless asked for).
  bool showUnreleased = false;

  /// The slot the Solo backlog is narrowed to ([_slot]).
  String? _slotId;
  String? _actionError;
  BuildContext? _dialog;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';

  /// Add mode: the Search field is the Add field.
  bool adding = false;
  String? _addQueue;
  Timer? _debounce;
  List<MediaAddCandidate>? _results;
  bool _searching = false;
  int _searchGeneration = 0;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    widget.catalog?.mediaShown();
    _lifecycle = AppLifecycleListener(
      onResume: () => widget.catalog?.mediaShown(),
      onPause: () => widget.catalog?.mediaHidden(),
    );
  }

  /// Opens [entry] (notification and link targets).
  bool openEntry(String entry) {
    final e = widget.state.entries[entry];
    if (e == null || e.deleted || widget.person == null) return false;
    _open(e);
    return true;
  }

  /// Closes an open entry dialog; true when nothing blocks leaving.
  Future<bool> requestCloseEditor() async {
    final d = _dialog;
    if (d != null && d.mounted) Navigator.of(d).pop();
    return true;
  }

  @override
  void didUpdateWidget(covariant MediaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.catalog, widget.catalog)) {
      oldWidget.catalog?.mediaHidden();
      widget.catalog?.mediaShown();
    } else if (!identical(oldWidget.state, widget.state)) {
      widget.catalog?.changed();
    }
    if (oldWidget.workspaceIdentity != widget.workspaceIdentity) {
      view = MediaView.inProgress;
      queue = 'Solo';
      filters.clear();
      _slotId = null;
      showUnreleased = false;
      _actionError = null;
      _leaveAdd();
    }
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    widget.catalog?.mediaHidden();
    _debounce?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  String _name(String id) => widget.people[id] ?? 'Someone';

  Future<void> _apply(
    String label,
    List<MediaChange> Function(MediaState) plan,
  ) async {
    try {
      await widget.onApply(label, plan);
      if (mounted) setState(() => _actionError = null);
    } catch (e) {
      if (mounted) setState(() => _actionError = failureMessage(e));
    }
  }

  // ------------------------------------------------------------ predicates

  bool _kind(MediaEntry e) => games != _showTypes.contains(e.type);

  bool _runKind(MediaRun r) =>
      r.members.isEmpty ? games : r.members.any((m) => _kind(m.entry));

  bool _entryFilter(MediaEntry e, MediaFilter f, {bool saved = false}) =>
      switch (f) {
        MediaFilter.notOwned =>
          !e.owns && mediaReleased(e.released, widget.state.today),
        MediaFilter.unreleased => !mediaReleased(
          e.released,
          widget.state.today,
        ),
        // A dead link needs a new match too (rc.8 item 6).
        MediaFilter.chooseMatch => e.needsMatch || e.linkGone,
        MediaFilter.saved => saved,
      };

  bool _rowFilter(MediaBacklogRow r, MediaFilter f) {
    if (f == MediaFilter.saved) return r.row.saved;
    final e = r.entry ?? widget.state.runProgress(r.run!).next;
    return e != null && _entryFilter(e, f);
  }

  bool _rowSearch(MediaBacklogRow r, String q) {
    if (r.entry != null) {
      return mediaTextMatch(r.entry!, q, person: widget.person);
    }
    final run = r.run!;
    return searchText(run.list.name).contains(q) ||
        run.members.any((m) => searchText(m.entry.title).contains(q));
  }

  bool _passes(MediaEntry e, {bool saved = false}) =>
      _applied.every((f) => _entryFilter(e, f, saved: saved)) &&
      (_query.isEmpty || mediaTextMatch(e, _query, person: widget.person));

  /// Filters this view and kind offer: Owned, unplanned has no Not owned or
  /// Saved for watching; Not owned and Saved for watching are games' (owned
  /// copies and a Solo game someone watches); a checked one is kept, neither
  /// shown nor applied where it isn't offered (design/media.md §8, rc.6).
  bool _offered(MediaFilter f) => switch (f) {
    // A backlog hides them, and has Show unreleased instead.
    MediaFilter.unreleased => view != MediaView.backlog,
    MediaFilter.saved => view == MediaView.backlog && games,
    MediaFilter.notOwned => view != MediaView.ownedNotPlanned && games,
    _ => true,
  };

  Iterable<MediaFilter> get _applied => filters.where(_offered);

  /// The person's slots where the Slot filter is offered: the Solo backlog's
  /// games (design/media.md §8 "Slot filter").
  List<MediaSlot> get _slotsOffered =>
      view == MediaView.backlog && queue == 'Solo' && games
      ? [
          for (final s in widget.state.slots)
            if (s.person == widget.person) s,
        ]
      : const [];

  /// The slot whose rows the backlog shows, or null for all of it.
  MediaSlot? get _slot => _slotId == null
      ? null
      : _slotsOffered.where((s) => s.id == _slotId).firstOrNull;

  String _slotLabel(MediaSlot s) =>
      widget.state.view(widget.person!).slotLabel(s);

  /// A filter narrows the view (a search aside).
  bool get _narrowed => _applied.isNotEmpty || _slot != null;

  // ------------------------------------------------------------ view data

  List<MediaBacklogRow> _backlogOf(MediaPersonView v, String q) => [
    for (final r in v.backlog(q))
      if (r.entry != null ? _kind(r.entry!) : _runKind(r.run!)) r,
  ];

  /// [rows] that [_slot] picks from, or all of them with none chosen.
  List<MediaBacklogRow> _inSlot(MediaPersonView v, List<MediaBacklogRow> rows) {
    final slot = _slot;
    if (slot == null) return rows;
    final targets = {for (final r in v.slotRows(slot)) r.row.row.target};
    return [
      for (final r in rows)
        if (targets.contains(r.row.target)) r,
    ];
  }

  /// Nothing of [r] can be started yet: a title that isn't out, or a run
  /// with only such titles left. A title with no date counts as out.
  bool _unreleased(MediaBacklogRow r) {
    final s = widget.state;
    if (r.entry case final e?) return !mediaReleased(e.released, s.today);
    final run = r.run!;
    if (s.runProgress(run).next != null) return false;
    final left = [
      for (final m in run.members)
        if (!s.runDone(run, m.entry)) m.entry,
    ];
    return left.isNotEmpty &&
        left.every((e) => !mediaReleased(e.released, s.today));
  }

  /// The rows of backlog [q] as it shows them: without what isn't out yet,
  /// unless asked for or searched for.
  List<MediaBacklogRow> _outBacklog(MediaPersonView v, String q) => [
    for (final r in _backlogOf(v, q))
      if (showUnreleased || _query.isNotEmpty || !_unreleased(r)) r,
  ];

  List<MediaBacklogRow> _shownBacklog(MediaPersonView v) => [
    for (final r in _inSlot(v, _outBacklog(v, queue)))
      if (_applied.every((f) => _rowFilter(r, f)) &&
          (_query.isEmpty || _rowSearch(r, _query)))
        r,
  ];

  List<MediaProgressRow> _ongoingOf(MediaPersonView v) => [
    for (final r in v.ongoing)
      if (_kind(r.entry)) r,
  ];

  List<MediaEntry> _ownedOf(MediaPersonView v) => [
    for (final e in v.ownedNotPlanned)
      if (_kind(e)) e,
  ];

  Iterable<MediaEntry> _viewEntries(MediaPersonView v) sync* {
    switch (view) {
      case MediaView.inProgress:
        for (final g in v.inProgress) {
          for (final r in g.rows) {
            if (_kind(r.entry)) yield r.entry;
          }
        }
      case MediaView.ongoing:
        for (final r in _ongoingOf(v)) {
          yield r.entry;
        }
      case MediaView.ownedNotPlanned:
        yield* _ownedOf(v);
      case MediaView.finished:
        for (final r in [...v.finished, ...v.dropped]) {
          if (_kind(r.entry)) yield r.entry;
        }
      case MediaView.backlog:
        break;
    }
  }

  /// Rows of the current view (search ignored) that [f] keeps.
  int _filterCount(MediaPersonView v, MediaFilter f) {
    if (view == MediaView.backlog) {
      return _outBacklog(v, queue).where((r) => _rowFilter(r, f)).length;
    }
    return _viewEntries(v).where((e) => _entryFilter(e, f)).length;
  }

  // -------------------------------------------------------------- toolbar

  String get _viewLabel => switch (view) {
    MediaView.inProgress => 'In progress',
    // The slot first: at large text the end is cut.
    MediaView.backlog => [
      if (_slot case final s?) _slotLabel(s),
      '$queue backlog',
    ].join(' · '),
    MediaView.finished => 'Finished',
    MediaView.ongoing => 'Ongoing',
    MediaView.ownedNotPlanned => 'Owned, unplanned',
  };

  /// A Filter menu item marked the way its group works: a radio mark for
  /// the one-of groups (view, kind), a checkbox for the filters that stack.
  PopupMenuItem<Object> _menuItem(
    Object value,
    String label, {
    required bool checked,
    required bool radio,
    String? trailing,
    Key? key,
  }) => _MarkedMenuItem<Object>(
    key: key,
    value: value,
    checked: checked,
    radio: radio,
    trailing: trailing,
    child: Text(label),
  );

  String? _count(int n) => n == 0 ? null : '$n';

  List<PopupMenuEntry<Object>> _filterItems() {
    final person = widget.person;
    if (person == null) return const [];
    final v = widget.state.view(person);
    final solo = _outBacklog(v, 'Solo').length;
    final together = _outBacklog(v, 'Together').length;
    final unreleased = view == MediaView.backlog
        ? _backlogOf(v, queue).where(_unreleased).length
        : 0;
    final ongoing = _ongoingOf(v).length;
    final owned = _ownedOf(v).length;
    // Every view says how many rows it has (rc.8, request 2026-12-14: "Why
    // don't 'In progress' and 'Finished' have counts?"); Finished counts its
    // finished rows, not the dropped ones collapsed under them.
    final going = [
      for (final g in v.inProgress)
        for (final r in g.rows)
          if (_kind(r.entry)) r,
    ].length;
    final finished = [
      for (final r in v.finished)
        if (_kind(r.entry)) r,
    ].length;
    // A filter with nothing to keep is left out unless it is checked (rc.6;
    // ux-principles 24), so the menu follows the view and the kind.
    final shownFilters = [
      for (final f in MediaFilter.values)
        if (_offered(f))
          if (_filterCount(v, f) case final n when n > 0 || filters.contains(f))
            (f, n),
    ];
    final slot = _slot, slots = _slotsOffered.isNotEmpty;
    return [
      _menuItem(
        MediaView.inProgress,
        'In progress',
        key: const ValueKey('media-view-inProgress'),
        checked: view == MediaView.inProgress,
        radio: true,
        trailing: _count(going),
      ),
      for (final q in const ['Solo', 'Together'])
        _menuItem(
          _QueueChoice(q),
          '$q backlog',
          key: ValueKey('media-view-backlog-${q.toLowerCase()}'),
          checked: view == MediaView.backlog && queue == q,
          radio: true,
          // A 0 says nothing: the count shows only when there are rows.
          trailing: _count(q == 'Solo' ? solo : together),
        ),
      _menuItem(
        MediaView.finished,
        'Finished',
        key: const ValueKey('media-view-finished'),
        checked: view == MediaView.finished,
        radio: true,
        trailing: _count(finished),
      ),
      // Views with a count show while they have rows for this kind (or are
      // the current view).
      if (ongoing > 0 || view == MediaView.ongoing)
        _menuItem(
          MediaView.ongoing,
          'Ongoing',
          key: const ValueKey('media-view-ongoing'),
          checked: view == MediaView.ongoing,
          radio: true,
          trailing: _count(ongoing),
        ),
      if (owned > 0 || view == MediaView.ownedNotPlanned)
        _menuItem(
          MediaView.ownedNotPlanned,
          'Owned, unplanned',
          key: const ValueKey('media-view-ownedNotPlanned'),
          checked: view == MediaView.ownedNotPlanned,
          radio: true,
          trailing: _count(owned),
        ),
      const PopupMenuDivider(),
      _menuItem(
        true,
        'Games',
        checked: games,
        radio: true,
        key: const ValueKey('media-kind-games'),
      ),
      _menuItem(
        false,
        'Shows & movies',
        checked: !games,
        radio: true,
        key: const ValueKey('media-kind-shows'),
      ),
      if (shownFilters.isNotEmpty || unreleased > 0 || _showing || slots)
        const PopupMenuDivider(),
      if (unreleased > 0 || _showing)
        _menuItem(
          'unreleased',
          'Show unreleased',
          checked: showUnreleased,
          radio: false,
          trailing: '$unreleased',
          key: const ValueKey('media-show-unreleased'),
        ),
      if (slots)
        _menuItem(
          'slot',
          slot == null ? 'Slot…' : 'Slot: ${_slotLabel(slot)}',
          checked: slot != null,
          radio: false,
          key: const ValueKey('media-filter-slot'),
        ),
      for (final (f, n) in shownFilters)
        _menuItem(
          f,
          switch (f) {
            MediaFilter.notOwned => 'Not owned',
            MediaFilter.unreleased => 'Unreleased',
            MediaFilter.saved => 'Saved for watching',
            MediaFilter.chooseMatch => 'Choose match',
          },
          checked: filters.contains(f),
          radio: false,
          trailing: '$n',
          key: ValueKey('media-filter-${f.name}'),
        ),
      // The actions are their own group, apart from the kind choice even
      // when no filter shows (rc.6 menu review).
      const PopupMenuDivider(),
      if (widget.onOpenLists != null)
        const PopupMenuItem<Object>(
          value: 'lists',
          key: ValueKey('media-all-lists'),
          child: Text('All lists…'),
        ),
      const PopupMenuItem<Object>(
        value: 'slots',
        key: ValueKey('media-slots'),
        child: Text('Edit slots…'),
      ),
    ];
  }

  /// Show unreleased is on and this view has it.
  bool get _showing => showUnreleased && view == MediaView.backlog;

  void _onFilter(Object choice) {
    if (choice == 'unreleased') {
      setState(() => showUnreleased = !showUnreleased);
      return;
    }
    if (choice == 'lists') {
      widget.onOpenLists?.call();
      return;
    }
    if (choice == 'slot') {
      unawaited(_chooseSlot());
      return;
    }
    if (choice == 'slots') {
      unawaited(_slotsDialog());
      return;
    }
    setState(() {
      switch (choice) {
        case MediaView v:
          view = v;
          if (v != MediaView.backlog) _leaveSoloBacklog();
        case _QueueChoice(:final queue):
          if (view != MediaView.backlog || this.queue != queue) {
            _leaveSoloBacklog();
          }
          view = MediaView.backlog;
          this.queue = queue;
        case bool g:
          games = g;
        case MediaFilter f:
          if (!filters.remove(f)) filters.add(f);
      }
      if (adding) _runSearch(_search.text);
    });
  }

  /// What only a backlog narrows by goes when its view does.
  void _leaveSoloBacklog() {
    filters.remove(MediaFilter.saved);
    _slotId = null;
  }

  /// The Slot filter's dialog: each slot with what is next in it, so it can
  /// answer without filtering.
  Future<void> _chooseSlot() async {
    final v = widget.state.view(widget.person!);
    final slot = _slot;
    final picked = await showDialog<String>(
      context: context,
      builder: (c) {
        _dialog = c;
        // Plain rows with a radio mark: a radio group picks as the arrow keys
        // move through it, which would close the dialog at the first slot.
        Widget row(String id, String title, String? subtitle) {
          final chosen = id == (slot?.id ?? '');
          return Semantics(
            inMutuallyExclusiveGroup: true,
            checked: chosen,
            child: ListTile(
              key: ValueKey('media-slot-filter-${id.isEmpty ? 'any' : id}'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: Icon(
                chosen
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: MediaQuery.textScalerOf(
                  c,
                ).clamp(minScaleFactor: 1, maxScaleFactor: 1.6).scale(22),
                color: chosen ? Theme.of(c).colorScheme.primary : null,
              ),
              title: Text(title),
              subtitle: subtitle == null
                  ? null
                  : Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
              onTap: () => Navigator.pop(c, id),
            ),
          );
        }

        return AlertDialog(
          key: const ValueKey('media-slot-filter-dialog'),
          title: const MediaDialogTitle('Slot'),
          scrollable: true,
          contentPadding: const EdgeInsets.only(top: 12),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                row('', 'Any', null),
                for (final s in _slotsOffered)
                  row(s.id, v.slotLabel(s), switch (v.nextInSlot(s)) {
                    final n? => 'Next: ${n.next.title}',
                    null when v.slotRows(s).isNotEmpty => 'Nothing released',
                    null => 'Nothing planned',
                  }),
              ],
            ),
          ),
          actions: [
            MediaDialogActions(
              end: [mediaButton('Cancel', () => Navigator.pop(c))],
            ),
          ],
        );
      },
    );
    _dialog = null;
    if (picked == null || !mounted) return;
    setState(() => _slotId = picked.isEmpty ? null : picked);
  }

  /// What waits for [slot]: a series' run on its list page, else the Solo
  /// backlog narrowed to the slot.
  void _showSlot(MediaSlot slot, MediaSlotRow next) {
    if (next.row.run case final run? when slot.candidates == 'series') {
      _openRun(run);
      return;
    }
    setState(() {
      _leaveAdd();
      filters.clear();
      view = MediaView.backlog;
      queue = 'Solo';
      games = true;
      _slotId = slot.id;
    });
  }

  Widget _toolbar() => TaskToolbar(
    userName: widget.userName,
    identityMenu: widget.identityMenu ?? (_) => const SizedBox.shrink(),
    sectionName: 'Media',
    sectionIcon: Icons.video_library_outlined,
    sectionMenu: widget.sectionMenu,
    filter: (compact) => toolbarMenuAction<Object>(
      context: context,
      compact: compact,
      label: 'Filter',
      icon: toolbarFilterIcon(active: _narrowed),
      key: const ValueKey('media-filter'),
      tooltip: 'Media view: $_viewLabel',
      enabled: !widget.busy && widget.person != null,
      onSelected: _onFilter,
      itemBuilder: (_) => _filterItems(),
    ),
    inputModeAction: (compact) {
      final enabled = !widget.busy && widget.person != null;
      // The shared section Add (rc.9: it looked different from Tasks and
      // Food); a long press adds to the other queue.
      return toolbarAction(
        key: const ValueKey('media-add'),
        compact: compact,
        tooltip: 'Add to $_targetQueue',
        icon: const Icon(Icons.add),
        label: 'Add',
        onPressed: enabled ? () => _enterAdd(null) : null,
        onLongPress: _addOther,
        longPressHint: 'Add to ${_other(_shownQueue)}',
      );
    },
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

  // ------------------------------------------------------------------ Add

  /// The queue the switch shows (Solo outside Backlog).
  String get _shownQueue => view == MediaView.backlog ? queue : 'Solo';
  String get _targetQueue => _addQueue ?? _shownQueue;
  String _other(String q) => q == 'Solo' ? 'Together' : 'Solo';

  Future<void> _addOther() async {
    final other = _other(_shownQueue);
    final pick = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: ListTile(
          key: const ValueKey('media-add-other'),
          leading: const Icon(Icons.add),
          title: Text('Add to $other'),
          onTap: () => Navigator.of(context).pop(true),
        ),
      ),
    );
    if (pick == true) _enterAdd(other);
  }

  void _enterAdd(String? queue0) {
    setState(() {
      adding = true;
      _addQueue = queue0;
      _results = null;
    });
    _searchFocus.requestFocus();
    _runSearch(_search.text);
  }

  void _leaveAdd() {
    _debounce?.cancel();
    _searchGeneration++;
    adding = false;
    _addQueue = null;
    _results = null;
    _searching = false;
    _search.clear();
    _query = '';
  }

  void _onSearchChanged(String text) {
    setState(() => _query = searchText(text.trim()));
    if (adding) _runSearch(text);
  }

  void _runSearch(String text) {
    _debounce?.cancel();
    final catalog = widget.catalog;
    final q = text.trim();
    if (catalog == null || q.length < 2 || !catalog.canSearch(games: games)) {
      _searchGeneration++;
      _results = null;
      _searching = false;
      return;
    }
    _searching = true;
    final generation = ++_searchGeneration;
    final forGames = games;
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final found = await catalog.search(q, games: forGames);
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _results = found;
        _searching = false;
      });
    });
  }

  Future<void> _addCandidate(MediaAddCandidate c) async {
    final person = widget.person!;
    final q = _targetQueue;
    final today = widget.today();
    String? added;
    await _apply('Add ${c.title}', (state) {
      final built = c.build(state, today);
      added = built.id;
      final have = state.entries[built.id];
      return [
        ...built.changes,
        // An entry already there may be a done game: its row would stay
        // hidden, so it counts from today (as the entry page's Add does).
        if (have != null && !have.deleted)
          ...queueEntryChanges(
            state,
            person,
            q,
            built.id,
            household: widget.people.keys,
          )
        else
          queueAddChange(
            state,
            person,
            q,
            built.id,
            kind: 'entry',
            household: widget.people.keys,
          ),
      ];
    });
    _afterAdd(q, added);
  }

  Future<void> _addTyped(String title) async {
    final person = widget.person!;
    final q = _targetQueue;
    final id = newMediaId();
    await _apply(
      'Add $title',
      (state) => [
        addEntryChange(
          id: id,
          title: title,
          type: games ? 'Game' : 'Show',
          added: widget.today(),
        ),
        queueAddChange(
          state,
          person,
          q,
          id,
          kind: 'entry',
          household: widget.people.keys,
        ),
      ],
    );
    _afterAdd(q, id);
  }

  /// Shows [entry] where it was added; one that isn't out yet too.
  void _afterAdd(String q, String? entry) {
    if (!mounted || _actionError != null) return;
    final released = widget.state.entries[entry]?.released;
    setState(() {
      if (!mediaReleased(released, widget.state.today)) showUnreleased = true;
      _leaveAdd();
      view = MediaView.backlog;
      queue = q;
      filters.clear();
      _slotId = null;
    });
    _searchFocus.unfocus();
  }

  /// How many own matches Add shows for a search, once asked for more.
  (String, int) _ownShown = ('', 0);

  /// [found] for [q]: the title typed first, then titles that start with it,
  /// then the rest, each as they come. `Up` was the tenth title with "up" in it
  /// and not to be found.
  static List<MediaEntry> _closestFirst(String q, List<MediaEntry> found) {
    final by = <int, List<MediaEntry>>{};
    for (final e in found) {
      final title = searchText(e.title);
      (by[title == q
                  ? 0
                  : title.startsWith(q)
                  ? 1
                  : 2] ??=
              [])
          .add(e);
    }
    return [for (var i = 0; i < 3; i++) ...?by[i]];
  }

  List<Widget> _addRows(String person) {
    final theme = Theme.of(context);
    final text = _search.text.trim();
    final q = searchText(text);
    final own = q.isEmpty
        ? const <MediaEntry>[]
        : _closestFirst(q, [
            for (final e in widget.state.search(text, person: person))
              if (_kind(e)) e,
          ]);
    final shown = own.take(_ownShown.$1 == q ? _ownShown.$2 : 8).toList();
    final ownTitles = {for (final e in own) searchText(e.title)};
    final results = [
      for (final r in _results ?? const <MediaAddCandidate>[])
        if (r.catalogId == null ||
            widget.state.byCatalog(r.provider, r.catalogId!) == null)
          r,
    ];
    final catalogName = games ? 'IGDB' : 'TMDB';
    return [
      if (own.isNotEmpty) ...[
        // Says where Add puts a game, like the catalogue heading below.
        MediaHeading(
          shown.any((e) => !_queuedFor(e, person))
              ? 'In your media · add to $_targetQueue'
              : 'In your media',
        ),
        for (final e in shown)
          MediaRow(
            key: ValueKey('media-own-${e.id}'),
            title: e.title,
            cover: e.cover,
            catalog: widget.catalog,
            line2: _ownLine(e, person),
            // A game in no queue of this person (an owned game never
            // planned) keeps its one-tap Add (design/media.md §8).
            trailing: _queuedFor(e, person)
                ? null
                : OutlinedButton(
                    key: ValueKey('media-own-add-${e.id}'),
                    onPressed: widget.busy ? null : () => _addOwn(e),
                    child: const Text('Add'),
                  ),
            onTap: () => _open(e),
          ),
        if (own.length > shown.length)
          MediaRow(
            key: const ValueKey('media-own-more'),
            title: '${own.length - shown.length} more in your media',
            leading: const SizedBox(width: 40, child: Icon(Icons.expand_more)),
            quietTitle: true,
            onTap: () => setState(() => _ownShown = (q, shown.length + 50)),
          ),
      ],
      if (results.isNotEmpty) ...[
        MediaHeading('Add to $_targetQueue from $catalogName'),
        for (final (i, r) in results.indexed)
          MediaRow(
            key: ValueKey('media-result-$i'),
            title: r.title,
            cover: r.cover,
            catalog: widget.catalog,
            line2: [
              if (r.year != null) '${r.year}',
              ?r.typeLabel,
              if (r.platforms.isNotEmpty) joinValues(r.platforms, limit: 4),
            ].join(' · '),
            trailing: OutlinedButton(
              onPressed: widget.busy ? null : () => _addCandidate(r),
              child: const Text('Add'),
            ),
            onTap: widget.busy ? null : () => _addCandidate(r),
          ),
      ] else if (_searching)
        const Padding(
          padding: EdgeInsets.all(16),
          child: LinearProgressIndicator(),
        ),
      if (text.isNotEmpty && !ownTitles.contains(q))
        MediaRow(
          key: const ValueKey('media-add-typed'),
          title: 'Add “$text” as typed',
          line2: own.isEmpty && results.isEmpty && !_searching
              ? 'to $_targetQueue'
              : null,
          leading: SizedBox(
            width: 40,
            child: Icon(Icons.add, color: theme.colorScheme.primary),
          ),
          onTap: widget.busy ? null : () => _addTyped(text),
        ),
    ];
  }

  /// [e] has a row (shown or hidden) in one of [person]'s queues.
  bool _queuedFor(MediaEntry e, String person) =>
      mediaQueues.any((q) => widget.state.inQueue(person, q, e.id));

  Future<void> _addOwn(MediaEntry e) async {
    final q = _targetQueue;
    await _addToQueue(e, q);
    _afterAdd(q, e.id);
  }

  String? _ownLine(MediaEntry e, String person) {
    final r = e.released;
    final state = e.activeOf(person) != null
        ? 'In progress'
        : widget.state.doneFor(e, person)
        ? 'Finished'
        : widget.state.view(person).ownedNotPlanned.contains(e)
        ? 'Owned'
        : null;
    final parts = [?r?.substring(0, 4), ?state];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  // ------------------------------------------------------------- actions

  void _open(MediaEntry e, {String? playthrough}) {
    final open = widget.onOpenEntry;
    if (open != null) {
      open(e.id, playthrough: playthrough);
    } else {
      unawaited(_entryActions(e));
    }
  }

  void _openRun(MediaRun run) {
    final open = widget.onOpenList;
    if (open != null) {
      open(run.list.id, run: run.id);
    } else {
      final next = widget.state.runProgress(run).next;
      if (next != null) _open(next);
    }
  }

  /// Interim entry actions until the entry page is connected.
  Future<void> _entryActions(MediaEntry e) async {
    final person = widget.person!;
    final active = e.activeOf(person);
    final today = widget.today();
    final choice = await showDialog<String>(
      context: context,
      builder: (context) {
        _dialog = context;
        return SimpleDialog(
          title: Text(e.title),
          children: [
            if (active == null)
              SimpleDialogOption(
                key: const ValueKey('media-start'),
                onPressed: () => Navigator.of(context).pop('start'),
                child: const Text('Start'),
              ),
            if (active != null) ...[
              SimpleDialogOption(
                key: const ValueKey('media-finish'),
                onPressed: () => Navigator.of(context).pop('finish'),
                child: const Text('Finish'),
              ),
              SimpleDialogOption(
                key: const ValueKey('media-drop'),
                onPressed: () => Navigator.of(context).pop('drop'),
                child: const Text('Drop'),
              ),
            ],
            SimpleDialogOption(
              key: const ValueKey('media-played-today'),
              onPressed: () => Navigator.of(context).pop('played'),
              child: const Text('Played today'),
            ),
          ],
        );
      },
    );
    _dialog = null;
    switch (choice) {
      case 'start':
        await _apply(
          'Start ${e.title}',
          (s) => startChanges(s, e.id, person: person, started: today),
        );
      case 'finish':
        await _apply(
          'Finish ${e.title}',
          (s) => finishChanges(
            s,
            e.id,
            person: person,
            date: today,
            playthroughId: active?.id,
          ),
        );
      case 'drop':
        await _apply(
          'Drop ${e.title}',
          (s) => dropChanges(
            s,
            e.id,
            person: person,
            date: today,
            playthroughId: active?.id,
            household: widget.people.keys,
          ),
        );
      case 'played':
        await _playedToday(e);
    }
  }

  Future<void> _playedToday(MediaEntry e) => _apply(
    'Played ${e.title}',
    (s) => [?playedTodayChange(s, e.id, widget.today(), person: widget.person)],
  );

  Future<void> _progressMenu(MediaProgressRow r) async {
    final e = r.entry, person = widget.person!;
    final v = widget.state.view(person);
    // What comes after this game in the slots it fills.
    final after = {
      for (final s in widget.state.slots)
        if (s.person == person && r.playthrough.slots.contains(s.id))
          s: ?v.nextInSlot(s),
    };
    final moves =
        mediaCompany(r.playthrough, person) == MediaCompany.together &&
        sharedToMove(widget.state, e.id, person, held: r.playthrough) != null;
    final others = joinValues([
      for (final p in r.playthrough.everyone)
        if (p != person) _name(p),
      ?r.playthrough.withText,
    ]);
    final choice = await showMediaMenu<String>(
      context,
      items: [
        MediaMenuItem(
          'played',
          mediaWatchType(e.type) ? 'Watched today' : 'Played today',
          icon: Icons.today_outlined,
          key: const ValueKey('media-menu-played'),
        ),
        const MediaMenuItem('open', 'Open', icon: Icons.open_in_new),
        if (moves)
          MediaMenuItem(
            'solo',
            'Move to Solo',
            icon: Icons.swap_horiz,
            subtitle: others.isEmpty ? null : 'You go on without $others',
            key: const ValueKey('media-menu-solo'),
          ),
        for (final MapEntry(key: s, value: n) in after.entries)
          MediaMenuItem(
            s.id,
            'Next in ${v.slotLabel(s)}',
            icon: Icons.playlist_play,
            subtitle: n.next.title,
            key: ValueKey('media-menu-slot-${s.id}'),
          ),
      ],
    );
    if (!mounted) return;
    for (final MapEntry(key: s, value: n) in after.entries) {
      if (choice == s.id) _showSlot(s, n);
    }
    if (choice == 'played') await _playedToday(e);
    if (choice == 'open') _open(e);
    if (choice == 'solo') {
      await _apply(
        'Move ${e.title} to Solo',
        (s) => moveToSoloChanges(
          s,
          e.id,
          person: person,
          held: r.playthrough,
          household: widget.people.keys,
        ),
      );
    }
  }

  String _rowTitle(MediaBacklogRow r) => r.entry?.title ?? r.run!.list.name;

  Future<void> _move(MediaBacklogRow r, MediaQueuePlace place) {
    final person = widget.person!, q = queue;
    return _apply(
      'Move ${_rowTitle(r)}',
      (s) => moveQueueRowChanges(s, person, q, r.row.target, place),
    );
  }

  Future<void> _backlogMenu(MediaBacklogRow r) async {
    final person = widget.person!, q = queue, other = _other(queue);
    final choice = await showMediaMenu<String>(
      context,
      items: [
        for (final (key, icon, label, sub) in [
          if (!_selecting) ('select', Icons.check_box_outlined, 'Select', null),
          ('top', Icons.vertical_align_top, 'Move to top', null),
          ('bottom', Icons.vertical_align_bottom, 'Move to bottom', null),
          ('after', Icons.low_priority, 'Move after…', null),
          ('other', Icons.swap_horiz, 'Move to $other', null),
          if (r.run != null) ('run', Icons.tune, 'Edit run', null),
          // A run lives in one queue: its row going ends the run, and the
          // list stays.
          r.run == null
              ? ('remove', Icons.delete_outline, 'Remove from $q', null)
              : (
                  'remove',
                  Icons.delete_outline,
                  'Delete run',
                  '${r.run!.list.name} stays',
                ),
        ])
          MediaMenuItem(
            key,
            label,
            icon: icon,
            subtitle: sub,
            key: ValueKey('media-menu-$key'),
          ),
        // Saved for watching is a game's; a run row has none.
        if (q == 'Solo' && r.run == null)
          MediaMenuItem(
            'saved',
            'Saved for watching',
            checked: r.row.saved,
            key: const ValueKey('media-menu-saved'),
          ),
      ],
    );
    switch (choice) {
      case 'select':
        _tapBacklog(
          r,
          _shownBacklog(widget.state.view(person)),
          gesture: SelectionGesture.longPress,
        );
      case 'top':
        await _move(r, const MediaQueueTop());
      case 'bottom':
        await _move(r, const MediaQueueBottom());
      case 'after':
        final after = await _pickAfter(r);
        if (after != null) await _move(r, MediaQueueAfter(after));
      case 'other':
        await _apply(
          'Move ${_rowTitle(r)} to $other',
          (s) => moveToQueueChanges(
            s,
            person,
            q,
            other,
            r.row.target,
            household: widget.people.keys,
          ),
        );
      case 'run':
        await _editRun(r.run!);
      case 'remove':
        await _apply(
          r.run == null
              ? 'Remove ${_rowTitle(r)} from $q'
              : 'Delete ${_rowTitle(r)} run (list kept)',
          (s) => [
            queueRemoveChange(s, person, q, r.row.target),
            // A run lives in one queue: removing its row ends the run.
            if (r.run != null) runChange(r.run!.id, values: {'deleted': true}),
          ],
        );
      case 'saved':
        await _apply(
          r.row.saved
              ? 'Not saved for watching: ${_rowTitle(r)}'
              : 'Saved for watching: ${_rowTitle(r)}',
          (s) => [?queueSavedChange(s, person, r.row.target, !r.row.saved)],
        );
    }
  }

  /// A run's goal and which games it takes, or Delete (row and run go).
  Future<void> _editRun(MediaRun run) async {
    final r = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (c) => MediaRunDialog(
        title: '${run.list.name} · ${run.queue}',
        goal: run.goal,
        scope: run.scope,
        since: run.since,
        today: widget.today(),
        leftOut: mediaRunLeftOut(run),
      ),
    );
    if (r == null || r.isEmpty) return;
    await _apply(
      r['deleted'] == true
          ? 'Delete ${run.list.name} run (list kept)'
          : 'Edit ${run.list.name} run',
      (s) => r['deleted'] == true
          ? runDeleteChanges(s, run)
          : [runChange(run.id, values: r)],
    );
  }

  /// The person's slots: tap one to rename, change or delete it; drag to
  /// reorder (one action); New slot.
  Future<void> _slotsDialog() async {
    final person = widget.person;
    if (person == null) return;
    final slots = [
      for (final s in widget.state.slots)
        if (s.person == person) s,
    ];
    final choice = await showDialog<Object>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setDialog) => AlertDialog(
          key: const ValueKey('media-slots-dialog'),
          title: const MediaDialogTitle('Slots'),
          contentPadding: const EdgeInsets.only(top: 12),
          content: SizedBox(
            width: 420,
            child: slots.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24),
                    child: Text('No slots yet'),
                  )
                : ReorderableListView(
                    shrinkWrap: true,
                    buildDefaultDragHandles: false,
                    onReorderItem: (from, to) {
                      setDialog(() => slots.insert(to, slots.removeAt(from)));
                      final order = [...slots];
                      unawaited(
                        _apply(
                          'Reorder slots',
                          (st) => [
                            for (final (i, sl) in order.indexed)
                              if (sl.position != i)
                                slotChange(sl.id, {'position': i}),
                          ],
                        ),
                      );
                    },
                    children: [
                      for (final (i, s) in slots.indexed)
                        ListTile(
                          key: ValueKey('media-slots-${s.id}'),
                          contentPadding: const EdgeInsetsDirectional.only(
                            start: 24,
                            end: 8,
                          ),
                          title: Text(s.name),
                          trailing: ReorderableDragStartListener(
                            index: i,
                            child: const Padding(
                              padding: EdgeInsets.all(12),
                              child: Icon(
                                Icons.drag_indicator,
                                semanticLabel: 'Reorder',
                              ),
                            ),
                          ),
                          onTap: () => Navigator.pop(c, s),
                        ),
                    ],
                  ),
          ),
          actions: [
            MediaDialogActions(
              start: mediaButton(
                'New slot',
                () => Navigator.pop(c, 'new'),
                key: const ValueKey('media-slots-new'),
              ),
              end: [mediaButton('Close', () => Navigator.pop(c))],
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case MediaSlot s:
        await _editSlot(s);
      case 'new':
        await _editSlot(null);
    }
  }

  /// A new slot (null) or an existing one: name, what it suggests, Delete.
  Future<void> _editSlot(MediaSlot? slot) async {
    final person = widget.person;
    if (person == null) return;
    final r = await showDialog<MediaSlotValues>(
      context: context,
      builder: (c) => MediaSlotDialog(
        name: slot?.name,
        candidates: slot?.candidates,
        list: slot?.list,
        series: [
          for (final l in widget.state.lists)
            if (l.kind == 'Series') (l.id, l.name),
        ]..sort((a, b) => a.$2.toLowerCase().compareTo(b.$2.toLowerCase())),
      ),
    );
    if (r == null) return;
    if (slot == null) {
      final id = newMediaId();
      await _apply(
        'New slot ${r.name}',
        (s) => [
          slotChange(id, {
            'name': r.name,
            'person': person,
            'position': nextSlotPosition(s, person),
            'candidates': r.candidates,
            'list': ?r.list,
          }),
        ],
      );
      return;
    }
    final values = r.deleted
        ? {'deleted': true}
        : {
            if (r.name != slot.name) 'name': r.name,
            if (r.candidates != slot.candidates) 'candidates': r.candidates,
            if (r.list != slot.list) 'list': r.list,
          };
    if (values.isEmpty) return;
    await _apply(
      r.deleted ? 'Delete slot ${slot.name}' : 'Edit slot ${slot.name}',
      (s) => [slotChange(slot.id, values)],
    );
  }

  Future<String?> _pickAfter(MediaBacklogRow moving) {
    final rows = [
      for (final r in widget.state.view(widget.person!).backlog(queue))
        if (r.row.target != moving.row.target &&
            (showUnreleased || !_unreleased(r)))
          r,
    ];
    return showDialog<String>(
      context: context,
      builder: (context) => _AfterPicker(
        title: 'Move ${_rowTitle(moving)} after',
        rows: [for (final r in rows) (r.row.target, _rowTitle(r))],
      ),
    );
  }

  /// [to] is the index after removing [from] (onReorderItem). A selected
  /// row carries the selection: the block lands where it was dropped.
  Future<void> _onReorder(List<MediaBacklogRow> rows, int from, int to) {
    final carried = _carried;
    final moving = rows[from], picked = _picked;
    _picked = null;
    final order = [for (final r in rows) r.row.target];
    final next = reorderBlock(order, moving.row.target, to, carried);
    void unfold() {
      _carried = const {};
      _dragging = null;
    }

    // Nor when another row has come to stand where the one picked up was
    // (another device moved rows meanwhile): nothing says where to put it.
    if (listEquals(next, order) ||
        picked != null && picked != moving.row.target) {
      _refresh(unfold);
      return Future.value();
    }
    final inBlock = carried.length > 1 ? carried : {moving.row.target};
    final block = [
      for (final t in next)
        if (inBlock.contains(t)) t,
    ];
    final first = next.indexOf(block.first);
    final place = first == 0
        ? MediaQueueBefore(next[block.length]) as MediaQueuePlace
        : MediaQueueAfter(next[first - 1]);
    final person = widget.person!, q = queue;
    final write = block.length == 1
        ? _move(moving, place)
        : _apply(
            'Move ${block.length} rows',
            (s) => moveQueueBlockChanges(s, person, q, block, place),
          );
    // The dropped order shows until the store does (no snap back, rc.8).
    return _pendingOrder.hold(next, write, (fn) {
      _refresh(() {
        fn();
        unfold();
      });
    });
  }

  final _pendingOrder = PendingOrder<String>();

  // --------------------------------------------------- backlog selection

  /// Backlog multi-selection by row target, with the Tasks/Food rules
  /// (Ctrl/Cmd-click toggles, Shift-click selects a range, the row menu's
  /// Select starts it on touch). Dragging a selected row carries them all
  /// (rc.8 item 14).
  final _selected = <String>{};
  bool _selecting = false;
  String? _anchor;

  /// Rows folded away while a selected row is dragged, and that row.
  Set<String> _carried = const {};
  String? _dragging;

  /// The row picked up last, and whether it is still in the air.
  String? _picked;
  bool _inAir = false;

  /// The selection among [rows] (the rest are filtered out or gone).
  Set<String> _selectedIn(List<MediaBacklogRow> rows) => {
    for (final r in rows)
      if (_selected.contains(r.row.target)) r.row.target,
  };

  void _clearSelection() => setState(() {
    _selected.clear();
    _selecting = false;
    _anchor = null;
  });

  /// A tap opens the row; with a modifier, or while selecting, it selects.
  void _tapBacklog(
    MediaBacklogRow r,
    List<MediaBacklogRow> rows, {
    SelectionGesture? gesture,
  }) {
    final g = gesture ?? pointerSelectionGesture();
    if (g == SelectionGesture.plain && !_selecting) {
      final run = r.run;
      run != null ? _openRun(run) : _open(r.entry!);
      return;
    }
    final next = nextListSelection<String>(
      selected: _selectedIn(rows),
      selecting: _selecting,
      anchor: _anchor,
      target: r.row.target,
      order: [for (final r in rows) r.row.target],
      members: (k) => [k],
      gesture: g,
    );
    setState(() {
      _selected
        ..clear()
        ..addAll(next.selected);
      _selecting = next.selecting;
      _anchor = next.anchor;
    });
  }

  void _reorderStart(List<MediaBacklogRow> rows, int i) {
    final t = rows[i].row.target, selected = _selectedIn(rows);
    _picked = t;
    _inAir = true;
    if (!_selecting || !selected.contains(t) || selected.length < 2) return;
    setState(() {
      _dragging = t;
      _carried = selected;
    });
  }

  /// The drop lands after onReorderEnd: the carried rows stay folded until
  /// the held order shows them in place, or unfold when nothing moved.
  void _reorderEnd() {
    _inAir = false;
    final carried = _carried;
    if (carried.isEmpty) return;
    Future.delayed(reorderDuration + const Duration(milliseconds: 50), () {
      if (mounted && identical(_carried, carried)) {
        setState(() {
          _carried = const {};
          _dragging = null;
        });
      }
    });
  }

  /// The lifted row went without a drop ([ReorderLifetime]): nothing moved, and
  /// the rows it carried show again.
  void _reorderGone() {
    _picked = null;
    if (!mounted || !_inAir) return;
    _inAir = false;
    if (_carried.isEmpty) return;
    setState(() {
      _carried = const {};
      _dragging = null;
    });
  }

  void _refresh(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  // ---------------------------------------------------------------- rows

  String _groupTitle(MediaProgressGroup g, String person) =>
      g.title(person, _name);

  List<String> _slotNames(MediaEntry e, MediaPlaythrough p, String person) {
    final view = widget.state.view(person);
    return [
      for (final s in widget.state.slots)
        if (s.person == person && p.slots.contains(s.id))
          view.slotLabel(s, entry: e),
    ];
  }

  Widget _progressRow(MediaProgressRow r, String person) => MediaRow(
    // A game with two runs going (solo and together) has two rows; the
    // most recently started keeps the plain key.
    key: ValueKey(
      identical(r.playthrough, r.entry.activeOf(person))
          ? 'media-row-${r.entry.id}'
          : 'media-row-${r.entry.id}-${r.playthrough.id}',
    ),
    title: r.entry.title,
    cover: r.entry.cover,
    catalog: widget.catalog,
    line2: mediaProgressLine(
      r.entry,
      r.playthrough,
      person: person,
      today: widget.state.today,
      slotNames: _slotNames(r.entry, r.playthrough, person),
      since: r.entry.activesOf(person).length > 1,
      episodes: widget.state.watchedNow(r.entry, person, run: r.playthrough),
    ),
    goal: mediaGoalLine(r.playthrough.goal),
    line3: mediaLatestNote(
      r.entry,
      run: r.playthrough,
      several: r.entry.activesOf(person).length > 1,
    ),
    // Opens the entry at this row's run (a game can have several going).
    onTap: widget.busy
        ? null
        : () => _open(r.entry, playthrough: r.playthrough.id),
    onLongPress: widget.busy ? null : () => _progressMenu(r),
  );

  /// An empty view, as Tasks and Food show theirs (rc.9). A search or
  /// filter that leaves nothing says how to see more.
  Widget _empty(String text, {String? hint}) {
    final narrowed = text == 'Nothing matches';
    return SectionEmptyState(
      key: const ValueKey('media-empty'),
      top: sectionListTopInset,
      icon: narrowed ? Icons.search_off : Icons.video_library_outlined,
      title: text,
      hint: narrowed
          ? (_query.isEmpty
                ? 'Change the filter to see more.'
                : 'Change the search or filter to see more.')
          : hint,
    );
  }

  /// An empty slot: an empty frame where a game has its cover, its name
  /// as `Empty <name> slot`, and the suggested next game. Tap opens
  /// that game (or the slot, with none to suggest); long-press edits it.
  Widget _openSlotRow(MediaPersonView v, MediaOpenSlot s, String person) {
    final c = s.candidate;
    return MediaRow(
      key: ValueKey('media-slot-${s.slot.id}'),
      title: mediaOpenSlotTitle(v.slotLabel(s.slot)),
      line2: c == null ? null : 'Next: ${c.title}',
      leading: const MediaEmptyFrame(),
      wrapTitle: true,
      quietTitle: true,
      trailing: c == null
          ? null
          : TextButton(
              key: ValueKey('media-slot-start-${s.slot.id}'),
              onPressed: widget.busy
                  ? null
                  : () => _apply(
                      'Start ${c.title}',
                      (st) => startChanges(
                        st,
                        c.id,
                        person: person,
                        started: widget.today(),
                        slots: [s.slot.id],
                      ),
                    ),
              child: const Text('Start'),
            ),
      onTap: widget.busy
          ? null
          : () => c == null ? _editSlot(s.slot) : _open(c),
      onLongPress: widget.busy ? null : () => _editSlot(s.slot),
    );
  }

  List<Widget> _inProgress(MediaPersonView v, String person) {
    final out = <Widget>[];
    // The person's empty slots end their Solo group, which shows for them
    // even with nothing in progress solo (request 2026-12-22).
    final slots = games && _applied.isEmpty && _query.isEmpty
        ? v.openSlots
        : const <MediaOpenSlot>[];
    for (final g in v.inProgressIn(
      widget.people.keys.toList(),
      solo: slots.isNotEmpty,
    )) {
      final rows = [
        for (final r in g.rows)
          if (_kind(r.entry) && _passes(r.entry)) r,
      ];
      final mine = g.company == MediaCompany.solo
          ? slots
          : const <MediaOpenSlot>[];
      if (rows.isEmpty && mine.isEmpty) continue;
      // Slots hold games: with only them to show, the heading is Solo even
      // when the group's other rows are films (`Just me`).
      out.add(
        MediaHeading(
          rows.isEmpty
              ? mediaCompanyLabel(g.company, const [])
              : _groupTitle(g, person),
        ),
      );
      for (final r in rows) {
        out.add(_progressRow(r, person));
      }
      for (final s in mine) {
        out.add(_openSlotRow(v, s, person));
      }
    }
    if (out.isEmpty) {
      out.add(
        _empty(
          _applied.isEmpty && _query.isEmpty
              ? 'Nothing in progress'
              : 'Nothing matches',
          hint: 'What you\'re playing or watching shows here.',
        ),
      );
    }
    return out;
  }

  List<Widget> _ongoing(MediaPersonView v, String person) {
    final rows = [
      for (final r in _ongoingOf(v))
        if (_passes(r.entry)) r,
    ];
    return [
      for (final r in rows) _progressRow(r, person),
      if (rows.isEmpty)
        _empty(
          _applied.isEmpty && _query.isEmpty
              ? 'Nothing ongoing'
              : 'Nothing matches',
        ),
    ];
  }

  /// Owned, unplanned (design/media.md §8): A–Z; tap opens the entry,
  /// long-press adds it to a backlog (one action, Undo).
  Widget _owned(MediaPersonView v, String person) {
    final today = widget.state.today;
    final rows = [
      for (final e in _ownedOf(v))
        if (_passes(e)) e,
    ];
    if (rows.isEmpty) {
      return ListView(
        key: const ValueKey('media-rows'),
        children: [
          _empty(
            _applied.isEmpty && _query.isEmpty
                ? 'Nothing owned without a plan'
                : 'Nothing matches',
          ),
        ],
      );
    }
    return ListView.builder(
      key: const ValueKey('media-rows'),
      itemCount: rows.length,
      itemBuilder: (context, i) {
        final e = rows[i];
        return MediaRow(
          key: ValueKey('media-owned-row-${e.id}'),
          title: e.title,
          cover: e.cover,
          catalog: widget.catalog,
          dimmed: !mediaReleased(e.released, today),
          line2: mediaOwnedLine(e, person: person, today: today),
          onTap: widget.busy ? null : () => _open(e),
          onLongPress: widget.busy ? null : () => _ownedMenu(e),
        );
      },
    );
  }

  /// Long-press on an owned, unplanned game: put it on a backlog (the same
  /// as the entry page's ⋮). The row leaves this view and is at the top of
  /// that queue.
  Future<void> _ownedMenu(MediaEntry e) async {
    final choice = await showMediaMenu<String>(
      context,
      items: [
        for (final q in mediaQueues)
          MediaMenuItem(
            q,
            'Add to $q backlog',
            icon: Icons.playlist_add,
            key: ValueKey('media-owned-add-${q.toLowerCase()}'),
          ),
      ],
    );
    if (choice != null) await _addToQueue(e, choice);
  }

  Future<void> _addToQueue(MediaEntry e, String q) {
    final person = widget.person!;
    return _apply(
      'Add ${e.title} to $q backlog',
      // A done game's row counts from today (it would stay hidden).
      (state) => queueEntryChanges(
        state,
        person,
        q,
        e.id,
        household: widget.people.keys,
      ),
    );
  }

  List<Widget> _finished(MediaPersonView v) {
    final today = widget.state.today;
    final rows = [
      for (final r in v.finished)
        if (_kind(r.entry) && _passes(r.entry)) r,
    ];
    final dropped = [
      for (final r in v.dropped)
        if (_kind(r.entry) && _passes(r.entry)) r,
    ];
    final years = <String, int>{};
    for (final r in rows) {
      final y = r.playthrough.finished?.substring(0, 4) ?? 'Undated';
      years[y] = (years[y] ?? 0) + 1;
    }
    Widget row(MediaFinishedRow r, {bool underYear = false}) => MediaRow(
      key: ValueKey('media-finished-${r.playthrough.id}'),
      title: r.entry.title,
      cover: r.entry.cover,
      catalog: widget.catalog,
      replay: r.entry.plannedOf(widget.person!) != null,
      line2: mediaFinishedLine(
        r.playthrough,
        today: today,
        underYear: underYear,
      ),
      onTap: widget.busy ? null : () => _open(r.entry),
    );
    String? year;
    final out = <Widget>[];
    for (final r in rows) {
      final y = r.playthrough.finished?.substring(0, 4) ?? 'Undated';
      if (y != year) out.add(MediaHeading(year = y, count: years[y]));
      out.add(row(r, underYear: y != 'Undated'));
    }
    if (dropped.isNotEmpty) {
      out.add(
        ExpansionTile(
          key: const ValueKey('media-dropped'),
          title: Text('Dropped (${dropped.length})'),
          children: [for (final r in dropped) row(r)],
        ),
      );
    }
    if (out.isEmpty) {
      out.add(
        _empty(
          _applied.isEmpty && _query.isEmpty
              ? 'Nothing finished'
              : 'Nothing matches',
          hint: 'What you finish shows here.',
        ),
      );
    }
    return out;
  }

  Widget _backlogRow(
    MediaBacklogRow r,
    List<MediaBacklogRow> rows,
    int index,
    String person,
    bool drag,
  ) {
    final theme = Theme.of(context);
    // While selecting, only a selected row drags (it carries the others),
    // as in Tasks.
    // An unselected row keeps the handle's space so nothing beside it moves
    // when selecting starts (rc.8 review).
    final handle = drag && _selecting && !_selected.contains(r.row.target)
        ? const SizedBox(
            key: ValueKey('media-handle-space'),
            width: 48,
            height: 48,
          )
        : drag
        ? ReorderableDragStartListener(
            index: index,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Icon(
                Icons.drag_indicator,
                semanticLabel: 'Reorder',
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        : null;
    final saved = r.row.saved
        ? Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Icon(
              Icons.visibility_outlined,
              size: 18,
              semanticLabel: 'Saved for watching',
              color: theme.colorScheme.primary,
            ),
          )
        : null;
    final trailing = saved == null && handle == null
        ? null
        : Row(mainAxisSize: MainAxisSize.min, children: [?saved, ?handle]);
    final menu = widget.busy ? null : () => _backlogMenu(r);
    final tap = widget.busy ? null : () => _tapBacklog(r, rows);
    final selected = _selecting && _selected.contains(r.row.target);
    final run = r.run;
    if (run != null) {
      final p = widget.state.runProgress(run);
      return MediaRow(
        key: ValueKey('media-run-${run.id}'),
        title: run.list.name,
        cover: p.next?.cover,
        catalog: widget.catalog,
        line2: mediaRunLine(
          p,
          show: widget.state.runShow(run),
          list: run.list.name,
        ),
        goal: mediaGoalLine(run.goal),
        trailing: trailing,
        selected: selected,
        onTap: tap,
        onLongPress: menu,
      );
    }
    final e = r.entry!;
    return MediaRow(
      key: ValueKey('media-row-${e.id}'),
      title: e.title,
      cover: e.cover,
      catalog: widget.catalog,
      // A row that counts from a day waits for a new playthrough (rc.12).
      replay: r.row.since != null && widget.state.doneFor(e, person),
      dimmed: !mediaReleased(e.released, widget.state.today),
      line2: mediaBacklogLine(
        e,
        person: person,
        only: widget.state.onlyPlatform(e),
        // Shared rows are the household's, not one person's count.
        seen: queue == 'Solo' ? _seenOf(e, person) : null,
      ),
      goal: mediaGoalLine(e.plannedOf(person)?.goal),
      line3: mediaLatestNote(e, run: e.plannedOf(person)),
      trailing: trailing,
      selected: selected,
      onTap: tap,
      onLongPress: menu,
    );
  }

  /// The seasons of the shows whose backlog rows were drawn, by TMDB show
  /// (null: being read, or not known).
  final _seasons = <String, List<MediaGuideSeason>?>{};

  /// How far [person] got in a show or season watched partway, and what comes
  /// next once its seasons are read.
  ({int watched, int total, String? next})? _seenOf(
    MediaEntry e,
    String person,
  ) {
    final now = widget.state.watchedNow(e, person);
    if (now == null || now.watched == 0 || now.watched >= now.total) {
      return null;
    }
    final (:watched, :total) = now;
    final at = e.place, source = widget.episodes;
    if (at != null &&
        at.season == null &&
        source != null &&
        !_seasons.containsKey(at.show)) {
      _seasons[at.show] = null;
      unawaited(() async {
        try {
          final read = await source.seasons(int.parse(at.show));
          if (read != null && mounted) {
            setState(() => _seasons[at.show] = read);
          }
        } on Object {
          // The row goes without it.
        }
      }());
    }
    return (
      watched: watched,
      total: total,
      next: mediaNextUp(
        widget.state.shownEpisodes(e, person),
        at?.season != null
            ? [MediaGuideSeason(at!.season!, e.watchTotal!)]
            : _seasons[at?.show] ?? const [],
        widget.state.today,
        from: widget.state.passOf(e, person)?.from,
        last: widget.state.lastEpisode(e, person),
      ),
    );
  }

  Widget _backlog(MediaPersonView v, String person) {
    final rows = _pendingOrder.show(_shownBacklog(v), (r) => r.row.target);
    if (rows.isEmpty) {
      final plain = _applied.isEmpty && _query.isEmpty;
      final waiting = plain ? _inSlot(v, _backlogOf(v, queue)).length : 0;
      final slot = _slot;
      return ListView(
        key: const ValueKey('media-rows'),
        children: [
          waiting > 0
              ? _empty(
                  'Nothing released '
                  '${slot == null ? 'in $queue' : 'for ${_slotLabel(slot)}'}',
                  hint: 'Show unreleased in the Filter menu has $waiting more.',
                )
              : plain && slot != null
              ? _empty(
                  'Nothing planned for ${_slotLabel(slot)}',
                  hint: slot.candidates == 'series'
                      ? 'Its series needs a $queue run with a game left.'
                      : 'Plan a game and choose this slot in the plan.',
                )
              : _empty(
                  plain ? 'Nothing in $queue' : 'Nothing matches',
                  hint: 'Add something above.',
                ),
        ],
      );
    }
    final drag = !_narrowed && _query.isEmpty && !widget.busy;
    final list = ReorderableListView.builder(
      key: const ValueKey('media-rows'),
      buildDefaultDragHandles: false,
      itemCount: rows.length,
      onReorderStart: (i) => _reorderStart(rows, i),
      onReorderEnd: (_) => _reorderEnd(),
      onReorderItem: (from, to) => _onReorder(rows, from, to),
      proxyDecorator: (child, i, animation) => ReorderLifetime(
        onGone: _reorderGone,
        child: reorderLift(
          context,
          child,
          animation: animation,
          count: _carried.length > 1 ? _carried.length : 1,
        ),
      ),
      itemBuilder: (context, i) {
        final t = rows[i].row.target;
        return KeyedSubtree(
          key: ValueKey('media-q-$t'),
          child: ReorderFold(
            folded: _carried.contains(t) && t != _dragging,
            child: _backlogRow(rows[i], rows, i, person, drag),
          ),
        );
      },
    );
    // Always there: starting a selection would build a new list at the top.
    return CallbackShortcuts(
      bindings: {
        if (_selecting)
          const SingleActivator(LogicalKeyboardKey.escape): _clearSelection,
      },
      child: list,
    );
  }

  /// While selecting, "N selected" and Clear take the search field's place,
  /// at its exact size, so the rows below don't move (rc.8 review; Tasks
  /// swaps them into its capture slot the same way).
  Widget _searchSlot() {
    final search = _searchField();
    if (!_selecting) return search;
    return Stack(
      children: [
        Visibility(
          visible: false,
          maintainSize: true,
          maintainState: true,
          maintainAnimation: true,
          child: ExcludeFocus(child: search),
        ),
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
            child: Row(
              key: const ValueKey('media-selection-bar'),
              children: [
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text('${_selected.length} selected'),
                  ),
                ),
                IconButton(
                  key: const ValueKey('media-clear-selection'),
                  tooltip: 'Clear Selection',
                  onPressed: _clearSelection,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _searchField() {
    return Padding(
      padding: sectionSearchPadding,
      child: TextField(
        key: const ValueKey('media-search'),
        controller: _search,
        focusNode: _searchFocus,
        onChanged: _onSearchChanged,
        textInputAction: TextInputAction.search,
        onSubmitted: adding && _search.text.trim().isNotEmpty
            ? (_) {
                final results = _results;
                if (results == null || results.isEmpty) {
                  _addTyped(_search.text.trim());
                }
              }
            : null,
        // The same field as Tasks and Food (rc.9); its label names the view.
        decoration: sectionSearchDecoration(
          prefixIcon: Icon(adding ? Icons.add : Icons.search),
          label: adding ? 'Add to $_targetQueue' : _viewLabel,
          suffixIcon: adding || _search.text.isNotEmpty || _slot != null
              ? IconButton(
                  key: const ValueKey('media-search-close'),
                  tooltip: adding
                      ? 'Close Add'
                      : _search.text.isNotEmpty
                      ? 'Clear search'
                      : 'Show every slot',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    setState(() {
                      // The search first, then the slot it was in.
                      if (!adding && _search.text.isEmpty) _slotId = null;
                      _leaveAdd();
                    });
                    _searchFocus.unfocus();
                  },
                )
              : null,
        ),
      ),
    );
  }

  /// The rows of the view. A new search, filter or view is a new list, which
  /// starts at the top (request 2026-12-24, as in Food).
  Widget _rows(String person) => KeyedSubtree(
    key: ValueKey((
      view,
      queue,
      games,
      showUnreleased,
      _slotId,
      _query,
      (filters.toList()..sort((a, b) => a.index - b.index)).join(),
    )),
    child: _viewRows(person),
  );

  Widget _viewRows(String person) {
    final v = widget.state.view(person);
    if (adding) {
      return ListView(
        key: const ValueKey('media-add-rows'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: _addRows(person),
      );
    }
    if (view == MediaView.backlog) return _backlog(v, person);
    if (view == MediaView.ownedNotPlanned) return _owned(v, person);
    final children = switch (view) {
      MediaView.inProgress => _inProgress(v, person),
      MediaView.ongoing => _ongoing(v, person),
      MediaView.finished => _finished(v),
      MediaView.backlog || MediaView.ownedNotPlanned => const <Widget>[],
    };
    return ListView(key: const ValueKey('media-rows'), children: children);
  }

  @override
  Widget build(BuildContext context) {
    final person = widget.person;
    final error = widget.error ?? _actionError;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: sectionContentConstraints,
          child: Column(
            children: [
              _toolbar(),
              ?widget.progress,
              if (error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (person != null) _searchSlot(),
              Expanded(
                child: person == null
                    ? const Center(child: Text('Choose a person'))
                    : _rows(person),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Move after…": pick the row to follow, with a search field.
class _AfterPicker extends StatefulWidget {
  const _AfterPicker({required this.title, required this.rows});
  final String title;
  final List<(String, String)> rows;
  @override
  State<_AfterPicker> createState() => _AfterPickerState();
}

class _AfterPickerState extends State<_AfterPicker> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final r in widget.rows)
        if (_q.isEmpty || searchText(r.$2).contains(_q)) r,
    ];
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              widget.title,
              style: Theme.of(context).textTheme.titleMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              key: const ValueKey('media-after-search'),
              autofocus: true,
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search),
                hintText: 'Search the queue',
              ),
              onChanged: (v) => setState(() => _q = searchText(v.trim())),
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final r in rows)
                  ListTile(
                    key: ValueKey('media-after-${r.$1}'),
                    title: Text(
                      r.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => Navigator.of(context).pop(r.$1),
                  ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ),
        ],
      ),
    );
  }
}

/// The Media section while the store still loads (a moment, right after the
/// app's start): the same toolbar in the same places, nothing to act on yet.
class MediaLoadingPage extends StatelessWidget {
  const MediaLoadingPage({
    super.key,
    this.error,
    this.onRetry,
    this.sectionMenu,
    this.userName,
    this.identityMenu,
  });

  /// Why loading failed (null: it still runs).
  final String? error;
  final VoidCallback? onRetry;
  final Widget Function(bool compact)? sectionMenu;
  final String? userName;
  final Widget Function(Widget?)? identityMenu;

  @override
  Widget build(BuildContext context) {
    Widget Function(bool) idle(String label, IconData icon) =>
        (compact) => toolbarAction(
          compact: compact,
          label: label,
          tooltip: label,
          onPressed: null,
          icon: Icon(icon),
        );
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: sectionContentConstraints,
          child: Column(
            children: [
              TaskToolbar(
                userName: userName,
                identityMenu: identityMenu ?? (_) => const SizedBox.shrink(),
                sectionName: 'Media',
                sectionIcon: Icons.video_library_outlined,
                sectionMenu: sectionMenu,
                filter: idle('Filter', Icons.filter_list),
                inputModeAction: idle('Add', Icons.add),
                undo: const SizedBox.shrink(),
                undoAction: idle('Undo', Icons.undo),
              ),
              toolbarProgress(busy: error == null),
              if (error != null) ...[
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text("Media can't be read: $error"),
                ),
                TextButton(onPressed: onRetry, child: const Text('Try again')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Rebuilds [builder] with each published Media projection, and recomputes
/// day-dependent values (released Nexts) at local midnight. Until the store
/// has loaded it shows [loading] and starts the load if nothing has.
class MediaStoreBuilder extends StatefulWidget {
  const MediaStoreBuilder({
    super.key,
    required this.store,
    required this.builder,
    this.loading,
  });
  final MediaStore store;
  final Widget Function(BuildContext, MediaState) builder;

  /// [error] is set when the load failed; [retry] starts it again.
  final Widget Function(BuildContext, String? error, VoidCallback retry)?
  loading;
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
    _load();
    _schedule();
  }

  String? _loadError;

  void _load() {
    final store = widget.store;
    if (store.loaded) return;
    _loadError = null;
    unawaited(
      store.load().then<void>(
        (_) {},
        onError: (Object error) {
          if (!mounted || !identical(store, widget.store)) return;
          setState(() => _loadError = failureMessage(error));
        },
      ),
    );
  }

  Widget _loading(BuildContext context) {
    void retry() => setState(_load);
    final custom = widget.loading;
    if (custom != null) return custom(context, _loadError, retry);
    return Center(
      child: _loadError == null
          ? const CircularProgressIndicator()
          : TextButton(
              onPressed: retry,
              child: Text("Media can't be read: $_loadError. Try again"),
            ),
    );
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
  Widget build(BuildContext context) => widget.store.loaded
      ? widget.builder(context, widget.store.state)
      : _loading(context);
}

/// The Filter menu's choice of a Backlog queue (the view and its queue).
class _QueueChoice {
  const _QueueChoice(this.queue);
  final String queue;
}

/// A menu item with a mark that says how its group works: a radio mark for
/// a one-of group, a checkbox for a filter that stacks with others. Unchosen
/// items show the empty mark, and assistive tech hears a radio item or a
/// checkbox item, checked or not.
class _MarkedMenuItem<T> extends PopupMenuItem<T> {
  const _MarkedMenuItem({
    super.key,
    required super.value,
    required this.checked,
    required this.radio,
    this.trailing,
    required super.child,
  });
  final bool checked, radio;
  final String? trailing;

  @override
  PopupMenuItemState<T, _MarkedMenuItem<T>> createState() =>
      _MarkedMenuItemState<T>();
}

class _MarkedMenuItemState<T>
    extends PopupMenuItemState<T, _MarkedMenuItem<T>> {
  @override
  Widget buildSemantics({required Widget child}) => Semantics(
    role: widget.radio
        ? SemanticsRole.menuItemRadio
        : SemanticsRole.menuItemCheckbox,
    enabled: widget.enabled,
    checked: widget.checked,
    inMutuallyExclusiveGroup: widget.radio ? true : null,
    button: true,
    child: child,
  );

  @override
  Widget buildChild() {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final mark = widget.radio
        ? (widget.checked
              ? Icons.radio_button_checked
              : Icons.radio_button_unchecked)
        : (widget.checked ? Icons.check_box : Icons.check_box_outline_blank);
    return Row(
      children: [
        Icon(
          mark,
          // Grows with large text (to 160%) so the one-of vs stacking marks
          // stay as visible as the labels beside them.
          size: MediaQuery.textScalerOf(
            context,
          ).clamp(minScaleFactor: 1, maxScaleFactor: 1.6).scale(22),
          color: widget.checked ? colors.primary : colors.onSurfaceVariant,
        ),
        const SizedBox(width: 16),
        Expanded(child: widget.child!),
        if (widget.trailing != null) ...[
          const SizedBox(width: 16),
          Text(
            widget.trailing!,
            style: theme.textTheme.bodySmall!.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}
