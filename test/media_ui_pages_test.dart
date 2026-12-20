import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/presentation/section_chrome.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/media_state.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/media/ui/media_key_settings.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';
import 'package:tandemlog/media/ui/media_ui_common.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// The Media list, entry and key pages (design/media.md §11) on invented
// data: people Kim and Dana, invented titles, sources and studios.

const people = {kim: 'Kim', dana: 'Dana'};

/// An invented household library for the pages.
class Library {
  Library() {
    ops.apply(
      (s) => [
        ?sourceChange(s, 'playlog', {
          'name': 'Play log',
          'description':
              'Sessions from the console activity feed and the PC launcher.',
          'schedule': 'Checked every 15 minutes.',
          'lastRun': '2026-12-10T12:52:00Z',
        }),
        ?sourceChange(s, 'quests', {
          'name': 'Quest board',
          'description':
              'Open objectives in the planner’s last save. The game saves '
              'only on logout, so this can lag a session.',
          'lastChange': '2026-12-07T11:33:00Z',
        }),
        ?sourceChange(s, 'critics', {
          'name': 'Review sites',
          'description': 'Critic scores and play lengths from review sites.',
          'schedule': 'Nightly.',
          'lastRun': '2026-12-10T08:10:00Z',
        }),
        ?sourceChange(s, 'shelf', {
          'name': 'Media shelf',
          'description': 'Watched episodes per account on the home server.',
          'schedule': 'Every 15 minutes.',
          'lastRun': '2026-12-10T12:45:00Z',
        }),
      ],
    );
    String game(
      String title,
      String released, {
      int ratings = 200,
      Map<String, Object?> extra = const {},
    }) => ops.add(
      title,
      auto: {
        'released': released,
        'igdbRatings': ratings,
        'platforms': ['Lumen Station'],
        'developers': ['Brightmoth Works'],
        'genres': ['Adventure'],
        ...extra,
      },
      source: 'igdb',
    );
    first = game('Starfall Saga', '1987-02-21');
    second = game('Starfall Saga II', '1988-01-14');
    third = game(
      'Starfall: Echo Bell',
      '1993-06-06',
      extra: {
        'versions': [
          {'id': '5101', 'name': 'Echo Bell DX', 'label': 'DX'},
        ],
      },
    );
    fourth = game(
      'Starfall: Tidecaller',
      '2017-03-03',
      extra: {
        'ids': {'igdb': '5200'},
        'addons': [
          {
            'id': '5201',
            'name': 'The Glass Trials',
            'released': '2017-06-30',
            'ratings': 300,
          },
          {
            'id': '5202',
            'name': 'The Lantern Ballad',
            'released': '2017-12-07',
            'ratings': 250,
          },
        ],
      },
    );
    fifth = game(
      'Starfall: Ember Crown',
      '2023-06-22',
      extra: {
        'ids': {'igdb': '5300'},
        'addons': [
          {
            'id': '5301',
            'name': 'Ashes of the Spire',
            'released': '2023-12-11',
            'ratings': 120,
          },
          {
            'id': '5302',
            'name': 'The Rising Gale',
            'released': '2024-04-18',
            'ratings': 90,
          },
        ],
      },
    );
    remake = game(
      'Starfall: Echo Bell',
      '2019-09-20',
      extra: {
        'remakeOf': {'provider': 'igdb', 'id': '5100'},
      },
    );
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          third,
          source: 'igdb',
          auto: {
            'ids': {'igdb': '5100'},
          },
        ),
        ?editEntryChange(s, third, manual: {'version': '5101'}),
      ],
    );
    spinoff = game('Starfall Pinball', '2004-04-01');
    unreleased = game('Starfall: Moonward', '2027-03-18');
    hidden = game('Starfall Picross', '2001-01-01', ratings: 3);
    // Ember Crown's sources: an outside play log and critic scores.
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          fifth,
          source: 'playlog',
          auto: {'lastPlayed': '2026-11-07', 'playMinutes': 948},
        ),
        ?autoEntryChange(
          s,
          fifth,
          source: 'critics',
          auto: {
            'hltbMainMinutes': 2310,
            'hltb100Minutes': 4950,
            'metacritic': 87,
            'ids': {'hltb': '99001', 'metacritic': 'ember-crown'},
          },
        ),
      ],
    );

    // Progress for Kim.
    ops.apply(
      (s) => finishChanges(
        s,
        first,
        person: kim,
        date: '2025-05-02',
        verdict: 'Loved it',
      ),
    );
    ops.apply((s) => finishChanges(s, third, person: kim, date: '2014-08-09'));
    ops.apply(
      (s) => [
        planChange(s, third, person: kim, who: [kim, dana]),
      ],
    );
    ops.apply(
      (s) => finishChanges(
        s,
        fifth,
        person: kim,
        date: '2024-02-11',
        verdict: 'Glad I played it',
        minutes: 2700,
      ),
    );
    ops.apply(
      (s) => startChanges(
        s,
        fifth,
        person: kim,
        watchers: [dana],
        started: '2026-08-30',
        platform: 'PC',
        goal: 'Credits',
      ),
    );
    ops.setNotes(fifth, 'Stopped at the harbor gate; the forge quest is next.');
    ops.apply(
      (s) => [
        ownedChange(s, fifth, {
          'id': uid(902),
          'platform': 'PC',
          'format': 'digital',
          'via': 'Launcher',
        }),
      ],
    );
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          fifth,
          source: 'igdb',
          auto: {
            'ids': {'igdb': '5300'},
          },
        ),
      ],
    );

    // The series list with an excluded member and an included add-on.
    ops.apply(
      (s) => [
        createListChange(id: series, name: 'Starfall', kind: 'Series'),
        listChange(
          series,
          members: [
            for (final e in [
              first,
              second,
              third,
              fourth,
              fifth,
              remake,
              spinoff,
              unreleased,
            ])
              {'entry': e, 'in': true},
            {'entry': hidden, 'auto': true},
          ],
        ),
      ],
    );
    ops.apply(
      (s) => [
        listChange(
          series,
          members: [
            {'entry': spinoff, 'excluded': true},
          ],
        ),
      ],
    );
    ops.apply((s) => addonDecisionChanges(s, fifth, {'5301': 'included'}));

    // An ongoing game fed by outside sources.
    forever = ops.add(
      'Skyhold Online',
      auto: {
        'released': '2004-11-23',
        'platforms': ['PC'],
        'developers': ['Northgate'],
        'genres': ['MMO'],
      },
      source: 'igdb',
    );
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          forever,
          source: 'quests',
          auto: {
            'objectives': {'open': 0, 'label': 'Quest board'},
          },
        ),
        ?autoEntryChange(
          s,
          forever,
          source: 'playlog',
          auto: {'lastPlayed': '2026-12-07', 'playMinutes': 34560},
        ),
      ],
    );
    ops.apply(
      (s) => startChanges(
        s,
        forever,
        person: kim,
        started: '2025-12-01',
        ongoing: true,
      ),
    );

    // A shared watch list of shows and films.
    show = ops.add(
      'Harbor Lights',
      type: 'Show',
      auto: {'released': '2016-07-15', 'episodes': 33},
      source: 'tmdb',
    );
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          show,
          source: 'shelf',
          auto: {
            'watched': {kim: 33, dana: 24},
          },
        ),
      ],
    );
    final films = [
      for (final (t, y) in [
        ('The Long Orbit', '2025-11-14'),
        ('Paper Moons', '1991-07-03'),
        ('Copper Street', '2001-12-07'),
        ('Copper Street Twice', '2004-12-10'),
      ])
        ops.add(t, type: 'Movie', auto: {'released': y}, source: 'tmdb'),
    ];
    show2 = ops.add(
      'Quiet Valley',
      type: 'Show',
      auto: {'released': '2017-02-08', 'episodes': 27},
      source: 'tmdb',
    );
    ops.apply(
      (s) => [
        ?autoEntryChange(
          s,
          show2,
          source: 'shelf',
          auto: {
            'watched': {kim: 6},
          },
        ),
      ],
    );
    ops.apply(
      (s) => finishChanges(s, films[1], person: kim, date: '2026-03-01'),
    );
    ops.apply(
      (s) => [
        playthroughChange(s, films[2], {
          'id': uid(903),
          'state': 'finished',
          'who': [dana],
          'watchers': [kim],
          'finished': '2026-05-01',
          'level': 'Watched',
        }),
      ],
    );
    ops.apply(
      (s) => finishChanges(s, films[3], person: dana, date: '2026-06-01'),
    );
    ops.apply(
      (s) => [
        createListChange(id: path, name: 'Couch Path', owners: [kim, dana]),
        listChange(
          path,
          members: [
            for (final e in [
              films[0],
              show,
              films[1],
              films[2],
              films[3],
              show2,
            ])
              {'entry': e, 'in': true},
          ],
        ),
      ],
    );
  }

  final ops = MediaOps();
  final series = uid(800), path = uid(801);
  late final String first, second, third, fourth, fifth, remake, spinoff;
  late final String unreleased, hidden, forever, show, show2;

  MediaState get state => ops.state;
}

