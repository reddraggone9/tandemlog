import 'package:flutter/material.dart';

import '../presentation/list_row_surface.dart';
import '../presentation/row_menu_keys.dart';
import 'media_catalog_access.dart';
import 'media_episode_guide.dart';
import 'media_platforms.dart';
import 'media_state.dart';
import 'member_titles.dart';
import 'ui/media_cover_images.dart';
import 'ui/media_note_markdown.dart';
import 'ui/media_menu.dart';

// Row text of the Media views (design/media.md §8 "Entry row"). Pure
// functions so tests check the exact wording.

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

/// `Jun 13` within [today]'s year, `Mar 2025` before; a month alone is
/// `Mar 2025` (`Mar` this year), a year alone is the year.
String mediaShortDate(String date, String today) {
  final parts = date.split('-');
  if (parts.length == 1) return date;
  final month = _months[int.parse(parts[1]) - 1];
  final thisYear = parts[0] == today.substring(0, 4);
  if (parts.length == 2) return thisYear ? month : '$month ${parts[0]}';
  final day = int.parse(parts[2]);
  return thisYear ? '$month $day' : '$month ${parts[0]}';
}

/// Hours to the half: `9½ h`, `25 h`, `½ h`.
String mediaHours(int minutes) {
  final halves = (minutes / 30).round();
  final whole = halves ~/ 2;
  final half = halves.isOdd;
  if (whole == 0) return half ? '½ h' : '0 h';
  return '$whole${half ? '½' : ''} h';
}

/// What a row shows of the notes: the first line of [run]'s own, else of the
/// entry's, as plain text (Markdown link labels, no list markers). With
/// [several] runs going, each a row, the entry's are named, or they would read
/// as this run's (UX review 2026-12-23).
String? mediaLatestNote(
  MediaEntry e, {
  MediaPlaythrough? run,
  bool several = false,
}) {
  final own = run == null ? null : mediaNotePlainLine(run.notes);
  if (own != null || e.notesText.isEmpty) return own;
  final line = mediaNotePlainLine(e.notesText);
  return several && line != null
      ? '${mediaEntryNotesName(e.type)}: $line'
      : line;
}

/// The two notes fields never share a name (request 2026-12-14, about a Notes
/// button under a run that wrote the game's: "that seems a little
/// confusing"): what belongs to a playthrough, and what to the entry.
String mediaRunNotesName(String type) =>
    mediaWatchType(type) ? 'Viewing notes' : 'Playthrough notes';
String mediaEntryNotesName(String type) => switch (type) {
  'Movie' => 'Film notes',
  'Other' => 'Notes',
  _ => '$type notes',
};

/// A row's goal, on a line of its own (design/media.md §8 "The goal"): a
/// long one pushed the facts out of line 2. Credits is every game's.
String? mediaGoalLine(String? goal) {
  final text = goal?.trim() ?? '';
  return text.isEmpty || text == 'Credits' ? null : 'Goal: $text';
}

String? _objectives(MediaEntry e) {
  final o = e.objectives;
  if (o == null || o.open <= 0) return null;
  return '${o.label}: ${o.open} objective${o.open == 1 ? '' : 's'} open';
}

List<String> _facts(MediaEntry e) => [
  if (e.hltbMainMinutes != null) 'HLTB ${mediaHours(e.hltbMainMinutes!)}',
  if (e.metacritic != null) 'MC ${e.metacritic}',
];

