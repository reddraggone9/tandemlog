import 'package:flutter/material.dart';

import '../../presentation/row_menu_keys.dart';
import 'media_menu.dart';

/// What an open fold holds (a group's rows, a show's seasons and episodes)
/// sits this far in, behind a thin line that ends where it does.
class MediaGroupRail extends StatelessWidget {
  const MediaGroupRail({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(
      border: BorderDirectional(
        start: BorderSide(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 3,
        ),
      ),
    ),
    child: Padding(
      padding: const EdgeInsetsDirectional.only(start: 12),
      child: child,
    ),
  );
}

/// The shade of every row that folds: a group's header, an unfolded show and
/// its seasons, `N finished` (one folding style, request 2026-12-22).
Color mediaFoldColor(BuildContext context) =>
    Theme.of(context).colorScheme.surfaceContainerHigh;

/// A group's own row in a list (design/media.md §11 "Groups in a list"):
/// its next title's cover, its name, how many are done, a chevron. Tap folds
/// or opens it; its menu ([onMenu]) opens by right click or the row-menu
/// keys (and by a long press let go in place, which the list handles).
class MediaGroupHeader extends StatelessWidget {
  const MediaGroupHeader({
    super.key,
    required this.title,
    required this.cover,
    required this.open,
    required this.done,
    required this.total,
    required this.onTap,
    required this.onMenu,
    this.details,
  });
  final String title;
  final Widget cover;
  final bool open;
  final int done, total;

  /// Line 2: a stretch's years, and folded the list's Next in it.
  final String? details;
  final VoidCallback onTap, onMenu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final all = done == total;
    return Listener(
      onPointerDown: (p) => MediaMenuAnchor.set(p.position),
      child: GestureDetector(
        excludeFromSemantics: true,
        onSecondaryTapUp: (d) {
          MediaMenuAnchor.set(d.globalPosition);
          onMenu();
        },
        child: Builder(
          builder: (context) => RowMenuKeys(
            onMenu: () {
              MediaMenuAnchor.setFrom(context);
              onMenu();
            },
            child: Semantics(
              button: true,
              expanded: open,
              label: [
                title,
                all ? 'all $total done' : '$done of $total done',
                ?details,
              ].join(', '),
              excludeSemantics: true,
              onTap: onTap,
              child: Material(
                color: mediaFoldColor(context),
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Row(
                      children: [
                        cover,
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Folded, two lines at most; open, the whole
                              // name (a stretch can name seven shows).
                              Text(
                                title,
                                maxLines: open ? null : 2,
                                overflow: open ? null : TextOverflow.ellipsis,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (details != null)
                                Text(
                                  details!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        if (all)
                          Icon(Icons.check_circle, color: scheme.primary)
                        else
                          Text(
                            '$done of $total',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        const SizedBox(width: 8),
                        Icon(
                          open ? Icons.expand_less : Icons.expand_more,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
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

/// The row under a long open group: folds it from there.
class MediaGroupEnd extends StatelessWidget {
  const MediaGroupEnd({super.key, required this.title, required this.onTap});
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Fold $title',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Icon(Icons.expand_less, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// The one control of an episode's row besides its menu: over the viewer's
/// empty circle, the row's whole height and [width] wide, [end] from the
/// row's end. An empty circle can always be tapped; a filled one only says
/// so (design/media.md §11 "Marking").
typedef MediaMarkTarget = ({
  String label,
  double end,
  double width,
  VoidCallback onTap,
});

/// Marks an episode or a film watched today: the control over or around an
/// empty circle, the same wherever one shows.
class MediaMarkButton extends StatelessWidget {
  const MediaMarkButton({
    super.key,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.child,
  });
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Mark watched today',
    // On hover only: a long press is the row's here too (its menu, a drag).
    triggerMode: TooltipTriggerMode.manual,
    excludeFromSemantics: true,
    child: Semantics(
      container: true,
      button: true,
      label: label,
      child: InkWell(
        key: const ValueKey('media-episode-mark'),
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        onLongPress: onLongPress,
        child: child,
      ),
    ),
  );
}

/// One line under an unfolded show: a season (it opens in turn) or an
/// episode. [marks] say who watched it, as the show's own row does.
class MediaEpisodeLine extends StatelessWidget {
  const MediaEpisodeLine({
    super.key,
    required this.title,
    required this.onTap,
    this.details,
    this.marks,
    this.open,
    this.dimmed = false,
    this.onLongPress,
    this.tapHint,
    this.target,
  });
  final String title;
  final String? details;
  final Widget? marks;
  final VoidCallback? onTap, onLongPress;

  /// What a tap does, for assistive tech, where the text doesn't say.
  final String? tapHint;

  /// Marks it watched; null when there is no empty circle of the viewer's.
  final MediaMarkTarget? target;

  /// Non-null: a season, folded or open.
  final bool? open;

  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget row = InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: title,
                    children: [
                      if (details != null)
                        TextSpan(
                          text: ' · $details',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: open == null ? null : FontWeight.w600,
                  ),
                ),
              ),
              if (marks != null) ...[const SizedBox(width: 12), marks!],
              if (open != null) ...[
                const SizedBox(width: 8),
                Icon(
                  open! ? Icons.expand_less : Icons.expand_more,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (open != null) {
      row = Material(color: mediaFoldColor(context), child: row);
    }
    row = Semantics(
      container: true,
      button: onTap != null,
      expanded: open,
      onTapHint: tapHint,
      child: dimmed ? Opacity(opacity: 0.55, child: row) : row,
    );
    final mark = target;
    if (mark == null) return row;
    return Stack(
      children: [
        row,
        Positioned.directional(
          textDirection: Directionality.of(context),
          end: mark.end,
          width: mark.width,
          top: 0,
          bottom: 0,
          child: MediaMarkButton(
            label: mark.label,
            onTap: mark.onTap,
            onLongPress: onLongPress,
          ),
        ),
      ],
    );
  }
}

/// Under an unfolded show while its episodes are read, or when they can't
/// be.
class MediaEpisodeStatus extends StatelessWidget {
  const MediaEpisodeStatus({super.key, this.onRetry});

  /// Null while reading.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 4),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: onRetry == null
          ? const Align(
              alignment: AlignmentDirectional.centerStart,
              child: SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  semanticsLabel: 'Loading episodes',
                ),
              ),
            )
          : Row(
              children: [
                const Expanded(child: Text("Couldn't load the episodes")),
                TextButton(onPressed: onRetry, child: const Text('Try again')),
              ],
            ),
    ),
  );
}

/// The chevron that unfolds a show's episodes on its row.
class MediaShowFold extends StatelessWidget {
  const MediaShowFold({
    super.key,
    required this.title,
    required this.open,
    required this.onTap,
  });
  final String title;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: open ? 'Hide episodes' : 'Show episodes',
    isSelected: open,
    onPressed: onTap,
    icon: Icon(
      open ? Icons.expand_less : Icons.expand_more,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}
