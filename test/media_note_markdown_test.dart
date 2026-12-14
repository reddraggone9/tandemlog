import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/ui/media_entry_page.dart';
import 'package:tandemlog/media/ui/media_note_markdown.dart';
import 'package:tandemlog/presentation/tandemlog_theme.dart';

import 'food_expiry_guidance_test.dart' show loadSdkRoboto;
import 'support/media_ops.dart';
import 'support/ux_capture.dart';

// Media notes render as Markdown on the entry page (design/media.md §11
// "Notes"). Invented note texts in the shapes the imported notes use:
// link lists with long URLs, nested lists, task boxes, headings, fenced
// code, hard breaks, CRLF line ends.

const guideNote =
    '- [Good Mentor](https://forum.example.test/r/guides/comments/1abc/'
    'unraveling_the_hidden_mentor_counter/?share_id=9Jsed&utm_medium='
    'android_app&utm_source=share&utm_term=1)\n'
    '- [Romance](https://forum.example.test/r/guides/comments/2def/'
    'romance_variables_conditions/)\n'
    '- [Perfect Run Guide](https://guides.example.test/walkthroughs/'
    'perfect-run-guide/#h-episode-3-part-1)\n'
    '- [Hacking List](https://community.example.test/sharedfiles/'
    'filedetails/?id=3608959704#:~:text=This%20guide%20provides%20a%20'
    'clear%20breakdown%20of,don%27t%20miss%20any%20events)';

