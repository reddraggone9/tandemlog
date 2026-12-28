import 'dart:async';

import 'package:flutter/material.dart';

import '../../presentation/row_menu_keys.dart';
import '../list_groups.dart' show mediaEpisodeUnit;
import '../media_changes.dart';
import '../media_episode_guide.dart';
import '../media_state.dart';
import 'media_list_group_rows.dart';
import 'media_menu.dart';
import 'media_ui_common.dart';

/// Read in this visit for an unfolded show: not [done] while reading, then
/// [value], null when it couldn't be read.
class _Read<T> {
  final ended = Completer<T?>();
  T? value;
  bool done = false;
}

/// One episode line: what it is and whether it can be watched yet.
typedef _Episode = ({int number, String? name, String? released});

/// A show's seasons and episodes, and marking them watched (design/media.md
/// §11 "Unfolding a show"), for the pages that show them: a list (under a
/// show's row) and the show's own page. What a page unfolds lasts for its
/// visit.
mixin MediaShowEpisodes<T extends StatefulWidget> on State<T> {
  /// Where seasons and episodes come from (null: only what the workspace
  /// has).
  MediaEpisodeSource? get episodeSource;

  /// The person this device opens as.
  String get episodePerson;

  /// Household people by ID.
  Map<String, String> get episodePeople;
  MediaWrite get episodeWrite;
  void openEpisodeEntry(String id);

  /// The people of the run a page shows, else null: what is marked there
  /// counts for them.
  List<String>? get episodeRunPeople => null;

  /// [entry] was just marked here (a show, when an episode of it was).
  void episodeMarked(String entry) {}

  /// Shows unfolded, by entry; a season as `entry/season`.
  final unfolded = <String>{};
  final _seasons = <int, _Read<List<MediaGuideSeason>>>{};
  final _episodes = <(int, int), _Read<List<MediaGuideEpisode>>>{};

  int? _showOf(MediaEntry e) =>
      e.place == null ? null : int.parse(e.place!.show);

  /// Whether [e] has episodes to show: a show or season the catalogue knows,
  /// or with episodes of its own (entries, or watched ones).
  bool canUnfold(MediaState state, MediaEntry e) =>
      (e.type == 'Show' || e.type == 'Season') &&
      ((e.place != null && (episodeSource?.canLoad ?? false)) ||
          e.watches.any((w) => w.episode != null) ||
          state.episodeEntriesOf(e).isNotEmpty);

  /// The chevron's action for a row, or null when it has nothing to unfold.
  ({bool open, VoidCallback toggle})? episodeFold(
    MediaState state,
    MediaEntry e,
  ) => !canUnfold(state, e)
      ? null
      : (open: unfolded.contains(e.id), toggle: () => _toggle(e.id));

  void _toggle(String key) => setState(() {
    if (!unfolded.remove(key)) unfolded.add(key);
  });

  Future<V?> _read<K, V>(
    Map<K, _Read<V>> into,
    K key,
    Future<V?> Function(MediaEpisodeSource) from,
  ) async {
    final source = episodeSource;
    if (source == null) return null;
    // One under way is waited for (12-28: it passed for one that failed).
    final known = into[key];
    if (known != null) return known.ended.future;
    final read = into[key] = _Read<V>();
    try {
      read.value = await from(source);
    } on Object {
      // Shown as "couldn't load".
    }
    read.done = true;
    read.ended.complete(read.value);
    if (mounted) setState(() {});
    return read.value;
  }

  /// The seasons of [e] as known now: the catalogue's, with any other season
  /// the workspace has episodes of; specials last.
  List<MediaGuideSeason> _seasonsOf(MediaState state, MediaEntry e) {
    final show = _showOf(e);
    final read = show == null ? null : _seasons[show]?.value;
    final own = <int, Set<int>>{};
    for (final (s, n) in _ownEpisodes(state, e).keys) {
      (own[s] ??= {}).add(n);
    }
    final out = {
      for (final s in own.entries)
        s.key: MediaGuideSeason(s.key, s.value.length),
      if (read != null)
        for (final s in read) s.number: s,
    };
    final only = e.place?.season;
    if (only != null) {
      return [out[only] ?? MediaGuideSeason(only, e.episodes ?? 0)];
    }
    int rank(MediaGuideSeason s) => s.number == 0 ? 1 << 30 : s.number;
    return out.values.toList()..sort((a, b) => rank(a).compareTo(rank(b)));
  }

  /// The episodes the workspace itself knows of [e], with their entry when
  /// they have one: Episode entries and watched episodes.
  Map<(int, int), MediaEntry?> _ownEpisodes(MediaState state, MediaEntry e) {
    (int, int) at(String episode) {
      final cut = episode.indexOf('e');
      return (
        int.parse(episode.substring(1, cut)),
        int.parse(episode.substring(cut + 1)),
      );
    }

    return {
      for (final w in e.watches)
        if (w.episode case final x?) at(x): null,
      for (final x in state.episodeEntriesOf(e)) at(x.place!.episode!): x,
    };
  }

  /// The episodes of [season] in order: the catalogue's, and any other the
  /// workspace has (one the catalogue no longer lists is never dropped).
  List<_Episode> _episodesOf(MediaState state, MediaEntry e, int season) {
    final show = _showOf(e);
    final read = show == null ? null : _episodes[(show, season)]?.value;
    final out = <int, _Episode>{
      for (final x in _ownEpisodes(state, e).entries)
        if (x.key.$1 == season)
          x.key.$2: (
            number: x.key.$2,
            name: x.value == null
                ? null
                : mediaEpisodeUnit(state, x.value!)?.rest ?? x.value!.title,
            released: x.value?.released,
          ),
      for (final x in read ?? const <MediaGuideEpisode>[])
        x.number: (number: x.number, name: x.name, released: x.released),
    };
    return out.values.toList()..sort((a, b) => a.number.compareTo(b.number));
  }

  bool _aired(MediaState state, _Episode x) =>
      x.released == null || mediaReleased(x.released!, state.today);

  /// The lines under show or season [e]: its seasons, each opening to its
  /// episodes; a show with one season goes straight to them. Read from the
  /// catalogue when shown, never written. [owners] are a shared list's (each
  /// marked in a column of [markWidth]); [since] the day a run counts from.
  /// [openNext] (the show's own page) keeps every season a row that folds,
  /// and opens the one with the next episode.
  List<(String, Widget Function())> episodeLines(
    MediaState state,
    MediaEntry e, {
    List<String>? owners,
    double markWidth = 72,
    String? since,
    bool openNext = false,
  }) {
    final show = _showOf(e);
    if (show != null) {
      unawaited(
        _read<int, List<MediaGuideSeason>>(
          _seasons,
          show,
          (s) => s.seasons(show),
        ),
      );
      final read = _seasons[show];
      if (read != null && !read.done) {
        return [('loading', () => const MediaEpisodeStatus())];
      }
    }
    (String, Widget Function()) failed(VoidCallback retry) =>
        ('failed', () => MediaEpisodeStatus(onRetry: () => setState(retry)));
    final seasons = _seasonsOf(state, e);
    if (seasons.isEmpty) return [failed(() => _seasons.remove(show))];
    final people = owners ?? [episodePerson];
    final counted =
        episodeRunPeople ??
        (since == null ? _passOf(state, e)?.people : null) ??
        [episodePerson];
    final seen = {
      for (final p in {...people, ...counted})
        // The viewer's own rows say how far everyone in the viewing is; a
        // list's run, how far its people are, who a mark there is for.
        p: owners == null && episodeRunPeople == null
            ? state.shownEpisodes(e, p, since: since)
            : state.ownEpisodes(e, p, since: since),
    };
    final own = state.ownEpisodes(e, episodePerson, since: since);
    final ever = e.episodesWatched(episodePerson, specials: true);
    // What the viewer saw of a season that has no tick now: another time
    // (`seen 2021`, `7 seen 2016–2021`), or without the others (`you 2 of 4`).
    // Kept on one line each.
    String? before(MediaGuideSeason s) {
      final n = _count(ever, s.number), mine = _count(own, s.number);
      if (owners != null ||
          n == 0 ||
          _count(seen[episodePerson]!, s.number) > 0) {
        return null;
      }
      if (mine > 0) return 'you\u00a0$mine\u00a0of\u00a0${s.episodes}';
      final last = <String, String?>{};
      for (final w in e.watches) {
        final x = w.episode;
        if (w.person == episodePerson &&
            x != null &&
            x.startsWith('s${s.number}e')) {
          last.putIfAbsent(x, () => w.day);
        }
      }
      final years = [for (final day in last.values) ?day?.substring(0, 4)]
        ..sort();
      final when = years.length < last.length
          ? 'before'
          : years.first == years.last
          ? years.first
          : '${years.first}–${years.last}';
      return '${n < s.episodes ? '$n\u00a0' : ''}seen\u00a0$when';
    }

    final out = <(String, Widget Function())>[];
    // The episodes of a season row sit behind a line of their own.
    void episodes(MediaGuideSeason season, {required bool deep}) {
      Widget wrap(Widget child) => deep ? MediaGroupRail(child: child) : child;
      final key = (show ?? 0, season.number);
      if (show != null) {
        unawaited(
          _read<(int, int), List<MediaGuideEpisode>>(
            _episodes,
            key,
            (s) => s.episodes(show, season.number),
          ),
        );
        final read = _episodes[key];
        if (read != null && !read.done) {
          out.add((
            'loading-${season.number}',
            () => wrap(const MediaEpisodeStatus()),
          ));
          return;
        }
      }
      final rows = _episodesOf(state, e, season.number);
      if (rows.isEmpty) {
        out.add(failed(() => _episodes.remove(key)));
        return;
      }
      for (final x in rows) {
        final id = 's${season.number}e${x.number}';
        final aired = _aired(state, x);
        final mine = people.indexOf(episodePerson);
        final canMark =
            aired &&
            mine >= 0 &&
            canMarkFrom(state, since) &&
            // A Together run waits for each of its people: seen by the viewer
            // alone, it has their ✓ and the circle (a shared list's column
            // has room for one).
            (owners == null ? counted : [episodePerson]).any(
              (p) => !seen[p]!.contains(id),
            );
        // An unaired episode the workspace knows nothing of has no menu.
        final menu =
            aired ||
                e.watches.any(
                  (w) => w.person == episodePerson && w.episode == id,
                ) ||
                _ownEpisodes(state, e)[(season.number, x.number)] != null
            ? () => _episodeMenu(state, e, season.number, x, since: since)
            : null;
        final title = 'E${x.number}${x.name == null ? '' : ' ${x.name}'}';
        out.add((
          id,
          () => wrap(
            Listener(
              onPointerDown: (p) => MediaMenuAnchor.set(p.position),
              child: GestureDetector(
                excludeFromSemantics: true,
                onSecondaryTapUp: menu == null
                    ? null
                    : (d) {
                        MediaMenuAnchor.set(d.globalPosition);
                        menu();
                      },
                child: Builder(
                  builder: (context) {
                    // With enlarged text the columns, wide enough for a
                    // show's counts, would leave the title a few letters; a
                    // badge with its ✓ or circle needs less.
                    final large =
                        MediaQuery.textScalerOf(context).scale(14) > 20;
                    final column = large && markWidth > 56 ? 56.0 : markWidth;
                    final last = mine == people.length - 1;
                    final open = menu == null
                        ? null
                        : () {
                            MediaMenuAnchor.setWithin(context);
                            menu();
                          };
                    return RowMenuKeys(
                      onMenu: menu == null
                          ? null
                          : () {
                              MediaMenuAnchor.setFrom(context);
                              menu();
                            },
                      child: MediaEpisodeLine(
                        title: title,
                        details: aired ? null : mediaDate(x.released!),
                        dimmed: !aired,
                        marks: _marks(
                          [
                            for (final p in people)
                              (seen[p]!.contains(id) ? 1 : 0, 1),
                          ],
                          people,
                          owners != null,
                          column,
                          open: canMark ? mine : null,
                          own: own.contains(id),
                        ),
                        target: !canMark
                            ? null
                            : (
                                label: 'Mark $title watched today',
                                // Past the circle into the gap before the
                                // next column's mark.
                                end: last
                                    ? 0
                                    : 6 + (people.length - 1 - mine) * column,
                                width: owners == null
                                    ? 56
                                    : column + (last ? 16 : 10),
                                onTap: () => _markToday(state, e, id),
                              ),
                        tapHint: open == null ? null : 'Show menu',
                        onTap: open,
                        onLongPress: open,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ));
      }
    }

    // One season goes straight to its episodes; specials keep a line.
    final regular = [
      for (final s in seasons)
        if (s.number != 0) s,
    ];
    final only = !openNext && (seasons.length == 1 || regular.length == 1)
        ? (regular.firstOrNull ?? seasons.single)
        : null;
    if (openNext && _opened.add(e.id)) {
      final mine = seen[episodePerson] ?? const <String>{};
      final from = _passOf(state, e)?.from.season ?? 0;
      final last = state.lastEpisode(e, episodePerson);
      final left = [
        for (final s in regular.isEmpty ? seasons : regular)
          if (s.number >= from && _count(mine, s.number) < s.episodes) s,
      ];
      final next =
          left
              .where(
                (s) =>
                    last == null ||
                    (season: s.number, episode: s.episodes).isAfter(last) &&
                        mediaReleased(s.released, state.today),
              )
              .firstOrNull ??
          left.firstOrNull;
      if (next != null) unfolded.add('${e.id}/${next.number}');
    }
    if (only != null) episodes(only, deep: false);
    for (final s in seasons) {
      if (s == only) continue;
      final key = '${e.id}/${s.number}';
      final open = unfolded.contains(key);
      out.add((
        's${s.number}',
        () => MediaEpisodeLine(
          title: s.number == 0 ? 'Specials' : 'Season ${s.number}',
          details: [
            s.episodes == 1 ? '1 episode' : '${s.episodes} episodes',
            ?before(s),
          ].join(' · '),
          marks: _marks(
            [for (final p in people) (_count(seen[p]!, s.number), s.episodes)],
            people,
            owners != null,
            markWidth,
          ),
          open: open,
          onTap: () => _toggle(key),
        ),
      ));
      if (open) episodes(s, deep: true);
    }
    return out;
  }

  final _opened = <String>{};

  static int _count(Set<String> seen, int season) =>
      seen.where((x) => x.startsWith('s${season}e')).length;

  /// Reads [season] of [e] if it wasn't yet, for [nextEpisode]; whether it
  /// is known (or can't be).
  bool _seasonRead(MediaEntry e, int season) {
    final show = _showOf(e);
    if (show == null || !(episodeSource?.canLoad ?? false)) return true;
    unawaited(
      _read<(int, int), List<MediaGuideEpisode>>(_episodes, (
        show,
        season,
      ), (x) => x.episodes(show, season)),
    );
    return _episodes[(show, season)]?.done ?? true;
  }

  /// How this person watches [e] again as a list counts it, unless a rewatch
  /// of its own is going.
  MediaPass? _passOf(MediaState state, MediaEntry e) =>
      (state.rewatchOf(e, episodePerson)?.active ?? false)
      ? null
      : state.passOf(e, episodePerson);

  /// The next episode of [e] for this person, once its season is read: the
  /// first aired one they haven't watched (specials aside) after the one they
  /// last did, else, with nothing after it, the first they skipped; from where
  /// they started again; of a viewing they planned, the one it begins with, on
  /// a season's page when that is in the season. Before the last one of a season
  /// the season after it is read too, so the next is known when it is marked.
  String? nextEpisode(MediaState state, MediaEntry e) {
    if (e.type != 'Show' && e.type != 'Season') return null;
    final begins = state.nextViewingOf(e, episodePerson);
    if (begins != null && begins.entry.id != e.id) {
      final id = nextEpisode(state, begins.entry);
      if (id != null && id.startsWith('s${e.place!.season}e')) return id;
    }
    final plan = begins?.entry.id == e.id ? begins!.viewing : null;
    final from = _passOf(state, e)?.from;
    // Of what waits for them together, the first they haven't both seen.
    final row = plan == null ? state.seenByRow(e, episodePerson) : null;
    final last = plan == null && row == null
        ? state.lastEpisode(e, episodePerson)
        : null;
    final seen =
        plan?.seenBy(episodePerson) ??
        row ??
        state.shownEpisodes(e, episodePerson);
    afters:
    for (final after in {last, null}) {
      bool skipped(int season, int episode) =>
          (from != null && from.isAfter((season: season, episode: episode))) ||
          (after != null && !(season: season, episode: episode).isAfter(after));
      final seasons = [
        for (final s in _seasonsOf(state, e))
          if (s.number != 0 && !skipped(s.number, s.episodes)) s,
      ];
      for (final (i, s) in seasons.indexed) {
        final left = s.episodes - _count(seen, s.number);
        if (left <= 0) continue;
        if (!_seasonRead(e, s.number)) return null;
        if (left == 1 && i + 1 < seasons.length) {
          _seasonRead(e, seasons[i + 1].number);
        }
        for (final x in _episodesOf(state, e, s.number)) {
          final id = 's${s.number}e${x.number}';
          if (!seen.contains(id) && !skipped(s.number, x.number)) {
            if (_aired(state, x)) return id;
            // Caught up, but for what was skipped.
            if (after == null) return null;
            continue afters;
          }
        }
        // What is left of it comes before the last one watched.
        if (after == null) return null;
      }
    }
    return null;
  }

  /// Every regular episode of [e] that has aired; null when they can't be
  /// read now.
  Future<List<String>?> airedEpisodes(
    MediaState state,
    MediaEntry e, {
    int? upToSeason,
    int? upToEpisode,
  }) async {
    final show = _showOf(e);
    // What couldn't be read before is asked for again.
    bool failed(_Read<Object>? read) =>
        read != null && read.done && read.value == null;
    if (show != null) {
      if (failed(_seasons[show])) _seasons.remove(show);
      await _read(_seasons, show, (s) => s.seasons(show));
      if (_seasons[show]?.value == null) {
        _seasons.remove(show);
        if (e.place?.season == null) return null;
      }
    }
    final out = <String>[];
    for (final s in _seasonsOf(state, e)) {
      if (upToSeason != 0 && s.number == 0) continue;
      if (upToSeason == 0 && s.number != 0) continue;
      if (upToSeason != null && s.number > upToSeason) continue;
      if (show != null) {
        final key = (show, s.number);
        if (failed(_episodes[key])) _episodes.remove(key);
        final read = await _read(
          _episodes,
          key,
          (x) => x.episodes(show, s.number),
        );
        if (read == null) {
          _episodes.remove(key);
          return null;
        }
      }
      for (final x in _episodesOf(state, e, s.number)) {
        if (!_aired(state, x) ||
            (s.number == upToSeason && x.number > upToEpisode!)) {
          continue;
        }
        out.add('s${s.number}e${x.number}');
      }
    }
    return out;
  }

  /// Whether a watch today counts from [since] (a rewatch asked for on the day
  /// of a watch counts from the next day).
  static bool canMarkFrom(MediaState state, String? since) =>
      since == null || since.compareTo(state.today) <= 0;

  /// Who a mark of [e] here counts for: the people of the run shown, else as
  /// [MediaState.marksFor] says.
  List<String> _watchingWith(
    MediaState state,
    MediaEntry e, [
    String? episode,
  ]) => episodeRunPeople ?? state.marksFor(e, episodePerson, episode: episode);

  static String _label(String episode) => episode.toUpperCase();

  /// The show of [e] before an episode's number, which says the season.
  static String _showName(MediaEntry e) {
    final show = e.type == 'Season'
        ? e.title.replaceFirst(RegExp(r'\s*[:,–—-]?\s*Season \d+$'), '')
        : e.title;
    return show.isEmpty ? e.title : show;
  }

  /// The show or season entry that Episode entry [e] is an episode of: the
  /// one this person is watching, else the show, else the season.
  MediaEntry? _parentOf(MediaState state, MediaEntry e) {
    final parents = [
      for (final x in state.showEntriesOf(e))
        if (x.type == 'Show' ||
            (x.type == 'Season' && x.place!.season == e.place!.season))
          x,
    ];
    return parents
            .where((x) => x.activeOf(episodePerson) != null)
            .firstOrNull ??
        parents.where((x) => x.type == 'Show').firstOrNull ??
        parents.firstOrNull;
  }

  /// What an action on episode [id] of [e] is called; [own] is its entry when
  /// the row is that entry, and says its number as its title does.
  static String _name(
    MediaState state,
    MediaEntry e,
    String? id,
    MediaEntry? own,
  ) {
    if (own == null) return '${_showName(e)} ${_label(id!)}';
    final u = mediaEpisodeUnit(state, own);
    return u != null && u.named
        ? '${u.show} S${u.season}E${u.episode}'
        : own.title;
  }

  /// ` with Dana` when an action counts for others too, so its notice says so.
  String _with(List<String> who) {
    final names = [
      for (final p in who)
        if (p != episodePerson) episodePeople[p] ?? '?',
    ];
    return names.isEmpty ? '' : ' with ${names.join(' and ')}';
  }

  MediaState? _rewatchState;
  final _rewatches = <String, Set<String>?>{};

  /// Episode entry [e] belongs to a show this person is watching again, and
  /// they haven't seen it this time: its show's rows have its circle empty,
  /// so its own row does too. So does a season's of a show whose viewing
  /// hasn't all of it.
  bool rewatchWaits(MediaState state, MediaEntry e) {
    final at = e.place;
    if (e.type == 'Season') {
      final total = e.watchTotal;
      return total != null &&
          state.showViewingOf(e, episodePerson) != null &&
          _count(switch (episodeRunPeople) {
                final people? => state.episodesOf(e, people),
                null => state.shownEpisodes(e, episodePerson),
              }, at!.season!) <
              total;
    }
    if (e.type != 'Episode' || at?.episode == null) return false;
    if (!identical(state, _rewatchState)) {
      _rewatchState = state;
      _rewatches.clear();
    }
    final seen = _rewatches.putIfAbsent('${at!.show}/${at.season}', () {
      final parent = _parentOf(state, e);
      if (parent == null) return null;
      final again = state.rewatchOf(parent, episodePerson);
      // With no start day nothing says what belongs to it.
      if (again?.active == true && again!.started == null) return null;
      return state.viewingOf(parent, episodePerson) != null ||
              state.passOf(parent, episodePerson) != null
          ? switch (episodeRunPeople) {
              final people? => state.episodesOf(parent, people),
              null => state.shownEpisodes(parent, episodePerson),
            }
          : null;
    });
    return seen != null && !seen.contains(at.episode);
  }

  /// Records episode [id] of show or season [e] (null: [e] is the episode
  /// itself) watched on [day] by [who]. A viewing going is ended by its last
  /// episode only when everyone in it has now seen all of it; a plan of the
  /// episode's own entry is finished with it.
  List<MediaChange> _watchedBy(
    MediaState s,
    String entry,
    List<String?> episodes,
    List<String> who,
    String? day, {
    bool Function(String person, String? episode)? only,
  }) {
    final e = s.entries[entry]!;
    final marks = watchChanges(
      s,
      entry,
      person: episodePerson,
      who: who,
      episodes: episodes,
      day: day,
      only: only,
    );
    final going =
        e.activesOf(episodePerson).where((p) => !p.derived).firstOrNull ??
        s.rewatchOf(e, episodePerson);
    final behind =
        going?.who.any(
          (p) =>
              !who.contains(p) &&
              (s.runEpisodes(e, p, itself: true) ?? e.episodesWatched(p))
                      .length <
                  (e.watchTotal ?? 1),
        ) ??
        false;
    final own = e.type == 'Episode'
        ? e
        : episodes.length == 1
        ? s.episodeEntriesOf(e).where((x) {
            return x.place!.episode == episodes.single;
          }).firstOrNull
        : null;
    return [
      for (final c in marks)
        if (!behind || c.family == 'entry.edit') c,
      if (own != null) ...?_viewingDone(s, own, who, day),
    ];
  }

  /// Finishes the viewing of [e] itself that this person has going or
  /// planned, when [who] covers everyone in it (a plan of theirs alone,
  /// watched in a Together run, becomes its people's). Null: none such.
  List<MediaChange>? _viewingDone(
    MediaState s,
    MediaEntry e,
    List<String> who,
    String? day,
  ) {
    final own = [
      for (final p in e.playthroughsOf(episodePerson))
        if ((p.active || p.state == 'planned') &&
            [...p.who, ...p.watchers].every(who.contains))
          p,
    ].firstOrNull;
    if (own == null) return null;
    return [
      ...finishChanges(
        s,
        e.id,
        person: episodePerson,
        date: day,
        level: 'Watched',
        playthroughId: own.id,
      ),
      if (own.who.length < who.length)
        playthroughChange(s, e.id, {
          'id': own.id,
          'who': [...who]..sort(),
          'watchers': <String>[],
        }),
    ];
  }

  /// Marks episode [id] of show or season [e] watched today; null: [e] is the
  /// episode itself.
  Future<void> _markToday(
    MediaState state,
    MediaEntry e,
    String? id, {
    MediaEntry? own,
    List<String>? who,
  }) {
    final by = who ?? _watchingWith(state, e, id);
    episodeMarked(own?.id ?? e.id);
    return episodeWrite(
      'Watched ${_name(state, e, id, own)}${_with(by)}',
      (s) => _watchedBy(s, e.id, [id], by, s.today),
    );
  }

  /// Marks film or episode [e], an entry of its own, watched today. An
  /// episode is marked on its show when the workspace has that, exactly as in
  /// the show's own rows; a film records a finished viewing, as Watched on
  /// its page does.
  Future<void> markTitle(MediaState state, MediaEntry e) {
    final parent = e.type == 'Episode' ? _parentOf(state, e) : null;
    // With no run shown, a plan says who it is watched with.
    final who =
        episodeRunPeople ??
        e.plannedOf(episodePerson)?.who ??
        _watchingWith(state, parent ?? e, e.place?.episode);
    if (e.type == 'Episode') {
      return parent == null
          ? _markToday(state, e, null, own: e, who: who)
          : _markToday(state, parent, e.place!.episode, own: e, who: who);
    }
    episodeMarked(e.id);
    return episodeWrite(
      'Watched ${e.title}${_with(who)}',
      (s) =>
          _viewingDone(s, s.entries[e.id]!, who, s.today) ??
          [
            // Not [watchedChanges]: it would finish a plan with others in it.
            playthroughChange(s, e.id, {
              'id': newMediaId(),
              'state': 'finished',
              'who': [...who]..sort(),
              'watchers': <String>[],
              'with': null,
              'goal': null,
              'started': null,
              'finished': s.today,
              'level': 'Watched',
              'verdict': null,
              'minutes': null,
              'platform': null,
              'slots': <String>[],
            }),
          ],
    );
  }

  /// The menu of Episode entry [e]: what it is in its show's rows, then
  /// [more], the list's own choices, given to [onMore].
  Future<void> episodeEntryMenu(
    MediaState state,
    MediaEntry e, {
    String? since,
    List<MediaMenuItem<String>> more = const [],
    Future<void> Function(String choice)? onMore,
  }) {
    final parent = _parentOf(state, e);
    final cut = e.place?.episode?.indexOf('e');
    return _episodeMenu(
      state,
      parent ?? e,
      cut == null ? 0 : int.parse(e.place!.episode!.substring(1, cut)),
      (
        number: cut == null
            ? 0
            : int.parse(e.place!.episode!.substring(cut + 1)),
        name: null,
        released: e.released,
      ),
      since: since,
      own: e,
      whole: parent == null,
      more: more,
      onMore: onMore,
    );
  }

  /// Marks the next episode watched today (the show page's button).
  Future<void> watchedNext(MediaState state, MediaEntry e, String episode) =>
      _markToday(state, e, episode);

  /// The menu of an episode of [e]; [whole]: [e] is the episode itself.
  /// [own]: the row is the episode's entry.
  Future<void> _episodeMenu(
    MediaState state,
    MediaEntry e,
    int season,
    _Episode x, {
    String? since,
    MediaEntry? own,
    bool whole = false,
    List<MediaMenuItem<String>> more = const [],
    Future<void> Function(String choice)? onMore,
  }) async {
    final id = whole ? null : 's${season}e${x.number}';
    final me = episodePerson;
    final aired = _aired(state, x);
    final entry = own ?? _ownEpisodes(state, e)[(season, x.number)];
    final name = _name(state, e, id, own);
    // Everyone a tap counts for has it today already.
    final today = _watchingWith(state, e, id).every(
      (p) => e.watches.any(
        (w) => w.person == p && w.episode == id && w.day == state.today,
      ),
    );
    final watched = e.watches.any((w) => w.person == me && w.episode == id);
    final last = [
      for (final w in e.watches)
        if (w.person == me && w.episode == id) ?w.day,
    ].fold<String?>(null, (a, b) => a == null || b.compareTo(a) > 0 ? b : a);
    // A finished viewing of the episode's own entry is edited there.
    final viewing =
        entry != null &&
        entry.playthroughs.any((p) => p.state == 'finished' && p.involves(me));
    // Something before it isn't watched yet.
    final seen = state.shownEpisodes(e, me, since: since);
    final going = state.viewingOf(e, me);
    // In what they are watching now; else it was another time.
    final assumed =
        id != null && since == null && (going?.assumes(me, id) ?? false);
    final now =
        id == null || state.ownEpisodes(e, me, since: since).contains(id);
    final behind =
        !whole &&
        (_seasonsOf(state, e).any(
              (s) =>
                  season != 0 &&
                  s.number != 0 &&
                  s.number < season &&
                  _count(seen, s.number) < s.episodes,
            ) ||
            _episodesOf(state, e, season).any(
              (y) =>
                  y.number < x.number &&
                  !seen.contains('s${season}e${y.number}'),
            ) ||
            // The row is an entry of a list: its show's episodes may not have
            // been read here, so the numbers before it say it.
            (own != null &&
                ((season > 1 && _count(seen, season - 1) == 0) ||
                    [
                      for (var n = 1; n < x.number; n++) 's${season}e$n',
                    ].any((y) => !seen.contains(y)))));
    final choice = await showMediaMenu<String>(
      context,
      items: [
        if (aired && !today)
          MediaMenuItem(
            'today',
            watched ? 'Watched again today' : 'Watched today',
            icon: Icons.check_circle_outline,
            key: const ValueKey('media-episode-today'),
          ),
        if (aired && behind)
          MediaMenuItem(
            'up-to',
            // In a list of several shows "here" would read as the list's
            // order: it is the show's.
            own == null
                ? 'Watched up to here…'
                : 'Watched ${_showName(e)} up to here…',
            icon: Icons.done_all,
            key: const ValueKey('media-episode-up-to'),
          ),
        if (aired)
          const MediaMenuItem(
            'day',
            'Watched another day…',
            icon: Icons.event,
            key: ValueKey('media-episode-day'),
          ),
        if ((watched || assumed) && !viewing)
          MediaMenuItem(
            'not',
            // What it takes back.
            now
                ? 'Not watched'
                : assumed
                ? 'Not watched'
                : last == null
                ? 'Never watched'
                : 'Not watched on ${mediaDate(last, today: state.today)}',
            // When it was, last: the row has only its mark.
            subtitle: last == null || !now || assumed
                ? null
                : 'Watched ${mediaDate(last, today: state.today)}',
            icon: Icons.remove_circle_outline,
            key: const ValueKey('media-episode-not'),
          ),
        if (entry != null)
          const MediaMenuItem(
            'open',
            'Open',
            icon: Icons.open_in_new,
            key: ValueKey('media-episode-open'),
          ),
        ...more,
      ],
    );
    if (!mounted || choice == null) return;
    if (more.any((i) => i.value == choice)) return onMore!(choice);
    switch (choice) {
      case 'today':
        await (own == null ? _markToday(state, e, id) : markTitle(state, own));
      case 'open':
        openEpisodeEntry(entry!.id);
      case 'not':
        await episodeWrite(
          '$name not watched',
          (s) => [
            if (!assumed)
              ...unwatchChanges(
                s,
                e.id,
                people: [me],
                episodes: [id],
                // Seen this time: what was watched before stays.
                since:
                    since != null && last != null && last.compareTo(since) >= 0
                    ? since
                    : since == null &&
                          id != null &&
                          state.ownEpisodes(e, me).contains(id)
                    ? going?.sinceOf(me, id) ?? s.countedFrom(e, me, id)
                    : last,
              ),
            // Nor does what they saw years before stand in for it.
            if (assumed ||
                since == null &&
                    id != null &&
                    going?.sinceOf(me, id) != null &&
                    going!.restarts(me, id))
              ...missedChanges(s, e.id, person: me, episode: id),
          ],
        );
      default:
        final upTo = choice == 'up-to';
        final running =
            state.rewatchOf(e, me) != null ||
            (going?.again ?? false) ||
            since != null ||
            state.passOf(e, me) != null;
        final r = await showDialog<({String? day, List<String> who})>(
          context: context,
          builder: (_) => MediaWatchedDialog(
            verb: id == null
                ? 'Watched'
                : upTo
                ? 'Watched up to ${_label(id)}'
                : 'Watched ${_label(id)}',
            title: own != null && !upTo ? own.title : e.title,
            today: state.today,
            person: me,
            people: episodePeople,
            who: _watchingWith(state, e, id),
            // Catching up says nothing about days, unless the run counts
            // from one: then one nobody knows adds nothing.
            unknown: !running,
            when: !upTo
                ? MediaWatchedWhen.yesterday
                : running
                ? MediaWatchedWhen.today
                : MediaWatchedWhen.unknown,
          ),
        );
        if (r == null || !mounted) return;
        List<String?> episodes = [id];
        bool Function(String person, String? episode)? only;
        if (upTo) {
          final read = await airedEpisodes(
            state,
            e,
            upToSeason: season,
            upToEpisode: x.number,
          );
          if (!mounted) return;
          if (read == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text("Couldn't load the episodes")),
            );
            return;
          }
          // For each what they haven't seen, this time: as the list this was
          // tapped on counts it, or from where they watch it again.
          episodes = read;
          final pass = since == null ? state.passOf(e, me) : null;
          if (since != null) {
            only = (p, x) => !e.hasWatched(p, x!, since: since);
          } else if (pass != null && (id == null || pass.reaches(id))) {
            only = (p, x) => pass.lacks(e, p, x!);
          } else {
            final have = {
              for (final p in r.who)
                p: state.runEpisodes(e, p) ?? state.ownEpisodes(e, p),
            };
            // The first of a viewing of theirs, on a day: it is where it
            // starts for all of them, also for who has seen it before.
            final begins =
                r.day != null &&
                going != null &&
                going.run.started != null &&
                !going.begun;
            only = begins
                ? (p, x) => r.who.any((q) => !have[q]!.contains(x))
                : (p, x) => !have[p]!.contains(x);
          }
        }
        episodeMarked(own?.id ?? e.id);
        await episodeWrite(
          upTo
              ? 'Watched ${_showName(e)} up to ${_label(id!)}${_with(r.who)}'
              : 'Watched $name${_with(r.who)}',
          (s) => _watchedBy(s, e.id, episodes, r.who, r.day, only: only),
        );
    }
  }

  /// ✓ or `3 of 8`; a shared list has one mark per owner. [open]: whose
  /// mark is an empty circle, to be tapped, after their ✓ when they have
  /// watched it without the others ([own]).
  Widget? _marks(
    List<(int, int)> counts,
    List<String> people,
    bool shared,
    double width, {
    int? open,
    bool own = false,
  }) {
    if (open == null && counts.every((c) => c.$1 == 0)) return null;
    if (!shared && open != null) {
      return Builder(
        builder: (context) {
          final scheme = Theme.of(context).colorScheme;
          return Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              // Seen by the viewer, not yet by everyone the run waits for:
              // not the mark of what counts.
              if (own)
                Icon(
                  Icons.check,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                  semanticLabel: 'Watched by you',
                ),
              Icon(
                Icons.radio_button_unchecked,
                color: scheme.onSurfaceVariant,
              ),
            ],
          );
        },
      );
    }
    if (!shared) {
      final (n, of) = counts.single;
      return Builder(
        builder: (context) {
          final theme = Theme.of(context);
          return n >= of
              ? Icon(
                  Icons.check_circle,
                  color: theme.colorScheme.primary,
                  semanticLabel: 'Watched',
                )
              : Text(
                  '$n of $of',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                );
        },
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, (n, of)) in counts.indexed)
          SizedBox(
            width: width,
            child: n == 0 && i != open
                ? null
                : Align(
                    alignment: Alignment.centerRight,
                    child: i == open
                        ? MediaPersonMark.open(
                            name: episodePeople[people[i]] ?? '?',
                            index: i,
                          )
                        : MediaPersonMark(
                            name: episodePeople[people[i]] ?? '?',
                            index: i,
                            done: n >= of,
                            watched: n,
                            episodes: of,
                          ),
                  ),
          ),
      ],
    );
  }
}

/// When something was watched, as [MediaWatchedDialog] asks it.
enum MediaWatchedWhen { today, yesterday, day, unknown }

/// Which day, and who with: for an episode watched another day, and for
/// everything up to one. Pops the day (null: not known) and the people.
class MediaWatchedDialog extends StatefulWidget {
  const MediaWatchedDialog({
    super.key,
    required this.verb,
    required this.title,
    required this.today,
    required this.person,
    required this.people,
    required this.who,
    required this.when,
    this.unknown = true,
  });

  /// Offers a day nobody knows.
  final bool unknown;
  final String verb, title, today, person;
  final Map<String, String> people;
  final List<String> who;
  final MediaWatchedWhen when;

  @override
  State<MediaWatchedDialog> createState() => _MediaWatchedDialogState();
}

class _MediaWatchedDialogState extends State<MediaWatchedDialog> {
  late var when = widget.when;
  String? day;
  late String? other = widget.who.where((p) => p != widget.person).firstOrNull;

  String get _yesterday {
    final d = DateTime.parse(widget.today);
    return DateTime.utc(
      d.year,
      d.month,
      d.day - 1,
    ).toIso8601String().substring(0, 10);
  }

  Future<void> _pickDay() async {
    final last = DateTime.parse(widget.today);
    final picked = await showDatePicker(
      context: context,
      initialDate: day == null ? last : DateTime.parse(day!),
      firstDate: DateTime(1930),
      lastDate: last,
    );
    if (picked == null || !mounted) return;
    setState(() {
      when = MediaWatchedWhen.day;
      day =
          '${picked.year.toString().padLeft(4, '0')}-'
          '${picked.month.toString().padLeft(2, '0')}-'
          '${picked.day.toString().padLeft(2, '0')}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final others = [
      for (final p in widget.people.entries)
        if (p.key != widget.person) p,
    ];
    return AlertDialog(
      key: const ValueKey('media-watched-dialog'),
      title: MediaDialogTitle(widget.verb, subtitle: widget.title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MediaChoiceField<MediaWatchedWhen>(
            label: 'When',
            keyPrefix: 'media-watched-when',
            value: when,
            choices: [
              (MediaWatchedWhen.today, 'Today', null),
              (MediaWatchedWhen.yesterday, 'Yesterday', null),
              (
                MediaWatchedWhen.day,
                day == null ? 'Pick a day…' : mediaDate(day!),
                null,
              ),
              if (widget.unknown)
                (MediaWatchedWhen.unknown, 'Day not known', null),
            ],
            onChanged: (w) => w == MediaWatchedWhen.day
                ? unawaited(_pickDay())
                : setState(() => when = w),
          ),
          if (others.isNotEmpty) ...[
            const SizedBox(height: 8),
            MediaChoiceField<String?>(
              label: 'Who with',
              keyPrefix: 'media-watched-with',
              value: other,
              choices: [
                (null, 'Just me', null),
                for (final p in others) (p.key, 'With ${p.value}', null),
              ],
              onChanged: (p) => setState(() => other = p),
            ),
          ],
        ],
      ),
      actions: [
        MediaDialogActions(
          end: [
            mediaButton('Cancel', () => Navigator.pop(context)),
            mediaButton(
              'Save',
              () => Navigator.pop(context, (
                day: switch (when) {
                  MediaWatchedWhen.today => widget.today,
                  MediaWatchedWhen.yesterday => _yesterday,
                  MediaWatchedWhen.day => day,
                  MediaWatchedWhen.unknown => null,
                },
                who: [widget.person, ?other],
              )),
              filled: true,
            ),
          ],
        ),
      ],
    );
  }
}
