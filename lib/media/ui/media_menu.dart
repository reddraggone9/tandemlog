import 'package:flutter/material.dart';

import '../media_changes.dart';
import '../media_record.dart' show mediaSinceEver;
import '../media_state.dart';
import 'media_ui_common.dart' show mediaDate;

/// Where a Media row's menu opens: the point the person pressed (long press,
/// right click) or, from the keyboard, the row's own corner. Rows set it
/// just before they open their menu; [showMediaMenu] takes it.
abstract final class MediaMenuAnchor {
  static Offset? _at;

  static void set(Offset globalPosition) => _at = globalPosition;

  /// The start of [context]'s box, a little below its top (keyboard menus).
  static void setFrom(BuildContext context) {
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      _at = box.localToGlobal(Offset(16, box.size.height / 2));
    }
  }

  static Offset? take() {
    final at = _at;
    _at = null;
    return at;
  }
}

/// One choice of a Media menu.
class MediaMenuItem<T> {
  const MediaMenuItem(
    this.value,
    this.label, {
    this.icon,
    this.subtitle,
    this.key,
    this.checked,
  });
  final T value;
  final String label;
  final IconData? icon;
  final String? subtitle;
  final Key? key;

  /// Non-null: a check item (Saved for watching).
  final bool? checked;
}

/// A Media row's menu as a popover anchored where it was asked for, as
/// Tasks and Food do (rc.8, request 2026-12-14: "I think I prefer the
/// latter since the bottom sheet can be really far away with tall
/// windows"). [at] (global) defaults to [MediaMenuAnchor]; with neither it
/// opens at the middle of the screen.
Future<T?> showMediaMenu<T>(
  BuildContext context, {
  required List<MediaMenuItem<T>> items,
  Offset? at,
}) {
  final overlay =
      Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
  final global =
      at ??
      MediaMenuAnchor.take() ??
      overlay.localToGlobal(overlay.size.center(Offset.zero));
  final point = overlay.globalToLocal(global);
  return showMenu<T>(
    context: context,
    position: RelativeRect.fromRect(
      Rect.fromLTWH(point.dx, point.dy, 1, 1),
      Offset.zero & overlay.size,
    ),
    requestFocus: true,
    items: [
      for (final i in items)
        if (i.checked != null)
          CheckedPopupMenuItem<T>(
            key: i.key,
            value: i.value,
            checked: i.checked!,
            child: Text(i.label),
          )
        else
          PopupMenuItem<T>(
            key: i.key,
            value: i.value,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: i.icon == null ? null : Icon(i.icon),
              title: Text(i.label),
              subtitle: i.subtitle == null ? null : Text(i.subtitle!),
            ),
          ),
    ],
  );
}

/// The menu items that say which plays of member [e] run [run] counts
/// (rc.12, design/media.md §12 "Which plays a run counts"), only where one
/// changes what the run waits for: a game done before can be replayed in
/// this run (it counts from today); in a run that started over it can keep
/// its earlier play; and either choice can be taken back. Values are
/// `since-…:<run id>` ([mediaMemberSinceAction]).
List<MediaMenuItem<String>> mediaMemberSinceItems(
  MediaState state,
  MediaRun run,
  MediaEntry e, {
  String keyPrefix = 'media-member',
}) {
  if (!state.holdsMember(run.id, e.id)) return const [];
  final own = run.memberSince[e.id];
  final suffix = keyPrefix == 'media-member' ? '' : '-${run.queue}';
  final (replay, again, play) = mediaWatchType(e.type)
      ? ('Rewatch', 'rewatch', 'watch')
      : ('Replay', 'replay', 'play');
  return [
    if (own == null && state.doneBy(e, run.people) && state.runDone(run, e))
      MediaMenuItem(
        'since-replay:${run.id}',
        '$replay in ${run.queue} run',
        icon: Icons.replay,
        subtitle: 'Counts from today',
        key: ValueKey('$keyPrefix-replay$suffix'),
      ),
    if (own == null && state.runReplay(run, e))
      MediaMenuItem(
        'since-ever:${run.id}',
        'Count earlier $play in ${run.queue} run',
        icon: Icons.check_circle_outline,
        subtitle: 'Done before this run started over',
        key: ValueKey('$keyPrefix-count-earlier$suffix'),
      ),
    if (own == mediaSinceEver)
      MediaMenuItem(
        'since-run:${run.id}',
        run.since == null
            ? 'Count as the ${run.queue} run does'
            : '$replay with the ${run.queue} run',
        icon: Icons.replay,
        key: ValueKey('$keyPrefix-as-run$suffix'),
      )
    else if (own != null)
      MediaMenuItem(
        'since-run:${run.id}',
        "Don't $again in ${run.queue} run",
        icon: Icons.undo,
        subtitle: 'Waiting since ${mediaDate(own, today: state.today)}',
        key: ValueKey('$keyPrefix-as-run$suffix'),
      ),
  ];
}

/// The action of a [mediaMemberSinceItems] choice: its Undo label and its
/// changes; null for any other menu value.
({String label, List<MediaChange> Function(MediaState) changes})?
mediaMemberSinceAction(MediaState state, MediaEntry e, String? choice) {
  if (choice == null || !choice.startsWith('since-')) return null;
  final at = choice.indexOf(':');
  final kind = choice.substring(0, at);
  final run = state.run(choice.substring(at + 1));
  if (run == null) return null;
  final since = switch (kind) {
    'since-replay' => state.today,
    'since-ever' => mediaSinceEver,
    _ => null,
  };
  return (
    label: switch (kind) {
      'since-replay' => 'Replay ${e.title} in ${run.queue} run',
      'since-ever' => 'Count earlier play of ${e.title} in ${run.queue} run',
      _ => 'Count ${e.title} as the ${run.queue} run does',
    },
    changes: (s) => [runMemberSinceChange(s, run.id, e.id, since)],
  );
}
