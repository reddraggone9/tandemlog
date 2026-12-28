import 'package:flutter/material.dart';

import '../../domain/value_list.dart';
import '../../presentation/row_menu_keys.dart';
import '../../presentation/tracking_links.dart';
import '../../text/native_text_engine.dart';
import '../media_changes.dart';
import '../media_episode_guide.dart';
import '../media_notes.dart';
import '../media_platforms.dart';
import '../media_record.dart';
import '../media_rows.dart' show mediaEntryNotesName, mediaRunNotesName;
import '../media_state.dart';
import '../member_titles.dart' show memberRowTitles;
import 'media_edit_dialogs.dart';
import 'media_menu.dart';
import 'media_note_markdown.dart';
import 'media_show_episodes.dart';
import 'media_platform_picker.dart';
import 'media_ui_common.dart';

/// One catalogue candidate for "Wrong game?" (from the host's catalogue
/// search): linking writes the manual `ids.<key>` = [id].
class MediaCatalogPick {
  const MediaCatalogPick({
    required this.key,
    required this.id,
    required this.title,
    this.year,
    this.label,
  });

  /// The `ids` key: `igdb` or `tmdb`.
  final String key;
  final String id, title;
  final int? year;

  /// "Remake", "Remaster", "Show", "Movie"…
  final String? label;
}

/// Searches the catalogue for [query] on behalf of [entry]; null while no
/// key is set or offline.
typedef MediaCatalogSearch =
    Future<List<MediaCatalogPick>?> Function(String query, MediaEntry entry);

/// An entry's page (design/media.md §11 "Entry page"): the viewing person's
/// playthrough first, then next playthrough, add-ons, notes, lists, owned
/// copies, earlier playthroughs, details with their sources, and the
/// outside sources' own records.
///
/// Rebuild it with each published state (e.g. inside `MediaStoreBuilder`).
class MediaEntryPage extends StatefulWidget {
  const MediaEntryPage({
    super.key,
    required this.state,
    required this.entryId,
    required this.person,
    required this.people,
    required this.onApply,
    required this.onOpenList,
    this.section,
    this.playthroughId,
    this.coverImage,
    this.searchCatalog,
    this.onOpenLink,
    this.onBack,
    this.textEngine,
    this.episodes,
    this.onOpenEntry,
    this.undo,
    this.offerUndo,
  });
  final MediaState state;
  final String entryId;

  /// Takes back the section's latest action (in ⋮), or null.
  final MediaPageUndo? undo;

  /// Shows a brief notice with Undo for the action just written with this
  /// label (one tap marks an episode, so taking it back is one tap too).
  final void Function(String label)? offerUndo;

  /// Opens another entry's page (an episode that is an entry of its own).
  final void Function(String entry)? onOpenEntry;

  /// Where a show's seasons and episodes come from (null: only what the
  /// workspace has).
  final MediaEpisodeSource? episodes;

  /// The person this device opens as.
  final String person;

  /// Household people by ID.
  final Map<String, String> people;
  final MediaWrite onApply;
  final MediaOpenList onOpenList;

  /// Scroll to this part on open (the list's add-ons link).
  final MediaEntrySection? section;

  /// Scroll to this running playthrough on open (an In progress, Ongoing or
  /// slot row of a game with several runs going).
  final String? playthroughId;
  final MediaCoverImage? coverImage;

  /// "Wrong game?" is offered only with a search.
  final MediaCatalogSearch? searchCatalog;

  /// Opens a link-out (HLTB, MC) outside the app.
  final void Function(Uri)? onOpenLink;
  final VoidCallback? onBack;

  /// The shared text engine notes saves use (design/media.md §2 "Notes").
  final NativeTextEngine? textEngine;

  @override
  State<MediaEntryPage> createState() => _MediaEntryPageState();
}

