import '../../presentation/free_text_autocomplete.dart';
import '../../presentation/tag_input.dart';
import '../../presentation/tracking_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../media_record.dart';
import '../media_state.dart';
import '../search_text.dart';
import 'media_platform_picker.dart';
import 'media_ui_common.dart';

// Editors for what a person can change on an entry's page (design/media.md
// §12 "Editing in the app"): a playthrough, the entry's own fields, an owned
// copy, one value of the manual layer. Each returns only what changed; the
// page turns that into one action (one Undo).

/// A date of any precision the format allows (`2015`, `2015-06`,
/// `2015-06-21`), typed or picked; empty is "no date".
class MediaDateField extends StatelessWidget {
  const MediaDateField({
    super.key,
    required this.controller,
    required this.label,
    required this.today,
    this.partial = true,
    this.onChanged,
    this.helper,
    this.rangeError,
  });
  final TextEditingController controller;
  final String label, today;

  /// A line under the field (what the date is checked against).
  final String? helper;

  /// Why a well-formed date can't be saved (shown when the format is fine).
  final String? rangeError;

  /// Year or month alone allowed (playthrough dates, Released).
  final bool partial;
  final VoidCallback? onChanged;

  /// Null when valid (or empty); else the error beside the field.
  static String? error(String text, {bool partial = true}) {
    final t = text.trim();
    if (t.isEmpty) return null;
    final ok = partial ? isMediaPartialDate(t) : isMediaCivilDate(t);
    return ok ? null : (partial ? 'YYYY, YYYY-MM or YYYY-MM-DD' : 'YYYY-MM-DD');
  }

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.parse(today);
    final t = controller.text.trim();
    final initial = isMediaCivilDate(t) ? DateTime.parse(t) : now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(1970),
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (picked == null) return;
    controller.text = mediaCivilDate(picked);
    onChanged?.call();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    keyboardType: TextInputType.datetime,
    onChanged: (_) => onChanged?.call(),
    decoration: InputDecoration(
      labelText: label,
      hintText: 'YYYY-MM-DD',
      helperText: helper,
      helperMaxLines: 6,
      errorMaxLines: 6,
      errorText: error(controller.text, partial: partial) ?? rangeError,
      suffixIcon: IconButton(
        tooltip: 'Pick a date',
        icon: const Icon(Icons.event, size: 20),
        onPressed: () => _pick(context),
      ),
    ),
  );
}

/// One line of a picker, ellipsized at narrow widths (ux-principles 16).
Widget _one(String text) =>
    Text(text, maxLines: 1, overflow: TextOverflow.ellipsis);

/// `2026-12-12`.
String mediaCivilDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Hours as typed (`12`, `12.5`, `12,5`) to whole minutes; null when empty
/// or not a number.
int? mediaParseHours(String text) {
  final t = text.trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  final h = double.tryParse(t);
  if (h == null || h < 0 || h > 100000) return null;
  return (h * 60).round();
}

/// Minutes as an editable hours value: `12`, `12.5`, `0.25`.
String mediaHoursText(int? minutes) {
  if (minutes == null) return '';
  final h = minutes / 60;
  if (h == h.roundToDouble()) return h.round().toString();
  return h.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
}

/// The plain label of a playthrough state.
String mediaStateLabel(String state) => switch (state) {
  'planned' => 'Next',
  'inProgress' => 'In progress',
  'ongoing' => 'Ongoing',
  'finished' => 'Finished',
  'dropped' => 'Dropped',
  _ => state,
};

/// One of the viewing person's slots as a picker shows it (its label names
/// the series a Series slot follows).
typedef MediaSlotChoice = ({String id, String label});

/// Checks an edited playthrough: state, who, watchers, outside company.
typedef MediaPlaythroughClash =
    String? Function(
      String state,
      List<String> who,
      List<String> watchers,
      String? withText,
    );

/// Edits one playthrough: state, who plays and watches, outside company,
/// dates, platform, goal, level, verdict, hours, slots; or deletes it.
/// Pops the changed fields with `id` (or `{id, deleted: true}`), null on
/// Cancel.
class MediaPlaythroughDialog extends StatefulWidget {
  const MediaPlaythroughDialog({
    super.key,
    required this.title,
    required this.playthrough,
    required this.people,
    required this.slots,
    required this.today,
    this.subtitle,
    this.clash,
    this.suggestedPlatform,
    this.platforms = const MediaPlatformOptions(),
    this.watch = false,
    this.plansDay = false,
    this.notesLabel,
  });
  final String title;

  /// A show or season: a planned viewing has the day it was planned instead of
  /// a start ([MediaPlaythrough.plannedOn]).
  final bool plansDay;

  /// Names the playthrough's notes field (`Playthrough notes`), whose new text
  /// is popped as `notes`; null leaves the field out.
  final String? notesLabel;

  /// A film or show: watched, not played. What only games have (platform,
  /// goal, hours) shows just where the viewing already has a value.
  final bool watch;

  /// What the Platform chooser offers besides IGDB's list.
  final MediaPlatformOptions platforms;

  /// Which run: its company ("I play, Dana watches"), under the title.
  final String? subtitle;
  final MediaPlaythrough playthrough;

  /// The platform there is no choice about, and why: shown dimmed while none
  /// is picked, and not saved by it (design/media.md §13 "The only
  /// platform").
  final (MediaPlatformChoice, String)? suggestedPlatform;

  /// Why the edited playthrough can't be saved as it stands (a run of the
  /// same company already going), or null.
  final MediaPlaythroughClash? clash;

  /// Household people by ID.
  final Map<String, String> people;
  final List<MediaSlotChoice> slots;
  final String today;

  @override
  State<MediaPlaythroughDialog> createState() => _MediaPlaythroughDialogState();
}

