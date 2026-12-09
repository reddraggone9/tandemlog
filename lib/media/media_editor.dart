import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../presentation/editor_dialog_gutter.dart';
import 'media_changes.dart';
import 'media_record.dart';
import 'media_rows.dart';
import 'media_state.dart';

typedef MediaEditorApply =
    Future<void> Function(
      String label,
      List<MediaChange> Function(MediaState) plan,
    );

/// One entry's editor (design/media.md §8): every control writes one action
/// when used, so there is no Save; Undo reverses each. A side pane from 900 px,
/// a centered dialog below.
class MediaEditor extends StatefulWidget {
  const MediaEditor({
    super.key,
    required this.entryId,
    required this.state,
    required this.panel,
    required this.today,
    required this.onApply,
    required this.onClose,
    required this.onOpenList,
    required this.onStart,
    this.people = const ['Lee'],
    this.busy = false,
  });
  final String entryId;
  final MediaState state;
  final bool panel, busy;
  final List<String> people;
  final String Function() today;
  final MediaEditorApply onApply;
  final VoidCallback onClose;
  final void Function(String list) onOpenList;
  final Future<void> Function(MediaEntry) onStart;

  @override
  State<MediaEditor> createState() => _MediaEditorState();
}

class _MediaEditorState extends State<MediaEditor> {
  final _scroll = ScrollController();

