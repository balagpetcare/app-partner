import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_widgets.dart';

/// Comments screen: shows the post, the comment list with one level of
/// replies grouped under their top-level parent, a send field for top-level +
/// reply, delete for own comments and report for any. When `post.commentsEnabled`
/// is false the post and a notice are shown and no input is rendered. Local
/// count changes are reported through [onCountChanged] so the opening card can
/// refresh its badge.
class CommunityCommentsScreen extends StatefulWidget {
  const CommunityCommentsScreen({
    super.key,
    required this.api,
    required this.post,
    this.onCountChanged,
  });
  final PartnerCommunityApi api;
  final CommunityPost post;
  final ValueChanged<int>? onCountChanged;

  @override
  State<CommunityCommentsScreen> createState() => _CommunityCommentsScreenState();
}

class _CommunityCommentsScreenState extends State<CommunityCommentsScreen> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();
  // Kept until the server accepts it, so a retry can not post twice.
  String? _pendingId;
  String _pendingKey = '';
  Future<List<CommunityComment>>? _future;
  List<CommunityComment> _comments = const [];
  bool _loaded = false;
  bool _sending = false;
  int _commentCount = 0;
  CommunityComment? _replyingTo; // top-level parent, or null = top-level

  PartnerCommunityApi get _api => widget.api;
  CommunityPost get _post => widget.post;

  @override
  void initState() {
    super.initState();
    _commentCount = _post.commentCount;
    _future = _api.comments(_post.id);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = _api.comments(_post.id);
      _loaded = false;
    });
  }

  void _startReply(CommunityComment parent) {
    setState(() => _replyingTo = parent);
    _focus.requestFocus();
  }

  void _cancelReply() => setState(() => _replyingTo = null);

  void _announceCount() => widget.onCountChanged?.call(_commentCount);

  Future<void> _send() async {
    if (_sending) return;
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final parent = _replyingTo;
    final key = '${parent?.id}|$text';
    if (_pendingId == null || _pendingKey != key) {
      _pendingId = 'cc-${DateTime.now().microsecondsSinceEpoch}';
      _pendingKey = key;
    }
    final clientId = _pendingId!;
    setState(() => _sending = true);
    try {
      final saved = await _api.addComment(
        _post.id,
        text,
        parentId: parent?.id,
        clientCommentId: clientId,
      );
      if (!mounted) return;
      setState(() {
        _pendingId = null;
        _comments = [..._comments, saved];
        _commentCount += 1;
        _sending = false;
        _replyingTo = null;
      });
      _controller.clear();
      _announceCount();
    } catch (_) {
      if (!mounted) return;
      _snack('মন্তব্য পাঠানো যায়নি। আবার চেষ্টা করুন।');
      setState(() => _sending = false);
    }
  }

  Future<void> _delete(CommunityComment comment) async {
    try {
      await _api.deleteComment(comment.id);
      if (!mounted) return;
      setState(() {
        _comments = _comments.where((c) => c.id != comment.id).toList();
        _commentCount = (_commentCount - 1).clamp(0, 1 << 31);
      });
      _announceCount();
    } catch (_) {
      if (!mounted) return;
      _snack('মন্তব্যটি মুছা যায়নি।');
    }
  }

  Future<void> _report(CommunityComment comment) async {
    try {
      await _api.report('COMMENT', comment.id, 'CONTENT');
      if (mounted) _snack('রিপোর্ট পাঠানো হয়েছে। ধন্যবাদ।');
    } catch (_) {
      if (mounted) _snack('রিপোর্ট পাঠানো যায়নি। আবার চেষ্টা করুন।');
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final enabled = _post.commentsEnabled;
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'মন্তব্য (${bnNum(_commentCount)})',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: !enabled
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _PostSummary(post: _post, api: _api),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.infoBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'এই পোস্টে মন্তব্য অক্ষম আছে।',
                          style: TextStyle(fontSize: 13, color: colors.infoInk),
                        ),
                      ),
                    ],
                  )
                : CommunityAsyncView<List<CommunityComment>>(
                    future: _future,
                    onRetry: _reload,
                    empty: CommunityEmptyView(
                      message: 'এখনও কোনো মন্তব্য নেই। প্রথম মন্তব্যটি করুন।',
                    ),
                    builder: (context, list) {
                      if (!_loaded) {
                        _comments = list;
                        _loaded = true;
                        if (_commentCount == _post.commentCount) {
                          _commentCount = list.length;
                        }
                      }
                      return _buildList();
                    },
                  ),
          ),
          if (enabled) ...[
            _ComposerBar(
              controller: _controller,
              focusNode: _focus,
              sending: _sending,
              replyingTo: _replyingTo,
              onCancelReply: _cancelReply,
              onSend: _send,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildList() {
    final topLevel = _comments.where((c) => !c.isReply).toList();
    final byParent = <String, List<CommunityComment>>{};
    for (final c in _comments.where((c) => c.isReply)) {
      byParent.putIfAbsent(c.parentId!, () => []).add(c);
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: topLevel.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        if (index == 0) return _PostSummary(post: _post, api: _api);
        final comment = topLevel[index - 1];
        final replies = byParent[comment.id] ?? const <CommunityComment>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CommentTile(
              comment: comment,
              onDelete: comment.mine ? () => _delete(comment) : null,
              onReport: () => _report(comment),
              onReply: () => _startReply(comment),
            ),
            if (replies.isNotEmpty) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 20),
                child: Column(
                  children: [
                    for (final reply in replies)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _CommentTile(
                          comment: reply,
                          isReply: true,
                          onDelete: reply.mine ? () => _delete(reply) : null,
                          onReport: () => _report(reply),
                          onReply: () => _startReply(comment),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Compact post header + body shown at the top of the comments screen.
class _PostSummary extends StatelessWidget {
  const _PostSummary({required this.post, required this.api});
  final CommunityPost post;
  final PartnerCommunityApi api;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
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
            children: [
              CommunityAvatar(
                name: post.authorName ?? 'সদস্য',
                size: 36,
                doctor: post.authorIsDoctor,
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
                              fontSize: 14,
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
                      ],
                    ),
                    Text(
                      bnRelative(post.createdAt),
                      style: TextStyle(fontSize: 12, color: colors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (post.bodyText != null && post.bodyText!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              post.bodyText!,
              style: TextStyle(fontSize: 15, height: 23 / 15, color: colors.ink),
            ),
          ],
        ],
      ),
    );
  }
}

/// One comment row with actions (reply / report / delete).
class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    this.isReply = false,
    this.onDelete,
    this.onReport,
    this.onReply,
  });
  final CommunityComment comment;
  final bool isReply;
  final VoidCallback? onDelete;
  final VoidCallback? onReport;
  final VoidCallback? onReply;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isReply ? colors.primaryLight : colors.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CommunityAvatar(
                name: comment.authorName ?? 'সদস্য',
                size: 30,
                doctor: comment.authorIsDoctor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            comment.authorName ?? 'সদস্য',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: colors.ink,
                            ),
                          ),
                        ),
                        if (comment.authorIsDoctor) ...[
                          const SizedBox(width: 4),
                          Icon(
                            CommunityIcons.verified,
                            size: 14,
                            color: colors.primary,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      bnRelative(comment.createdAt),
                      style: TextStyle(fontSize: 11.5, color: colors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            comment.bodyText,
            style: TextStyle(fontSize: 14, height: 21 / 14, color: colors.ink),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              if (onReply != null)
                TextButton.icon(
                  onPressed: onReply,
                  icon: const Icon(Icons.reply_rounded, size: 16),
                  label: const Text('উত্তর দিন'),
                  style: TextButton.styleFrom(
                    foregroundColor: colors.primary,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                ),
              const Spacer(),
              if (onReport != null)
                IconButton(
                  tooltip: 'রিপোর্ট করুন',
                  onPressed: onReport,
                  icon: Icon(
                    CommunityIcons.report,
                    size: 18,
                    color: colors.muted,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'মুছুন',
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: colors.errorInk,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Bottom input bar with an active reply indicator.
class _ComposerBar extends StatelessWidget {
  const _ComposerBar({
    required this.controller,
    required this.focusNode,
    required this.sending,
    required this.replyingTo,
    required this.onCancelReply,
    required this.onSend,
  });
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool sending;
  final CommunityComment? replyingTo;
  final VoidCallback onCancelReply;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final replying = replyingTo;
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (replying != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${replying.authorName ?? 'সদস্য'} এর মন্তব্যের উত্তর দিচ্ছেন…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: colors.primary),
                    ),
                  ),
                  IconButton(
                    tooltip: 'বাতিল',
                    onPressed: onCancelReply,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 4),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => onSend(),
                    maxLength: 1000,
                    buildCounter:
                        (context, {required currentLength, required isFocused, required maxLength}) =>
                            const SizedBox.shrink(),
                    decoration: InputDecoration(
                      hintText: 'মন্তব্য লিখুন…',
                      filled: true,
                      fillColor: colors.bg,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide(color: colors.primary),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'মন্তব্য পাঠান',
                  onPressed: sending ? null : onSend,
                  icon: Icon(
                    sending ? Icons.hourglass_top_rounded : CommunityIcons.send,
                    color: sending ? colors.muted : colors.primary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
