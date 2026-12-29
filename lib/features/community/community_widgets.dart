// Shared partner-community widgets: the community palette as a ThemeExtension
// (light + dark), Bengali formatters, the avatar, loading/empty/error/async
// states, the runtime feature gate and the InheritedWidget API scope.

import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import 'community_api.dart';
import 'community_models.dart';
import 'community_video.dart';

/// The community palette as a [ThemeExtension] registered on the partner app
/// theme for both brightnesses. Screens read it through [CommunityColors.of]
/// so dark mode uses the theme's semantic tokens instead of fixed light colours.
@immutable
class CommunityColors extends ThemeExtension<CommunityColors> {
  const CommunityColors({
    required this.primary,
    required this.primaryDark,
    required this.primaryLight,
    required this.bg,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.line,
    required this.likeRed,
    required this.doctorAvatar,
    required this.goldSoft,
    required this.warnBg,
    required this.warnInk,
    required this.errorBg,
    required this.errorInk,
    required this.infoBg,
    required this.infoInk,
    required this.okBg,
    required this.okInk,
  });

  final Color primary;
  final Color primaryDark;
  final Color primaryLight;
  final Color bg;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color line;
  final Color likeRed;
  final Color doctorAvatar;
  final Color goldSoft;
  final Color warnBg;
  final Color warnInk;
  final Color errorBg;
  final Color errorInk;
  final Color infoBg;
  final Color infoInk;
  final Color okBg;
  final Color okInk;

  /// Light palette — the community design mockups (01–15).
  static const light = CommunityColors(
    primary: Color(0xFF1F6B4A),
    primaryDark: Color(0xFF154D34),
    primaryLight: Color(0xFFE8F1EC),
    bg: Color(0xFFF5F6F2),
    surface: Colors.white,
    ink: Color(0xFF15261E),
    muted: Color(0xFF5C6B64),
    line: Color(0xFFE2E8E4),
    likeRed: Color(0xFFB93A32),
    doctorAvatar: Color(0xFFDCE8F5),
    goldSoft: Color(0xFFF0E4D2),
    warnBg: Color(0xFFFBF0E4),
    warnInk: Color(0xFF8A5611),
    errorBg: Color(0xFFFCE9E7),
    errorInk: Color(0xFFB3261E),
    infoBg: Color(0xFFE8F0FA),
    infoInk: Color(0xFF245B9E),
    okBg: Color(0xFFE3F4EC),
    okInk: Color(0xFF0A5A49),
  );

  /// Dark palette — derived from the app's dark semantic tokens.
  static const dark = CommunityColors(
    primary: Color(0xFF6BD6A7),
    primaryDark: Color(0xFFB5E9D1),
    primaryLight: Color(0xFF164D3C),
    bg: Color(0xFF101A16),
    surface: Color(0xFF17231F),
    ink: Color(0xFFE6EEE9),
    muted: Color(0xFF9FB0A6),
    line: Color(0xFF2A3A32),
    likeRed: Color(0xFFFFB4AB),
    doctorAvatar: Color(0xFF233041),
    goldSoft: Color(0xFF3A3226),
    warnBg: Color(0xFF3A2F1F),
    warnInk: Color(0xFFE8B56E),
    errorBg: Color(0xFF40201E),
    errorInk: Color(0xFFFFB4AB),
    infoBg: Color(0xFF1C2C42),
    infoInk: Color(0xFF9CC2EE),
    okBg: Color(0xFF173429),
    okInk: Color(0xFF7FD4AF),
  );

  static CommunityColors of(BuildContext context) =>
      Theme.of(context).extension<CommunityColors>() ?? light;

  @override
  CommunityColors copyWith({
    Color? primary,
    Color? primaryDark,
    Color? primaryLight,
    Color? bg,
    Color? surface,
    Color? ink,
    Color? muted,
    Color? line,
    Color? likeRed,
    Color? doctorAvatar,
    Color? goldSoft,
    Color? warnBg,
    Color? warnInk,
    Color? errorBg,
    Color? errorInk,
    Color? infoBg,
    Color? infoInk,
    Color? okBg,
    Color? okInk,
  }) => CommunityColors(
    primary: primary ?? this.primary,
    primaryDark: primaryDark ?? this.primaryDark,
    primaryLight: primaryLight ?? this.primaryLight,
    bg: bg ?? this.bg,
    surface: surface ?? this.surface,
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    line: line ?? this.line,
    likeRed: likeRed ?? this.likeRed,
    doctorAvatar: doctorAvatar ?? this.doctorAvatar,
    goldSoft: goldSoft ?? this.goldSoft,
    warnBg: warnBg ?? this.warnBg,
    warnInk: warnInk ?? this.warnInk,
    errorBg: errorBg ?? this.errorBg,
    errorInk: errorInk ?? this.errorInk,
    infoBg: infoBg ?? this.infoBg,
    infoInk: infoInk ?? this.infoInk,
    okBg: okBg ?? this.okBg,
    okInk: okInk ?? this.okInk,
  );