/// Line 2 of an In progress or Ongoing row: played · hours · objectives · slot
/// tags · HLTB · MC (only values that exist). A show starts with how many of
/// its [episodes] are watched (`5 of 12`). The played date leads because In
/// progress is ordered by it and the line is cut at the end on a phone; long
/// slot names (`Series: …`) come after it. [since] puts the run's start first
/// (set when the game has several runs going, so its rows differ). The played
/// date is [person]'s Last played for this run (MediaEntry.lastPlayedOf), the
/// date the row is ordered by.
String? mediaProgressLine(
  MediaEntry e,
  MediaPlaythrough p, {
  required String person,
  required String today,
  List<String> slotNames = const [],
  bool since = false,
  ({int watched, int total})? episodes,
}) {
  final parts = [
    if (episodes != null) '${episodes.watched} of ${episodes.total}',
    // A game with several runs going: say which run this row is.
    if (since && p.started != null)
      'since ${mediaShortDate(p.started!, today)}',
    if (e.lastPlayedOf(person, run: p) case final played?)
      '${mediaWatchType(e.type) ? 'watched' : 'played'} '
          '${mediaShortDate(played.date, today)}',
    if (e.playMinutes != null && e.playMinutes! > 0) mediaHours(e.playMinutes!),
    ?_objectives(e),
    ...slotNames,
    ..._facts(e),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// What comes next of a show with [seasons] whose episodes [seen] (`s1e3`) were
/// watched: `Season 3` before its first episode (with the date while it isn't
/// out), else `S3E5`. The first one not watched, as on the show's page. Null:
/// nothing left, or the seasons aren't known. [from]: where they started
/// watching it again.
String? mediaNextUp(
  Set<String> seen,
  List<MediaGuideSeason> seasons,
  String today, {
  ({int season, int episode})? from,
}) {
  final regular = [
    for (final s in seasons)
      if (s.number > 0 && s.number >= (from?.season ?? 0)) s,
  ]..sort((a, b) => a.number.compareTo(b.number));
  for (final s in regular) {
    final n = [
      for (var i = 1; i <= s.episodes; i++)
        if (!seen.contains('s${s.number}e$i') &&
            (s.number != from?.season || i >= from!.episode))
          i,
    ].firstOrNull;
    if (n == null) continue;
    if (seen.any((x) => x.startsWith('s${s.number}e'))) {
      return 'S${s.number}E$n';
    }
    final out = s.released;
    return 'Season ${s.number}'
        '${mediaReleased(out, today) ? '' : ' (${mediaShortDate(out!, today)})'}';
  }
  return null;
}

/// Line 2 of a Backlog entry row: year · `on PS3` (the platform it's meant to
/// be played on, else the [only] one it came out on) · HLTB · MC. A show watched
/// partway starts with how far it got ([seen]): `24 of 36 · next: Season 3`.
String? mediaBacklogLine(
  MediaEntry e, {
  required String person,
  MediaOnlyPlatform? only,
  ({int watched, int total, String? next})? seen,
}) {
  final released = e.released;
  final platform = e.plannedOf(person)?.platformLabel?.trim() ?? only?.label;
  final parts = [
    if (seen != null) '${seen.watched} of ${seen.total}',
    if (seen?.next case final next?) 'next: $next',
    if (released != null) released.substring(0, 4),
    if (platform != null && platform.isNotEmpty) 'on $platform',
    ..._facts(e),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Line 2 of an Owned, unplanned row: year · played · hours · HLTB · MC
/// (the Backlog row's order; only values that exist). No platform: on most
/// rows it would say `PC` (design/media.md §8).
String? mediaOwnedLine(
  MediaEntry e, {
  required String person,
  required String today,
}) {
  final released = e.released;
  final parts = [
    if (released != null) released.substring(0, 4),
    if (e.lastPlayedOf(person) case final played?)
      '${mediaWatchType(e.type) ? 'watched' : 'played'} '
          '${mediaShortDate(played.date, today)}',
    if (e.playMinutes != null && e.playMinutes! > 0) mediaHours(e.playMinutes!),
    ..._facts(e),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Line 2 of a run row: `2 of 17 · next: Title`. Inside a show or season
/// ([show], [MediaState.runShow]) how far they are in it comes first, and the
/// list's own count says what it counts (request 2026-12-24): `24 of 59 in
/// Kelp Street · 0 of 2 titles`. Its title leaves out the [list]'s name as the
/// list's rows do.
String mediaRunLine(
  ({int done, int total, MediaEntry? next}) p, {
  ({MediaEntry entry, int watched, int total})? show,
  String list = '',
}) => show != null
    ? '${show.watched} of ${show.total} in '
          '${memberRowTitles(list, [show.entry.title]).single}'
          ' · ${p.done} of ${p.total} titles'
    : [
        '${p.done} of ${p.total}',
        if (p.next != null) 'next: ${p.next!.title}',
      ].join(' · ');

/// Line 2 of a Finished row: `Oct 13 · 100% · Loved it`. Under a year
/// heading ([underYear]) the date leaves the year out (`Nov 8` under 2025).
String? mediaFinishedLine(
  MediaPlaythrough p, {
  required String today,
  bool underYear = false,
}) {
  final f = p.finished;
  final parts = [
    if (f != null)
      mediaShortDate(
        f,
        underYear && f.length >= 4 ? '${f.substring(0, 4)}-01-01' : today,
      ),
    if (p.level.isNotEmpty && p.level != 'unknown') p.level,
    ?p.verdict,
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// An outline the size of a [MediaCover]: a slot with no game in it.
class MediaEmptyFrame extends StatelessWidget {
  const MediaEmptyFrame({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 56,
    decoration: BoxDecoration(
      border: Border.all(color: Theme.of(context).colorScheme.outline),
      borderRadius: BorderRadius.circular(4),
    ),
  );
}

/// Cover thumbnail: the cached image, else the title's initial.
class MediaCover extends StatelessWidget {
  const MediaCover({
    super.key,
    required this.title,
    this.cover,
    this.catalog,
    this.width = 40,
  });
  final String title;
  final Map? cover;
  final MediaCatalogAccess? catalog;
  final double width;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final initial = title.trim().isEmpty
        ? '?'
        : title.trim().characters.first.toUpperCase();
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: width,
          height: width * 1.4,
          child: MediaCoverImageBuilder(
            arrivals: catalog,
            lookup: () => catalog?.cover(cover),
            builder: (context, image) => image != null
                ? Image(image: image, fit: BoxFit.cover)
                : ColoredBox(
                    color: colors.surfaceContainerHighest,
                    child: Center(
                      child: Text(
                        initial,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// One Media row: cover, title, the facts, then a line each for a [goal] and
/// notes ([line3]) when there are any; optional trailing control. Rows of every
/// view look alike (ux-principles 13).
class MediaRow extends StatelessWidget {
  const MediaRow({
    super.key,
    required this.title,
    this.cover,
    this.catalog,
    this.line2,
    this.goal,
    this.line3,
    this.trailing,
    this.leading,
    this.onTap,
    this.onLongPress,
    this.dimmed = false,
    this.replay = false,
    this.indent = 0,
    this.selected = false,
    this.wrapTitle = false,
    this.quietTitle = false,
  });
  final String title;

  /// Lets the title take a second line: a slot's name has no page of its own
  /// that shows it in full.
  final bool wrapTitle;

  /// The title in the second line's colour, for a row that is no game. Unlike
  /// [dimmed] it keeps text and buttons readable and the button looking usable.
  final bool quietTitle;
  final Map? cover;
  final MediaCatalogAccess? catalog;
  final String? line2, goal, line3;
  final Widget? trailing, leading;
  final VoidCallback? onTap, onLongPress;
  final bool dimmed, replay;
  final double indent;

  /// In a backlog multi-selection (rc.8): the Tasks/Food selected colour.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium!.copyWith(
      color: colors.onSurfaceVariant,
    );
    final enlarged = MediaQuery.textScalerOf(context).scale(14) > 20;
    final body = Padding(
      padding: EdgeInsets.fromLTRB(16 + indent, 8, 8, 8),
      child: Row(
        children: [
          leading ?? MediaCover(title: title, cover: cover, catalog: catalog),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: title),
                      if (replay)
                        TextSpan(
                          text: '  ↻',
                          semanticsLabel: ', replay planned',
                          style: TextStyle(color: colors.primary),
                        ),
                    ],
                  ),
                  maxLines: wrapTitle ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: quietTitle
                      ? theme.textTheme.bodyLarge!.copyWith(
                          color: colors.onSurfaceVariant,
                        )
                      : theme.textTheme.bodyLarge,
                ),
                if (line2 != null)
                  Text(
                    // Enlarged text wraps to a second line so its tail (the
                    // played date, hours) still shows, only between values
                    // ("· 3 h" stays whole).
                    enlarged
                        ? line2!
                              .split(' · ')
                              .map((v) => v.replaceAll(' ', ' '))
                              .join(' · ')
                        : line2!,
                    maxLines: enlarged ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
                for (final text in [?goal, ?line3])
                  Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted.copyWith(
                      color: colors.onSurfaceVariant.withValues(alpha: .75),
                    ),
                  ),
              ],
            ),
          ),
          // A button ends 16 dp from the edge like the list's text; icons
          // and drag handles carry their own touch padding (rc.5 UX review).
          if (trailing is ButtonStyleButton)
            Padding(
              padding: const EdgeInsets.only(left: 8, right: 8),
              child: trailing,
            )
          else
            ?trailing,
        ],
      ),
    );
    return Semantics(
      selected: selected ? true : null,
      child: Opacity(
        opacity: dimmed ? .6 : 1,
        child: ListRowSurface(
          interactive: onTap != null,
          color: selected ? colors.primaryContainer : null,
          // The menu opens from a long press, a right click or the keyboard,
          // as on Task and Food rows, anchored where it was asked for (rc.8).
          child: Builder(
            builder: (context) => RowMenuKeys(
              onMenu: onLongPress == null
                  ? null
                  : () {
                      MediaMenuAnchor.setFrom(context);
                      onLongPress!();
                    },
              child: Listener(
                onPointerDown: (e) => MediaMenuAnchor.set(e.position),
                child: GestureDetector(
                  // Right click only; the row's own node keeps the actions.
                  excludeFromSemantics: true,
                  onSecondaryTapUp: onLongPress == null
                      ? null
                      : (d) {
                          MediaMenuAnchor.set(d.globalPosition);
                          onLongPress!();
                        },
                  child: ListRowBodyInkWell(
                    onTap: onTap,
                    onLongPress: onLongPress,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 72),
                      child: body,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A group heading: name, and a count at the right when given.
class MediaHeading extends StatelessWidget {
  const MediaHeading(this.text, {super.key, this.count});
  final String text;
  final int? count;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.titleSmall!.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Row(
          children: [
            Expanded(child: Text(text, style: style)),
            if (count != null) Text('$count', style: style),
          ],
        ),
      ),
    );
  }
}
