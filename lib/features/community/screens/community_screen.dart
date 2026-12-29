// Partner community hub. This file replaces the placeholder screens from the
// first community handoff with real screens; the old names are preserved
// (`PartnerCommunityScreen` and friends) so any route referencing them keeps
// working. The hub is the single entry from the partner shell; it fetches
// `GET /status` and hides every community entry while the feature is off.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_widgets.dart';
import 'courses.dart';
import 'create_post.dart';
import 'earnings.dart';
import 'home_feed.dart';
import 'inbox.dart';
import 'messaging_settings.dart';
import 'notifications.dart';
import 'profile.dart';
import 'scheduled_posts.dart';

export 'course_editor.dart' show PartnerCourseBuilderScreen;
export 'earnings.dart' show PartnerStatementsScreen;
export 'messaging_settings.dart' show PartnerMessagingSettingsScreen;
export 'upload_progress.dart' show PartnerUploadProgressScreen;

class PartnerCommunityScreen extends StatefulWidget {
  const PartnerCommunityScreen({super.key, required this.api});
  final PartnerCommunityApi api;

  @override
  State<PartnerCommunityScreen> createState() => _PartnerCommunityScreenState();
}

class _PartnerCommunityScreenState extends State<PartnerCommunityScreen> {
  Future<CommunityStatus>? _statusFuture;
  Future<CommunityProfileSummary>? _profileFuture;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final statusFuture = widget.api.status();
    final profileFuture = widget.api.profile('me');
    // Observe failures immediately so a fast error is never reported as
    // unhandled before the FutureBuilders subscribe on the next frame.
    unawaited(statusFuture.then<void>((_) {}, onError: (_) {}));
    unawaited(profileFuture.then<void>((_) {}, onError: (_) {}));
    setState(() {
      _statusFuture = statusFuture;
      _profileFuture = profileFuture;
    });
  }

  void _push(Widget screen) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'কমিউনিটি',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: FutureBuilder<CommunityStatus>(
        future: _statusFuture,
        builder: (context, snapshot) {
          final status = snapshot.data;
          // An error (or unusable status) means the feature is unavailable.
          if (status == null && !snapshot.hasError) {
            return const CommunityLoadingView();
          }
          if (status == null || !status.enabled) {
            return const CommunityEmptyView(
              message: 'কমিউনিটি বর্তমানে বন্ধ আছে।',
              icon: CommunityIcons.home,
            );
          }
          return FutureBuilder<CommunityProfileSummary>(
            future: _profileFuture,
            builder: (context, profileSnapshot) {
              final profile = profileSnapshot.data;
              final name = profile?.name ?? 'সদস্য';
              final verified =
                  profile?.role?.toUpperCase().contains('DOCTOR') == true;
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: colors.line),
                    ),
                    child: InkWell(
                      onTap: () => _push(PartnerProfileScreen(api: widget.api)),
                      borderRadius: BorderRadius.circular(14),
                      child: Row(
                        children: [
                          CommunityAvatar(name: name, size: 52, doctor: verified),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: colors.ink,
                                        ),
                                      ),
                                    ),
                                    if (verified) ...[
                                      const SizedBox(width: 5),
                                      Icon(
                                        CommunityIcons.verified,
                                        size: 18,
                                        color: colors.primary,
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  profile?.role ?? 'কমিউনিটি সদস্য',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: colors.muted,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${bnNum(profile?.postCount ?? 0)} পোস্ট • ${bnNum(profile?.followers ?? 0)} ফলোয়ার',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: colors.primaryDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: Colors.grey),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _MenuTile(
                    icon: CommunityIcons.home,
                    title: 'হোম ফিড',
                    subtitle: 'সাম্প্রতিক পোস্ট ও বিষয়',
                    onTap: () => _push(PartnerHomeFeedScreen(api: widget.api)),
                  ),
                  _MenuTile(
                    icon: CommunityIcons.draft,
                    title: 'আমার পোস্ট',
                    subtitle: 'খসড়া, নির্ধারিত ও প্রকাশিত',
                    onTap: () => _push(PartnerScheduledPostsScreen(api: widget.api)),
                  ),
                  _MenuTile(
                    icon: Icons.edit_note_rounded,
                    title: 'নতুন পোস্ট',
                    subtitle: 'লিখুন, ছবি/ভিডিও যোগ করুন',
                    onTap: () => _push(PartnerCreatePostScreen(api: widget.api)),
                  ),
                  _MenuTile(
                    icon: CommunityIcons.chat,
                    title: 'ইনবক্স',
                    subtitle: 'বার্তা ও কথোপকথন',
                    onTap: () => _push(PartnerInboxScreen(api: widget.api)),
                  ),
                  _MenuTile(
                    icon: CommunityIcons.bell,
                    title: 'নোটিফিকেশন',
                    subtitle: 'সাম্প্রতিক খবর',
                    onTap: () => _push(PartnerNotificationsScreen(api: widget.api)),
                  ),
                  if (status.isDoctor) ...[
                    _MenuTile(
                      icon: CommunityIcons.course,
                      title: 'কোর্স',
                      subtitle: 'পাঠশালার কোর্স তৈরি ও পরিচালনা',
                      onTap: () => _push(PartnerCoursesScreen(api: widget.api)),
                    ),
                    _MenuTile(
                      icon: CommunityIcons.sold,
                      title: 'আয়',
                      subtitle: 'কোর্স বিক্রয়ের ভাগ',
                      onTap: () => _push(PartnerStatementsScreen(api: widget.api)),
                    ),
                    _MenuTile(
                      icon: Icons.settings_outlined,
                      title: 'বার্তা সেটিংস',
                      subtitle: 'বার্তা গ্রহণ চালু/বন্ধ',
                      onTap: () =>
                          _push(PartnerMessagingSettingsScreen(api: widget.api)),
                    ),
                  ],
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Gated entry tile for the partner shell: renders nothing (no layout space)
/// while the community is off. The backend switch `GET /status` decides, so
/// the admin's switch works without a new build.
class PartnerCommunityEntry extends StatefulWidget {
  const PartnerCommunityEntry({super.key, required this.api, required this.onOpen});
  final PartnerCommunityApi api;
  final VoidCallback onOpen;

  @override
  State<PartnerCommunityEntry> createState() => _PartnerCommunityEntryState();
}

class _PartnerCommunityEntryState extends State<PartnerCommunityEntry> {
  CommunityStatus? _status;

  @override
  void initState() {
    super.initState();
    widget.api.status().then((status) {
      if (mounted) setState(() => _status = status);
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status == null || !status.enabled) return const SizedBox.shrink();
    return ListTile(
      leading: const Icon(CommunityIcons.home),
      title: const Text('কমিউনিটি'),
      subtitle: const Text('পোস্ট, কোর্স ও বার্তা'),
      onTap: widget.onOpen,
    );
  }
}

class _MenuTile extends StatelessWidget {  const _MenuTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.line),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: colors.primaryLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: colors.primary, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: colors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(fontSize: 12.5, color: colors.muted),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.grey),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