class _MediaPlaythroughDialogState extends State<MediaPlaythroughDialog> {
  MediaPlaythrough get p => widget.playthrough;
  late String _state = p.state;
  late final Set<String> _who = {...p.who};
  late final Set<String> _watchers = {...p.watchers};
  late final Set<String> _slots = {...p.slots};
  late String _level = p.level;
  late String? _verdict = p.verdict;
  late final _with = TextEditingController(text: p.withText ?? '');
  late final _goal = TextEditingController(text: p.goal ?? '');
  late MediaPlatformChoice _platform = MediaPlatformChoice(
    p.platform,
    p.platformIgdb,
  );
  late final _platformReason = TextEditingController(
    text: p.platformReason ?? '',
  );
  late final _started = TextEditingController(text: _day ?? '');
  late final _finished = TextEditingController(text: p.finished ?? '');
  late final _hours = TextEditingController(text: mediaHoursText(p.minutes));
  late final _notes = TextEditingController(text: p.notes);

  String? get _notesError => _notes.text.trimRight().length > maximumMediaNote
      ? 'At most 20,000 characters'
      : null;

  @override
  void dispose() {
    for (final c in [
      _notes,
      _with,
      _goal,
      _platformReason,
      _started,
      _finished,
      _hours,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _ended => _state == 'finished' || _state == 'dropped';

  /// The day stored with it: its start, a plan's the day it was planned.
  String? get _day => p.started ?? p.plannedOn;

  /// The day of planning is no start, nor the other way round: the field is
  /// empty for the other one until the state is as it was.
  void _changeState(String to) {
    bool plan(String state) => widget.plansDay && state == 'planned';
    if (plan(to) != plan(_state)) {
      _started.text = plan(to) == plan(p.state) ? _day ?? '' : '';
    }
    _state = to;
  }

  String? get _hoursError =>
      _hours.text.trim().isNotEmpty && mediaParseHours(_hours.text) == null
      ? 'A number of hours'
      : null;

  String? get _clash => widget.clash?.call(
    _state,
    [..._who]..sort(),
    [..._watchers]..sort(),
    _text(_with),
  );

  bool get _valid =>
      _clash == null &&
      _who.isNotEmpty &&
      _hoursError == null &&
      _notesError == null &&
      MediaDateField.error(_started.text) == null &&
      (!_ended || MediaDateField.error(_finished.text) == null);

  String? _text(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  Map<String, Object?> _changes() {
    List<String> sorted(Set<String> s) => [...s]..sort();
    bool same(List<String> a, Iterable<String> b) {
      final bs = [...b]..sort();
      return a.length == bs.length &&
          [for (var i = 0; i < a.length; i++) a[i] == bs[i]].every((x) => x);
    }

    // Still going: the day it had finished before new episodes came stays.
    final finished = _ended
        ? _text(_finished)
        : p.cameBack && _state == p.state
        ? p.finished
        : null;
    final next = <String, Object?>{
      'state': _state,
      'who': sorted(_who),
      'watchers': sorted(_watchers),
      'with': _text(_with),
      'goal': _text(_goal),
      'platform': _platform.name,
      // The pair is written together (design/media.md §2).
      'platformIgdb': _platform.igdb,
      // No reason without a platform: clearing the platform clears it.
      'platformReason': _platform.isNone ? null : _text(_platformReason),
      'started': _text(_started),
      'finished': finished,
      // A film or show finished here was watched: there is no other level.
      'level':
          widget.watch &&
              _state == 'finished' &&
              p.state != 'finished' &&
              _level == 'unknown'
          ? 'Watched'
          : _level,
      'verdict': _ended ? _verdict : p.verdict,
      'minutes': mediaParseHours(_hours.text),
      'slots': sorted(_slots),
    };
    final before = <String, Object?>{
      'state': p.state,
      'who': p.who,
      'watchers': p.watchers,
      'with': p.withText,
      'goal': p.goal,
      'platform': p.platform,
      'platformIgdb': p.platformIgdb,
      'platformReason': p.platformReason,
      'started': _day,
      'finished': p.finished,
      'level': p.level,
      'verdict': p.verdict,
      'minutes': p.minutes,
      'slots': p.slots,
    };
    final out = {
      'id': p.id,
      for (final x in next.entries)
        if (x.value is List
            ? !same(x.value as List<String>, before[x.key] as Iterable<String>)
            : x.value != before[x.key])
          x.key: x.value,
    };
    // Platform and its id go together; a typed one carries no id key.
    if (out.containsKey('platform') || out.containsKey('platformIgdb')) {
      out['platform'] = _platform.name;
      out.remove('platformIgdb');
      if (_platform.igdb != null) out['platformIgdb'] = _platform.igdb;
    }
    final notes = _notes.text.trimRight();
    if (widget.notesLabel != null && notes != p.notes) out['notes'] = notes;
    return out;
  }

  /// Who a film or show is watched with: one group. Someone recorded as
  /// watching beside a player stays so unless the group changes.
  Widget _viewers() => _chips(
    'Watched by',
    (person) => _who.contains(person) || _watchers.contains(person),
    (person, on) {
      if (on) {
        _who.add(person);
      } else {
        _who.remove(person);
        _watchers.remove(person);
        if (_who.isEmpty) {
          _who.addAll(_watchers);
          _watchers.clear();
        }
      }
    },
  );

  Widget _people(String label, Set<String> chosen, Set<String> other) =>
      _chips(label, chosen.contains, (person, on) {
        if (on) {
          chosen.add(person);
          other.remove(person);
        } else {
          chosen.remove(person);
        }
      });

  Widget _chips(
    String label,
    bool Function(String person) chosen,
    void Function(String person, bool on) choose,
  ) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        Wrap(
          spacing: 8,
          children: [
            for (final x in widget.people.entries)
              FilterChip(
                key: ValueKey('media-pt-${label.toLowerCase()}-${x.key}'),
                label: Text(x.value),
                selected: chosen(x.key),
                onSelected: (on) => setState(() => choose(x.key, on)),
              ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    void changed() => setState(() {});
    return AlertDialog(
      key: const ValueKey('media-playthrough-dialog'),
      title: MediaDialogTitle(widget.title, subtitle: widget.subtitle),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              key: const ValueKey('media-pt-state'),
              initialValue: _state,
              decoration: InputDecoration(
                labelText: 'State',
                errorText: _clash,
                errorMaxLines: 2,
              ),
              items: [
                for (final s in mediaStates)
                  if (!widget.watch || s != 'ongoing' || p.state == s)
                    DropdownMenuItem(value: s, child: _one(mediaStateLabel(s))),
              ],
              onChanged: (v) => setState(() => _changeState(v ?? _state)),
            ),
            if (widget.watch)
              _viewers()
            else ...[
              _people('Plays', _who, _watchers),
              _people('Watches', _watchers, _who),
            ],
            TextField(
              key: const ValueKey('media-pt-with'),
              controller: _with,
              onChanged: (_) => changed(),
              // Household company is Plays/Watches above; this is everyone
              // else ("With" on the page means the household company).
              decoration: const InputDecoration(
                labelText: 'Also with',
                helperText: 'People outside the household',
                helperMaxLines: 2,
              ),
            ),
            if (!widget.watch || p.platform != null)
              MediaPlatformField(
                key: const ValueKey('media-pt-platform'),
                value: _platform,
                title: widget.title,
                options: widget.platforms,
                onChanged: (v) => setState(() => _platform = v),
                // A past playthrough shows only what was recorded.
                suggested: _ended ? null : widget.suggestedPlatform?.$1,
                helperText:
                    !_ended &&
                        _platform.isNone &&
                        widget.suggestedPlatform != null
                    ? widget.suggestedPlatform!.$2
                    : _state == 'planned'
                    ? 'The one you mean to use'
                    : null,
              ),
            // Why this platform: the reason for a choice that may change
            // (the PC port lacks the DLC), kept with the run it explains.
            // Only beside a platform (no reason without one).
            if (!_platform.isNone)
              TextField(
                key: const ValueKey('media-pt-platform-reason'),
                controller: _platformReason,
                minLines: 1,
                maxLines: 4,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(maximumMediaPlatformReason),
                ],
                decoration: const InputDecoration(
                  labelText: 'Why this platform',
                  hintText: 'e.g. the PC port is missing the DLC',
                ),
              ),
            if (!widget.watch || p.goal != null)
              TextField(
                key: const ValueKey('media-pt-goal'),
                controller: _goal,
                decoration: InputDecoration(
                  labelText: 'Goal',
                  hintText: widget.watch ? null : 'Credits, 100% or your own',
                ),
              ),
            MediaDateField(
              key: const ValueKey('media-pt-started'),
              controller: _started,
              label: widget.plansDay && _state == 'planned'
                  ? 'Planned'
                  : 'Started',
              today: widget.today,
              onChanged: changed,
            ),
            if (_ended) ...[
              MediaDateField(
                key: const ValueKey('media-pt-finished'),
                controller: _finished,
                label: _state == 'dropped' ? 'Dropped' : 'Finished',
                today: widget.today,
                onChanged: changed,
              ),
              if (!widget.watch ||
                  !const {'Watched', 'unknown'}.contains(p.level))
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  key: const ValueKey('media-pt-level'),
                  initialValue: _level,
                  decoration: const InputDecoration(labelText: 'Level'),
                  items: [
                    for (final l in mediaLevels)
                      DropdownMenuItem(
                        value: l,
                        child: _one(l == 'unknown' ? 'Unknown' : l),
                      ),
                  ],
                  onChanged: (v) => setState(() => _level = v ?? _level),
                ),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: const ValueKey('media-pt-verdict'),
                initialValue: _verdict ?? '',
                decoration: const InputDecoration(labelText: 'Verdict'),
                items: [
                  DropdownMenuItem(value: '', child: _one('No verdict')),
                  for (final v in mediaVerdicts)
                    DropdownMenuItem(value: v, child: _one(v)),
                ],
                onChanged: (v) =>
                    setState(() => _verdict = (v ?? '').isEmpty ? null : v),
              ),
            ],
            if (!widget.watch || p.minutes != null)
              TextField(
                key: const ValueKey('media-pt-hours'),
                controller: _hours,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => changed(),
                decoration: InputDecoration(
                  labelText: 'Hours',
                  errorText: _hoursError,
                ),
              ),
            if (widget.notesLabel != null)
              TextField(
                key: const ValueKey('media-pt-notes'),
                controller: _notes,
                minLines: 1,
                maxLines: 6,
                keyboardType: TextInputType.multiline,
                inputFormatters: const [TrackingLinkFormatter()],
                onChanged: (_) => changed(),
                decoration: InputDecoration(
                  labelText: widget.notesLabel,
                  errorText: _notesError,
                ),
              ),
            if (widget.slots.isNotEmpty)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Slot', style: Theme.of(context).textTheme.labelLarge),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final s in widget.slots)
                          FilterChip(
                            key: ValueKey('media-pt-slot-${s.id}'),
                            label: Text(s.label),
                            selected: _slots.contains(s.id),
                            onSelected: (on) => setState(
                              () => on ? _slots.add(s.id) : _slots.remove(s.id),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        MediaDialogActions(
          start: mediaButton(
            'Delete',
            () => Navigator.pop(context, {'id': p.id, 'deleted': true}),
            key: const ValueKey('media-pt-delete'),
            danger: true,
          ),
          end: [
            mediaButton('Cancel', () => Navigator.pop(context)),
            mediaButton(
              'Save',
              _valid ? () => Navigator.pop(context, _changes()) : null,
              key: const ValueKey('media-pt-save'),
              filled: true,
            ),
          ],
        ),
      ],
    );
  }
}

/// The entry's own fields and its release date (a person's value over the
/// catalogue's). Pops `{values, manual, useAuto}` with only what changed, or
/// `{delete: true}`; null on Cancel.
class MediaEntryEditDialog extends StatefulWidget {
  const MediaEntryEditDialog({
    super.key,
    required this.entry,
    required this.today,
    this.remakeOf,
  });
  final MediaEntry entry;
  final String today;

  /// The game this one remakes (its title, or null when it isn't in the
  /// library), when the catalogue says it is a remake: offers "Counts for".
  final String? remakeOf;
  @override
  State<MediaEntryEditDialog> createState() => _MediaEntryEditDialogState();
}

class _MediaEntryEditDialogState extends State<MediaEntryEditDialog> {
  MediaEntry get e => widget.entry;
  late final _title = TextEditingController(text: e.title);
  late final _partOf = TextEditingController(text: e.partOf ?? '');
  late final _released = TextEditingController(text: e.released ?? '');
  late String _type = e.type;
  late bool _countsFor = e.countsFor;

  @override
  void dispose() {
    _title.dispose();
    _partOf.dispose();
    _released.dispose();
    super.dispose();
  }

  bool get _valid =>
      _title.text.trim().isNotEmpty &&
      _title.text.trim().length <= maximumMediaTitle &&
      MediaDateField.error(_released.text) == null;

  Map<String, Object?> _result() {
    final title = _title.text.trim();
    final partOf = _partOf.text.trim().isEmpty ? null : _partOf.text.trim();
    final released = _released.text.trim().isEmpty
        ? null
        : _released.text.trim();
    final values = <String, Object?>{
      if (title != e.title) 'title': title,
      if (_type != e.type) 'type': _type,
      if (partOf != e.partOf) 'partOf': partOf,
    };
    final manual = <String, Object?>{};
    final useAuto = <String>[];
    if (released != e.released) {
      // Emptying a date the catalogue gave goes back to the catalogue's.
      if (released == null && e.isManual('released')) {
        useAuto.add('released');
      } else {
        manual['released'] = released;
      }
    }
    // Off removes the person's choice (as `media edit --no-counts-for`).
    if (_countsFor != e.countsFor) {
      _countsFor ? manual['countsFor'] = true : useAuto.add('countsFor');
    }
    return {'values': values, 'manual': manual, 'useAuto': useAuto};
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('media-entry-edit-dialog'),
    title: MediaDialogTitle(e.title),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          TextField(
            key: const ValueKey('media-entry-edit-title'),
            controller: _title,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Title'),
            onChanged: (_) => setState(() {}),
          ),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const ValueKey('media-entry-edit-type'),
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'Type'),
            items: [
              for (final t in mediaTypes)
                DropdownMenuItem(value: t, child: Text(t)),
            ],
            onChanged: (v) => setState(() => _type = v ?? _type),
          ),
          MediaDateField(
            key: const ValueKey('media-entry-edit-released'),
            controller: _released,
            label: 'Released',
            today: widget.today,
            onChanged: () => setState(() {}),
          ),
          TextField(
            key: const ValueKey('media-entry-edit-part-of'),
            controller: _partOf,
            decoration: const InputDecoration(
              labelText: 'Part of',
              helperText: 'Lists group it with others that say the same',
              helperMaxLines: 2,
            ),
          ),
          if (e.remakeOf != null)
            SwitchListTile(
              key: const ValueKey('media-entry-edit-counts-for'),
              contentPadding: EdgeInsets.zero,
              value: _countsFor,
              title: Text(
                'Finishing it counts for ${widget.remakeOf ?? 'the original'}',
              ),
              onChanged: (v) => setState(() => _countsFor = v),
            ),
        ],
      ),
    ),
    actions: [
      MediaDialogActions(
        start: mediaButton(
          'Delete',
          () => Navigator.pop(context, {'delete': true}),
          key: const ValueKey('media-entry-delete'),
          danger: true,
        ),
        end: [
          mediaButton('Cancel', () => Navigator.pop(context)),
          mediaButton(
            'Save',
            _valid ? () => Navigator.pop(context, _result()) : null,
            key: const ValueKey('media-entry-edit-save'),
            filled: true,
          ),
        ],
      ),
    ],
  );
}