  @override
  CommunityColors lerp(CommunityColors? other, double t) {
    if (other == null) return this;
    return CommunityColors(
      primary: Color.lerp(primary, other.primary, t)!,
      primaryDark: Color.lerp(primaryDark, other.primaryDark, t)!,
      primaryLight: Color.lerp(primaryLight, other.primaryLight, t)!,
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      line: Color.lerp(line, other.line, t)!,
      likeRed: Color.lerp(likeRed, other.likeRed, t)!,
      doctorAvatar: Color.lerp(doctorAvatar, other.doctorAvatar, t)!,
      goldSoft: Color.lerp(goldSoft, other.goldSoft, t)!,
      warnBg: Color.lerp(warnBg, other.warnBg, t)!,
      warnInk: Color.lerp(warnInk, other.warnInk, t)!,
      errorBg: Color.lerp(errorBg, other.errorBg, t)!,
      errorInk: Color.lerp(errorInk, other.errorInk, t)!,
      infoBg: Color.lerp(infoBg, other.infoBg, t)!,
      infoInk: Color.lerp(infoInk, other.infoInk, t)!,
      okBg: Color.lerp(okBg, other.okBg, t)!,
      okInk: Color.lerp(okInk, other.okInk, t)!,
    );
  }
}

/// Bengali digits for ASCII numbers (design uses ৫, ৪৮, ৭০০ …).
String bnDigits(String value) {
  const map = '০১২৩৪৫৬৭৮৯';
  return value.replaceAllMapped(RegExp(r'[0-9]'), (m) => map[int.parse(m[0]!)]);
}

String bnNum(int value) => bnDigits('$value');

/// The part of the day as people say it: "সকাল", "সন্ধ্যা".
String bnPeriod(int hour) => switch (hour) {
  < 4 => 'রাত',
  < 12 => 'সকাল',
  < 16 => 'দুপুর',
  < 18 => 'বিকাল',
  < 20 => 'সন্ধ্যা',
  _ => 'রাত',
};

/// "৪.৮" style rating.
String bnRating(double value) => bnDigits(value.toStringAsFixed(1));

/// Bengali name of a notification type for the settings list.
String communityNoticeLabel(String type) => switch (type.toUpperCase()) {
  'POST_LIKE' || 'LIKE' => 'পোস্টে লাইক',
  'POST_COMMENT' || 'COMMENT' => 'পোস্টে মন্তব্য',
  'COMMENT_REPLY' => 'মন্তব্যের উত্তর',
  'FOLLOW' => 'নতুন অনুসারী',
  'MESSAGE' => 'নতুন বার্তা',
  'POST_PUBLISHED' => 'নির্ধারিত পোস্ট প্রকাশ',
  'POST_FAILED' => 'পোস্ট প্রকাশ না হলে',
  'POST_REMOVED' => 'পোস্ট সরানো হলে',
  'COURSE_PURCHASED' => 'কোর্স কেনা',
  'COURSE_SOLD' => 'কোর্স বিক্রি',
  'COURSE_REVIEWED' => 'কোর্স যাচাইয়ের ফল',
  'COURSE_REFUNDED' => 'কোর্সের টাকা ফেরত',
  _ => 'অন্যান্য',
};

String bnTime(DateTime? time) {
  if (time == null) return '';
  final local = time.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = bnPeriod(local.hour);
  return '$period ${bnDigits('$hour:$minute')}';
}

String bnDate(DateTime? time) {
  if (time == null) return '';
  final local = time.toLocal();
  const bn = [
    'জানুয়ারি',
    'ফেব্রুয়ারি',
    'মার্চ',
    'এপ্রিল',
    'মে',
    'জুন',
    'জুলাই',
    'আগস্ট',
    'সেপ্টেম্বর',
    'অক্টোবর',
    'নভেম্বর',
    'ডিসেম্বর',
  ];
  return '${bnDigits('${local.day}')} ${bn[local.month - 1]} ${bnDigits('${local.year}')}';
}

