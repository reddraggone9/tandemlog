import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

// One drag-to-reorder for Tasks and the Media backlog (rc.8, request
// 2026-12-14: "The click and drag to reorder works differently to the tasks
// list. I feel like they should both function the same way? I actually like
// the media backlog's animation better... but there doesn't appear to be a
// way bulk select to drag multiple?").
//
// Both lists: the handle lifts the row (Material elevation 6, as Flutter's
// reorderable list), the rows around it slide apart to open a gap where it
// will land (250 ms ease-in-out, Flutter's own timing), and dragging a
// selected row carries the whole selection: the other selected rows fold
// away and the lifted row shows how many are moving. The dropped order is
// held until the store shows it (PendingOrder).

/// Flutter's reorderable-list slide time and curve.
const reorderDuration = Duration(milliseconds: 250);
const reorderCurve = Curves.easeInOut;

/// The lifted row: [child] raised to elevation 6 while [animation] runs
/// (null: fully raised), with a count badge when [count] rows move together.
Widget reorderLift(
  BuildContext context,
  Widget child, {
  Animation<double>? animation,
  int count = 1,
}) {
  Widget lifted(double t) {
    final raised = Material(elevation: lerpDouble(0, 6, t)!, child: child);
    if (count < 2) return raised;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        raised,
        Positioned(top: 4, right: 4, child: ReorderCount(count)),
      ],
    );
  }

  final a = animation;
  if (a == null) return lifted(1);
  return AnimatedBuilder(
    animation: a,
    builder: (context, _) => lifted(reorderCurve.transform(a.value)),
  );
}

/// "3" on the lifted row while several rows are carried.
class ReorderCount extends StatelessWidget {
  const ReorderCount(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Moving $count',
      child: Container(
        key: const ValueKey('reorder-count'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: colors.primary,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          '$count',
          style: Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(color: colors.onPrimary),
        ),
      ),
    );
  }
}

/// The space a lifted row will land in: [height] while [open], else none;
/// the size change slides the rows around it.
class ReorderGap extends StatelessWidget {
  const ReorderGap({
    super.key,
    required this.open,
    required this.height,
    this.animate = true,
    this.child,
  });
  final bool open;
  final double height;

  /// False: open or close at once (a landing that ends in place).
  final bool animate;

  /// Shown in the open gap (the dropped row while its move saves).
  final Widget? child;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: animate ? reorderDuration : Duration.zero,
    curve: reorderCurve,
    height: open ? height : 0,
    alignment: Alignment.topCenter,
    clipBehavior: Clip.hardEdge,
    decoration: const BoxDecoration(),
    child: open ? child : null,
  );
}

/// The lifted copy in a reorderable list (its `proxyDecorator`): [onGone] runs
/// when it goes, however the drag ended. The list says so itself only of a
/// drop: a drag that the system cancels, or that ends because a row came or
/// went meanwhile, just stops (12-28: rows folded for it stayed hidden).
class ReorderLifetime extends StatefulWidget {
  const ReorderLifetime({super.key, required this.onGone, required this.child});
  final VoidCallback onGone;
  final Widget child;
  @override
  State<ReorderLifetime> createState() => _ReorderLifetimeState();
}

class _ReorderLifetimeState extends State<ReorderLifetime> {
  @override
  void dispose() {
    // Not while the tree is being taken down.
    final gone = widget.onGone;
    WidgetsBinding.instance.addPostFrameCallback((_) => gone());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A carried row folds away while the selection is dragged (still mounted,
/// so its drag and focus state survive).
class ReorderFold extends StatelessWidget {
  const ReorderFold({
    super.key,
    required this.folded,
    this.animate = true,
    required this.child,
  });
  final bool folded;

  /// False: fold or unfold at once (a landing that ends in place).
  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedAlign(
      duration: animate ? reorderDuration : Duration.zero,
      curve: reorderCurve,
      alignment: Alignment.topCenter,
      heightFactor: folded ? 0 : 1,
      child: IgnorePointer(
        ignoring: folded,
        child: ExcludeSemantics(excluding: folded, child: child),
      ),
    ),
  );
}

/// The order after dropping [moving] at [to] (an index in [order] after
/// removing [moving], as ReorderableListView's onReorderItem gives it) while
/// carrying [carried]: the carried rows land together, in their old relative
/// order, where [moving] was dropped. [moving] must be in [carried] for a
/// block move; otherwise it moves alone.
List<K> reorderBlock<K>(List<K> order, K moving, int to, Set<K> carried) {
  final single = [...order]..remove(moving);
  single.insert(to.clamp(0, single.length), moving);
  if (!carried.contains(moving) || carried.length < 2) return single;
  final block = [
    for (final k in order)
      if (carried.contains(k)) k,
  ];
  return [
    for (final k in single)
      if (k == moving) ...block else if (!carried.contains(k)) k,
  ];
}