/// An owned copy: platform, physical/digital, store, whose. Pops the changed
/// fields with `id` (all fields for a new copy), `{id, deleted: true}`, or
/// null. With [addons] it also asks which add-on of [title] the new copy is
/// of, and pops its name as `addon`.
class MediaOwnedDialog extends StatefulWidget {
  const MediaOwnedDialog({
    super.key,
    required this.title,
    required this.id,
    this.owned,
    this.platform = const MediaPlatformChoice.none(),
    this.addons,
    this.platforms = const MediaPlatformOptions(),
    this.people = const {},
    this.me,
  });
  final String title, id;

  /// Household people by ID, for Owner (shown with two or more).
  final Map<String, String> people;

  /// The person this device opens as: listed first, and a new copy's owner.
  final String? me;

  /// What the Platform chooser offers besides IGDB's list.
  final MediaPlatformOptions platforms;

  /// Null for a new copy.
  final MediaOwned? owned;

  /// A new copy's platform to start from.
  final MediaPlatformChoice platform;

  /// Names to suggest for the add-on; null when the copy is of [title].
  final List<String>? addons;
  @override
  State<MediaOwnedDialog> createState() => _MediaOwnedDialogState();
}

class _MediaOwnedDialogState extends State<MediaOwnedDialog> {
  late MediaPlatformChoice _platform = widget.owned == null
      ? widget.platform
      : MediaPlatformChoice(widget.owned!.platform, widget.owned!.platformIgdb);
  final _addon = TextEditingController();
  bool get _addonValid {
    final name = _addon.text.trim();
    return widget.addons == null ||
        name.isNotEmpty && name.length <= maximumMediaTitle;
  }

