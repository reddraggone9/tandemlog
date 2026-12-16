import 'package:flutter/widgets.dart';

/// The order a drag dropped, held until the store shows it (rc.8, request
/// 2026-12-14: "When I drag to reorder, it briefly snaps back to the original
/// position when I let go before settling at the new position").
///
/// A reorderable list calls its drop callback after the drop animation, but
/// the rows come from the store, which shows the move only once the write is
/// admitted. Without this the list rebuilds in the old order for those
/// frames. [show] puts the rows in the held order; the hold ends when the
/// rows already are in it, or one frame after the write finishes (a write
/// that failed, or a peer's move that won, then shows as the store has it).
class PendingOrder<K> {
  List<K>? _keys;

  bool get holding => _keys != null;

  /// [rows] in the held order. Rows the hold doesn't name (added meanwhile)
  /// keep their relative place after the named ones; named rows that are
  /// gone are skipped.
  List<R> show<R>(List<R> rows, K Function(R row) keyOf) {
    final keys = _keys;
    if (keys == null) return rows;
    final byKey = {for (final r in rows) keyOf(r): r};
    final held = [
      for (final k in keys)
        if (byKey.containsKey(k)) byKey[k] as R,
    ];
    final named = keys.toSet();
    final out = [
      ...held,
      for (final r in rows)
        if (!named.contains(keyOf(r))) r,
    ];
    var same = out.length == rows.length;
    for (var i = 0; same && i < rows.length; i++) {
      same = identical(out[i], rows[i]);
    }
    if (same) _keys = null;
    return out;
  }

  /// Hold [keys] (the whole list in its new order) while [write] runs, and
  /// let [refresh] rebuild when the hold ends.
  Future<void> hold(
    List<K> keys,
    Future<void> write,
    void Function(VoidCallback) refresh,
  ) {
    refresh(() => _keys = List.unmodifiable(keys));
    void end() {
      // One frame later: the store's rows rebuild in the same frame, so the
      // list never shows the old order in between.
      WidgetsBinding.instance.addPostFrameCallback((_) => refresh(clear));
      WidgetsBinding.instance.scheduleFrame();
    }

    return write.whenComplete(end);
  }

  void clear() => _keys = null;
}
