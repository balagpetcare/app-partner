import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import 'document_status_tile.dart';
import 'document_preview.dart';
import 'evidence_document_card.dart';

String partnerDocumentName(String type, bool english, [String? fallback]) {
  final names = <String, (String, String)>{
    'NID_FRONT': ('জাতীয় পরিচয়পত্রের সামনের পাশ', 'National ID front'),
    'NID_BACK': ('জাতীয় পরিচয়পত্রের পেছনের পাশ', 'National ID back'),
    'SELFIE': ('নিজের ছবি', 'Selfie'),
    'BVC_CERTIFICATE': ('বিভিসি নিবন্ধন সনদ', 'BVC certificate'),
    'DEGREE_CERTIFICATE': ('ডিগ্রি সনদ', 'Degree certificate'),
    'TRAINING_CERTIFICATE': ('প্রশিক্ষণ সনদ', 'Training certificate'),
    'AI_CERTIFICATE': ('এআই প্রশিক্ষণ সনদ', 'AI training certificate'),
    'EXPERIENCE_PROOF': ('অভিজ্ঞতার প্রমাণ', 'Experience proof'),
    'SIGNATURE': ('স্বাক্ষর', 'Signature'),
    'STAMP_SEAL': ('সিল বা স্ট্যাম্প', 'Stamp or seal'),
    'ORGANIZATION_ID': ('প্রতিষ্ঠানের পরিচয়পত্র', 'Organization ID'),
    'OTHER': ('অন্যান্য নথি', 'Other document'),
    'PET_EXPERIENCE_CERTIFICATE': (
      'পেট চিকিৎসার অভিজ্ঞতার সনদ',
      'Pet experience certificate',
    ),
    'PET_PRACTICE_PROOF': ('পেট চিকিৎসার প্রমাণ', 'Pet practice proof'),
    'PET_CLINIC_PHOTO': ('পেট ক্লিনিকের ছবি', 'Pet clinic photo'),
  };
  final name = names[type];
  return name == null
      ? fallback ?? type.replaceAll('_', ' ')
      : english
      ? name.$2
      : name.$1;
}

class PartnerDocumentSections extends StatelessWidget {
  const PartnerDocumentSections({
    super.key,
    required this.english,
    required this.checklist,
    required this.selected,
    required this.busy,
    required this.select,
    required this.upload,
    required this.api,
    required this.documents,
  });
  final bool english, busy;
  final List<Map> checklist;
  final String? selected;
  final ValueChanged<String> select, upload;
  final PartnerApi api;
  final List<Map> documents;
  String t(String bn, String en) => english ? en : bn;

  String label(Map item) {
    return partnerDocumentName(
      item['type'].toString(),
      english,
      item['labelBn']?.toString(),
    );
  }

  String status(Object? state) => switch (state) {
    'APPROVED' => t('অনুমোদিত', 'Approved'),
    'REJECTED' => t('সংশোধন প্রয়োজন', 'Rejected'),
    'PENDING_REVIEW' => t('যাচাইাধীন', 'In review'),
    _ => t('জমা হয়নি', 'Not submitted'),
  };

