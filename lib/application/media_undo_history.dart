import 'package:flutter/foundation.dart';

import '../media/media_record.dart';

/// One confirmed local Media action: what it did, for the Undo tooltip, and
/// its operations, which `MediaStore.undo` retracts as one action.
class MediaUndoEntry {
  MediaUndoEntry(this.label, Iterable<MediaRecord> receipts)
    : records = List.unmodifiable(receipts);
  final String label;
  final List<MediaRecord> records;
}

/// Session-local Media action receipts, like Food's: the latest 50 local
/// actions of the open workspace. Navigation does not affect them; opening
/// another workspace clears them. Notifies when [latest] changes, so a page
/// opened over the section offers the same Undo.
class MediaUndoHistory with ChangeNotifier {
  static const capacity = 50;
  String? _workspace;
  final _entries = <MediaUndoEntry>[];
  MediaUndoEntry? get latest => _entries.lastOrNull;
  int get length => _entries.length;

  void setWorkspace(String workspace) {
    if (_workspace == workspace) return;
    _entries.clear();
    _workspace = workspace;
  }

  void record(String label, Iterable<MediaRecord> receipts) {
    final records = receipts.toList();
    if (records.isEmpty) return;
    if (_workspace == null) {
      throw StateError('Media Undo requires a workspace.');
    }
    final first = records.first;
    if (records.any(
          (r) =>
              r.space != first.space ||
              r.writer != first.writer ||
              r.family == 'media.undo',
        ) ||
        records.map((r) => r.id).toSet().length != records.length) {
      throw StateError('Media Undo receipts must belong to one local action.');
    }
    final ids = {for (final r in records) r.id};
    if (_entries.any((e) => e.records.any((r) => ids.contains(r.id)))) return;
    _entries.add(MediaUndoEntry(label, records));
    if (_entries.length > capacity) _entries.removeAt(0);
    notifyListeners();
  }

  /// Called after the whole inverse is admitted.
  void complete(MediaUndoEntry entry) {
    if (!identical(latest, entry)) {
      throw StateError('The Media Undo action changed.');
    }
    _entries.removeLast();
    notifyListeners();
  }

  void clear() {
    _entries.clear();
    _workspace = null;
    notifyListeners();
  }
}
