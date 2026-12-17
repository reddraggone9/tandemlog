import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/presentation/list_reorder.dart';

import 'support/media_ops.dart';

// The shared reorder (rc.8 item 14): where a dragged row, or a carried
// selection, lands; and the Media queue block move written as one change.

void main() {
  group('reorderBlock', () {
    const order = ['a', 'b', 'c', 'd', 'e'];

    test('a single row moves to the drop index', () {
      expect(reorderBlock(order, 'a', 2, const {}), ['b', 'c', 'a', 'd', 'e']);
      expect(reorderBlock(order, 'e', 0, const {}), ['e', 'a', 'b', 'c', 'd']);
      expect(reorderBlock(order, 'c', 2, const {}), order, reason: 'in place');
    });

    test('a row outside the selection moves alone', () {
      expect(reorderBlock(order, 'a', 4, {'b', 'c'}), [
        'b',
        'c',
        'd',
        'e',
        'a',
      ]);
    });

    test('a carried selection lands together, in its old order', () {
      // Drag d (selected with a and b) to the end: a, b, d land after e.
      expect(reorderBlock(order, 'd', 4, {'a', 'b', 'd'}), [
        'c',
        'e',
        'a',
        'b',
        'd',
      ]);
      // Drag b (selected with e) to the top: b, e lead.
      expect(reorderBlock(order, 'b', 0, {'b', 'e'}), [
        'b',
        'e',
        'a',
        'c',
        'd',
      ]);
    });

    test('out-of-range drop indexes clamp', () {
      expect(reorderBlock(order, 'a', 99, const {}), ['b', 'c', 'd', 'e', 'a']);
      expect(reorderBlock(order, 'e', -3, const {}), ['e', 'a', 'b', 'c', 'd']);
    });
  });

  group('moveQueueBlockChanges', () {
    late MediaOps ops;
    late Map<String, String> ids;
    List<String> titles() => [
      for (final r in ops.state.view(kim).backlog('Solo')) r.entry!.title,
    ];

    setUp(() {
      ops = MediaOps();
      ids = {};
      // Added on top, so the queue reads Amber … Eel top to bottom.
      for (final t in ['Eel', 'Dawn', 'Cedar', 'Brass', 'Amber']) {
        final id = ops.add(t);
        ids[t] = id;
        ops.apply((s) => [queueAddChange(s, kim, 'Solo', id, kind: 'entry')]);
      }
      expect(titles(), ['Amber', 'Brass', 'Cedar', 'Dawn', 'Eel']);
    });

    List<String> block(List<String> titles) => [
      for (final t in titles) ids[t]!,
    ];

    test('a block lands after a row in its own order, one plan', () {
      final plan = moveQueueBlockChanges(
        ops.state,
        kim,
        'Solo',
        block(['Amber', 'Cedar']),
        MediaQueueAfter(ids['Dawn']!),
      );
      expect(plan, hasLength(1), reason: 'one change: one Undo step');
      ops.apply((_) => plan);
      expect(titles(), ['Brass', 'Dawn', 'Amber', 'Cedar', 'Eel']);
    });

    test('top, bottom and before', () {
      ops.apply(
        (s) => moveQueueBlockChanges(
          s,
          kim,
          'Solo',
          block(['Dawn', 'Brass']),
          const MediaQueueTop(),
        ),
      );
      expect(titles(), ['Dawn', 'Brass', 'Amber', 'Cedar', 'Eel']);
      ops.apply(
        (s) => moveQueueBlockChanges(
          s,
          kim,
          'Solo',
          block(['Dawn', 'Amber']),
          const MediaQueueBottom(),
        ),
      );
      expect(titles(), ['Brass', 'Cedar', 'Eel', 'Dawn', 'Amber']);
      ops.apply(
        (s) => moveQueueBlockChanges(
          s,
          kim,
          'Solo',
          block(['Eel', 'Amber']),
          MediaQueueBefore(ids['Brass']!),
        ),
      );
      expect(titles(), ['Eel', 'Amber', 'Brass', 'Cedar', 'Dawn']);
    });

    test('many moves into the same spot stay in order (renumbers when the '
        'gaps run out)', () {
      for (var i = 0; i < 40; i++) {
        final t = titles();
        // Swap the first two into the slot between rows 2 and 3 each time.
        ops.apply(
          (s) => moveQueueBlockChanges(
            s,
            kim,
            'Solo',
            block([t[0], t[1]]),
            MediaQueueAfter(ids[t[2]]!),
          ),
        );
        expect(titles(), [t[2], t[0], t[1], t[3], t[4]]);
      }
    });

    test('rows not in the queue, or repeated, are refused', () {
      expect(
        () => moveQueueBlockChanges(ops.state, kim, 'Solo', [
          ids['Amber']!,
          'nope',
        ], const MediaQueueTop()),
        throwsA(isA<MediaInputFailure>()),
      );
      expect(
        () => moveQueueBlockChanges(ops.state, kim, 'Solo', [
          ids['Amber']!,
          ids['Amber']!,
        ], const MediaQueueTop()),
        throwsA(isA<MediaInputFailure>()),
      );
    });
  });
}
