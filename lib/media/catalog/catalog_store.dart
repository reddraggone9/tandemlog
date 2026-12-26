/// The catalogue on the Media store (design/media.md "In-app catalogue"):
/// reads a [CatalogSnapshot] from [MediaState] and turns catalogue changes
/// into Media changes. Every catalogue value is an automatic value with
/// source `igdb`; a fill-created entry gets the ID derived from its IGDB id
/// ([mediaCatalogEntryId]), so devices filling the same list converge.
library;

import '../media_changes.dart';
import '../media_record.dart';
import '../media_state.dart';
import '../media_store.dart';
import 'catalog_facts.dart';
import 'catalog_refresh.dart';
import 'catalog_service.dart';
import 'igdb_client.dart';
import 'tmdb.dart';

/// The IGDB key from the synced settings, or null while none is set (no
/// request is made then).
CatalogKey? catalogKeyOf(MediaState state) {
  final id = state.setting('igdb.clientId');
  final secret = state.setting('igdb.clientSecret');
  if (id == null || secret == null) return null;
  final key = CatalogKey(id, secret);
  return key.isComplete ? key : null;
}

/// The TMDB Read Access Token from the synced settings, or null.
String? catalogTmdbTokenOf(MediaState state) {
  final t = state.setting('tmdb.apiKey')?.trim();
  return t == null || t.isEmpty ? null : t;
}

/// What the catalogue needs from [state].
CatalogSnapshot catalogSnapshotOf(MediaState state) {
  final entries = <CatalogEntryView>[];
  final queued = {
    for (final q in state.queues.values)
      for (final r in q.rows)
        if (r.kind == 'entry') r.target,
  };
  for (final e in state.entries.values) {
    final mine = <String, Object?>{
      for (final f in catalogOwnedFields)
        f: ?e.autoBySource[f]?[catalogSourceId]?.value,
    };
    final tmdb = <String, Object?>{
      for (final f in tmdbOwnedFields)
        f: ?e.autoBySource[f]?[tmdbSourceId]?.value,
    };
    final released = e.released;
    entries.add(
      CatalogEntryView(
        id: e.id,
        title: e.title,
        type: e.type,
        addonOf: e.addonOf,
        deleted: e.deleted,
        link: int.tryParse(e.ids['igdb'] ?? ''),
        year: released == null ? null : int.tryParse(released.split('-')[0]),
        auto: mine,
        tmdbLink: e.ids['tmdb'],
        tmdbAuto: tmdb,
        personal: e.personal,
        queued: queued.contains(e.id),
      ),
    );
  }
  final lists = <CatalogListView>[];
  for (final l in state.lists) {
    final all = [...l.members, ...l.excluded, ...l.hidden];
    lists.add(
      CatalogListView(
        id: l.id,
        name: l.name,
        kind: switch (l.kind) {
          'Series' => CatalogListKind.series,
          'Developer' => CatalogListKind.developer,
          _ => null,
        },
        source: CatalogListSource.fromJson(l.catalog),
        // Every flagged member, also removed or never-shown ones: what the
        // records say, so a pass only writes what differs.
        autoMembers: l.automatic,
        manualMembers: {
          for (final m in all)
            if (m.manual) m.entry.id,
        },
        refused: l.refused,
      ),
    );
  }
  return CatalogSnapshot(entries: entries, lists: lists);
}