class _MediaEntryPageState extends State<MediaEntryPage>
    with MediaShowEpisodes<MediaEntryPage> {
  @override
  MediaEpisodeSource? get episodeSource => widget.episodes;
  @override
  String get episodePerson => widget.person;
  @override
  Map<String, String> get episodePeople => widget.people;
  @override
  MediaWrite get episodeWrite =>
      (label, plan) => _apply(label, plan, offer: true);
  @override
  void openEpisodeEntry(String id) => widget.onOpenEntry?.call(id);

  final _addonsKey = GlobalKey();

  /// Playthroughs whose long notes are shown whole (for this visit).
  final _openNotes = <String>{};

  /// Each running playthrough's section after the first, by ID.
  final _runKeys = <String, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    final target = widget.section == MediaEntrySection.addons
        ? _addonsKey
        : widget.playthroughId == null
        ? null
        : _runKeys.putIfAbsent(widget.playthroughId!, GlobalKey.new);
    if (target != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // The first run sits under the header already: no key, no scroll.
        final c = target.currentContext;
        if (c != null && c.mounted) {
          Scrollable.ensureVisible(c, duration: Duration.zero);
        }
      });
    }
  }

  MediaState get s => widget.state;
  String get me => widget.person;
  String get today => s.today;
  String _name(String id) => widget.people[id] ?? 'Someone';

  void _back() =>
      widget.onBack != null ? widget.onBack!() : Navigator.of(context).pop();

  Future<void> _apply(
    String label,
    List<MediaChange> Function(MediaState) plan, {
    bool offer = false,
  }) async {
    final offerUndo = offer ? widget.offerUndo : null;
    try {
      await widget.onApply(label, plan);
      offerUndo?.call(label);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$label failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = s.entries[widget.entryId];
    if (e == null || e.deleted) {
      return Scaffold(
        appBar: AppBar(leading: BackButton(onPressed: _back)),
        body: const Center(child: Text('This entry was deleted')),
      );
    }
    final actives = e.activesOf(me);
    final active = actives.firstOrNull;
    final planned = e.plannedOf(me);
    final offered = e.offeredAddons(today);
    final lists = s.listsOf[e.id] ?? const <MediaList>[];
    final earlier = [
      for (final p in e.playthroughs.reversed)
        if ((p.state == 'finished' || p.state == 'dropped') && p.involves(me))
          p,
    ];
    // What a source says of someone else's play isn't on this page.
    final outside = <String>{
      for (final bySource in e.autoBySource.values)
        for (final k in bySource.keys)
          if (!mediaOwnSources.contains(k) &&
              s.sources.containsKey(k) &&
              e.concerns(k, me))
            k,
    }.toList()..sort();

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _back),
        titleSpacing: 0,
        title: MediaBarTitle(e.title, onCut: _setTitleCut),
        actions: [
          PopupMenuButton<String>(
            key: const ValueKey('media-entry-menu'),
            tooltip: 'More',
            onSelected: (v) => v == 'undo' ? widget.undo?.run() : _menu(e, v),
            itemBuilder: (_) => [
              if (widget.undo case final undo?) mediaUndoItem(undo),
              for (final (value, label) in _menuItems(e))
                PopupMenuItem(
                  key: ValueKey('media-entry-menu-$value'),
                  value: value,
                  child: Text(label),
                ),
            ],
          ),
        ],
      ),
      // Menus open where the row was pressed (rc.8: anchored popovers).
      body: Listener(
        onPointerDown: (p) => MediaMenuAnchor.set(p.position),
        child: ListView(
          key: const ValueKey('media-entry-body'),
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            _header(e, lists, active),
            if (e.needsMatch) ..._chooseMatch(e),
            if (e.linkGone) _linkGone(e),
            ..._yourPlaythrough(e, actives),
            if (planned != null &&
                e.activeWith(me, planned.companyKey(me)!) == null)
              ..._next(e, planned),
            if (offered.isNotEmpty || s.addonsOf.containsKey(e.id))
              ..._addons(e, offered),
            // The entry's own notes, under a name that says so: a run's are
            // in its section (requests 2026-12-14: one Notes button under the
            // run "seems a little confusing"; 2026-12-23: both).
            _heading(mediaEntryNotesName(e.type)),
            if (e.notesText.isNotEmpty)
              MediaNoteTile(
                key: const ValueKey('media-entry-notes'),
                text: e.notesText,
                onTap: () => _note(e),
                onOpenLink: widget.onOpenLink,
              )
            else
              ListTile(
                key: const ValueKey('media-entry-note'),
                leading: const Icon(Icons.note_add_outlined),
                title: Text(_addNotes(mediaEntryNotesName(e.type))),
                onTap: () => _note(e),
              ),
            if (lists.isNotEmpty) ...[
              _heading('Lists'),
              for (final l in lists)
                () {
                  final p = s.progressFor(l, me);
                  void menu() => _listMenu(e, l);
                  return RowMenuKeys(
                    onMenu: menu,
                    child: ListTile(
                      key: ValueKey('media-entry-list-${l.id}'),
                      title: Text(l.name),
                      trailing: Text(
                        '${p.done} of ${p.total}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      onTap: () => widget.onOpenList(l.id),
                      onLongPress: menu,
                    ),
                  );
                }(),
            ],
            if (canUnfold(s, e)) ...[
              _heading('Episodes', key: const ValueKey('media-entry-episodes')),
              for (final (key, line) in episodeLines(s, e, openNext: true))
                KeyedSubtree(
                  key: ValueKey('media-entry-episode-$key'),
                  child: line(),
                ),
            ],
            if (e.ownedCopies.isNotEmpty) ...[
              _heading('Owned'),
              for (final o in e.ownedCopies) _ownedRow(e, o),
            ],
            if (earlier.isNotEmpty) ...[
              _heading(
                mediaWatchType(e.type) ? 'Viewings' : 'Earlier playthroughs',
              ),
              for (final p in earlier) _earlierRow(e, p),
            ],
            ..._details(e),
            if (outside.isNotEmpty) ...[
              _heading('Synced from'),
              for (final k in outside) _SourceCard(s.sources[k]!),
            ],
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------- header

  /// The app bar cuts the title: [_header] shows it whole.
  bool _titleCut = false;
  void _setTitleCut(bool cut) {
    if (mounted && cut != _titleCut) setState(() => _titleCut = cut);
  }

  Widget _header(MediaEntry e, List<MediaList> lists, MediaPlaythrough? a) {
    final theme = Theme.of(context);
    final released = e.released;
    final platforms = e.list('platforms');
    final line1 = [
      if (released != null)
        mediaReleased(released, today)
            ? released.substring(0, 4)
            : mediaDate(released),
      // Short labels (`PC · PS4 · Switch`) where IGDB's list knows them.
      if (platforms.isNotEmpty)
        joinValues(
          platforms.map((n) => MediaPlatforms.byName(n)?.short ?? n),
          limit: 3,
        ),
    ].join(' · ');
    final dev = joinValues(e.list('developers'), limit: 2);
    final genres = joinValues(e.list('genres'), limit: 2);
    final firstList = lists.where((l) => l.kind == 'Series').firstOrNull;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MediaCover(
            entry: e,
            coverImage: widget.coverImage,
            width: 84,
            large: true,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The whole title when the app bar cuts it (rc.9).
                if (_titleCut)
                  MediaFullTitle(
                    e.title,
                    key: const ValueKey('media-entry-full-title'),
                    padding: const EdgeInsets.only(bottom: 4),
                  ),
                if (line1.isNotEmpty) Text(line1),
                if (dev.isNotEmpty) Text(dev),
                if (genres.isNotEmpty) Text(genres),
                if (e.partOf != null) Text(e.partOf!),
                if (s.gameOfAddon(e) case final game?)
                  InkWell(
                    key: const ValueKey('media-entry-addon-of'),
                    onTap: widget.onOpenEntry == null
                        ? null
                        : () => widget.onOpenEntry!(game.id),
                    child: Text(
                      'Add-on of ${game.title}',
                      style: TextStyle(color: theme.colorScheme.primary),
                    ),
                  ),
                if (firstList != null)
                  InkWell(
                    onTap: () => widget.onOpenList(firstList.id),
                    child: Text(
                      firstList.name,
                      style: TextStyle(color: theme.colorScheme.primary),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _heading(String text, {Key? key, Widget? trailing}) => Padding(
    key: key,
    padding: const EdgeInsets.fromLTRB(16, 20, 8, 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );

  /// "<source> · automatic" under an automatic value (null when manual or
  /// absent).
  String? _sourceLine(MediaEntry e, String field) =>
      _sourcesLine(e.sourcesOf(field));

  String? _sourcesLine(List<String> sources) {
    if (sources.isEmpty) return null;
    return '${sources.map((k) => mediaSourceName(s, k)).join(' + ')} · automatic';
  }

  // ------------------------------------------------------- choose match

  List<Widget> _chooseMatch(MediaEntry e) {
    final key = e.sourcesOf('matches').firstOrNull == 'tmdb' ? 'tmdb' : 'igdb';
    return [
      _heading('Choose match'),
      // Poster, year · film or show · votes, one line of overview, most
      // voted first (rc.8: namesakes looked identical by name and year).
      for (final m in e.matches)
        ListTile(
          key: ValueKey('media-match-${m.id}'),
          leading: key == 'tmdb' || m.cover != null
              ? MediaCover.of(
                  title: m.name,
                  cover: m.cover,
                  coverImage: widget.coverImage,
                )
              : null,
          title: Text(m.name),
          // The facts wrap as they need; the overview always keeps a line
          // of its own (rc.8 review: at 200% wrapped votes pushed it out).
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                [
                  if (m.released != null) m.released!.substring(0, 4),
                  ?(m.label ??
                      _typeLabel(m.gameType) ??
                      _tmdbKind(key == 'tmdb' ? m.id : null)),
                  if (m.platforms.isNotEmpty) joinValues(m.platforms, limit: 3),
                  if (key == 'tmdb' && m.ratings != null)
                    m.ratings == 1 ? '1 vote' : '${_count(m.ratings!)} votes',
                ].join(' · '),
              ),
              if (m.overview case final o?)
                Text(
                  o,
                  key: ValueKey('media-match-overview-${m.id}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
          isThreeLine: m.overview != null,
          onTap: () => _apply(
            'Link ${e.title}',
            (st) => [
              ?editEntryChange(
                st,
                e.id,
                manual: {
                  'ids': {key: m.id},
                },
              ),
            ],
          ),
        ),
    ];
  }

  /// `Film` / `Show` from a TMDB id (`movie:…` / `tv:…`).
  String? _tmdbKind(String? id) => id == null
      ? null
      : id.startsWith('movie')
      ? 'Film'
      : id.startsWith('tv')
      ? 'Show'
      : null;

  /// 6065 → `6,065`.
  String _count(int n) => n.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );

  /// The linked title is gone from TMDB (rc.8 item 6): say so, and offer
  /// the relink search when there is one.
  /// With large text "Find it" drops below the message so the message
  /// keeps the width (rc.8 review).
  Widget _linkGone(MediaEntry e) {
    final find = widget.searchCatalog == null
        ? null
        : TextButton(
            key: const ValueKey('media-entry-link-gone-relink'),
            onPressed: () => _wrongGame(e),
            child: const Text('Find it'),
          );
    final large = MediaQuery.textScalerOf(context).scale(10) > 13;
    final tile = ListTile(
      key: const ValueKey('media-entry-link-gone'),
      leading: Icon(Icons.link_off, color: Theme.of(context).colorScheme.error),
      title: const Text('TMDB no longer has this title'),
      subtitle: const Text('Its details and pictures can\'t update.'),
      trailing: large ? null : find,
    );
    if (!large || find == null) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        tile,
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 56, end: 16),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: find,
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------- your playthrough

  String _withText(MediaPlaythrough p, {bool watch = false}) {
    final others = [
      for (final w in p.who)
        if (w != me) _name(w),
    ];
    final watchers = [
      for (final w in p.watchers)
        if (w != me) _name(w),
    ];
    final outside = (p.withText ?? '').trim();
    // The same words as the Start chooser and In progress
    // (mediaCompanyLabel).
    if (others.isNotEmpty || outside.isNotEmpty) {
      return mediaCompanyLabel(MediaCompany.together, [
        ...others,
        if (outside.isNotEmpty) outside,
      ], watch: watch);
    }
    if (!p.who.contains(me)) {
      return mediaCompanyLabel(MediaCompany.watching, [...p.who.map(_name)]);
    }
    if (watchers.isNotEmpty) {
      return mediaCompanyLabel(MediaCompany.watched, watchers);
    }
    return mediaCompanyLabel(MediaCompany.solo, const [], watch: watch);
  }

  List<Widget> _sourceRows(MediaEntry e) {
    final o = e.objectives;
    final shows = e.type != 'Game' && e.episodes != null;
    // A first viewing going counts what they have watched in it; a rewatch,
    // or one a list has them on, has its own line. A season's page says it of
    // its show's.
    final going = shows ? s.viewingOf(e, me) : null;
    final rewatch = going != null && going.rewatch.contains(me);
    final viewing = rewatch ? null : going;
    final counts = viewing == null ? null : s.watchedNow(e, me);
    // Someone in it who has watched more than all of them have; everyone else,
    // whatever they watched.
    int? own(String p) {
      if (!viewing!.run.involves(p)) return e.watched[p];
      final n = viewing.of(p).where((x) => !x.startsWith('s0e')).length;
      return n > counts!.watched ? n : null;
    }

    final pass = shows && going == null ? s.passOf(e, me) : null;
    final again = rewatch || pass != null;
    // Of the others watching it again with them, all they ever watched says
    // nothing: only who is ahead.
    int? watchedBy(String p) {
      if (p == me || !again) return e.watched[p];
      final int n;
      if (rewatch && going.run.involves(p)) {
        n = going.of(p).where((x) => !x.startsWith('s0e')).length;
      } else if (pass != null && pass.people.contains(p)) {
        n = s.passOf(e, p)?.watched ?? 0;
      } else {
        return e.watched[p];
      }
      return n > (s.watchedNow(e, me)?.watched ?? 0) ? n : null;
    }

    return [
      if (o != null)
        _Line(
          label: o.label,
          value: switch (o.open) {
            <= 0 => 'None open',
            1 => '1 objective open',
            _ => '${o.open} objectives open',
          },
          source:
              e
                      .sourcesOf('objectives')
                      .map((k) => mediaSourceName(s, k))
                      .join() ==
                  o.label
              ? 'automatic'
              : _sourceLine(e, 'objectives'),
        ),
      // The latest of the sources, the person's date and my playthroughs'
      // ends and starts; the line under it says which (none for my date).
      // For films and shows a finished or stopped viewing is already
      // listed under Viewings with its date (rc.8 review: not twice).
      if (e.lastPlayedOf(me) case final played?
          when !(mediaWatchType(e.type) &&
              (played.from == MediaPlayedFrom.finished ||
                  played.from == MediaPlayedFrom.dropped)))
        _Line(
          key: const ValueKey('media-entry-field-lastPlayed'),
          label: mediaWatchType(e.type) ? 'Last watched' : 'Last played',
          value: mediaDate(played.date, today: today),
          source: switch (played.from) {
            MediaPlayedFrom.source =>
              '${played.sources.map((k) => mediaSourceName(s, k)).join(' + ')}'
                  ' · automatic',
            MediaPlayedFrom.finished =>
              mediaWatchType(e.type) ? 'watched' : 'playthrough finished',
            MediaPlayedFrom.dropped =>
              mediaWatchType(e.type)
                  ? 'stopped watching'
                  : 'playthrough dropped',
            MediaPlayedFrom.started =>
              mediaWatchType(e.type)
                  ? 'started watching'
                  : 'playthrough started',
            MediaPlayedFrom.person => null,
          },
          onTap: () => _editField(e, 'Last played', 'lastPlayed'),
        ),
      if (e.playMinutesOf(me) case final minutes?)
        _Line(
          key: const ValueKey('media-entry-field-playMinutes'),
          label: 'Hours',
          value: mediaHours(minutes),
          source: _sourcesLine(e.playMinutesSources(me)),
          onTap: () => _editField(e, 'Hours', 'playMinutes'),
        ),
      // A rewatch counts its own episodes (rc.8): the lifetime counts stay
      // below it.
      if (rewatch)
        _Line(
          key: const ValueKey('media-entry-rewatch-count'),
          label: 'This rewatch',
          value:
              '${s.watchedNow(e, me)?.watched ?? 0} of ${e.episodes} episodes',
        )
      else if (s.passOf(e, me) case final pass?)
        _Line(
          key: const ValueKey('media-entry-rewatch-count'),
          label: 'This rewatch',
          value: '${s.watchedNow(e, me)?.watched} of ${pass.total} episodes',
          source: [
            if (!pass.whole)
              pass.from.episode == 1
                  ? 'from Season ${pass.from.season}'
                  : 'from S${pass.from.season}E${pass.from.episode}',
            'since ${mediaDate(pass.since, today: today)}',
          ].join(', '),
        ),
      if (counts != null) ...[
        if (counts.watched > 0 || e.watched[me] != null)
          _Line(
            key: ValueKey('media-entry-episodes-$me'),
            label: viewing!.run.everyone.any((p) => own(p) != null)
                ? 'Together'
                : 'Progress',
            value: '${counts.watched} of ${e.episodes}',
            source: _sourceLine(e, 'watches'),
          ),
        for (final p in [me, ...widget.people.keys.where((k) => k != me)])
          if (own(p) case final n?)
            _Line(
              key: ValueKey('media-entry-episodes-own-$p'),
              label: p == me ? 'You' : _name(p),
              value: '$n of ${e.episodes}',
            ),
      ] else if (shows)
        for (final p in [me, ...widget.people.keys.where((k) => k != me)])
          // In a rewatch it is all of it, as a rule.
          if (watchedBy(p) case final n?
              when !(p == me && again && e.watchedAllBy(me)))
            _Line(
              key: ValueKey('media-entry-episodes-$p'),
              // Beside `This rewatch`: everything they ever watched.
              label: p != me
                  ? _name(p)
                  : again
                  ? 'Ever seen'
                  : 'Progress',
              value: p == me
                  ? '$n of ${e.episodes}'
                  : '$n of ${e.episodes} episodes',
              source: _sourceLine(e, 'watches'),
            ),
    ];
  }

  /// The runs [me] could start that aren't going (every one with
  /// [evenGoing]): Solo, then for each other household person "I play,
  /// X watches", "Together with X", "X plays, I watch" (mediaCompanyLabel).
  List<_Company> _companies(MediaEntry e, {bool evenGoing = false}) {
    final going = {
      if (!evenGoing)
        for (final p in e.activesOf(me)) p.companyKey(me),
    };
    final others = [
      for (final id in widget.people.keys)
        if (id != me) id,
    ];
    final all = <_Company>[
      _Company('Solo', [me], const []),
      for (final o in others) ...[
        _Company(
          mediaCompanyLabel(MediaCompany.watched, [_name(o)]),
          [me],
          [o],
        ),
        _Company(mediaCompanyLabel(MediaCompany.together, [_name(o)]), [
          me,
          o,
        ], const []),
        _Company(
          mediaCompanyLabel(MediaCompany.watching, [_name(o)]),
          [o],
          [me],
        ),
      ],
    ];
    return [
      for (final c in all)
        if (!going.contains(
          mediaCompanyKey(person: me, who: c.who, watchers: c.watchers),
        ))
          c,
    ];
  }

  /// Who a film or show is watched with (rc.8: watching is symmetric, so
  /// "I play, X watches" means nothing there): Just me, or With X.
  List<_Company> _watchCompanies() => [
    _Company('Just me', [me], const []),
    for (final id in widget.people.keys)
      if (id != me) _Company('With ${_name(id)}', [me, id], const []),
  ];

  /// The others of [who], as a sentence names them; empty: nobody else.
  String _othersOf(List<String> who) => [
    for (final p in who)
      if (p != me) _name(p),
  ].join(' and ');

  /// Watched (a film or an episode): one step, asking who with.
  Future<void> _watched(MediaEntry e) async {
    final planned = e.plannedOf(me);
    final c = planned != null
        ? null
        : await _chooseWatchCompany(
            'Watched',
            e.title,
            who: s.waitsWith(e, me),
          );
    if (planned == null && c == null) return;
    if (!mounted) return;
    await _apply(
      'Watched ${e.title}',
      (st) => watchedChanges(st, e.id, person: me, who: c?.who, date: today),
      offer: true,
    );
  }

  void _noEpisodes() => ScaffoldMessenger.of(
    context,
  ).showSnackBar(const SnackBar(content: Text("Couldn't load the episodes")));

  /// Whether Watched all of it waits for episodes still loading: a second tap
  /// would record it twice.
  bool _readingAll = false;

  Future<List<String>?> _allAired(MediaEntry e) async {
    setState(() => _readingAll = true);
    try {
      return await airedEpisodes(s, e);
    } finally {
      if (mounted) setState(() => _readingAll = false);
    }
  }

  /// All of a show or season: a finished viewing today, and every aired
  /// episode it can read, their days not known.
  Future<void> _watchedAll(MediaEntry e) async {
    // A season watched as part of its show: what is left of it in that, today.
    if (s.showViewingOf(e, me) case final part?) {
      final who = part.run.everyone.toList();
      final aired = await _allAired(e);
      if (!mounted) return;
      if (aired == null) return _noEpisodes();
      return _apply(
        'Watched all of ${e.title}'
        '${who.length > 1 ? ' with ${_othersOf(who)}' : ''}',
        (st) => watchChanges(
          st,
          e.id,
          person: me,
          who: who,
          day: today,
          episodes: aired,
          only: (p, x) => !st.ownEpisodes(st.entries[e.id]!, p).contains(x),
        ),
        offer: true,
      );
    }
    // Watched again as a list counts it: what is left of that, today, also
    // beside an earlier viewing that new episodes brought back.
    final going = e.activeOf(me), again = s.passOf(e, me);
    final running =
        e.plannedOf(me) ??
        (again != null && (going?.recorded ?? false) ? null : going);
    final pass = running != null ? null : again;
    // Of a Together list's show it is asked: the other person may be behind.
    final c = running != null || pass?.people.length == 1
        ? _Company('', running?.who ?? pass!.people, const [])
        : await _chooseWatchCompany(
            'Watched all of it',
            e.title,
            who: pass?.people ?? s.marksFor(e, me),
          );
    if (c == null || !mounted) return;
    // Episodes are what is recorded: none can be marked when they can't be
    // read, so nothing is (as "Watched up to here…").
    final aired = await _allAired(e);
    if (!mounted) return;
    if (aired == null) return _noEpisodes();
    if (pass != null) {
      await _apply(
        'Watched all of ${e.title}'
        '${c.who.length > 1 ? ' with ${_othersOf(c.who)}' : ''}',
        (st) => watchChanges(
          st,
          e.id,
          person: me,
          who: c.who,
          day: today,
          episodes: aired,
          // Each what they have left: someone may be ahead, or see it for the
          // first time.
          only: (p, x) => pass.lacks(st.entries[e.id]!, p, x!, on: today),
        ),
        offer: true,
      );
      return;
    }
    final seen = e.watches.map((w) => (w.person, w.episode)).toSet();
    await _apply(
      'Watched all of ${e.title}',
      (st) => watchedAllChanges(
        st,
        e.id,
        person: me,
        who: c.who,
        date: today,
        episodes: [
          for (final x in aired)
            if (c.who.any((p) => !seen.contains((p, x)))) x,
        ],
      ),
      offer: true,
    );
  }

  /// The one action that records watching, by type: a film or an episode
  /// whole, a show its next episode (once its list is read) or all of it.
  List<Widget> _watchButtons(MediaEntry e, {String suffix = ''}) {
    if (e.type != 'Show' && e.type != 'Season') {
      return [
        FilledButton(
          key: ValueKey('media-entry-watched$suffix'),
          onPressed: () => _watched(e),
          child: const Text('Watched'),
        ),
      ];
    }
    final next = nextEpisode(s, e);
    // Done, and no viewing of it going or planned: nothing to add but a
    // rewatch.
    if (next == null &&
        s.doneFor(e, me) &&
        e.activeOf(me) == null &&
        e.plannedOf(me) == null) {
      return const [];
    }
    final all = ValueKey('media-entry-watched-all$suffix');
    final watchedAll = _readingAll ? null : () => _watchedAll(e);
    const label = Text('Watched all of it');
    return next == null
        ? [
            // Not where the next episode's button just was.
            if (canUnfold(s, e))
              OutlinedButton(key: all, onPressed: watchedAll, child: label)
            else
              FilledButton(key: all, onPressed: watchedAll, child: label),
          ]
        : [
            _watchedNextButton(e, next, suffix: suffix),
            OutlinedButton(key: all, onPressed: watchedAll, child: label),
          ];
  }

  Widget _watchedNextButton(
    MediaEntry e,
    String next, {
    required String suffix,
  }) => FilledButton(
    key: ValueKey('media-entry-watched-next$suffix'),
    onPressed: () => watchedNext(s, e, next),
    child: Text('Watched ${next.toUpperCase()}'),
  );

  /// Who a film or show is watched with: the same dialog as Watched up
  /// to… without the counter (rc.8 review: one look for one choice).
  /// [who]: whose viewing it is, chosen to begin with.
  Future<_Company?> _chooseWatchCompany(
    String verb,
    String title, {
    String save = 'Save',
    List<String>? who,
  }) async {
    final choices = _watchCompanies();
    if (choices.length == 1) return choices.single;
    final r = await showDialog<_Company>(
      context: context,
      builder: (d) => _WatchDialog(
        verb: verb,
        title: title,
        companies: choices,
        initial: choices
            .where(
              (c) =>
                  who != null && c.who.any((p) => p != me && who.contains(p)),
            )
            .firstOrNull,
        save: save,
      ),
    );
    return r;
  }

  /// Who a run is with, asked when the household has anyone else.
  Future<_Company?> _chooseCompany(String title, List<_Company> choices) async {
    if (choices.isEmpty) return null;
    if (choices.length == 1) return choices.single;
    return showDialog<_Company>(
      context: context,
      builder: (d) => AlertDialog(
        key: const ValueKey('media-start-company'),
        title: MediaDialogTitle(title),
        scrollable: true,
        contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final c in choices)
              ListTile(
                key: ValueKey('media-start-${c.key(me)}'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text(c.label),
                onTap: () => Navigator.pop(d, c),
              ),
          ],
        ),
        actions: [
          MediaDialogActions(
            end: [mediaButton('Cancel', () => Navigator.pop(d))],
          ),
        ],
      ),
    );
  }

  /// Plan a replay of a game [me] has done: a Next playthrough, with the
  /// company asked like Start (as `media plan`).
  Future<void> _planReplay(MediaEntry e) async {
    final watch = mediaWatchType(e.type);
    final what = s.doneFor(e, me)
        ? (watch ? 'Plan a rewatch of' : 'Plan a replay of')
        : 'Plan';
    final c = watch
        ? await _chooseWatchCompany(what, e.title, save: 'Plan')
        : await _chooseCompany(
            '$what ${e.title}',
            _companies(e, evenGoing: true),
          );
    if (c == null || !mounted) return;
    await _apply(
      '$what ${e.title}',
      (st) => [
        planChange(st, e.id, person: me, who: c.who, watchers: c.watchers),
        // A plan decides no count (rc.12): the backlog row of a game done
        // before waits again by counting from today.
        ...replayRowChanges(st, e.id, person: me, who: c.who, today: today),
      ],
    );
  }

  /// Start a run, asking who it's with when the household has anyone else
  /// (a game can have a solo and a together run at once).
  Future<void> _start(MediaEntry e) async {
    final c = await _chooseCompany('Start ${e.title}', _companies(e));
    if (c == null || !mounted) return;
    await _apply(
      'Start ${e.title}',
      (st) => startChanges(
        st,
        e.id,
        person: me,
        who: c.who,
        watchers: c.watchers,
        started: today,
      ),
    );
  }

  /// A season watched as part of its show drops the show, and says so.
  String _dropLabel(MediaEntry e) =>
      s.watchedAsPartOf(e, me) == null ? 'Drop' : 'Drop show';

  /// Drop [run], or what is watched of [e] without one; the notice says what
  /// was dropped, and for whom.
  Future<void> _drop(MediaEntry e, [MediaPlaythrough? run]) {
    List<MediaChange> plan(MediaState st) => dropChanges(
      st,
      e.id,
      person: me,
      date: today,
      playthroughId: run?.id,
      household: widget.people.keys,
    );
    var label = 'Dropped ${e.title}';
    for (final c in plan(s)) {
      final p = c.value['playthrough'];
      if (p is! Map || p['state'] != 'dropped') continue;
      final x = s.entries[c.subject]!;
      // Those in it, as written or as it was.
      final had = x.playthroughs.where((y) => y.id == p['id']).firstOrNull;
      final who = [
        ...?(p['who'] as List?)?.cast<String>() ?? had?.who,
        ...?(p['watchers'] as List?)?.cast<String>() ?? had?.watchers,
      ];
      label =
          'Dropped ${x.title}'
          '${who.any((y) => y != me) ? ' with ${_othersOf(who)}' : ''}';
    }
    return _apply(label, plan, offer: true);
  }

  List<Widget> _yourPlaythrough(MediaEntry e, List<MediaPlaythrough> runs) {
    final rows = _sourceRows(e);
    if (runs.isEmpty && mediaWatchType(e.type)) {
      // No Start for films and shows (rc.8): record what was watched; a
      // show watched partway is going by itself (MediaState.watchingOf)
      // until they stop (MediaState.watchingNow).
      final planned = e.plannedOf(me);
      // A season they are in the middle of, as part of its show.
      final part = s.showViewingOf(e, me);
      final now = part == null ? null : s.watchedNow(e, me);
      final inside = now != null && now.watched > 0 && now.watched < now.total;
      final watching = part == null ? s.watchingOf(e, me) != null : inside;
      // A season they have seen, where the viewing planned of its show begins.
      final begins = planned == null && !watching && s.doneFor(e, me)
          ? s.nextViewingOf(e, me)
          : null;
      final first = begins == null ? null : nextEpisode(s, e);
      final offered = nextEpisode(s, e);
      final shared = planned == null || s.goesOnWithout(e, me, planned)
          ? s.marksFor(e, me, episode: offered)
          : const <String>[];
      final withOthers = shared.any((p) => p != me);
      final going = s.watchingNow(e, me) != null;
      return [
        if (watching || rows.isNotEmpty) ...[
          _heading(
            inside || part == null && s.watchingNow(e, me) != null
                ? 'Watching now'
                : 'Watched',
          ),
          if (part != null)
            _Line(
              key: const ValueKey('media-entry-who-with'),
              label: 'Who with',
              value: _withText(part.run, watch: true),
            )
          // Nobody started it, yet a mark counts for others too.
          else if (going && withOthers)
            _Line(
              key: const ValueKey('media-entry-who-with'),
              label: 'Who with',
              value: 'With ${_othersOf(shared)}',
            ),
          ...rows,
        ],
        // What waits in the Together backlog, as one they planned.
        if (withOthers &&
            !going &&
            offered != null &&
            part == null &&
            s.plannedWith(e, me) == null) ...[
          _heading('Next viewing'),
          _Line(
            key: const ValueKey('media-entry-next-with'),
            label: 'Who with',
            value: 'With ${_othersOf(shared)}',
          ),
        ],
        _Actions([
          if (first == null &&
              (planned == null || s.goesOnWithout(e, me, planned)))
            ..._watchButtons(e),
          if (watching)
            OutlinedButton(
              key: const ValueKey('media-entry-drop'),
              onPressed: () => _drop(e),
              child: Text(_dropLabel(e)),
            ),
          // Their show's viewing, a list, or a row they share has them
          // watching it already; on their own, the rest can be planned.
          if (planned == null &&
              !(watching && withOthers) &&
              part == null &&
              s.passOf(e, me) == null)
            OutlinedButton(
              key: const ValueKey('media-entry-plan-replay'),
              onPressed: () => _planReplay(e),
              child: Text(s.doneFor(e, me) ? 'Plan a rewatch' : 'Plan'),
            ),
        ]),
        if (first != null) ...[
          _heading('Next viewing'),
          _Line(
            key: const ValueKey('media-entry-next-with'),
            label: 'Who with',
            value: _withText(begins!.viewing.run, watch: true),
          ),
          _Actions([_watchedNextButton(e, first, suffix: '-next')]),
        ],
      ];
    }
    if (runs.isEmpty) {
      final planned = e.plannedOf(me);
      return [
        if (rows.isNotEmpty) ...[
          _heading(e.type == 'Game' ? 'Played' : 'Watched'),
          ...rows,
        ],
        _Actions([
          if (planned == null)
            FilledButton(
              key: const ValueKey('media-entry-start'),
              onPressed: () => _start(e),
              child: const Text('Start'),
            ),
          // A plan holds what's decided before starting: company, goal, the
          // platform meant to be used and why (rc.4: any game, not only a
          // done one).
          if (planned == null)
            OutlinedButton(
              key: const ValueKey('media-entry-plan-replay'),
              onPressed: () => _planReplay(e),
              child: Text(s.doneFor(e, me) ? 'Plan a replay' : 'Plan'),
            ),
        ]),
      ];
    }
    final several = runs.length > 1;
    final another = _companies(e).isNotEmpty;
    return [
      for (final (i, p) in runs.indexed) ...[
        if (i > 0) const Divider(height: 24, indent: 16, endIndent: 16),
        ..._run(
          e,
          p,
          // The first run keeps the plain keys; later ones carry their ID.
          suffix: i == 0 ? '' : '-${p.id}',
          several: several,
          rows: several ? const [] : rows,
        ),
      ],
      if (another)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('media-entry-start-another'),
              onPressed: () => _start(e),
              icon: const Icon(Icons.add),
              label: const Text('Start another run'),
            ),
          ),
        ),
      if (several && rows.isNotEmpty) ...[
        _heading(e.type == 'Game' ? 'Played' : 'Watched'),
        ...rows,
      ],
    ];
  }

  /// One active run: its heading, With, Since, Goal, Slot, [rows], and its
  /// own actions. With [several] runs going the heading names the company
  /// (`Solo`, `Together with Dana`; Ongoing runs add `· Ongoing`) so each
  /// section says which run its Finish belongs to, and there is no With row.
  List<Widget> _run(
    MediaEntry e,
    MediaPlaythrough p, {
    required String suffix,
    required bool several,
    required List<Widget> rows,
  }) {
    final ongoing = p.state == 'ongoing';
    final slots = [
      for (final sl in s.slots)
        if (p.slots.contains(sl.id)) s.view(me).slotLabel(sl, entry: e),
    ];
    final watch = mediaWatchType(e.type);
    final withText = _withText(p, watch: watch);
    final only = s.onlyPlatform(e);
    return [
      if (several)
        KeyedSubtree(
          key: suffix.isEmpty
              ? null
              : _runKeys.putIfAbsent(p.id, GlobalKey.new),
          child: _heading(
            ongoing ? '$withText · Ongoing' : withText,
            key: ValueKey('media-entry-run$suffix'),
            trailing: _editButton(e, p),
          ),
        )
      else ...[
        _heading(
          ongoing
              ? 'Ongoing'
              : !mediaWatchType(e.type)
              ? 'Playing now'
              : s.goingOf(e, me).any((x) => x.id == p.id || p.recorded)
              ? 'Watching now'
              : 'Watched',
          trailing: _editButton(e, p),
        ),
        // Films and shows always say who with (Just me / With Dana).
        if (watch)
          _Line(
            key: ValueKey('media-entry-who-with$suffix'),
            label: 'Who with',
            // Of one that new episodes reopened, as a mark on the page counts.
            value: !p.recorded
                ? withText
                : switch (_othersOf(
                    s.marksFor(e, me, episode: nextEpisode(s, e)),
                  )) {
                    '' => 'Just me',
                    final others => 'With $others',
                  },
          )
        else if (withText != 'Solo')
          _Line(label: 'Company', value: withText),
      ],
      // With a reason the platform gets its own line (the reason under it);
      // otherwise it stays beside the start date.
      if (p.platformReason == null &&
          (p.started != null || p.platform != null || only != null))
        _Line(
          label: 'Since',
          value: [
            if (p.started != null) mediaDate(p.started!, today: today),
            ?p.platformLabel ?? only?.label,
          ].join(' · '),
        )
      else if (p.platformReason != null) ...[
        if (p.started != null)
          _Line(
            label: 'Since',
            value: mediaDate(p.started!, today: today),
          ),
        _platformLine(e, p, suffix: suffix),
      ],
      if (p.goal != null) _Line(label: 'Goal', value: p.goal!),
      if (slots.isNotEmpty) _Line(label: 'Slot', value: joinValues(slots)),
      _runNotes(e, p, suffix: suffix),
      ...rows,
      _Actions([
        if (ongoing)
          FilledButton(
            key: ValueKey('media-entry-set-goal$suffix'),
            onPressed: () => _setGoal(e, p),
            child: const Text('Set a goal'),
          )
        else ...[
          FilledButton(
            key: ValueKey('media-entry-finish$suffix'),
            onPressed: () => _finish(e, p),
            child: const Text('Finish'),
          ),
          OutlinedButton(
            key: ValueKey('media-entry-drop$suffix'),
            onPressed: () => _drop(e, p),
            child: Text(_dropLabel(e)),
          ),
        ],
        // A run's action (rc.8, request 2026-12-14 "Move it out" of the
        // notes editor): a manual last-played date of today; for a show, its
        // next episode.
        if (nextEpisode(s, e) case final next?)
          OutlinedButton(
            key: ValueKey('media-entry-watched-next$suffix'),
            onPressed: () => watchedNext(s, e, next),
            child: Text('Watched ${next.toUpperCase()}'),
          )
        else if (e.type != 'Show' && e.type != 'Season')
          OutlinedButton(
            key: ValueKey('media-entry-played-today$suffix'),
            onPressed: () => _apply(
              '${mediaWatchType(e.type) ? 'Watched' : 'Played'} ${e.title} today',
              (st) => [?playedTodayChange(st, e.id, today, person: me)],
              offer: true,
            ),
            child: Text(
              mediaWatchType(e.type) ? 'Watched today' : 'Played today',
            ),
          ),
      ]),
    ];
  }

  /// A run's own notes, inside its section so they can only be about it
  /// (design/media.md §11 "Playthrough notes"); long ones fold, so Finish
  /// stays in reach. None yet: the row that adds them, if [offer].
  Widget _runNotes(
    MediaEntry e,
    MediaPlaythrough p, {
    required String suffix,
    bool offer = true,
  }) {
    final name = mediaRunNotesName(e.type);
    if (p.notes.isEmpty) {
      return !offer
          ? const SizedBox.shrink()
          : ListTile(
              key: ValueKey('media-entry-run-note$suffix'),
              leading: const Icon(Icons.note_add_outlined),
              title: Text(_addNotes(name)),
              onTap: () => _note(e, run: p),
            );
    }
    return MediaNoteTile(
      key: ValueKey('media-entry-run-notes$suffix'),
      label: name,
      text: p.notes,
      shortLines: 6,
      shortBreaks: true,
      open: _openNotes.contains(p.id),
      onMore: () => setState(
        () => _openNotes.contains(p.id)
            ? _openNotes.remove(p.id)
            : _openNotes.add(p.id),
      ),
      onTap: () => _note(e, run: p),
      onOpenLink: widget.onOpenLink,
    );
  }

  /// `Add game notes`.
  static String _addNotes(String name) =>
      'Add ${name[0].toLowerCase()}${name.substring(1)}';

  /// The platform a run is (or is meant to be) played on, with why under it
  /// ("the PC port is missing the DLC"); tap edits the playthrough.
  Widget _platformLine(
    MediaEntry e,
    MediaPlaythrough p, {
    required String suffix,
  }) => _Line(
    key: ValueKey('media-entry-platform$suffix'),
    label: 'Platform',
    // A reason with no platform (data from before rc.5, when that was
    // possible) says so plainly instead of a dash.
    value: p.platform ?? s.onlyPlatform(e)?.name ?? 'Not set',
    mutedValue: p.platform == null && s.onlyPlatform(e) == null,
    below: p.platformReason,
    onTap: () => _editPlaythrough(e, p),
  );

  List<Widget> _next(MediaEntry e, MediaPlaythrough p) => [
    _heading(
      mediaWatchType(e.type) ? 'Next viewing' : 'Next playthrough',
      trailing: _editButton(e, p),
    ),
    _Line(
      label: mediaWatchType(e.type) ? 'Who with' : 'Company',
      value: _withText(p, watch: mediaWatchType(e.type)),
    ),
    if (p.platform != null ||
        p.platformReason != null ||
        s.onlyPlatform(e) != null)
      _platformLine(e, p, suffix: '-next'),
    if (p.goal != null) _Line(label: 'Goal', value: p.goal!),
    _runNotes(e, p, suffix: '-next', offer: false),
    _Actions([
      // Watching it without the others now: the buttons are up there.
      if (mediaWatchType(e.type)) ...[
        if (!s.goesOnWithout(e, me, p)) ..._watchButtons(e, suffix: '-next'),
      ] else
        FilledButton(
          key: const ValueKey('media-entry-start-next'),
          onPressed: () => _apply(
            'Start ${e.title}',
            (st) => startChanges(st, e.id, person: me, started: today),
          ),
          child: const Text('Start'),
        ),
      OutlinedButton(
        key: const ValueKey('media-entry-remove-next'),
        onPressed: () => _apply(
          'Remove next playthrough of ${e.title}',
          (st) => [
            playthroughChange(st, e.id, {'id': p.id, 'deleted': true}),
          ],
        ),
        child: const Text('Remove'),
      ),
    ]),
  ];

  // ------------------------------------------------------------ add-ons

  /// Every add-on of the game: the offered ones with their switch (play it
  /// with the game or not), then the others that have an entry of their own
  /// (a map pack the catalogue never offers). Line 2 leads with who owns it
  /// where; that and the switch are two separate facts.
  List<Widget> _addons(MediaEntry e, List<MediaCatalogItem> offered) {
    final undecided = s.undecidedAddons(e);
    final entries = {for (final a in offered) a.id: ?s.addonEntry(e, a)};
    final under = {for (final a in entries.values) a.id};
    final others = [
      for (final a in s.addonsOf[e.id] ?? const <MediaEntry>[])
        if (!under.contains(a.id)) a,
    ];
    final titles = memberRowTitles(e.title, [
      for (final a in offered) a.name,
      for (final a in others) a.title,
    ]);
    return [
      _heading(
        undecided.isEmpty
            ? 'Add-ons'
            : 'Add-ons · ${undecided.length} not decided',
        key: _addonsKey,
        trailing: undecided.isEmpty
            ? null
            : TextButton(
                key: const ValueKey('media-addons-leave-off'),
                onPressed: () => _apply(
                  'Leave off add-ons of ${e.title}',
                  (st) => [?leaveAddonsOffChange(st, e.id)],
                ),
                child: const Text('Leave off'),
              ),
      ),
      for (final (i, a) in offered.indexed)
        _addonRow(
          e,
          titles[i],
          offer: a,
          entry: entries[a.id],
          undecided: undecided.contains(a),
        ),
      for (final (i, a) in others.indexed)
        _addonRow(e, titles[offered.length + i], entry: a),
    ];
  }

  /// A tap opens the add-on's own page, or its menu while it has none
  /// (ux-principles 46); the switch is a control of its own.
  Widget _addonRow(
    MediaEntry e,
    String title, {
    MediaCatalogItem? offer,
    MediaEntry? entry,
    bool undecided = false,
  }) {
    // The key of the game's decision. One the catalogue stopped offering
    // keeps the switch of the decision made for it.
    final key = offer?.id ?? entry!.ids['igdb'] ?? entry!.id;
    final decision = e.addonDecisions[key];
    final released = entry?.released ?? offer?.released;
    final line2 = [
      if (entry != null) ..._ownedOn(entry),
      if (released != null)
        mediaReleased(released, today)
            ? released.substring(0, 4)
            : mediaDate(released),
      _typeLabel(entry?.gameType ?? offer?.gameType) ?? 'DLC',
      if (entry != null) ?_playedLine(entry),
      if (undecided) 'not\u00A0decided',
    ].join(' · ');
    return Builder(
      builder: (context) {
        void menu() => _addonMenu(e, title, key, offer, entry);
        final open = entry == null || widget.onOpenEntry == null
            ? () {
                MediaMenuAnchor.setWithin(context);
                menu();
              }
            : () => widget.onOpenEntry!(entry.id);
        return RowMenuKeys(
          onMenu: () {
            MediaMenuAnchor.setFrom(context);
            menu();
          },
          child: ListTile(
            key: ValueKey('media-addon-${offer?.id ?? entry!.id}'),
            title: Text(title),
            subtitle: Text(
              line2,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            trailing: offer == null && decision == null
                ? null
                : Semantics(
                    label: 'Include $title',
                    child: Switch(
                      key: ValueKey('media-addon-switch-$key'),
                      value: decision == 'included',
                      onChanged: (on) => _apply(
                        '${on ? 'Include' : 'Leave off'} ${offer?.name ?? entry!.title}',
                        (st) => addonDecisionChanges(st, e.id, {
                          key: on ? 'included' : 'skipped',
                        }),
                      ),
                    ),
                  ),
            onTap: open,
            onLongPress: menu,
          ),
        );
      },
    );
  }

  /// `Owned on Xbox 360, PC`, then whose the others are (`Dana's on Switch`).
  List<String> _ownedOn(MediaEntry e) {
    final mine = <String>{}, theirs = <String, Set<String>>{};
    for (final o in e.ownedCopies) {
      o.ownedBy(me)
          ? mine.add(o.platformLabel)
          : (theirs[o.person!] ??= {}).add(o.platformLabel);
    }
    return [
      if (mine.isNotEmpty) 'Owned on ${mine.join(', ')}',
      for (final t in theirs.entries)
        "${_name(t.key)}'s on ${t.value.join(', ')}",
    ];
  }

  /// Where the viewer stands with it (`Finished 2012`); null when nowhere.
  String? _playedLine(MediaEntry e) {
    if (e.activesOf(me).isNotEmpty) return 'In progress';
    final last = [
      for (final p in e.playthroughsOf(me))
        if (p.state == 'finished' || p.state == 'dropped') p,
    ].lastOrNull;
    if (last == null) return null;
    final word = last.state == 'finished' ? 'Finished' : 'Dropped';
    return last.finished == null
        ? word
        : '$word ${last.finished!.substring(0, 4)}';
  }

  Future<void> _addonMenu(
    MediaEntry e,
    String title,
    String key,
    MediaCatalogItem? offer,
    MediaEntry? entry,
  ) async {
    final decided = e.addonDecisions.containsKey(key);
    final choice = await showMediaMenu<String>(
      context,
      items: [
        const MediaMenuItem(
          'owned',
          'Add owned copy',
          icon: Icons.add,
          key: ValueKey('media-addon-owned'),
        ),
        // Back to "not decided" (as `media addon --decide X=undecided`).
        if (decided)
          const MediaMenuItem(
            'undecide',
            'Mark not decided',
            icon: Icons.undo,
            key: ValueKey('media-addon-undecide'),
          ),
      ],
    );
    if (!mounted) return;
    switch (choice) {
      case 'owned' when entry != null:
        await _editOwned(entry, null, game: e);
      case 'owned':
        await _ownAddon(e, offer);
      case 'undecide':
        await _apply(
          'Not decided: ${offer?.name ?? entry!.title}',
          (st) => addonDecisionChanges(st, e.id, {key: null}),
        );
    }
  }

  /// A new copy of an add-on of [e]: [offer], or the one named in the dialog.
  Future<void> _ownAddon(MediaEntry e, [MediaCatalogItem? offer]) async {
    final r = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (c) => MediaOwnedDialog(
        title: offer?.name ?? e.title,
        id: newMediaId(),
        addons: offer != null
            ? null
            : {
                ...memberRowTitles(e.title, [
                  for (final a in e.addons) a.name,
                  for (final a in s.addonsOf[e.id] ?? const <MediaEntry>[])
                    a.title,
                ]),
              }.toList(),
        platform: _ownedPlatform(e),
        platforms: MediaPlatformOptions.of(s, e),
        people: widget.people,
        me: me,
      ),
    );
    if (r == null) return;
    final typed = r.remove('addon') as String?;
    final name = typed ?? offer!.name;
    final newId = newMediaId();
    await _apply(
      'Owned copy of $name',
      (st) =>
          ownedAddonChanges(st, e.id, name, r, newId: newId, offer: offer?.id),
    );
  }

  /// Where the viewer owns the game, when that is one platform: an add-on's
  /// copy is on the same.
  MediaPlatformChoice _ownedPlatform(MediaEntry game) =>
      switch (s.copyPlatform(game, me)) {
        final p? => MediaPlatformChoice(p.name, p.igdb),
        null => const MediaPlatformChoice.none(),
      };

  // ------------------------------------------------------------- owned

  /// One copy: `platform · format · store`. A person's copy opens its
  /// editor; a source's copy says where it comes from (`Steam ·
  /// automatic`) under `platform · format` and opens nothing (the store
  /// isn't repeated on line 1). A person's copy that stands for a source's
  /// too shows that store muted (`PC · digital · Steam`). A copy that is
  /// someone else's ends with whose it is (`· Dana's`); the viewer's own
  /// and shared copies say nothing.
  Widget _ownedRow(MediaEntry e, MediaOwned o) {
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final own = o.automatic || (o.via ?? '').trim().isEmpty
        ? null
        : o.via!.trim();
    final fromSource = own == null && !o.automatic ? o.store : null;
    final whose = o.person == null || o.person == me
        ? null
        : "${_name(o.person!)}'s";
    final head = [
      o.platformLabel,
      if (o.format != 'unknown') o.format,
      ?own,
    ].join(' · ');
    return ListTile(
      key: ValueKey('media-entry-owned-${o.id}'),
      onTap: o.automatic ? null : () => _editOwned(e, o),
      title: Text.rich(
        TextSpan(
          text: head,
          children: [
            if (fromSource != null)
              TextSpan(text: ' · $fromSource', style: muted),
            // A no-break space before the dot: a wrapped line never starts
            // with "·" (rc.6 UX review).
            if (whose != null) TextSpan(text: '\u00A0· $whose'),
          ],
        ),
      ),
      subtitle: o.automatic
          ? Text(
              '${mediaSourceName(s, o.source!)} · automatic',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          : null,
    );
  }

  // ----------------------------------------------------------- earlier

  Widget _earlierRow(MediaEntry e, MediaPlaythrough p) {
    final company = mediaCompany(p, me);
    final parts = [
      if (p.state == 'dropped') 'Dropped',
      if (p.state == 'finished' && p.level != 'unknown') p.level,
      // What that run was ("Heroic co-op", "Swordless first quest"): the
      // rc.7 notes migration moved such notes here (design/media.md §2).
      if (p.goal case final g? when g != p.level) g,
      ?p.verdict,
      if (p.minutes != null) mediaHours(p.minutes!),
      ?p.platformLabel,
      if (company != null && company != MediaCompany.solo)
        _withText(p, watch: mediaWatchType(e.type)),
    ];
    return _Line(
      key: ValueKey('media-entry-earlier-${p.id}'),
      label: p.finished == null ? '' : mediaDate(p.finished!, today: today),
      value: parts.isEmpty ? 'Finished' : parts.join(' · '),
      note: p.notes.isEmpty ? null : p.notes,
      onOpenLink: widget.onOpenLink,
      onTap: () => _editPlaythrough(e, p),
    );
  }

  // ----------------------------------------------------------- details

  List<Widget> _details(MediaEntry e) {
    final ids = e.ids;
    Uri? hltb, mc;
    if (ids['hltb'] case final id?) {
      hltb = Uri.parse('https://howlongtobeat.com/game/$id');
    }
    if (ids['metacritic'] case final id?) {
      mc = Uri.tryParse(
        id.startsWith('http')
            ? id
            : 'https://www.metacritic.com/${e.type == 'Game' ? 'game' : (e.type == 'Movie' ? 'movie' : 'tv')}/$id/',
      );
    }
    Widget? link(String label, Uri? uri) =>
        uri == null || widget.onOpenLink == null
        ? null
        : TextButton.icon(
            key: ValueKey('media-link-$label'),
            onPressed: () => widget.onOpenLink!(uri),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.north_east, size: 16),
            label: Text(label),
          );
    Widget line(String label, String field, String value, {Widget? trailing}) =>
        _Line(
          key: ValueKey('media-entry-field-$field'),
          label: label,
          value: value,
          source: _sourceLine(e, field),
          onTap: _fieldKind(field) == null
              ? null
              : () => _editField(e, label, field),
          trailing:
              trailing ??
              (e.isManual(field) && e.autoBySource[field] != null
                  ? TextButton(
                      key: ValueKey('media-use-auto-$field'),
                      onPressed: () => _apply(
                        'Use automatic $label',
                        (st) => [
                          ?editEntryChange(st, e.id, useAuto: [field]),
                        ],
                      ),
                      child: const Text('Use automatic'),
                    )
                  : null),
        );
    final rows = <Widget>[
      if (e.hltbMainMinutes != null)
        line(
          'HLTB main story',
          'hltbMainMinutes',
          mediaHours(e.hltbMainMinutes!),
          trailing: link('HLTB', hltb),
        ),
      if (e.hltb100Minutes != null)
        line('HLTB 100%', 'hltb100Minutes', mediaHours(e.hltb100Minutes!)),
      if (e.metacritic != null)
        line(
          'Critic score',
          'metacritic',
          '${e.metacritic}',
          trailing: link('MC', mc),
        ),
      if (e.released != null)
        line('Released', 'released', mediaDate(e.released!)),
      if (e.list('developers').isNotEmpty)
        line('Developer', 'developers', joinValues(e.list('developers'))),
      if (e.list('publishers').isNotEmpty)
        line('Publisher', 'publishers', joinValues(e.list('publishers'))),
      if (e.list('genres').isNotEmpty)
        line('Genres', 'genres', joinValues(e.list('genres'))),
      if (e.list('platforms').isNotEmpty)
        line('Platforms', 'platforms', joinValues(e.list('platforms'))),
      if (e.versions.isNotEmpty)
        _Line(
          label: 'Version',
          value: e.versionPick?.name ?? 'Original',
          onTap: () => _pickVersion(e),
        ),
      if (e.episodes != null && e.type != 'Game')
        line('Episodes', 'episodes', '${e.episodes}'),
      // A value no source has (an unmatched entry, a game the critics
      // skipped) can be set too: one "Not set" line names them all, each
      // name a button that opens its editor.
      if ([
            for (final (label, field) in _settable(e))
              if (_unset(e, field)) (label, field),
          ]
          case final unset when unset.isNotEmpty)
        _NotSet(
          key: const ValueKey('media-entry-not-set'),
          fields: unset,
          onTap: (label, field) => _editField(e, label, field),
        ),
    ];
    return rows.isEmpty ? const [] : [_heading('Details'), ...rows];
  }

  bool _unset(MediaEntry e, String field) {
    final v = _shown(e, field);
    return v == null || (v is List && v.isEmpty);
  }

  /// The values a person can set on [e] (games: all of them; shows and
  /// movies: the ones that apply), label first.
  List<(String, String)> _settable(MediaEntry e) => [
    if (e.type == 'Game') ...[
      ('Last played', 'lastPlayed'),
      ('Hours', 'playMinutes'),
      // The How Long to Beat times name their source here as on the list
      // rows (`HLTB 19 h`): a bare "100%" chip read as a button (rc.9).
      ('HLTB main story', 'hltbMainMinutes'),
      ('HLTB 100%', 'hltb100Minutes'),
    ],
    ('Critic score', 'metacritic'),
    ('Released', 'released'),
    if (e.type == 'Game') ...[
      ('Developer', 'developers'),
      ('Publisher', 'publishers'),
    ],
    ('Genres', 'genres'),
    if (e.type == 'Game') ('Platforms', 'platforms'),
  ];

  // ------------------------------------------------------------ editing

  Iterable<String> get _household => widget.people.keys;

  bool _inQueue(MediaEntry e, String queue) => s.inQueue(me, queue, e.id);

  /// The ⋮ menu: Edit, Move to Solo for what is shared, the queues, Add to list…, Add owned copy, Wrong game?
  List<(String, String)> _menuItems(MediaEntry e) => [
    ('edit', 'Edit'),
    if (sharedToMove(s, e.id, me) case final shared?)
      ('solo', shared.entry.id == e.id ? 'Move to Solo' : 'Move show to Solo'),
    for (final q in mediaQueues)
      _inQueue(e, q)
          ? ('remove-$q', 'Remove from $q')
          : ('add-$q', 'Add to $q'),
    ('list', 'Add to list…'),
    ('owned', 'Add owned copy'),
    if (e.type == 'Game' && e.addonOf == null)
      ('owned-addon', 'Add owned add-on'),
    if (widget.searchCatalog != null)
      ('relink', mediaWatchType(e.type) ? 'Wrong title?' : 'Wrong game?'),
  ];

  Future<void> _menu(MediaEntry e, String value) async {
    switch (value) {
      case 'edit':
        await _editEntry(e);
      case 'solo':
        final moved = sharedToMove(s, e.id, me)?.entry ?? e;
        await _apply(
          'Moved ${moved.title} to Solo',
          (st) => moveToSoloChanges(
            st,
            moved.id,
            person: me,
            household: _household,
          ),
          offer: true,
        );
      case 'list':
        await _addToList(e);
      case 'owned':
        await _editOwned(e, null);
      case 'owned-addon':
        await _ownAddon(e);
      case 'relink':
        await _wrongGame(e);
      case final v when v.startsWith('add-'):
        final q = v.substring(4);
        await _apply(
          'Add ${e.title} to $q',
          (st) => queueEntryChanges(st, me, q, e.id, household: _household),
        );
      case final v when v.startsWith('remove-'):
        final q = v.substring(7);
        await _apply(
          'Remove ${e.title} from $q',
          (st) => [queueRemoveChange(st, me, q, e.id)],
        );
    }
  }

  Future<void> _editEntry(MediaEntry e) async {
    final r = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (c) => MediaEntryEditDialog(
        entry: e,
        today: today,
        remakeOf: e.remakeOf == null
            ? null
            : switch (s.remakeTarget(e)) {
                null => null,
                final t => switch (t.released) {
                  final r? when r.length >= 4 =>
                    '${t.title} (${r.substring(0, 4)})',
                  _ => t.title,
                },
              },
      ),
    );
    if (r == null) return;
    if (r['delete'] == true) {
      await _apply(
        'Delete ${e.title}',
        (st) => [
          ?editEntryChange(st, e.id, values: {'deleted': true}),
        ],
      );
      if (mounted) _back();
      return;
    }
    final values = r['values'] as Map<String, Object?>;
    final manual = r['manual'] as Map<String, Object?>;
    final useAuto = r['useAuto'] as List<String>;
    if (values.isEmpty && manual.isEmpty && useAuto.isEmpty) return;
    await _apply(
      'Edit ${e.title}',
      (st) => [
        ?editEntryChange(
          st,
          e.id,
          values: values,
          manual: manual,
          useAuto: useAuto,
        ),
      ],
    );
  }

  Widget _editButton(MediaEntry e, MediaPlaythrough p) => IconButton(
    key: ValueKey('media-entry-edit-${p.id}'),
    tooltip: 'Edit',
    icon: const Icon(Icons.edit_outlined, size: 20),
    onPressed: () => _editPlaythrough(e, p),
  );

  /// The viewing person's slots, as pickers show them for [e].
  List<MediaSlotChoice> _slotChoices(MediaEntry e) {
    final view = s.view(me);
    return [
      for (final sl in s.slots)
        if (sl.person == me) (id: sl.id, label: view.slotLabel(sl, entry: e)),
    ];
  }

  Future<void> _editPlaythrough(MediaEntry e, MediaPlaythrough p) async {
    final engine = widget.textEngine;
    final base = MediaNotesBase.ofPlaythrough(s, e.id, p.id);
    final r = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (c) => MediaPlaythroughDialog(
        title: e.title,
        watch: mediaWatchType(e.type),
        plansDay: e.type == 'Show' || e.type == 'Season',
        subtitle: _withText(p, watch: mediaWatchType(e.type)),
        playthrough: p,
        people: widget.people,
        // Slots are consoles and moments for games; a viewing keeps its own.
        slots: mediaWatchType(e.type) && p.slots.isEmpty
            ? const []
            : _slotChoices(e),
        today: today,
        clash: (state, who, watchers, withText) =>
            _clash(e, p.id, state, who, watchers, withText),
        platforms: MediaPlatformOptions.of(s, e),
        suggestedPlatform: switch (s.onlyPlatform(e) ?? s.copyPlatform(e, me)) {
          final x? => (
            MediaPlatformChoice(x.name, x.igdb),
            s.onlyPlatform(e) == null
                ? 'Where you own it'
                : 'The only one it came out on',
          ),
          null => null,
        },
        notesLabel: engine == null ? null : mediaRunNotesName(e.type),
      ),
    );
    if (r == null || r.length < 2) return;
    final notes = r.remove('notes') as String?;
    await _apply(
      r['deleted'] == true
          ? 'Delete ${mediaWatchType(e.type) ? 'viewing' : 'playthrough'} of ${e.title}'
          : 'Edit ${mediaWatchType(e.type) ? 'viewing' : 'playthrough'} of ${e.title}',
      (st) => [
        if (r.length > 1) ...editPlaythroughChanges(st, e.id, r),
        // Merges with edits received while the dialog was open, as the notes
        // editor's save does.
        if (notes != null)
          ...mediaNotesChanges(engine!, base, notes, list: false),
      ],
    );
  }

  /// A person has one running playthrough per company of a game (§3 "Runs
  /// at the same time"): an edit that would make a second one is refused.
  String? _clash(
    MediaEntry e,
    String id,
    String state,
    List<String> who,
    List<String> watchers,
    String? withText,
  ) {
    if (state != 'inProgress' && state != 'ongoing') return null;
    for (final person in {...who, ...watchers}) {
      final key = mediaCompanyKey(
        person: person,
        who: who,
        watchers: watchers,
        withText: withText,
      );
      if (key == null) continue;
      final going = e
          .activesOf(person)
          .any((q) => q.id != id && q.companyKey(person) == key);
      if (going) return 'Already in progress with this company';
    }
    return null;
  }

  /// [game]: the game [e] is an add-on of, for the new copy's platform.
  Future<void> _editOwned(
    MediaEntry e,
    MediaOwned? o, {
    MediaEntry? game,
  }) async {
    final r = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (c) => MediaOwnedDialog(
        title: e.title,
        id: o?.id ?? newMediaId(),
        owned: o,
        platform: game == null
            ? const MediaPlatformChoice.none()
            : _ownedPlatform(game),
        platforms: MediaPlatformOptions.of(s, e),
        people: widget.people,
        me: me,
      ),
    );
    if (r == null || r.length < 2) return;
    await _apply(
      r['deleted'] == true
          ? 'Delete owned copy of ${e.title}'
          : o == null
          ? 'Owned copy of ${e.title}'
          : 'Edit owned copy of ${e.title}',
      (st) => [ownedChange(st, e.id, r)],
    );
  }

  /// How a manual value of [field] is typed; null when the page doesn't
  /// offer one (episode counts come from their source).
  MediaFieldKind? _fieldKind(String field) => switch (field) {
    'lastPlayed' => MediaFieldKind.date,
    'released' => MediaFieldKind.partialDate,
    'playMinutes' ||
    'hltbMainMinutes' ||
    'hltb100Minutes' => MediaFieldKind.hours,
    'metacritic' => MediaFieldKind.score,
    'developers' ||
    'publishers' ||
    'genres' ||
    'platforms' => MediaFieldKind.names,
    _ => null,
  };

  /// A person's value of [field] over what sources report; "Use automatic"
  /// goes back to theirs. Of a game, Last played and Hours are [me]'s own
  /// (design/media.md §3 "Whose play").
  Future<void> _editField(MediaEntry e, String label, String field) async {
    final kind = _fieldKind(field);
    if (kind == null) return;
    final own = switch (field) {
      // A later date set for everyone is the one the page shows.
      'lastPlayed' => switch ((e.ownPlayed(me), e.manual[field] as String?)) {
        (final a?, final b?) => a.compareTo(b) < 0 ? b : a,
        (final a, _) => a,
      },
      'playMinutes' => e.ownMinutes(me),
      _ => null,
    };
    final manual = own != null || e.isManual(field);
    final r = await showDialog<MediaFieldEdit>(
      context: context,
      builder: (c) => MediaFieldDialog(
        title: e.title,
        label: label,
        kind: kind,
        initial: own ?? (manual ? e.manual[field] : _shown(e, field)),
        today: today,
        suggestions: kind == MediaFieldKind.names
            ? _nameSuggestions(field)
            : const [],
        canUseAuto:
            manual &&
            (field == 'lastPlayed'
                ? e.lastPlayedFloor(me) != null
                : field == 'playMinutes'
                ? e.autoBySource[field]?.keys.any((s) => e.playIsOf(s, me)) ==
                      true
                : e.autoBySource[field] != null),
        floor: switch (e.lastPlayedFloor(me)) {
          final f? when field == 'lastPlayed' => (
            date: f.date,
            what: switch (f.from) {
              MediaPlayedFrom.source =>
                '${f.sources.map((k) => mediaSourceName(s, k)).join(' + ')}'
                    ' shows',
              MediaPlayedFrom.finished => 'A playthrough finished',
              MediaPlayedFrom.dropped => 'A playthrough was dropped',
              MediaPlayedFrom.started => 'A playthrough started',
              // The floor never includes the person's own date.
              MediaPlayedFrom.person => 'Your date is',
            },
          ),
          _ => null,
        },
      ),
    );
    if (r == null) return;
    // Emptying the field removes the person's value (there is no "none").
    final useAuto = r.useAuto || r.value == null;
    if (useAuto && !manual) return;
    await _apply(
      useAuto ? 'Use automatic $label' : '$label of ${e.title}',
      (st) => [
        ?switch (field) {
          'lastPlayed' when !mediaWatchType(e.type) => ownPlayedChange(
            st,
            e.id,
            me,
            useAuto ? null : r.value as String,
            household: _household,
          ),
          'playMinutes' => ownMinutesChange(
            st,
            e.id,
            me,
            useAuto ? null : r.value as int,
            household: _household,
          ),
          _ when useAuto => editEntryChange(st, e.id, useAuto: [field]),
          _ => editEntryChange(st, e.id, manual: {field: r.value}),
        },
      ],
    );
  }

  /// Names to offer in a several-value field: the library's values of
  /// [field], most used first; Platforms adds the platform picker's names.
  List<String> _nameSuggestions(String field) {
    final counts = <String, int>{};
    for (final e in s.visible) {
      for (final n in e.list(field)) {
        counts[n] = (counts[n] ?? 0) + 1;
      }
    }
    final names = counts.keys.toList()
      ..sort((a, b) {
        final c = counts[b]!.compareTo(counts[a]!);
        return c != 0 ? c : a.toLowerCase().compareTo(b.toLowerCase());
      });
    if (field == 'platforms') {
      for (final p in MediaPlatforms.alphabetical) {
        if (!counts.containsKey(p.name)) names.add(p.name);
      }
    }
    return names;
  }

  Object? _shown(MediaEntry e, String field) => switch (field) {
    'lastPlayed' => e.lastPlayedOf(me)?.date,
    'released' => e.released,
    'playMinutes' => e.playMinutesOf(me),
    'hltbMainMinutes' => e.hltbMainMinutes,
    'hltb100Minutes' => e.hltb100Minutes,
    'metacritic' => e.metacritic,
    _ => e.list(field),
  };

  Future<void> _addToList(MediaEntry e) async {
    final have = {for (final l in s.listsOf[e.id] ?? const <MediaList>[]) l.id};
    final id = await showDialog<String>(
      context: context,
      builder: (c) => MediaPickDialog(
        title: 'Add to list',
        items: [
          ('new', 'New list…'),
          for (final l in s.lists)
            if (!have.contains(l.id)) (l.id, l.name),
        ],
      ),
    );
    if (id == null || !mounted) return;
    if (id == 'new') {
      final r = await showDialog<MediaListValues>(
        context: context,
        builder: (c) => MediaListDialog(people: widget.people, me: me),
      );
      if (r == null) return;
      final list = newMediaId();
      await _apply(
        'New list ${r.name}',
        (st) => [
          ...createListWithNotes(
            widget.textEngine,
            id: list,
            name: r.name,
            kind: r.kind,
            notes: r.notes,
            owners: r.owners,
          ),
          listChange(
            list,
            members: [
              {'entry': e.id, 'in': true},
            ],
          ),
        ],
      );
      return;
    }
    final name = s.list(id)?.name ?? 'list';
    await _apply(
      'Add ${e.title} to $name',
      (st) => [
        listChange(
          id,
          members: [
            {'entry': e.id, 'in': true},
          ],
        ),
      ],
    );
  }

  /// Long-press a list on the page: only actions that change something
  /// (rule 24), each naming what it acts on: leave the game out of one of
  /// [me]'s runs or include it again (`media run edit --exclude/--include`),
  /// save it for last in a run it is in or put it back in order (rc.11,
  /// `--last/--in-order`), stop counting it in the list (it stays listed)
  /// or count it again, or remove it from the list.
  Future<void> _listMenu(MediaEntry e, MediaList l) async {
    final excluded = l.excluded.any((m) => m.entry.id == e.id);
    final runs = [
      if (!excluded)
        for (final r in s.runsOf(l.id))
          if (r.people.contains(me)) r,
    ]..sort((a, b) => a.queue.compareTo(b.queue));
    bool inRun(MediaRun r) => r.members.any((m) => m.entry.id == e.id);
    final choice = await showMediaMenu<String>(
      context,
      items: [
        // Which plays of this game each run counts (rc.12).
        for (final r in runs)
          ...mediaMemberSinceItems(s, r, e, keyPrefix: 'media-entry-list'),
        for (final r in runs)
          MediaMenuItem(
            'run:${r.id}',
            inRun(r)
                ? 'Leave out of ${r.queue} run'
                : 'Include in ${r.queue} run',
            icon: inRun(r)
                ? Icons.remove_circle_outline
                : Icons.add_circle_outline,
            key: ValueKey('media-entry-list-run-${r.queue}'),
          ),
        for (final r in runs)
          if (inRun(r))
            MediaMenuItem(
              'last:${r.id}',
              r.last.contains(e.id)
                  ? 'Put back in order in ${r.queue} run'
                  : 'Save for last in ${r.queue} run',
              icon: r.last.contains(e.id)
                  ? Icons.format_list_numbered
                  : Icons.low_priority,
              subtitle: r.last.contains(e.id)
                  ? null
                  : 'Stays in the run; Next comes to it once the rest is done',
              key: ValueKey('media-entry-list-last-${r.queue}'),
            ),
        MediaMenuItem(
          'exclude',
          excluded ? 'Count in ${l.name} again' : "Don't count in ${l.name}",
          icon: excluded ? Icons.playlist_add_check : Icons.playlist_remove,
          subtitle: excluded ? null : 'Stays listed; no run includes it',
          key: const ValueKey('media-entry-list-exclude'),
        ),
        MediaMenuItem(
          'remove',
          'Remove from ${l.name}',
          icon: Icons.delete_outline,
          key: const ValueKey('media-entry-list-remove'),
        ),
      ],
    );
    if (choice == null) return;
    if (mediaMemberSinceAction(s, e, choice) case final a?) {
      await _apply(a.label, a.changes);
      return;
    }
    if (choice.startsWith('last:')) {
      final r = runs.firstWhere((r) => r.id == choice.substring(5));
      final saved = r.last.contains(e.id);
      await _apply(
        saved
            ? 'Put ${e.title} back in order in ${r.queue} run'
            : 'Save ${e.title} for last in ${r.queue} run',
        (st) => [
          runChange(
            r.id,
            members: [
              {'entry': e.id, 'last': saved ? null : true},
            ],
          ),
        ],
      );
      return;
    }
    if (choice.startsWith('run:')) {
      final r = runs.firstWhere((r) => r.id == choice.substring(4));
      final going = inRun(r);
      await _apply(
        going
            ? 'Leave ${e.title} out of ${r.queue} run'
            : 'Include ${e.title} in ${r.queue} run',
        (st) => [
          runChange(
            r.id,
            members: [
              {'entry': e.id, 'in': !going},
            ],
          ),
        ],
      );
      return;
    }
    await _apply(
      choice == 'remove'
          ? 'Remove ${e.title} from ${l.name}'
          : excluded
          ? 'Count ${e.title} in ${l.name} again'
          : 'Stop counting ${e.title} in ${l.name}',
      (st) => [
        listChange(
          l.id,
          members: [
            choice == 'remove'
                ? {'entry': e.id, 'in': false}
                : {'entry': e.id, 'excluded': !excluded},
          ],
        ),
      ],
    );
  }

  // ----------------------------------------------------------- dialogs

  Future<void> _finish(MediaEntry e, MediaPlaythrough p) async {
    final verdict = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: MediaDialogTitle('Finish ${e.title}'),
        children: [
          for (final v in const [
            'Loved it',
            'Glad I played it',
            "Wish I'd spent the time elsewhere",
          ])
            SimpleDialogOption(
              key: ValueKey('media-verdict-$v'),
              onPressed: () => Navigator.pop(c, v),
              child: Text(v),
            ),
          SimpleDialogOption(
            key: const ValueKey('media-verdict-none'),
            onPressed: () => Navigator.pop(c, ''),
            child: const Text('No verdict'),
          ),
        ],
      ),
    );
    if (verdict == null) return;
    await _apply(
      'Finish ${e.title}',
      (st) => finishChanges(
        st,
        e.id,
        person: me,
        date: today,
        verdict: verdict.isEmpty ? null : verdict,
        playthroughId: p.id,
      ),
    );
  }

  /// Edits the entry's one notes field (request 2026-12-13: "a single, undated
  /// notes field"), or [run]'s own. The dialog names the field, and the run by
  /// its company. The save builds on the notes as the dialog opened them, so
  /// edits arriving meanwhile are kept.
  Future<void> _note(MediaEntry e, {MediaPlaythrough? run}) async {
    final base = run == null
        ? MediaNotesBase.entry(s, e.id)
        : MediaNotesBase.ofPlaythrough(s, e.id, run.id);
    final name = run == null
        ? mediaEntryNotesName(e.type)
        : mediaRunNotesName(e.type);
    final text = await showDialog<String>(
      context: context,
      builder: (c) => _NoteDialog(
        title: e.title,
        subtitle: run == null
            ? null
            : _withText(run, watch: mediaWatchType(e.type)),
        label: name,
        text: base.text,
      ),
    );
    if (text == null) return;
    if (text == base.text) return;
    final engine = widget.textEngine;
    if (engine == null) return;
    await _apply(
      '$name on ${e.title}',
      (st) => mediaNotesChanges(engine, base, text, list: false),
    );
  }

  Future<void> _setGoal(MediaEntry e, MediaPlaythrough p) async {
    final goal = await showDialog<String>(
      context: context,
      builder: (c) => _GoalDialog(title: e.title),
    );
    if (goal == null || goal.trim().isEmpty) return;
    await _apply(
      'Set a goal for ${e.title}',
      (st) => [
        setGoalChange(
          st,
          e.id,
          person: me,
          goal: goal.trim(),
          playthroughId: p.id,
        ),
      ],
    );
  }

  Future<void> _pickVersion(MediaEntry e) async {
    final pick = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Version'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, ''),
            child: const Text('Original'),
          ),
          for (final v in e.versions)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, v.id),
              child: Text(
                [
                  v.name,
                  if (v.released != null) v.released!.substring(0, 4),
                ].join(' · '),
              ),
            ),
        ],
      ),
    );
    if (pick == null) return;
    await _apply(
      'Version of ${e.title}',
      (st) => [
        ?editEntryChange(
          st,
          e.id,
          manual: {'version': pick.isEmpty ? null : pick},
        ),
      ],
    );
  }

  Future<void> _wrongGame(MediaEntry e) async {
    final pick = await showDialog<MediaCatalogPick>(
      context: context,
      builder: (c) => _RelinkDialog(entry: e, search: widget.searchCatalog!),
    );
    if (pick == null) return;
    await _apply(
      'Link ${e.title}',
      (st) => [
        ?editEntryChange(
          st,
          e.id,
          manual: {
            'ids': {pick.key: pick.id},
          },
        ),
      ],
    );
  }
}

