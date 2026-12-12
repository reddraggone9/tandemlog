import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:markdown/markdown.dart' as md;

// Media notes are Markdown (design/media.md §11 "Notes"): imported
// notes carry links, nested lists, task boxes, headings and fenced code.
// The page shows them formatted; the editor keeps the raw text.
//
// Parsing: dart-lang `markdown` (CommonMark + the GitHub task lists,
// tables, strikethrough and bare-URL autolinks). Rendering is this file's
// own small widget mapping. Safety: raw HTML is never interpreted (shown
// as text), images never load (their alt text becomes a link), and only
// http/https/mailto links open.

/// Schemes a note link may open; anything else shows as plain text.
const mediaNoteLinkSchemes = {'http', 'https', 'mailto'};

/// [href] as a launchable URI, or null when it must not open.
Uri? mediaNoteLinkUri(String? href) {
  if (href == null) return null;
  final uri = Uri.tryParse(href.trim());
  if (uri == null || !mediaNoteLinkSchemes.contains(uri.scheme.toLowerCase())) {
    return null;
  }
  if (uri.scheme.toLowerCase() != 'mailto' && uri.host.isEmpty) return null;
  return uri;
}

md.Document _document() => md.Document(
  encodeHtml: false,
  extensionSet: md.ExtensionSet(
    const [
      md.FencedCodeBlockSyntax(),
      md.TableSyntax(),
      // Before the list syntaxes, as in the package's GitHub set: a lone
      // `-` under a paragraph line is a heading underline.
      md.SetextHeaderSyntax(),
      md.UnorderedListWithCheckboxSyntax(),
      md.OrderedListWithCheckboxSyntax(),
    ],
    [md.StrikethroughSyntax(), md.AutolinkExtensionSyntax()],
  ),
);

List<md.Node> _parse(String text) =>
    _document().parseLines(text.replaceAll('\r\n', '\n').split('\n'));

bool _looksLikeUrl(String s) =>
    s.startsWith('http://') ||
    s.startsWith('https://') ||
    s.startsWith('www.') ||
    s.startsWith('mailto:');

/// A bare URL's shown text: the site name, with `/…` when it points at a
/// page below it (`myanimelist.net/…`); a mail address as written.
String _urlLabel(String url) {
  if (url.startsWith('mailto:')) return url.substring(7);
  final uri = Uri.tryParse(url.startsWith('www.') ? 'https://$url' : url);
  if (uri == null || uri.host.isEmpty) return url;
  final host = uri.host.startsWith('www.') ? uri.host.substring(4) : uri.host;
  final deeper =
      (uri.path.isNotEmpty && uri.path != '/') ||
      uri.hasQuery ||
      uri.hasFragment;
  return deeper ? '$host/…' : host;
}

/// Plain text of an inline run: link labels, image alt text, no markers.
String _plain(Iterable<md.Node> nodes) {
  final b = StringBuffer();
  for (final n in nodes) {
    if (n is md.Text) {
      b.write(n.text);
    } else if (n is md.Element) {
      switch (n.tag) {
        case 'br':
          b.write('\n');
        case 'img':
          b.write(n.attributes['alt'] ?? '');
        case 'input':
          break;
        case 'a':
          final label = _plain(n.children ?? const []);
          b.write(_looksLikeUrl(label) ? _urlLabel(label) : label);
        default:
          b.write(_plain(n.children ?? const []));
          if (_blockTags.contains(n.tag)) b.write('\n');
      }
    }
  }
  return b.toString();
}

