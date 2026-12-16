import 'dart:io';

import '../media/catalog/catalog.dart';
import 'agent_profile.dart' show AgentFailure, AgentProfile;
import 'command.dart';
import 'commands_media.dart' show mediaStore, resolveEntry, resolveList;
import 'commands_write.dart' show newActions, ownHead;
import 'render.dart';

/// `tandemlog-cli media fetch` (design/media.md "In-app catalogue"): the
/// app's catalogue pass, run on demand. The same code as the app: links
/// unlinked games by IGDB id, fills facts, follows Series and Developer
/// lists. Writes only real changes, as automatic values with source `igdb`.
/// Shows and films go to TMDB the same way. The keys are the synced
/// settings; `TANDEMLOG_IGDB_CLIENT_ID` / `TANDEMLOG_IGDB_CLIENT_SECRET` and
/// `TANDEMLOG_TMDB_TOKEN` are used only while none is set.
///
/// Wired by one line in registry.dart.
AgentCommand mediaFetchCommand({CatalogHttp Function()? http}) => AgentCommand(
  'media fetch',
  'Fetch catalogue facts (IGDB): link games, fill details, follow Series '
      'and Developer lists; or --search for Add results.',
  CommandKind.write,
  const [
    AgentArg(
      'search',
      'string',
      'Show the catalogue results Add would show for this text; writes '
          'nothing.',
    ),
    AgentArg(
      'kind',
      'string',
      'What --search looks for: game (IGDB, default) or show (TMDB shows '
          'and films).',
      choices: ['game', 'show'],
    ),
    AgentArg(
      'entry',
      'string',
      'Only this entry (ID, prefix or exact title).',
      repeated: true,
    ),
    AgentArg(
      'list',
      'string',
      'Only this list (ID, prefix or exact name).',
      repeated: true,
    ),
    AgentArg(
      'force',
      'boolean',
      'Fetch what is not due yet (relinks, list membership).',
    ),
    AgentArg(
      'max-requests',
      'integer',
      'Stop starting new work after this many IGDB requests (default 600).',
    ),
  ],
  (call) => _fetch(call, http),
);

/// Tests: the transport `media fetch` uses (null = the network).
CatalogHttp Function()? debugMediaFetchHttp;

Future<AgentResult> _fetch(AgentCall call, CatalogHttp Function()? http) async {
  final store = mediaStore(call);
  final key = catalogKeyOf(store.state) ?? _envKey(call);
  final token = catalogTmdbTokenOf(store.state) ?? _envToken(call);
  final kind = call.string('kind') ?? 'game';
  final wantsGames = call.string('search') == null || kind == 'game';
  final wantsShows = call.string('search') == null || kind == 'show';
  if ((key == null || !wantsGames) && (token == null || !wantsShows)) {
    throw AgentFailure(
      'validation',
      kind == 'show' && call.string('search') != null
          ? 'No TMDB key is set (Settings → TMDB key).'
          : 'No IGDB key is set (Settings → IGDB key).',
      details: const {'field': 'key', 'error': 'no_key'},
    );
  }
  final transport = (http ?? debugMediaFetchHttp)?.call() ?? IoCatalogHttp();
  final igdb = key == null
      ? null
      : CatalogService.connect(key, http: transport);
  final tmdb = token == null ? null : TmdbService(TmdbClient(transport, token));
  try {
    final search = call.string('search');
    if (search != null) {
      return kind == 'show'
          ? await _searchShows(tmdb!, search)
          : await _search(igdb!, search);
    }

    final entries = call.strings('entry');
    final lists = call.strings('list');
    final only = entries.isNotEmpty || lists.isNotEmpty;
    final scope = CatalogScope(
      force: call.flag('force'),
      match: !only || entries.isNotEmpty,
      fill: !only || entries.isNotEmpty,
      lists: !only || lists.isNotEmpty,
      entries: entries.isEmpty
          ? null
          : {for (final e in entries) resolveEntry(call, e).id},
      listIds: lists.isEmpty
          ? null
          : {for (final l in lists) resolveList(call, l).id},
    );
    // A dry run runs this command on a disposable overlay (the framework
    // drops `--dry-run` from the arguments): remember nothing then.
    final dryRun = call.flag('dry-run') || call.ws.disposable;
    final ledger = _ledger(call, dryRun: dryRun);
    final before = ownHead(call);
    final writer = MediaCatalogWriter(store);
    final max = call.integer('max-requests') ?? 600;
    final pass = CatalogPasses([
      if (igdb != null) CatalogRefresh(igdb, ledger, writer, maxRequests: max),
      if (tmdb != null) TmdbRefresh(tmdb, ledger, writer, maxRequests: max),
    ], () => catalogSnapshotOf(store.state));
    final result = await pass.run(catalogSnapshotOf(store.state), scope: scope);
    if (result.keyRejected) {
      throw const AgentFailure(
        'validation',
        'The catalogue refused the key (Settings → IGDB / TMDB key → '
            'Replace).',
        details: {'field': 'key', 'error': 'key_rejected'},
      );
    }
    final actions = newActions(call, before);
    final summary = _summary(result);
    return AgentResult(
      {...result.toJson(), 'actions': actions},
      [
        summary,
        if (result.duplicates.isNotEmpty)
          'Same game twice: ${[for (final d in result.duplicates) d.map(shortId).join(' = ')].join(', ')}',
        if (result.offline) 'Offline: stopped; nothing was lost.',
        if (result.stopped) 'Stopped at the request limit; run again.',
      ].join('\n'),
      exitCode: result.offline ? 1 : 0,
    );
  } finally {
    transport.close();
  }
}

