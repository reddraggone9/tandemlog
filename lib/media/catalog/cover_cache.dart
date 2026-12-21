/// Per-device cover cache (design/media.md "Pictures"): the history holds
/// only the image id; bytes come from IGDB's or TMDB's keyless image CDN (or
/// the Bulbagarden Archives, Bulbapedia's images: rc.12) and live in
/// a size-capped, evictable folder in the device's private profile. A
/// cover that is not cached shows the title's initial (UI).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'catalog_http.dart';

enum CoverSize {
  /// List rows and Add results (IGDB 90×128, TMDB 185 wide).
  small('t_cover_small', 'w185'),

  /// Entry page header (IGDB 264×374, TMDB 500 wide).
  big('t_cover_big', 'w500');

  const CoverSize(this.preset, this.tmdbPreset);
  final String preset, tmdbPreset;
}

final _imageId = RegExp(r'^[a-z0-9_]{1,64}$');
final _tmdbImageId = RegExp(r'^[A-Za-z0-9]{1,64}$');

/// A Bulbagarden Archives file name as MediaWiki writes it in a URL
/// (underscores for spaces): letters in any script, digits and a few
/// marks, never a slash, percent sign or space; an image extension.
final _bulbaFile = RegExp(
  r"^[\p{L}\p{N}_\-.,()'!&+]{1,200}\.(png|jpe?g|gif|webp)$",
  unicode: true,
  caseSensitive: false,
);

/// Whether [id] is a safe cover id for [provider] (`igdb`, `tmdb` or
/// `bulbagarden`).
bool isCoverImageId(String id, {String provider = 'igdb'}) =>
    switch (provider) {
      'igdb' => _imageId.hasMatch(id),
      'tmdb' => _tmdbImageId.hasMatch(id),
      'bulbagarden' => _bulbaFile.hasMatch(id) && !id.contains('..'),
      _ => false,
    };

/// Keyless image URL: IGDB's CDN, TMDB's, or a Bulbagarden Archives
/// thumbnail (MediaWiki's thumb.php; widths as TMDB's presets).
Uri coverUrl(String imageId, CoverSize size, {String provider = 'igdb'}) {
  if (!isCoverImageId(imageId, provider: provider)) {
    throw ArgumentError.value(imageId, 'imageId');
  }
  return switch (provider) {
    'tmdb' => Uri.https(
      'image.tmdb.org',
      '/t/p/${size.tmdbPreset}/$imageId.jpg',
    ),
    // MediaWiki renders a thumbnail of any width on request here; the
    // hashed /thumb/ paths exist only for widths something already asked
    // for (rc.12: many were 404). Wider than the file: refused (the entry
    // page then keeps the small cover).
    'bulbagarden' => Uri.https('archives.bulbagarden.net', '/w/thumb.php', {
      'f': imageId,
      'w': size.tmdbPreset.substring(1),
    }),
    _ => Uri.https(
      'images.igdb.com',
      '/igdb/image/upload/${size.preset}/$imageId.jpg',
    ),
  };
}

class CoverCache {
  CoverCache(
    this.dir, {
    CatalogHttp? http,
    this.maxBytes = 50 * 1024 * 1024,
    this.maxImageBytes = 2 * 1024 * 1024,
    this.retryAfter = const Duration(minutes: 10),
    this.concurrency = 4,
    DateTime Function()? now,
  }) : _http = http,
       _now = now ?? DateTime.now;

  final Directory dir;
  final int maxBytes, maxImageBytes, concurrency;

  /// A failed or offline download is not retried before this.
  final Duration retryAfter;
  final DateTime Function() _now;
  CatalogHttp? _http;
  CatalogHttp get _client =>
      _http ??= IoCatalogHttp(timeout: const Duration(seconds: 15));

  final Map<String, Future<File?>> _inFlight = {};
  final Map<String, DateTime> _failed = {};
  Map<String, _Item>? _index;
  Future<Map<String, _Item>>? _loading;

  /// Covers shown before the index was read: when they were used.
  final Map<String, DateTime> _usedEarly = {};
  int _bytes = 0;
  int _active = 0;
  final List<Completer<void>> _waiting = [];

  /// Bytes on disk (after the index is loaded).
  int get sizeBytes {
    _load();
    return _bytes;
  }

  String _name(String id, CoverSize size, String provider) =>
      switch (provider) {
        'igdb' => '${size.preset}_$id.jpg',
        // A file name in any script: the cache names it by its digest.
        'bulbagarden' =>
          '${provider}_${size.tmdbPreset}_${md5.convert(utf8.encode(id))}.img',
        _ => '${provider}_${size.tmdbPreset}_$id.jpg',
      };

  /// Whether the folder's index has been read (tests).
  bool get indexed => _index != null;

  /// Completes when the index has been read.
  Future<void> get ready => _loadAsync();

  /// The index, read now (Settings' size; tests). Rows never wait for it.
  Map<String, _Item> _load() {
    if (_index != null) return _index!;
    final index = <String, _Item>{};
    var bytes = 0;
    if (dir.existsSync()) {
      for (final f in dir.listSync().whereType<File>()) {
        final name = f.uri.pathSegments.last;
        if (name.endsWith('.tmp')) {
          _leftover(f, name);
          continue;
        }
        final stat = f.statSync();
        index[name] = _Item(f, stat.size, _usedEarly[name] ?? stat.modified);
        bytes += stat.size;
      }
    }
    return _indexed(index, bytes);
  }