  late final _via = TextEditingController(text: widget.owned?.via ?? '');
  late String _format = widget.owned?.format ?? 'digital';

  /// Whose copy: a person ID, or '' for Shared (the household's).
  late String _owner = widget.owned == null
      ? widget.me ?? ''
      : widget.owned!.person ?? '';

  /// Owner is offered when the household has someone to tell apart.
  bool get _askOwner => widget.people.length > 1;

  List<(String, String, String?)> get _ownerChoices => [
    for (final id in [
      ?widget.me,
      ...widget.people.keys.where((k) => k != widget.me),
    ])
      if (widget.people[id] case final name?) (id, name, null),
    ('', 'Shared', null),
  ];

  @override
  void dispose() {
    _addon.dispose();
    _via.dispose();
    super.dispose();
  }

  Map<String, Object?> _result() {
    final o = widget.owned;
    final via = _via.text.trim().isEmpty ? null : _via.text.trim();
    final changed =
        o == null ||
        _platform != MediaPlatformChoice(o.platform, o.platformIgdb) ||
        _platform.name != o.platform;
    return {
      'id': widget.id,
      if (widget.addons != null) 'addon': _addon.text.trim(),
      // Platform and its id go together (design/media.md §2).
      if (changed) 'platform': _platform.name,
      if (changed && _platform.igdb != null) 'platformIgdb': _platform.igdb,
      if (o == null || _format != o.format) 'format': _format,
      if (o == null || via != o.via) 'via': via,
      // Written only when set or changed (design/media.md §2).
      if (o == null ? _owner.isNotEmpty : _owner != (o.person ?? ''))
        'person': _owner.isEmpty ? null : _owner,
    };
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('media-owned-dialog'),
    // Four fields and the keyboard don't fit a phone: the fields scroll.
    scrollable: true,
    title: MediaDialogTitle(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (widget.addons case final names?)
          FreeTextAutocomplete(
            key: const ValueKey('media-owned-addon'),
            controller: _addon,
            label: 'Add-on',
            values: names,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            onSelected: (_) => setState(() {}),
          ),
        MediaPlatformField(
          key: const ValueKey('media-owned-platform'),
          value: _platform,
          title: widget.title,
          options: widget.platforms,
          onChanged: (v) => setState(() => _platform = v),
        ),
        DropdownButtonFormField<String>(
          isExpanded: true,
          key: const ValueKey('media-owned-format'),
          initialValue: _format,
          decoration: const InputDecoration(labelText: 'Format'),
          items: [
            for (final f in mediaOwnedFormats)
              DropdownMenuItem(
                value: f,
                child: Text(f[0].toUpperCase() + f.substring(1)),
              ),
          ],
          onChanged: (v) => setState(() => _format = v ?? _format),
        ),
        TextField(
          key: const ValueKey('media-owned-via'),
          controller: _via,
          decoration: const InputDecoration(labelText: 'Store'),
        ),
        if (_askOwner)
          MediaChoiceField<String>(
            key: const ValueKey('media-owned-owner'),
            keyPrefix: 'media-owned-owner',
            label: 'Owner',
            value: _owner,
            choices: _ownerChoices,
            onChanged: (v) => setState(() => _owner = v),
          ),
      ],
    ),
    actions: [
      MediaDialogActions(
        start: widget.owned == null
            ? null
            : mediaButton(
                'Delete',
                () =>
                    Navigator.pop(context, {'id': widget.id, 'deleted': true}),
                key: const ValueKey('media-owned-delete'),
                danger: true,
              ),
        end: [
          mediaButton('Cancel', () => Navigator.pop(context)),
          mediaButton(
            widget.owned == null ? 'Add' : 'Save',
            _platform.isNone || !_addonValid
                ? null
                : () => Navigator.pop(context, _result()),
            key: const ValueKey('media-owned-save'),
            filled: true,
          ),
        ],
      ),
    ],
  );
}

