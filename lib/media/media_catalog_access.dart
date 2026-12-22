import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import 'catalog/catalog.dart';
import 'media_changes.dart';
import 'media_episode_guide.dart';
import 'media_state.dart';
import 'media_store.dart';

/// One catalogue result in Add: what the row shows and how to add it.
class MediaAddCandidate {
  const MediaAddCandidate({
    required this.title,
    required this.build,
    this.year,
    this.typeLabel,
    this.platforms = const [],
    this.cover,
    this.provider = 'igdb',
    this.catalogId,
  });
  final String title;
  final int? year;

  /// "Remake", "Remaster", "Show", "Movie"… (null: a plain game).
  final String? typeLabel;
  final List<String> platforms;

  /// `{provider, id}` of its cover.
  final Map<String, Object?>? cover;

  /// Catalogue (`igdb` or `tmdb`) and the id it links, to spot entries
  /// already in the workspace.
  final String provider;
  final String? catalogId;

  /// The entry to use and the changes that create or link it.
  final ({String id, List<MediaChange> changes}) Function(
    MediaState state,
    String today,
  )
  build;
}

/// What the Media screens need from the in-app catalogue (design/media.md
/// §10): covers per device, Add search, and the refresh schedule. The app
/// passes [AppMediaCatalog]; tests and previews pass fakes.
abstract class MediaCatalogAccess implements Listenable {
  /// A cached cover, or null (the row shows the title's initial). A miss
  /// starts a download; listeners are told when it arrives.
  ImageProvider? cover(Map? cover, {bool big = false});

  /// Add's catalogue results for [text]: games (IGDB) or shows and films
  /// (TMDB). Null when no key is set, offline, or a newer search started.
  Future<List<MediaAddCandidate>?> search(String text, {required bool games});

  /// Whether Add can search the catalogue for games / shows and films.
  bool canSearch({required bool games});

  /// The Media screen is open (refresh may run) or closed (it stops).
  void mediaShown();
  void mediaHidden();

  /// The Media data changed (an Add, an edit, a sync).
  void changed();
}

/// The app's catalogue: covers cached under [root], searches and refreshes
/// with the keys in the workspace's synced settings, only while Media is
/// open (design/media.md §10 "When").
class AppMediaCatalog extends ChangeNotifier implements MediaCatalogAccess {
  AppMediaCatalog(this.store, Directory root)
    : covers = CoverCache(Directory('${root.path}/media-covers')),
      _guideFiles = Directory('${root.path}/media-episodes'),
      _ledger = FileCatalogLedger(
        File('${root.path}/media-catalog-ledger.json'),
      );

  final MediaStore store;
  final CoverCache covers;
  final CatalogLedger _ledger;
  final Directory _guideFiles;

  /// Seasons and episodes for unfolding a show in a list, read when asked.
  late final episodes = MediaEpisodeGuide(_guideFiles, () => _titles);
  late final scheduler = CatalogScheduler(
    refresh: _pass,
    snapshot: () => catalogSnapshotOf(store.state),
  );

  CatalogKey? _key;
  CatalogService? _igdb;
  String? _tmdbToken;
  TmdbService? _tmdb;
  final _pending = <String>{};

  CatalogService? get _games {
    final key = catalogKeyOf(store.state);
    if (key == null) return _igdb = _key = null;
    final old = _key;
    if (_igdb == null ||
        old == null ||
        old.clientId != key.clientId ||
        old.clientSecret != key.clientSecret) {
      _igdb = CatalogService.connect(key);
      _key = key;
    }
    return _igdb;
  }

  TmdbService? get _titles {
    final token = catalogTmdbTokenOf(store.state);
    if (token == null) return _tmdb = _tmdbToken = null;
    if (_tmdb == null || _tmdbToken != token) {
      _tmdb = TmdbService.connect(token);
      _tmdbToken = token;
    }
    return _tmdb;
  }

  CatalogPass? _pass() {
    final igdb = _games, tmdb = _titles;
    if (igdb == null && tmdb == null) return null;
    final writer = MediaCatalogWriter(store);
    return CatalogPasses([
      if (igdb != null) CatalogRefresh(igdb, _ledger, writer),
      if (tmdb != null) TmdbRefresh(tmdb, _ledger, writer),
    ], () => catalogSnapshotOf(store.state));
  }

  @override
  ImageProvider? cover(Map? cover, {bool big = false}) {
    final provider = cover?['provider'], id = cover?['id'];
    if (provider is! String || id is! String) return null;
    final size = big ? CoverSize.big : CoverSize.small;
    final file = covers.cached(id, size, provider: provider);
    if (file != null) return FileImage(file);
    final key = '$provider:$id:${size.name}';
    if (_pending.add(key)) {
      unawaited(
        covers.get(id, size, provider: provider).then((f) {
          _pending.remove(key);
          if (f != null) notifyListeners();
        }),
      );
    }
    // The row's small cover meanwhile, and when no large one exists (rc.12:
    // a Bulbagarden file narrower than the large thumbnail).
    if (big) {
      final small = covers.cached(id, CoverSize.small, provider: provider);
      if (small != null) return FileImage(small);
    }
    return null;
  }

  @override
  bool canSearch({required bool games}) =>
      games ? catalogKeyOf(store.state) != null : _titles != null;

  @override
  Future<List<MediaAddCandidate>?> search(
    String text, {
    required bool games,
  }) async {
    try {
      if (games) {
        final found = await _games?.search(text);
        if (found == null) return null;
        return [
          for (final r in found)
            MediaAddCandidate(
              title: r.title,
              year: r.year,
              typeLabel: r.typeLabel,
              platforms: r.platforms,
              cover: r.coverImageId == null
                  ? null
                  : {'provider': 'igdb', 'id': r.coverImageId},
              provider: 'igdb',
              catalogId: '${r.link.igdbId}',
              build: (state, today) =>
                  catalogAddChanges(state, r, today: today),
            ),
        ];
      }
      final found = await _titles?.search(text);
      if (found == null) return null;
      return [
        for (final t in found)
          MediaAddCandidate(
            title: t.name,
            year: int.tryParse((t.released ?? '').split('-').first),
            typeLabel: t.entryType,
            cover: t.posterId == null
                ? null
                : {'provider': 'tmdb', 'id': t.posterId},
            provider: 'tmdb',
            catalogId: t.ref.key,
            build: (state, today) => tmdbAddChanges(state, t, today: today),
          ),
      ];
    } on Object {
      // Offline or refused: Add still offers own matches and "as typed".
      return null;
    }
  }

  @override
  void mediaShown() => scheduler.mediaShown();
  @override
  void mediaHidden() => scheduler.mediaHidden();
  @override
  void changed() => scheduler.changed();

  @override
  void dispose() {
    scheduler.dispose();
    covers.close();
    super.dispose();
  }
}
