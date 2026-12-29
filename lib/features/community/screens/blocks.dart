import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_widgets.dart';

/// The messaging rules card (design 09).
class CommunityMessageRules extends StatelessWidget {
  const CommunityMessageRules({super.key});

  static const _rules = [
    'বার্তা শুধু দুজনের মধ্যে লেখা। ছবি, ফাইল, কল বা ভিডিও নেই।',
    'ফোন নম্বর, ইমেইল বা বাইরের লিংক থাকলে বার্তা আটকে যাবে।',
    'বার্তা কমপক্ষে ২ বছর সংরক্ষিত থাকে। মুছতে অ্যাডমিনের অনুমোদন লাগে।',
  ];

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
          child: Text(
            'নিয়ম',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: colors.muted,
            ),
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final rule in _rules)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '• $rule',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: colors.ink,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Row that opens the list of blocked people.
class CommunityBlocksTile extends StatelessWidget {
  const CommunityBlocksTile({super.key, required this.api});
  final PartnerCommunityApi api;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          title: const Text('ব্লক করা ব্যবহারকারী'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CommunityBlocksScreen(api: api),
            ),
          ),
        ),
      ),
    );
  }
}

/// `GET /blocks`: who is blocked, with a way to undo it.
class CommunityBlocksScreen extends StatefulWidget {
  const CommunityBlocksScreen({super.key, required this.api});
  final PartnerCommunityApi api;

  @override
  State<CommunityBlocksScreen> createState() => _CommunityBlocksScreenState();
}

class _CommunityBlocksScreenState extends State<CommunityBlocksScreen> {
  late Future<List<CommunityJson>> _future = widget.api.blocks();

  void _reload() => setState(() => _future = widget.api.blocks());

  Future<void> _unblock(String userId) async {
    try {
      await widget.api.unblock(userId);
      if (mounted) _reload();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('আনব্লক করা যায়নি। আবার চেষ্টা করুন।'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    const empty = CommunityEmptyView(message: 'আপনি কাউকে ব্লক করেননি');
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'ব্লক করা ব্যবহারকারী',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: CommunityAsyncView<List<CommunityJson>>(
        future: _future,
        onRetry: _reload,
        empty: empty,
        builder: (context, people) => people.isEmpty
            ? empty
            : ListView(
                children: [
                  for (final person in people)
                    Material(
                      color: colors.surface,
                      child: ListTile(
                        leading: CommunityAvatar(
                          name: '${person['name'] ?? 'সদস্য'}',
                          doctor: person['isDoctor'] == true,
                          photoUrl: widget.api.resolveUrl(
                            '${person['photoUrl'] ?? ''}',
                          ),
                        ),
                        title: Text('${person['name'] ?? 'সদস্য'}'),
                        trailing: TextButton(
                          onPressed: () => _unblock('${person['userId']}'),
                          child: const Text('আনব্লক করুন'),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
