/// Status, notice, straw and state widgets shared by every technician screen.
///
/// Meaning is never carried by colour alone: every chip pairs its colour with a word, every notice pairs the amber
/// with a triangle, and the straw indicator names its bull in text next to the marks.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_format.dart';
import '../theme/technician_theme.dart';

/// Chip colours for one status. The words are the workspace's own, not the enum's.
class StatusStyle {
  const StatusStyle(this.bn, this.en, this.background, this.foreground, this.icon);
  final String bn;
  final String en;
  final Color background;
  final Color foreground;
  final IconData icon;
}

String requestStatusBn(String status) => switch (status) {
  'PENDING' => 'নতুন',
  'ACCEPTED' => 'গৃহীত',
  'ON_THE_WAY' => 'রওনায়',
  'ARRIVED' => 'পৌঁছেছেন',
  'IN_PROGRESS' => 'চলছে',
  'COMPLETED' => 'সম্পন্ন',
  'DECLINED' => 'গ্রহণ করা হয়নি',
  'CANCELLED' => 'বাতিল',
  _ => 'অজানা',
};

String requestStatusEn(String status) => switch (status) {
  'PENDING' => 'New',
  'ACCEPTED' => 'Accepted',
  'ON_THE_WAY' => 'On the way',
  'ARRIVED' => 'Arrived',
  'IN_PROGRESS' => 'In progress',
  'COMPLETED' => 'Completed',
  'DECLINED' => 'Declined',
  'CANCELLED' => 'Cancelled',
  _ => 'Unknown',
};

String paymentStatusBn(String status) => switch (status) {
  'CASH_PAID' => 'নগদ পেয়েছি',
  'MANUAL_PAID' => 'পরিশোধিত',
  'DUE' => 'বাকি',
  'REFUNDED' => 'ফেরত',
  'UNPAID' => 'বাকি',
  _ => 'অজানা',
};

String paymentStatusEn(String status) => switch (status) {
  'CASH_PAID' => 'Cash received',
  'MANUAL_PAID' => 'Paid',
  'DUE' => 'Due',
  'REFUNDED' => 'Refunded',
  'UNPAID' => 'Due',
  _ => 'Unknown',
};

class TechnicianStatusChip extends StatelessWidget {
  const TechnicianStatusChip({super.key, required this.label, this.tone = ChipTone.neutral, this.icon});

  /// Builds the chip from a request status, in the current language.
  factory TechnicianStatusChip.request(String status, {required bool english}) {
    return TechnicianStatusChip(
      label: english ? requestStatusEn(status) : requestStatusBn(status),
      tone: switch (status) {
        'COMPLETED' => ChipTone.success,
        'PENDING' => ChipTone.info,
        'ACCEPTED' || 'ON_THE_WAY' || 'ARRIVED' || 'IN_PROGRESS' => ChipTone.warning,
        'DECLINED' || 'CANCELLED' => ChipTone.neutral,
        _ => ChipTone.neutral,
      },
      icon: switch (status) {
        'COMPLETED' => Icons.check_circle_outline,
        'PENDING' => Icons.fiber_new_outlined,
        'CANCELLED' || 'DECLINED' => Icons.block_outlined,
        _ => Icons.schedule_outlined,
      },
    );
  }

  final String label;
  final ChipTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = TechnicianColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (background, foreground) = switch (tone) {
      ChipTone.success => (colors.successContainer, colors.onSuccessContainer),
      ChipTone.info => (TelemedTokens.infoContainer, TelemedTokens.onInfoContainer),
      ChipTone.warning => (TelemedTokens.warningContainer, TelemedTokens.onWarningContainer),
      ChipTone.danger => (colors.dangerContainer, scheme.error),
      ChipTone.neutral => (colors.neutralContainer, colors.onNeutralContainer),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: foreground),
          ),
        ],
      ),
    );
  }
}

enum ChipTone { success, info, warning, danger, neutral }

/// An amber strip that explains something the technician must know before acting.
class TechnicianNotice extends StatelessWidget {
  const TechnicianNotice({
    super.key,
    required this.text,
    this.tone = NoticeTone.warning,
    this.icon,
    this.action,
  });

