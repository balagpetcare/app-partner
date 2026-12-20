import 'package:material_ui/material_ui.dart';

import '../auth/partner_document_sections.dart';
import '../../core/theme/partner_review_colors.dart';

class PartnerReadinessPage extends StatelessWidget {
  const PartnerReadinessPage({
    super.key,
    required this.english,
    required this.missing,
    required this.open,
  });
  final bool english;
  final List<String> missing;
  final ValueChanged<String> open;
  String t(String bn, String en) => english ? en : bn;

  (String, String, IconData) detail(String code) => switch (code) {
    'PROFILE' => (
      t('নাম, বায়ো ও অভিজ্ঞতা', 'Name, biography and experience'),
      t('পেশাগত পরিচিতি পূরণ করুন', 'Complete your professional introduction'),
      Icons.badge_outlined,
    ),
    'AREA' => (
      t('সেবার এলাকা', 'Service areas'),
      t('যেখানে সেবা দেন তা বেছে নিন', 'Choose where you provide services'),
      Icons.map_outlined,
    ),
    'SERVICES' => (
      t('সেবা ও ফি', 'Services and fees'),
      t(
        'সেবা যোগ করে অনুমোদনের অবস্থা দেখুন',
        'Add services and check approval',
      ),
      Icons.medical_services_outlined,
    ),
    'VERIFICATION' => (
      t('পেশাগত অনুমোদন', 'Professional approval'),
      t('যাচাইয়ের অবস্থা দেখুন', 'Review your verification status'),
      Icons.verified_user_outlined,
    ),
    'ADMIN_PERMISSION' => (
      t('অ্যাডমিনের অনলাইন অনুমতি', 'Administrator online permission'),
      t(
        'অনুমতির জন্য অ্যাডমিনের সঙ্গে যোগাযোগ করুন।',
        'Contact your administrator for permission.',
      ),
      Icons.lock_outline,
    ),
    _ => (
      code.startsWith('DOCUMENT:')
          ? partnerDocumentName(code.substring(9), english)
          : code,
      t('জমা দিন বা যাচাইয়ের অবস্থা দেখুন', 'Submit or view review status'),
      Icons.description_outlined,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reviewColors = PartnerReviewColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t('অনলাইন হওয়ার প্রস্তুতি', 'Online preparation')),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Icon(
                  missing.isEmpty
                      ? Icons.check_circle_outline
                      : Icons.assignment_outlined,
                  color: theme.colorScheme.primary,
                  size: 32,
                ),
                const SizedBox(height: 8),
                Text(
                  missing.isEmpty
                      ? t('অনলাইন হওয়ার জন্য প্রস্তুত', 'Ready to go online')
                      : t(
                          'বাকি কাজগুলো সম্পন্ন করুন',
                          'Complete the remaining steps',
                        ),
                  style: theme.textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  missing.isEmpty
                      ? t(
                          'ড্যাশবোর্ডে ফিরে অনলাইন চালু করুন।',
                          'Return to the dashboard to go online.',
                        )
                      : t(
                          'প্রতিটি ধাপ খুলে তথ্য দিন অথবা যাচাইয়ের অবস্থা দেখুন। অনুমোদনের পর অনলাইন চালু করা যাবে।',
                          'Open each step to enter information or review its status. You can go online after approval.',
                        ),
                ),
                const SizedBox(height: 20),
                if (missing.isNotEmpty)
                  Card(
                    child: Column(
                      children: [
                        for (final code in missing)
                          ListTile(
                            leading: Icon(
                              detail(code).$3,
                              color: code == 'VERIFICATION'
                                  ? reviewColors.pending
                                  : reviewColors.missing,
                            ),
                            title: Text(detail(code).$1),
                            subtitle: Text(detail(code).$2),
                            trailing: code == 'ADMIN_PERMISSION'
                                ? null
                                : const Icon(Icons.chevron_right),
                            onTap: code == 'ADMIN_PERMISSION'
                                ? null
                                : () => open(code),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(t('ড্যাশবোর্ডে ফিরুন', 'Return to dashboard')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
