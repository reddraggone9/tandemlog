import 'dart:convert';

import '../domain/event.dart';
import '../domain/timed_view.dart';
import '../storage/task_store.dart';

/// Completes against the checklist the user was asked about, or saw finished.
class ChecklistCompletionCommand {
  const ChecklistCompletionCommand(this.store);
  final TaskStore store;

  Future<LogEvent?> complete(
    String entity, {
    DateTime? completionInstant,
    ViewTime Function()? observeCompletionTime,
    required String? localZoneId,
    required Future<bool> Function(List<Map<String, dynamic>> items)
    confirmUnfinished,
    void Function(OperationReceipt)? onPrepared,
  }) async {
    // Every reading of the folder delays the save, and a tick that isn't saved
    // is lost when Android ends the app. The store reads it once more itself
    // and refuses if this task changed, so only an answer that saves nothing,
    // or a question to the user, needs a reading of its own.
    var fresh = false;
    while (true) {
      final task = store.currentTextRow(entity);
      final items = List<Map<String, dynamic>>.unmodifiable(
        (task?['checklist'] as List? ?? []).map(
          (item) => Map<String, dynamic>.unmodifiable(item as Map),
        ),
      );
      final unfinished = items.any((item) => item['completed'] != true);
      if (!fresh &&
          (task == null ||
              task['completed'] == true ||
              task['kind'] != 'task' ||
              unfinished)) {
        await store.refresh();
        fresh = true;
        continue;
      }
      if (task == null || task['completed'] == true) return null;
      if (task['kind'] != 'task') {
        throw FormatFailure('Only a task can be completed.');
      }
      final snapshot = jsonEncode(task['checklist'] ?? []);
      if (unfinished && !await confirmUnfinished(items)) return null;
      // The store refreshes and compares. A changed item snapshot invalidates
      // this consent before any receipt; the next iteration observes it afresh.
      try {
        return await store.complete(
          entity,
          completionInstant: completionInstant,
          observeCompletionTime: observeCompletionTime,
          localZoneId: localZoneId,
          expectedChecklistSnapshot: snapshot,
          requireIncomplete: true,
          onPrepared: onPrepared,
        );
      } on StaleTaskSnapshot {
        fresh = true;
        continue;
      } on FormatFailure {
        // Deleted or completed on another device, seen by the store's own
        // refresh: nothing left to save, so nothing to report either.
        final row = store.currentTextRow(entity);
        if (row == null || row['completed'] == true) return null;
        rethrow;
      }
    }
  }
}
