import 'package:flutter/widgets.dart';

/// Tells the covers under it when a downloaded one arrives. A page doesn't
/// rebuild for that: a list of 2,600 rows took several frames each time, for
/// every cover a fling passed (request 2026-12-22, dropped frames).
class MediaCoverArrivals extends InheritedWidget {
  const MediaCoverArrivals({
    super.key,
    required this.arrivals,
    required super.child,
  });
  final Listenable? arrivals;

  static Listenable? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<MediaCoverArrivals>()
      ?.arrivals;

  @override
  bool updateShouldNotify(MediaCoverArrivals oldWidget) =>
      !identical(arrivals, oldWidget.arrivals);
}

/// One cover: rebuilds alone when [lookup] has another image after an
/// arrival, told by [arrivals] or the [MediaCoverArrivals] above.
class MediaCoverImageBuilder extends StatefulWidget {
  const MediaCoverImageBuilder({
    super.key,
    required this.lookup,
    required this.builder,
    this.arrivals,
  });
  final Listenable? arrivals;
  final ImageProvider? Function() lookup;
  final Widget Function(BuildContext context, ImageProvider? image) builder;

  @override
  State<MediaCoverImageBuilder> createState() => _MediaCoverImageBuilderState();
}

class _MediaCoverImageBuilderState extends State<MediaCoverImageBuilder> {
  Listenable? _heard;
  ImageProvider? _shown;

  void _listen() {
    final next = widget.arrivals ?? MediaCoverArrivals.of(context);
    if (identical(next, _heard)) return;
    _heard?.removeListener(_arrived);
    _heard = next?..addListener(_arrived);
  }

  void _arrived() {
    if (mounted && widget.lookup() != _shown) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _listen();
  }

  @override
  void didUpdateWidget(MediaCoverImageBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    _listen();
  }

  @override
  void dispose() {
    _heard?.removeListener(_arrived);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _shown = widget.lookup());
}
