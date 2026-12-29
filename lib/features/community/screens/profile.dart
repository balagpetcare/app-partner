import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_widgets.dart';
import 'comments.dart';
import 'course_editor.dart';

/// Own profile (design 06): header, stats, posts and courses. Draft and
/// scheduled posts can be published from here; courses open the course editor.
class PartnerProfileScreen extends StatefulWidget {
  const PartnerProfileScreen({super.key, required this.api});
  final PartnerCommunityApi api;

  @override
  State<PartnerProfileScreen> createState() => _PartnerProfileScreenState();
}

class _PartnerProfileScreenState extends State<PartnerProfileScreen> {
  Future<CommunityProfileSummary>? _future;
  CommunityProfileSummary? _loaded;
  CommunityProfileSummary? _current;
  bool _loadingMore = false;

  Future<void> _loadMore() async {
    final current = _current;
    if (current?.nextCursor == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final next = await widget.api.profile('me', cursor: current!.nextCursor);
      if (mounted) setState(() => _current = current.withMorePosts(next));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('আরও পোস্ট আনা যায়নি। আবার চেষ্টা করুন।'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }
  int _tab = 0; // 0 posts, 1 courses

  @override
  void initState() {
    super.initState();
    _future = widget.api.profile('me');
  }

  void _reload() {
    final future = widget.api.profile('me');
    // Observe failures immediately so a rejecting reload is never reported as
    // unhandled before the FutureBuilder re-subscribes on the next frame.
    unawaited(future.then<void>((_) {}, onError: (_) {}));
    setState(() {
      _future = future;
    });
  }

  Future<void> _publishNow(CommunityPost post) async {
    try {
      await widget.api.publishNow(post.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('পোস্টটি প্রকাশ করা হয়েছে।'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      _reload();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('কিছু সমস্যা হয়েছে। আবার চেষ্টা করুন।'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _openCourse(CommunityCourse course) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PartnerCourseBuilderScreen(api: widget.api, courseId: course.id),
      ),
    );
  }

  void _openComments(CommunityPost post) {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => CommunityCommentsScreen(api: widget.api, post: post),
          ),
        )
        .then((_) {
      if (mounted) _reload();
    });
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
          'আমার প্রোফাইল',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: CommunityAsyncView<CommunityProfileSummary>(
        future: _future,
        onRetry: _reload,
        empty: const CommunityEmptyView(message: 'তথ্য নেই'),
        builder: (context, loaded) {
          if (!identical(_loaded, loaded)) {
            _loaded = loaded;
            _current = loaded;
          }
          final profile = _current ?? loaded;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _ProfileHeaderCard(
                profile: profile,
                photoUrl: widget.api.resolveUrl(profile.photoUrl ?? ''),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  _TabChip(
                    label: 'পোস্ট',
                    selected: _tab == 0,
                    onTap: () => setState(() => _tab = 0),
                  ),
                  const SizedBox(width: 8),
                  _TabChip(
                    label: 'কোর্স',
                    selected: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_tab == 0) ...[
                if (profile.posts.isEmpty)
                  const CommunityEmptyView(message: 'কোনো পোস্ট নেই', icon: CommunityIcons.draft)
                else
                  for (final post in profile.posts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _MyPostCard(
                        post: post,
                        onPublishNow: () => _publishNow(post),
                        onComment: post.status == 'PUBLISHED'
                            ? () => _openComments(post)
                            : null,
                      ),
                    ),
                if (profile.nextCursor != null)
                  TextButton(
                    onPressed: _loadingMore ? null : _loadMore,
                    child: Text(_loadingMore ? 'আসছে…' : 'আরও পোস্ট'),
                  ),
              ] else ...[
                if (profile.courses.isEmpty)
                  const CommunityEmptyView(message: 'কোনো কোর্স নেই', icon: CommunityIcons.course)
                else
                  for (final course in profile.courses)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _CourseRow(course: course, onTap: () => _openCourse(course)),
                    ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ProfileHeaderCard extends StatelessWidget {
  const _ProfileHeaderCard({
    required this.profile,
    required this.photoUrl,
  });
  final CommunityProfileSummary profile;
  final String photoUrl;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final name = profile.name ?? 'সদস্য';
    final doctor = profile.role?.toUpperCase().contains('DOCTOR') == true;
    final intro = profile.bio.isNotEmpty
        ? profile.bio
        : (profile.headline ?? '');
    final area = profile.area ?? '';
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 116,
            child: Stack(
              children: [
                Container(
                  height: 76,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF1F6B4A), Color(0xFF2E8A62)],
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      shape: BoxShape.circle,
                    ),
                    child: CommunityAvatar(
                      name: name,
                      size: 76,
                      doctor: doctor,
                      photoUrl: photoUrl,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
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
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: colors.ink,
                        ),
                      ),
                    ),
                    if (doctor) ...[
                      const SizedBox(width: 6),
                      Icon(
                        CommunityIcons.verified,
                        size: 19,
                        color: colors.primary,
                      ),
                    ],
                  ],
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    Text(
                      bnRole(profile.role),
                      style: TextStyle(fontSize: 14, color: colors.muted),
                    ),
                    if (area.isNotEmpty)
                      Text(
                        '· $area',
                        style: TextStyle(fontSize: 14, color: colors.muted),
                      ),
                  ],
                ),
                if (intro.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    intro,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.5,
                      color: colors.ink,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Divider(height: 1, color: colors.line),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _Stat(label: 'পোস্ট', value: bnNum(profile.postCount)),
                    _Stat(label: 'অনুসারী', value: bnNum(profile.followers)),
                    _Stat(
                      label: 'অনুসরণ',
                      value: bnNum(profile.following),
                    ),
                    if (profile.ratingCount > 0)
                      _Stat(label: 'রেটিং', value: bnRating(profile.rating)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: colors.ink,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: colors.muted),
          ),
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? colors.primary : colors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? colors.primary : colors.line),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : colors.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _MyPostCard extends StatelessWidget {
  const _MyPostCard({
    required this.post,
    required this.onPublishNow,
    this.onComment,
  });
  final CommunityPost post;
  final VoidCallback onPublishNow;
  final VoidCallback? onComment;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final scheduled = post.status == 'SCHEDULED';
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
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: colors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  scheduled
                      ? CommunityIcons.clock
                      : post.status == 'DRAFT'
                      ? CommunityIcons.draft
                      : CommunityIcons.published,
                  color: colors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  post.bodyText?.isNotEmpty == true ? post.bodyText! : 'মিডিয়া পোস্ট',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14.5, height: 1.4, color: colors.ink),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            scheduled
                ? 'প্রকাশ হবে: ${bnDate(post.scheduledAt)} • ${bnTime(post.scheduledAt)}'
                : post.status == 'DRAFT'
                ? 'খসড়া • ${bnRelative(post.createdAt)}'
                : 'প্রকাশিত • ${bnRelative(post.createdAt)}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: scheduled ? colors.primaryDark : colors.muted,
            ),
          ),
          if (post.status != 'PUBLISHED') ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onPublishNow,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.primary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(scheduled ? 'এখনই প্রকাশ করুন' : 'প্রকাশ করুন'),
              ),
            ),
          ] else if (onComment != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: CommunityActionButton(
                icon: CommunityIcons.chat,
                label: bnNum(post.commentCount),
                onTap: onComment,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CourseRow extends StatelessWidget {
  const _CourseRow({required this.course, required this.onTap});
  final CommunityCourse course;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final statusLabel = switch (course.status) {
      'PUBLISHED' => 'প্রকাশিত',
      'REVIEW' => 'যাচাইয়ে',
      'ARCHIVED' => 'আর্কাইভ',
      _ => 'খসড়া',
    };
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.line),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: colors.primaryLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(CommunityIcons.course, color: colors.primary, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$statusLabel • ${course.isFree ? 'ফ্রি' : '৳${bnNum(course.priceBdt)}'} • ${bnNum(course.lessonCount)}টি পাঠ',
                      style: TextStyle(fontSize: 12.5, color: colors.muted),
                    ),
                    if (course.reviewNote != null && course.reviewNote!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.warnBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'যাচাই নোট: ${course.reviewNote}',
                          style: TextStyle(fontSize: 12.5, color: colors.warnInk, height: 1.4),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}