/// How a manual-layer value is typed.
enum MediaFieldKind { date, partialDate, hours, score, names }

/// The result of [MediaFieldDialog]: a value (null: empty), or "Use
/// automatic".
class MediaFieldEdit {
  const MediaFieldEdit(this.value) : useAuto = false;
  const MediaFieldEdit.useAuto() : value = null, useAuto = true;
  final Object? value;
  final bool useAuto;
}

/// One value of the entry's manual layer (Last played, Hours, HLTB main story,
/// Critic score, Developer…): a person's value over what sources report.
/// "Use automatic" removes it again.
class MediaFieldDialog extends StatefulWidget {
  const MediaFieldDialog({
    super.key,
    required this.label,
    required this.kind,
    required this.initial,
    required this.today,
    this.title,
    this.canUseAuto = false,
    this.floor,
    this.suggestions = const [],
  });
  final String label;

  /// [MediaFieldKind.names] only: names to offer as the person types (the
  /// values the library already has, most used first).
  final List<String> suggestions;

  /// Last played only: the latest date without the person's own one
  /// (`date`) and what says so, as the start of a sentence (`what`: "Steam
  /// shows", "A playthrough finished"). A person's date only counts when it
  /// is later, so an earlier one can't be saved (it would change nothing).
  final ({String date, String what})? floor;

  /// The thing the value belongs to (the entry's title); the field carries
  /// [label]. Without it the dialog is titled [label].
  final String? title;
  final MediaFieldKind kind;
  final Object? initial;
  final String today;

