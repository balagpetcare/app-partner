import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import 'evidence_document_card.dart';

class PetApplicationStatusScreen extends StatefulWidget {
  const PetApplicationStatusScreen({
    super.key,
    required this.api,
    required this.english,
    required this.species,
    required this.label,
  });

  final PartnerApi api;
  final bool english;
  final String species, label;

  @override
  State<PetApplicationStatusScreen> createState() =>
      _PetApplicationStatusScreenState();
}

class _PetApplicationStatusScreenState
    extends State<PetApplicationStatusScreen> {
  Map? review;
  List<Map> documents = [];
  bool loading = true, failed = false, documentsFailed = false;
  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      failed = false;
      documentsFailed = false;
    });
    try {
      final data = await widget.api.request(
        'GET',
        '/api/mobile/partner/doctor/pet-track',
      );
      final track = data['track'] as Map?;
      final result = (track?['petReviews'] as Map?)?[widget.species] as Map?;
      Map docs = {};
      try {
        docs = await widget.api.request('GET', '/api/mobile/partner/documents');
      } catch (_) {
        if (mounted) setState(() => documentsFailed = true);
      }
      final role = (docs['roles'] as List? ?? [])
          .whereType<Map>()
          .where((r) => r['role'] == 'DOCTOR')
          .firstOrNull;
      final ids = (result?['evidenceDocumentIds'] as List? ?? [])
          .whereType<String>()
          .toSet();
      if (mounted) {
        setState(() {
          review = result;
          documents = (role?['documents'] as List? ?? [])
              .whereType<Map>()
              .where((d) => ids.contains(d['id']))
              .toList();
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String status(Object? value) => switch (value) {
    'ACTIVE' => t('অনুমোদিত', 'Approved'),
    'PENDING_VERIFICATION' =>
      review?['reviewNote'] != null
          ? t('সংশোধন প্রয়োজন', 'Changes requested')
          : t('যাচাই চলছে', 'Under review'),
    'REJECTED' => t('প্রত্যাখ্যাত', 'Rejected'),
    'SUSPENDED' => t('স্থগিত', 'Suspended'),
    _ => t('আবেদন পাওয়া যায়নি', 'No application found'),
  };

  String practiceType(Object? value) => switch (value) {
    'HOME_BASED' => t('বাসা বা চেম্বার', 'Home or practice room'),
    'CLINIC' => t('ক্লিনিক', 'Clinic'),
    'HOSPITAL' => t('হাসপাতাল', 'Hospital'),
    'OTHER' => t('অন্যান্য', 'Other'),
    _ => value.toString(),
  };

  String submittedDate(BuildContext context, Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return '—';
    if (!widget.english) {
      const months = [
        'জানুয়ারি',
        'ফেব্রুয়ারি',
        'মার্চ',
        'এপ্রিল',
        'মে',
        'জুন',
        'জুলাই',
        'আগস্ট',
        'সেপ্টেম্বর',
        'অক্টোবর',
        'নভেম্বর',
        'ডিসেম্বর',
      ];
      String digits(Object n) => n.toString().replaceAllMapped(
        RegExp(r'[0-9]'),
        (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)],
      );
      return '${digits(date.day)} ${months[date.month - 1]} ${digits(date.year)} · ${digits(date.hour.toString().padLeft(2, '0'))}:${digits(date.minute.toString().padLeft(2, '0'))}';
    }
    final local = MaterialLocalizations.of(context);
    return '${local.formatMediumDate(date)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t('আবেদনের অবস্থা', 'Application status')),
        actions: [
          IconButton(
            tooltip: t('হালনাগাদ', 'Refresh'),
            onPressed: loading ? null : load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : failed
            ? Center(
                child: TextButton.icon(
                  onPressed: load,
                  icon: const Icon(Icons.refresh),
                  label: Text(t('আবার চেষ্টা করুন', 'Try again')),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.label,
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 8),
                          Chip(
                            label: Text(status(review?['status'])),
                            avatar: const Icon(Icons.fact_check_outlined),
                          ),
                          if (review?['submittedAt'] != null)
                            Text(
                              '${t('জমার সময়', 'Submitted')}: ${submittedDate(context, review!['submittedAt'])}',
                              style: theme.textTheme.bodySmall,
                            ),
                          if (review?['reviewNote'] != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              t('অ্যাডমিনের মন্তব্য', 'Reviewer note'),
                              style: theme.textTheme.titleMedium,
                            ),
                            Text(review!['reviewNote'].toString()),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (review != null) ...[
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t('জমা দেওয়া তথ্য', 'Submitted information'),
                              style: theme.textTheme.titleLarge,
                            ),
                            for (final entry in {
                              'practiceName': t(
                                'কর্মস্থলের নাম',
                                'Workplace name',
                              ),
                              'practiceType': t(
                                'কর্মস্থলের ধরন',
                                'Workplace type',
                              ),
                              'practiceAddress': t('ঠিকানা', 'Address'),
                              'practiceLicenseNo': t(
                                'লাইসেন্স নম্বর',
                                'License number',
                              ),
                              'yearsPracticing': t(
                                'অভিজ্ঞতার বছর',
                                'Years of experience',
                              ),
                              'monthlyCases': t('মাসিক কেস', 'Monthly cases'),
                              'experienceSummary': t(
                                'অভিজ্ঞতার বিবরণ',
                                'Experience summary',
                              ),
                            }.entries)
                              if (review![entry.key] != null &&
                                  review![entry.key].toString().isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        entry.value,
                                        style: theme.textTheme.labelLarge,
                                      ),
                                      Text(
                                        entry.key == 'practiceType'
                                            ? practiceType(review![entry.key])
                                            : review![entry.key].toString(),
                                      ),
                                    ],
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      t('সংযুক্ত প্রমাণপত্র', 'Attached evidence'),
                      style: theme.textTheme.titleLarge,
                    ),
                    if (documentsFailed)
                      TextButton.icon(
                        onPressed: load,
                        icon: const Icon(Icons.refresh),
                        label: Text(
                          t('নথি আবার লোড করুন', 'Retry loading documents'),
                        ),
                      )
                    else if (documents.isEmpty)
                      Text(
                        t(
                          'সংযুক্ত নথি পাওয়া যায়নি।',
                          'No attached documents available.',
                        ),
                      ),
                    for (final doc in documents)
                      EvidenceDocumentCard(
                        key: ValueKey(doc['id']),
                        api: widget.api,
                        document: doc,
                        english: widget.english,
                      ),
                  ],
                ],
              ),
      ),
    );
  }
}
