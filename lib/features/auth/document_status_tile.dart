import 'package:material_ui/material_ui.dart';

import '../../core/theme/partner_review_colors.dart';

/// A bordered document row with a separate preview and next-step action.
class DocumentStatusTile extends StatelessWidget {
  const DocumentStatusTile({
    super.key,
    required this.title,
    required this.state,
    required this.english,
    required this.icon,
    this.onPreview,
    this.onNext,
    this.note,
  });

  final String title;
  final Object? state;
  final bool english;
  final IconData icon;
  final VoidCallback? onPreview, onNext;
  final String? note;

  String t(String bn, String en) => english ? en : bn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor = PartnerReviewColors.of(context).forState(state);
    final actionStyle = IconButton.styleFrom(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    );
    final (label, statusIcon) = switch (state) {
      'APPROVED' ||
      'ACTIVE' => (t('অনুমোদিত', 'Approved'), Icons.verified_outlined),
      'PENDING_REVIEW' ||
      'PENDING_VERIFICATION' ||
      'PENDING' => (t('যাচাই চলছে', 'In review'), Icons.schedule_outlined),
      'REJECTED' => (
        t('সংশোধন প্রয়োজন', 'Changes requested'),
        Icons.error_outline,
      ),
      'SUSPENDED' => (t('স্থগিত', 'Suspended'), Icons.pause_circle_outline),
      _ => (t('জমা হয়নি', 'Not submitted'), Icons.upload_file_outlined),
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: BorderSide(color: statusColor.withValues(alpha: 0.55)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, color: statusColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(statusIcon, size: 16, color: statusColor),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          label,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: statusColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (note != null && note!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(note!, style: theme.textTheme.bodyMedium),
                  ],
                ],
              ),
            ),
            if (onPreview != null)
              IconButton(
                style: actionStyle,
                tooltip: t('নথি দেখুন', 'Preview document'),
                onPressed: onPreview,
                icon: const Icon(Icons.visibility_outlined),
              ),
            if (onNext != null)
              IconButton(
                style: actionStyle,
                tooltip: t('পরের ধাপে যান', 'Open next step'),
                onPressed: onNext,
                icon: const Icon(Icons.arrow_forward),
              ),
          ],
        ),
      ),
    );
  }
}

ButtonStyle documentButtonStyle() => FilledButton.styleFrom(
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
  minimumSize: const Size(48, 48),
);