String bnRelative(DateTime? time) {
  if (time == null) return '';
  final diff = DateTime.now().difference(time.toLocal());
  if (diff.inMinutes < 1) return 'এইমাত্র';
  if (diff.inHours < 1) return '${bnNum(diff.inMinutes)} মিনিট আগে';
  if (diff.inDays < 1) return '${bnNum(diff.inHours)} ঘণ্টা আগে';
  if (diff.inDays < 7) return '${bnNum(diff.inDays)} দিন আগে';
  return bnDate(time);
}

/// Icons from the material set used across community screens.
class CommunityIcons {
  const CommunityIcons._();
  static const home = Icons.forest_outlined;
  static const bell = Icons.notifications_none_rounded;
  static const send = Icons.send_rounded;
  static const chat = Icons.chat_bubble_outline_rounded;
  static const lock = Icons.lock_outline_rounded;
  static const course = Icons.play_circle_outline_rounded;
  static const sold = Icons.sell_outlined;
  static const photo = Icons.photo_outlined;
  static const video = Icons.videocam_outlined;
  static const tag = Icons.sell_rounded;
  static const settings = Icons.settings_outlined;
  static const calendar = Icons.calendar_month_outlined;
  static const clock = Icons.schedule_rounded;
  static const pin = Icons.push_pin_outlined;
  static const search = Icons.search_rounded;
  static const person = Icons.person_outline_rounded;
  static const verified = Icons.verified_rounded;
  static const follow = Icons.person_add_alt_1_rounded;
  static const following = Icons.person_remove_alt_1_rounded;
  static const block = Icons.block_rounded;
  static const report = Icons.flag_outlined;
  static const share = Icons.share_outlined;
  static const thumbsUp = Icons.thumb_up_alt_outlined;
  static const thumbsUpFilled = Icons.thumb_up_alt_rounded;
  static const comment = Icons.chat_bubble_outline_rounded;
  static const draft = Icons.description_outlined;
  static const published = Icons.public_rounded;
  static const more = Icons.more_horiz_rounded;
}

/// Minimal rounded avatar: initial letter on a deterministically picked soft
/// background (doctor avatars use the palette's doctor colour).
class CommunityAvatar extends StatelessWidget {
  const CommunityAvatar({
    required this.name,
    this.size = 42,
    this.doctor = false,
    this.photoUrl,
    this.onTap,
    super.key,
  });
  final String name;
  final double size;
  final bool doctor;
  final String? photoUrl;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final trimmed = name.trim();
    final letter = trimmed.isEmpty ? '?' : trimmed.substring(0, 1);
    final palette = [
      colors.doctorAvatar,
      colors.primaryLight,
      colors.goldSoft,
      const Color(0xFFF4E3E8),
      const Color(0xFFE4E8F2),
    ];
    final color = palette[name.hashCode.abs() % palette.length];
    final avatar = _AvatarInner(
      size: size,
      color: doctor ? colors.doctorAvatar : color,
      letter: letter,
      letterColor: colors.primaryDark,
      photoUrl: photoUrl,
    );
    if (onTap == null) return avatar;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: avatar,
    );
  }
}

class _AvatarInner extends StatelessWidget {
  const _AvatarInner({
    required this.size,
    required this.color,
    required this.letter,
    required this.letterColor,
    this.photoUrl,
  });
  final double size;
  final Color color;
  final String letter;
  final Color letterColor;
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    final url = photoUrl;
    if (url != null && url.isNotEmpty) {
      return ClipOval(
        child: SizedBox(
          width: size,
          height: size,
          child: Image.network(
            url,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _initial(),
          ),
        ),
      );
    }
    return _initial();
  }

  Widget _initial() => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: Text(
      letter,
      style: TextStyle(
        fontSize: size * 0.42,
        fontWeight: FontWeight.w700,
        color: letterColor,
      ),
    ),
  );
}

/// Bengali label for an author role (item 9): `DOCTOR` -> ডাক্তার.
String bnRole(String? role) {
  final normalized = role?.trim().toUpperCase() ?? '';
  if (normalized == 'DOCTOR') return 'ডাক্তার';
  if (normalized == 'TECHNICIAN') return 'এআই টেকনিশিয়ান';
  if (normalized == 'MEMBER') return 'সদস্য';
  return role ?? '';
}

/// Bengali label for a course access state (item 9):
/// LOCKED -> পেইড, FREE -> ফ্রি, OWNED -> কেনা আছে.
String bnCourseAccess({required bool locked, required bool owned, required bool free}) {
  if (free) return 'ফ্রি';
  if (owned) return 'কেনা আছে';
  if (locked) return 'পেইড';
  return '';
}