String? _envToken(AgentCall call) {
  final env = call.options.environment ?? Platform.environment;
  final t = env['TANDEMLOG_TMDB_TOKEN']?.trim();
  return t == null || t.isEmpty ? null : t;
}

Future<AgentResult> _searchShows(TmdbService tmdb, String text) async {
  final results = await tmdb.search(text) ?? const [];
  return AgentResult(
    {
      'results': [
        for (final t in results)
          {
            'tmdb': t.ref.key,
            'title': t.name,
            'type': t.entryType,
            'year': t.year,
            'cover': t.posterId,
          },
      ],
    },
    [
      if (results.isEmpty) 'No catalogue results.',
      for (final t in results)
        [
          t.name,
          if (t.year != null) '${t.year}',
          t.entryType,
          'tmdb ${t.ref.key}',
        ].join(' · '),
    ].join('\n'),
  );
}

CatalogKey? _envKey(AgentCall call) {
  final env = call.options.environment ?? Platform.environment;
  final id = env['TANDEMLOG_IGDB_CLIENT_ID'];
  final secret = env['TANDEMLOG_IGDB_CLIENT_SECRET'];
  if (id == null || secret == null) return null;
  final key = CatalogKey(id, secret);
  return key.isComplete ? key : null;
}

/// When things were last checked: per agent profile, never synced. A dry
/// run reads it but saves nothing.
CatalogLedger _ledger(AgentCall call, {required bool dryRun}) {
  final String root;
  try {
    root =
        call.profile?.root ??
        AgentProfile.resolve(
          selection: call.options.profile,
          environment: call.options.environment,
        ).root;
  } on AgentFailure {
    return MemoryCatalogLedger();
  }
  final file = FileCatalogLedger(File('$root/media-catalog-ledger.json'));
  return dryRun ? _ReadOnlyLedger(file) : file;
}

class _ReadOnlyLedger implements CatalogLedger {
  _ReadOnlyLedger(this._file);
  final CatalogLedger _file;
  final _marks = <String, DateTime>{};
  @override
  DateTime? checked(String key) => _marks[key] ?? _file.checked(key);
  @override
  void mark(String key, DateTime at) => _marks[key] = at;
  @override
  Future<void> save() async {}
}

String _summary(CatalogRefreshResult r) {
  final parts = [
    if (r.matched > 0) 'linked ${r.matched}',
    if (r.chooseMatch > 0) '${r.chooseMatch} to choose a match',
    if (r.unmatched > 0) '${r.unmatched} not found',
    if (r.gone > 0) '${r.gone} links gone from the catalogue',
    if (r.filled > 0) 'updated ${r.filled}',
    if (r.created > 0) 'added ${r.created} from lists',
    if (r.listsChanged > 0) '${r.listsChanged} lists changed',
  ];
  final what = parts.isEmpty ? 'Nothing changed' : parts.join(', ');
  return '$what · ${r.requests} requests';
}

Future<AgentResult> _search(CatalogService service, String text) async {
  final results = await service.search(text) ?? const [];
  final rows = [
    for (final r in results)
      {
        'igdb': '${r.igdbId}',
        'title': r.title,
        'year': r.year,
        'platforms': r.platforms,
        'type': r.typeLabel,
        'cover': r.coverImageId,
        'links': '${r.link.igdbId}',
        'version': ?(r.link.version == null ? null : '${r.link.version}'),
        'exact': r.exact,
      },
  ];
  return AgentResult(
    {'results': rows},
    [
      if (rows.isEmpty) 'No catalogue results.',
      for (final r in results)
        [
          r.title,
          if (r.year != null) '${r.year}',
          if (r.typeLabel != null) r.typeLabel!,
          if (r.platforms.isNotEmpty) r.platforms.take(4).join(', '),
          'igdb ${r.igdbId}',
        ].join(' · '),
    ].join('\n'),
  );
}

