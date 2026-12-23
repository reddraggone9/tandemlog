import 'package:flutter/material.dart';

import '../../text/native_text_engine.dart';
import '../media_changes.dart';
import '../media_notes.dart';
import '../media_state.dart';
import '../search_text.dart';
import 'media_edit_dialogs.dart';
import 'media_ui_common.dart';

/// Filter → All lists… (design/media.md §8): every list by name, line 2 its
/// kind and the person's progress and Next. Tap opens the list's page.
///
/// Rebuild it with each published state (e.g. inside `MediaStoreBuilder`).
class MediaListsChooser extends StatefulWidget {
  const MediaListsChooser({
    super.key,
    required this.state,
    required this.person,
    required this.onOpenList,
    this.onApply,
    this.people = const {},
    this.textEngine,
  });
  final MediaState state;
  final String person;
  final void Function(String listId) onOpenList;

  /// Writes (New list); without it the chooser only opens lists.
  final MediaWrite? onApply;

  /// Household people by ID (who can share a new list).
  final Map<String, String> people;

  /// The shared text engine a new list's notes are saved with.
  final NativeTextEngine? textEngine;

  @override
  State<MediaListsChooser> createState() => _MediaListsChooserState();
}

class _MediaListsChooserState extends State<MediaListsChooser> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _newList() async {
    final r = await showDialog<MediaListValues>(
      context: context,
      builder: (c) => MediaListDialog(people: widget.people, me: widget.person),
    );
    if (r == null) return;
    final id = newMediaId();
    await widget.onApply!(
      'New list ${r.name}',
      (s) => createListWithNotes(
        widget.textEngine,
        id: id,
        name: r.name,
        kind: r.kind,
        notes: r.notes,
        owners: r.owners,
      ),
    );
    if (mounted) widget.onOpenList(id);
  }

  @override
  Widget build(BuildContext context) {
    final q = searchText(_query.text.trim());
    final lists = [
      for (final l in widget.state.lists)
        if (q.isEmpty || searchText(l.name).contains(q)) l,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lists'),
        actions: [
          if (widget.onApply != null)
            IconButton(
              key: const ValueKey('media-lists-new'),
              tooltip: 'New list',
              icon: const Icon(Icons.add),
              onPressed: _newList,
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              key: const ValueKey('media-lists-search'),
              controller: _query,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search lists',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: lists.isEmpty
                ? Center(
                    child: Text(
                      q.isEmpty ? 'No lists' : 'Nothing matches',
                      style: TextStyle(color: muted),
                    ),
                  )
                : ListView.separated(
                    itemCount: lists.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final l = lists[i];
                      final p = widget.state.progressFor(l, widget.person);
                      final line = [
                        if (l.kind.isNotEmpty) l.kind,
                        if (p.total > 0) '${p.done} of ${p.total}',
                        if (p.next != null) 'next: ${p.next!.title}',
                      ].join(' · ');
                      return ListTile(
                        key: ValueKey('media-lists-${l.id}'),
                        title: Text(
                          l.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: line.isEmpty
                            ? null
                            : Text(
                                line,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                        onTap: () => widget.onOpenList(l.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
