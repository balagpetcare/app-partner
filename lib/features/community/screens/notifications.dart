import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_widgets.dart';
import 'comments.dart';
import 'courses.dart';
import 'inbox.dart';

/// Community notifications (design 02). The server sends a ready Bengali
/// `title`; tapping a notification routes by `type` and the ids in `payload`.
class PartnerNotificationsScreen extends StatefulWidget {
  const PartnerNotificationsScreen({super.key, required this.api});
  final PartnerCommunityApi api;

  @override
  State<PartnerNotificationsScreen> createState() =>
      _PartnerNotificationsScreenState();
}

class _PartnerNotificationsScreenState extends State<PartnerNotificationsScreen> {
  Future<List<CommunityNotificationItem>>? _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = widget.api.notifications('GENERAL');
  }

  void _reload() {
    final future = widget.api.notifications('GENERAL');
    unawaited(future.then<void>((_) {}, onError: (_) {}));
    setState(() {
      _future = future;
    });
  }

  Future<void> _markAll() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.api.markNotificationsRead(const [], all: true, scope: 'GENERAL');
      if (mounted) _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('সব পড়া হিসেবে চিহ্নিত করা যায়নি।'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(CommunityNotificationItem item) async {
    if (!item.read) {
      try {
        await widget.api.markNotificationsRead([item.id]);
      } catch (_) {}
      if (mounted) _reload();
    }
    if (!mounted) return;
    final payload = item.payload;
    final conversationId = (payload['conversationId'] ?? '').toString();
    final courseId = (payload['courseId'] ?? '').toString();
    if (conversationId.isNotEmpty) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PartnerInboxScreen(api: widget.api),
        ),
      );
      return;
    }
    if (courseId.isNotEmpty) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PartnerCoursesScreen(api: widget.api),
        ),
      );
      return;
    }
    // Likes, comments and replies open the post.
    final postId = (payload['postId'] ?? '').toString();
    if (postId.isEmpty) return;
    try {
      final post = await widget.api.post(postId);
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CommunityCommentsScreen(api: widget.api, post: post),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('পোস্টটি আর নেই, অথবা এখন খোলা যাচ্ছে না।'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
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
          'নোটিফিকেশন',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: 'সব পড়া হয়েছে',
            onPressed: _busy ? null : _markAll,
            icon: Icon(Icons.done_all_rounded, color: colors.primary),
          ),
        ],
      ),
      body: CommunityAsyncView<List<CommunityNotificationItem>>(
        future: _future,
        onRetry: _reload,
        empty: const CommunityEmptyView(
          message: 'কোনো নোটিফিকেশন নেই',
          icon: Icons.notifications_none_rounded,
        ),
        builder: (context, items) {
          if (items.isEmpty) {
            return const CommunityEmptyView(
              message: 'কোনো নোটিফিকেশন নেই',
              icon: Icons.notifications_none_rounded,
            );
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) => Divider(height: 1, color: colors.line),
            itemBuilder: (context, index) {
              final item = items[index];
              return _NotificationCard(item: item, onTap: () => _open(item));
            },
          );
        },
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.item, required this.onTap});
  final CommunityNotificationItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final unread = !item.read;
    return Material(
      color: unread ? colors.primaryLight : colors.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: unread ? colors.primary : colors.primaryLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  CommunityIcons.bell,
                  color: unread ? Colors.white : colors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title.isEmpty
                          ? communityNoticeLabel(item.type)
                          : item.title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    if (item.body.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.body,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, color: colors.muted, height: 1.4),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      bnRelative(item.createdAt),
                      style: TextStyle(fontSize: 12, color: colors.muted),
                    ),
                  ],
                ),
              ),
              if (unread) ...[
                const SizedBox(width: 8),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