/// Loading state.
class CommunityLoadingView extends StatelessWidget {
  const CommunityLoadingView({super.key});
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: CircularProgressIndicator(color: CommunityColors.of(context).primary),
    ),
  );
}

/// Empty state with icon + message.
class CommunityEmptyView extends StatelessWidget {
  const CommunityEmptyView({
    required this.message,
    this.icon = Icons.inbox_outlined,
    super.key,
  });
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: colors.muted),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                color: colors.muted,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Error / offline state with a retry button.
class CommunityErrorView extends StatelessWidget {
  const CommunityErrorView({this.error, this.onRetry, super.key});
  final Object? error;
  final VoidCallback? onRetry;

  bool get _offline {
    if (error is CommunityOfflineError) return true;
    if (error is ApiFailure) {
      final message = (error as ApiFailure).message;
      if (message.contains('Network') || message.contains('Timed out')) {
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final offline = _offline;
    final message = offline
        ? 'ইন্টারনেট সংযোগ নেই। সংযোগ ঠিক করে আবার চেষ্টা করুন।'
        : 'লোড করা যায়নি। আবার চেষ্টা করুন।';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              offline ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
              size: 44,
              color: offline ? colors.warnInk : colors.errorInk,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                height: 1.4,
                color: offline ? colors.warnInk : colors.errorInk,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('আবার চেষ্টা করুন'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.primary,
                  side: BorderSide(color: colors.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Async view helper: manages loading / empty / error / data states for a
/// screen body. [build] receives the parsed data when ready.
class CommunityAsyncView<T> extends StatelessWidget {
  const CommunityAsyncView({
    required this.future,
    required this.builder,
    required this.empty,
    this.onRetry,
    super.key,
  });
  final Future<T>? future;
  final Widget Function(BuildContext context, T data) builder;
  final Widget empty;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final f = future;
    if (f == null) return empty;
    return FutureBuilder<T>(
      future: f,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const CommunityLoadingView();
        }
        if (snapshot.hasError) {
          return CommunityErrorView(error: snapshot.error, onRetry: onRetry);
        }
        final data = snapshot.data;
        if (data == null) return empty;
        return builder(context, data);
      },
    );
  }
}

/// Warning banner used in chat / profile (contact guard).
class CommunityBanner extends StatelessWidget {
  const CommunityBanner({
    required this.message,
    this.tone = CommunityTone.warn,
    super.key,
  });
  final String message;
  final CommunityTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final (bg, ink) = switch (tone) {
      CommunityTone.warn => (colors.warnBg, colors.warnInk),
      CommunityTone.error => (colors.errorBg, colors.errorInk),
      CommunityTone.info => (colors.infoBg, colors.infoInk),
      CommunityTone.ok => (colors.okBg, colors.okInk),
    };
    return Container(
      width: double.infinity,
      color: bg,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: ink),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum CommunityTone { warn, error, info, ok }

/// Icon + label helper used inside post cards.
/// Small selectable chip used by the composer tags.
class CommunityChoiceChip extends StatelessWidget {
  const CommunityChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? colors.primary : colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? colors.primary : colors.line,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : colors.ink,
          ),
        ),
      ),
    );
  }
}

class CommunityActionButton extends StatelessWidget {  const CommunityActionButton({
    required this.icon,
    required this.label,
    this.active = false,
    this.activeColor,
    this.onTap,
    super.key,
  });
  final IconData icon;
  final String label;
  final bool active;
  final Color? activeColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final color = active ? (activeColor ?? colors.primary) : colors.muted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Runtime feature gate: fetches `GET /status` and renders [child] only while
/// the backend says the community is enabled. Any error means off.
class CommunityFeatureGate extends StatefulWidget {
  const CommunityFeatureGate({
    super.key,
    required this.api,
    required this.child,
    this.status,
  });
  final PartnerCommunityApi api;
  final Widget child;
  final CommunityStatus? status;

  @override
  State<CommunityFeatureGate> createState() => _CommunityFeatureGateState();
}

class _CommunityFeatureGateState extends State<CommunityFeatureGate> {
  CommunityStatus? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final injected = widget.status;
    if (injected != null) {
      _status = injected;
      return;
    }
    widget.api.status().then((status) {
      if (mounted) setState(() => _status = status);
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.status ?? _status;
    if (status == null || !status.enabled) return const SizedBox.shrink();
    return widget.child;
  }
}

/// Inherited scope that supplies the partner community API to pushed screens.
class CommunityScope extends InheritedWidget {
  const CommunityScope({required this.api, required super.child, super.key});
  final PartnerCommunityApi api;

