import 'dart:convert';
import 'dart:io';

import 'catalog/catalog.dart';

/// One season of a show as a list shows it.
class MediaGuideSeason {
  const MediaGuideSeason(this.number, this.episodes, {this.released});
  final int number;

  /// How many episodes it has.
  final int episodes;
  final String? released;
}

/// One episode as a list shows it.
class MediaGuideEpisode {
  const MediaGuideEpisode(this.number, {this.name, this.released});
  final int number;
  final String? name, released;
}

/// Where a list page gets a show's seasons and episodes from when a person
/// unfolds it (design/media.md §11 "Unfolding a show"). They are shown, never
/// written to history: a show stays one entry.
abstract class MediaEpisodeSource {
  /// Whether it can read a show it hasn't read yet (a key is set).
  bool get canLoad;

  /// The seasons of TMDB show [show], specials last; null when they can't be
  /// read now (offline, no key) and none are kept.
  Future<List<MediaGuideSeason>?> seasons(int show);

  /// The episodes of [season] of TMDB show [show], in order; null as above.
  Future<List<MediaGuideEpisode>?> episodes(int show, int season);
}

/// The app's [MediaEpisodeSource]: TMDB, one request for a show's seasons
/// and one per season opened, kept per device in a small file per show and
/// read again when a week old. A failed read shows what is kept.
class MediaEpisodeGuide implements MediaEpisodeSource {
  MediaEpisodeGuide(this._root, this._service, {DateTime Function()? now})
    : _now = now ?? DateTime.now;
  final Directory _root;
  final TmdbService? Function() _service;
  final DateTime Function() _now;
  final _shows = <int, Map<String, Object?>>{};

  @override
  bool get canLoad => _service() != null;

  File _file(int show) => File('${_root.path}/tv-$show.json');

  Future<Map<String, Object?>> _show(int show) async {
    final known = _shows[show];
    if (known != null) return known;
    Map<String, Object?> read = {};
    try {
      final j = jsonDecode(await _file(show).readAsString());
      if (j is Map) read = j.cast<String, Object?>();
    } on Object {
      // Nothing kept yet, or a damaged file: read again.
    }
    return _shows[show] ??= read;
  }

  /// The kept part [key] of [show], after a fresh read when it is missing or
  /// old.
  Future<List<Map<String, Object?>>?> _part(
    int show,
    String key,
    Future<List<Map<String, Object?>>?> Function(TmdbService) read,
  ) async {
    final all = await _show(show);
    List<Map<String, Object?>>? rows;
    DateTime? at;
    if (all[key] case {'at': final String day, 'rows': final List kept}) {
      at = DateTime.tryParse(day);
      rows = [
        for (final r in kept)
          if (r is Map) r.cast<String, Object?>(),
      ];
    }
    if (rows != null && at != null && _now().difference(at) < catalogRecheck) {
      return rows;
    }
    final service = _service();
    if (service == null) return rows;
    try {
      final fresh = await read(service);
      if (fresh == null) return rows;
      all[key] = {'at': _now().toUtc().toIso8601String(), 'rows': fresh};
      try {
        await _root.create(recursive: true);
        final next = File('${_file(show).path}.new');
        await next.writeAsString(jsonEncode(all), flush: true);
        await next.rename(_file(show).path);
      } on FileSystemException {
        // Kept in memory for this session.
      }
      return fresh;
    } on Object {
      return rows;
    }
  }

  @override
  Future<List<MediaGuideSeason>?> seasons(int show) async {
    final rows = await _part(show, 'seasons', (t) async {
      final found = await t.seasons(show);
      if (found == null) return null;
      return [
        for (final s in found)
          {'n': s.number, 'episodes': s.episodes, 'released': ?s.released},
      ];
    });
    if (rows == null) return null;
    return [
      for (final r in rows)
        if (r case {'n': final int n, 'episodes': final int count})
          if (count > 0)
            MediaGuideSeason(n, count, released: r['released'] as String?),
    ];
  }

  @override
  Future<List<MediaGuideEpisode>?> episodes(int show, int season) async {
    final rows = await _part(show, 's$season', (t) async {
      final found = await t.season(show, season);
      if (found == null) return null;
      final numbers = found.episodes.keys.toList()..sort();
      return [
        for (final n in numbers)
          {
            'n': n,
            'name': ?found.episodes[n]!.name,
            'released': ?found.episodes[n]!.released,
          },
      ];
    });
    if (rows == null) return null;
    return [
      for (final r in rows)
        if (r['n'] case final int n)
          MediaGuideEpisode(
            n,
            name: r['name'] as String?,
            released: r['released'] as String?,
          ),
    ];
  }
}
