import 'media_state.dart';

/// What the Media section shows, as plain row models (design/media.md §8).
/// Pure: built from one published [MediaState] and the page's local choices,
/// so a 2,000-member list is walked once per change, not per frame.

enum MediaView { slots, lists, all }

sealed class MediaRow {
  const MediaRow();
}

/// One entry. [mark] is the List view's status mark (`Next` or a status);
/// [partOf] is shown on line 2 when the row is outside its part-of group.
class MediaEntryRow extends MediaRow {
  const MediaEntryRow(
    this.entry, {
    this.mark,
    this.showPartOf = true,
    this.nested = false,
  });
  final MediaEntry entry;
  final String? mark;
  final bool showPartOf, nested;
}

/// An empty slot: its suggestion, if any.
class MediaOpenSlotRow extends MediaRow {
  const MediaOpenSlotRow(this.slot);
  final MediaSlot slot;
}

/// One list in the Lists view.
class MediaListRow extends MediaRow {
  const MediaListRow(this.list);
  final MediaList list;
}

/// A run of consecutive list members with the same part-of.
class MediaPartGroupRow extends MediaRow {
  const MediaPartGroupRow(
    this.key,
    this.partOf,
    this.members,
    this.expanded,
    this.next,
  );
  final String key, partOf;
  final List<MediaEntry> members;
  final bool expanded;
  final MediaEntry? next;
  int get finished => members.where((e) => e.status == 'Finished').length;
}

/// The list's notes, opened on tap.
class MediaListNotesRow extends MediaRow {
  const MediaListNotesRow(this.list);
  final MediaList list;
}

/// Search's next action when no title matches exactly.
class MediaAddRow extends MediaRow {
  const MediaAddRow(this.title);
  final String title;
}

/// A group of rows under one heading (null: no heading). An open part-of
/// group is its own section whose [pinned] group row stays at the top while
/// its members scroll, so they always read as its contents.
class MediaSection {
  const MediaSection(this.heading, this.rows, {this.key, this.pinned});
  final String? heading;
  final List<MediaRow> rows;
  final String? key;
  final MediaPartGroupRow? pinned;
}

class MediaFilters {
  const MediaFilters({
    this.who = const {},
    this.types = const {},
    this.statuses = const {},
  });
  final Set<String> who, types, statuses;
  bool get active => who.isNotEmpty || types.isNotEmpty || statuses.isNotEmpty;
  bool matches(MediaEntry e) =>
      (who.isEmpty || e.who.any(who.contains)) &&
      (types.isEmpty || types.contains(e.type)) &&
      (statuses.isEmpty || statuses.contains(e.status));
  @override
  bool operator ==(Object other) =>
      other is MediaFilters &&
      _sameSet(who, other.who) &&
      _sameSet(types, other.types) &&
      _sameSet(statuses, other.statuses);
  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(who),
    Object.hashAllUnordered(types),
    Object.hashAllUnordered(statuses),
  );
}

