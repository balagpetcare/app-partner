import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:file_picker/file_picker.dart';

import '../../core/network/partner_api.dart';
import 'animal_artwork.dart';
import 'document_preview.dart';
import 'evidence_document_card.dart';

String petNumber(int value, bool english) => english
    ? '$value'
    : value
          .toString()
          .split('')
          .map((digit) => '০১২৩৪৫৬৭৮৯'[int.parse(digit)])
          .join();

bool validateAndRevealForm(GlobalKey<FormState> form) {
  final state = form.currentState;
  if (state == null) return false;
  final invalid = state.validateGranularly();
  if (invalid.isEmpty) return true;
  final first = invalid.first;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (first.mounted) {
      unawaited(
        Scrollable.ensureVisible(
          first.context,
          alignment: 0.2,
          duration: const Duration(milliseconds: 250),
        ),
      );
    }
  });
  return false;
}

String _status(bool en, Object? value) => switch (value) {
  'APPROVED' => en ? 'Approved' : 'অনুমোদিত',
  'PENDING' => en ? 'Under review' : 'যাচাই চলছে',
  'CHANGES_REQUESTED' => en ? 'Changes requested' : 'সংশোধন প্রয়োজন',
  'REJECTED' => en ? 'Rejected' : 'প্রত্যাখ্যাত',
  _ => en ? 'Not submitted' : 'আবেদন করা হয়নি',
};

class PetSpeciesApplicationScreen extends StatefulWidget {
  const PetSpeciesApplicationScreen({
    super.key,
    required this.api,
    required this.english,
    required this.species,
    required this.label,
    this.imageKey,
    this.previous = const {},
    this.recent = const {},
    this.practiceOverride,
    this.additionalDocumentIds = const [],
    this.draftOnly = false,
    this.batchPosition,
    this.batchTotal,
    this.onDraftSaved,
    this.onDraftSnapshot,
    this.onBatchBack,
    this.batchBusy = false,
    this.batchError,
  });
  final PartnerApi api;
  final bool english;
  final String species, label;
  final String? imageKey;
  final Map previous;
  final Map recent;
  final Map<String, dynamic>? practiceOverride;
  final List<String> additionalDocumentIds;
  final bool draftOnly;
  final int? batchPosition, batchTotal;
  final ValueChanged<Map<String, dynamic>>? onDraftSaved;
  final ValueChanged<Map<String, dynamic>>? onDraftSnapshot;
  final VoidCallback? onBatchBack;
  final bool batchBusy;
  final String? batchError;
  @override
  State<PetSpeciesApplicationScreen> createState() =>
      _PetSpeciesApplicationScreenState();
}