  /// The person's value is set and a source has one to go back to.
  final bool canUseAuto;
  @override
  State<MediaFieldDialog> createState() => _MediaFieldDialogState();
}

class _MediaFieldDialogState extends State<MediaFieldDialog> {
  late final _text = TextEditingController(
    text: switch (widget.initial) {
      null || List() => '',
      final int m when widget.kind == MediaFieldKind.hours => mediaHoursText(m),
      final v => '$v',
    },
  );

  /// [MediaFieldKind.names]: each value on its own, in order (rc.9: one
  /// comma-separated text split "Co., Ltd." in two). [_text] holds the
  /// name being typed; Save takes it too.
  late final Set<String> _names = {
    if (widget.initial case final List l)
      for (final n in l)
        if ('$n'.trim().isNotEmpty) '$n'.trim(),
  };

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _t => _text.text.trim();

  bool _addTyped() {
    if (_t.isEmpty) return true;
    setState(() {
      _names.add(_t);
      _text.clear();
    });
    return true;
  }

  /// A well-formed date before [MediaFieldDialog.floor]: saving it would
  /// leave Last played as it is.
  String? get _earlierThanFloor {
    final f = widget.floor;
    if (f == null || widget.kind != MediaFieldKind.date) return null;
    if (MediaDateField.error(_t, partial: false) != null || _t.isEmpty) {
      return null;
    }
    if (compareMediaDates(_t, f.date) >= 0) return null;
    return '${f.what} ${mediaDate(f.date, today: widget.today)}. '
        'An earlier date wouldn\'t change Last played.';
  }

  String? get _error {
    if (_t.isEmpty) return null;
    return switch (widget.kind) {
      MediaFieldKind.date =>
        MediaDateField.error(_t, partial: false) ?? _earlierThanFloor,
      MediaFieldKind.partialDate => MediaDateField.error(_t),
      MediaFieldKind.hours =>
        mediaParseHours(_t) == null ? 'A number of hours' : null,
      MediaFieldKind.score => switch (int.tryParse(_t)) {
        final n? when n >= 0 && n <= 100 => null,
        _ => '0 to 100',
      },
      MediaFieldKind.names => null,
    };
  }

  Object? get _value {
    if (widget.kind == MediaFieldKind.names) {
      final names = {..._names, if (_t.isNotEmpty) _t}.toList();
      return names.isEmpty ? null : names;
    }
    if (_t.isEmpty) return null;
    return switch (widget.kind) {
      MediaFieldKind.date || MediaFieldKind.partialDate => _t,
      MediaFieldKind.hours => mediaParseHours(_t),
      MediaFieldKind.score => int.parse(_t),
      MediaFieldKind.names => null, // above
    };
  }

  @override
  Widget build(BuildContext context) {
    final date =
        widget.kind == MediaFieldKind.date ||
        widget.kind == MediaFieldKind.partialDate;
    return AlertDialog(
      key: const ValueKey('media-field-dialog'),
      title: MediaDialogTitle(widget.title ?? widget.label),
      content: date
          ? MediaDateField(
              key: const ValueKey('media-field-value'),
              controller: _text,
              label: widget.label,
              today: widget.today,
              partial: widget.kind == MediaFieldKind.partialDate,
              onChanged: () => setState(() {}),
              helper: switch (widget.floor) {
                final f? when widget.kind == MediaFieldKind.date =>
                  '${f.what} ${mediaDate(f.date, today: widget.today)}. '
                      'Only a later date changes it.',
                _ => null,
              },
              rangeError: _earlierThanFloor,
            )
          : widget.kind == MediaFieldKind.names
          ? SizedBox(
              width: 400,
              child: TagInput(
                tags: widget.suggestions,
                selected: _names,
                queryController: _text,
                queryKey: const ValueKey('media-field-value'),
                label: widget.label,
                queryLabel: widget.label,
                chipContext: widget.label,
                valuePrefix: '',
                hint: 'Find or add',
                clearLabel: 'Clear ${widget.label}',
                expandLabel: 'Show suggestions',
                collapseLabel: 'Hide suggestions',
                emptyLabel: 'Type a name',
                noMatchesLabel: 'No matches',
                allowCreate: true,
                clearQueryOnSelection: true,
                sortSelected: false,
                enterPicksFirstMatch: false,
                createLabelFor: (q) => 'Add “$q”',
                onSubmitQuery: _addTyped,
                onChanged: (v) => setState(
                  () => _names
                    ..clear()
                    ..addAll(v),
                ),
                onDropdownChanged: (_) {},
              ),
            )
          : TextField(
              key: const ValueKey('media-field-value'),
              controller: _text,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: widget.label,
                suffixText: widget.kind == MediaFieldKind.score
                    ? '/ 100'
                    : null,
                errorText: _error,
              ),
            ),
      actions: [
        MediaDialogActions(
          start: widget.canUseAuto
              ? mediaButton(
                  'Use automatic',
                  () => Navigator.pop(context, const MediaFieldEdit.useAuto()),
                  key: const ValueKey('media-field-use-auto'),
                )
              : null,
          end: [
            mediaButton('Cancel', () => Navigator.pop(context)),
            mediaButton(
              'Save',
              _error == null
                  ? () => Navigator.pop(context, MediaFieldEdit(_value))
                  : null,
              key: const ValueKey('media-field-save'),
              filled: true,
            ),
          ],
        ),
      ],
    );
  }
}

/// What [MediaListDialog] pops: the list's name, kind, notes and owners
/// (sorted; two or more make it a shared list).
typedef MediaListValues = ({
  String name,
  String kind,
  String notes,
  List<String> owners,
});

