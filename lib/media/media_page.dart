import 'dart:async';

import 'package:flutter/material.dart';

import '../presentation/failure_message.dart';
import '../presentation/section_content.dart';
import '../presentation/task_toolbar.dart';
import '../presentation/toolbar_action.dart';
import 'media_changes.dart';
import 'media_state.dart';
import 'media_store.dart';

/// Writes one action built from the freshly admitted state; [label] names it
/// for Undo (`Start Starfall Saga`).
typedef MediaApply =
    Future<void> Function(
      String label,
      List<MediaChange> Function(MediaState) plan,
    );

/// The views of the Media section (design/media.md §8).
enum MediaView { inProgress, backlogSolo, backlogTogether, finished, ongoing }

/// The Media section on the r2 model: In progress, Backlog (Solo and
/// Together), Finished and Ongoing for the person this device opens as, with
/// Start / Finish / Drop / Played today on an entry. The host owns writes and
/// Undo; the page owns view choices.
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

  @override
  State<MediaPage> createState() => MediaPageState();
}

class MediaPageState extends State<MediaPage> {
  var view = MediaView.inProgress;
  String? _actionError;
  BuildContext? _dialog;

  /// Opens [entry]'s actions (notification and link targets).
  bool openEntry(String entry) {
    final e = widget.state.entries[entry];
    if (e == null || e.deleted || widget.person == null) return false;
    unawaited(_entryActions(e));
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
    if (oldWidget.workspaceIdentity != widget.workspaceIdentity) {
      view = MediaView.inProgress;
      _actionError = null;
    }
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

  String get _viewLabel => switch (view) {
    MediaView.inProgress => 'In progress',
    MediaView.backlogSolo => 'Backlog · Solo',
    MediaView.backlogTogether => 'Backlog · Together',
    MediaView.finished => 'Finished',
    MediaView.ongoing => 'Ongoing',
  };

  Widget _toolbar() => TaskToolbar(
    userName: widget.userName,
    identityMenu: widget.identityMenu ?? (_) => const SizedBox.shrink(),
    sectionName: 'Media',
    sectionIcon: Icons.video_library_outlined,
    sectionMenu: widget.sectionMenu,
    filter: (compact) => toolbarMenuAction<MediaView>(
      context: context,
      compact: compact,
      label: 'Filter',
      icon: toolbarFilterIcon(active: false),
      key: const ValueKey('media-filter'),
      tooltip: 'Media view: $_viewLabel',
      enabled: !widget.busy,
      onSelected: (next) => setState(() => view = next),
      itemBuilder: (_) => [
        for (final v in MediaView.values)
          CheckedPopupMenuItem<MediaView>(
            value: v,
            checked: v == view,
            child: Text(switch (v) {
              MediaView.inProgress => 'In progress',
              MediaView.backlogSolo => 'Backlog · Solo',
              MediaView.backlogTogether => 'Backlog · Together',
              MediaView.finished => 'Finished',
              MediaView.ongoing => 'Ongoing',
            }),
          ),
      ],
    ),
    inputModeAction: (compact) => toolbarAction(
      compact: compact,
      key: const ValueKey('media-add'),
      tooltip: 'Add media',
      icon: const Icon(Icons.add),
      label: 'Add',
      onPressed: widget.busy || widget.person == null ? null : _add,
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

  Future<void> _add() async {
    final person = widget.person!;
    final title = await showDialog<String>(
      context: context,
      builder: (context) => const _AddDialog(),
    );
    final t = title?.trim() ?? '';
    if (t.isEmpty) return;
    final queue = view == MediaView.backlogTogether ? 'Together' : 'Solo';
    final id = newMediaId();
    await _apply(
      'Add $t',
      (state) => [
        addEntryChange(id: id, title: t, added: widget.today()),
        queueAddChange(state, person, queue, id, kind: 'entry'),
      ],
    );
  }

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
          (s) => finishChanges(s, e.id, person: person, date: today),
        );
      case 'drop':
        await _apply(
          'Drop ${e.title}',
          (s) => dropChanges(s, e.id, person: person, date: today),
        );
      case 'played':
        await _apply(
          'Played ${e.title}',
          (s) => [?playedTodayChange(s, e.id, today)],
        );
    }
  }