/// Hosts a page over the library; writes go through the app's change
/// builders and rebuild the page, like `MediaStoreBuilder`.
class _Host extends StatefulWidget {
  const _Host(this.lib, this.page);
  final Library lib;
  final Widget Function(MediaState, MediaWrite) page;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final labels = <String>[];

  /// When set, writes wait for it (a write still being admitted).
  Completer<void>? hold;
  Future<void> write(
    String label,
    List<MediaChange> Function(MediaState) plan,
  ) async {
    labels.add(label);
    await hold?.future;
    setState(() => widget.lib.ops.apply(plan));
  }

  @override
  Widget build(BuildContext context) =>
      widget.page(widget.lib.ops.state, write);
}

Future<void> pump(
  WidgetTester tester,
  Library lib,
  Widget Function(MediaState, MediaWrite) page, {
  double width = 390,
  double height = 1600,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        theme: tandemlogTheme(uxBrightness),
        debugShowCheckedModeBanner: false,
        builder: uxBuilder,
        home: _Host(lib, page),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  group('List page', () {
    testWidgets('series rows: marks, version chip, add-ons link, excluded', (
      tester,
    ) async {
      final lib = Library();
      final opened = <(String, MediaEntrySection?)>[];
      await pump(
        tester,
        lib,
        (s, w) => MediaListPage(
          state: s,
          listId: lib.series,
          person: kim,
          people: people,
          onApply: w,
          onOpenEntry: (id, {section}) => opened.add((id, section)),
        ),
      );
      await captureUx(tester, 'list-series');
      // Done: Starfall Saga, Echo Bell (replay planned), Ember Crown (playing);
      // the add-on counts in the total.
      expect(find.text('3 of 8'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.replay), findsOneWidget);
      expect(find.byIcon(Icons.play_circle_outline), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(find.text('DX'), findsOneWidget);
      expect(find.text('Remake of Starfall: Echo Bell'), findsOneWidget);
      expect(find.text('Mar 2027'), findsNothing);
      expect(find.text('Not counted in Starfall'), findsOneWidget);
      // Tidecaller has two undecided add-ons; Ember Crown one (the other is
      // included and shown indented).
      expect(find.text('2 add-ons not decided'), findsOneWidget);
      expect(find.text('1 add-on not decided'), findsOneWidget);
      expect(find.text('Ashes of the Spire'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('media-addons-link-${lib.fourth}')));
      expect(opened.single, (lib.fourth, MediaEntrySection.addons));
      // No caption or explanatory text anywhere.
      expect(find.textContaining('automatic'), findsNothing);
      // Hidden by filter in the menu.
      await tester.tap(find.byKey(const ValueKey('media-list-menu')));
      await tester.pumpAndSettle();
      // An action, worded as one (rc.3 review F27).
      expect(find.text('Show 1 hidden by filter'), findsOneWidget);
      await tester.tap(find.text('Show 1 hidden by filter'));
      await tester.pumpAndSettle();
      expect(find.text('Starfall Picross'), findsOneWidget);
    });

    testWidgets('search narrows rows; no match says so', (tester) async {
      final lib = Library();
      await pump(
        tester,
        lib,
        (s, w) => MediaListPage(
          state: s,
          listId: lib.series,
          person: kim,
          people: people,
          onApply: w,
          onOpenEntry: (_, {section}) {},
        ),
      );
      await tester.tap(find.byKey(const ValueKey('media-list-search-toggle')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('media-list-search')),
        'tide',
      );
      await tester.pumpAndSettle();
      // The subtitle after "Starfall: " is the row's title (2026-12-19,
      // decided row by row); the entry page keeps the full title.
      expect(find.text('Tidecaller'), findsOneWidget);
      expect(find.text('Starfall Saga II'), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('media-list-search')),
        'zzz',
      );
      await tester.pumpAndSettle();
      // Nothing left: the shared empty look, as the sections (rc.9).
      expect(find.byKey(const ValueKey('media-list-empty')), findsOneWidget);
      expect(find.text('Nothing matches'), findsOneWidget);
      expect(find.text('Change the search to see more.'), findsOneWidget);
    });

    testWidgets('dragging a row writes its placement (one Undo)', (
      tester,
    ) async {
      final lib = Library();
      late _HostState host;
      await pump(tester, lib, (s, w) {
        return MediaListPage(
          state: s,
          listId: lib.series,
          person: kim,
          people: people,
          onApply: w,
          onOpenEntry: (_, {section}) {},
        );
      });
      host = tester.state<_HostState>(find.byType(_Host));
      final from = tester.getCenter(
        find.byKey(ValueKey('media-member-row-${lib.second}')),
      );
      final gesture = await tester.startGesture(from);
      await tester.pump(const Duration(seconds: 1));
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump();
      await gesture.moveBy(const Offset(0, -40));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(host.labels, ['Move Starfall Saga II']);
      final order = [
        for (final m in lib.state.list(lib.series)!.members) m.entry.id,
      ];
      expect(order.indexOf(lib.second), lessThan(order.indexOf(lib.first)));
    });

    testWidgets('a dropped row stays where it was dropped while the move is '
        'written (no snap back, rc.8 item 15)', (tester) async {
      final lib = Library();
      await pump(tester, lib, (s, w) {
        return MediaListPage(
          state: s,
          listId: lib.series,
          person: kim,
          people: people,
          onApply: w,
          onOpenEntry: (_, {section}) {},
        );
      });
      final host = tester.state<_HostState>(find.byType(_Host));
      host.hold = Completer<void>();
      double y(String id) =>
          tester.getTopLeft(find.byKey(ValueKey('media-member-row-$id'))).dy;
      expect(y(lib.second), greaterThan(y(lib.first)));
      final gesture = await tester.startGesture(
        tester.getCenter(
          find.byKey(ValueKey('media-member-row-${lib.second}')),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump();
      await gesture.moveBy(const Offset(0, -40));
      await tester.pump();
      await gesture.up();
      // Every frame after the drop: the row is already in its new place.
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(y(lib.second), lessThan(y(lib.first)), reason: 'frame $i');
      }
      host.hold!.complete();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(y(lib.second), lessThan(y(lib.first)), reason: 'after $i');
      }
      await tester.pumpAndSettle();
      expect(host.labels, ['Move Starfall Saga II']);
      expect(y(lib.second), lessThan(y(lib.first)));
    });

    testWidgets('shared list: each owner’s progress, no source lines', (
      tester,
    ) async {
      final lib = Library();
      await pump(
        tester,
        lib,
        (s, w) => MediaListPage(
          state: s,
          listId: lib.path,
          person: kim,
          people: people,
          onApply: w,
          onOpenEntry: (_, {section}) {},
        ),
        height: 800,
      );
      await captureUx(tester, 'list-shared');
      Finder mark(String name, {bool done = true, int? watched}) =>
          find.byWidgetPredicate(
            (w) =>
                w is MediaPersonMark &&
                w.name == name &&
                w.done == done &&
                (watched == null || w.watched == watched),
          );
      expect(mark('Kim'), findsNWidgets(3));
      expect(mark('Dana', done: false, watched: 24), findsOneWidget);
      expect(find.text('24/33'), findsOneWidget);
      expect(mark('Dana'), findsNWidgets(2));
      expect(mark('Kim', done: false, watched: 6), findsOneWidget);
      // Copper Street was watched together: done for the list.
      expect(find.text('1 of 6'), findsOneWidget);
      expect(find.textContaining('automatic'), findsNothing);
      expect(find.textContaining('Media shelf'), findsNothing);
    });

    // A row's trailing values (each owner's progress, Next) and line 2 are
    // never cut at large text: the title and version chip give way
    // (q:ux:media-list-row-trailing-overflow).
    for (final width in [360.0, 384.0, 412.0]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets('list rows keep their trailing values at $width dp, '
            '${(scale * 100).toInt()}% text', (tester) async {
          final lib = Library();
          const label = 'Nintendo Switch Definitive Edition Plus';
          final e = lib.ops.add(
            'Starfall: Echo Bell Remaster',
            auto: {
              'released': '2012-02-02',
              'versions': [
                {'id': '8101', 'name': 'Echo Bell $label', 'label': label},
              ],
            },
            source: 'igdb',
          );
          lib.ops.apply(
            (s) => [
              ?editEntryChange(s, e, manual: {'version': '8101'}),
            ],
          );
          lib.ops.apply(
            (s) => [
              listChange(
                lib.series,
                members: [
                  {'entry': e, 'in': true},
                ],
              ),
            ],
          );
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          for (final list in [lib.path, lib.series]) {
            await pump(
              tester,
              lib,
              (s, w) => MediaListPage(
                state: s,
                listId: list,
                person: kim,
                people: people,
                onApply: w,
                onOpenEntry: (_, {section}) {},
              ),
              width: width,
              height: 1400,
            );
            expect(tester.takeException(), isNull, reason: list);
            await captureUx(
              tester,
              'list-rows-${list == lib.path ? 'shared' : 'series'}-'
              '${width.toInt()}-${(scale * 100).toInt()}',
            );
            final values = list == lib.path
                ? ['24/33', '6/27', 'Next']
                : ['Next'];
            for (final v in values) {
              final p = tester.renderObject<RenderParagraph>(find.text(v));
              expect(
                p.size.width,
                greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity)),
                reason: '$v is cut',
              );
              final r = tester.getRect(find.text(v));
              expect(r.right, lessThanOrEqualTo(width), reason: v);
            }
            // rc.8 item 5: where the owner columns would leave the title a
            // few letters, the title takes the row and wraps; year and
            // progress go on the line below.
            if (list == lib.path) {
              final stacked = find.byWidgetPredicate(
                (w) =>
                    w.key is ValueKey<String> &&
                    (w.key as ValueKey<String>).value.startsWith(
                      'media-member-stacked-',
                    ),
              );
              if (scale >= 2 && width <= 390) {
                expect(stacked, findsWidgets);
              }
              if (scale == 1) expect(stacked, findsNothing);
            }
          }
        });
      }
    }

    testWidgets('two runs: Solo | Together switch picks the run', (
      tester,
    ) async {
      final lib = Library();
      lib.ops.apply(
        (s) => createRunChanges(
          s,
          id: uid(810),
          list: lib.series,
          person: kim,
          queue: 'Solo',
        ),
      );
      lib.ops.apply(
        (s) => createRunChanges(
          s,
          id: uid(811),
          list: lib.series,
          person: kim,
          queue: 'Together',
          scope: 'chosen',
          members: {lib.second: true, lib.fourth: true},
        ),
      );
      await pump(
        tester,
        lib,
        (s, w) => MediaListPage(
          state: s,
          listId: lib.series,
          runId: uid(810),
          person: kim,
          people: people,
          onApply: w,
          onOpenEntry: (_, {section}) {},
        ),
      );
      // Echo Bell is done with a replay planned with Dana: a Together plan,
      // so Kim's Solo run still counts it done (rc.11: a plan counts in the
      // run's company).
      expect(find.text('Solo · 3 of 8'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('media-run-switch')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Together').last);
      await tester.pumpAndSettle();
      expect(find.text('Together · 0 of 2'), findsOneWidget);
      await captureUx(tester, 'list-run-together');
      // Members the Together run leaves out are their own group, apart
      // from the ones the list doesn't count.
      expect(find.text('Left out of Together run'), findsOneWidget);
    });
  });

  group('Entry page', () {
    testWidgets(
      'game: playthrough, add-ons, lists, earlier, details, sources',
      (tester) async {
        final lib = Library();
        final links = <Uri>[];
        await pump(
          tester,
          lib,
          (s, w) => MediaEntryPage(
            state: s,
            entryId: lib.fifth,
            person: kim,
            people: people,
            onApply: w,
            onOpenList: (_, {runId}) {},
            onOpenLink: links.add,
            searchCatalog: (q, e) async => const [],
          ),
          height: 2000,
        );
        await captureUx(tester, 'entry-game');
        expect(find.text('Playing now'), findsOneWidget);
        expect(find.text('I play, Dana watches'), findsOneWidget);
        expect(find.text('Credits'), findsOneWidget);
        expect(find.text('Play log · automatic'), findsNWidgets(2));
        expect(find.text('Add-ons · 1 not decided'), findsOneWidget);
        expect(find.text('Leave off'), findsOneWidget);
        expect(find.text('2024 · DLC · not decided'), findsOneWidget);
        expect(find.text('Earlier playthroughs'), findsOneWidget);
        expect(find.text('Credits · Glad I played it · 45 h'), findsOneWidget);
        expect(find.text('Synced from'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('media-source-playlog')),
          findsOneWidget,
        );
        expect(find.text('Review sites · automatic'), findsNWidgets(3));
        expect(
          find.text(
            'Sessions from the console activity feed and the PC launcher.',
          ),
          findsOneWidget,
        );
        expect(find.text('IGDB · automatic'), findsWidgets);
        expect(find.textContaining('Watched together'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('media-link-HLTB')));
        expect(links.single.host, 'howlongtobeat.com');
      },
    );

    testWidgets('add-on switch and Leave off decide; line disappears', (
      tester,
    ) async {
      final lib = Library();
      await pump(
        tester,
        lib,
        (s, w) => MediaEntryPage(
          state: s,
          entryId: lib.fourth,
          person: kim,
          people: people,
          onApply: w,
          onOpenList: (_, {runId}) {},
          section: MediaEntrySection.addons,
        ),
      );
      expect(find.text('Add-ons · 2 not decided'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('media-addon-5201')));
      await tester.pumpAndSettle();
      expect(lib.state.entries[lib.fourth]!.addonDecisions['5201'], 'included');
      await tester.tap(find.byKey(const ValueKey('media-addons-leave-off')));
      await tester.pumpAndSettle();
      expect(lib.state.entries[lib.fourth]!.addonDecisions['5202'], 'skipped');
      expect(find.text('Add-ons'), findsOneWidget);
      expect(find.text('Leave off'), findsNothing);
      expect(
        lib.state.entries[lib.fourth]!.undecidedAddons(lib.state.today),
        isEmpty,
      );
    });

    testWidgets('finish, note and played today write through the builders', (
      tester,
    ) async {
      final lib = Library();
      await pump(
        tester,
        lib,
        (s, w) => MediaEntryPage(
          state: s,
          entryId: lib.fifth,
          person: kim,
          people: people,
          onApply: w,
          onOpenList: (_, {runId}) {},
        ),
        height: 2000,
      );
      await captureUx(tester, 'rc8-entry-run-card');
      // Played today is the run's action, not the notes editor's (rc.8
      // item 1); notes open from the entry's Notes section (item 2).
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('media-note-text')),
          matching: find.text('Played today'),
        ),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('media-entry-played-today')));
      await tester.pumpAndSettle();
      expect(lib.state.entries[lib.fifth]!.manual['lastPlayed'], '2026-12-10');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('media-entry-body')),
          matching: find.widgetWithText(OutlinedButton, 'Notes'),
        ),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('media-entry-finish')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-verdict-Loved it')));
      await tester.pumpAndSettle();
      final e = lib.state.entries[lib.fifth]!;
      expect(e.activeOf(kim), isNull);
      expect(e.playthroughs.last.verdict, 'Loved it');
      expect(find.text('Playing now'), findsNothing);
    });

    testWidgets('Last played: an earlier date than the sources show is '
        'refused before saving, a later one shows', (tester) async {
      final lib = Library();
      await pump(
        tester,
        lib,
        (s, w) => MediaEntryPage(
          state: s,
          entryId: lib.fifth,
          person: kim,
          people: people,
          onApply: w,
          onOpenList: (_, {runId}) {},
        ),
        height: 2000,
      );
      await tester.tap(
        find.byKey(const ValueKey('media-entry-field-lastPlayed')),
      );
      await tester.pumpAndSettle();
      // Said up front: what the sources show and that only later counts.
      expect(
        find.textContaining('shows Nov 7. Only a later date changes it.'),
        findsOneWidget,
      );
      Future<void> type(String date) async {
        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey('media-field-value')),
            matching: find.byType(TextField),
          ),
          date,
        );
        await tester.pumpAndSettle();
      }

      bool saveEnabled() {
        final b = tester.widget<ButtonStyleButton>(
          find.ancestor(
            of: find.descendant(
              of: find.byKey(const ValueKey('media-field-dialog')),
              matching: find.text('Save'),
            ),
            matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
          ),
        );
        return b.onPressed != null;
      }

      await type('2026-10-01');
      expect(
        find.textContaining("An earlier date wouldn't change Last played."),
        findsOneWidget,
      );
      expect(saveEnabled(), isFalse);
      await type('2026-11-20');
      expect(find.textContaining("wouldn't change"), findsNothing);
      expect(saveEnabled(), isTrue);
      await tester.tap(find.byKey(const ValueKey('media-field-save')));
      await tester.pumpAndSettle();
      expect(lib.state.entries[lib.fifth]!.lastPlayed, '2026-11-20');
      expect(find.text('Nov 20'), findsOneWidget);
    });

    testWidgets('two runs at once: Start asks who; each run has its own '
        'actions and finishes on its own', (tester) async {
      final lib = Library();
      await pump(
        tester,
        lib,
        (s, w) => MediaEntryPage(
          state: s,
          entryId: lib.second,
          person: kim,
          people: people,
          onApply: w,
          onOpenList: (_, {runId}) {},
        ),
      );
      expect(
        find.byKey(const ValueKey('media-entry-start-another')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('media-entry-start')));
      await tester.pumpAndSettle();
      expect(
        [
          for (final t in tester.widgetList<Text>(
            find.descendant(
              of: find.byKey(const ValueKey('media-start-company')),
              matching: find.byType(Text),
            ),
          ))
            t.data,
        ],
        [
          'Start Starfall Saga II',
          'Solo',
          'I play, Dana watches',
          'Together with Dana',
          'Dana plays, I watch',
          'Cancel',
        ],
      );
      await tester.tap(
        find.byKey(const ValueKey('media-start-together-$dana')),
      );
      await tester.pumpAndSettle();
      var e = lib.state.entries[lib.second]!;
      expect(e.activeOf(kim)!.who, [kim, dana]..sort());
      expect(find.text('Together with Dana'), findsOneWidget);

      // Start another run: the together one is no longer offered.
      await tester.tap(find.byKey(const ValueKey('media-entry-start-another')));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('media-start-together-$dana')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('media-start-solo')));
      await tester.pumpAndSettle();
      e = lib.state.entries[lib.second]!;
      final runs = e.activesOf(kim);
      expect(runs, hasLength(2));
      // Each run's heading says which run it is, Solo included.
      expect(find.text('Playing now'), findsNothing);
      expect(find.text('Solo'), findsOneWidget);
      expect(find.text('Together with Dana'), findsOneWidget);
      // Both companies run: nothing left to start for Kim alone… except the
      // watched ones, so Start another run stays.
      expect(
        find.byKey(const ValueKey('media-entry-start-another')),
        findsOneWidget,
      );
      await captureUx(tester, 'entry-two-runs');

      // Finish the together run (the second section) only.
      final together = runs.firstWhere((p) => p.who.length == 2);
      await tester.tap(
        find.byKey(ValueKey('media-entry-finish-${together.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-verdict-Loved it')));
      await tester.pumpAndSettle();
      e = lib.state.entries[lib.second]!;
      expect(e.activesOf(kim).single.who, [kim]);
      final finished = e.playthroughs.singleWhere((p) => p.id == together.id);
      expect((finished.state, finished.verdict), ('finished', 'Loved it'));
      // One run again: the plain heading, Solo needs no With row.
      expect(find.text('Playing now'), findsOneWidget);
      expect(find.text('Solo'), findsNothing);
      expect(find.text('Earlier playthroughs'), findsOneWidget);
    });

    testWidgets('tapping the notes edits the one undated field', (
      tester,
    ) async {
      final lib = Library();
      await pump(
        tester,
        lib,
        (s, w) => MediaEntryPage(
          state: s,
          entryId: lib.fifth,
          person: kim,
          people: people,
          onApply: w,
          onOpenList: (_, {runId}) {},
          textEngine: mediaTestEngine,
        ),
        height: 2000,
      );
      await captureUx(tester, 'rc8-entry-notes');
      final row = find.byKey(const ValueKey('media-entry-notes'));
      await tester.tap(row);
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('media-note-text'));
      expect(
        tester.widget<TextField>(field).controller!.text,
        'Stopped at the harbor gate; the forge quest is next.',
      );
      // Undated: the editor has no date control.
      expect(find.byIcon(Icons.event), findsNothing);
      await tester.enterText(field, 'Past the harbor gate.');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('media-note-save')));
      await tester.pumpAndSettle();
      expect(lib.state.entries[lib.fifth]!.notesText, 'Past the harbor gate.');
      expect(find.text('Past the harbor gate.'), findsOneWidget);
      // Cancel writes nothing.
      final before = lib.ops.all.length;
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(lib.ops.all.length, before);
      // Clearing the text empties the field; the section goes.
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.enterText(field, '');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('media-note-save')));
      await tester.pumpAndSettle();
      expect(lib.state.entries[lib.fifth]!.notesText, isEmpty);
      expect(row, findsNothing);
    });

    testWidgets('ongoing: source rows, Set a goal, no explanatory text', (
      tester,
    ) async {
      final lib = Library();
      await pump(
        tester,
        lib,
        (s, w) => MediaEntryPage(
          state: s,
          entryId: lib.forever,
          person: kim,
          people: people,
          onApply: w,
          onOpenList: (_, {runId}) {},
        ),
        height: 1100,
      );
      await captureUx(tester, 'entry-ongoing');
      expect(find.text('Ongoing'), findsOneWidget);
      expect(find.text('None open'), findsOneWidget);
      expect(find.text('Quest board · automatic'), findsNothing);
      expect(find.text('576 h'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('media-entry-set-goal')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('media-goal-text')),
        'Glider mount',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-goal-save')));
      await tester.pumpAndSettle();
      final p = lib.state.entries[lib.forever]!.activeOf(kim)!;
      expect((p.state, p.goal), ('inProgress', 'Glider mount'));
    });

    testWidgets('show: watched per person from its source', (tester) async {
      final lib = Library();
      await pump(
        tester,
        lib,
        (s, w) => MediaEntryPage(
          state: s,
          entryId: lib.show,
          person: dana,
          people: people,
          onApply: w,
          onOpenList: (_, {runId}) {},
        ),
        height: 900,
      );
      await captureUx(tester, 'entry-show');
      expect(find.text('24 of 33'), findsOneWidget);
      expect(find.text('33 of 33 episodes'), findsOneWidget);
      expect(find.text('Media shelf · automatic'), findsNWidgets(2));
      expect(find.byKey(const ValueKey('media-source-shelf')), findsOneWidget);
      expect(find.textContaining('Watched together'), findsNothing);
    });

    testWidgets('TMDB match rows: poster, film or show, votes, overview, '
        'most voted first (rc.8 item 11)', (tester) async {
      final lib = Library();
      final e = lib.ops.add(
        'Wine Dark Sea',
        type: 'Movie',
        auto: {
          'matches': [
            {'id': 'movie:12', 'name': 'Wine Dark Sea', 'released': '2026'},
            {
              'id': 'tv:13',
              'name': 'Wine Dark Sea',
              'released': '2026',
              'ratings': 3,
              'overview': 'Behind the scenes of the film.',
            },
            {
              'id': 'movie:11',
              'name': 'Wine Dark Sea',
              'released': '2026',
              'ratings': 6065,
              'overview': 'A king sails home from a long war.',
            },
          ],
        },
        source: 'tmdb',
      );
      await pump(
        tester,
        lib,
        (s, w) => MediaEntryPage(
          state: s,
          entryId: e,
          person: kim,
          people: people,
          onApply: w,
          onOpenList: (_, {runId}) {},
        ),
      );
      await captureUx(tester, 'rc8-choose-match');
      final ys = [
        for (final id in ['movie:11', 'tv:13', 'movie:12'])
          tester.getTopLeft(find.byKey(ValueKey('media-match-$id'))).dy,
      ];
      expect(ys, orderedEquals([...ys]..sort()));
      expect(find.text('2026 · Film · 6,065 votes'), findsOneWidget);
      expect(find.text('A king sails home from a long war.'), findsOneWidget);
      expect(find.text('2026 · Show · 3 votes'), findsOneWidget);
      expect(find.text('Behind the scenes of the film.'), findsOneWidget);
      expect(find.text('2026 · Film'), findsOneWidget);
    });

    testWidgets('a link TMDB no longer has says so on the entry page and '
        'offers the relink search (rc.8 item 6)', (tester) async {
      final lib = Library();
      final e = lib.ops.add(
        'Paper Comet',
        type: 'Movie',
        auto: {
          'ids': {'tmdb': 'movie:796'},
        },
        source: 'import',
      );
      lib.ops.apply(
        (s) => [
          autoEntryChange(
            s,
            e,
            source: 'tmdb',
            auto: {'linkGone': 'movie:796'},
          )!,
        ],
      );
      await pump(
        tester,
        lib,
        (s, w) => MediaEntryPage(
          state: s,
          entryId: e,
          person: kim,
          people: people,
          onApply: w,
          onOpenList: (_, {runId}) {},
          searchCatalog: (q, entry) async => const [
            MediaCatalogPick(
              key: 'tmdb',
              id: 'movie:701',
              title: 'Paper Comet',
            ),
          ],
        ),
      );
      await captureUx(tester, 'rc8-link-gone');
      expect(find.text('TMDB no longer has this title'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('media-entry-link-gone-relink')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('media-relink-tmdb-movie:701')),
      );
      await tester.pumpAndSettle();
      expect(lib.state.entries[e]!.ids['tmdb'], 'movie:701');
      expect(find.text('TMDB no longer has this title'), findsNothing);
    });

    testWidgets('choose match and Wrong game? write a manual link', (
      tester,
    ) async {
      final lib = Library();
      final e = lib.ops.add(
        'Hollow Tide',
        auto: {
          'matches': [
            {'id': '7001', 'name': 'Hollow Tide', 'released': '1999'},
            {'id': '7002', 'name': 'Hollow Tide', 'released': '2021'},
          ],
        },
        source: 'igdb',
      );
      await pump(
        tester,
        lib,
        (s, w) => MediaEntryPage(
          state: s,
          entryId: e,
          person: kim,
          people: people,
          onApply: w,
          onOpenList: (_, {runId}) {},
          searchCatalog: (q, entry) async => const [
            MediaCatalogPick(key: 'igdb', id: '7003', title: 'Hollow Tide DX'),
          ],
        ),
      );
      expect(find.text('Choose match'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('media-match-7002')));
      await tester.pumpAndSettle();
      expect(lib.state.entries[e]!.ids['igdb'], '7002');
      expect(find.text('Choose match'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('media-entry-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wrong game?'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-relink-igdb-7003')));
      await tester.pumpAndSettle();
      expect(lib.state.entries[e]!.ids['igdb'], '7003');
    });
  });

  group('Key settings', () {
    testWidgets('enter, replace and remove a key; value never shown', (
      tester,
    ) async {
      final lib = Library();
      await pump(
        tester,
        lib,
        (s, w) => Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: MediaKeySettings(state: s, onApply: w),
          ),
        ),
        height: 500,
      );
      expect(find.text('Not set'), findsNWidgets(2));
      expect(find.textContaining('IGDB.com'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('media-key-igdb')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('media-key-field-igdb.clientId')),
        'invented-client',
      );
      await tester.enterText(
        find.byKey(const ValueKey('media-key-field-igdb.clientSecret')),
        'invented-secret',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-key-save')));
      await tester.pumpAndSettle();
      final host = tester.state<_HostState>(find.byType(_Host));
      expect(host.labels, ['IGDB key changed']);
      expect(lib.state.setting('igdb.clientSecret'), 'invented-secret');
      expect(find.text('Set'), findsOneWidget);
      expect(find.textContaining('invented'), findsNothing);
      expect(
        find.byKey(const ValueKey('media-key-credit-igdb')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('media-key-credit-tmdb')), findsNothing);
      await captureUx(tester, 'settings-keys');
      await tester.tap(find.byKey(const ValueKey('media-key-igdb')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-key-remove')));
      await tester.pumpAndSettle();
      expect(lib.state.settingsSet, isEmpty);
      expect(find.text('Not set'), findsNWidgets(2));
      expect(host.labels, ['IGDB key changed', 'IGDB key changed']);
    });
  });

  group('Films and shows are watched, not started (rc.8 item 9)', () {
    Widget page(MediaState s, MediaWrite w, String id) => MediaEntryPage(
      state: s,
      entryId: id,
      person: kim,
      people: people,
      onApply: w,
      onOpenList: (_, {runId}) {},
      searchCatalog: (q, e) async => const [],
    );

    testWidgets('a film: Watched, asked who with, then a rewatch', (
      tester,
    ) async {
      final lib = Library();
      final film = lib.ops.add('Paper Comet', type: 'Movie');
      await pump(tester, lib, (s, w) => page(s, w, film), height: 1400);
      await captureUx(tester, 'rc8-entry-film');
      expect(find.text('Start'), findsNothing);
      expect(find.text('Plan'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('media-entry-watched')));
      await tester.pumpAndSettle();
      await captureUx(tester, 'rc8-film-who-with');
      expect(find.text('Just me'), findsOneWidget);
      expect(find.text('I play, Dana watches'), findsNothing);
      // One look with Watched up to… (rc.8 review): radios + Save.
      expect(find.text('Who with'), findsOneWidget);
      await tester.tap(find.text('With Dana'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final p = lib.state.entries[film]!.playthroughs.single;
      expect(p.state, 'finished');
      expect(p.who, [kim, dana]..sort());
      expect(p.level, 'Watched');
      expect(lib.state.doneFor(lib.state.entries[film]!, dana), isTrue);
      expect(find.text('Plan a rewatch'), findsOneWidget);
      // One height for the whole row (rc.8 item 8).
      final heights = {
        for (final k in ['media-entry-watched', 'media-entry-plan-replay'])
          tester.getSize(find.byKey(ValueKey(k))).height,
      };
      expect(heights, hasLength(1));
      await captureUx(tester, 'rc8-entry-film-watched');
      // The viewing is listed once, with its date and who with in the
      // dialog's words (rc.8 review).
      expect(find.text('Viewings'), findsOneWidget);
      expect(find.text('Last watched'), findsNothing);
      expect(find.textContaining('With Dana'), findsOneWidget);
      expect(find.textContaining('Together'), findsNothing);
    });

    testWidgets('a show: Watched up to… counts episodes; partway it is '
        'Watching now; at the end it is a finished viewing', (tester) async {
      final lib = Library();
      final show = lib.ops.add(
        'Tin Lantern',
        type: 'Show',
        auto: {'episodes': 4},
        source: 'shelf',
      );
      await pump(tester, lib, (s, w) => page(s, w, show), height: 1400);
      expect(find.text('Start'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('media-entry-watched-up-to')));
      await tester.pumpAndSettle();
      await captureUx(tester, 'rc8-watched-up-to');
      expect(find.text('Episode 1 of 4'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('media-watched-up-to-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(lib.state.entries[show]!.watched[kim], 2);
      expect(lib.state.entries[show]!.watched[dana], isNull);
      await captureUx(tester, 'rc8-entry-show-watching');
      expect(find.text('Watching now'), findsOneWidget);
      // My own count is labelled as what it is, not with my name.
      expect(find.text('Progress'), findsOneWidget);
      expect(find.text('Kim'), findsNothing);
      expect(find.text('Drop'), findsOneWidget);
      expect([
        for (final g in lib.state.view(kim).inProgress)
          for (final r in g.rows) r.entry.id,
      ], contains(show));
      await tester.tap(find.byKey(const ValueKey('media-entry-watched-up-to')));
      await tester.pumpAndSettle();
      expect(find.text('Episode 3 of 4'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('media-watched-up-to-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final e = lib.state.entries[show]!;
      expect(e.watched[kim], 4);
      expect(e.playthroughs.single.state, 'finished');
      expect([
        for (final g in lib.state.view(kim).inProgress)
          for (final r in g.rows) r.entry.id,
      ], isNot(contains(show)));
    });
  });

  // rc.8 gave every entry-page action row one height (request 2026-12-14),
  // but its check ran at phone density. On a desktop the theme's default
  // density is compact; the filled button kept 48 dp and the outlined ones
  // shrank to 40 (request 2026-12-18 on Windows, "Didn't we already
  // normalize these button sizes?"). Every row, every platform.
  group('Entry page action rows: one height on every platform (rc.9)', () {
    Widget page(MediaState s, MediaWrite w, String id) => MediaEntryPage(
      state: s,
      entryId: id,
      person: kim,
      people: people,
      onApply: w,
      onOpenList: (_, {runId}) {},
      searchCatalog: (q, e) async => const [],
    );

    for (final platform in TargetPlatform.values) {
      testWidgets('${platform.name}: Start/Plan, Start/Remove, Finish/Drop, '
          'Watched/Plan', (tester) async {
        final lib = Library();
        final film = lib.ops.add('Paper Comet', type: 'Movie');
        // The app builds its theme for the platform it runs on.
        debugDefaultTargetPlatformOverride = platform;
        try {
          var rows = 0;
          for (final id in [lib.second, lib.third, lib.fifth, film]) {
            await pump(tester, lib, (s, w) => page(s, w, id), height: 2400);
            final actions = find.byWidgetPredicate(
              (w) => w.runtimeType.toString() == '_Actions',
            );
            for (final row in actions.evaluate()) {
              final buttons = find.descendant(
                of: find.byWidget(row.widget),
                matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
              );
              // An empty row draws nothing (no stray gap).
              if (buttons.evaluate().isEmpty) {
                expect(tester.getSize(find.byWidget(row.widget)).height, 0);
                continue;
              }
              final heights = {
                for (final b in buttons.evaluate())
                  (b.renderObject! as RenderBox).size.height,
              };
              expect(heights, hasLength(1), reason: '$id: $heights');
              // The app's touch height, on desktops too.
              expect(heights.single, 48, reason: id);
              rows++;
            }
          }
          expect(rows, greaterThanOrEqualTo(4));
          // Linux has the desktop's compact density, as Windows, and a
          // font the test can draw.
          if (platform == TargetPlatform.linux) {
            // A planned run's Start/Remove at the report's window size.
            for (final (i, id) in [lib.second, lib.third].indexed) {
              await pump(
                tester,
                lib,
                (s, w) => page(s, w, id),
                width: 708,
                height: 900,
              );
              await tester.pumpAndSettle();
              await captureUx(tester, 'rc9-actions-desktop-$i');
            }
          }
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }
  });

  // A title the app bar cuts can be read in full on the page itself; one
  // that fits isn't repeated (rc.9, request 2026-12-18: "Is there a way to
  // view these full list/item titles that are cut off? It's fine to cut
  // them off to keep the views reasonable, but there should be a way to see
  // the whole thing, right?").
  group('Full titles (rc.9)', () {
    const long =
        'Starfall Chronicles: The Lantern Ballad of the Glass Spire — '
        'Definitive Edition';
    Widget entry(MediaState s, MediaWrite w, String id) => MediaEntryPage(
      state: s,
      entryId: id,
      person: kim,
      people: people,
      onApply: w,
      onOpenList: (_, {runId}) {},
    );
    Widget list(MediaState s, MediaWrite w, String id) => MediaListPage(
      state: s,
      listId: id,
      person: kim,
      people: people,
      onApply: w,
      onOpenEntry: (_, {section}) {},
    );

    String? fullText(WidgetTester tester, String key) {
      final f = find.byKey(ValueKey(key));
      if (f.evaluate().isEmpty) return null;
      final t = tester.widget<Text>(
        find.descendant(of: f, matching: find.byType(Text)),
      );
      // Readable: it isn't clipped by its row either.
      expect(tester.getSize(f).width, greaterThan(100));
      // Wrapped, never cut.
      expect(t.maxLines, isNull);
      expect(t.overflow, isNot(TextOverflow.ellipsis));
      return t.data;
    }

    testWidgets('entry page: cut at phone width, whole in a wide window', (
      tester,
    ) async {
      final lib = Library();
      final id = lib.ops.add(long, source: 'igdb');
      await pump(tester, lib, (s, w) => entry(s, w, id));
      await tester.pumpAndSettle();
      await captureUx(tester, 'rc9-entry-full-title');
      expect(fullText(tester, 'media-entry-full-title'), long);
      // A desktop window (708 x 559, as the report's screenshots) cuts it too.
      await pump(
        tester,
        lib,
        (s, w) => entry(s, w, id),
        width: 708,
        height: 559,
      );
      await tester.pumpAndSettle();
      await captureUx(tester, 'rc9-entry-full-title-leela');
      expect(fullText(tester, 'media-entry-full-title'), long);
      // Wide enough for it all: the title is in the bar only.
      await pump(tester, lib, (s, w) => entry(s, w, id), width: 1400);
      await tester.pumpAndSettle();
      expect(fullText(tester, 'media-entry-full-title'), isNull);
      // A short title never repeats.
      await pump(tester, lib, (s, w) => entry(s, w, lib.first));
      await tester.pumpAndSettle();
      expect(fullText(tester, 'media-entry-full-title'), isNull);
    });

    testWidgets('entry page at large text: Not set names stay whole', (
      tester,
    ) async {
      final lib = Library();
      final id = lib.ops.add('Lantern Moth', source: 'igdb');
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, lib, (s, w) => entry(s, w, id));
      await tester.pumpAndSettle();
      // Too wide beside the label at a phone's width: the names go below
      // it, each on one line (a wrapped "HLTB main story" read as two).
      expect(
        find.byKey(const ValueKey('media-entry-not-set-stacked')),
        findsOneWidget,
      );
      final main = find.descendant(
        of: find.byKey(const ValueKey('media-entry-field-hltbMainMinutes')),
        matching: find.byType(Text),
      );
      expect(tester.widget<Text>(main).data, 'HLTB main story');
      expect(tester.getSize(main).height, lessThan(2 * 14 * 2));
      // A wide window keeps them beside the label.
      await pump(tester, lib, (s, w) => entry(s, w, id), width: 1000);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('media-entry-not-set-stacked')),
        findsNothing,
      );
    });

    testWidgets('list page: the list name in full above its notes and games', (
      tester,
    ) async {
      final lib = Library();
      lib.ops.apply((s) => [createListChange(id: uid(990), name: long)]);
      await pump(tester, lib, (s, w) => list(s, w, uid(990)));
      await tester.pumpAndSettle();
      await captureUx(tester, 'rc9-list-full-title');
      expect(fullText(tester, 'media-list-full-title'), long);
      // No games yet: the sections' empty look (icon, bold line, hint),
      // not a small plain line (rc.9, ux-principles 43).
      final empty = find.byKey(const ValueKey('media-list-empty'));
      expect(empty, findsOneWidget);
      expect(find.byType(SectionEmptyState), findsOneWidget);
      expect(find.text('Nothing in this list yet'), findsOneWidget);
      expect(find.text('No members yet'), findsNothing);
      // Nothing to count or search in an empty list.
      expect(find.byKey(const ValueKey('media-list-count')), findsNothing);
      expect(
        find.byKey(const ValueKey('media-list-search-toggle')),
        findsNothing,
      );
      await pump(
        tester,
        lib,
        (s, w) => list(s, w, uid(990)),
        width: 708,
        height: 559,
      );
      await tester.pumpAndSettle();
      await captureUx(tester, 'rc9-list-full-title-leela');
      expect(fullText(tester, 'media-list-full-title'), long);
      await pump(tester, lib, (s, w) => list(s, w, lib.series));
      await tester.pumpAndSettle();
      expect(fullText(tester, 'media-list-full-title'), isNull);
    });
  });
}
