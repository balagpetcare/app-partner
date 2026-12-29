import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_share.dart';
import '../community_widgets.dart';
import 'comments.dart';

/// Home feed (design 01): topic chips (সব, গরু, ছাগল, মুরগি, হাঁস, খাবার)
/// render posts from `GET /home` (সব) or `GET /feed?tag=` (others). Post cards
/// support comments, like, shared (hidden when sharing is off or audience is
/// FOLLOWERS) and report.
class PartnerHomeFeedScreen extends StatefulWidget {
  const PartnerHomeFeedScreen({super.key, required this.api});
  final PartnerCommunityApi api;

  @override
  State<PartnerHomeFeedScreen> createState() => _PartnerHomeFeedScreenState();
}

class _Topic {
  const _Topic(this.code, this.label);
  final String? code;
  final String label;
}

class _PartnerHomeFeedScreenState extends State<PartnerHomeFeedScreen> {
  static const _topics = <_Topic>[
    _Topic(null, 'সব'),
    _Topic('CATTLE', 'গরু'),
    _Topic('GOAT', 'ছাগল'),
    _Topic('POULTRY', 'মুরগি'),
    _Topic('DUCK', 'হাঁস'),
    _Topic('FEED', 'খাবার'),
  ];

  String? _selected;
  Future<CommunityPostPage>? _future;
  CommunityPostPage? _first;
  List<CommunityPost> _posts = const [];
  String? _next;
  bool _loadingMore = false;
  bool _moreFailed = false;

  PartnerCommunityApi get _api => widget.api;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<CommunityPostPage> _fetch({String? cursor}) {
    final tag = _selected;
    return tag == null
        ? _api.homeFeed(cursor: cursor)
        : _api.feed(tag: tag, cursor: cursor);
  }

  Future<CommunityPostPage> _load() {
    final future = _fetch();
    unawaited(future.then<void>((_) {}, onError: (_) {}));
    return future;
  }

  void _select(_Topic topic) {
    if (topic.code == _selected) return;
    setState(() {
      _selected = topic.code;
      _moreFailed = false;
      _future = _load();
    });
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _loadMore() async {
    final cursor = _next;
    if (cursor == null || _loadingMore) return;
    final topic = _selected;
    setState(() {
      _loadingMore = true;
      _moreFailed = false;
    });
    try {
      final page = await _fetch(cursor: cursor);
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        if (topic != _selected) return;
        _posts = [..._posts, ...page.posts];
        _next = page.next;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _moreFailed = true;
      });
    }
  }

  void _replace(CommunityPost post) => setState(() {
    _posts = [for (final p in _posts) p.id == post.id ? post : p];
  });

  void _openComments(CommunityPost post) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CommunityCommentsScreen(
          api: _api,
          post: post,
          onCountChanged: (count) {
            if (mounted) _replace(post.withCounts(commentCount: count));
          },
        ),
      ),
    );
  }

  Future<void> _toggleLike(CommunityPost post) async {
    try {
      final result = await _api.reaction(post.id, active: !post.liked);
      if (!mounted) return;
      final count = result['likeCount'];
      _replace(
        post.withCounts(
          liked: !post.liked,
          likeCount: count is num
              ? count.toInt()
              : post.likeCount + (post.liked ? -1 : 1),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('লাইক করা যায়নি। আবার চেষ্টা করুন।'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _share(CommunityPost post) async {
    final result = await shareCommunityPost(post);
    if (result != CommunityShareResult.opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result == CommunityShareResult.copied
                ? 'পোস্টের লেখা কপি হয়েছে। যেখানে খুশি পেস্ট করুন।'
                : 'শেয়ার করা যায়নি। আবার চেষ্টা করুন।',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    if (result == CommunityShareResult.failed) return;
    try {
      await _api.share(
        post.id,
        channel: result == CommunityShareResult.opened ? 'system' : 'copy',
      );
    } catch (_) {
      // The share itself happened; only the count is missed.
    }
  }

  Future<void> _report(CommunityPost post) async {
    var message = 'রিপোর্ট পাঠানো হয়েছে। ধন্যবাদ।';
    try {
      await _api.report('POST', post.id, 'CONTENT');
    } catch (_) {
      message = 'রিপোর্ট পাঠানো যায়নি। আবার চেষ্টা করুন।';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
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
          'হোম ফিড',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              itemCount: _topics.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final topic = _topics[index];
                return CommunityChoiceChip(
                  label: topic.label,
                  selected: _selected == topic.code,
                  onTap: () => _select(topic),
                );
              },
            ),
          ),
          Expanded(
            child: CommunityAsyncView<CommunityPostPage>(
              future: _future,
              onRetry: _reload,
              empty: const CommunityEmptyView(
                message: 'কোনো পোস্ট নেই',
                icon: CommunityIcons.home,
              ),
              builder: (context, page) {
                if (!identical(_first, page)) {
                  _first = page;
                  _posts = page.posts;
                  _next = page.next;
                }
                final posts = _posts;
                if (posts.isEmpty) {
                  return const CommunityEmptyView(
                    message: 'কোনো পোস্ট নেই',
                    icon: CommunityIcons.home,
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: posts.length + (_next == null ? 0 : 1),
                  itemBuilder: (context, index) {
                    if (index == posts.length) {
                      return Center(
                        child: _loadingMore
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: CircularProgressIndicator(),
                              )
                            : TextButton(
                                onPressed: _loadMore,
                                child: Text(
                                  _moreFailed
                                      ? 'লোড করা যায়নি। আবার চেষ্টা করুন'
                                      : 'আরও পোস্ট',
                                ),
                              ),
                      );
                    }
                    final post = posts[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: CommunityPostCard(
                        api: _api,
                        post: post,
                        onComment: () => _openComments(post),
                        onLike: () => _toggleLike(post),
                        onShare: post.sharingEnabled && post.audience != 'FOLLOWERS'
                            ? () => _share(post)
                            : null,
                        onReport: () => _report(post),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
