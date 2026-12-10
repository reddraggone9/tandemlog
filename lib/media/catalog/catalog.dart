/// In-app game catalogue (IGDB): Add search, matching, entry facts, list
/// fills, scheduling and the per-device cover cache. Shared by the app and
/// `tandemlog-cli media fetch`. See design/media.md "In-app catalogue".
library;

export 'catalog_facts.dart';
export 'catalog_game.dart';
export 'catalog_http.dart';
export 'catalog_refresh.dart';
export 'catalog_rules.dart';
export 'catalog_service.dart';
export 'catalog_store.dart';
export 'cover_cache.dart';
export 'igdb_client.dart';
export 'tmdb.dart';