bool _sameSet(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

/// The latest finish date of an entry's playthroughs, if any.
String? mediaFinishedOn(MediaEntry e) {
  String? latest;
  for (final p in e.playthroughs) {
    final f = p.finished;
    if (f != null && (latest == null || f.compareTo(latest) > 0)) latest = f;
  }
  return latest;
}

int _byTitle(MediaEntry a, MediaEntry b) {
  final c = a.title.toLowerCase().compareTo(b.title.toLowerCase());
  return c != 0 ? c : a.id.compareTo(b.id);
}

/// Entries grouped by status (All and search): In progress, Parked, Backlog
/// (oldest added first), Finished (newest finish first), Dropped.
List<MediaSection> mediaStatusSections(Iterable<MediaEntry> entries) {
  final by = <String, List<MediaEntry>>{};
  for (final e in entries) {
    (by[e.status] ??= []).add(e);
  }
  final sections = <MediaSection>[];
  for (final status in const [
    'In progress',
    'Parked',
    'Backlog',
    'Finished',
    'Dropped',
  ]) {
    final list = by[status];
    if (list == null || list.isEmpty) continue;
    switch (status) {
      case 'Backlog':
        list.sort((a, b) {
          if ((a.added == null) != (b.added == null)) {
            return a.added == null ? 1 : -1;
          }
          final c = (a.added ?? '').compareTo(b.added ?? '');
          return c != 0 ? c : _byTitle(a, b);
        });
      case 'Finished':
        final keys = {for (final e in list) e.id: mediaFinishedOn(e)};
        list.sort((a, b) {
          final fa = keys[a.id], fb = keys[b.id];
          if ((fa == null) != (fb == null)) return fa == null ? 1 : -1;
          final c = (fb ?? '').compareTo(fa ?? '');
          return c != 0 ? c : _byTitle(a, b);
        });
      default:
        list.sort(_byTitle);
    }
    sections.add(
      MediaSection('$status · ${list.length}', [
        for (final e in list) MediaEntryRow(e),
      ], key: status),
    );
  }
  return sections;
}

List<MediaSection> mediaSlotSections(MediaState state) => [
  for (final slot in state.slots)
    MediaSection(
      slot.name,
      slot.open
          ? [MediaOpenSlotRow(slot)]
          : [for (final e in slot.filling) MediaEntryRow(e)],
      key: 'slot:${slot.id}',
    ),
  if (state.otherInProgress.isNotEmpty)
    MediaSection('Other in progress', [
      for (final e in state.otherInProgress) MediaEntryRow(e),
    ], key: 'other'),
];

List<MediaSection> mediaListSections(MediaState state) => [
  MediaSection(null, [for (final l in state.lists) MediaListRow(l)]),
];

/// A list's members in order; runs of two or more consecutive members with
/// the same part-of collapse into one group row. The group holding the list's
/// Next starts open; [toggled] names groups the person opened or closed.
List<MediaSection> mediaMemberSections(
  MediaList list, {
  Set<String> toggled = const {},
}) {
  String mark(MediaEntry e) =>
      identical(e, list.next) || e.id == list.next?.id ? 'Next' : e.status;
  final sections = <MediaSection>[];
  var rows = <MediaRow>[
    if (list.notes.trim().isNotEmpty) MediaListNotesRow(list),
  ];
  void flush() {
    if (rows.isNotEmpty) {
      sections.add(MediaSection(null, rows, key: 'members${sections.length}'));
    }
    rows = <MediaRow>[];
  }

  final members = list.members;
  var i = 0;
  while (i < members.length) {
    final e = members[i].entry;
    final part = e.partOf;
    var j = i + 1;
    if (part != null) {
      while (j < members.length && members[j].entry.partOf == part) {
        j++;
      }
    }
    if (part != null && j - i >= 2) {
      final run = [for (var k = i; k < j; k++) members[k].entry];
      final key = '$part@$i';
      final next = run.any((m) => m.id == list.next?.id) ? list.next : null;
      final open = toggled.contains(key) != (next != null);
      final group = MediaPartGroupRow(key, part, run, open, next);
      if (open) {
        flush();
        sections.add(
          MediaSection(
            null,
            [
              for (final m in run)
                MediaEntryRow(
                  m,
                  mark: mark(m),
                  showPartOf: false,
                  nested: true,
                ),
            ],
            key: 'group:$key',
            pinned: group,
          ),
        );
      } else {
        rows.add(group);
      }
    } else {
      rows.add(MediaEntryRow(e, mark: mark(e)));
    }
    i = j;
  }
  flush();
  return [
    ...sections,
    if (list.excluded.isNotEmpty)
      MediaSection('Excluded', [
        for (final m in list.excluded) MediaEntryRow(m.entry),
      ], key: 'excluded'),
  ];
}

/// Search results (from any view) grouped by status, then `Add "query"`
/// when no title matches exactly.
List<MediaSection> mediaSearchSections(
  MediaState state,
  String query, {
  MediaFilters filters = const MediaFilters(),
}) {
  final q = query.trim();
  final found = state.search(q).where(filters.matches).toList();
  final sections = mediaStatusSections(found);
  final lower = q.toLowerCase();
  if (q.isNotEmpty &&
      !state.visible.any((e) => e.title.toLowerCase() == lower)) {
    sections.add(MediaSection(null, [MediaAddRow(q)], key: 'add'));
  }
  return sections;
}

List<MediaSection> mediaAllSections(
  MediaState state, {
  MediaFilters filters = const MediaFilters(),
}) => mediaStatusSections(state.visible.where(filters.matches));

/// Line 2 of an entry row: only values that exist.
String mediaDetailLine(MediaEntry e, {bool showPartOf = true}) {
  final parts = <String>[
    if (showPartOf && (e.partOf?.isNotEmpty ?? false)) e.partOf!,
    if (e.released != null) e.released!.substring(0, 4),
    if (e.owned.isNotEmpty) {for (final o in e.owned) o.platform}.join(', '),
    if (e.hltbMainMinutes != null || e.hltb100Minutes != null)
      'HLTB ${[if (e.hltbMainMinutes != null) mediaHours(e.hltbMainMinutes!), if (e.hltb100Minutes != null) mediaHours(e.hltb100Minutes!)].join(' / ')}',
    if (e.opencritic != null) 'OC ${e.opencritic}',
    // Credits is the usual target; only the exception is worth a row's room.
    if (e.target == '100%') 'Target 100%',
  ];
  return parts.join(' · ');
}

/// Whole hours for times of an hour or more, minutes below.
String mediaHours(int minutes) =>
    minutes < 60 ? '$minutes min' : '${(minutes / 60).round()} h';

/// `2023-02 → 2023-04 · 100% · 31 h · Loved it · Switch`.
String mediaPlaythroughLine(MediaPlaythrough p) {
  final open = p.ended == 'open';
  final dates = p.started == null && p.finished == null && !open
      ? null
      : '${p.started ?? '?'} → ${open ? 'now' : p.finished ?? '?'}';
  final outcome = switch (p.ended) {
    'finished' => p.level == 'unknown' ? 'Finished' : p.level,
    'dropped' => 'Dropped',
    'unfinished' => 'Unfinished',
    _ => null,
  };
  return [
    ?dates,
    ?outcome,
    if (p.minutes != null) mediaHours(p.minutes!),
    ?p.verdict,
    ?p.platform,
  ].join(' · ');
}
