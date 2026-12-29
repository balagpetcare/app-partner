import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_widgets.dart';
import 'create_post.dart';

/// My posts (design 14): tabs for খসড়া (drafts), নির্ধারিত (scheduled) and
/// প্রকাশিত (published). Actions: publish now, cancel schedule, edit settings.
class PartnerScheduledPostsScreen extends StatefulWidget {
  const PartnerScheduledPostsScreen({super.key, required this.api});
  final PartnerCommunityApi api;

  @override
  State<PartnerScheduledPostsScreen> createState() =>
      _PartnerScheduledPostsScreenState();
}

class _PartnerScheduledPostsScreenState
    extends State<PartnerScheduledPostsScreen> {
  int _tab = 1; // scheduled tab first (design 14 focus)
  Future<List<CommunityPost>>? _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = widget.api.myPosts(status: _status(_tab));
  }

  String _status(int tab) => switch (tab) {
    0 => 'DRAFT',
    1 => 'SCHEDULED',
    _ => 'PUBLISHED',
  };

  void _selectTab(int tab) {
    setState(() {
      _tab = tab;
      _future = widget.api.myPosts(status: _status(tab));
    });
  }

  void _reload() {
    final future = widget.api.myPosts(status: _status(_tab));
    unawaited(future.then<void>((_) {}, onError: (_) {}));
    setState(() {
      _future = future;
    });
  }

  Future<void> _publishNow(CommunityPost post) async {
    if (_busy) return;
    setState(() => _busy = true);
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('কিছু সমস্যা হয়েছে। আবার চেষ্টা করুন।'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelScheduled(CommunityPost post) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.api.cancelScheduled(post.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('নির্ধারিত সময় বাতিল হয়েছে।'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('কিছু সমস্যা হয়েছে। আবার চেষ্টা করুন।'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openEdit(CommunityPost post) {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => PartnerCreatePostScreen(
              api: widget.api,
              draftPost: post,
            ),
          ),
        )
        .then((_) => _reload());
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
          'আমার পোস্ট',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                _TabButton(
                  label: 'খসড়া',
                  selected: _tab == 0,
                  onTap: () => _selectTab(0),
                ),
                const SizedBox(width: 8),
                _TabButton(
                  label: 'নির্ধারিত',
                  selected: _tab == 1,
                  onTap: () => _selectTab(1),
                ),
                const SizedBox(width: 8),
                _TabButton(
                  label: 'প্রকাশিত',
                  selected: _tab == 2,
                  onTap: () => _selectTab(2),
                ),
              ],
            ),
          ),
          Expanded(
            child: CommunityAsyncView<List<CommunityPost>>(
              future: _future,
              onRetry: _reload,
              empty: const CommunityEmptyView(message: 'কোনো পোস্ট নেই'),
              builder: (context, posts) {
                if (posts.isEmpty) {
                  return CommunityEmptyView(
                    message: switch (_tab) {
                      0 => 'কোনো খসড়া নেই',
                      1 => 'কোনো নির্ধারিত পোস্ট নেই',
                      _ => 'কোনো প্রকাশিত পোস্ট নেই',
                    },
                  );
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    for (final post in posts)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _MineCard(
                          post: post,
                          busy: _busy,
                          onEdit: () => _openEdit(post),
                          onPublishNow: () => _publishNow(post),
                          onCancel: () => _cancelScheduled(post),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });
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
            border: Border.all(
              color: selected ? colors.primary : colors.line,
            ),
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

class _MineCard extends StatelessWidget {
  const _MineCard({
    required this.post,
    required this.busy,
    required this.onEdit,
    required this.onPublishNow,
    required this.onCancel,
  });
  final CommunityPost post;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onPublishNow;
  final VoidCallback onCancel;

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
              GestureDetector(
                onTap: busy ? null : onEdit,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(CommunityIcons.settings, size: 20, color: colors.muted),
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
          const SizedBox(height: 12),
          Row(
            children: [
              if (scheduled) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy ? null : onCancel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.likeRed,
                      side: BorderSide(color: colors.likeRed),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('বাতিল করুন'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton(
                  onPressed: busy ? null : onPublishNow,
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(scheduled ? 'এখনই প্রকাশ করুন' : 'প্রকাশ করুন'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