Future<void> pumpNote(
  WidgetTester tester,
  String text, {
  required List<Uri> links,
  required List<String> edits,
  double width = 412,
  double height = 900,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        theme: tandemlogTheme(Brightness.dark),
        debugShowCheckedModeBanner: false,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            children: [
              MediaNoteTile(
                key: const ValueKey('note'),
                text: text,
                onTap: () => edits.add('edit'),
                onOpenLink: links.add,
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// An entry page for [title] with one note, as the app hosts it; writes
/// rebuild it. Returns the ops (state) for checks.
Future<MediaOps> pumpEntryWithNote(
  WidgetTester tester,
  String title,
  String note, {
  String? date = '2026-01-09',
  required List<Uri> links,
  double textScale = 1,
  double height = 900,
  double width = 412,
  Brightness brightness = Brightness.dark,
  List<String> more = const [],
  bool older = false,
}) async {
  final ops = MediaOps();
  final id = ops.add(title, auto: {'released': '2025-10-22'}, source: 'igdb');
  if (older) {
    // Dated notes from before the single field (rc.6 and earlier).
    ops.apply(
      (s) => [
        noteChange(s, id, {'id': uid(701), 'date': date, 'text': note}),
        for (final (i, t) in more.indexed)
          noteChange(s, id, {'id': uid(710 + i), 'date': null, 'text': t}),
      ],
    );
  } else {
    ops.setNotes(id, [note, ...more].join('\n\n'));
  }
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ux-root'),
      child: MaterialApp(
        theme: tandemlogTheme(brightness),
        debugShowCheckedModeBanner: false,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: StatefulBuilder(
          builder: (context, setState) => MediaEntryPage(
            state: ops.state,
            entryId: id,
            person: kim,
            people: const {kim: 'Kim', dana: 'Dana'},
            onApply: (label, plan) async => setState(() => ops.apply(plan)),
            onOpenList: (_, {runId}) {},
            onOpenLink: links.add,
            textEngine: mediaTestEngine,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ops;
}

/// Taps the middle of the span [label] inside whatever paragraph holds it.
Future<void> tapLabel(WidgetTester tester, String label) async {
  final para = find.textContaining(label).last;
  final render = tester.renderObject<RenderParagraph>(
    find.descendant(of: para, matching: find.byType(RichText)),
  );
  final plain = render.text.toPlainText();
  final start = plain.indexOf(label);
  final boxes = render.getBoxesForSelection(
    TextSelection(baseOffset: start, extentOffset: start + label.length),
  );
  final box = boxes.first.toRect();
  await tester.tapAt(render.localToGlobal(box.center));
  await tester.pump();
}

void main() {
  setUpAll(() async {
    await loadSdkRoboto();
    await loadUxIcons();
  });

  testWidgets('a link list shows labels, not URLs', (tester) async {
    final links = <Uri>[], edits = <String>[];
    await pumpNote(tester, guideNote, links: links, edits: edits);
    for (final label in [
      'Good Mentor',
      'Romance',
      'Perfect Run Guide',
      'Hacking List',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.textContaining('example.test'), findsNothing);
    expect(find.textContaining('['), findsNothing);
    expect(find.byKey(const ValueKey('media-note-bullet-0')), findsNWidgets(4));
  });

  testWidgets('tapping a link opens it; tapping elsewhere edits the note', (
    tester,
  ) async {
    final links = <Uri>[], edits = <String>[];
    await pumpNote(tester, guideNote, links: links, edits: edits);
    await tester.tap(find.text('Perfect Run Guide'));
    await tester.pump();
    expect(links, [
      Uri.parse(
        'https://guides.example.test/walkthroughs/perfect-run-guide/'
        '#h-episode-3-part-1',
      ),
    ]);
    expect(edits, isEmpty);

    // An item that is only a link opens it from the whole line (right of
    // the label, the bullet), at least 40 px tall.
    final romance = tester.getRect(find.text('Romance'));
    final tile = tester.getRect(find.byKey(const ValueKey('note')));
    await tester.tapAt(Offset(tile.right - 24, romance.center.dy));
    await tester.tap(find.byKey(const ValueKey('media-note-bullet-0')).first);
    await tester.pump();
    expect(links.skip(1).map((u) => u.path), [
      '/r/guides/comments/2def/romance_variables_conditions/',
      '/r/guides/comments/1abc/unraveling_the_hidden_mentor_counter/',
    ]);
    expect(
      tester
          .getSize(find.byKey(const ValueKey('media-note-link-line-1')))
          .height,
      greaterThanOrEqualTo(40),
    );
    // The row's inset outside the text edits the note (no date line now).
    await tester.tapAt(Offset(tile.left + 4, tile.top + 4));
    await tester.pump();
    expect(edits, ['edit']);
    expect(links, hasLength(3));
  });

  testWidgets('a word beside a link opens the editor, the link opens', (
    tester,
  ) async {
    final links = <Uri>[], edits = <String>[];
    await pumpNote(
      tester,
      'Follow this [strategy guide](https://wiki.example.test/Norfair).',
      links: links,
      edits: edits,
    );
    final para = find.text('Follow this strategy guide.');
    expect(para, findsOneWidget);
    final r = tester.getRect(para);
    await tester.tapAt(r.centerLeft + const Offset(4, 0));
    await tester.pump();
    expect(edits, ['edit']);
    expect(links, isEmpty);
    // The label sits after "Follow this "; tap inside it.
    await tester.tapAt(r.centerLeft + Offset(r.width * 0.6, 0));
    await tester.pump();
    expect(links, [Uri.parse('https://wiki.example.test/Norfair')]);
    expect(edits, ['edit']);
  });

  testWidgets('only http, https and mailto links open', (tester) async {
    final links = <Uri>[], edits = <String>[];
    await pumpNote(
      tester,
      '- [script](javascript:alert(1))\n'
      '- [file](file:///etc/passwd)\n'
      '- [intent](intent://scan/#Intent;end)\n'
      '- [data](data:text/html,hi)\n'
      '- [relative](notes/other.md)\n'
      '- [mail](mailto:kim@example.test)\n'
      '- <b>bold</b> <img src="https://example.test/x.png">\n'
      '- ![map](https://img.example.test/map.png)',
      links: links,
      edits: edits,
    );
    for (final label in ['script', 'file', 'intent', 'data', 'relative']) {
      await tester.tap(find.text(label));
      await tester.pump();
    }
    expect(links, isEmpty);
    expect(edits, hasLength(5));

    await tester.tap(find.text('mail'));
    await tester.pump();
    expect(links, [Uri.parse('mailto:kim@example.test')]);

    // Raw HTML shows as written and loads nothing; an image never loads:
    // its alt text links to it.
    expect(
      find.text('<b>bold</b> <img src="https://example.test/x.png">'),
      findsOneWidget,
    );
    expect(find.byType(Image), findsNothing);
    await tester.tapAt(
      tester.getRect(find.textContaining('map')).centerRight -
          const Offset(4, 0),
    );
    await tester.pump();
    expect(links.last, Uri.parse('https://img.example.test/map.png'));

    expect(mediaNoteLinkUri('javascript:alert(1)'), isNull);
    expect(mediaNoteLinkUri('HTTPS://example.test/'), isNotNull);
    expect(mediaNoteLinkUri('https:///nohost'), isNull);
    expect(mediaNoteLinkUri('ftp://example.test/'), isNull);
  });

  testWidgets('full width, no date line (rc.7: one undated field)', (
    tester,
  ) async {
    final links = <Uri>[], edits = <String>[];
    const para =
        'While the game has no proper saves, a password comes from dying or '
        'a soft reset, which keeps upgrades but resets energy.';
    await pumpNote(tester, para, links: links, edits: edits);
    final text = tester.getRect(find.text(para));
    // Text spans the row (16 px insets), not a half-width column.
    expect(text.left, 16);
    expect(text.width, greaterThan(412 - 32 - 8));
    // Nothing above the text: it starts at the row's top inset.
    expect(tester.getRect(find.text(para)).top, 8);
  });

  // Review 12-14: a loose task list (blank lines between items, or an item
  // with a second paragraph) puts the box inside the item's paragraph; the
  // tick and open box must still show.
  for (final (name, text) in [
    ('blank lines between', '- [x] Beat the boss\n\n- [ ] All gems'),
    ('a second paragraph', '- [x] Beat the boss\n\n  On hard.\n- [ ] All gems'),
    ('ordered', '1. [x] Beat the boss\n\n2. [ ] All gems'),
  ]) {
    testWidgets('loose task list keeps its boxes ($name)', (tester) async {
      await pumpNote(tester, text, links: [], edits: []);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(
        find.byKey(const ValueKey('media-note-task-open')),
        findsOneWidget,
      );
      expect(find.text('Beat the boss'), findsOneWidget);
      expect(find.text('All gems'), findsOneWidget);
    });
  }

  testWidgets('lists, task boxes, headings, code, breaks, emphasis', (
    tester,
  ) async {
    final links = <Uri>[], edits = <String>[];
    await pumpNote(
      tester,
      '## Recommended order ##\r\n'
      'Line one\r\n'
      'line two\r\n'
      '\r\n'
      '1. Stock up on [ribbons](https://wiki.example.test/Ribbon_\\(VII\\)).\r\n'
      '1. Beat the game.\r\n'
      '1. *Master* **all** ~~materia~~ `x2`.\r\n'
      '\r\n'
      '- Red\\\r\n'
      '  Heavy Ball\r\n'
      '  - In the alley\r\n'
      '    - Behind boxes\r\n'
      '- [ ] Android achievements\r\n'
      '- [x] Windows achievements\r\n'
      '\r\n'
      '```\r\n'
      '[Shadow Quality]\r\n'
      'Resolution = 4096\r\n'
      '```\r\n'
      'See https://myanimelist.example.test/anime/31629/Some_Long_Title_The_Animation_Series and <https://wiki.example.test/>',
      links: links,
      edits: edits,
    );
    expect(find.text('Recommended order'), findsOneWidget);
    // Single line breaks stay line breaks (as in Obsidian).
    expect(find.text('Line one\nline two'), findsOneWidget);
    // "1." repeated numbers 1, 2, 3.
    expect(find.text('1.'), findsOneWidget);
    expect(find.text('2.'), findsOneWidget);
    expect(find.text('3.'), findsOneWidget);
    expect(find.text('Master all materia x2.'), findsOneWidget);
    final spans = <InlineSpan>[];
    tester
        .widget<Text>(find.text('Master all materia x2.'))
        .textSpan!
        .visitChildren((s) {
          spans.add(s);
          return true;
        });
    TextStyle? styleOf(String t) =>
        spans.whereType<TextSpan>().firstWhere((s) => s.text == t).style;
    expect(styleOf('Master')!.fontStyle, FontStyle.italic);
    expect(styleOf('all')!.fontWeight, FontWeight.w700);
    expect(styleOf('materia')!.decoration, TextDecoration.lineThrough);
    expect(styleOf('x2')!.fontFamily, 'monospace');
    // Escaped parentheses stay in the link.
    await tapLabel(tester, 'ribbons');
    expect(links.single, Uri.parse('https://wiki.example.test/Ribbon_(VII)'));
    // Hard break, nested bullets.
    expect(find.text('Red\nHeavy Ball'), findsOneWidget);
    expect(find.byKey(const ValueKey('media-note-bullet-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('media-note-bullet-2')), findsOneWidget);
    // Task boxes are list markers, not controls: a tick and a hollow square.
    expect(find.byKey(const ValueKey('media-note-task-open')), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(find.byIcon(Icons.check_box_outline_blank), findsNothing);
    expect(find.text('Android achievements'), findsOneWidget);
    expect(find.text('[Shadow Quality]\nResolution = 4096'), findsOneWidget);
    // Bare URLs link with a short label.
    expect(
      find.text('See myanimelist.example.test and wiki.example.test'),
      findsOneWidget,
    );
    await captureUx(tester, 'note-markdown-constructs');
  });

  test('a row shows the first line as plain text', () {
    expect(mediaNotePlainLine(guideNote), 'Good Mentor');
    expect(mediaNotePlainLine('## To Do ##\r\n- Hidden items'), 'To Do');
    expect(
      mediaNotePlainLine('From Play Queue.md (Up Next):\nPortal 2'),
      'From Play Queue.md (Up Next):',
    );
    expect(
      mediaNotePlainLine('- [ ] Android achievements'),
      'Android achievements',
    );
    expect(
      mediaNotePlainLine(
        'Co-op: mod. sm64coopdx <https://sm64coopdx.example.test>',
      ),
      'Co-op: mod. sm64coopdx sm64coopdx.example.test',
    );
    expect(
      mediaNotePlainLine('Guide https://www.guides.example.test/a?b=1'),
      'Guide guides.example.test',
    );
    expect(mediaNotePlainLine('  \n\n'), isNull);
    expect(mediaNotePlainLine('**Bold** start'), 'Bold start');
  });

  testWidgets('entry page: a link opens, the rest of the note edits it', (
    tester,
  ) async {
    final links = <Uri>[];
    final ops = await pumpEntryWithNote(
      tester,
      'Starfall Dispatch',
      guideNote,
      links: links,
    );
    final row = find.byKey(const ValueKey('media-entry-notes'));
    expect(row, findsOneWidget);
    expect(find.text('Notes'), findsWidgets);
    // Undated (request 2026-12-13): no date line above the notes.
    expect(find.text('Jan 9'), findsNothing);
    // Full width: the note's text starts at the row inset.
    expect(tester.getRect(find.text('Good Mentor')).left, lessThan(412 / 4));
    await tester.tap(find.text('Hacking List'));
    await tester.pumpAndSettle();
    expect(links.single.host, 'community.example.test');
    expect(find.byKey(const ValueKey('media-note-text')), findsNothing);

    // Beside a short line, away from the link label: the editor opens.
    final line = tester.getRect(find.text('Good Mentor'));
    await tester.tapAt(Offset(tester.getRect(row).right - 12, line.center.dy));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('media-note-text'));
    expect(field, findsOneWidget);
    // The editor holds the Markdown as written.
    expect(tester.widget<TextField>(field).controller!.text, guideNote);
    await tester.enterText(
      field,
      '$guideNote\n- [More](https://more.example.test)',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('media-note-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('failed'), findsNothing);
    expect(find.byKey(const ValueKey('media-note-text')), findsNothing);
    final entry = ops.state.entries.values.single;
    expect(entry.notesText, endsWith('(https://more.example.test)'));
    expect(ops.all.last.family, 'entry.notes');
    expect(find.text('More', skipOffstage: false), findsOneWidget);
    expect(links, hasLength(1));
  });

  testWidgets('older dated notes show in the one field, without dates', (
    tester,
  ) async {
    final ops = await pumpEntryWithNote(
      tester,
      'Starfall Crystal',
      '## To Do\n- Hidden items\n- Ride the ferry',
      more: ['- [Item sheet](https://sheet.example.test/x)'],
      older: true,
      links: [],
    );
    // One notes block, no dates, no dividers: the field as it will be.
    expect(find.byKey(const ValueKey('media-entry-notes')), findsOneWidget);
    expect(find.text('Jan 9'), findsNothing);
    final dividers = find.descendant(
      of: find.byKey(const ValueKey('media-entry-body')),
      matching: find.byType(Divider),
    );
    expect(dividers, findsNothing);
    expect(
      tester.getRect(find.text('To Do')).top,
      lessThan(tester.getRect(find.text('Item sheet')).top),
      reason: 'dated (newer) first, then undated, as before',
    );
    // A save takes them into the field and removes the older notes.
    await tester.tap(find.text('To Do'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('media-note-text')),
      '## To Do\n- Ride the ferry\n\n- [Item sheet](https://sheet.example.test/x)',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('media-note-save')));
    await tester.pumpAndSettle();
    final e = ops.state.entries.values.single;
    expect(e.legacyNotes, isEmpty);
    expect(e.notesField, startsWith('## To Do\n- Ride the ferry'));
    expect(ops.all.reversed.take(3).map((r) => r.family).toSet(), {
      'entry.notes',
      'note.edit',
    });
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('media-entry-notes')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await captureUx(tester, 'entry-older-notes-joined');
  });

  for (final (name, scale, width, brightness) in [
    ('100', 1.0, 412.0, Brightness.dark),
    ('200', 2.0, 412.0, Brightness.dark),
    ('light', 1.0, 412.0, Brightness.light),
    ('wide', 1.0, 1100.0, Brightness.dark),
  ]) {
    testWidgets('capture: entry page note ($name)', (tester) async {
      await pumpEntryWithNote(
        tester,
        'Starfall Dispatch',
        guideNote,
        links: [],
        textScale: scale,
        width: width,
        brightness: brightness,
      );
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('media-entry-notes')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await captureUx(tester, 'entry-note-links-$name');
    });

    testWidgets('capture: notes editor ($name)', (tester) async {
      await pumpEntryWithNote(
        tester,
        'Starfall Dispatch',
        guideNote,
        links: [],
        textScale: scale,
        width: width,
        brightness: brightness,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('media-entry-notes')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final row = find.byKey(const ValueKey('media-entry-notes'));
      final line = tester.getRect(find.text('Good Mentor'));
      await tester.tapAt(
        Offset(tester.getRect(row).right - 12, line.center.dy),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('media-note-text')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await captureUx(tester, 'entry-notes-editor-$name');
    });
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets('capture: link list at ${(scale * 100).round()}% text', (
      tester,
    ) async {
      final links = <Uri>[], edits = <String>[];
      await pumpNote(
        tester,
        guideNote,
        links: links,
        edits: edits,
        textScale: scale,
      );
      // Nothing overflows at large text.
      expect(tester.takeException(), isNull);
      await captureUx(tester, 'note-links-${(scale * 100).round()}');
    });
  }
}