  MediaEntry? get entry {
    final e = widget.state.entries[widget.entryId];
    return e == null || e.deleted ? null : e;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _apply(
    String verb,
    List<MediaChange?> Function(MediaState) plan,
  ) async {
    final e = entry;
    if (e == null) return;
    try {
      await widget.onApply('$verb ${e.title}', (s) => [...plan(s).nonNulls]);
    } catch (_) {
      // The page shows the failure above its rows.
    }
  }

  Future<void> _edit({
    Map<String, Object?> values = const {},
    Map<String, Object?> manual = const {},
    List<String> useAuto = const [],
    Map<String, bool?> slots = const {},
  }) => _apply(
    'Edit',
    (s) => [
      editEntryChange(
        s,
        widget.entryId,
        values: values,
        manual: manual,
        useAuto: useAuto,
        slots: slots,
      ),
    ],
  );

  Future<void> _status(
    MediaStatusAction action, {
    String? reason,
    String? date,
    String? level,
    String? verdict,
    int? minutes,
  }) => _apply(
    switch (action) {
      MediaStatusAction.start => 'Start',
      MediaStatusAction.park => 'Park',
      MediaStatusAction.finish => 'Finish',
      MediaStatusAction.drop => 'Drop',
      MediaStatusAction.backlog => 'Back to backlog:',
    },
    (s) => statusChanges(
      s,
      widget.entryId,
      action,
      date: date ?? widget.today(),
      reason: reason,
      level: level,
      verdict: verdict,
      minutes: minutes,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final theme = Theme.of(context);
    if (e == null) return const SizedBox.shrink();
    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The title is the heading; tapping it renames (one control).
        Expanded(
          child: Tooltip(
            message: 'Rename',
            child: InkWell(
              key: const ValueKey('media-rename'),
              onTap: widget.busy ? null : _rename,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Semantics(
                  header: true,
                  hint: 'Rename',
                  child: Text(
                    e.title,
                    key: const ValueKey('media-editor-title'),
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
              ),
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('media-editor-close'),
          tooltip: 'Close',
          onPressed: widget.onClose,
          iconSize: MediaQuery.textScalerOf(context).scale(24),
          icon: const Icon(Icons.close),
        ),
      ],
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: _fields(e),
    );
    final body = Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
      },
      child: Actions(
        actions: {
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) {
              widget.onClose();
              return null;
            },
          ),
        },
        child: FocusScope(
          autofocus: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: widget.panel ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
                child: header,
              ),
              Flexible(
                fit: widget.panel ? FlexFit.tight : FlexFit.loose,
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: content,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final framed = widget.panel
        ? Material(key: const ValueKey('media-editor'), child: body)
        : Padding(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Material(
                key: const ValueKey('media-editor'),
                elevation: 6,
                color: theme.colorScheme.surfaceContainerHigh,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
                clipBehavior: Clip.antiAlias,
                child: body,
              ),
            ),
          );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onClose();
      },
      child: framed,
    );
  }

  List<Widget> _fields(MediaEntry e) {
    final state = widget.state;
    final lists = state.listsOf[e.id] ?? const <MediaList>[];
    final gap = const SizedBox(height: 16);
    return [
      _statusBlock(e),
      gap,
      _field(
        'Type',
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: DropdownButton<String>(
            key: const ValueKey('media-type'),
            value: e.type,
            onChanged: widget.busy
                ? null
                : (t) {
                    if (t != null && t != e.type) _edit(values: {'type': t});
                  },
            items: [
              for (final t in mediaTypes)
                DropdownMenuItem(value: t, child: Text(t)),
            ],
          ),
        ),
      ),
      gap,
      _field('Who', _whoChips(e)),
      gap,
      _field(
        'Target',
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<String>(
              key: const ValueKey('media-target'),
              emptySelectionAllowed: true,
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'Credits', label: Text('Credits')),
                ButtonSegment(value: '100%', label: Text('100%')),
              ],
              selected: {?e.target},
              onSelectionChanged: widget.busy
                  ? null
                  : (s) => _edit(manual: {'target': s.firstOrNull}),
            ),
            if (e.isManual('target') && e.auto.containsKey('target'))
              _useAutomatic('target'),
          ],
        ),
      ),
      if (state.slots.isNotEmpty) ...[
        gap,
        _field(
          'Slots',
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final slot in state.slots)
                FilterChip(
                  key: ValueKey('media-slot-chip-${slot.id}'),
                  label: Text(slot.name),
                  selected: e.slots.contains(slot.id),
                  onSelected: widget.busy
                      ? null
                      : (on) {
                          // Matching the automatic tag removes the override.
                          final auto = e.autoSlots.contains(slot.id);
                          _edit(slots: {slot.id: on == auto ? null : on});
                        },
                ),
            ],
          ),
        ),
      ],
      gap,
      _field(
        'Lists',
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final l in lists) _listChip(e, l),
            ActionChip(
              key: const ValueKey('media-add-to-list'),
              avatar: const Icon(Icons.add, size: 18),
              label: const Text('Add to list'),
              onPressed: widget.busy ? null : () => _addToList(e),
            ),
          ],
        ),
      ),
      gap,
      _field(
        'Owned',
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final o in e.owned)
              InputChip(
                label: Text(
                  o.format == 'unknown'
                      ? o.platform
                      : '${o.platform} · ${o.format}',
                ),
                deleteButtonTooltipMessage: 'Remove copy',
                onDeleted: widget.busy
                    ? null
                    : () => _apply(
                        'Edit',
                        (s) => [
                          ownedChange(s, e.id, {'id': o.id, 'deleted': true}),
                        ],
                      ),
              ),
            ActionChip(
              key: const ValueKey('media-add-copy'),
              avatar: const Icon(Icons.add, size: 18),
              label: const Text('Add copy'),
              onPressed: widget.busy ? null : () => _addCopy(e),
            ),
          ],
        ),
      ),
      gap,
      _valueField(
        'Released',
        e.released,
        field: 'released',
        e: e,
        onEdit: () => _editReleased(e),
      ),
      gap,
      _heading(
        'Notes',
        TextButton.icon(
          key: const ValueKey('media-add-note'),
          onPressed: widget.busy ? null : () => _editNote(e, null),
          icon: const Icon(Icons.add),
          label: const Text('Add note'),
        ),
      ),
      for (final n in e.notes) _noteTile(e, n),
      gap,
      _heading(
        'Playthroughs',
        TextButton.icon(
          key: const ValueKey('media-add-playthrough'),
          onPressed: widget.busy ? null : () => _editPlaythrough(e, null),
          icon: const Icon(Icons.add),
          label: const Text('Add'),
        ),
      ),
      for (final p in e.playthroughs.reversed) _playthroughTile(e, p),
      gap,
      ..._details(e),
      gap,
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const ValueKey('media-delete'),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: widget.busy
              ? null
              : () async {
                  await _apply(
                    'Delete',
                    (s) => [
                      editEntryChange(s, e.id, values: {'deleted': true}),
                    ],
                  );
                },
          child: const Text('Delete'),
        ),
      ),
    ];
  }

  Widget _label(String text) => Text(
    text,
    style: Theme.of(context).textTheme.labelLarge?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );

  Widget _field(String label, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [_label(label), const SizedBox(height: 4), child],
  );

  Widget _heading(String label, Widget action) => Row(
    children: [
      Expanded(
        child: Text(label, style: Theme.of(context).textTheme.titleSmall),
      ),
      action,
    ],
  );

  Widget _useAutomatic(String field) => TextButton(
    key: ValueKey('media-use-auto-$field'),
    onPressed: widget.busy ? null : () => _edit(useAuto: [field]),
    child: const Text('Use automatic'),
  );

  /// A value with Edit (tap) and, for an override, Use automatic.
  Widget _valueField(
    String label,
    String? value, {
    required String field,
    required MediaEntry e,
    required VoidCallback onEdit,
  }) => _field(
    label,
    Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        InkWell(
          key: ValueKey('media-field-$field'),
          onTap: widget.busy ? null : onEdit,
          borderRadius: BorderRadius.circular(4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value ?? 'Unknown',
                  style: value == null
                      ? TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        )
                      : null,
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.edit_outlined,
                  size: 18,
                  semanticLabel: 'Edit $label',
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        if (e.isManual(field) && e.auto.containsKey(field))
          _useAutomatic(field),
      ],
    ),
  );

  Widget _statusBlock(MediaEntry e) {
    final theme = Theme.of(context);
    final open = e.playthroughs.where((p) => p.ended == 'open').lastOrNull;
    final text = switch (e.status) {
      'In progress' when open?.started != null =>
        'In progress since ${open!.started}',
      'Parked' when (e.parkedReason?.isNotEmpty ?? false) =>
        'Parked: ${e.parkedReason}',
      'Finished' || 'Dropped' when mediaFinishedOn(e) != null =>
        '${e.status} ${mediaFinishedOn(e)}',
      _ => e.status,
    };
    final busy = widget.busy;
    Widget action(
      String label,
      MediaStatusAction a,
      VoidCallback onPressed, {
      bool primary = false,
    }) {
      final key = ValueKey('media-status-${a.name}');
      return primary
          ? FilledButton(
              key: key,
              onPressed: busy ? null : onPressed,
              child: Text(label),
            )
          : OutlinedButton(
              key: key,
              onPressed: busy ? null : onPressed,
              child: Text(label),
            );
    }

    final start = action(
      switch (e.status) {
        'Parked' => 'Resume',
        'Finished' || 'Dropped' => 'Start again',
        _ => 'Start',
      },
      MediaStatusAction.start,
      () => widget.onStart(e),
      primary: e.status == 'Backlog' || e.status == 'Parked',
    );
    final park = action('Park', MediaStatusAction.park, () => _park(e));
    final finish = action(
      'Finish',
      MediaStatusAction.finish,
      () => _finish(e),
      primary: e.status == 'In progress',
    );
    final drop = action(
      'Drop',
      MediaStatusAction.drop,
      () => _status(MediaStatusAction.drop),
    );
    final backlog = action(
      'Back to backlog',
      MediaStatusAction.backlog,
      () => _status(MediaStatusAction.backlog),
    );
    final actions = switch (e.status) {
      'Backlog' => [start, finish, drop],
      'In progress' => [finish, park, drop, backlog],
      'Parked' => [start, finish, drop, backlog],
      _ => [start, backlog],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          key: const ValueKey('media-status-text'),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: actions),
      ],
    );
  }

  Widget _whoChips(MediaEntry e) {
    final people = {...widget.people, ...e.who}.toList()..sort();
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final p in people)
          FilterChip(
            key: ValueKey('media-who-$p'),
            label: Text(p),
            selected: e.who.contains(p),
            // At least one person keeps the entry: the last one stays
            // selected (a tap does nothing) instead of looking disabled.
            onSelected: widget.busy
                ? null
                : (e.who.length == 1 && e.who.contains(p))
                ? (_) {}
                : (on) => _edit(
                    values: {
                      'who': sortedPeople(
                        on ? [...e.who, p] : e.who.where((w) => w != p),
                      ),
                    },
                  ),
          ),
      ],
    );
  }

  Widget _listChip(MediaEntry e, MediaList l) {
    final excluded = l.excluded.any((m) => m.entry.id == e.id);
    return PopupMenuButton<String>(
      key: ValueKey('media-list-chip-${l.id}'),
      tooltip: l.name,
      onSelected: (choice) {
        switch (choice) {
          case 'open':
            widget.onOpenList(l.id);
          case 'exclude':
            _apply(
              excluded ? 'Include' : 'Exclude',
              (s) => [
                listChange(
                  l.id,
                  members: [
                    {'entry': e.id, 'excluded': !excluded},
                  ],
                ),
              ],
            );
          case 'remove':
            _apply(
              'Remove',
              (s) => [
                listChange(
                  l.id,
                  members: [
                    {'entry': e.id, 'in': false},
                  ],
                ),
              ],
            );
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'open', child: Text('Open list')),
        PopupMenuItem(
          value: 'exclude',
          enabled: !widget.busy,
          child: Text(excluded ? 'Include in list' : 'Exclude from list'),
        ),
        PopupMenuItem(
          value: 'remove',
          enabled: !widget.busy,
          child: const Text('Remove from list'),
        ),
      ],
      child: Chip(
        label: Text(excluded ? '${l.name} · excluded' : l.name),
        avatar: const Icon(Icons.format_list_numbered, size: 18),
      ),
    );
  }

  Widget _noteTile(MediaEntry e, MediaNote n) {
    final theme = Theme.of(context);
    return InkWell(
      key: ValueKey('media-note-${n.id}'),
      onTap: widget.busy ? null : () => _editNote(e, n),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (n.date != null)
              Text(
                n.date!,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            Text(n.text),
          ],
        ),
      ),
    );
  }

  Widget _playthroughTile(MediaEntry e, MediaPlaythrough p) => InkWell(
    key: ValueKey('media-playthrough-${p.id ?? 'open'}'),
    onTap: widget.busy || p.id == null ? null : () => _editPlaythrough(e, p),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(mediaPlaythroughLine(p)),
        ),
      ),
    ),
  );

  static const _siteNames = {
    'igdb': 'IGDB',
    'hltb': 'HowLongToBeat',
    'opencritic': 'OpenCritic',
    'giantbomb': 'Giant Bomb',
  };

  Uri? _link(String source, String id) => switch (source) {
    'igdb' when int.tryParse(id) != null => Uri.parse(
      'https://www.igdb.com/g/${int.parse(id).toRadixString(36)}',
    ),
    'hltb' => Uri.parse('https://howlongtobeat.com/game/$id'),
    'opencritic' => Uri.parse('https://opencritic.com/game/$id/-'),
    'giantbomb' => Uri.parse(
      'https://www.giantbomb.com/games/${id.contains('-') ? id : '3030-$id'}/',
    ),
    _ => null,
  };

  List<Widget> _details(MediaEntry e) {
    String? joined(String f) => e.list(f).isEmpty ? null : e.list(f).join(', ');
    final hltb = [
      if (e.hltbMainMinutes != null) '${mediaHours(e.hltbMainMinutes!)} main',
      if (e.hltb100Minutes != null) '${mediaHours(e.hltb100Minutes!)} 100%',
    ].join(' · ');
    final rows = <(String, String?, List<String>)>[
      ('Part of', e.partOf, const []),
      ('Developers', joined('developers'), const ['developers']),
      ('Publishers', joined('publishers'), const ['publishers']),
      ('Genres', joined('genres'), const ['genres']),
      ('Platforms', joined('platforms'), const ['platforms']),
      (
        'HowLongToBeat',
        hltb.isEmpty ? null : hltb,
        const ['hltbMainMinutes', 'hltb100Minutes'],
      ),
      ('OpenCritic', e.opencritic?.toString(), const ['opencritic']),
    ];
    final shown = rows.where((r) => r.$2 != null).toList();
    final missing = rows.where((r) => r.$2 == null).toList();
    final links = [
      for (final s in _siteNames.keys)
        if (e.ids[s] != null && _link(s, e.ids[s]!) != null)
          (s, _link(s, e.ids[s]!)!),
    ];
    final theme = Theme.of(context);
    return [
      _heading(
        'Details',
        missing.isEmpty
            ? const SizedBox.shrink()
            : PopupMenuButton<String>(
                key: const ValueKey('media-add-detail'),
                tooltip: 'Add a detail',
                enabled: !widget.busy,
                onSelected: (label) => _editDetail(e, label),
                itemBuilder: (_) => [
                  for (final r in missing)
                    PopupMenuItem(value: r.$1, child: Text(r.$1)),
                ],
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add, size: 18),
                      SizedBox(width: 8),
                      Text('Add'),
                    ],
                  ),
                ),
              ),
      ),
      for (final r in shown)
        InkWell(
          key: ValueKey('media-detail-${r.$1}'),
          onTap: widget.busy ? null : () => _editDetail(e, r.$1),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [_label(r.$1), Text(r.$2!)],
                  ),
                ),
                if (r.$3.any(e.isManual) &&
                    r.$3.any((f) => e.auto.containsKey(f)))
                  TextButton(
                    key: ValueKey('media-use-auto-${r.$3.first}'),
                    onPressed: widget.busy ? null : () => _edit(useAuto: r.$3),
                    child: const Text('Use automatic'),
                  ),
              ],
            ),
          ),
        ),
      if (links.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 4,
            children: [
              for (final (site, uri) in links)
                TextButton.icon(
                  onPressed: () => launchUrl(uri),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: Text(_siteNames[site]!),
                ),
            ],
          ),
        ),
      if (shown.isEmpty && links.isEmpty)
        Text(
          'Details fill in automatically for games.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
    ];
  }

  // ---- Dialog-backed edits ----

  Future<void> _rename() async {
    final e = entry;
    if (e == null) return;
    final title = await _askText(
      title: 'Rename',
      label: 'Title',
      initial: e.title,
      max: maximumMediaTitle,
      required: true,
    );
    if (title == null || title == e.title) return;
    await _apply(
      'Rename',
      (s) => [
        editEntryChange(s, e.id, values: {'title': title}),
      ],
    );
  }

  Future<void> _park(MediaEntry e) async {
    final reason = await _askText(
      title: 'Park ${e.title}',
      label: 'Reason (optional)',
      initial: '',
      max: maximumMediaText,
      action: 'Park',
    );
    if (reason == null) return;
    await _status(
      MediaStatusAction.park,
      reason: reason.isEmpty ? null : reason,
    );
  }

  Future<void> _finish(MediaEntry e) async {
    final result = await showDialog<_FinishResult>(
      context: context,
      builder: (_) => _FinishDialog(entry: e, today: widget.today()),
    );
    if (result == null) return;
    await _status(
      MediaStatusAction.finish,
      date: result.date,
      level: result.level,
      verdict: result.verdict,
      minutes: result.minutes,
    );
  }

  Future<void> _editReleased(MediaEntry e) async {
    final value = await _askText(
      title: 'Released',
      label: 'YYYY, YYYY-MM or YYYY-MM-DD',
      initial: e.released ?? '',
      max: 10,
      validate: (v) => v.isEmpty || isMediaPartialDate(v)
          ? null
          : 'Use YYYY, YYYY-MM or YYYY-MM-DD.',
    );
    if (value == null || value == (e.released ?? '')) return;
    await _edit(manual: {'released': value.isEmpty ? null : value});
  }

  Future<void> _editDetail(MediaEntry e, String label) async {
    switch (label) {
      case 'Part of':
        final v = await _askText(
          title: label,
          label: label,
          initial: e.partOf ?? '',
          max: maximumMediaText,
        );
        if (v == null || v == (e.partOf ?? '')) return;
        await _edit(values: {'partOf': v.isEmpty ? null : v});
      case 'HowLongToBeat':
        final main = await _askText(
          title: 'HowLongToBeat',
          label: 'Main story hours',
          initial: e.hltbMainMinutes == null
              ? ''
              : _hoursText(e.hltbMainMinutes!),
          max: 8,
          validate: _validHours,
        );
        if (main == null) return;
        final full = await _askText(
          title: 'HowLongToBeat',
          label: '100% hours',
          initial: e.hltb100Minutes == null
              ? ''
              : _hoursText(e.hltb100Minutes!),
          max: 8,
          validate: _validHours,
        );
        if (full == null) return;
        await _edit(
          manual: {
            'hltbMainMinutes': _minutes(main),
            'hltb100Minutes': _minutes(full),
          },
        );
      case 'OpenCritic':
        final v = await _askText(
          title: label,
          label: 'Score (0–100)',
          initial: e.opencritic?.toString() ?? '',
          max: 3,
          validate: (v) {
            if (v.isEmpty) return null;
            final n = int.tryParse(v);
            return n == null || n < 0 || n > 100
                ? 'Use a whole number from 0 to 100.'
                : null;
          },
        );
        if (v == null) return;
        await _edit(manual: {'opencritic': v.isEmpty ? null : int.parse(v)});
      default:
        final field = label.toLowerCase();
        final v = await _askText(
          title: label,
          label: '$label, separated by commas',
          initial: e.list(field).join(', '),
          max: 2000,
        );
        if (v == null) return;
        final items = {
          for (final x in v.split(','))
            if (x.trim().isNotEmpty) x.trim(),
        }.toList();
        await _edit(manual: {field: items});
    }
  }

  static String _hoursText(int minutes) => minutes % 60 == 0
      ? '${minutes ~/ 60}'
      : (minutes / 60).toStringAsFixed(1);
  static String? _validHours(String v) {
    if (v.isEmpty) return null;
    final n = double.tryParse(v);
    return n == null || n < 0 || n > 10000 ? 'Use a number of hours.' : null;
  }

  static int? _minutes(String hours) =>
      hours.isEmpty ? null : (double.parse(hours) * 60).round();

  Future<void> _editNote(MediaEntry e, MediaNote? note) async {
    final result = await showDialog<({String text, bool delete})>(
      context: context,
      builder: (_) => _NoteDialog(note: note),
    );
    if (result == null) return;
    if (result.delete && note != null) {
      await _apply(
        'Edit',
        (s) => [
          noteChange(s, e.id, {'id': note.id, 'deleted': true}),
        ],
      );
      return;
    }
    if (note == null) {
      await _apply(
        'Edit',
        (s) => [
          noteChange(s, e.id, {
            'id': newMediaId(),
            'date': widget.today(),
            'text': result.text,
            'playthrough': null,
          }),
        ],
      );
    } else if (result.text != note.text) {
      await _apply(
        'Edit',
        (s) => [
          noteChange(s, e.id, {'id': note.id, 'text': result.text}),
        ],
      );
    }
  }

  Future<void> _editPlaythrough(MediaEntry e, MediaPlaythrough? p) async {
    final result = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => _PlaythroughDialog(playthrough: p),
    );
    if (result == null) return;
    await _apply(
      'Edit',
      (s) => [
        playthroughChange(s, e.id, {'id': p?.id ?? newMediaId(), ...result}),
      ],
    );
  }

  Future<void> _addCopy(MediaEntry e) async {
    final platforms = <String>{
      ...e.list('platforms'),
      for (final x in widget.state.visible)
        for (final o in x.owned) o.platform,
    }.toList()..sort();
    final result = await showDialog<({String platform, String format})>(
      context: context,
      builder: (_) => _CopyDialog(platforms: platforms),
    );
    if (result == null) return;
    await _apply(
      'Edit',
      (s) => [
        ownedChange(s, e.id, {
          'id': newMediaId(),
          'platform': result.platform,
          'format': result.format,
        }),
      ],
    );
  }

  Future<void> _addToList(MediaEntry e) async {
    final already = {
      for (final l in widget.state.listsOf[e.id] ?? const <MediaList>[]) l.id,
    };
    final choices = [
      for (final l in widget.state.lists)
        if (!already.contains(l.id)) l,
    ];
    final chosen = await showDialog<MediaList>(
      context: context,
      builder: (_) => _ListPickerDialog(lists: choices),
    );
    if (chosen == null) return;
    await _apply('Add to ${chosen.name}:', (s) {
      final list = s.lists.where((l) => l.id == chosen.id).firstOrNull;
      if (list == null) return const [];
      var last = -1;
      for (final m in [...list.members, ...list.excluded]) {
        final p = m.manualPosition;
        if (p != null && p > last) last = p;
      }
      return [
        listChange(
          list.id,
          members: [
            {
              'entry': e.id,
              'in': true,
              'excluded': false,
              'manualPosition': last + 1,
            },
          ],
        ),
      ];
    });
  }

  Future<String?> _askText({
    required String title,
    required String label,
    required String initial,
    required int max,
    bool required = false,
    String action = 'Save',
    String? Function(String)? validate,
  }) => showDialog<String>(
    context: context,
    builder: (_) => _TextDialog(
      title: title,
      label: label,
      initial: initial,
      max: max,
      required: required,
      action: action,
      validate: validate,
    ),
  );
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.label,
    required this.initial,
    required this.max,
    required this.required,
    required this.action,
    this.validate,
  });
  final String title, label, initial, action;
  final int max;
  final bool required;
  final String? Function(String)? validate;
  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final text = TextEditingController(text: widget.initial);
  String? error;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  void _submit() {
    final v = text.text.trim();
    final problem = widget.validate?.call(v);
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    if (widget.required && v.isEmpty) return;
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    titlePadding: const EdgeInsets.fromLTRB(0, 24, 0, 0),
    contentPadding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
    title: EditorDialogGutter(child: Text(widget.title)),
    content: EditorDialogGutter(
      child: SizedBox(
        width: 420,
        child: TextField(
          key: const ValueKey('media-text-input'),
          controller: text,
          autofocus: true,
          maxLength: widget.max,
          buildCounter:
              (_, {required currentLength, required isFocused, maxLength}) =>
                  null,
          inputFormatters: [FilteringTextInputFormatter.deny('\n')],
          decoration: InputDecoration(
            labelText: widget.label,
            errorText: error,
          ),
          onChanged: (_) {
            if (error != null) setState(() => error = null);
            if (widget.required) setState(() {});
          },
          onSubmitted: (_) => _submit(),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('media-text-confirm'),
        onPressed: widget.required && text.text.trim().isEmpty ? null : _submit,
        child: Text(widget.action),
      ),
    ],
  );
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({this.note});
  final MediaNote? note;
  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final text = TextEditingController(text: widget.note?.text ?? '');
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    titlePadding: const EdgeInsets.fromLTRB(0, 24, 0, 0),
    contentPadding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
    title: EditorDialogGutter(
      child: Text(widget.note == null ? 'Add note' : 'Note'),
    ),
    scrollable: true,
    content: EditorDialogGutter(
      child: SizedBox(
        width: 480,
        child: TextField(
          key: const ValueKey('media-note-input'),
          controller: text,
          autofocus: true,
          minLines: 4,
          maxLines: 16,
          maxLength: maximumMediaNote,
          buildCounter:
              (_, {required currentLength, required isFocused, maxLength}) =>
                  null,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
      ),
    ),
    actions: [
      if (widget.note != null)
        TextButton(
          key: const ValueKey('media-note-delete'),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(context, (text: '', delete: true)),
          child: const Text('Delete'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('media-note-save'),
        onPressed: text.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, (
                text: text.text.trim(),
                delete: false,
              )),
        child: Text(widget.note == null ? 'Add' : 'Save'),
      ),
    ],
  );
}

