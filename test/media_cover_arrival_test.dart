import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_changes.dart';
import 'package:tandemlog/media/ui/media_cover_images.dart';
import 'package:tandemlog/media/ui/media_list_page.dart';

import 'support/media_ops.dart';
import 'support/media_ui_fixture.dart';

class _Arrivals extends ChangeNotifier {
  void arrived() => notifyListeners();
}

final _image = MemoryImage(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGPoqbIGAALXAUJ3flXmAAAAAElFTkSuQmCC',
  ),
);

void main() {
  testWidgets('a cover that arrives rebuilds itself, not the list around it', (
    tester,
  ) async {
    final fixture = MediaUiFixture();
    final a = fixture.ops.add(
      'Harbor',
      auto: const {
        'cover': {'provider': 'igdb', 'id': 'c1'},
      },
      source: 'igdb',
    );
    final b = fixture.ops.add(
      'Lantern',
      auto: const {
        'cover': {'provider': 'igdb', 'id': 'c2'},
      },
      source: 'igdb',
    );
    final list = uid(0x9f1);
    fixture.ops.apply(
      (s) => [
        createListChange(id: list, name: 'Evening', kind: 'Other'),
        listChange(
          list,
          members: [
            for (final m in [a, b]) {'entry': m, 'in': true},
          ],
        ),
      ],
    );
    final arrivals = _Arrivals();
    addTearDown(arrivals.dispose);
    final here = <String>{};
    await tester.pumpWidget(
      MaterialApp(
        home: MediaCoverArrivals(
          arrivals: arrivals,
          child: MediaListPage(
            state: fixture.state,
            listId: list,
            person: kim,
            people: const {kim: 'Kim'},
            onApply: (_, _) async {},
            onOpenEntry: (_, {section}) {},
            coverImage: (cover, {bool large = false}) =>
                here.contains(cover['id']) ? _image : null,
          ),
        ),
      ),
    );
    expect(find.byType(Image), findsNothing);
    final rebuilt = <Type>[];
    debugOnRebuildDirtyWidget = (e, _) => rebuilt.add(e.widget.runtimeType);
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    here.add('c1');
    arrivals.arrived();
    await tester.pump();
    debugOnRebuildDirtyWidget = null;
    expect(find.byType(Image), findsOneWidget);
    expect(rebuilt, contains(MediaCoverImageBuilder));
    expect(rebuilt, isNot(contains(MediaListPage)));
    expect(rebuilt.where((t) => t == MediaCoverImageBuilder), hasLength(1));
  });
}
