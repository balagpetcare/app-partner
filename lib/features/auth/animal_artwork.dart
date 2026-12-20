import 'package:material_ui/material_ui.dart';

const _categoryPhotoKeys = {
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
};

bool isAnimalCategoryPhoto(String key) => _categoryPhotoKeys.contains(key);

Widget roundAnimalCategoryPhoto(String key, Widget image) =>
    isAnimalCategoryPhoto(key)
    ? ClipRRect(borderRadius: BorderRadius.circular(12), child: image)
    : image;

String animalArtworkPath(String key) {
  if (isAnimalCategoryPhoto(key)) {
    return 'assets/images/animals/category_${key}_photo.webp';
  }
  if (key.startsWith('bird_')) {
    return 'assets/images/animals/${key}_photo.webp';
  }
  return 'assets/images/animals/$key.png';
}