class _FinishResult {
  const _FinishResult(this.date, this.level, this.verdict, this.minutes);
  final String date, level;
  final String? verdict;
  final int? minutes;
}

class _FinishDialog extends StatefulWidget {
  const _FinishDialog({required this.entry, required this.today});
  final MediaEntry entry;
  final String today;
  @override
  State<_FinishDialog> createState() => _FinishDialogState();
}

class _FinishDialogState extends State<_FinishDialog> {
  late final date = TextEditingController(text: widget.today);
  final hours = TextEditingController();
  late String level = switch (widget.entry.target) {
    '100%' => '100%',
    'Credits' => 'Credits',
    _ => switch (widget.entry.type) {
      'Show' || 'Episode' || 'Movie' => 'Watched',
      'Book' || 'Comic' => 'Read',
      _ => 'Credits',
    },
  };
  String? verdict, dateError, hoursError;

  @override
  void dispose() {
    date.dispose();
    hours.dispose();
    super.dispose();
  }

  void _submit() {
    final d = date.text.trim(), h = hours.text.trim();
    setState(() {
      dateError = isMediaPartialDate(d)
          ? null
          : 'Use YYYY, YYYY-MM or YYYY-MM-DD.';
      hoursError = _MediaEditorState._validHours(h);
    });
    if (dateError != null || hoursError != null) return;
    Navigator.pop(
      context,
      _FinishResult(d, level, verdict, _MediaEditorState._minutes(h)),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    titlePadding: const EdgeInsets.fromLTRB(0, 24, 0, 0),
    contentPadding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
    title: EditorDialogGutter(child: Text('Finish ${widget.entry.title}')),
    scrollable: true,
    content: EditorDialogGutter(
      child: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('media-finish-date'),
              controller: date,
              decoration: InputDecoration(
                labelText: 'Finished',
                errorText: dateError,
              ),
            ),
            const SizedBox(height: 12),
            DropdownMenu<String>(
              key: const ValueKey('media-finish-level'),
              label: const Text('Level'),
              initialSelection: level,
              onSelected: (v) => setState(() => level = v ?? level),
              dropdownMenuEntries: [
                for (final l in mediaLevels)
                  if (l != 'unknown') DropdownMenuEntry(value: l, label: l),
              ],
            ),
            const SizedBox(height: 12),
            Text('Verdict', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final v in mediaVerdicts)
                  ChoiceChip(
                    key: ValueKey('media-verdict-$v'),
                    label: Text(v),
                    selected: verdict == v,
                    onSelected: (on) => setState(() => verdict = on ? v : null),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('media-finish-hours'),
              controller: hours,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Hours (optional)',
                errorText: hoursError,
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('media-finish-confirm'),
        onPressed: _submit,
        child: const Text('Finish'),
      ),
    ],
  );
}

