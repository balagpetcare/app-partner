import 'package:material_ui/material_ui.dart';

import 'telemed_push.dart';

class PraniNotification {
  const PraniNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.createdAt,
    required this.read,
    required this.metadata,
  });

  final String id, title, body, type;
  final DateTime? createdAt;
  final bool read;
  final Map<String, dynamic> metadata;

  String? contextLabel(bool english) {
    final species = switch (metadata['species']) {
      'cat' => english ? 'Cat' : 'বিড়াল',
      'dog' => english ? 'Dog' : 'কুকুর',
      'rabbit' => english ? 'Rabbit' : 'খরগোশ',
      'bird' => english ? 'Pet bird' : 'পোষা পাখি',
      'reptile' => english ? 'Reptile' : 'সরীসৃপ',
      'other_pet' => english ? 'Other pets' : 'অন্যান্য পোষা প্রাণী',
      _ => null,
    };
    if (species != null) return species;
    if (metadata['track'] == 'CATTLE_GOAT')
      return english ? 'Cattle and goats' : 'গরু ও ছাগল';
    if (metadata['track'] == 'POULTRY_DUCK')
      return english ? 'Poultry and ducks' : 'পোল্ট্রি ও হাঁস';
    final document = switch (metadata['documentType']) {
      'NID_FRONT' =>
        english ? 'National ID front' : 'জাতীয় পরিচয়পত্রের সামনের অংশ',
      'NID_BACK' =>
        english ? 'National ID back' : 'জাতীয় পরিচয়পত্রের পেছনের অংশ',
      'DEGREE_CERTIFICATE' => english ? 'Degree certificate' : 'ডিগ্রির সনদ',
      'BVC_CERTIFICATE' => english ? 'BVC certificate' : 'বিভিসি সনদ',
      'TRAINING_CERTIFICATE' =>
        english ? 'Training certificate' : 'প্রশিক্ষণের সনদ',
      'EXPERIENCE_PROOF' || 'PET_EXPERIENCE_CERTIFICATE' =>
        english ? 'Experience certificate' : 'অভিজ্ঞতার সনদ',
      'PET_PRACTICE_PROOF' =>
        english ? 'Practice proof' : 'প্র্যাকটিসের প্রমাণ',
      'PET_CLINIC_PHOTO' => english ? 'Clinic photo' : 'ক্লিনিকের ছবি',
      _ => null,
    };
    if (document != null) return document;
    final title = metadata['serviceTitle'];
    return title is String && title.isNotEmpty ? title : null;
  }

  String displayTitle(bool english) {
    if (!english) return title;
    return const {
          'যাচাই অনুমোদিত': 'Verification approved',
          'যাচাইয়ের সিদ্ধান্ত': 'Verification decision',
          'সংশোধন প্রয়োজন': 'Changes requested',
          'সেবা অনুমোদিত': 'Service approved',
          'সেবার যাচাই সিদ্ধান্ত': 'Service review decision',
          'জরুরি পরামর্শের অনুরোধ': 'Urgent consultation request',
          'পরামর্শের সময় হয়েছে': 'Consultation time',
          'টাকা ওয়ালেটে ফেরত এসেছে': 'Refund credited to wallet',
          'ওয়ালেটে টাকা যোগ হয়েছে': 'Wallet recharged',
          'ডাক্তার অনুরোধ গ্রহণ করেছেন': 'Doctor accepted the request',
        }[title] ??
        title;
  }

  String displayBody(bool english) {
    if (!english) return body;
    return const {
          'আপনার জমা দেওয়া তথ্য অনুমোদিত হয়েছে।':
              'Your submitted information has been approved.',
          'আপনার যাচাইয়ের অবস্থা পরিবর্তিত হয়েছে।':
              'Your verification status has changed.',
          'আপনার সেবা অনুমোদিত হয়েছে।': 'Your service has been approved.',
          'আপনার সেবার যাচাইয়ের অবস্থা পরিবর্তিত হয়েছে।':
              'Your service review status has changed.',
          'একটি নতুন জরুরি অনুরোধ এসেছে। টেলিমেডিসিন খুলুন।':
              'A new urgent request has arrived. Open telemedicine.',
          'পরামর্শের টাকা আপনার ওয়ালেটে যোগ হয়েছে।': 'Your consultation fee was credited to your wallet.',
          'আপনার রিচার্জ সফল হয়েছে।': 'Your recharge was successful.',
          'আপনার পরামর্শের অনুরোধের অবস্থা দেখতে অ্যাপ খুলুন।': 'Open the app to view your consultation.',
          'নির্ধারিত পরামর্শে যোগ দিতে অ্যাপ খুলুন।':
              'Open the app to join your scheduled consultation.',
        }[body] ??
        body;
  }

  String? subjectLabel(bool english) =>
      switch (metadata['subject']?.toString()) {
        'document' => english ? 'Document' : 'নথি',
        'service' => english ? 'Service' : 'সেবা',
        'location' => english ? 'Service area' : 'সেবার এলাকা',
        'qualification' => english ? 'Qualification' : 'যোগ্যতা',
        'application' => english ? 'Application' : 'আবেদন',
        'profile' => english ? 'Profile' : 'প্রোফাইল',
        'media' => english ? 'Service media' : 'সেবার ছবি বা ভিডিও',
        _ => null,
      };

  String? statusLabel(bool english) {
    final action = metadata['action']?.toString();
    return switch (action) {
      'approve' || 'reactivate' => english ? 'Approved' : 'অনুমোদিত',
      'request_changes' => english ? 'Changes requested' : 'সংশোধন প্রয়োজন',
      'reject' => english ? 'Rejected' : 'প্রত্যাখ্যাত',
      'suspend' => english ? 'Suspended' : 'স্থগিত',
      _ => null,
    };
  }

  factory PraniNotification.fromJson(Map<dynamic, dynamic> json) =>
      PraniNotification(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        body: json['body']?.toString() ?? '',
        type: json['type']?.toString() ?? '',
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '')
            ?.toLocal(),
        read: json['readAt'] != null,
        metadata: json['metadata'] is Map
            ? Map<String, dynamic>.from(json['metadata'] as Map)
            : {},
      );

  IconData get icon {
    final kind =
        '${metadata['kind']} ${metadata['alertType']} ${metadata['event']} ${metadata['subject']} $type $title'
            .toLowerCase();
    if (kind.contains('urgent') ||
        kind.contains('instant') ||
        kind.contains('জরুরি'))
      return Icons.emergency_outlined;
    if (kind.contains('appointment') ||
        kind.contains('consultation') ||
        kind.contains('পরামর্শ'))
      return Icons.event_outlined;
    if (kind.contains('chat') ||
        kind.contains('message') ||
        kind.contains('বার্তা'))
      return Icons.chat_bubble_outline;
    if (kind.contains('payment') ||
        kind.contains('wallet') ||
        kind.contains('পেমেন্ট'))
      return Icons.account_balance_wallet_outlined;
    if (kind.contains('support') || kind.contains('সাপোর্ট'))
      return Icons.support_agent_outlined;
    if (kind.contains('vaccin') || kind.contains('টিকা'))
      return Icons.vaccines_outlined;
    if (kind.contains('coverage') || kind.contains('কভারেজ') || kind.contains('location'))
      return Icons.location_on_outlined;
    if (kind.contains('document') ||
        kind.contains('verification') ||
        kind.contains('যাচাই'))
      return Icons.verified_user_outlined;
    if (kind.contains('service') || kind.contains('সেবা'))
      return Icons.medical_services_outlined;
    if (kind.contains('review') || kind.contains('complaint'))
      return Icons.rate_review_outlined;
    return Icons.notifications_none;
  }

  String time(bool english) {
    final d = createdAt;
    if (d == null) return english ? 'Time unavailable' : 'সময় পাওয়া যায়নি';
    final now = DateTime.now();
    final today =
        d.year == now.year && d.month == now.month && d.day == now.day;
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final isYesterday =
        d.year == yesterday.year &&
        d.month == yesterday.month &&
        d.day == yesterday.day;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    const bnMonths = [
      'জানু',
      'ফেব্রু',
      'মার্চ',
      'এপ্রিল',
      'মে',
      'জুন',
      'জুলাই',
      'আগস্ট',
      'সেপ্টে',
      'অক্টো',
      'নভে',
      'ডিসে',
    ];
    final clock =
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final day = today
        ? (english ? 'Today' : 'আজ')
        : isYesterday
        ? (english ? 'Yesterday' : 'গতকাল')
        : '${d.day} ${(english ? months : bnMonths)[d.month - 1]} ${d.year}';
    final result = '$day · $clock';
    if (english) return result;
    return result.replaceAllMapped(
      RegExp(r'[0-9]'),
      (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)],
    );
  }
}

