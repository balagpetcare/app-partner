/// One row of the job list.
///
/// The card shows exactly what the server lets this technician know: before acceptance that is the area and the work,
/// after acceptance it adds the farmer. Nothing here fills a gap with a guess.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_format.dart';
import '../data/technician_models.dart';
import '../theme/technician_theme.dart';
import '../widgets/animal_tile.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

class TechnicianJobCard extends StatelessWidget {
  const TechnicianJobCard({
    super.key,
    required this.request,
    required this.format,
    required this.english,
    required this.onTap,
  });

  final TechnicianRequest request;
  final TechnicianFormat format;
  final bool english;
  final VoidCallback onTap;

  String t(String bn, String en) => english ? en : bn;

  /// The breed or semen the farmer asked for: their own words on the request, or the service they picked.
  String? _wanted(TechnicianRequest request) {
    final breed = request.breed?.trim() ?? '';
    if (breed.isNotEmpty) return breed;
    final semen = request.service?.breedOrSemenType?.trim() ?? '';
    return semen.isEmpty ? null : semen;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TechnicianCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimalTile(animalType: request.animalType),
              const SizedBox(width: TelemedTokens.spaceMD),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            request.animalName ??
                                animalLabel(request.animalType, english: english),
                            style: TechnicianText.section.copyWith(
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        TechnicianStatusChip.request(
                          request.status,
                          english: english,
                        ),
                      ],
                    ),
                    if (request.breed != null)
                      Text(
                        request.breed!,
                        style: TechnicianText.helper.copyWith(
                          color: theme.hintColor,
                        ),
                      )
                    else if (request.service?.breedOrSemenType != null)
                      Text(
                        request.service!.breedOrSemenType!,
                        style: TechnicianText.helper.copyWith(
                          color: theme.hintColor,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: TelemedTokens.spaceMD),
          _Row(
            label: t('এলাকা', 'Area'),
            value: request.placeLine,
          ),
          if (TechnicianFormat.parse(request.lastHeatDate) != null)
            _Row(
              label: t('হিট', 'Heat'),
              value: format.dateTime(TechnicianFormat.parse(request.lastHeatDate)),
            ),
          if (_wanted(request) != null)
            _Row(label: t('চেয়েছেন', 'Asked for'), value: _wanted(request)!),
          if (num.tryParse(request.estimatedFee ?? '') != null)
            _Row(
              label: t('আনুমানিক ফি', 'Estimated fee'),
              value: format.taka(num.parse(request.estimatedFee!)),
              emphasize: true,
            ),
          const SizedBox(height: TelemedTokens.spaceMD),
          if (request.isOpenPool)
            TechnicianPrimaryButton(
              label: t('দেখে সিদ্ধান্ত নিন', 'Look and decide'),
              onPressed: onTap,
            )
          else
            TechnicianSecondaryButton(
              label: request.completed
                  ? t('রেকর্ড দেখুন', 'View the record')
                  : t('কাজটি খুলুন', 'Open the job'),
              onPressed: onTap,
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.emphasize = false});

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TechnicianText.label.copyWith(color: theme.hintColor),
            ),
          ),
          const SizedBox(width: TelemedTokens.spaceSM),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TechnicianText.body.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: emphasize ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
