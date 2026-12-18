import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart' show publicMediaImage;

import '../../core/network/partner_api.dart';

class ProfessionalProfileOverview extends StatelessWidget {
  const ProfessionalProfileOverview({
    super.key,
    required this.profile,
    required this.api,
    required this.english,
    required this.open,
  });

  final Json profile;
  final PartnerApi api;
  final bool english;
  final ValueChanged<String> open;
  String t(String bn, String en) => english ? en : bn;

  Widget media(String key, {required Widget fallback}) {
    final path = (profile[key] as Map?)?['url'];
    if (path is! String ||
        !RegExp(r'^/api/mobile/uploads/[a-zA-Z0-9_-]+$').hasMatch(path)) {
      return fallback;
    }
    return Image(
      image: publicMediaImage(Uri.parse(api.baseUrl).resolve(path).toString()),
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback,
    );
  }

  Widget section(
    BuildContext context,
    String title,
    List<(String, IconData, String, String)> rows,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(title, style: theme.textTheme.titleLarge),
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final row in rows)
                ListTile(
                  leading: Icon(row.$2, color: theme.colorScheme.primary),
                  title: Text(row.$3),
                  subtitle: Text(row.$4),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => open(row.$1),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final name = profile['displayName']?.toString() ?? '';
    final bio = profile['bio']?.toString() ?? '';
    final percent = (profile['completeness'] as Map?)?['percent'] as num? ?? 0;
    String count(String key) =>
        ((profile[key] as List?)?.length ?? 0).toString();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: AspectRatio(
            aspectRatio: 2.8,
            child: media(
              'cover',
              fallback: ColoredBox(
                color: colors.primaryContainer,
                child: Center(
                  child: Icon(
                    Icons.landscape_outlined,
                    color: colors.onPrimaryContainer,
                    size: 32,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ClipOval(
              child: SizedBox.square(
                dimension: 64,
                child: media(
                  'photo',
                  fallback: ColoredBox(
                    color: colors.surfaceContainerHighest,
                    child: Icon(
                      Icons.person_outline,
                      color: colors.onSurfaceVariant,
                      size: 32,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? t('আপনার প্রোফাইল', 'Your profile') : name,
                    style: theme.textTheme.titleLarge,
                  ),
                  Text(
                    t('পেশাগত পরিচিতি', 'Professional profile'),
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('প্রোফাইল সম্পূর্ণতা', 'Profile completeness'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: (percent / 100).clamp(0, 1).toDouble(),
                ),
                const SizedBox(height: 4),
                Text('${percent.round()}%', style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        section(context, t('পরিচিতি', 'Introduction'), [
          (
            'bio',
            Icons.badge_outlined,
            t('নাম ও বায়ো', 'Name and biography'),
            bio.isEmpty
                ? t('পরিচিতি যোগ করুন', 'Add an introduction')
                : t('পরিচিতি সম্পাদনা করুন', 'Edit introduction'),
          ),
          (
            'photo',
            Icons.account_circle_outlined,
            t('প্রোফাইল ছবি', 'Profile photo'),
            t('ছবি ও অনুমোদনের অবস্থা', 'Photo and review status'),
          ),
          (
            'cover',
            Icons.image_outlined,
            t('কভার ছবি', 'Cover photo'),
            t('কভার ও অনুমোদনের অবস্থা', 'Cover and review status'),
          ),
        ]),
        const SizedBox(height: 24),
        section(context, t('পেশাগত তথ্য', 'Professional details'), [
          (
            'education',
            Icons.school_outlined,
            t('শিক্ষাগত যোগ্যতা', 'Education'),
            '${count('education')} · ${t('ডিগ্রি', 'degrees')}',
          ),
          (
            'experience',
            Icons.work_outline,
            t('কর্ম অভিজ্ঞতা', 'Work experience'),
            '${count('experiences')} · ${t('অভিজ্ঞতার তথ্য', 'entries')}',
          ),
          (
            'languages',
            Icons.translate,
            t('ভাষা', 'Languages'),
            (profile['languages'] as List? ?? []).join(', ').isEmpty
                ? t('ভাষা যোগ করুন', 'Add languages')
                : (profile['languages'] as List).join(', '),
          ),
          (
            'specialities',
            Icons.medical_information_outlined,
            t('বিশেষজ্ঞতা', 'Specialities'),
            t('বিশেষজ্ঞতার তালিকা', 'Areas of expertise'),
          ),
          (
            'addresses',
            Icons.location_on_outlined,
            t('কর্মস্থল ও ঠিকানা', 'Workplace and addresses'),
            t('ঠিকানার তথ্য পরিচালনা করুন', 'Manage address details'),
          ),
        ]),
        const SizedBox(height: 24),
        section(context, t('সেবা ও গোপনীয়তা', 'Services and privacy'), [
          (
            'services',
            Icons.medical_services_outlined,
            t('সেবা ও ফি', 'Services and fees'),
            t('ক্যাটালগ ও মূল্য পরিচালনা করুন', 'Manage catalog and pricing'),
          ),
          (
            'areas',
            Icons.map_outlined,
            t('সেবার এলাকা', 'Service areas'),
            t('জেলা ও সেবার পরিসর', 'Districts and coverage'),
          ),
          (
            'visibility',
            Icons.visibility_outlined,
            t('গ্রাহককে তথ্য দেখানো', 'Customer visibility'),
            t('কোন তথ্য দেখাবেন বেছে নিন', 'Choose visible information'),
          ),
        ]),
      ],
    );
  }
}
