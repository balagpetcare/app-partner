import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_widgets.dart';
import 'chat.dart';

/// Message list (design 08). Each conversation shows the peer avatar, name,
/// last message and an unread badge. Tapping opens the 1:1 chat.
class PartnerInboxScreen extends StatefulWidget {
  const PartnerInboxScreen({super.key, required this.api});
  final PartnerCommunityApi api;

  @override
  State<PartnerInboxScreen> createState() => _PartnerInboxScreenState();
}

class _PartnerInboxScreenState extends State<PartnerInboxScreen> {
  Future<List<CommunityConversation>>? _future;
  String _query = '';
  String _filter = 'সব';

  bool _matches(CommunityConversation c) {
    final name = (c.peerName ?? '').toLowerCase();
    if (_query.isNotEmpty && !name.contains(_query.toLowerCase())) return false;
    return switch (_filter) {
      'অপঠিত' => c.unreadCount > 0,
      'ডাক্তার' => c.peerIsDoctor,
      'খামারি' => !c.peerIsDoctor,
      _ => true,
    };
  }

  @override
  void initState() {
    super.initState();
    _future = widget.api.inbox();
  }

  void _reload() {
    setState(() {
      _future = widget.api.inbox();
    });
  }

  void _open(CommunityConversation conversation) {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => PartnerChatScreen(
              api: widget.api,
              conversationId: conversation.id,
              peerId: conversation.peerId,
              peerName: conversation.peerName ?? 'সদস্য',
            ),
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
          'ইনবক্স',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: CommunityAsyncView<List<CommunityConversation>>(
        future: _future,
        onRetry: _reload,
        empty: const CommunityEmptyView(
          message: 'কোনো কথোপকথন নেই',
          icon: CommunityIcons.chat,
        ),
        builder: (context, conversations) {
          final shown = conversations.where(_matches).toList();
          return Column(
            children: [
              Expanded(
                child: ListView(
                  children: [
                    _InboxFilters(
                      selected: _filter,
                      onQuery: (value) =>
                          setState(() => _query = value.trim()),
                      onSelect: (value) =>
                          setState(() => _filter = value),
                    ),
                    if (shown.isEmpty)
                      CommunityEmptyView(
                        message: conversations.isEmpty
                            ? 'কোনো কথোপকথন নেই'
                            : 'মিলছে এমন কথোপকথন নেই',
                      )
                    else
                      for (final conversation in shown)
                        _ConversationCard(
                          conversation: conversation,
                          onTap: () => _open(conversation),
                        ),
                  ],
                ),
              ),
              Container(
                width: double.infinity,
                color: colors.warnBg,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: SafeArea(
                  top: false,
                  child: Text(
                    'বার্তা কমপক্ষে ২ বছর সংরক্ষিত থাকে। মুছতে অ্যাডমিনের অনুমোদন লাগে।',
                    style: TextStyle(fontSize: 13, color: colors.warnInk),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Search field and filter chips above the conversations. Both work on the
/// loaded list, so they answer at once.
class _InboxFilters extends StatelessWidget {
  const _InboxFilters({
    required this.selected,
    required this.onQuery,
    required this.onSelect,
  });
  final String selected;
  final ValueChanged<String> onQuery;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            onChanged: onQuery,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'নাম দিয়ে খুঁজুন',
              prefixIcon: const Icon(CommunityIcons.search),
              filled: true,
              fillColor: colors.bg,
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final label in const ['সব', 'অপঠিত', 'ডাক্তার', 'খামারি'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: CommunityChoiceChip(
                      label: label,
                      selected: label == selected,
                      onTap: () => onSelect(label),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConversationCard extends StatelessWidget {
  const _ConversationCard({required this.conversation, required this.onTap});
  final CommunityConversation conversation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    final unread = conversation.unreadCount > 0;
    return Material(
      color: colors.surface,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.line)),
          ),
          child: Row(
            children: [
              CommunityAvatar(
                name: conversation.peerName ?? 'সদস্য',
                doctor: conversation.peerIsDoctor,
                size: 48,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            conversation.peerName ?? 'সদস্য',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: colors.ink,
                            ),
                          ),
                        ),
                        if (conversation.lastMessageAt != null)
                          Text(
                            bnRelative(conversation.lastMessageAt),
                            style: TextStyle(fontSize: 12, color: colors.muted),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      conversation.lastMessage?.bodyText ?? 'বার্তা শুরু করুন',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: unread ? colors.ink : colors.muted,
                        fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              if (conversation.unreadCount > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    bnNum(conversation.unreadCount),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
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
