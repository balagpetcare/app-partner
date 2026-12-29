/// The animal's picture when the app ships one for this species, a neutral tile with a livestock mark when it does not.
///
/// The same artwork the appointment and farm screens already use, so a technician sees the same cow here as the farmer
/// sees on their booking. The mark is a fallback for a species with no picture, not a stand-in for cattle.
library;

import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart';

import '../../auth/animal_artwork.dart';

class AnimalTile extends StatelessWidget {
  const AnimalTile({super.key, required this.animalType, this.size = 56});

  final String animalType;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final path = animalArtworkPath(speciesArtworkKey(animalType));
    return Semantics(
      image: true,
      label: animalType,
      child: ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.asset(
            path,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) =>
                Icon(Icons.agriculture_outlined, size: size * 0.5, color: theme.hintColor),
          ),
        ),
      ),
    );
  }
}