// ------------------------------------------------------------- pieces

/// Plain label of a catalogue game type (null for a main game).
String? _typeLabel(String? type) => switch (type) {
  null || 'main' => null,
  'dlc' => 'DLC',
  'expansion' => 'Expansion',
  'standaloneExpansion' => 'Expansion',
  'remake' => 'Remake',
  'remaster' => 'Remaster',
  'port' => 'Port',
  'episode' => 'Episode',
  'season' => 'Season',
  final t => t[0].toUpperCase() + t.substring(1),
};

/// A label/value row; [source] under the value names an automatic value's
/// source.
class _Line extends StatelessWidget {
  const _Line({
    super.key,
    required this.label,
    required this.value,
    this.source,
    this.trailing,
    this.onTap,
    this.mutedValue = false,
    this.below,
    this.note,
    this.onOpenLink,
  });
  final String label, value;
  final String? source;

  /// Longer text under the whole line at full width from the left margin
  /// (a platform's reason): in the value column it ran 2-3 words a line at
  /// 200% (rc.5 UX review; ux-principles 40).
  final String? below;

  /// A playthrough's notes, formatted, under the whole line like [below].
  final String? note;
  final void Function(Uri)? onOpenLink;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// The value is a placeholder (`Not set`), shown muted.
  final bool mutedValue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          // The label sits on the value's first line (baseline), so a
          // value with a line under it or one that wraps doesn't leave
          // the label floating in the middle (rc.4 nit).
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              SizedBox(
                // Grows with large text (to 140%; a long label takes two lines) so
                // "Developer" isn't cut and the value keeps room.
                width: MediaQuery.textScalerOf(
                  context,
                ).clamp(minScaleFactor: 1, maxScaleFactor: 1.4).scale(112),
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      value,
                      style: mutedValue
                          ? theme.textTheme.bodyLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            )
                          : theme.textTheme.bodyLarge,
                    ),
                    if (source != null) Text(source!, style: muted),
                  ],
                ),
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: below == null && note == null
            ? row
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  row,
                  if (below != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, right: 8),
                      child: Text(below!, style: muted),
                    ),
                  if (note != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, right: 8),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: mediaNoteMaxWidth,
                          ),
                          child: MediaNoteText(
                            note!,
                            onOpenLink: onOpenLink,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

/// The values nobody has set, on one line: "Not set" and each name as a
/// small button opening its editor (instead of a "—" line per value).
class _NotSet extends StatelessWidget {
  const _NotSet({super.key, required this.fields, required this.onTap});
  final List<(String, String)> fields;
  final void Function(String label, String field) onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = Text(
      'Not set',
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final names = Wrap(
      children: [
        for (final (label, field) in fields)
          TextButton(
            key: ValueKey('media-entry-field-$field'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: () => onTap(label, field),
            // One name never breaks over two lines, where its last word
            // read as a field of its own (rc.9 review): it moves to the
            // next line whole.
            child: Text(label, softWrap: false),
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final labelWidth = MediaQuery.textScalerOf(
            context,
          ).clamp(minScaleFactor: 1, maxScaleFactor: 1.4).scale(112);
          // The widest name has to fit beside the label; otherwise (large
          // text on a phone) the names go on the lines below it, full width.
          var widest = 0.0;
          for (final (name, _) in fields) {
            final painter = TextPainter(
              text: TextSpan(text: name, style: theme.textTheme.labelLarge),
              textScaler: MediaQuery.textScalerOf(context),
              textDirection: TextDirection.ltr,
              maxLines: 1,
            )..layout();
            if (painter.width > widest) widest = painter.width;
            painter.dispose();
          }
          if (widest + 16 > constraints.maxWidth - labelWidth - 8) {
            return Column(
              key: const ValueKey('media-entry-not-set-stacked'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(padding: const EdgeInsets.only(top: 10), child: label),
                names,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: labelWidth,
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: label,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: names),
            ],
          );
        },
      ),
    );
  }
}

/// A row of an entry page's actions: one height and shape for every button
/// in it (rc.8, request 2026-12-14: "These buttons look a little wonky,
/// no?": the filled one took the app's 48 dp touch height, the outlined
/// ones Material's 40), the first one filled. The density is pinned too
/// (rc.9, request 2026-12-18 on Windows: "Didn't we already normalize these
/// button sizes?"): a desktop theme defaults to compact density, which took
/// 8 dp off the outlined buttons while the app's filled style keeps
/// standard. A row with no buttons takes no space.
class _Actions extends StatelessWidget {
  const _Actions(this.buttons);
  final List<Widget> buttons;

  static const _size = WidgetStatePropertyAll(Size(64, 48));

  @override
  Widget build(BuildContext context) {
    if (buttons.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: (theme.outlinedButtonTheme.style ?? const ButtonStyle())
              .copyWith(
                minimumSize: _size,
                visualDensity: VisualDensity.standard,
              ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: (theme.filledButtonTheme.style ?? const ButtonStyle())
              .copyWith(
                minimumSize: _size,
                visualDensity: VisualDensity.standard,
              ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Wrap(spacing: 8, runSpacing: 8, children: buttons),
      ),
    );
  }
}

/// An outside source's record, verbatim.
class _SourceCard extends StatelessWidget {
  const _SourceCard(this.source);
  final MediaSource source;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final times = [
      if (source.lastRun != null) 'last run ${mediaTimestamp(source.lastRun!)}',
      if (source.lastChange != null)
        'last change ${mediaTimestamp(source.lastChange!)}',
    ].join(' · ');
    return Card(
      key: ValueKey('media-source-${source.key}'),
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: source.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (times.isNotEmpty) TextSpan(text: ' · $times'),
                ],
              ),
            ),
            for (final t in [source.description, source.schedule, source.notes])
              if ((t ?? '').trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(t!),
                ),
            if ((source.status ?? '').trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(source.status!, style: muted),
              ),
          ],
        ),
      ),
    );
  }
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({
    required this.title,
    required this.label,
    required this.text,
    this.subtitle,
  });
  final String title, label, text;

  /// Which run, for a playthrough's notes.
  final String? subtitle;
  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _text = TextEditingController(text: widget.text);
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _value => _text.text.trimRight();

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: MediaDialogTitle(widget.title, subtitle: widget.subtitle),
    content: TextField(
      key: const ValueKey('media-note-text'),
      controller: _text,
      autofocus: true,
      minLines: 3,
      maxLines: 12,
      keyboardType: TextInputType.multiline,
      // Pasted links lose their tracking parameters (rc.8).
      inputFormatters: const [TrackingLinkFormatter()],
      decoration: InputDecoration(labelText: widget.label),
      onChanged: (_) => setState(() {}),
    ),
    actions: [
      MediaDialogActions(
        end: [
          mediaButton('Cancel', () => Navigator.pop(context)),
          mediaButton(
            'Save',
            _value == widget.text || _value.length > maximumMediaNote
                ? null
                : () => Navigator.pop(context, _value),
            key: const ValueKey('media-note-save'),
            filled: true,
          ),
        ],
      ),
    ],
  );
}

