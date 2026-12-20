import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import 'animal_artwork.dart';
import 'doctor_approval_forms.dart';

Map latestPetApplication(Map reviews) {
  Map latest = const {};
  DateTime? date;
  for (final value in reviews.values.whereType<Map>()) {
    final submitted = DateTime.tryParse(value['submittedAt']?.toString() ?? '');
    if (submitted != null && (date == null || submitted.isAfter(date))) {
      latest = value;
      date = submitted;
    }
  }
  return latest;
}

bool canApplyForPetSpecies(Map? review) =>
    review == null ||
    review['status'] == 'REJECTED' ||
    (review['status'] == 'PENDING_VERIFICATION' &&
        (review['reviewNote'] != null ||
            review['legacy'] == true ||
            (review['evidenceDocumentIds'] as List? ?? []).isEmpty));

String _code(Map animal) => animal['bookingSpecies'] as String;
String _label(Map animal, bool english) =>
    (animal[english ? 'labelEn' : 'labelBn'] ?? _code(animal)).toString();

class PetBatchApplicationScreen extends StatefulWidget {
  const PetBatchApplicationScreen({
    super.key,
    required this.api,
    required this.english,
    required this.animals,
    required this.reviews,
  });

  final PartnerApi api;
  final bool english;
  final List<Map<String, dynamic>> animals;
  final Map reviews;

  @override
  State<PetBatchApplicationScreen> createState() =>
      _PetBatchApplicationScreenState();
}

