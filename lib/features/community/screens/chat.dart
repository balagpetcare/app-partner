import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_widgets.dart';
import '../../../core/network/partner_api.dart';

/// 1:1 text chat (design 05). Message sides come from the server's `mine`
/// flag. While the chat is open the list refreshes every 5 seconds. Error
/// codes from the backend are mapped to friendly Bengali messages.
class PartnerChatScreen extends StatefulWidget {
  const PartnerChatScreen({
    super.key,
    required this.api,
    required this.conversationId,
    this.peerId,
    this.peerName,
  });
  final PartnerCommunityApi api;
  final String conversationId;
  final String? peerId;
  final String? peerName;

  @override
  State<PartnerChatScreen> createState() => _PartnerChatScreenState();
}

class _PartnerChatScreenState extends State<PartnerChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();
  Future<List<CommunityMessage>>? _future;
  final List<CommunityMessage> _local = [];
  bool _sending = false;
  Timer? _pollTimer;
  bool _markedRead = false;

  @override
  void initState() {
    super.initState();
    _future = widget.api.messages(widget.conversationId);
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) => _poll());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _poll() async {
    if (!mounted || _sending) return;
    try {
      final messages = await widget.api.messages(widget.conversationId);
      if (!mounted) return;
      _merge(messages);
    } catch (_) {
      // A failed poll is silent; the next one retries.
    }
  }

  void _merge(List<CommunityMessage> server) {
    final byClientId = <String, CommunityMessage>{};
    for (final message in server) {
      if (message.clientMessageId.isNotEmpty) {
        byClientId[message.clientMessageId] = message;
      }
    }
    final merged = <CommunityMessage>[];
    for (final message in _local) {
      if (message.pending) {
        final saved = byClientId[message.clientMessageId];
        if (saved != null) {
          merged.add(saved);
          continue;
        }
      }
      merged.add(message);
    }
    _local
      ..clear()
      ..addAll(merged);
  }

  void _reload() {
    setState(() {
      _future = widget.api.messages(widget.conversationId);
    });
  }

  Future<void> _markRead(List<CommunityMessage> messages) async {
    if (_markedRead || messages.isEmpty) return;
    _markedRead = true;
    final last = messages.last;
    unawaited(
      widget.api.markConversationRead(widget.conversationId, last.id).catchError((_) {}),
    );
  }

  Future<void> _send() async {
    if (_sending) return;
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final clientId = '${DateTime.now().microsecondsSinceEpoch}';
    final optimistic = CommunityMessage(
      id: clientId,
      conversationId: widget.conversationId,
      senderId: clientId,
      clientMessageId: clientId,
      bodyText: text,
      status: 'SENT',
      createdAt: DateTime.now(),
      pending: true,
      mine: true,
    );
    setState(() {
      _sending = true;
      _local.add(optimistic);
    });
    _controller.clear();
    _scrollToBottom();
    try {
      final saved = await widget.api.sendMessage(
        widget.conversationId,
        text,
        clientId,
      );
      if (!mounted) return;
      setState(() {
        final index = _local.indexOf(optimistic);
        if (index >= 0) _local[index] = saved;
      });
      _scrollToBottom();
    } on ApiFailure catch (error) {
      if (!mounted) return;
      _local.remove(optimistic);
      String message;
      switch (error.code) {
        case 'MESSAGES_OFF':
          message = 'এই ডাক্তার বর্তমানে বার্তা নিচ্ছেন না।';
        case 'CONTACT_INFO_NOT_ALLOWED':
          message = 'বার্তা পাঠানোর অনুমতি নেই।';
        case 'CONVERSATION_LIMIT':
          message = 'কথোপকথনের সীমা শেষ।';
        default:
          message = 'বার্তা পাঠানো যায়নি। আবার চেষ্টা করুন।';
      }
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _local.remove(optimistic));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('বার্তা পাঠানো যায়নি। আবার চেষ্টা করুন।'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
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
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              CommunityAvatar(name: widget.peerName ?? 'সদস্য', size: 34),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  widget.peerName ?? 'সদস্য',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          const CommunityBanner(
            tone: CommunityTone.warn,
            message:
                'ফোন নম্বর, ইমেইল বা বাইরের লিংক থাকলে বার্তাটি আটকে যাবে। প্ল্যাটফর্মের ভেতরেই কথা বলুন।',
          ),
          Expanded(
            child: CommunityAsyncView<List<CommunityMessage>>(
              future: _future,
              onRetry: _reload,
              empty: const CommunityEmptyView(message: 'কথোপকথন শুরু করুন'),
              builder: (context, messages) {
                _merge(messages);
                _markRead(messages);
                final all = [...messages, ..._local];
                if (all.isEmpty) {
                  return const CommunityEmptyView(message: 'কথোপকথন শুরু করুন');
                }
                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemCount: all.length,
                  itemBuilder: (context, index) {
                    final message = all[index];
                    final mine = message.pending || message.mine;
                    return _MessageBubble(message: message, mine: mine);
                  },
                );
              },
            ),
          ),
          _ComposerBar(
            controller: _controller,
            sending: _sending,
            onSend: _send,
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.mine});
  final CommunityMessage message;
  final bool mine;

  String _stateLabel() {
    if (message.pending) return 'পাঠানো হচ্ছে…';
    return switch (message.status) {
      'READ' => 'দেখা হয়েছে',
      'DELIVERED' => 'পৌঁছেছে',
      'FAILED' => 'পাঠানো যায়নি',
      _ => 'পাঠানো হয়েছে',
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: mine ? colors.primary : colors.surface,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mine ? 16 : 4),
            bottomRight: Radius.circular(mine ? 4 : 16),
          ),
          border: mine ? null : Border.all(color: colors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message.bodyText,
              style: TextStyle(
                fontSize: 15,
                height: 22 / 15,
                color: mine ? Colors.white : colors.ink,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              [
                if (message.createdAt != null) bnTime(message.createdAt),
                _stateLabel(),
              ].join(' • '),
              style: TextStyle(
                fontSize: 11,
                color: mine ? Colors.white70 : colors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComposerBar extends StatelessWidget {
  const _ComposerBar({
    required this.controller,
    required this.sending,
    required this.onSend,
  });
  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                decoration: InputDecoration(
                  hintText: 'বার্তা লিখুন…',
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
              tooltip: 'বার্তা পাঠান',
              onPressed: sending ? null : onSend,
              icon: Icon(
                sending ? Icons.hourglass_top_rounded : CommunityIcons.send,
                color: sending ? colors.muted : colors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