class _PlaythroughDialog extends StatefulWidget {
  const _PlaythroughDialog({this.playthrough});
  final MediaPlaythrough? playthrough;
  @override
  State<_PlaythroughDialog> createState() => _PlaythroughDialogState();
}

class _PlaythroughDialogState extends State<_PlaythroughDialog> {
  late final p = widget.playthrough;
  late final started = TextEditingController(text: p?.started ?? '');
  late final finished = TextEditingController(text: p?.finished ?? '');
  late final hours = TextEditingController(
    text: p?.minutes == null ? '' : _MediaEditorState._hoursText(p!.minutes!),
  );
  late final platform = TextEditingController(text: p?.platform ?? '');
  late String level = p?.level ?? 'Credits';
  late String ended = p == null || p!.repaired
      ? (p == null ? 'finished' : 'unfinished')
      : p!.ended;
  late String? verdict = p?.verdict;
  String? startError, finishError, hoursError;

  @override
  void dispose() {
    for (final c in [started, finished, hours, platform]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final s = started.text.trim(), f = finished.text.trim();
    final h = hours.text.trim(), pf = platform.text.trim();
    setState(() {
      const shapes = 'Use YYYY, YYYY-MM or YYYY-MM-DD.';
      startError = s.isEmpty || isMediaPartialDate(s) ? null : shapes;
      finishError = f.isEmpty || isMediaPartialDate(f) ? null : shapes;
      hoursError = _MediaEditorState._validHours(h);
    });
    if (startError != null || finishError != null || hoursError != null) {
      return;
    }
    final next = <String, Object?>{
      'started': s.isEmpty ? null : s,
      'finished': ended == 'open' || f.isEmpty ? null : f,
      'level': level,
      'verdict': verdict,
      'ended': ended,
      'minutes': _MediaEditorState._minutes(h),
      'platform': pf.isEmpty ? null : pf,
    };
    final old = p;
    if (old != null) {
      final before = {
        'started': old.started,
        'finished': old.finished,
        'level': old.level,
        'verdict': old.verdict,
        'ended': old.repaired ? 'open' : old.ended,
        'minutes': old.minutes,
        'platform': old.platform,
      };
      next.removeWhere((k, v) => before[k] == v);
      if (next.isEmpty) {
        Navigator.pop(context);
        return;
      }
    }
    Navigator.pop(context, next);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    titlePadding: const EdgeInsets.fromLTRB(0, 24, 0, 0),
    contentPadding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
    title: EditorDialogGutter(
      child: Text(p == null ? 'Add playthrough' : 'Playthrough'),
    ),
    scrollable: true,
    content: EditorDialogGutter(
      child: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('media-play-started'),
              controller: started,
              decoration: InputDecoration(
                labelText: 'Started',
                hintText: 'YYYY-MM-DD',
                errorText: startError,
              ),
            ),
            const SizedBox(height: 12),
            DropdownMenu<String>(
              key: const ValueKey('media-play-ended'),
              label: const Text('Outcome'),
              initialSelection: ended,
              onSelected: (v) => setState(() => ended = v ?? ended),
              dropdownMenuEntries: const [
                DropdownMenuEntry(value: 'open', label: 'Playing'),
                DropdownMenuEntry(value: 'finished', label: 'Finished'),
                DropdownMenuEntry(value: 'dropped', label: 'Dropped'),
                DropdownMenuEntry(value: 'unfinished', label: 'Unfinished'),
              ],
            ),
            if (ended != 'open') ...[
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('media-play-finished'),
                controller: finished,
                decoration: InputDecoration(
                  labelText: 'Ended',
                  hintText: 'YYYY-MM-DD',
                  errorText: finishError,
                ),
              ),
            ],
            if (ended == 'finished') ...[
              const SizedBox(height: 12),
              DropdownMenu<String>(
                label: const Text('Level'),
                initialSelection: level,
                onSelected: (v) => setState(() => level = v ?? level),
                dropdownMenuEntries: [
                  for (final l in mediaLevels)
                    DropdownMenuEntry(
                      value: l,
                      label: l == 'unknown' ? 'Unknown' : l,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Text('Verdict', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final v in mediaVerdicts)
                  ChoiceChip(
                    label: Text(v),
                    selected: verdict == v,
                    onSelected: (on) => setState(() => verdict = on ? v : null),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: hours,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Hours',
                errorText: hoursError,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: platform,
              decoration: const InputDecoration(labelText: 'Platform'),
            ),
          ],
        ),
      ),
    ),
    actions: [
      if (p != null)
        TextButton(
          key: const ValueKey('media-play-delete'),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(context, {'deleted': true}),
          child: const Text('Delete'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('media-play-save'),
        onPressed: _submit,
        child: Text(p == null ? 'Add' : 'Save'),
      ),
    ],
  );
}

class _CopyDialog extends StatefulWidget {
  const _CopyDialog({required this.platforms});
  final List<String> platforms;
  @override
  State<_CopyDialog> createState() => _CopyDialogState();
}

class _CopyDialogState extends State<_CopyDialog> {
  final platform = TextEditingController();
  String format = 'digital';
  @override
  void dispose() {
    platform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    titlePadding: const EdgeInsets.fromLTRB(0, 24, 0, 0),
    contentPadding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
    title: const EditorDialogGutter(child: Text('Add copy')),
    scrollable: true,
    content: EditorDialogGutter(
      child: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Autocomplete<String>(
              optionsBuilder: (v) => widget.platforms.where(
                (p) => p.toLowerCase().contains(v.text.toLowerCase()),
              ),
              onSelected: (v) => setState(() => platform.text = v),
              fieldViewBuilder: (context, controller, focus, submit) {
                controller.addListener(() {
                  if (platform.text != controller.text) {
                    platform.text = controller.text;
                    setState(() {});
                  }
                });
                return TextField(
                  key: const ValueKey('media-copy-platform'),
                  controller: controller,
                  focusNode: focus,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Platform'),
                );
              },
            ),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'digital', label: Text('Digital')),
                ButtonSegment(value: 'physical', label: Text('Physical')),
              ],
              selected: {format},
              onSelectionChanged: (s) => setState(() => format = s.first),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('media-copy-confirm'),
        onPressed: platform.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, (
                platform: platform.text.trim(),
                format: format,
              )),
        child: const Text('Add'),
      ),
    ],
  );
}

class _ListPickerDialog extends StatefulWidget {
  const _ListPickerDialog({required this.lists});
  final List<MediaList> lists;
  @override
  State<_ListPickerDialog> createState() => _ListPickerDialogState();
}

class _ListPickerDialogState extends State<_ListPickerDialog> {
  final query = TextEditingController();
  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = query.text.trim().toLowerCase();
    final shown = [
      for (final l in widget.lists)
        if (q.isEmpty || l.name.toLowerCase().contains(q)) l,
    ];
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 480, maxHeight: size.height),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                key: const ValueKey('media-list-picker-search'),
                controller: query,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Add to list',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: shown.length,
                itemBuilder: (_, i) => ListTile(
                  key: ValueKey('media-list-pick-${shown[i].id}'),
                  title: Text(shown[i].name),
                  subtitle: Text(shown[i].kind),
                  onTap: () => Navigator.pop(context, shown[i]),
                ),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
