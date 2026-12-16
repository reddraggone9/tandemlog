import 'package:flutter/material.dart';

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
