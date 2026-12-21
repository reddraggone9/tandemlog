import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/media_record.dart';

import 'support/media_ops.dart';

// rc.12 (request 2026-12-20): a cover from the Bulbagarden Archives is a new
// choice of `cover.provider`. This build reads it at revision 2; rc.11 and
// earlier refuse it whole with the update message (checked with the rc.11
// agent CLI, evidence of the rc.12 prerelease; design/media.md §2
// "Revision rule").
void main() {
  MediaRecord auto(MediaOps ops, String provider) =>
      ops.op(writerA, 2000, 'entry.auto', ops.add('Chapter'), {
        'source': 'bulbapedia',
        'auto': {
          'cover': {
            'provider': provider,
            'id': 'Pokémon_Adventures_VIZ_volume_50.png',
          },
        },
      });

  test(
    'a Bulbagarden cover decodes, shows on the entry and stays revision 2',
    () {
      final ops = MediaOps();
      final r = auto(ops, 'bulbagarden');
      final back = MediaRecord.decode(r.encode());
      expect(back.operation.revision, 2);
      final e = ops.state.entries[r.subject]!;
      expect(e.cover, {
        'provider': 'bulbagarden',
        'id': 'Pokémon_Adventures_VIZ_volume_50.png',
      });
    },
  );
}