class _GoalDialog extends StatefulWidget {
  const _GoalDialog({required this.title});
  final String title;
  @override
  State<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<_GoalDialog> {
  final _text = TextEditingController();
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: MediaDialogTitle(widget.title, subtitle: 'Goal'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final g in const ['Credits', '100%'])
              ActionChip(
                label: Text(g),
                onPressed: () => Navigator.pop(context, g),
              ),
          ],
        ),
        TextField(
          key: const ValueKey('media-goal-text'),
          controller: _text,
          decoration: const InputDecoration(labelText: 'Goal'),
          onChanged: (_) => setState(() {}),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('media-goal-save'),
        onPressed: _text.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _text.text),
        child: const Text('Set'),
      ),
    ],
  );
}

class _RelinkDialog extends StatefulWidget {
  const _RelinkDialog({required this.entry, required this.search});
  final MediaEntry entry;
  final MediaCatalogSearch search;
  @override
  State<_RelinkDialog> createState() => _RelinkDialogState();
}

class _RelinkDialogState extends State<_RelinkDialog> {
  late final _text = TextEditingController(text: widget.entry.title);
  List<MediaCatalogPick>? _results;
  bool _offline = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final g = ++_generation;
    final r = await widget.search(_text.text.trim(), widget.entry);
    if (!mounted || g != _generation) return;
    setState(() {
      _results = r ?? const [];
      _offline = r == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return AlertDialog(
      title: MediaDialogTitle(
        mediaWatchType(widget.entry.type) ? 'Wrong title?' : 'Wrong game?',
      ),
      contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TextField(
                key: const ValueKey('media-relink-search'),
                controller: _text,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                ),
                onSubmitted: (_) => _run(),
              ),
            ),
            Expanded(
              child: results == null
                  ? const Center(child: CircularProgressIndicator())
                  : results.isEmpty
                  ? Center(child: Text(_offline ? 'Offline' : 'No match'))
                  : ListView(
                      children: [
                        for (final r in results)
                          ListTile(
                            key: ValueKey('media-relink-${r.key}-${r.id}'),
                            title: Text(r.title),
                            subtitle: Text(
                              [?r.year?.toString(), ?r.label].join(' · '),
                            ),
                            selected: widget.entry.ids[r.key] == r.id,
                            onTap: () => Navigator.pop(context, r),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

/// A company to start a run with (the entry page's Start chooser).
class _Company {
  const _Company(this.label, this.who, this.watchers);
  final String label;
  final List<String> who, watchers;

  /// Stable test key: `solo`, `watched-<id>`, `together-<id>`, `watching-<id>`.
  String key(String me) {
    final other = [...who, ...watchers].where((p) => p != me).firstOrNull;
    if (other == null) return 'solo';
    if (who.length >= 2) return 'together-$other';
    return who.contains(me) ? 'watched-$other' : 'watching-$other';
  }
}

/// Who a film or show is watched with, in one look (rc.8 review). Pops the
/// company.
class _WatchDialog extends StatefulWidget {
  const _WatchDialog({
    required this.verb,
    required this.title,
    required this.companies,
    this.initial,
    this.save = 'Save',
  });
  final String verb;
  final String title;
  final List<_Company> companies;

  /// Chosen to begin with; null: the first.
  final _Company? initial;
  final String save;

  @override
  State<_WatchDialog> createState() => _WatchDialogState();
}

class _WatchDialogState extends State<_WatchDialog> {
  late _Company company = widget.initial ?? widget.companies.first;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const ValueKey('media-watch-company'),
      // The action on top, the thing below it, so a long name keeps its
      // own line(s) (rc.8 review: not "Watched up to… Tin La…").
      title: MediaDialogTitle(widget.verb, subtitle: widget.title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.companies.length > 1) ...[
            MediaChoiceField<int>(
              label: 'Who with',
              keyPrefix: 'media-watched-up-to-with',
              value: widget.companies.indexOf(company),
              choices: [
                for (final (i, c) in widget.companies.indexed)
                  (i, c.label, null),
              ],
              onChanged: (i) => setState(() => company = widget.companies[i]),
            ),
          ],
        ],
      ),
      actions: [
        MediaDialogActions(
          end: [
            mediaButton('Cancel', () => Navigator.pop(context)),
            mediaButton(
              widget.save,
              () => Navigator.pop(context, company),
              filled: true,
            ),
          ],
        ),
      ],
    );
  }
}