/// A new or edited list: name, kind, notes, who shares it. Pops
/// [MediaListValues] or null.
class MediaListDialog extends StatefulWidget {
  const MediaListDialog({
    super.key,
    this.name,
    this.kind,
    this.notes = '',
    this.owners = const [],
    this.people = const {},
    this.me,
  });

  /// The person creating a new list: preselected under Shared by.
  final String? me;

  /// Null for a new list.
  final String? name, kind;
  final String notes;
  final List<String> owners;

  /// Household people by ID: chips for who shares the list (none when the
  /// household is one person).
  final Map<String, String> people;
  @override
  State<MediaListDialog> createState() => _MediaListDialogState();
}

class _MediaListDialogState extends State<MediaListDialog> {
  late final _name = TextEditingController(text: widget.name ?? '');
  late final _notes = TextEditingController(text: widget.notes);
  late String _kind = widget.kind ?? 'Other';
  late final Set<String> _owners = {
    ...widget.owners,
    if (widget.name == null && widget.me != null) widget.me!,
  };

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    super.dispose();
  }

  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _name.text.trim().length <= maximumMediaText &&
      _notes.text.length <= maximumMediaNote;

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('media-list-dialog'),
    title: MediaDialogTitle(widget.name ?? 'New list'),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          TextField(
            key: const ValueKey('media-list-name'),
            controller: _name,
            autofocus: widget.name == null,
            decoration: const InputDecoration(labelText: 'Name'),
            onChanged: (_) => setState(() {}),
          ),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const ValueKey('media-list-kind'),
            initialValue: _kind,
            decoration: const InputDecoration(labelText: 'Kind'),
            items: [
              for (final k in mediaListKinds)
                DropdownMenuItem(value: k, child: Text(k)),
            ],
            onChanged: (v) => setState(() => _kind = v ?? _kind),
          ),
          if (widget.people.length > 1)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Shared by',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                Text(
                  'Pick two or more to share it',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final x in widget.people.entries)
                      FilterChip(
                        key: ValueKey('media-list-owner-${x.key}'),
                        label: Text(x.value),
                        selected: _owners.contains(x.key),
                        onSelected: (on) => setState(
                          () => on ? _owners.add(x.key) : _owners.remove(x.key),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          TextField(
            key: const ValueKey('media-list-notes'),
            controller: _notes,
            minLines: 2,
            maxLines: 8,
            keyboardType: TextInputType.multiline,
            // Pasted links lose their tracking parameters (rc.8).
            inputFormatters: const [TrackingLinkFormatter()],
            decoration: const InputDecoration(labelText: 'Notes'),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    actions: [
      MediaDialogActions(
        end: [
          mediaButton('Cancel', () => Navigator.pop(context)),
          mediaButton(
            widget.name == null ? 'Create' : 'Save',
            _valid
                ? () => Navigator.pop(context, (
                    name: _name.text.trim(),
                    kind: _kind,
                    notes: _notes.text.trim(),
                    owners: [..._owners]..sort(),
                  ))
                : null,
            key: const ValueKey('media-list-save'),
            filled: true,
          ),
        ],
      ),
    ],
  );
}

/// A run's own settings: its goal and which of the list's games it takes
/// (all, or only the ones chosen); Delete ends the run (its queue row goes
/// too). Pops `{goal?, scope?}` with what changed, `{deleted: true}`, or
/// null on Cancel.
class MediaRunDialog extends StatefulWidget {
  const MediaRunDialog({
    super.key,
    required this.title,
    required this.goal,
    required this.scope,
    required this.today,
    this.since,
    this.leftOut = 0,
  });
  final String title;
  final String? goal;
  final String scope;

  /// The day the run counts from (rc.12, "start over"); null: every play.
  final String? since;
  final String today;

  /// How many of the list's games the run leaves out now: said under "The
  /// list's games" so it doesn't read as every game.
  final int leftOut;
  @override
  State<MediaRunDialog> createState() => _MediaRunDialogState();
}

class _MediaRunDialogState extends State<MediaRunDialog> {
  late final _goal = TextEditingController(text: widget.goal ?? '');
  late final _since = TextEditingController(text: widget.since ?? '');
  late String _scope = widget.scope;

  @override
  void dispose() {
    _goal.dispose();
    _since.dispose();
    super.dispose();
  }

  Map<String, Object?> _changes() {
    final goal = _goal.text.trim().isEmpty ? null : _goal.text.trim();
    final since = _since.text.trim().isEmpty ? null : _since.text.trim();
    return {
      if (goal != widget.goal) 'goal': goal,
      if (_scope != widget.scope) 'scope': _scope,
      if (since != widget.since) 'since': since,
    };
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('media-run-dialog'),
    title: MediaDialogTitle(widget.title),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          TextField(
            key: const ValueKey('media-run-goal'),
            controller: _goal,
            decoration: const InputDecoration(labelText: 'Goal'),
            onChanged: (_) => setState(() {}),
          ),
          MediaChoiceField<String>(
            key: const ValueKey('media-run-scope'),
            keyPrefix: 'media-run-scope',
            label: 'Games',
            value: _scope,
            choices: [
              for (final s in mediaRunScopes)
                s == 'all'
                    ? (
                        s,
                        "The list's games",
                        widget.leftOut == 0
                            ? 'Games added later join'
                            : 'Games added later join · '
                                  '${widget.leftOut} left out',
                      )
                    : (s, 'Only games I pick', 'Games added later stay out'),
            ],
            onChanged: (v) => setState(() => _scope = v),
          ),
          MediaDateField(
            key: const ValueKey('media-run-since'),
            controller: _since,
            label: 'Start over from',
            today: widget.today,
            partial: false,
            helper: 'Only what you finish or watch from this day on counts',
            onChanged: () => setState(() {}),
          ),
        ],
      ),
    ),
    actions: [
      MediaDialogActions(
        start: mediaButton(
          'Delete run',
          () => Navigator.pop(context, {'deleted': true}),
          key: const ValueKey('media-run-delete'),
          danger: true,
        ),
        end: [
          mediaButton('Cancel', () => Navigator.pop(context)),
          mediaButton(
            'Save',
            _goal.text.trim().length > maximumMediaText ||
                    MediaDateField.error(_since.text, partial: false) != null
                ? null
                : () => Navigator.pop(context, _changes()),
            key: const ValueKey('media-run-save'),
            filled: true,
          ),
        ],
      ),
    ],
  );
}

