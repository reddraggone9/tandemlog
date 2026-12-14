import 'package:flutter/material.dart';

import '../media_changes.dart';
import '../media_state.dart';
import 'media_ui_common.dart';

/// The catalogue keys a person can enter (design/media.md §10, §11).
enum MediaCatalogKey {
  igdb('IGDB key', ['igdb.clientId', 'igdb.clientSecret']),
  tmdb('TMDB key', ['tmdb.apiKey']);

  const MediaCatalogKey(this.label, this.settings);
  final String label;

  /// The synced setting names that make up the key.
  final List<String> settings;

  /// The provider's credit, shown under its row only while the key is set.
  String get credit => switch (this) {
    igdb => 'Game data from IGDB.com',
    tmdb =>
      'This product uses the TMDB API but is not endorsed or certified by TMDB.',
  };
}

/// Whether every part of [key] is set (values are never read here).
bool mediaKeySet(MediaState state, MediaCatalogKey key) =>
    key.settings.every(state.settingsSet.contains);

/// Writes (or with null values removes) [key] as one action. The single
/// place that decides where a key's value is stored: today the synced
/// `setting.edit` record; a later storage swap changes only this function.
Future<void> writeMediaKey(
  MediaWrite apply,
  MediaCatalogKey key,
  Map<String, String>? values,
) => apply(
  '${key.label} changed',
  (state) => [
    for (final name in key.settings) ?settingChange(state, name, values?[name]),
  ],
);

/// Settings rows for the catalogue keys: `IGDB key` / `TMDB key` with
/// `Set` or `Not set`, never the value. Tap: enter a key, or Replace /
/// Remove one that is set.
class MediaKeySettings extends StatelessWidget {
  const MediaKeySettings({
    super.key,
    required this.state,
    required this.onApply,
    this.enabled = true,
  });
  final MediaState state;
  final MediaWrite onApply;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [for (final k in MediaCatalogKey.values) _KeyTile(this, k)],
  );
}

class _KeyTile extends StatelessWidget {
  const _KeyTile(this.host, this.k);
  final MediaKeySettings host;
  final MediaCatalogKey k;

  @override
  Widget build(BuildContext context) {
    final set = mediaKeySet(host.state, k);
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          key: ValueKey('media-key-${k.name}'),
          contentPadding: EdgeInsets.zero,
          title: Text(k.label),
          subtitle: Text(set ? 'Set' : 'Not set'),
          trailing: const Icon(Icons.chevron_right),
          enabled: host.enabled,
          onTap: () => set ? _manage(context) : _enter(context),
        ),
        if (set)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              k.credit,
              key: ValueKey('media-key-credit-${k.name}'),
              style: muted,
            ),
          ),
      ],
    );
  }

  Future<void> _manage(BuildContext context) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(k.label),
        actions: [
          TextButton(
            key: const ValueKey('media-key-remove'),
            onPressed: () => Navigator.pop(c, 'remove'),
            child: const Text('Remove'),
          ),
          FilledButton(
            key: const ValueKey('media-key-replace'),
            onPressed: () => Navigator.pop(c, 'replace'),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    if (choice == 'remove') {
      await writeMediaKey(host.onApply, k, null);
    } else if (choice == 'replace') {
      await _enter(context);
    }
  }

  Future<void> _enter(BuildContext context) async {
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (c) => _KeyDialog(k),
    );
    if (values == null) return;
    await writeMediaKey(host.onApply, k, values);
  }
}

class _KeyDialog extends StatefulWidget {
  const _KeyDialog(this.k);
  final MediaCatalogKey k;
  @override
  State<_KeyDialog> createState() => _KeyDialogState();
}

class _KeyDialogState extends State<_KeyDialog> {
  late final _fields = {
    for (final s in widget.k.settings) s: TextEditingController(),
  };

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _label(String setting) => switch (setting) {
    'igdb.clientId' => 'Client ID',
    'igdb.clientSecret' => 'Client secret',
    _ => 'Read access token',
  };

  bool get _complete => _fields.values.every((c) => c.text.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.k.label),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final e in _fields.entries)
          TextField(
            key: ValueKey('media-key-field-${e.key}'),
            controller: e.value,
            obscureText: e.key != 'igdb.clientId',
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(labelText: _label(e.key)),
            onChanged: (_) => setState(() {}),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('media-key-save'),
        onPressed: _complete
            ? () => Navigator.pop(context, {
                for (final e in _fields.entries) e.key: e.value.text.trim(),
              })
            : null,
        child: const Text('Save'),
      ),
    ],
  );
}
