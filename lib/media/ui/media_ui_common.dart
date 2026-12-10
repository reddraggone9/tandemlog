import 'package:flutter/material.dart';

import '../media_changes.dart';
import '../media_state.dart';

/// Writes one action built from the freshly admitted state; [label] names it
/// for Undo. Same shape as the Media section's `MediaApply`.
typedef MediaWrite =
    Future<void> Function(
      String label,
      List<MediaChange> Function(MediaState) plan,
    );

/// Opens an entry's page; [section] scrolls to a part of it.
typedef MediaOpenEntry =
    void Function(String entryId, {MediaEntrySection? section});

/// Opens a list's page (optionally a run of it).
typedef MediaOpenList = void Function(String listId, {String? runId});

/// Parts of the entry page a link can open at.
enum MediaEntrySection { addons }

/// Resolves a cover `{provider, id}` to an image, or null while it isn't
/// cached (the page then shows the title's initial).
typedef MediaCoverImage = ImageProvider? Function(Map cover, {bool large});

/// The name shown for a value's source: the app's own sources by name, any
/// other source by its own record's name.
String mediaSourceName(MediaState state, String key) => switch (key) {
  'igdb' => 'IGDB',
  'tmdb' => 'TMDB',
  'import' => 'Imported',
  _ => state.sources[key]?.name ?? key,
};

/// The app's own sources (no "Synced from" card for them).
const mediaOwnSources = {'igdb', 'tmdb', 'import'};

/// `38½ h`, `576 h`, `45 min`.
String mediaHours(int minutes) {
  if (minutes < 60) return '$minutes min';
  final halves = (minutes / 30).round();
  final whole = halves ~/ 2;
  if (whole >= 100) return '${(minutes / 60).round()} h';
  return halves.isOdd ? '$whole½ h' : '$whole h';
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// A civil date of any precision for display: `2023`, `Jun 2023`,
/// `Jun 22, 2023`; the current year's days drop the year (`Dec 7`).
String mediaDate(String date, {String? today}) {
  if (date.length < 7) return date;
  final month = _months[int.parse(date.substring(5, 7)) - 1];
  final year = date.substring(0, 4);
  if (date.length < 10) return '$month $year';
  final day = int.parse(date.substring(8, 10));
  if (today != null && today.startsWith(year)) return '$month $day';
  return '$month $day, $year';
}

/// An ISO timestamp from a source record (`2026-12-07T11:33:00Z`) in local
/// time: `Dec 7, 11:33`; text that isn't a timestamp shows verbatim.
String mediaTimestamp(String value) {
  final t = DateTime.tryParse(value)?.toLocal();
  if (t == null) return value;
  final hh = t.hour.toString().padLeft(2, '0');
  final mm = t.minute.toString().padLeft(2, '0');
  return '${_months[t.month - 1]} ${t.day}, $hh:$mm';
}

/// First character of a name for badges and covers.
String mediaInitial(String text) {
  final t = text.trim();
  return t.isEmpty ? '?' : String.fromCharCode(t.runes.first).toUpperCase();
}

/// A cover thumbnail: the cached image, else the title's initial.
class MediaCover extends StatelessWidget {
  const MediaCover({
    super.key,
    required this.entry,
    this.coverImage,
    this.width = 36,
    this.large = false,
  });
  final MediaEntry entry;
  final MediaCoverImage? coverImage;
  final double width;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cover = entry.cover;
    final image = cover == null ? null : coverImage?.call(cover, large: large);
    final height = width * 4 / 3;
    return ClipRRect(
      borderRadius: BorderRadius.circular(width > 48 ? 6 : 3),
      child: SizedBox(
        width: width,
        height: height,
        child: image != null
            ? Image(image: image, fit: BoxFit.cover)
            : ColoredBox(
                color: scheme.surfaceContainerHighest,
                child: Center(
                  child: Text(
                    mediaInitial(entry.title),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: width * 0.45,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// A small outlined chip inside a line of text (the version pick `[DX]`).
class MediaInlineChip extends StatelessWidget {
  const MediaInlineChip(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall,
      ),
    );
  }
}

/// A person's progress badge on a shared list: initial and ✓ or `24/33`.
class MediaPersonMark extends StatelessWidget {
  const MediaPersonMark({
    super.key,
    required this.name,
    required this.index,
    required this.done,
    this.watched,
    this.episodes,
  });
  final String name;
  final int index;
  final bool done;
  final int? watched, episodes;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = [scheme.primaryContainer, scheme.tertiaryContainer];
    final onColors = [scheme.onPrimaryContainer, scheme.onTertiaryContainer];
    final label = done
        ? '$name: done'
        : '$name: $watched of $episodes episodes';
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: colors[index % 2],
            child: Text(
              mediaInitial(name),
              style: TextStyle(fontSize: 11, color: onColors[index % 2]),
            ),
          ),
          const SizedBox(width: 4),
          if (done)
            Icon(Icons.check, size: 18, color: scheme.primary)
          else
            Text(
              '$watched/$episodes',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

/// The first non-empty line of [text].
String mediaFirstLine(String text) => text
    .split('\n')
    .map((l) => l.trim())
    .firstWhere((l) => l.isNotEmpty, orElse: () => '');