class _PetBatchApplicationScreenState extends State<PetBatchApplicationScreen> {
  final search = TextEditingController();
  final selected = <String>{};
  final completed = <String>{};
  final drafts = <String, Map<String, dynamic>>{};
  Map<String, dynamic> sharedPractice = {};
  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    final recent = latestPetApplication(widget.reviews);
    sharedPractice = {
      for (final key in [
        'practiceName',
        'practiceType',
        'practiceAddress',
        'practiceLicenseNo',
      ])
        if (recent[key] != null) key: recent[key],
    };
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> next() async {
    if (selected.isEmpty) return;
    final byCode = {for (final animal in widget.animals) _code(animal): animal};
    final done = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _PetBatchDetails(
          api: widget.api,
          english: widget.english,
          animals: [for (final code in selected) byCode[code]!],
          reviews: widget.reviews,
          drafts: drafts,
          practice: sharedPractice,
          onPractice: (value) => sharedPractice = value,
          onSubmitted: (codes) {
            if (!mounted) return;
            setState(() {
              completed.addAll(codes);
              selected.removeAll(codes);
              for (final code in codes) {
                drafts.remove(code);
              }
            });
          },
        ),
      ),
    );
    if (mounted && done == true) Navigator.of(context).pop(true);
  }

  Widget speciesTile(Map animal, double width) {
    final code = _code(animal);
    final checked = selected.contains(code);
    final colors = Theme.of(context).colorScheme;
    final imageKey = (animal['imageKey'] ?? code).toString();
    final validImage = RegExp(r'^[a-z0-9_]{1,80}$').hasMatch(imageKey);
    final fallback = Icon(Icons.pets_outlined, color: colors.primary, size: 28);
    final compact = width < 145;
    return SizedBox(
      width: width,
      child: Semantics(
        selected: checked,
        child: Material(
          color: checked ? colors.secondaryContainer : colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: checked ? colors.primary : colors.outlineVariant,
              width: checked ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              FocusScope.of(context).unfocus();
              setState(() {
                if (checked) {
                  selected.remove(code);
                  drafts.remove(code);
                } else {
                  selected.add(code);
                }
              });
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: EdgeInsets.all(compact ? 4 : 6),
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: compact ? 28 : 36,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: validImage
                                  ? Image.asset(
                                      animalArtworkPath(imageKey),
                                      fit: BoxFit.cover,
                                      excludeFromSemantics: true,
                                      errorBuilder: (_, _, _) => fallback,
                                    )
                                  : fallback,
                            ),
                          ),
                          if (checked)
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: CircleAvatar(
                                radius: 8,
                                backgroundColor: colors.primary,
                                child: Icon(
                                  Icons.check,
                                  size: 12,
                                  color: colors.onPrimary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(width: compact ? 4 : 6),
                    Expanded(
                      child: Text(
                        _label(animal, widget.english),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = search.text.trim().toLowerCase();
    final visible = widget.animals.where((a) {
      if (completed.contains(_code(a)) ||
          !canApplyForPetSpecies(widget.reviews[_code(a)] as Map?)) {
        return false;
      }
      return [
        a['labelBn'],
        a['labelEn'],
        a['scientificName'],
        ...?a['aliases'] as List?,
      ].whereType<String>().join(' ').toLowerCase().contains(query);
    }).toList();
    return Scaffold(
      appBar: AppBar(title: Text(t('একাধিক আবেদন', 'Multiple applications'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.all(16),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                Text(
                  t('প্রজাতি বাছুন', 'Choose species'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  t(
                    'এক বা একাধিক প্রজাতি নির্বাচন করুন।',
                    'Select one or more species.',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: search,
                  onTapOutside: (_) => FocusScope.of(context).unfocus(),
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: t('প্রজাতি খুঁজুন', 'Search species'),
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 16),
                if (visible.isEmpty)
                  Text(t('কোনো প্রজাতি পাওয়া যায়নি।', 'No species found.')),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    final scale =
                        MediaQuery.textScalerOf(context).scale(14) / 14;
                    final count = width >= 580 * scale
                        ? 4
                        : width >= 410 * scale
                        ? 3
                        : width >= 210 * scale
                        ? 2
                        : 1;
                    final tileWidth = (width - (count - 1) * 8) / count;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final animal in visible)
                          speciesTile(animal, tileWidth),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: selected.isEmpty ? null : next,
                  child: Text(
                    t('পরবর্তী ধাপ · নির্বাচিত ', 'Next · Selected ') +
                        petNumber(selected.length, widget.english),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PetBatchDetails extends StatefulWidget {
  const _PetBatchDetails({
    required this.api,
    required this.english,
    required this.animals,
    required this.reviews,
    required this.drafts,
    required this.practice,
    required this.onPractice,
    required this.onSubmitted,
  });
  final PartnerApi api;
  final bool english;
  final List<Map<String, dynamic>> animals;
  final Map reviews;
  final Map<String, Map<String, dynamic>> drafts;
  final Map<String, dynamic> practice;
  final ValueChanged<Map<String, dynamic>> onPractice;
  final ValueChanged<Set<String>> onSubmitted;

  @override
  State<_PetBatchDetails> createState() => _PetBatchDetailsState();
}

class _PetBatchDetailsState extends State<_PetBatchDetails> {
  late List<Map<String, dynamic>> animals = List.of(widget.animals);
  late Map<String, dynamic> practice = Map.of(widget.practice);
  int index = 0;
  bool busy = false;
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;

  void saved(Map<String, dynamic> body) {
    if (busy) return;
    widget.drafts[_code(animals[index])] = body;
    practice = {
      for (final key in [
        'practiceName',
        'practiceType',
        'practiceAddress',
        'practiceLicenseNo',
      ])
        if (body[key] != null) key: body[key],
    };
    widget.onPractice(practice);
    if (index < animals.length - 1) {
      setState(() {
        index++;
        error = null;
      });
    } else {
      unawaited(submit());
    }
  }

  Future<void> submit() async {
    if (animals.any((a) => !widget.drafts.containsKey(_code(a)))) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final response = await widget.api.request(
        'POST',
        '/api/mobile/partner/doctor/pet-track',
        body: {
          'applications': [for (final a in animals) widget.drafts[_code(a)]!],
        },
      );
      if (!mounted) return;
      final results = (response['results'] as List? ?? [])
          .whereType<Map>()
          .toList();
      final succeeded = <String>{
        for (final r in results)
          if (r['ok'] == true && r['species'] is String) r['species'] as String,
      };
      widget.onSubmitted(succeeded);
      if (succeeded.length == animals.length) {
        Navigator.of(context).pop(true);
        return;
      }
      setState(() {
        animals.removeWhere((a) => succeeded.contains(_code(a)));
        index = 0;
        error =
            results
                .where((r) => r['species'] == _code(animals.first))
                .firstOrNull?['message']
                ?.toString() ??
            t(
              'বাকি আবেদন যাচাই করে আবার চেষ্টা করুন।',
              'Review the remaining applications and try again.',
            );
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t(
                  'জমার অবস্থা নিশ্চিত করা যায়নি। আবেদন তালিকা দেখুন।',
                  'Submission could not be confirmed. Check the application list.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final animal = animals[index];
    final code = _code(animal);
    final draft = widget.drafts[code];
    final previous = <String, dynamic>{
      ...?widget.reviews[code] as Map?,
      ...?draft,
      // Previous documents are selected only after an explicit choice in this flow.
      'evidenceDocumentIds': draft?['evidenceDocumentIds'] ?? <String>[],
    };
    return PetSpeciesApplicationScreen(
      key: ValueKey(code),
      api: widget.api,
      english: widget.english,
      species: code,
      label: _label(animal, widget.english),
      imageKey: animal['imageKey']?.toString(),
      previous: previous,
      recent: latestPetApplication(widget.reviews),
      practiceOverride: draft ?? practice,
      draftOnly: true,
      batchPosition: index + 1,
      batchTotal: animals.length,
      batchBusy: busy,
      batchError: error,
      onDraftSaved: saved,
      onDraftSnapshot: (body) => widget.drafts[code] = body,
      onBatchBack: index == 0
          ? null
          : () => setState(() {
              index--;
              error = null;
            }),
    );
  }
}
