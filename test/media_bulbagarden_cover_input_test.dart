import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/media/catalog/cover_cache.dart';
import 'package:tandemlog/media/media_record.dart';

// Review 12-21: a Bulbagarden cover id an import or the agent writes in
// another natural form (the wiki page title with spaces, a `File:` prefix,
// the address-bar form, a file page link) is written in the URL form the
// cover cache fetches, and one that can't name an archived image is
// refused at write instead of stored and never shown.
void main() {
  Map<String, Object?> bulba(String id) => {
    'provider': 'bulbagarden',
    'id': id,
  };

  test('Bulbagarden cover ids are written in the form the cache fetches', () {
    const url = 'Pokémon_Adventures_volume_1.png';
    for (final given in [
      url,
      'Pokémon Adventures volume 1.png',
      ' File:Pokémon Adventures volume 1.png ',
      'Pok%C3%A9mon_Adventures_volume_1.png',
      'https://archives.bulbagarden.net/wiki/File:Pok%C3%A9mon_Adventures_volume_1.png',
      // A thumbnail's address names its file.
      'https://archives.bulbagarden.net/media/upload/thumb/0/0d/Pok%C3%A9mon_Adventures_volume_1.png/300px-Pok%C3%A9mon_Adventures_volume_1.png',
      'https://archives.bulbagarden.net/media/upload/thumb.php?f=Pok%C3%A9mon_Adventures_volume_1.png&width=300',
      '300px-Pokémon_Adventures_volume_1.png',
    ]) {
      expect(mediaCoverInput(bulba(given)), bulba(url), reason: given);
    }
    // Real archive names with signs and punctuation show.
    for (final name in [
      'Nidoran♀_and_Nidoran♂.png',
      "Who's_That_Pokémon?.png",
      'Pokémon_Adventures_volume_1–2.png',
      'ポケモン・カード.png',
      'Pokémon_Adventures_volume_1.png', // NFD é (thumb.php normalises)
    ]) {
      expect(mediaCoverInput(bulba(name)), bulba(name), reason: name);
      expect(isCoverImageId(name, provider: 'bulbagarden'), isTrue);
    }
    for (final bad in ['a/b.png', 'cover.svg', '../x.png', 'x.png?y', '']) {
      expect(
        () => mediaCoverInput(bulba(bad)),
        throwsFormatException,
        reason: bad,
      );
    }
    // Other providers pass through.
    expect(mediaCoverInput({'provider': 'igdb', 'id': 'co1abc'}), {
      'provider': 'igdb',
      'id': 'co1abc',
    });
  });
}