class _PetSpeciesApplicationScreenState
    extends State<PetSpeciesApplicationScreen> {
  final form = GlobalKey<FormState>();
  final controllers = <String, TextEditingController>{};
  final selected = <String>{};
  final scopedIds = <String>{};
  final reusableIds = <String>{};
  final uploadedIds = <String>{};
  final practiceExpansion = ExpansibleController();
  bool get guided => widget.batchPosition != null;
  List<Map> documents = [];
  String? practiceType, error;
  bool loading = true, saving = false, reuseConfirmed = false;
  String t(String bn, String en) => widget.english ? en : bn;
  @override
  void initState() {
    super.initState();
    final practice =
        widget.practiceOverride ??
        {
          for (final key in [
            'practiceName',
            'practiceAddress',
            'practiceLicenseNo',
            'practiceType',
          ])
            key: widget.previous[key] ?? widget.recent[key],
        };
    for (final key in [
      'practiceName',
      'practiceAddress',
      'practiceLicenseNo',
      'yearsPracticing',
      'monthlyCases',
      'experienceSummary',
    ]) {
      controllers[key] = TextEditingController(
        text:
            (key.startsWith('practice') ? practice[key] : widget.previous[key])
                ?.toString() ??
            '',
      );
    }
    practiceType = practice['practiceType'] as String?;
    selected.addAll(
      (widget.previous['evidenceDocumentIds'] as List? ?? [])
          .whereType<String>(),
    );
    scopedIds.addAll(selected);
    scopedIds.addAll(
      (widget.recent['evidenceDocumentIds'] as List? ?? []).whereType<String>(),
    );
    scopedIds.addAll(widget.additionalDocumentIds);
    reusableIds.addAll(scopedIds);
    loadDocuments();
  }

  @override
  void dispose() {
    practiceExpansion.dispose();
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> loadDocuments() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = await widget.api.request(
        'GET',
        '/api/mobile/partner/documents',
      );
      final role = (data['roles'] as List? ?? [])
          .whereType<Map>()
          .where((r) => r['role'] == 'DOCTOR')
          .firstOrNull;
      final docs = (role?['documents'] as List? ?? [])
          .whereType<Map>()
          .where(
            (d) =>
                [
                  'PET_EXPERIENCE_CERTIFICATE',
                  'PET_PRACTICE_PROOF',
                ].contains(d['type']) &&
                ['PENDING_REVIEW', 'APPROVED'].contains(d['reviewStatus']),
          )
          .toList();
      if (mounted) {
        setState(() {
          if (guided) {
            reusableIds.addAll(
              docs
                  .map((d) => d['id'])
                  .whereType<String>()
                  .where((id) => !uploadedIds.contains(id)),
            );
          }
          documents = docs
              .where((d) => guided || scopedIds.contains(d['id']))
              .toList();
          selected.removeWhere((id) => !documents.any((d) => d['id'] == id));
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('নথি আনা যায়নি।', 'Could not load documents.'),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> upload(String type) async {
    if (selected.length >= 10) return;
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
        withData: true,
      );
      final file = picked?.files.single;
      if (file == null || !mounted) return;
      if (file.size > 8 * 1024 * 1024) {
        setState(
          () => error = t(
            'ফাইল সর্বোচ্চ ৮ এমবি হতে হবে।',
            'File must be at most 8 MB.',
          ),
        );
        return;
      }
      setState(() {
        saving = true;
        error = null;
      });
      final response = await widget.api.request(
        'POST',
        '/api/mobile/partner/documents',
        file: file,
        role: 'DOCTOR',
        type: type,
      );
      final id = response['documentId'];
      if (id is! String) {
        throw const ApiFailure('Upload reference unavailable');
      }
      if (mounted) {
        setState(() {
          scopedIds.add(id);
          uploadedIds.add(id);
          selected.add(id);
        });
        await loadDocuments();
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('নথি আপলোড হয়নি।', 'Upload failed.'),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget field(
    String key,
    String label, {
    int min = 0,
    int max = 160,
    bool number = false,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: controllers[key],
      maxLines: lines,
      maxLength: max,
      keyboardType: number
          ? TextInputType.number
          : lines > 1
          ? TextInputType.multiline
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        counterText: '',
        border: const OutlineInputBorder(),
      ),
      validator: (v) {
        final s = (v ?? '').trim();
        if (s.length < min) {
          return t('সঠিক তথ্য দিন।', 'Enter the required information.');
        }
        if (number && s.isNotEmpty) {
          final n = int.tryParse(s);
          if (n == null ||
              n < 0 ||
              n > (key == 'yearsPracticing' ? 70 : 100000)) {
            return t('সঠিক সংখ্যা দিন।', 'Enter a valid number.');
          }
        }
        return null;
      },
    ),
  );

  Widget documentSection(String type, String title, String guidance) {
    final theme = Theme.of(context);
    final files = documents.where((d) => d['type'] == type).toList();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.description_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(guidance, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            for (final d in files)
              if (guided)
                Row(
                  children: [
                    Expanded(
                      child: CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: selected.contains(d['id']),
                        title: Text(
                          (d['title'] ?? d['originalName'] ?? title).toString(),
                        ),
                        subtitle: Text(
                          reusableIds.contains(d['id'])
                              ? t(
                                  'আগের নথি ব্যবহার করব',
                                  'Use previous document',
                                )
                              : t('নতুন নথি', 'New document'),
                        ),
                        onChanged:
                            saving ||
                                widget.batchBusy ||
                                (selected.length >= 10 &&
                                    !selected.contains(d['id']))
                            ? null
                            : (v) => setState(() {
                                if (v == true) {
                                  selected.add(d['id'] as String);
                                } else {
                                  selected.remove(d['id']);
                                }
                              }),
                      ),
                    ),
                    IconButton(
                      tooltip: t('নথি দেখুন', 'View document'),
                      onPressed: d['fileId'] is String
                          ? () => Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => PartnerDocumentPreview(
                                  api: widget.api,
                                  document: d,
                                  english: widget.english,
                                ),
                              ),
                            )
                          : null,
                      icon: const Icon(Icons.visibility_outlined),
                    ),
                  ],
                )
              else
                EvidenceDocumentCard(
                  key: ValueKey(d['id']),
                  api: widget.api,
                  document: d,
                  english: widget.english,
                  selected: selected.contains(d['id']),
                  onSelected:
                      saving ||
                          (selected.length >= 10 && !selected.contains(d['id']))
                      ? null
                      : (v) => setState(() {
                          if (v) {
                            selected.add(d['id'] as String);
                          } else {
                            selected.remove(d['id']);
                          }
                          reuseConfirmed = false;
                        }),
                ),
            if (files.isEmpty)
              Text(
                t('এখনও কোনো ফাইল নেই।', 'No files uploaded yet.'),
                style: theme.textTheme.bodySmall,
              ),
            OutlinedButton.icon(
              onPressed:
                  saving || loading || widget.batchBusy || selected.length >= 10
                  ? null
                  : () => upload(type),
              icon: const Icon(Icons.upload_file),
              label: Text(
                guided
                    ? t('নতুন নথি যোগ করুন', 'Add new document')
                    : t('ফাইল যোগ করুন', 'Add file'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget practiceFields() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DropdownButtonFormField<String>(
        initialValue: practiceType,
        validator: (v) => v == null
            ? t('কর্মস্থলের ধরন বাছুন।', 'Select a workplace type.')
            : null,
        decoration: InputDecoration(
          labelText: t('কর্মস্থলের ধরন', 'Workplace type'),
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final e in {
            'HOME_BASED': t('নিজস্ব বাসা বা চেম্বারে', 'Home or practice room'),
            'CLINIC': t('পশু ক্লিনিকে', 'Clinic'),
            'HOSPITAL': t('পশু হাসপাতালে', 'Hospital'),
            'OTHER': t('অন্য কোথাও', 'Other'),
          }.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
        onChanged: (v) => setState(() => practiceType = v),
      ),
      const SizedBox(height: 16),
      field(
        'practiceName',
        t('চেম্বার বা প্রতিষ্ঠানের নাম', 'Practice or organization name'),
        min: 2,
      ),
      field(
        'practiceAddress',
        t('সেই কর্মস্থলের ঠিকানা', 'Workplace address'),
        min: 5,
        max: 300,
      ),
      field(
        'practiceLicenseNo',
        t('লাইসেন্স নম্বর (ঐচ্ছিক)', 'License number (optional)'),
        max: 80,
      ),
    ],
  );

  Map<String, dynamic> draftBody() {
    String val(String key) => controllers[key]!.text.trim();
    final reused = selected.where(reusableIds.contains).toList();
    return {
      'practiceName': val('practiceName'),
      'practiceAddress': val('practiceAddress'),
      'practiceType': practiceType,
      if (val('practiceLicenseNo').isNotEmpty)
        'practiceLicenseNo': val('practiceLicenseNo'),
      'yearsPracticing': int.tryParse(val('yearsPracticing')),
      'monthlyCases': ?int.tryParse(val('monthlyCases')),
      'experienceSummary': val('experienceSummary'),
      'evidenceDocumentIds': selected.toList(),
      if (reused.isNotEmpty) 'confirmedReusableDocumentIds': reused,
      'petSpecies': [widget.species],
    };
  }

  void goToPrevious() {
    if (saving || widget.batchBusy) return;
    widget.onDraftSnapshot?.call(draftBody());
    widget.onBatchBack?.call();
  }

  Widget guidedSpeciesHeader(BuildContext context) {
    final key = widget.imageKey;
    final fallback = Icon(
      Icons.pets_outlined,
      color: Theme.of(context).colorScheme.primary,
      size: 28,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox.square(
                dimension: 52,
                child: key != null && RegExp(r'^[a-z0-9_]{1,80}$').hasMatch(key)
                    ? Image.asset(
                        animalArtworkPath(key),
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => fallback,
                      )
                    : fallback,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.label,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> submit() async {
    if (guided &&
        (practiceType == null ||
            controllers['practiceName']!.text.trim().length < 2 ||
            controllers['practiceAddress']!.text.trim().length < 5)) {
      practiceExpansion.expand();
      validateAndRevealForm(form);
      return;
    }
    if (!validateAndRevealForm(form)) return;
    bool hasType(String type) =>
        documents.any((d) => d['type'] == type && selected.contains(d['id']));
    if (practiceType == null ||
        !hasType('PET_EXPERIENCE_CERTIFICATE') ||
        !hasType('PET_PRACTICE_PROOF')) {
      setState(
        () => error = t(
          'প্র্যাকটিসের ধরন ও দুই ধরনের প্রমাণপত্র বাছুন।',
          'Select a practice type and both evidence categories.',
        ),
      );
      return;
    }
    final reused = selected.where(reusableIds.contains).toList();
    if (reused.isNotEmpty && !reuseConfirmed && !guided) {
      setState(
        () => error = t(
          'আগের নথি এই প্রজাতির জন্য প্রযোজ্য বলে নিশ্চিত করুন।',
          'Confirm that the selected previous documents apply to this species.',
        ),
      );
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final body = draftBody();
      if (widget.draftOnly) {
        if (mounted) {
          if (widget.onDraftSaved != null) {
            widget.onDraftSaved!(body);
          } else {
            Navigator.of(context).pop(body);
          }
        }
        return;
      }
      await widget.api.request(
        'POST',
        '/api/mobile/partner/doctor/pet-track',
        body: body,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('আবেদন জমা হয়নি।', 'Could not submit application.'),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !guided || (widget.onBatchBack == null && !widget.batchBusy),
    onPopInvokedWithResult: (didPop, result) {
      if (!guided) return;
      if (!didPop && widget.onBatchBack != null) {
        goToPrevious();
      } else if (didPop && result != true) {
        widget.onDraftSnapshot?.call(draftBody());
      }
    },
    child: Scaffold(
      appBar: AppBar(
        leading: widget.onBatchBack == null
            ? null
            : IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: widget.batchBusy ? null : goToPrevious,
                icon: const BackButtonIcon(),
              ),
        title: Text(
          guided
              ? t('একাধিক আবেদন', 'Multiple applications')
              : t('প্রজাতির আবেদন', 'Species application'),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Form(
              key: form,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (guided) ...[
                      Text(
                        t(
                          'প্রজাতি ${petNumber(widget.batchPosition!, false)} / ${petNumber(widget.batchTotal!, false)}',
                          'Species ${widget.batchPosition} of ${widget.batchTotal}',
                        ),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: widget.batchPosition! / widget.batchTotal!,
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (widget.batchError != null)
                      Text(
                        widget.batchError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    if (guided)
                      guidedSpeciesHeader(context)
                    else
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              if (widget.imageKey != null &&
                                  RegExp(r'^[a-z0-9_]{1,80}$')
                                      .hasMatch(widget.imageKey!))
                                roundAnimalCategoryPhoto(
                                  widget.imageKey!,
                                  Image.asset(
                                    animalArtworkPath(widget.imageKey!),
                                    height: 64,
                                    width:
                                        isAnimalCategoryPhoto(widget.imageKey!)
                                        ? 64
                                        : 80,
                                    fit: BoxFit.contain,
                                    excludeFromSemantics: true,
                                    errorBuilder: (_, _, _) => const Icon(
                                      Icons.pets_outlined,
                                      size: 32,
                                    ),
                                  ),
                                )
                              else
                                Icon(
                                  Icons.pets_outlined,
                                  color: Theme.of(context).colorScheme.primary,
                                  size: 32,
                                ),
                              const SizedBox(height: 8),
                              Text(
                                widget.label,
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                t(
                                  'শুধু যে প্রজাতির চিকিৎসার অভিজ্ঞতা আছে সেটির জন্য আবেদন করুন। অ্যাডমিন প্রমাণ যাচাই করে অনুমোদন দেবেন।',
                                  'Apply only for species you have treated. An administrator will review your evidence before approval.',
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (guided) ...[
                      const SizedBox(height: 16),
                      Card(
                        child: ExpansionTile(
                          controller: practiceExpansion,
                          maintainState: true,
                          initiallyExpanded:
                              controllers['practiceName']!.text.isEmpty ||
                              controllers['practiceAddress']!.text.isEmpty,
                          title: Text(
                            t('প্র্যাকটিস ও ঠিকানা', 'Practice and address'),
                          ),
                          subtitle: Text(
                            controllers['practiceName']!.text.isEmpty
                                ? t('তথ্য দিন', 'Enter details')
                                : '${controllers['practiceName']!.text} · ${controllers['practiceAddress']!.text}',
                          ),
                          childrenPadding: const EdgeInsets.all(16),
                          children: [practiceFields()],
                          onExpansionChanged: (_) => setState(() {}),
                        ),
                      ),
                    ] else if (!widget.draftOnly) ...[
                      const SizedBox(height: 20),
                      Text(
                        t('১  প্র্যাকটিসের তথ্য', '1  Practice details'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        t(
                          'কোথায় এই প্রাণীর চিকিৎসা করেছেন?',
                          'Where have you treated this species?',
                        ),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: practiceType,
                        decoration: InputDecoration(
                          labelText: t('কর্মস্থলের ধরন', 'Workplace type'),
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          for (final e in {
                            'HOME_BASED': t(
                              'নিজস্ব বাসা বা চেম্বারে',
                              'Home or practice room',
                            ),
                            'CLINIC': t('পশু ক্লিনিকে', 'Clinic'),
                            'HOSPITAL': t('পশু হাসপাতালে', 'Hospital'),
                            'OTHER': t('অন্য কোথাও', 'Other'),
                          }.entries)
                            DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                        ],
                        onChanged: (v) => setState(() => practiceType = v),
                      ),
                      const SizedBox(height: 16),
                      field(
                        'practiceName',
                        t(
                          'চেম্বার বা প্রতিষ্ঠানের নাম',
                          'Practice or organization name',
                        ),
                        min: 2,
                      ),
                      field(
                        'practiceAddress',
                        t('সেই কর্মস্থলের ঠিকানা', 'Workplace address'),
                        min: 5,
                        max: 300,
                      ),
                      field(
                        'practiceLicenseNo',
                        t(
                          'লাইসেন্স নম্বর (ঐচ্ছিক)',
                          'License number (optional)',
                        ),
                        max: 80,
                      ),
                    ],
                    if (guided) const SizedBox(height: 16),
                    Text(
                      guided
                          ? t('প্রজাতিভিত্তিক অভিজ্ঞতা', 'Species experience')
                          : t(
                              '২  প্রজাতিভিত্তিক অভিজ্ঞতা',
                              '2  Species experience',
                            ),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    field(
                      'yearsPracticing',
                      t('অভিজ্ঞতার বছর', 'Years of experience'),
                      min: 1,
                      max: 2,
                      number: true,
                    ),
                    field(
                      'monthlyCases',
                      t('মাসিক কেস (ঐচ্ছিক)', 'Monthly cases (optional)'),
                      max: 6,
                      number: true,
                    ),
                    field(
                      'experienceSummary',
                      guided
                          ? t('চিকিৎসার অভিজ্ঞতা', 'Treatment experience')
                          : t(
                              'এই প্রজাতির চিকিৎসার অভিজ্ঞতা লিখুন',
                              'Describe your experience with this species',
                            ),
                      min: 20,
                      max: 2000,
                      lines: 4,
                    ),
                    Text(
                      t(
                        'যে ধরনের কেস দেখেছেন, কতদিন কাজ করেছেন এবং প্রশিক্ষণের তথ্য লিখুন। রোগী বা মালিকের ব্যক্তিগত তথ্য দেবেন না।',
                        'Describe the cases, duration and relevant training. Exclude owner and patient identifiers.',
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      guided
                          ? t('প্রমাণপত্র', 'Supporting documents')
                          : t('৩  প্রমাণপত্র', '3  Supporting documents'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      t(
                        'আগের নথি এই প্রজাতির জন্য প্রযোজ্য হলে দেখে বাছুন। প্রযোজ্য না হলে নতুন ছবি বা PDF যোগ করুন।',
                        'Select previous documents only if they apply to this species. Otherwise, add a new image or PDF.',
                      ),
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    if (selected.length >= 10)
                      Text(
                        t(
                          'সর্বোচ্চ ১০টি নথি বাছা যাবে।',
                          'You can select up to 10 documents.',
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (loading) const LinearProgressIndicator(),
                    documentSection(
                      'PET_EXPERIENCE_CERTIFICATE',
                      t('অভিজ্ঞতার সনদ', 'Experience certificate'),
                      t(
                        'প্রশিক্ষণ বা কাজের অভিজ্ঞতার সনদ দিন।',
                        'Provide a training or work experience certificate.',
                      ),
                    ),
                    documentSection(
                      'PET_PRACTICE_PROOF',
                      t('চিকিৎসার অভিজ্ঞতার প্রমাণ', 'Practice evidence'),
                      t(
                        'এই প্রাণীর চিকিৎসার অভিজ্ঞতা বোঝায় এমন নথি দিন। ব্যক্তিগত রোগীর তথ্য ঢেকে দিন।',
                        'Provide evidence of treating this species. Remove private patient or owner information.',
                      ),
                    ),
                    if (!guided && selected.any(reusableIds.contains))
                      CheckboxListTile(
                        key: const ValueKey('confirm-reused-evidence'),
                        contentPadding: EdgeInsets.zero,
                        value: reuseConfirmed,
                        onChanged: saving
                            ? null
                            : (value) => setState(
                                () => reuseConfirmed = value ?? false,
                              ),
                        title: Text(
                          t(
                            'নির্বাচিত পুরোনো নথি এই প্রজাতির জন্য প্রযোজ্য',
                            'The selected previous documents apply to this species',
                          ),
                        ),
                      ),
                    if (!guided || (error != null && documents.isEmpty))
                      TextButton.icon(
                        onPressed: loading ? null : loadDocuments,
                        icon: const Icon(Icons.refresh),
                        label: Text(
                          t('নথির তালিকা হালনাগাদ করুন', 'Refresh documents'),
                        ),
                      ),
                    if (error != null)
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: saving || widget.batchBusy ? null : submit,
                      child: Text(
                        guided
                            ? (widget.batchPosition == widget.batchTotal
                                  ? t('আবেদন জমা দিন', 'Submit applications')
                                  : t('পরবর্তী প্রজাতি', 'Next species'))
                            : widget.draftOnly
                            ? t('খসড়ায় রাখুন', 'Save draft')
                            : t('যাচাইয়ের জন্য জমা দিন', 'Submit for review'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class DoctorEmergencyApplicationScreen extends StatefulWidget {
  const DoctorEmergencyApplicationScreen({
    super.key,
    required this.api,
    required this.english,
    required this.view,
    this.onSubmitted,
  });
  final PartnerApi api;
  final bool english;
  final Map view;
  final Future<void> Function()? onSubmitted;
  @override
  State<DoctorEmergencyApplicationScreen> createState() =>
      _DoctorEmergencyApplicationScreenState();
}

class _DoctorEmergencyApplicationScreenState
    extends State<DoctorEmergencyApplicationScreen> {
  final note = TextEditingController();
  final selected = <String>{};
  bool busy = false;
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;
  Map get review => widget.view['review'] as Map? ?? {};
  int get minimum => widget.view['minimum'] as int? ?? 6;
  int scopeCount(Iterable<String> scopes) =>
      scopes.map((s) => s.startsWith('bird_') ? 'bird' : s).toSet().length;
  @override
  void initState() {
    super.initState();
    selected.addAll(
      (review['requestedScopes'] as List? ?? []).whereType<String>(),
    );
    note.text = review['applicationNote'] as String? ?? '';
  }

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (scopeCount(selected) < minimum || note.text.trim().length < 20) {
      setState(
        () => error = t(
          'প্রয়োজনীয় ক্ষেত্র বাছুন এবং অন্তত ২০ অক্ষরে অভিজ্ঞতা লিখুন।',
          'Select enough scopes and describe your experience in at least 20 characters.',
        ),
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.request(
        'POST',
        '/api/mobile/partner/doctor/emergency-review',
        body: {'scopes': selected.toList(), 'note': note.text.trim()},
      );
      if (mounted) {
        if (widget.onSubmitted != null) {
          await widget.onSubmitted!();
        } else {
          Navigator.of(context).pop(true);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('আবেদন জমা হয়নি।', 'Submission failed.'),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = ['PENDING', 'APPROVED'].contains(review['status']);
    final allowed = (widget.view['practiceScopes'] as List? ?? [])
        .whereType<String>()
        .toSet();
    return Scaffold(
      appBar: AppBar(
        toolbarHeight:
            !widget.english &&
                MediaQuery.sizeOf(context).width < 360 &&
                MediaQuery.textScalerOf(context).scale(20) > 24
            ? 80
            : kToolbarHeight,
        title: Text(
          t('জরুরি সেবার অনুমোদন', 'Emergency approval'),
          maxLines: 2,
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t(
                            'জরুরি অনলাইন পরামর্শ',
                            'Emergency online consultation',
                          ),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(_status(widget.english, review['status'])),
                        const SizedBox(height: 8),
                        Text(
                          t(
                            'কমপক্ষে ${petNumber(minimum, false)}টি অনুমোদিত ক্ষেত্রে অভিজ্ঞতা থাকতে হবে। প্রতিটি ক্ষেত্র অ্যাডমিন যাচাই করবেন।',
                            'At least $minimum approved scopes are required. An administrator reviews each scope.',
                          ),
                        ),
                        if (review['reviewNote'] != null)
                          Text(review['reviewNote'].toString()),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  t('আপনার অনুমোদিত ক্ষেত্র', 'Your approved practice scopes'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final opt
                    in (widget.view['options'] as List? ?? []).whereType<Map>())
                  if (allowed.contains(opt['key']))
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        (widget.english ? opt['labelEn'] : opt['labelBn'])
                            .toString(),
                      ),
                      value: selected.contains(opt['key']),
                      onChanged: locked
                          ? null
                          : (v) => setState(() {
                              if (v == true) {
                                selected.add(opt['key'] as String);
                              } else {
                                selected.remove(opt['key']);
                              }
                            }),
                    ),
                if (scopeCount(allowed) < minimum)
                  Text(
                    t(
                      'আবেদনের আগে আরও ক্ষেত্রের অনুমোদন নিন।',
                      'Obtain approval for more practice scopes before applying.',
                    ),
                  ),
                const SizedBox(height: 12),
                TextField(
                  controller: note,
                  enabled: !locked,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 2000,
                  decoration: InputDecoration(
                    labelText: t(
                      'জরুরি সেবার অভিজ্ঞতা',
                      'Emergency experience',
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (!locked)
                  FilledButton(
                    onPressed: busy || scopeCount(allowed) < minimum
                        ? null
                        : submit,
                    child: Text(
                      t('যাচাইয়ের জন্য জমা দিন', 'Submit for review'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