class PraniNotificationTile extends StatelessWidget {
  const PraniNotificationTile({
    super.key,
    required this.item,
    required this.english,
    required this.onOpen,
  });
  final PraniNotification item;
  final bool english;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: colors.primaryContainer,
                foregroundColor: colors.onPrimaryContainer,
                child: Icon(item.icon),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.displayTitle(english),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: item.read
                            ? FontWeight.w500
                            : FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.displayBody(english),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${item.time(english)}${item.read ? '' : (english ? ' · Unread' : ' · অপঠিত')}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

class PraniNotificationDetail extends StatelessWidget {
  const PraniNotificationDetail({
    super.key,
    required this.item,
    required this.english,
    this.onAction,
  });
  final PraniNotification item;
  final bool english;
  final ValueChanged<PraniNotification>? onAction;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          english ? 'Notification' : 'নোটিফিকেশন',
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        backgroundColor: colors.primaryContainer,
                        foregroundColor: colors.onPrimaryContainer,
                        child: Icon(item.icon),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        item.displayTitle(english),
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        item.time(english),
                        style: theme.textTheme.labelLarge,
                      ),
                      if (item.subjectLabel(english) case final subject?) ...[
                        const SizedBox(height: 8),
                        Text(subject, style: theme.textTheme.titleSmall),
                      ],
                      if (item.contextLabel(english) case final subject?) ...[
                        const SizedBox(height: 4),
                        Text(subject, style: theme.textTheme.bodyMedium),
                      ],
                      if (item.statusLabel(english) case final status?) ...[
                        const SizedBox(height: 12),
                        Chip(label: Text(status)),
                      ],
                      const Divider(height: 32),
                      Text(
                        item.displayBody(english),
                        style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                      ),
                      if (onAction != null && ['wallet_refund', 'wallet_topup', 'consultation_accepted'].contains(item.metadata['kind'])) ...[
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            onAction!(item);
                          },
                          icon: Icon(item.metadata['kind'] == 'consultation_accepted' ? Icons.event_outlined : Icons.account_balance_wallet_outlined),
                          label: Text(item.metadata['kind'] == 'consultation_accepted'
                            ? (english ? 'Open consultation' : 'পরামর্শ খুলুন')
                            : (english ? 'Open wallet' : 'ওয়ালেট খুলুন')),
                        ),
                      ],
                      if (item.metadata['kind'] == 'telemed_appointment') ...[
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            TelemedPush.open(
                              const TelemedLink(TelemedLinkTarget.appointments),
                            );
                          },
                          icon: const Icon(Icons.event_outlined),
                          label: Text(
                            english
                                ? 'Open appointments'
                                : 'অ্যাপয়েন্টমেন্ট খুলুন',
                          ),
                        ),
                      ],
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
}

/// Opens only an authenticated, owner-scoped notification returned by the API.
Future<void> openPraniNotification({
  required BuildContext context,
  required String id,
  required bool english,
  required Future<Map<String, dynamic>> Function(String id) fetch,
  required Future<void> Function(String id) markRead,
  ValueChanged<PraniNotification>? onAction,
}) async {
  try {
    final result = await fetch(id);
    final raw = result['notification'];
    if (raw is! Map) throw const FormatException('Invalid notification');
    final item = PraniNotification.fromJson(raw);
    if (!context.mounted) return;
    final page = Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PraniNotificationDetail(item: item, english: english, onAction: onAction),
      ),
    );
    if (!item.read) await markRead(id);
    await page;
  } catch (_) {
    if (context.mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            english
                ? 'Could not load or update this notification.'
                : 'নোটিফিকেশন আনা বা হালনাগাদ করা যায়নি।',
          ),
        ),
      );
  }
}