  /// The index, read without blocking the UI thread (once per start).
  Future<Map<String, _Item>> _loadAsync() {
    if (_index != null) return Future.value(_index!);
    return _loading ??= () async {
      final index = <String, _Item>{};
      var bytes = 0;
      try {
        if (await dir.exists()) {
          await for (final f in dir.list()) {
            if (f is! File) continue;
            final name = f.uri.pathSegments.last;
            if (name.endsWith('.tmp')) {
              _leftover(f, name);
              continue;
            }
            final stat = await f.stat();
            if (stat.type != FileSystemEntityType.file) continue;
            index[name] = _Item(
              f,
              stat.size,
              _usedEarly[name] ?? stat.modified,
            );
            bytes += stat.size;
          }
        }
      } on FileSystemException {
        // Unreadable folder: an empty cache.
      }
      // A synchronous read may have finished first.
      return _index ?? _indexed(index, bytes);
    }();
  }

  /// A partial download left by an earlier run; not one being written now.
  void _leftover(File f, String name) {
    if (!_inFlight.containsKey(name.substring(0, name.length - 4))) {
      _quietDelete(f);
    }
  }

  Map<String, _Item> _indexed(Map<String, _Item> index, int bytes) {
    _bytes = bytes;
    _usedEarly.clear();
    return _index = index;
  }

  /// The cached file, or null. Synchronous for list rows; marks it used.
  /// Before the index is read (the first rows after a start) it checks
  /// only this cover's file and starts reading the index in the
  /// background (review 12-14: the first lookup read the whole folder).
  File? cached(String imageId, CoverSize size, {String provider = 'igdb'}) {
    if (!isCoverImageId(imageId, provider: provider)) return null;
    final name = _name(imageId, size, provider);
    final index = _index;
    if (index == null) {
      unawaited(_loadAsync());
      final f = File('${dir.path}/$name');
      if (!f.existsSync()) return null;
      _usedEarly[name] = _now();
      return f;
    }
    final item = index[name];
    if (item == null) return null;
    item.used = _now();
    return item.file;
  }

  /// The cover, downloading it when needed; null when offline, failed
  /// recently, or not an image. One download per image at a time.
  Future<File?> get(
    String imageId,
    CoverSize size, {
    String provider = 'igdb',
  }) {
    final hit = cached(imageId, size, provider: provider);
    if (hit != null) return Future.value(hit);
    if (!isCoverImageId(imageId, provider: provider)) {
      return Future.value(null);
    }
    final name = _name(imageId, size, provider);
    final failed = _failed[name];
    if (failed != null && _now().difference(failed) < retryAfter) {
      return Future.value(null);
    }
    final url = coverUrl(imageId, size, provider: provider);
    return _inFlight[name] ??= _download(url, name).whenComplete(() {
      // A block body: remove() returns this future, and whenComplete would
      // wait on it (deadlock).
      _inFlight.remove(name);
    });
  }

  /// Downloads covers that are missing (rows coming into view), at most
  /// [concurrency] at a time; stops when [keepGoing] turns false.
  Future<void> prefetch(
    Iterable<String> imageIds,
    CoverSize size, {
    String provider = 'igdb',
    bool Function()? keepGoing,
  }) async {
    final pending = <Future<File?>>[];
    for (final id in imageIds) {
      if (keepGoing != null && !keepGoing()) break;
      if (cached(id, size, provider: provider) != null) continue;
      pending.add(get(id, size, provider: provider));
    }
    await Future.wait(pending);
  }

  Future<File?> _download(Uri url, String name) async {
    await _slot();
    try {
      final r = await _client.send('GET', url);
      if (r.status != 200 ||
          r.body.isEmpty ||
          r.body.length > maxImageBytes ||
          !_looksLikeImage(r.body)) {
        _failed[name] = _now();
        return null;
      }
      await dir.create(recursive: true);
      final file = File('${dir.path}/$name');
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsBytes(r.body, flush: true);
      await tmp.rename(file.path);
      final index = await _loadAsync();
      final old = index[name];
      if (old != null) _bytes -= old.size;
      index[name] = _Item(file, r.body.length, _now());
      _bytes += r.body.length;
      _failed.remove(name);
      _evict();
      return file;
    } on CatalogOffline {
      _failed[name] = _now();
      return null;
    } on FileSystemException {
      _failed[name] = _now();
      return null;
    } finally {
      _release();
    }
  }

  /// Removes least recently used covers until under 90% of [maxBytes].
  void _evict() {
    if (_bytes <= maxBytes) return;
    final items = _load().entries.toList()
      ..sort((a, b) => a.value.used.compareTo(b.value.used));
    for (final e in items) {
      if (_bytes <= maxBytes * 0.9) break;
      _quietDelete(e.value.file);
      _bytes -= e.value.size;
      _index!.remove(e.key);
    }
  }

  /// Empties the cache (Settings, or a test).
  Future<void> clear() async {
    for (final item in (await _loadAsync()).values) {
      _quietDelete(item.file);
    }
    _index!.clear();
    _bytes = 0;
    _failed.clear();
  }

  Future<void> _slot() async {
    if (_active < concurrency) {
      _active++;
      return;
    }
    final c = Completer<void>();
    _waiting.add(c);
    await c.future;
  }

  void _release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeAt(0).complete();
    } else {
      _active--;
    }
  }

  void close() => _http?.close();

  static bool _looksLikeImage(List<int> b) =>
      (b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) ||
      (b.length > 8 &&
          b[0] == 0x89 &&
          b[1] == 0x50 &&
          b[2] == 0x4E &&
          b[3] == 0x47) ||
      (b.length > 12 &&
          b[0] == 0x52 &&
          b[1] == 0x49 &&
          b[8] == 0x57 &&
          b[9] == 0x45);
}

class _Item {
  _Item(this.file, this.size, this.used);
  final File file;
  final int size;
  DateTime used;
}

void _quietDelete(File f) {
  try {
    f.deleteSync();
  } on FileSystemException {
    // Already gone.
  }
}
