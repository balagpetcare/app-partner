import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pranidoctor_partner/features/auth/animal_artwork.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('category photos are bundled with the partner app', () async {
    for (final key in [
      'dog',
      'cat',
      'rabbit',
      'bird',
      'reptile',
      'other_pet',
      'cow',
      'buffalo',
      'goat',
      'sheep',
      'chicken',
      'duck',
    ]) {
      final path = animalArtworkPath(key);
      expect(path, 'assets/images/animals/category_${key}_photo.webp');
      expect((await rootBundle.load(path)).lengthInBytes, greaterThan(0));
    }
    expect(
      animalArtworkPath('bird_blue_gold_macaw'),
      'assets/images/animals/bird_blue_gold_macaw_photo.webp',
    );
  });

  test('every registry species has its own picture and no two share one', () async {
    const species = [
      'COW',
      'BUFFALO',
      'GOAT',
      'SHEEP',
      'CHICKEN',
      'DUCK',
      'DOG',
      'CAT',
      'RABBIT',
      'PET_BIRD',
      'REPTILE',
      'OTHER_PET',
    ];
    final paths = <String>{};
    for (final code in species) {
      final path = animalArtworkPath(speciesArtworkKey(code));
      expect((await rootBundle.load(path)).lengthInBytes, greaterThan(0), reason: code);
      paths.add(path);
    }
    expect(paths, hasLength(species.length));
    expect(
      animalArtworkPath(speciesArtworkKey('BUFFALO')),
      isNot(animalArtworkPath(speciesArtworkKey('COW'))),
    );
    expect(
      animalArtworkPath(speciesArtworkKey('SHEEP')),
      isNot(animalArtworkPath(speciesArtworkKey('GOAT'))),
    );
  });
}