  static PartnerCommunityApi of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CommunityScope>()!.api;

  @override
  bool updateShouldNotify(CommunityScope oldWidget) => api != oldWidget.api;
}

/// A feed post card: author header (avatar photo where available), body,
/// media (photos via `resolveUrl` with a placeholder fallback, videos as a
/// poster + play button), and an action row (comment / like / share / report).
/// All actions are reported through callbacks so the hosting screen can wire
/// navigation and API calls without creating a dependency on the screens here.
class CommunityPostCard extends StatelessWidget {
  const CommunityPostCard({
    super.key,
    required this.api,
    required this.post,
    this.onComment,
    this.onLike,
    this.onShare,
    this.onReport,
  });
  final PartnerCommunityApi api;
  final CommunityPost post;
  final VoidCallback? onComment;
  final VoidCallback? onLike;
  final VoidCallback? onShare;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final canShare = post.sharingEnabled && post.audience != 'FOLLOWERS';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CommunityAvatar(
                name: post.authorName ?? 'সদস্য',
                size: 40,
                doctor: post.authorIsDoctor,
                photoUrl: api.resolveUrl(post.authorPhotoUrl ?? ''),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            post.authorName ?? 'সদস্য',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: colors.ink,
                            ),
                          ),
                        ),
                        if (post.authorIsDoctor) ...[
                          const SizedBox(width: 4),
                          Icon(
                            CommunityIcons.verified,
                            size: 15,
                            color: colors.primary,
                          ),
                        ],
                        if (post.authorRole != null &&
                            post.authorRole!.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Text(
                            bnRole(post.authorRole),
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        bnRelative(post.createdAt),
                        if (post.authorArea != null && post.authorArea!.isNotEmpty)
                          post.authorArea!,
                      ].join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: colors.muted),
                    ),
                  ],
                ),
              ),
              if (onReport != null)
                PopupMenuButton<String>(
                  tooltip: 'আরও',
                  icon: Icon(CommunityIcons.more, size: 20, color: colors.muted),
                  padding: EdgeInsets.zero,
                  onSelected: (_) => onReport!(),
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'report',
                      child: Row(
                        children: [
                          Icon(CommunityIcons.report, size: 18),
                          SizedBox(width: 8),
                          Text('রিপোর্ট করুন'),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (post.bodyText != null && post.bodyText!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              post.bodyText!,
              style: TextStyle(fontSize: 15, height: 23 / 15, color: colors.ink),
            ),
          ],
          if (post.hasMedia) ...[
            const SizedBox(height: 12),
            for (final media in post.media) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _CommunityMediaTile(api: api, media: media),
              ),
            ],
          ],
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Row(
              children: [
                CommunityActionButton(
                  icon: CommunityIcons.chat,
                  label: bnNum(post.commentCount),
                  onTap: onComment,
                ),
                const SizedBox(width: 4),
                CommunityActionButton(
                  icon: post.liked
                      ? CommunityIcons.thumbsUpFilled
                      : CommunityIcons.thumbsUp,
                  label: bnNum(post.likeCount),
                  active: post.liked,
                  onTap: onLike,
                ),
                if (canShare) ...[
                  const SizedBox(width: 4),
                  CommunityActionButton(
                    icon: CommunityIcons.share,
                    label: bnNum(post.shareCount),
                    onTap: onShare,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders one media item: photos through `resolveUrl` with a placeholder
/// fallback; videos with [CommunityVideoPlayer], started by the viewer.
class _CommunityMediaTile extends StatelessWidget {
  const _CommunityMediaTile({
    required this.api,
    required this.media,
  });
  final PartnerCommunityApi api;
  final CommunityPostMedia media;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final isVideo = media.kind == 'VIDEO';
    final url = api.resolveUrl(media.url ?? '');
    final poster = api.resolveUrl(media.posterUrl ?? '');
    if (isVideo) {
      return CommunityVideoPlayer(source: () async => url, posterUrl: poster);
    }
    final img = url.isEmpty
        ? _mediaPlaceholder(colors)
        : Image.network(
            url,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _mediaPlaceholder(colors),
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: img,
      ),
    );
  }

  Widget _mediaPlaceholder(CommunityColors colors) => Container(
    color: colors.primaryLight,
    alignment: Alignment.center,
    child: Icon(CommunityIcons.photo, size: 32, color: colors.primary),
  );
}
