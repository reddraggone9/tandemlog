import 'package:flutter/material.dart';

import '../media_changes.dart';
import '../media_state.dart';
import 'media_cover_images.dart';

/// Writes one action built from the freshly admitted state; [label] names it
/// for Undo. Same shape as the Media section's `MediaApply`.
typedef MediaWrite =
    Future<void> Function(
      String label,
      List<MediaChange> Function(MediaState) plan,
    );

/// The section's latest action, for a page over it: what it did and taking
/// it back.
typedef MediaPageUndo = ({String label, VoidCallback run});

/// The first item of a page's ⋮: `Undo Watched Kelp Street S2E4`.
PopupMenuItem<String> mediaUndoItem(MediaPageUndo undo) => PopupMenuItem(
  key: const ValueKey('media-page-undo'),
  value: 'undo',
  child: Text(
    'Undo ${undo.label}',
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
  ),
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

/// A cover thumbnail: the cached image, else the title's initial. `title` is
/// what the row shows where that isn't the entry's own title (a list row
/// without the list's name), so the letter matches the text beside it.
class MediaCover extends StatelessWidget {
  MediaCover({
    super.key,
    required MediaEntry entry,
    this.coverImage,
    this.width = 36,
    this.large = false,
    String? title,
  }) : title = title ?? entry.title,
       cover = entry.cover;

  /// A cover that isn't an entry's (a Choose match candidate).
  const MediaCover.of({
    super.key,
    required this.title,
    required this.cover,
    this.coverImage,
    this.width = 36,
  }) : large = false;
  final String title;
  final Map? cover;
  final MediaCoverImage? coverImage;
  final double width;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cover = this.cover;
    final height = width * 4 / 3;
    return ClipRRect(
      borderRadius: BorderRadius.circular(width > 48 ? 6 : 3),
      child: SizedBox(
        width: width,
        height: height,
        child: MediaCoverImageBuilder(
          lookup: () =>
              cover == null ? null : coverImage?.call(cover, large: large),
          builder: (context, image) => image != null
              ? Image(image: image, fit: BoxFit.cover)
              : ColoredBox(
                  color: scheme.surfaceContainerHighest,
                  child: Center(
                    child: Text(
                      mediaInitial(title),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: width * 0.45,
                      ),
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
  }) : open = false;

  /// Not watched yet, by the person who can mark it: an empty circle where
  /// the ✓ will be. What a tap does is said by the control over it.
  const MediaPersonMark.open({
    super.key,
    required this.name,
    required this.index,
  }) : open = true,
       done = false,
       watched = null,
       episodes = null;
  final String name;
  final int index;
  final bool done, open;
  final int? watched, episodes;

  static const double _avatar = 22, _gap = 4, _check = 18;

  /// The width a mark needs at the current text scale: a column of marks
  /// sized to the widest one keeps `24/33` whole at large text.
  static double widthFor(
    BuildContext context, {
    required bool done,
    int? watched,
    int? episodes,
  }) {
    if (done) return _avatar + _gap + _check;
    final painter = TextPainter(
      text: TextSpan(
        text: '$watched/$episodes',
        style: DefaultTextStyle.of(
          context,
        ).style.merge(Theme.of(context).textTheme.bodySmall),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width.ceilToDouble();
    painter.dispose();
    return _avatar + _gap + width;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = [scheme.primaryContainer, scheme.tertiaryContainer];
    final onColors = [scheme.onPrimaryContainer, scheme.onTertiaryContainer];
    final label = done
        ? '$name: done'
        : '$name: $watched of $episodes episodes';
    return Semantics(
      label: open ? null : label,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: _avatar / 2,
            backgroundColor: colors[index % 2],
            child: Text(
              mediaInitial(name),
              style: TextStyle(fontSize: 11, color: onColors[index % 2]),
            ),
          ),
          const SizedBox(width: _gap),
          if (open)
            Icon(
              Icons.radio_button_unchecked,
              size: _check,
              color: scheme.onSurfaceVariant,
            )
          else if (done)
            Icon(Icons.check, size: _check, color: scheme.primary)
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

/// A dialog's title: the thing on one line (ellipsized), then what about it
/// in small text, e.g. the run's company. Capped at 130% text so a large
/// text setting doesn't spend the dialog on its title.
class MediaDialogTitle extends StatelessWidget {
  const MediaDialogTitle(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textScaler: scaler,
        ),
        if (subtitle != null)
          Text(
            subtitle!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// One dialog button: [filled] for the main action, [danger] for Delete.
typedef MediaDialogButton = ({
  Key? key,
  String label,
  VoidCallback? onPressed,
  bool filled,
  bool danger,
});

MediaDialogButton mediaButton(
  String label,
  VoidCallback? onPressed, {
  Key? key,
  bool filled = false,
  bool danger = false,
}) => (
  key: key,
  label: label,
  onPressed: onPressed,
  filled: filled,
  danger: danger,
);

/// A dialog's buttons: [start] (Delete, in the error colour, or another
/// side action) at the left edge, [end] (Cancel, Save) at the right. When
/// they don't fit on one row (large text), [start] gets its own row at the
/// left above the others, so Delete never sits next to or over Cancel.
class MediaDialogActions extends StatelessWidget {
  const MediaDialogActions({super.key, this.start, required this.end});
  final MediaDialogButton? start;
  final List<MediaDialogButton> end;

  Widget _button(BuildContext context, MediaDialogButton b) {
    final child = Text(b.label);
    if (b.filled) {
      return FilledButton(key: b.key, onPressed: b.onPressed, child: child);
    }
    return TextButton(
      key: b.key,
      onPressed: b.onPressed,
      style: b.danger
          ? TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            )
          : null,
      child: child,
    );
  }

  /// About how wide [b] lays out: its label at the current text scale plus
  /// the button's own padding.
  double _width(BuildContext context, MediaDialogButton b) {
    final painter = TextPainter(
      text: TextSpan(
        text: b.label,
        style: Theme.of(context).textTheme.labelLarge,
      ),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final width = painter.width + (b.filled ? 48 : 24);
    painter.dispose();
    return width < 64 ? 64 : width;
  }

  @override
  Widget build(BuildContext context) {
    const gap = 8.0;
    final ends = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: gap,
      runSpacing: gap,
      children: [for (final b in end) _button(context, b)],
    );
    if (start == null) return ends;
    // AlertDialog sizes itself by intrinsic width, so no LayoutBuilder here:
    // the room is the screen less the dialog's inset (40 each side) and its
    // actions padding (24 each side), at most a 560 dp dialog.
    final screen = MediaQuery.sizeOf(context).width;
    final room = (screen < 640 ? screen - 80 : 560) - 48;
    // The side action stays visibly apart from Cancel/Save even when the
    // dialog is only as wide as its content (rc.6 UX review: a wide window
    // at 200% read "Delete Cancel Save"; ux-principles 41).
    const apart = 32.0;
    final need = [start!, ...end].fold<double>(
      gap * (end.length - 1) + apart,
      (w, b) => w + _width(context, b),
    );
    if (need <= room) {
      return Row(
        children: [
          _button(context, start!),
          const SizedBox(width: apart),
          const Spacer(),
          for (final (i, b) in end.indexed) ...[
            if (i > 0) const SizedBox(width: gap),
            _button(context, b),
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: _button(context, start!),
        ),
        const SizedBox(height: gap),
        Align(alignment: AlignmentDirectional.centerEnd, child: ends),
      ],
    );
  }
}

/// A pair (or more) of one-of choices as radio rows that wrap at any text
/// size: a dropdown cut its selected value at 200% (F25).
class MediaChoiceField<T> extends StatelessWidget {
  const MediaChoiceField({
    super.key,
    required this.label,
    required this.value,
    required this.choices,
    required this.onChanged,
    this.keyPrefix,
    this.subtitleTaps = const {},
  });
  final String label;
  final T value;

  /// (value, title, subtitle or null).
  final List<(T, String, String?)> choices;
  final ValueChanged<T> onChanged;
  final String? keyPrefix;

  /// Choices whose subtitle is a control of its own (rc.11: a slot's
  /// Series): tapping it runs the callback, which also picks the choice. The
  /// line is always there, so the rows never shift under the finger.
  final Map<T, VoidCallback> subtitleTaps;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelLarge),
      RadioGroup<T>(
        groupValue: value,
        onChanged: (v) {
          // Null can be a choice: `Just me`.
          if (v is T) onChanged(v);
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (v, title, sub) in choices)
              RadioListTile<T>(
                key: keyPrefix == null ? null : ValueKey('$keyPrefix-$v'),
                value: v,
                contentPadding: EdgeInsets.zero,
                // The mark grows with large text (to 160%), as the menus'.
                radioScaleFactor: MediaQuery.textScalerOf(
                  context,
                ).clamp(minScaleFactor: 1, maxScaleFactor: 1.6).scale(1),
                title: Text(title),
                subtitle: sub == null
                    ? null
                    : subtitleTaps[v] == null
                    ? Text(sub)
                    : _TapLine(
                        key: keyPrefix == null
                            ? null
                            : ValueKey('$keyPrefix-$v-line'),
                        text: sub,
                        onTap: subtitleTaps[v]!,
                      ),
              ),
          ],
        ),
      ),
    ],
  );
}

/// A choice's subtitle that opens something: the text in the primary colour
/// with a chevron, wrapping at any text size.
class _TapLine extends StatelessWidget {
  const _TapLine({super.key, required this.text, required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Flexible(
              child: Text(text, style: TextStyle(color: color)),
            ),
            Icon(Icons.chevron_right, size: 18, color: color),
          ],
        ),
      ),
    );
  }
}

/// How many of the list's own games (add-ons aside) [run] leaves out.
int mediaRunLeftOut(MediaRun run) {
  final inRun = {for (final m in run.members) m.entry.id};
  return run.list.members
      .where((m) => !m.addon && !inRun.contains(m.entry.id))
      .length;
}

/// A page's one-line app bar title (ux-principles 38) that tells the page
/// whether it is cut, so the page can show the whole title in its body
/// ([MediaFullTitle]) only when needed (rc.9, request 2026-12-18: "there
/// should be a way to see the whole thing, right?").
class MediaBarTitle extends StatelessWidget {
  const MediaBarTitle(this.text, {super.key, required this.onCut});
  final String text;
  final ValueChanged<bool> onCut;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: DefaultTextStyle.of(context).style),
        maxLines: 1,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: constraints.maxWidth);
      final cut = painter.didExceedMaxLines;
      painter.dispose();
      WidgetsBinding.instance.addPostFrameCallback((_) => onCut(cut));
      return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis);
    },
  );
}

/// The whole of a title the app bar cuts, wrapped, at the top of the page.
class MediaFullTitle extends StatelessWidget {
  const MediaFullTitle(this.text, {super.key, this.padding = EdgeInsets.zero});
  final String text;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}