const _headingTags = {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'};

const _blockTags = {
  'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'li', 'ul', 'ol', 'pre', //
  'blockquote', 'hr', 'table', 'thead', 'tbody', 'tr',
};

/// A note's first line as plain text for a row (`- [Guide](…)` → `Guide`),
/// or null when the note is blank. Parses only that line.
String? mediaNotePlainLine(String text) {
  final first = text
      .replaceAll('\r\n', '\n')
      .split('\n')
      .map((l) => l.trim())
      .firstWhere((l) => l.isNotEmpty, orElse: () => '');
  if (first.isEmpty) return null;
  try {
    final line = _plain(_parse(first)).split('\n').map((l) => l.trim());
    return line.firstWhere((l) => l.isNotEmpty, orElse: () => first);
  } catch (_) {
    return first;
  }
}

/// One note on the entry page: its date as a small line above (when it has
/// one), then the formatted text across the full width. Tapping a link opens
/// it; tapping anywhere else calls [onTap] (the note editor).
/// The widest a note's text runs (logical pixels), about 75 characters of
/// body text.
const mediaNoteMaxWidth = 640.0;

class MediaNoteTile extends StatelessWidget {
  const MediaNoteTile({
    super.key,
    required this.text,
    this.date,
    this.onTap,
    this.onOpenLink,
  });
  final String text;
  final String? date;
  final VoidCallback? onTap;
  final void Function(Uri)? onOpenLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        // Full width on a phone; on a wide window lines stop at a readable
        // length (about 75 characters) instead of running across it.
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: mediaNoteMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (date != null && date!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      date!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                MediaNoteText(text, onOpenLink: onOpenLink),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// [text] rendered as Markdown. Links open through [onOpenLink] (only
/// http/https/mailto); without it they show as plain text.
class MediaNoteText extends StatefulWidget {
  const MediaNoteText(this.text, {super.key, this.onOpenLink, this.style});
  final String text;
  final void Function(Uri)? onOpenLink;

  /// Body text style; defaults to the theme's bodyLarge.
  final TextStyle? style;

  @override
  State<MediaNoteText> createState() => _MediaNoteTextState();
}

class _MediaNoteTextState extends State<MediaNoteText> {
  final _recognizers = <TapGestureRecognizer>[];
  Object? _builtFor;
  Widget? _built;

  @override
  void dispose() {
    _dropRecognizers();
    super.dispose();
  }

  void _dropRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final base = widget.style ?? theme.textTheme.bodyLarge ?? const TextStyle();
    final key = (widget.text, theme, scaler, base, widget.onOpenLink != null);
    if (_built == null || key != _builtFor) {
      _dropRecognizers();
      List<md.Node>? nodes;
      try {
        nodes = _parse(widget.text);
      } catch (_) {
        nodes = null; // Unparseable: show the text as written.
      }
      _built = nodes == null
          ? Text(widget.text, style: base)
          : _NoteBuilder(this, theme, scaler, base).blocks(nodes);
      _builtFor = key;
    }
    return _built!;
  }

  TapGestureRecognizer _tap(Uri uri) {
    final r = TapGestureRecognizer()
      ..onTap = () => widget.onOpenLink?.call(uri);
    _recognizers.add(r);
    return r;
  }
}

class _NoteBuilder {
  _NoteBuilder(this.state, this.theme, this.scaler, this.base);
  final _MediaNoteTextState state;
  final ThemeData theme;
  final TextScaler scaler;
  final TextStyle base;

  double get _em => scaler.scale(base.fontSize ?? 16);
  double get _lineHeight => _em * (base.height ?? 1.2);

  TextStyle get _link => base.copyWith(
    color: theme.colorScheme.primary,
    decoration: TextDecoration.underline,
    decorationColor: theme.colorScheme.primary,
  );

  Widget blocks(List<md.Node> nodes, {int depth = 0}) {
    final children = <Widget>[];
    final headings = <int>{};
    final inline = <md.Node>[];
    void flush() {
      if (inline.isEmpty) return;
      final run = List.of(inline);
      inline.clear();
      // Drop a run that is only the whitespace between blocks.
      if (run.every((n) => n is md.Text && n.text.trim().isEmpty)) return;
      children.add(_paragraph(run, base));
    }

    for (final n in nodes) {
      if (n is md.Element && _blockTags.contains(n.tag)) {
        flush();
        if (_headingTags.contains(n.tag)) headings.add(children.length);
        children.add(_block(n, depth));
      } else {
        inline.add(n);
      }
    }
    flush();
    if (children.length == 1) return children.single;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < children.length; i++)
          Padding(
            // A heading sits closer to what it heads than to what's above.
            padding: EdgeInsets.only(
              top: i == 0 ? 0 : _em * (headings.contains(i) ? 0.9 : 0.4),
            ),
            child: children[i],
          ),
      ],
    );
  }

  Widget _block(md.Element e, int depth) {
    final kids = e.children ?? const <md.Node>[];
    switch (e.tag) {
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        // Bold at the note's own text size (h1 one step up), so it reads as
        // a heading of the note, above its paragraphs, and still well under
        // the page's title. In the text colour, not the page's coloured
        // section headings.
        return _paragraph(
          kids,
          base.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: e.tag == 'h1' ? (base.fontSize ?? 16) * 1.125 : null,
            color: base.color ?? theme.colorScheme.onSurface,
          ),
        );
      case 'ul' || 'ol':
        return _list(e, depth);
      case 'pre':
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(4),
          ),
          // Long lines scroll sideways: a wrapped config line reads as two.
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              _plain(kids).replaceFirst(RegExp(r'\n$'), ''),
              softWrap: false,
              style: base.copyWith(
                fontFamily: 'monospace',
                fontSize: (base.fontSize ?? 16) * 0.875,
              ),
            ),
          ),
        );
      case 'blockquote':
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.only(left: 10),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: theme.colorScheme.outlineVariant,
                width: 3,
              ),
            ),
          ),
          child: blocks(kids, depth: depth),
        );
      case 'hr':
        return const Divider(height: 8);
      case 'table':
        return _table(e);
      default: // 'p', and anything unexpected: its inline content.
        return blocks(kids, depth: depth);
    }
  }

  Widget _list(md.Element list, int depth) {
    final ordered = list.tag == 'ol';
    var number = int.tryParse(list.attributes['start'] ?? '') ?? 1;
    final items = [
      for (final n in list.children ?? const <md.Node>[])
        if (n is md.Element && n.tag == 'li') n,
    ];
    // One marker column for bullets and numbers, so both lists' text
    // starts at the same place.
    final markerWidth = _em * 1.5;
    // Items of several lines get a clearer gap between them.
    final multiLine = items.any(
      (li) => _plain(li.children ?? const []).trim().contains('\n'),
    );
    final rows = <Widget>[];
    for (final li in items) {
      var kids = li.children ?? const <md.Node>[];
      Widget marker;
      final box = kids.firstOrNull;
      if (box is md.Element && box.tag == 'input') {
        kids = kids.skip(1).toList();
        final checked = box.attributes['checked'] == 'true';
        // A list marker, not a control (tapping a note edits it): a tick
        // for done, a small hollow square, bullet-sized, for not done.
        final color = theme.colorScheme.onSurfaceVariant;
        marker = checked
            ? Padding(
                padding: EdgeInsets.only(top: (_lineHeight - _em) / 2),
                child: Icon(
                  Icons.check,
                  size: _em,
                  color: color,
                  semanticLabel: 'Done',
                ),
              )
            : Semantics(
                key: const ValueKey('media-note-task-open'),
                label: 'Not done',
                child: Padding(
                  padding: EdgeInsets.only(
                    top: (_lineHeight - _em * 0.5) / 2,
                    left: _em * 0.25,
                    right: _em * 0.25,
                  ),
                  child: Container(
                    width: _em * 0.5,
                    height: _em * 0.5,
                    decoration: BoxDecoration(
                      border: Border.all(color: color, width: 1.2),
                    ),
                  ),
                ),
              );
      } else if (ordered) {
        marker = Text(
          '${number++}.',
          style: base.copyWith(color: theme.colorScheme.onSurfaceVariant),
          maxLines: 1,
          softWrap: false,
        );
      } else {
        // Drawn, not a glyph: ◦ and ▪ are missing from some fonts.
        final size = _em * 0.36;
        final color = theme.colorScheme.onSurfaceVariant;
        final level = depth % 3;
        marker = Padding(
          padding: EdgeInsets.only(top: (_lineHeight - size) / 2),
          child: Container(
            key: ValueKey('media-note-bullet-$level'),
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: level == 2 ? BoxShape.rectangle : BoxShape.circle,
              color: level == 1 ? null : color,
              border: level == 1 ? Border.all(color: color, width: 1.2) : null,
            ),
          ),
        );
      }
      final only = _onlyLink(kids);
      final row = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: markerWidth,
            child: Align(
              alignment: ordered ? Alignment.topRight : Alignment.topCenter,
              child: marker,
            ),
          ),
          SizedBox(width: _em * 0.3),
          // Loose width, so a short item's text ends where it ends and
          // a tap right of it reaches the note (the editor).
          Expanded(
            child: Align(
              alignment: Alignment.topLeft,
              child: blocks(kids, depth: depth + 1),
            ),
          ),
        ],
      );
      rows.add(
        only == null
            ? row
            : InkWell(
                key: ValueKey('media-note-link-line-${rows.length}'),
                onTap: () => state.widget.onOpenLink?.call(only),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 40),
                  child: Align(alignment: Alignment.centerLeft, child: row),
                ),
              ),
      );
    }
    final gap = multiLine ? _em * 0.5 : _em * 0.15;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
            child: rows[i],
          ),
      ],
    );
  }

  /// The URI when an item's content is a single openable link and nothing
  /// else (`- [Guide](https://…)`), so the whole line can open it.
  Uri? _onlyLink(List<md.Node> kids) {
    if (state.widget.onOpenLink == null) return null;
    var nodes = kids;
    if (nodes.length == 1 &&
        nodes.single is md.Element &&
        (nodes.single as md.Element).tag == 'p') {
      nodes = (nodes.single as md.Element).children ?? const [];
    }
    final rest = [
      for (final n in nodes)
        if (!(n is md.Text && n.text.trim().isEmpty)) n,
    ];
    if (rest.length != 1) return null;
    final a = rest.single;
    if (a is! md.Element || a.tag != 'a') return null;
    return mediaNoteLinkUri(a.attributes['href']);
  }

  Widget _table(md.Element table) {
    final rows = <Widget>[];
    void visit(md.Node n) {
      if (n is! md.Element) return;
      if (n.tag == 'tr') {
        final cells = [
          for (final c in n.children ?? const <md.Node>[])
            if (c is md.Element) c,
        ];
        final header = cells.any((c) => c.tag == 'th');
        rows.add(
          Text.rich(
            TextSpan(
              children: [
                for (var i = 0; i < cells.length; i++) ...[
                  if (i > 0) TextSpan(text: ' · ', style: base),
                  ..._spans(
                    cells[i].children ?? const [],
                    header ? base.copyWith(fontWeight: FontWeight.w600) : base,
                  ),
                ],
              ],
            ),
          ),
        );
      } else {
        (n.children ?? const <md.Node>[]).forEach(visit);
      }
    }

    visit(table);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: rows,
    );
  }

  Widget _paragraph(List<md.Node> nodes, TextStyle style) {
    final spans = _spans(nodes, style);
    // Trim the line breaks a block's text starts or ends with.
    while (spans.isNotEmpty &&
        spans.last is TextSpan &&
        (spans.last as TextSpan).recognizer == null &&
        ((spans.last as TextSpan).text ?? '').trim().isEmpty &&
        ((spans.last as TextSpan).children ?? const []).isEmpty) {
      spans.removeLast();
    }
    return Text.rich(TextSpan(style: style, children: spans));
  }

  List<InlineSpan> _spans(List<md.Node> nodes, TextStyle style) {
    final out = <InlineSpan>[];
    for (final n in nodes) {
      if (n is md.Text) {
        out.add(TextSpan(text: n.text, style: style));
        continue;
      }
      if (n is! md.Element) continue;
      final kids = n.children ?? const <md.Node>[];
      switch (n.tag) {
        case 'br':
          out.add(TextSpan(text: '\n', style: style));
        case 'em':
          out.addAll(_spans(kids, style.copyWith(fontStyle: FontStyle.italic)));
        case 'strong':
          out.addAll(_spans(kids, style.copyWith(fontWeight: FontWeight.w700)));
        case 'del':
          out.addAll(
            _spans(
              kids,
              style.copyWith(decoration: TextDecoration.lineThrough),
            ),
          );
        case 'code':
          out.add(
            TextSpan(
              text: _plain(kids),
              style: style.copyWith(
                fontFamily: 'monospace',
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
            ),
          );
        case 'a':
          final label = _plain(kids);
          out.add(
            _linkSpan(
              n.attributes['href'],
              _looksLikeUrl(label) ? _urlLabel(label) : label,
              style,
            ),
          );
        case 'img':
          // Never loaded: the alt text links to the image instead.
          final alt = n.attributes['alt'] ?? '';
          final uri = state.widget.onOpenLink == null
              ? null
              : mediaNoteLinkUri(n.attributes['src']);
          out.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(right: 2),
                child: Icon(
                  Icons.image_outlined,
                  size: scaler.scale(style.fontSize ?? 16),
                  color: uri == null
                      ? theme.colorScheme.onSurfaceVariant
                      : theme.colorScheme.primary,
                ),
              ),
            ),
          );
          out.add(
            _linkSpan(
              n.attributes['src'],
              alt.trim().isEmpty ? 'Image' : alt,
              style,
            ),
          );
        case 'input':
          break;
        default:
          out.addAll(_spans(kids, style));
      }
    }
    return out;
  }

  InlineSpan _linkSpan(String? href, String label, TextStyle style) {
    final uri = state.widget.onOpenLink == null ? null : mediaNoteLinkUri(href);
    if (uri == null) return TextSpan(text: label, style: style);
    return TextSpan(
      text: label,
      style: style.merge(
        TextStyle(
          color: _link.color,
          decoration: TextDecoration.underline,
          decorationColor: _link.decorationColor,
        ),
      ),
      recognizer: state._tap(uri),
      mouseCursor: SystemMouseCursors.click,
    );
  }
}