/// `tandemlog-cli media catalog resolve --igdb <id>…` (design/media.md §3
/// "Ownership from sources"): for each IGDB game, the game the app counts it
/// as, by the app's own version rule ([CatalogGame.versionOf]: a remaster,
/// port or edition counts for its original), its type and whether the app
/// never shows that type. Read-only; uses the synced IGDB key like
/// `media fetch`.
AgentCommand mediaCatalogResolveCommand({CatalogHttp Function()? http}) =>
    AgentCommand(
      'media catalog resolve',
      'For IGDB game ids: the original game the app counts each as (versions '
          'fold into their original), its game type and whether the app '
          'never shows it (bundle, pack, mod, update, fork). Writes nothing.',
      CommandKind.read,
      const [
        AgentArg(
          'igdb',
          'string',
          'IGDB game id; repeat (or comma-separate).',
          required: true,
          repeated: true,
        ),
      ],
      (call) => _resolve(call, http),
    );

Future<AgentResult> _resolve(
  AgentCall call,
  CatalogHttp Function()? http,
) async {
  final store = mediaStore(call);
  final key = catalogKeyOf(store.state) ?? _envKey(call);
  if (key == null) {
    throw const AgentFailure(
      'validation',
      'No IGDB key is set (Settings → IGDB key).',
      details: {'field': 'key', 'error': 'no_key'},
    );
  }
  final ids = <int>[];
  for (final raw in call.strings('igdb')) {
    for (final part in raw.split(',')) {
      final t = part.trim().replaceFirst('igdb:', '');
      if (t.isEmpty) continue;
      final id = int.tryParse(t);
      if (id == null || id < 1) {
        throw AgentFailure(
          'validation',
          '--igdb takes IGDB game ids (digits); got "$t".',
          details: const {'field': 'igdb', 'error': 'invalid'},
        );
      }
      if (!ids.contains(id)) ids.add(id);
    }
  }
  if (ids.length > 2000) {
    throw const AgentFailure(
      'validation',
      'At most 2,000 ids per call.',
      details: {'field': 'igdb', 'error': 'too_many'},
    );
  }
  final transport = (http ?? debugMediaFetchHttp)?.call() ?? IoCatalogHttp();
  final igdb = CatalogService.connect(key, http: transport).igdb;
  final games = <int, CatalogGame>{};
  try {
    Future<void> fetch(Iterable<int> wanted) async {
      final missing = [
        for (final id in wanted)
          if (!games.containsKey(id)) id,
      ];
      for (var i = 0; i < missing.length; i += 500) {
        final chunk = missing.skip(i).take(500).join(',');
        final rows = await igdb.query(
          'games',
          'fields name,game_type,game_status,parent_game,version_parent; '
              'where id = ($chunk); limit 500;',
        );
        for (final r in rows) {
          final g = CatalogGame.parse(r);
          if (g != null) games[g.id] = g;
        }
      }
    }

    await fetch(ids);
    // Follow versions to their original (a remaster of a port: two hops).
    for (var hop = 0; hop < 3; hop++) {
      final parents = {
        for (final g in games.values)
          if (g.versionOf case final p? when !games.containsKey(p)) p,
      };
      if (parents.isEmpty) break;
      await fetch(parents);
    }
  } on CatalogKeyRejected {
    throw const AgentFailure(
      'validation',
      'The catalogue refused the key (Settings → IGDB key → Replace).',
      details: {'field': 'key', 'error': 'key_rejected'},
    );
  } on CatalogOffline {
    throw const AgentFailure(
      'unavailable',
      'IGDB could not be reached; nothing was resolved.',
    );
  } on CatalogRequestFailed {
    throw const AgentFailure(
      'unavailable',
      'IGDB refused the request; nothing was resolved.',
    );
  } finally {
    transport.close();
  }
  CatalogGame original(CatalogGame g) {
    var cur = g;
    for (var i = 0; i < 4; i++) {
      final p = cur.versionOf;
      final next = p == null ? null : games[p];
      if (next == null) break;
      cur = next;
    }
    return cur;
  }

  final rows = <Map<String, Object?>>[];
  for (final id in ids) {
    final g = games[id];
    if (g == null) {
      rows.add({'igdb': '$id', 'found': false});
      continue;
    }
    final o = original(g);
    rows.add({
      'igdb': '$id',
      'found': true,
      'name': g.name,
      'gameType': g.type.token,
      'original': '${o.id}',
      'originalName': o.name,
      'originalType': o.type.token,
      'version': o.id != id,
      'neverShown': g.type.isNeverShown || g.type == CatalogGameType.fork,
      'addon':
          g.type == CatalogGameType.dlc || g.type == CatalogGameType.expansion,
      'key': 'catalog:igdb:${o.id}',
      'entry': catalogEntryId(o.id),
    });
  }
  return AgentResult(
    {'rows': rows},
    [
      for (final r in rows)
        r['found'] == true
            ? [
                'igdb:${r['igdb']} ${r['name']} (${r['gameType']})',
                if (r['version'] == true)
                  '→ igdb:${r['original']} ${r['originalName']}',
                if (r['neverShown'] == true) 'never shown',
                if (r['addon'] == true) 'add-on',
              ].join(' ')
            : 'igdb:${r['igdb']} not found',
    ].join('\n'),
  );
}
