import 'package:material_ui/material_ui.dart';

const _categoryPhotoKeys = {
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

/// The artwork key for a registry species code.
///
/// Appointment rows carry the registry code (COW, BUFFALO ...) while the artwork is filed under a
/// shorter key, so the two are bridged here rather than at every call site.
String speciesArtworkKey(String? speciesCode) => switch (speciesCode
    ?.trim()
    .toUpperCase()) {
  'COW' || 'CATTLE' => 'cow',
  'BUFFALO' => 'buffalo',
  'GOAT' => 'goat',
  'SHEEP' => 'sheep',
  'CHICKEN' || 'HEN' => 'chicken',
  'DUCK' => 'duck',
  'DOG' => 'dog',
  'CAT' => 'cat',
  'RABBIT' => 'rabbit',
  'PET_BIRD' || 'BIRD' => 'bird',
  'REPTILE' => 'reptile',
  _ => 'other_pet',
};
