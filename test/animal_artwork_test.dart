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
      'goat',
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
}