  void preview(BuildContext context, Map document) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PartnerDocumentPreview(
          api: api,
          document: document,
          english: english,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = checklist.where((d) => d['type'] == selected).firstOrNull;
    if (selected != null && item != null) {
      final camera = ['NID_FRONT', 'NID_BACK', 'SELFIE'].contains(selected);
      final requested = documents
          .where((d) => d['type'] == selected && d['awaitingReupload'] == true)
          .firstOrNull;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label(item), style: theme.textTheme.headlineMedium),
          const SizedBox(height: 12),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
              side: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            child: ListTile(
              leading: const Icon(Icons.verified_user_outlined),
              title: Text(
                requested != null
                    ? t('আবার জমা দেওয়ার অনুরোধ', 'Re-upload requested')
                    : status(item['state']),
              ),
              subtitle: Text(
                item['required'] == true
                    ? t('আবশ্যক নথি', 'Required document')
                    : t('ঐচ্ছিক নথি', 'Optional document'),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: busy ? null : () => upload(selected!),
              icon: Icon(
                camera ? Icons.camera_alt_outlined : Icons.upload_file,
              ),
              label: Text(
                camera
                    ? t('ক্যামেরায় ছবি তুলুন', 'Capture photo')
                    : t('ফাইল বাছুন', 'Choose file'),
              ),
            ),
          ),
          if (requested?['reviewNote'] is String)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(requested!['reviewNote'] as String),
            ),
          for (final document in documents.where((d) => d['type'] == selected))
            EvidenceDocumentCard(
              api: api,
              document: document,
              english: english,
            ),
          const SizedBox(height: 16),
          Text(
            t('জমা দেওয়ার নির্দেশনা', 'Submission guidance'),
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            english
                ? camera
                      ? 'Use the camera to capture a clear image. Check the crop before submitting.'
                      : 'Choose a clear image or PDF up to 8 MB.'
                : '${item['hintBn'] ?? ''}${camera ? ' ক্যামেরায় স্পষ্ট ছবি তুলে ক্রপ দেখে নিন।' : ' সর্বোচ্চ ৮ MB পর্যন্ত ছবি বা PDF বাছুন।'}',
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('পরিচয় ও সনদ', 'Identity and credentials'),
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        Text(
          t(
            'প্রতিটি নথি খুলে তার অবস্থা দেখুন বা জমা দিন।',
            'Open a document to view its status or submit it.',
          ),
        ),
        for (final required in [true, false]) ...[
          if (checklist.any((d) => (d['required'] == true) == required)) ...[
            const SizedBox(height: 20),
            Text(
              required
                  ? t('আবশ্যক নথি', 'Required documents')
                  : t('ঐচ্ছিক নথি', 'Optional documents'),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            for (final d in checklist.where(
              (d) => (d['required'] == true) == required,
            ))
              Builder(
                builder: (context) {
                  final matching = documents.where(
                    (doc) => doc['type'] == d['type'],
                  );
                  final requested = matching
                      .where((doc) => doc['awaitingReupload'] == true)
                      .firstOrNull;
                  final document =
                      requested ??
                      matching
                          .where((doc) => doc['reviewStatus'] == d['state'])
                          .firstOrNull ??
                      matching.firstOrNull;
                  return DocumentStatusTile(
                    title: label(d),
                    state: requested != null ? 'REJECTED' : d['state'],
                    note: requested?['reviewNote']?.toString(),
                    hint: d['hintBn'] as String?,
                    camera: const [
                      'NID_FRONT',
                      'NID_BACK',
                      'SELFIE',
                    ].contains(d['type']),
                    english: english,
                    icon: d['type'] == 'SELFIE'
                        ? Icons.face_outlined
                        : Icons.description_outlined,
                    onPreview: document?['fileId'] is String
                        ? () => preview(context, document!)
                        : null,
                    onNext:
                        busy ||
                            (requested == null &&
                                (d['state'] == 'APPROVED' ||
                                    d['state'] == 'PENDING_REVIEW'))
                        ? null
                        : () => select(d['type'] as String),
                  );
                },
              ),
          ],
        ],
        if (checklist.isEmpty)
          Text(t('নথির তালিকা পাওয়া যায়নি।', 'No documents available.')),
      ],
    );
  }
}

class PartnerAccountSettings extends StatelessWidget {
  const PartnerAccountSettings({
    super.key,
    required this.english,
    required this.dashboard,
    required this.profile,
    required this.documents,
    required this.language,
    required this.signOut,
  });
  final bool english;
  final VoidCallback dashboard, profile, documents, language, signOut;
  String t(String bn, String en) => english ? en : bn;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget row(
      IconData icon,
      String title,
      String subtitle,
      VoidCallback tap,
    ) => ListTile(
      leading: Icon(icon, color: theme.colorScheme.primary),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: tap,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('অ্যাকাউন্ট ও সেটিংস', 'Account and settings'),
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: 20),
        Text(t('কর্মক্ষেত্র', 'Workspace'), style: theme.textTheme.titleLarge),
        Card(
          child: Column(
            children: [
              row(
                Icons.dashboard_outlined,
                t('ড্যাশবোর্ড', 'Dashboard'),
                t('কাজ ও অনলাইন অবস্থা', 'Work and availability'),
                dashboard,
              ),
              row(
                Icons.person_outline,
                t('পেশাগত প্রোফাইল', 'Professional profile'),
                t(
                  'পরিচিতি ও পেশাগত তথ্য',
                  'Introduction and professional details',
                ),
                profile,
              ),
              row(
                Icons.folder_outlined,
                t('পরিচয় ও সনদ', 'Identity and credentials'),
                t('নথি ও যাচাইয়ের অবস্থা', 'Documents and review status'),
                documents,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(t('পছন্দ', 'Preferences'), style: theme.textTheme.titleLarge),
        Card(
          child: row(
            Icons.language,
            t('ভাষা', 'Language'),
            english ? 'English' : 'বাংলা',
            language,
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: signOut,
          icon: const Icon(Icons.logout),
          label: Text(t('লগআউট', 'Sign out')),
        ),
      ],
    );
  }
}
