import 'package:material_ui/material_ui.dart';

import '../auth/partner_document_sections.dart';
import '../technician/theme/technician_theme.dart';
import '../../core/theme/partner_review_colors.dart';

/// A05 — what still stands between an applicant and going online.
///
/// The server reports the codes that are still missing, not the ones that are done, so a step is finished exactly when
/// its code is absent from that list. Nothing is added to the list here: a step the server does not know about would be
/// a chore invented for the applicant.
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

  String digits(String value) => english
      ? value
      : value.replaceAllMapped(
          RegExp('[0-9]'),
          (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)],
        );

  /// The steps always checked, in the order they are worked through. Documents and the administrator's permission are
  /// reported by the server only when they are outstanding, so they are appended to whatever the server sent.
  List<String> get _steps {
    const fixed = ['VERIFICATION', 'PROFILE', 'AREA', 'SERVICES'];
    final extras = missing
        .where((code) => !fixed.contains(code))
        .toSet()
        .toList();
    return [...fixed, ...extras];
  }

  bool _done(String code) => !missing.contains(code);

  (String, String, IconData) detail(String code) => switch (code) {
    'PROFILE' => (
      t('প্রোফাইল', 'Profile'),
      t('নাম, বায়ো ও অভিজ্ঞতা', 'Name, biography and experience'),
      Icons.badge_outlined,
    ),
    'AREA' => (
      t('সেবা এলাকা', 'Service areas'),
      t('যেখানে সেবা দেন তা বেছে নিন', 'Choose where you provide services'),
      Icons.map_outlined,
    ),
    'SERVICES' => (
      t('প্রজনন সেবা ও দাম', 'Breeding services and fees'),
      t(
        'সেবা যোগ করে অনুমোদনের অবস্থা দেখুন',
        'Add services and check approval',
      ),
      Icons.medical_services_outlined,
    ),
    'VERIFICATION' => (
      t('পরিচয় ও সনদ', 'Identity and papers'),
      t('যাচাইয়ের অবস্থা দেখুন', 'Review your verification status'),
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
      t('জমা দিন বা যাচাইয়ের অবস্থা দেখুন', 'Submit or view review status'),
      Icons.description_outlined,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reviewColors = PartnerReviewColors.of(context);
    final steps = _steps;
    final doneCount = steps.where(_done).length;
    final reviewPending = !_done('VERIFICATION');
    final next = steps.where((code) => !_done(code)).firstOrNull;
    final warning = theme.colorScheme.error;
    // The technician workspace paints its own header; everyone else keeps the app's primary.
    final headerColor =
        theme.extension<TechnicianColors>()?.header ?? theme.colorScheme.primary;
    final box = BoxDecoration(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: theme.dividerColor),
    );
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(t('কাজ শুরুর প্রস্তুতি', 'Before you start work')),
            Text(
              t(
                '${digits('${steps.length}')}টির মধ্যে '
                    '${digits('$doneCount')}টি শেষ',
                '${digits('$doneCount')} of ${digits('${steps.length}')} done',
              ),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                  decoration: BoxDecoration(
                    color: headerColor,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        reviewPending
                            ? t('আবেদন যাচাই চলছে', 'Application under review')
                            : t('আবেদন অনুমোদিত', 'Application approved'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        next == null
                            ? t(
                                'সব কাজ শেষ। ড্যাশবোর্ড থেকে অনলাইন চালু করুন।',
                                'Everything is done. Go online from the dashboard.',
                              )
                            : t(
                                'আর '
                                    '${digits('${steps.length - doneCount}')}টি '
                                    'কাজ শেষ করলেই অনলাইনে যেতে পারবেন।',
                                'Finish '
                                    '${digits('${steps.length - doneCount}')} more '
                                    'steps to go online.',
                              ),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onPrimary.withValues(
                            alpha: 0.85,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          for (var i = 0; i < steps.length; i++) ...[
                            if (i > 0) const SizedBox(width: 6),
                            Expanded(
                              child: Container(
                                height: 5,
                                decoration: BoxDecoration(
                                  color: i < doneCount
                                      ? theme.colorScheme.onPrimary
                                      : theme.colorScheme.onPrimary.withValues(
                                          alpha: 0.30,
                                        ),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  decoration: box,
                  child: Column(
                    children: [
                      for (var i = 0; i < steps.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: theme.dividerColor),
                        Builder(
                          builder: (context) {
                            final code = steps[i];
                            final done = _done(code);
                            final detailRow = detail(code);
                            final tappable = code != 'ADMIN_PERMISSION';
                            final mark = done
                                ? theme.colorScheme.primary
                                : warning;
                            return InkWell(
                              onTap: tappable ? () => open(code) : null,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: mark.withValues(alpha: 0.14),
                                      ),
                                      child: Icon(
                                        done ? Icons.check : Icons.schedule,
                                        size: 20,
                                        color: mark,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            detailRow.$1,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            done
                                                ? t('সম্পন্ন', 'Done')
                                                : detailRow.$2,
                                            style: theme.textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (tappable)
                                      Icon(
                                        Icons.chevron_right,
                                        color: theme.hintColor,
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                if (next != null)
                  FilledButton(
                    onPressed: () => open(next),
                    child: Text(
                      t(
                        '${detail(next).$1} সম্পন্ন করুন',
                        'Complete: ${detail(next).$1}',
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(t('ড্যাশবোর্ডে ফিরুন', 'Return to dashboard')),
                ),
                if (missing.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    t(
                      'সব ধাপ শেষ হলে ড্যাশবোর্ড থেকে অনলাইন চালু করা যাবে।',
                      'Once every step is done you can go online from the dashboard.',
                    ),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: reviewColors.missing,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
