// The platform chooser (design/media.md §2 "Platform from a list"; UX brief
// §12): a playthrough's or an owned copy's platform is picked from IGDB's
// platforms, a specific console rather than "Console". Search on top; None;
// the game's own platforms; the platforms already used in this media; all
// platforms; and, when the search matches no platform exactly, the typed
// text for one IGDB lacks.

import 'package:flutter/material.dart';

import '../media_platforms.dart';
import '../search_text.dart';
import '../media_state.dart';

/// A picked platform: an IGDB row (name + id), typed text (no id), or None
/// (both null).
class MediaPlatformChoice {
  const MediaPlatformChoice(this.name, [this.igdb]);
  const MediaPlatformChoice.none() : name = null, igdb = null;
  final String? name, igdb;

  factory MediaPlatformChoice.of(MediaPlatform p) =>
      MediaPlatformChoice(p.name, p.key);

  bool get isNone => name == null;

  /// What a row shows: the short label for a picked platform.
  String? get label => name == null ? null : MediaPlatforms.label(name!, igdb);

  String get _key => name == null
      ? 'none'
      : igdb != null
      ? 'igdb:$igdb'
      : 'text:${name!.toLowerCase()}';

  @override
  bool operator ==(Object other) =>
      other is MediaPlatformChoice && other._key == _key;
  @override
  int get hashCode => _key.hashCode;
}

/// What the chooser offers beside IGDB's whole list.
class MediaPlatformOptions {
  const MediaPlatformOptions({this.game = const [], this.used = const []});

  /// From the entry's catalogue `platforms` (IGDB names) and the state.
  factory MediaPlatformOptions.of(MediaState state, MediaEntry? entry) =>
      MediaPlatformOptions(
        game: [
          for (final n in entry?.list('platforms') ?? const <String>[])
            ?MediaPlatforms.byName(n),
        ],
        used: mediaUsedPlatforms(state),
      );

  /// The game's own platforms (its catalogue platforms that IGDB's list
  /// knows), in the catalogue's order.
  final List<MediaPlatform> game;

  /// Platforms on the household's playthroughs and copies, most used first.
  final List<MediaPlatformChoice> used;
}

/// Platforms on the household's playthroughs and owned copies, most used
/// first (then A–Z); picked ones by IGDB id, typed ones by their text.
List<MediaPlatformChoice> mediaUsedPlatforms(MediaState state) {
  final counts = <MediaPlatformChoice, int>{};
  void count(String? name, String? igdb) {
    if (name == null || name.trim().isEmpty) return;
    final c = MediaPlatformChoice(name, igdb);
    counts[c] = (counts[c] ?? 0) + 1;
  }

  for (final e in state.visible) {
    for (final p in e.playthroughs) {
      count(p.platform, p.platformIgdb);
    }
    for (final o in e.owned) {
      count(o.platform, o.platformIgdb);
    }
  }
  return counts.keys.toList()..sort((a, b) {
    final c = counts[b]!.compareTo(counts[a]!);
    return c != 0 ? c : a.name!.toLowerCase().compareTo(b.name!.toLowerCase());
  });
}

/// Opens the chooser full screen; returns the choice, or null when closed
/// without one.
Future<MediaPlatformChoice?> showMediaPlatformPicker(
  BuildContext context, {
  required String title,
  required MediaPlatformChoice current,
  required MediaPlatformOptions options,
}) => Navigator.of(context).push<MediaPlatformChoice>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) =>
        MediaPlatformPicker(title: title, current: current, options: options),
  ),
);

class MediaPlatformPicker extends StatefulWidget {
  const MediaPlatformPicker({
    super.key,
    required this.title,
    required this.current,
    required this.options,
  });

  /// The game the platform is for (`Platform · <game>`).
  final String title;
  final MediaPlatformChoice current;
  final MediaPlatformOptions options;

  @override
  State<MediaPlatformPicker> createState() => _MediaPlatformPickerState();
}

sealed class _Row {
  const _Row();
}

class _Heading extends _Row {
  const _Heading(this.text);
  final String text;
}

class _Choice extends _Row {
  const _Choice(this.choice, this.title, {this.hint, this.typed = false});
  final MediaPlatformChoice choice;
  final String title;
  final String? hint;

  /// `Use "<typed>"`: a platform IGDB lacks.
  final bool typed;
}

class _MediaPlatformPickerState extends State<MediaPlatformPicker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<_Row> _rows() {
    final q = _search.text.trim();
    final hits = q.isEmpty ? null : MediaPlatforms.search(q).toSet();
    bool shown(MediaPlatform p) => hits == null || hits.contains(p);
    _Choice row(MediaPlatform p) =>
        _Choice(MediaPlatformChoice.of(p), p.name, hint: p.hint);

