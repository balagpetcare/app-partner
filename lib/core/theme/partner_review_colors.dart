import 'package:material_ui/material_ui.dart';

/// Status colors used by verification and document reviews.
class PartnerReviewColors extends ThemeExtension<PartnerReviewColors> {
  const PartnerReviewColors({
    required this.approved,
    required this.pending,
    required this.missing,
    required this.attention,
  });

  final Color approved, pending, missing, attention;

  static PartnerReviewColors forBrightness(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return PartnerReviewColors(
      approved: dark ? Colors.blue.shade200 : Colors.blue.shade800,
      pending: dark ? Colors.amber.shade200 : Colors.amber.shade900,
      missing: dark ? Colors.red.shade200 : Colors.red.shade800,
      attention: dark ? Colors.orange.shade200 : Colors.deepOrange.shade800,
    );
  }

  static PartnerReviewColors of(BuildContext context) =>
      Theme.of(context).extension<PartnerReviewColors>() ??
      forBrightness(Theme.of(context).brightness);

  Color forState(Object? state) => switch (state) {
    'APPROVED' ||
    'ACTIVE' ||
    'VERIFIED_ACTIVE' ||
    'APPROVED_ACTIVE' => approved,
    'PENDING_REVIEW' ||
    'PENDING_VERIFICATION' ||
    'PENDING' ||
    'UNDER_REVIEW' ||
    'VERIFIED_PENDING_APPROVAL' => pending,
    'REJECTED' || 'SUSPENDED' || 'CORRECTION' => attention,
    _ => missing,
  };

  @override
  PartnerReviewColors copyWith({
    Color? approved,
    Color? pending,
    Color? missing,
    Color? attention,
  }) => PartnerReviewColors(
    approved: approved ?? this.approved,
    pending: pending ?? this.pending,
    missing: missing ?? this.missing,
    attention: attention ?? this.attention,
  );

  @override
  PartnerReviewColors lerp(covariant PartnerReviewColors? other, double t) {
    if (other == null) return this;
    return PartnerReviewColors(
      approved: Color.lerp(approved, other.approved, t)!,
      pending: Color.lerp(pending, other.pending, t)!,
      missing: Color.lerp(missing, other.missing, t)!,
      attention: Color.lerp(attention, other.attention, t)!,
    );
  }
}
