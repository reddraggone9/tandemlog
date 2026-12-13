import '../media/catalog/catalog.dart';
import '../media/media_changes.dart';
import '../media/media_platforms.dart';
import '../media/media_record.dart';
import 'agent_profile.dart' show AgentFailure;
import 'command.dart';
import 'commands_media.dart'
    show
        entryJson,
        entryLine,
        layerSetsFor,
        mediaPerson,
        mediaRev,
        mediaState,
        mediaStore;
import 'commands_read.dart' show people;
import 'commands_write.dart' show newActions, ownHead;
import 'render.dart';

/// Media commands for platforms and ownership (design/media.md §2 "Platform
/// from a list", §3 "Ownership from sources", "Owned, not planned"): the
/// IGDB platform list, the Owned, not planned view, and the automatic
/// creation of an entry for a game a source reports as owned.
///
/// Wired by one line in registry.dart.
List<AgentCommand> mediaOwnedCommands() => [
  AgentCommand(
    'media platforms',
    'IGDB platforms (the bundled list `--platform` resolves against): id, '
        'name, short label; with a query, the matching ones.',
    CommandKind.read,
    const [
      AgentArg(
        'query',
        'string',
        'Name, short label, abbreviation or alternative name (part of).',
        positional: true,
      ),
    ],
    (call) async {
      final query = call.string('query') ?? '';
      final rows = MediaPlatforms.search(query);
      final page = Page.of(
        rows,
        limit: call.integer('limit'),
        cursor: call.string('cursor'),
        query: 'media platforms $query',
      );
      return AgentResult.lazy(
        {
          'snapshot': MediaPlatforms.snapshotDate,
          'total': page.total,
          'rows': [
            for (final p in page.rows)
              {
                'id': 'igdb:${p.id}',
                'name': p.name,
                'short': p.short,
                'abbreviation': ?p.abbreviation,
                'alternatives': p.alternatives,
              },
          ],
          'next': page.next,
        },
        () => capText(
          [
            for (final p in page.rows)
              'igdb:${p.id} ${p.name}${p.hint == null ? '' : ' · ${p.hint}'}',
          ],
          header: 'Platforms · ${page.total}',
          page: page,
        ),
        nextAfter: page.after,
      );
    },
    paged: true,
  ),
  AgentCommand(
    'media owned-not-planned',
    'Owned, not planned: games and shows one person owns (their copies, the '
        'household\'s, or a source\'s copy of their account) that are on none '
        'of their plans (no queue row, run, playthrough), A–Z.',
    CommandKind.read,
    const [
      AgentArg('for', 'string', 'Person name or ID (default: the profile\'s).'),
    ],
    (call) async {
      final state = mediaState(call);
      final person = mediaPerson(call);
      final names = people(call);
      final page = Page.of(
        state.view(person).ownedNotPlanned,
        limit: call.integer('limit'),
        cursor: call.string('cursor'),
        query: 'media owned-not-planned $person',
      );
      return AgentResult.lazy(
        {
          'person': person,
          'total': page.total,
          'rows': [
            for (final e in page.rows)
              entryJson(state, e, person: person, names: names),
          ],
          'next': page.next,
        },
        () => capText(
          [for (final e in page.rows) entryLine(state, e, person: person)],
          header: 'Owned, not planned · ${page.total}',
          page: page,
        ),
        nextAfter: page.after,
      );
    },
    paged: true,
  ),
  AgentCommand(
    'media auto create',
    'Create the entry for an IGDB game automatically, the way catalogue fill '
        'does (no Undo; ID derived from catalog:igdb:<id>, so a later fill or '
        'Add converges on it), with this source\'s automatic values. Does '
        'nothing when that entry was deleted (status "deleted"); an existing '
        'entry gets only the values (status "exists").',
    CommandKind.write,
    const [
      AgentArg(
        'igdb',
        'string',
        'IGDB game id (the original game, see `media catalog resolve`).',
        required: true,
      ),
      AgentArg('title', 'string', 'Title (the IGDB name).', required: true),
      AgentArg(
        'type',
        'string',
        'Entry type (default Game).',
        choices: mediaTypes,
      ),
      AgentArg(
        'source',
        'string',
        'Source key whose values --set writes (e.g. steam).',
        required: true,
      ),
      AgentArg(
        'set',
        'string',
        'Automatic value as field=JSON, as for `media auto` (e.g. '
            'owned=[{"platform":"igdb:6","format":"digital","via":"Steam"}], '
            'ids.steam=620); repeat.',
        repeated: true,
      ),
    ],
    (call) async {
      final igdb = call.require('igdb').trim().replaceFirst('igdb:', '');
      if (!RegExp(r'^[1-9][0-9]{0,11}$').hasMatch(igdb)) {
        throw const AgentFailure(
          'validation',
          '--igdb must be an IGDB game id (digits).',
          details: {'field': 'igdb', 'error': 'invalid'},
        );
      }
      final title = call.require('title').trim();
      if (title.isEmpty) {
        throw const AgentFailure(
          'validation',
          '--title is empty.',
          details: {'field': 'title', 'error': 'invalid'},
        );
      }
      final source = call.require('source');
      if (!isMediaSourceKey(source) || mediaAppSources.contains(source)) {
        throw const AgentFailure(
          'validation',
          '--source must be an outside source key (lower-case letters, '
              'digits, dot, dash or underscore; not igdb, tmdb or import).',
          details: {'field': 'source', 'error': 'invalid'},
        );
      }
      final values = layerSetsFor(call);
      final id = catalogEntryId(int.parse(igdb));
      final store = mediaStore(call);
      final before = ownHead(call);
      var status = 'created';
      await store.apply((state) {
        final have = state.entries[id];
        if (have != null && have.deleted) {
          // The person removed it: never recreated (design/media.md §4).
          status = 'deleted';
          return const [];
        }
        final changes = <MediaChange>[];
        if (have == null) {
          changes.addAll(
            catalogMediaChanges(state, [
              CatalogEntryCreate(id, title, {
                'ids': {'igdb': igdb},
              }),
            ], today: store.today()),
          );
          if (call.string('type') case final t? when t != 'Game') {
            changes.add(
              MediaChange('entry.edit', id, {
                'values': {'type': t},
              }),
            );
          }
          if (values.isNotEmpty) {
            changes.add(
              MediaChange('entry.auto', id, {
                'source': source,
                'auto': {
                  for (final v in values.entries)
                    if (v.value != null) v.key: v.value,
                },
              }),
            );
          }
        } else {
          status = 'exists';
          if (values.isNotEmpty) {
            final c = autoEntryChange(state, id, source: source, auto: values);
            if (c != null) changes.add(c);
          }
        }
        return changes;
      }, canCommit: call.commitGuard(() => true));
      final actions = newActions(call, before);
      final state = mediaState(call);
      final e = state.entries[id];
      return AgentResult(
        {
          'status': status,
          'id': id,
          'key': 'catalog:igdb:$igdb',
          'actions': actions,
          if (e != null && !e.deleted) 'rev': mediaRev(e.toJson()),
        },
        switch (status) {
          'deleted' =>
            'Not created: ${shortId(id)} (catalog:igdb:$igdb) was deleted.',
          'exists' =>
            '${e!.title} already exists'
                '${actions.isEmpty ? ' (nothing to change)' : '; values from $source updated'}.',
          _ => 'Created $title (${shortId(id)}).',
        },
      );
    },
  ),
];
