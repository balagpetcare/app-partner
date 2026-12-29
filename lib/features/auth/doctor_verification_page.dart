import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import '../../core/theme/partner_review_colors.dart';
import 'document_preview.dart';
import 'document_status_tile.dart';
import 'partner_document_sections.dart';

class DoctorVerificationPage extends StatefulWidget {
  const DoctorVerificationPage({
    super.key,
    required this.api,
    required this.english,
    required this.openDocuments,
    required this.openSection,
    this.openDocument,
  });
  final PartnerApi api;
  final bool english;
  final VoidCallback openDocuments;
  final ValueChanged<String>? openDocument;
  final void Function(String) openSection;
  @override
  State<DoctorVerificationPage> createState() => _DoctorVerificationPageState();
}

class _DoctorVerificationPageState extends State<DoctorVerificationPage> {
  Json role = {};
  List<Map> offerings = [], bases = [];
  bool loading = true;
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final results = await Future.wait([
        widget.api.request('GET', '/api/mobile/partner/documents'),
        widget.api.request('GET', '/api/mobile/partner/services'),
        widget.api.request('GET', '/api/mobile/partner/doctor/service-bases'),
      ]);
      final data = results[0];
      final doctor = (data['roles'] as List? ?? [])
          .whereType<Map>()
          .where((r) => r['role'] == 'DOCTOR')
          .firstOrNull;
      if (mounted) {
        setState(() {
          role = doctor == null ? {} : Json.from(doctor);
          offerings = (results[1]['offerings'] as List? ?? [])
              .whereType<Map>()
              .toList();
          bases = (results[2]['items'] as List? ?? [])
              .whereType<Map>()
              .toList();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is ApiFailure
              ? e.message
              : t('তথ্য আনা যায়নি।', 'Could not load verification.');
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String status(Object? s) => switch (s) {
    'APPROVED' || 'ACTIVE' => t('অনুমোদিত', 'Approved'),
    'PENDING' ||
    'PENDING_REVIEW' ||
    'PENDING_VERIFICATION' => t('যাচাই বাকি', 'In review'),
    'REJECTED' => t('প্রত্যাখ্যাত', 'Rejected'),
    'SUSPENDED' => t('স্থগিত', 'Suspended'),
    _ => t('জমা হয়নি', 'Not submitted'),
  };

  String label(Map item) => switch (item['type']) {
    'NID_FRONT' => t('পরিচয়পত্রের সামনের পাশ', 'ID front'),
    'NID_BACK' => t('পরিচয়পত্রের পেছনের পাশ', 'ID back'),
    'SELFIE' => t('সেলফি', 'Selfie'),
    'BVC_CERTIFICATE' => t('বিভিসি নিবন্ধন', 'BVC registration'),
    'DEGREE_CERTIFICATE' => t('ডিগ্রি সনদ', 'Degree certificate'),
    _ => item['labelBn']?.toString() ?? '',
  };

  void open(String section) {
    Navigator.of(context).pop();
    if (section == 'documents') {
      widget.openDocuments();
    } else {
      widget.openSection(section);
    }
  }

  void preview(Map document) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PartnerDocumentPreview(
          api: widget.api,
          document: document,
          english: widget.english,
        ),
      ),
    );
  }

  void openDocument(String type) {
    Navigator.of(context).pop();
    if (widget.openDocument != null) {
      widget.openDocument!(type);
    } else {
      widget.openDocuments();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reviewColors = PartnerReviewColors.of(context);
    final checklist = (role['checklist'] as List? ?? []).whereType<Map>();
    final docs = (role['documents'] as List? ?? []).whereType<Map>();
    return Scaffold(
      appBar: AppBar(
        title: Text(t('যাচাইয়ের কেন্দ্র', 'Verification center')),
      ),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
            ? Center(
                child: TextButton(
                  onPressed: load,
                  child: Text('$error · ${t('আবার চেষ্টা', 'Retry')}'),
                ),
              )
            : RefreshIndicator(
                onRefresh: load,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Text(
                          t('আপনার যাচাই', 'Your verification'),
                          style: theme.textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 8),
                        const SizedBox(height: 12),
                        Card(
                          child: ListTile(
                            leading: Icon(
                              Icons.verified_user_outlined,
                              color: reviewColors.forState(
                                role['providerStatus'],
                              ),
                            ),
                            title: Text(
                              t('পেশাগত অনুমোদন', 'Professional approval'),
                            ),
                            subtitle: Text(
                              status(role['providerStatus']),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: reviewColors.forState(
                                  role['providerStatus'],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          t(
                            'পরিচয় ও যোগ্যতার নথি',
                            'Identity and credentials',
                          ),
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        for (final item in checklist.where(
                          (i) => i['required'] == true,
                        ))
                          Builder(
                            builder: (context) {
                              final matching = docs.where(
                                (d) => d['type'] == item['type'],
                              );
                              final requested = matching
                                  .where((d) => d['awaitingReupload'] == true)
                                  .firstOrNull;
                              final document =
                                  requested ??
                                  matching
                                      .where(
                                        (d) =>
                                            d['reviewStatus'] == item['state'],
                                      )
                                      .firstOrNull ??
                                  matching.firstOrNull;
                              final state = item['state'];
                              return DocumentStatusTile(
                                title: partnerDocumentName(
                                  item['type'].toString(),
                                  widget.english,
                                  item['labelBn']?.toString(),
                                ),
                                state: requested != null ? 'REJECTED' : state,
                                english: widget.english,
                                icon: item['type'] == 'SELFIE'
                                    ? Icons.face_outlined
                                    : Icons.description_outlined,
                                camera: const [
                                  'NID_FRONT',
                                  'NID_BACK',
                                  'SELFIE',
                                ].contains(item['type']),
                                hint: item['hintBn']?.toString(),
                                note: document?['reviewNote']?.toString(),
                                onPreview: document?['fileId'] is String
                                    ? () => preview(document!)
                                    : null,
                                onNext:
                                    requested == null &&
                                        (state == 'APPROVED' ||
                                            state == 'PENDING_REVIEW')
                                    ? null
                                    : () =>
                                          openDocument(item['type'] as String),
                              );
                            },
                          ),
                        if (checklist.isEmpty)
                          Text(
                            t(
                              'নথির তালিকা পাওয়া যায়নি।',
                              'No document checklist available.',
                            ),
                          ),
                        const SizedBox(height: 24),
                        Text(
                          t('কাজের অনুমোদন', 'Practice permissions'),
                          style: theme.textTheme.titleLarge,
                        ),
                        for (final item in offerings)
                          ListTile(
                            leading: const Icon(
                              Icons.medical_services_outlined,
                            ),
                            title: Text(item['title']?.toString() ?? ''),
                            subtitle: Text(
                              status(item['approval']),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: reviewColors.forState(item['approval']),
                              ),
                            ),
                            onTap: () => open('services'),
                          ),
                        for (final item in bases)
                          ListTile(
                            leading: const Icon(Icons.location_on_outlined),
                            title: Text(t('সার্ভিস বেস', 'Service base')),
                            subtitle: Text(
                              '${status(item['status'])} · ${item['radiusKm']} km',
                            ),
                            onTap: () => open('areas'),
                          ),
                        Card(
                          child: ListTile(
                            leading: const Icon(
                              Icons.medical_services_outlined,
                            ),
                            title: Text(t('সেবা ও ফি', 'Services and fees')),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => open('services'),
                          ),
                        ),
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.location_on_outlined),
                            title: Text(
                              t(
                                'সেবার এলাকা ও অবস্থান',
                                'Service areas and location',
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => open('areas'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
