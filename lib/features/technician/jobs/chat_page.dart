/// E07 — chat with the farmer, on a job the technician holds.
///
/// The thread is the app's existing direct thread; what made it acceptable is the accepted request, so opening it is
/// what the server checks. There is no phone number here and none behind the button: the chat is the contact, and the
/// copy says so, because a technician who cannot find a number will otherwise ring one they already have off-app.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_indicators.dart';

class TechnicianFarmerChatPage extends StatefulWidget {
  const TechnicianFarmerChatPage({
    super.key,
    required this.api,
    required this.format,
    required this.english,
    required this.errors,
    required this.requestId,
    required this.title,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;
  final String requestId;
  final String title;

  @override
  State<TechnicianFarmerChatPage> createState() => _TechnicianFarmerChatPageState();
}

class _TechnicianFarmerChatPageState extends State<TechnicianFarmerChatPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  String? _conversationId;
  String? _error;
  bool _loading = true;
  bool _sending = false;
  int _lastSeq = 0;
  List<Json> _messages = const [];
  Timer? _poll;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    try {
      final threadId = await widget.api.chatThread(widget.requestId);
      final conversation = await widget.api.telemed(
        'GET',
        '/api/telemed/chat/consultations/${Uri.encodeComponent(threadId)}/conversation',
      );
      final id = '${conversation['id']}';
      if (!mounted) return;
      _conversationId = id;
      await _fetch();
      if (!mounted) return;
      setState(() => _loading = false);
      // The chat routes are polled, not pushed: ten seconds is often enough for a farm conversation and costs one
      // small request each time.
      _poll = Timer.periodic(const Duration(seconds: 10), (_) => _fetch());
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = widget.errors.of(error).text(widget.english);
        _loading = false;
      });
    }
  }

  Future<void> _fetch() async {
    final id = _conversationId;
    if (id == null) return;
    try {
      final data = await widget.api.telemed(
        'GET',
        '/api/telemed/chat/conversations/${Uri.encodeComponent(id)}/messages?after=$_lastSeq&limit=50',
      );
      final rows = rowsOf(data['messages']);
      if (rows.isEmpty || !mounted) return;
      setState(() {
        _messages = [..._messages, ...rows];
        for (final row in rows) {
          final seq = intOf(row['seq']);
          if (seq > _lastSeq) _lastSeq = seq;
        }
      });
      _scrollToEnd();
    } catch (_) {
      // A poll that fails is not an error the technician needs to see mid-conversation; the next one retries.
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    final id = _conversationId;
    if (text.isEmpty || id == null || _sending) return;
    setState(() => _sending = true);
    try {
      final sent = await widget.api.telemed(
        'POST',
        '/api/telemed/chat/conversations/${Uri.encodeComponent(id)}/messages',
        {
          'clientMsgId': 'tech-${DateTime.now().microsecondsSinceEpoch}',
          'type': 'TEXT',
          'text': text,
        },
      );
      _input.clear();
      if (!mounted) return;
      setState(() {
        _messages = [..._messages, sent];
        _sending = false;
        final seq = intOf(sent['seq']);
        if (seq > _lastSeq) _lastSeq = seq;
      });
      _scrollToEnd();
    } catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.errors.of(error).text(widget.english))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t('খামারির সঙ্গে কথা', 'Talk to the farmer'),
              style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
            ),
            Text(
              widget.title,
              style: TechnicianText.helper.copyWith(color: theme.hintColor),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              TelemedTokens.spaceLG,
              TelemedTokens.spaceMD,
              TelemedTokens.spaceLG,
              0,
            ),
            child: TechnicianNotice(
              text: t(
                'সব যোগাযোগ এই চ্যাটেই রাখুন। ফোন নম্বর চাওয়া বা দেওয়া যাবে না।',
                'Keep all contact in this chat. Phone numbers may not be asked for or shared.',
              ),
              tone: NoticeTone.info,
              icon: Icons.lock_outline,
            ),
          ),
          Expanded(child: _body(theme)),
          _composer(theme),
        ],
      ),
    );
  }

  Widget _body(ThemeData theme) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(TelemedTokens.spaceLG),
        child: TechnicianLoadingList(rows: 3),
      );
    }
    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(TelemedTokens.spaceLG),
        children: [
          TechnicianErrorState(
            message: _error!,
            onRetry: () {
              setState(() {
                _loading = true;
                _error = null;
              });
              _open();
            },
            retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
          ),
        ],
      );
    }
    if (_messages.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(TelemedTokens.spaceLG),
        children: [
          TechnicianEmpty(
            title: t('এখনো কোনো বার্তা নেই', 'No messages yet'),
            body: t(
              'খামারিকে সময় ও সিমেন নিয়ে জিজ্ঞেস করতে পারেন।',
              'You can ask the farmer about the time and the semen.',
            ),
            icon: Icons.chat_bubble_outline,
          ),
        ],
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(TelemedTokens.spaceLG),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final row = _messages[index];
        final mine = row['mine'] == true;
        final text = '${row['text'] ?? ''}';
        final at = TechnicianFormat.parse(row['createdAt']);
        return Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.78,
            ),
            margin: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: mine
                  ? theme.colorScheme.primary
                  : theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
            ),
            child: Column(
              crossAxisAlignment:
                  mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: TechnicianText.body.copyWith(
                    color: mine ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface,
                  ),
                ),
                if (at != null)
                  Text(
                    widget.format.time(at),
                    style: TextStyle(
                      fontSize: 12,
                      color: mine
                          ? theme.colorScheme.onPrimary.withValues(alpha: 0.7)
                          : theme.hintColor,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _composer(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            TelemedTokens.spaceLG,
            TelemedTokens.spaceSM,
            TelemedTokens.spaceLG,
            TelemedTokens.spaceSM,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.newline,
                  style: TechnicianText.form,
                  enabled: !_loading && _error == null,
                  decoration: InputDecoration(
                    hintText: t('বার্তা লিখুন', 'Write a message'),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: TelemedTokens.spaceSM),
              IconButton.filled(
                onPressed: _sending || _loading || _error != null ? null : _send,
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
                tooltip: t('পাঠান', 'Send'),
                style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