    final rows = <_Row>[];
    if (q.isEmpty) {
      rows.add(const _Choice(MediaPlatformChoice.none(), 'None'));
    }
    final game = [
      for (final p in widget.options.game)
        if (shown(p)) p,
    ];
    if (game.isNotEmpty) {
      rows.add(_Heading("${widget.title}'s platforms"));
      rows.addAll(game.map(row));
    }
    final used = <_Choice>[];
    for (final u in widget.options.used) {
      final p = MediaPlatforms.byKey(u.igdb);
      if (p != null) {
        // The game's own platforms show once, in their section.
        if (shown(p) && !widget.options.game.contains(p)) used.add(row(p));
      } else if (q.isEmpty || searchText(u.name!).contains(searchText(q))) {
        used.add(_Choice(u, u.name!));
      }
    }
    if (used.isNotEmpty) {
      rows.add(const _Heading('Used in your media'));
      rows.addAll(used);
    }
    // A–Z (a search keeps its best matches first): 220 rows ordered by
    // IGDB's platform type read as unordered with no types shown.
    final all = hits == null
        ? MediaPlatforms.alphabetical
        : MediaPlatforms.search(q);
    if (all.isNotEmpty) {
      rows.add(const _Heading('All platforms'));
      rows.addAll(all.map(row));
    }
    final exact =
        q.isNotEmpty &&
        (MediaPlatforms.find(q) != null ||
            all.any((p) => searchText(p.name) == searchText(q)) ||
            widget.options.used.any(
              (u) => searchText(u.name!) == searchText(q),
            ));
    if (q.isNotEmpty && !exact) {
      rows.add(_Choice(MediaPlatformChoice(q), 'Use “$q”', typed: true));
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    // Sections: (heading, rows); None and `Use "…"` have no heading.
    final sections = <(String?, List<_Choice>)>[];
    for (final r in _rows()) {
      switch (r) {
        case _Heading(:final text):
          sections.add((text, []));
        case _Choice c when c.typed || sections.isEmpty:
          sections.add((null, [c]));
        case _Choice c:
          sections.last.$2.add(c);
      }
    }
    final scale = MediaQuery.textScalerOf(
      context,
    ).clamp(minScaleFactor: 1, maxScaleFactor: 1.6).scale(1);
    return Scaffold(
      key: const ValueKey('media-platform-picker'),
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          'Platform · ${widget.title}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              key: const ValueKey('media-platform-search'),
              controller: _search,
              autofocus: false,
              maxLines: 1,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search platforms',
                hintMaxLines: 1,
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
          ),
          Expanded(
            // One radio group per section: a platform can be in several
            // (the game's, used, all), and a group has one checked row.
            child: ListView.builder(
              key: const ValueKey('media-platform-list'),
              itemCount: sections.length,
              itemBuilder: (context, i) {
                final (heading, choices) = sections[i];
                Widget tile(_Choice c) => c.typed
                    ? ListTile(
                        key: const ValueKey('media-platform-typed'),
                        // The icon takes the radio's slot so its text lines
                        // up with the radio rows' (rc.5 UX review).
                        leading: SizedBox(
                          width: 40,
                          child: const Center(child: Icon(Icons.edit_outlined)),
                        ),
                        title: Text(c.title),
                        subtitle: const Text("Not in IGDB's list"),
                        onTap: () => Navigator.of(context).pop(c.choice),
                      )
                    : RadioListTile<MediaPlatformChoice>(
                        key: ValueKey('media-platform-${c.choice._key}-s$i'),
                        value: c.choice,
                        radioScaleFactor: scale,
                        title: Text.rich(
                          TextSpan(
                            text: c.title,
                            children: [
                              if (c.hint != null)
                                TextSpan(text: '  ${c.hint}', style: muted),
                            ],
                          ),
                        ),
                      );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (heading != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                        child: Text(
                          heading,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    RadioGroup<MediaPlatformChoice>(
                      groupValue: widget.current,
                      onChanged: (v) {
                        if (v != null) Navigator.of(context).pop(v);
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [for (final c in choices) tile(c)],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The Platform field of the playthrough and owned-copy editors: shows the
/// chosen platform's name and opens the chooser on tap (it replaces the
/// free-text field; a platform IGDB lacks is still typed in the chooser).
class MediaPlatformField extends StatelessWidget {
  const MediaPlatformField({
    super.key,
    required this.value,
    required this.title,
    required this.options,
    required this.onChanged,
    this.helperText,
    this.suggested,
  });
  final MediaPlatformChoice value;

  /// Shown dimmed while [value] is none (ux-principles 37).
  final MediaPlatformChoice? suggested;

  /// The game, for the chooser's title.
  final String title;
  final MediaPlatformOptions options;
  final ValueChanged<MediaPlatformChoice> onChanged;
  final String? helperText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () async {
        final picked = await showMediaPlatformPicker(
          context,
          title: title,
          current: value,
          options: options,
        );
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        isEmpty: value.isNone && suggested == null,
        decoration: InputDecoration(
          labelText: 'Platform',
          helperText: helperText,
          helperMaxLines: 2,
          // The suggestion's apply button stands where the arrow is, as it
          // does in the other fields with a suggestion.
          suffixIcon: value.isNone && suggested != null
              ? IconButton(
                  key: const ValueKey('media-platform-use'),
                  tooltip: 'Use ${suggested!.name}',
                  onPressed: () => onChanged(suggested!),
                  icon: const Icon(Icons.check),
                )
              : const Icon(Icons.arrow_drop_down),
        ),
        // Always a line of text, empty when nothing is picked, so picking a
        // platform doesn't make the field (and its dialog) taller (rc.6 UX
        // review: ux-principles 19).
        child: Text(
          value.name ?? suggested?.name ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: value.isNone
              ? theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                )
              : theme.textTheme.bodyLarge,
        ),
      ),
    );
  }
}