/// Media changes for one pass's catalogue changes, against the freshly
/// admitted [state] (another device may have created or deleted meanwhile).
/// [today] is the `added` date of fill-created entries.
List<MediaChange> catalogMediaChanges(
  MediaState state,
  List<CatalogChange> changes, {
  required String today,
}) {
  final out = <MediaChange>[];
  final created = <String>{};
  bool live(String id) =>
      created.contains(id) || (state.entries[id]?.deleted == false);

  void auto(
    String id,
    Map<String, Object?> values, [
    String source = catalogSourceId,
  ]) {
    if (!created.contains(id)) {
      final c = autoEntryChange(state, id, source: source, auto: values);
      if (c != null) out.add(c);
      return;
    }
    final set = {
      for (final x in values.entries)
        if (x.value != null) x.key: x.value,
    };
    if (set.isNotEmpty) {
      out.add(MediaChange('entry.auto', id, {'source': source, 'auto': set}));
    }
  }

  for (final c in changes) {
    switch (c) {
      case CatalogEntryAuto(
        :final entryId,
        :final set,
        :final remove,
        :final source,
      ):
        if (!live(entryId)) continue;
        auto(entryId, {...set, for (final f in remove) f: null}, source);
      case CatalogEntryCreate(:final entryId, :final title, auto: final a):
        final have = state.entries[entryId];
        if (have != null && have.deleted) continue; // the person removed it
        if (have == null && !created.contains(entryId)) {
          out.add(addEntryChange(id: entryId, title: title, added: today));
          created.add(entryId);
        }
        auto(entryId, a);
      case CatalogListAuto(
        :final listId,
        :final source,
        :final add,
        :final drop,
      ):
        if (state.list(listId) == null) continue;
        final members = <Map<String, Object?>>[
          for (final id in add)
            if (live(id)) {'entry': id, 'auto': true},
          for (final id in drop) {'entry': id, 'auto': false},
        ];
        final values = <String, Object?>{'catalog': ?source?.toJson()};
        if (values.isEmpty && members.isEmpty) continue;
        out.add(listChange(listId, values: values, members: members));
    }
  }
  return out;
}

/// Appends catalogue changes to the Media store as one automatic action per
/// pass phase. The app keeps these actions off the Undo stack and collapses
/// them in Activity (they carry only `entry.auto` with source `igdb`,
/// fill-created entries and automatic list members).
class MediaCatalogWriter implements CatalogWriter {
  MediaCatalogWriter(this.store);
  final MediaStore store;

  /// Records appended by the last [apply] (tests, the CLI's report).
  int lastRecords = 0;

  @override
  Future<void> apply(List<CatalogChange> changes) async {
    final records = await store.apply(
      (state) => catalogMediaChanges(state, changes, today: store.today()),
    );
    lastRecords = records.length;
  }
}

/// Add from the catalogue (a person's pick in Add): the entry to use and
/// the changes that create or link it. A game the catalogue already filled
/// in (same derived ID) is reused, not duplicated. The link is the person's
/// (manual `ids.igdb`); a picked port/remaster is the version choice. The
/// caller adds the queue row in the same action.
({String id, List<MediaChange> changes}) catalogAddChanges(
  MediaState state,
  CatalogSearchResult pick, {
  required String today,
}) {
  final link = pick.link;
  final id = catalogEntryId(link.igdbId);
  final manual = <String, Object?>{
    'ids': {'igdb': '${link.igdbId}'},
    if (link.version != null) 'version': '${link.version}',
  };
  final have = state.entries[id];
  if (have == null) {
    return (
      id: id,
      changes: [
        MediaChange('entry.edit', id, {
          'values': {
            'type': 'Game',
            'title': pick.title.trim(),
            'partOf': null,
            'added': today,
            'addonOf': null,
          },
          'manual': manual,
        }),
      ],
    );
  }
  final c = have.deleted
      ? MediaChange('entry.edit', id, {
          'values': {'deleted': false},
          'manual': manual,
        })
      : editEntryChange(state, id, manual: manual);
  return (id: id, changes: [?c]);
}

/// Add from TMDB (a person's pick in Add, Shows & movies): as
/// [catalogAddChanges], with the entry ID derived from the TMDB id, type
/// Show or Movie and a manual `ids.tmdb`.
({String id, List<MediaChange> changes}) tmdbAddChanges(
  MediaState state,
  TmdbTitle pick, {
  required String today,
}) {
  final id = mediaCatalogEntryId('tmdb', pick.ref.key);
  final manual = <String, Object?>{
    'ids': {'tmdb': pick.ref.key},
  };
  final have = state.entries[id];
  if (have == null) {
    return (
      id: id,
      changes: [
        MediaChange('entry.edit', id, {
          'values': {
            'type': pick.entryType,
            'title': pick.name,
            'partOf': null,
            'added': today,
            'addonOf': null,
          },
          'manual': manual,
        }),
      ],
    );
  }
  final c = have.deleted
      ? MediaChange('entry.edit', id, {
          'values': {'deleted': false},
          'manual': manual,
        })
      : editEntryChange(state, id, manual: manual);
  return (id: id, changes: [?c]);
}