/// What [MediaSlotDialog] pops: the slot's name, how an empty one
/// suggests and the Series list it follows (rc.11), or `deleted`.
typedef MediaSlotValues = ({
  String name,
  String candidates,
  String? list,
  bool deleted,
});

/// A new or existing slot: name and what an open one suggests (the Next of
/// one series, or games planned for the slot); Delete for an existing one.
/// A series slot is saved only with its series, so an old one without asks
/// for it (request 2026-12-22). Pops [MediaSlotValues] or null.
class MediaSlotDialog extends StatefulWidget {
  const MediaSlotDialog({
    super.key,
    this.name,
    this.candidates,
    this.list,
    this.series = const [],
  });

  /// Null for a new slot.
  final String? name, candidates;

  /// The Series list the slot follows, if any.
  final String? list;

  /// Series lists to choose from: (id, name).
  final List<(String, String)> series;
  @override
  State<MediaSlotDialog> createState() => _MediaSlotDialogState();
}

class _MediaSlotDialogState extends State<MediaSlotDialog> {
  late final _name = TextEditingController(text: widget.name ?? '');

  /// `series` (follows [_list]) or `tags`.
  late String _choice = widget.candidates ?? 'tags';

  /// The series to follow; null too when the list it named is gone.
  late String? _list = _seriesName(widget.list) == null ? null : widget.list;

  String? _seriesName(String? id) => id == null
      ? null
      : widget.series.where((s) => s.$1 == id).firstOrNull?.$2;

  Future<void> _pickSeries() async {
    final id = await showDialog<String>(
      context: context,
      builder: (c) =>
          MediaPickDialog(title: 'Series to follow', items: widget.series),
    );
    if (id == null || !mounted) return;
    final before = _seriesName(_list)?.trim().toLowerCase();
    setState(() {
      _list = id;
      // No name yet, the old generic one, which says nothing once the slot
      // has its series, or the name of the series it followed until now.
      final name = _name.text.trim().toLowerCase();
      if (name.isEmpty || name == 'series' || name == before) {
        _name.text = _seriesName(id) ?? '';
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _name.text.trim().length <= maximumMediaText &&
      (_choice != 'series' || _list != null);

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('media-slot-dialog'),
    title: MediaDialogTitle(widget.name ?? 'New slot'),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          TextField(
            key: const ValueKey('media-slot-name'),
            controller: _name,
            autofocus: widget.name == null,
            decoration: const InputDecoration(labelText: 'Name'),
            onChanged: (_) => setState(() {}),
          ),
          MediaChoiceField<String>(
            key: const ValueKey('media-slot-candidates'),
            keyPrefix: 'media-slot-candidates-item',
            label: 'When empty, suggest',
            value: _choice,
            choices: [
              (
                'series',
                'Next game of a series',
                _seriesName(_list) ?? 'Choose a series…',
              ),
              ('tags', 'A game planned for this slot', null),
            ],
            // The series is that row's second line, always shown, so the
            // dialog never changes height under the finger (rc.11 review).
            subtitleTaps: {
              'series': () {
                setState(() => _choice = 'series');
                _pickSeries();
              },
            },
            onChanged: (v) {
              setState(() => _choice = v);
              if (v == 'series' && _list == null) _pickSeries();
            },
          ),
        ],
      ),
    ),
    actions: [
      MediaDialogActions(
        start: widget.name == null
            ? null
            : mediaButton(
                'Delete',
                () => Navigator.pop(context, (
                  name: widget.name!,
                  candidates: _choice,
                  list: _choice == 'series' ? _list : null,
                  deleted: true,
                )),
                key: const ValueKey('media-slot-delete'),
                danger: true,
              ),
        end: [
          mediaButton('Cancel', () => Navigator.pop(context)),
          mediaButton(
            widget.name == null ? 'Create' : 'Save',
            _valid
                ? () => Navigator.pop(context, (
                    name: _name.text.trim(),
                    candidates: _choice,
                    list: _choice == 'series' ? _list : null,
                    deleted: false,
                  ))
                : null,
            key: const ValueKey('media-slot-save'),
            filled: true,
          ),
        ],
      ),
    ],
  );
}

/// Picks one of [items] (`(id, label)`) with a search field; pops the id.
class MediaPickDialog extends StatefulWidget {
  const MediaPickDialog({super.key, required this.title, required this.items});
  final String title;
  final List<(String, String)> items;
  @override
  State<MediaPickDialog> createState() => _MediaPickDialogState();
}

class _MediaPickDialogState extends State<MediaPickDialog> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = searchText(_query.text.trim());
    final shown = [
      for (final i in widget.items)
        if (q.isEmpty || searchText(i.$2).contains(q)) i,
    ];
    return AlertDialog(
      key: const ValueKey('media-pick-dialog'),
      title: Text(widget.title),
      contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
      content: SizedBox(
        width: 420,
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TextField(
                key: const ValueKey('media-pick-search'),
                controller: _query,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? const Center(child: Text('No match'))
                  : ListView(
                      children: [
                        for (final (id, label) in shown)
                          ListTile(
                            // In line with the title and the search field.
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 24,
                            ),
                            key: ValueKey('media-pick-$id'),
                            title: Text(label),
                            onTap: () => Navigator.pop(context, id),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
