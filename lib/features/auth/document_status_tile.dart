import 'package:material_ui/material_ui.dart';

import '../../core/theme/partner_review_colors.dart';

/// A document row: the state mark on the left, what the paper is in the middle, and the one action that advances it
/// on the right.
///
/// The mark carries the state by shape as well as colour — a tick for accepted, a clock for in review, a warning for
/// changes requested — so the row still reads for someone who cannot tell the green from the amber.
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
    this.hint,
    this.camera = false,
  });

  final String title;
  final Object? state;
  final bool english;
  final IconData icon;
  final VoidCallback? onPreview, onNext;
  final String? note;

  /// What the paper should show. Shown under the title until the paper is accepted.
  final String? hint;

  /// True for the papers the camera captures, so the action says what it will open.
  final bool camera;

  String t(String bn, String en) => english ? en : bn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor = PartnerReviewColors.of(context).forState(state);
    final (label, statusIcon) = switch (state) {
      'APPROVED' || 'ACTIVE' => (t('অনুমোদিত', 'Approved'), Icons.check),
      'PENDING_REVIEW' ||
      'PENDING_VERIFICATION' ||
      'PENDING' => (t('যাচাই চলছে', 'In review'), Icons.schedule),
      'REJECTED' => (
        t('সংশোধন প্রয়োজন', 'Changes requested'),
        Icons.priority_high,
      ),
      'SUSPENDED' => (t('স্থগিত', 'Suspended'), Icons.pause),
      _ => (t('জমা হয়নি', 'Not submitted'), Icons.upload_file_outlined),
    };
    final approved = state == 'APPROVED' || state == 'ACTIVE';
    // The word is always written: the mark's colour and shape are a reading aid, never the only record of the state.
    final caption = note != null && note!.isNotEmpty
        ? note!
        : (approved ? label : (hint ?? label));
    final action = approved
        ? (onPreview == null ? null : t('দেখুন', 'View'))
        : camera
        ? t('ছবি তুলুন', 'Capture')
        : t('যোগ করুন', 'Add');
    final actionCallback = approved ? onPreview : onNext;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: statusColor.withValues(alpha: 0.14),
            ),
            child: Icon(
              approved ? statusIcon : icon,
              size: 22,
              color: statusColor,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(caption, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          if (action != null && actionCallback != null) ...[
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: actionCallback,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(64, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                foregroundColor: theme.colorScheme.primary,
                side: BorderSide(color: theme.colorScheme.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(action, style: theme.textTheme.labelLarge),
            ),
          ],
        ],
      ),
    );
  }
}

ButtonStyle documentButtonStyle() => FilledButton.styleFrom(
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
  minimumSize: const Size(48, 48),
);