  final String text;
  final NoticeTone tone;
  final IconData? icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = TechnicianColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (background, foreground, defaultIcon) = switch (tone) {
      NoticeTone.warning => (
        TelemedTokens.warningContainer,
        TelemedTokens.onWarningContainer,
        Icons.warning_amber_rounded,
      ),
      NoticeTone.info => (TelemedTokens.infoContainer, TelemedTokens.onInfoContainer, Icons.info_outline),
      NoticeTone.danger => (colors.dangerContainer, scheme.error, Icons.error_outline),
      NoticeTone.success => (colors.successContainer, colors.onSuccessContainer, Icons.check_circle_outline),
    };
    return Container(
      padding: const EdgeInsets.all(TelemedTokens.spaceMD),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? defaultIcon, size: 20, color: foreground),
          const SizedBox(width: TelemedTokens.spaceSM),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: TextStyle(fontSize: 14, height: 1.45, color: foreground)),
                if (action != null) ...[
                  const SizedBox(height: TelemedTokens.spaceSM),
                  action!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum NoticeTone { warning, info, danger, success }

/// One straw, one mark. Capped at [maxMarks] so a shelf of three hundred does not draw three hundred rectangles.
///
/// The bull's name and the count are always written out: the marks are a reading aid, never the only record of how
/// many straws there are, and a screen reader gets the count as a sentence.
class StrawIndicator extends StatelessWidget {
  const StrawIndicator({
    super.key,
    required this.bullLabel,
    required this.count,
    this.bullCode,
    this.maxMarks = 30,
    this.markHeight = 16,
    this.caption,
    this.format = const TechnicianFormat(english: false),
  });

  final String bullLabel;
  final int count;
  final String? bullCode;
  final int maxMarks;
  final double markHeight;
  final String? caption;

  /// The workspace is Bengali-first, so the default writes Bengali digits; an English-mode screen passes its own.
  final TechnicianFormat format;

  @override
  Widget build(BuildContext context) {
    final colors = TechnicianColors.of(context);
    final ink = colors.strawFor(bullCode);
    final shown = count.clamp(0, maxMarks);
    final remaining = count - shown;
    final semantics = count == 1
        ? '$bullLabel: ${format.digits('1')} straw'
        : '$bullLabel: ${format.digits('$count')} straws';
    return Semantics(
      label: semantics,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 2,
                  runSpacing: 2,
                  children: [
                    for (var i = 0; i < shown; i++)
                      Container(
                        width: 3,
                        height: markHeight,
                        decoration: BoxDecoration(
                          color: ink,
                          borderRadius: BorderRadius.circular(1.5),
                        ),
                      ),
                    if (remaining > 0)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          '+${format.digits('$remaining')}',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: TelemedTokens.spaceSM),
              ExcludeSemantics(
                child: Text(
                  '$bullLabel ${format.digits('$count')}',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ink),
                ),
              ),
            ],
          ),
          if (caption != null) ...[
            const SizedBox(height: 2),
            Text(caption!, style: TechnicianText.helper.copyWith(color: Theme.of(context).hintColor)),
          ],
        ],
      ),
    );
  }
}

/// A step counter over a multi-step flow: `ধাপ ২ / ৩`, with a bar.
class StepProgressHeader extends StatelessWidget {
  const StepProgressHeader({
    super.key,
    required this.step,
    required this.total,
    required this.title,
  });

  final int step;
  final int total;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TechnicianText.screenTitle.copyWith(color: theme.colorScheme.onSurface),
        ),
        const SizedBox(height: TelemedTokens.spaceSM),
        ClipRRect(
          borderRadius: BorderRadius.circular(TelemedTokens.radiusPill),
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : (step / total).clamp(0, 1),
            minHeight: 6,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
          ),
        ),
      ],
    );
  }
}

/// A grey block that holds the shape of the row that is still loading.
class TechnicianSkeleton extends StatefulWidget {
  const TechnicianSkeleton({super.key, this.height = 14, this.width, this.radius = 6});

  final double height;
  final double? width;
  final double radius;

  @override
  State<TechnicianSkeleton> createState() => _TechnicianSkeletonState();
}

class _TechnicianSkeletonState extends State<TechnicianSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.surfaceContainerHighest;
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 1).animate(_controller),
      child: Container(
        height: widget.height,
        width: widget.width,
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// The default loading state: a few skeleton rows, never a blank screen.
class TechnicianLoadingList extends StatelessWidget {
  const TechnicianLoadingList({super.key, this.rows = 4});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < rows; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: TelemedTokens.spaceLG),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                TechnicianSkeleton(height: 18, width: 180),
                SizedBox(height: TelemedTokens.spaceSM),
                TechnicianSkeleton(height: 14),
                SizedBox(height: 6),
                TechnicianSkeleton(height: 14, width: 220),
              ],
            ),
          ),
      ],
    );
  }
}

/// Nothing here yet — with the one action that would change that, when there is one.
class TechnicianEmpty extends StatelessWidget {
  const TechnicianEmpty({super.key, required this.title, this.body, this.icon, this.action});

  final String title;
  final String? body;
  final IconData? icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: TelemedTokens.spaceXXL),
      child: Column(
        children: [
          Icon(icon ?? Icons.inbox_outlined, size: 44, color: theme.hintColor),
          const SizedBox(height: TelemedTokens.spaceMD),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
          ),
          if (body != null) ...[
            const SizedBox(height: TelemedTokens.spaceXS),
            Text(
              body!,
              textAlign: TextAlign.center,
              style: TechnicianText.body.copyWith(color: theme.hintColor),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: TelemedTokens.spaceLG),
            action!,
          ],
        ],
      ),
    );
  }
}

/// A failed load, with the one thing that helps: try again.
class TechnicianErrorState extends StatelessWidget {
  const TechnicianErrorState({super.key, required this.message, required this.onRetry, this.retryLabel = 'আবার চেষ্টা করুন'});

  final String message;
  final VoidCallback onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: TelemedTokens.spaceXXL),
        child: Column(
          children: [
            Icon(Icons.cloud_off_outlined, size: 44, color: theme.colorScheme.error),
            const SizedBox(height: TelemedTokens.spaceMD),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TechnicianText.body.copyWith(color: theme.colorScheme.onSurface),
            ),
            const SizedBox(height: TelemedTokens.spaceLG),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(retryLabel),
            ),
          ],
        ),
      ),
    );
  }
}

/// A thin strip that says the last write did not reach the server, with a retry beside it.
class TechnicianOfflineBanner extends StatelessWidget {
  const TechnicianOfflineBanner({super.key, required this.text, this.onRetry, this.retryLabel = 'পাঠান'});

  final String text;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final colors = TechnicianColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: TelemedTokens.spaceMD, vertical: TelemedTokens.spaceSM),
      decoration: BoxDecoration(
        color: colors.dangerContainer,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_outlined, size: 18, color: scheme.error),
          const SizedBox(width: TelemedTokens.spaceSM),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 14, height: 1.4, color: scheme.error),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: scheme.error,
                minimumSize: const Size(48, 40),
                visualDensity: VisualDensity.compact,
              ),
              child: Text(retryLabel),
            ),
        ],
      ),
    );
  }
}