  String _groupTitle(MediaProgressGroup g) {
    final others = g.others.map(_name).join(', ');
    return switch (g.company) {
      MediaCompany.solo => 'Solo',
      MediaCompany.together => 'Together',
      MediaCompany.watched => '$others watching',
      MediaCompany.watching => 'Watching $others',
    };
  }

  String _hours(int minutes) {
    final h = (minutes / 30).round() / 2;
    return h == h.roundToDouble() ? '${h.round()} h' : '$h h';
  }

  String? _line2(MediaEntry e) {
    final o = e.objectives;
    final parts = [
      if (o != null && o.open > 0) '${o.label}: ${o.open} objectives open',
      if (e.lastPlayed != null) 'played ${e.lastPlayed}',
      if (e.playMinutes != null) _hours(e.playMinutes!),
      if (e.hltbMainMinutes != null) 'HLTB ${_hours(e.hltbMainMinutes!)}',
      if (e.metacritic != null) 'MC ${e.metacritic}',
      if (e.notes.isNotEmpty) e.notes.last.text.split('\n').first,
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  Widget _entryTile(MediaEntry e, {String? subtitle}) => ListTile(
    key: ValueKey('media-row-${e.id}'),
    title: Text(e.title),
    subtitle: (subtitle ?? _line2(e)) == null
        ? null
        : Text(subtitle ?? _line2(e)!, maxLines: 2),
    onTap: widget.busy ? null : () => _entryActions(e),
  );

  Widget _header(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  List<Widget> _rows(String person) {
    final v = widget.state.view(person);
    switch (view) {
      case MediaView.inProgress:
        return [
          for (final g in v.inProgress) ...[
            _header(_groupTitle(g)),
            for (final r in g.rows) _entryTile(r.entry),
          ],
          for (final s in v.openSlots)
            ListTile(
              title: Text(s.slot.name),
              subtitle: Text('Open · next: ${s.candidate?.title ?? '—'}'),
            ),
          if (v.inProgress.isEmpty && v.openSlots.isEmpty)
            const ListTile(title: Text('Nothing in progress')),
        ];
      case MediaView.ongoing:
        return [
          for (final r in v.ongoing) _entryTile(r.entry),
          if (v.ongoing.isEmpty) const ListTile(title: Text('Nothing ongoing')),
        ];
      case MediaView.backlogSolo || MediaView.backlogTogether:
        final rows = v.backlog(
          view == MediaView.backlogSolo ? 'Solo' : 'Together',
        );
        return [
          for (final r in rows)
            if (r.entry != null)
              _entryTile(r.entry!)
            else if (r.run != null)
              () {
                final p = widget.state.runProgress(r.run!);
                return ListTile(
                  key: ValueKey('media-run-${r.run!.id}'),
                  title: Text(r.run!.list.name),
                  subtitle: Text(
                    '${p.done} of ${p.total}'
                    '${p.next == null ? '' : ' · next: ${p.next!.title}'}',
                  ),
                );
              }(),
          if (rows.isEmpty) const ListTile(title: Text('Backlog is empty')),
        ];
      case MediaView.finished:
        String? year;
        final out = <Widget>[];
        for (final r in v.finished) {
          final y = r.playthrough.finished?.substring(0, 4) ?? 'Undated';
          if (y != year) out.add(_header(year = y));
          out.add(_entryTile(r.entry, subtitle: r.playthrough.verdict));
        }
        if (v.dropped.isNotEmpty) {
          out.add(
            ExpansionTile(
              title: Text('Dropped (${v.dropped.length})'),
              children: [
                for (final r in v.dropped) _entryTile(r.entry, subtitle: ''),
              ],
            ),
          );
        }
        if (out.isEmpty) {
          out.add(const ListTile(title: Text('Nothing finished')));
        }
        return out;
    }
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
              Expanded(
                child: person == null
                    ? const Center(child: Text('Choose a person'))
                    : ListView(
                        key: const ValueKey('media-rows'),
                        children: _rows(person),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddDialog extends StatefulWidget {
  const _AddDialog();
  @override
  State<_AddDialog> createState() => _AddDialogState();
}

class _AddDialogState extends State<_AddDialog> {
  final controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add'),
    content: TextField(
      key: const ValueKey('media-add-title'),
      controller: controller,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'Title'),
      onSubmitted: (v) => Navigator.of(context).pop(v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('media-add-confirm'),
        onPressed: () => Navigator.of(context).pop(controller.text),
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
