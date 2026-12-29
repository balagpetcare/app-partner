import 'package:material_ui/material_ui.dart';

import '../community_api.dart';
import '../community_models.dart';
import '../community_widgets.dart';

/// Doctor community earnings (`GET /doctor/earnings`): monthly rows plus
/// totals. The main partner earnings screen covers platform payouts; this is
/// the community course revenue share.
class PartnerStatementsScreen extends StatefulWidget {
  const PartnerStatementsScreen({super.key, required this.api});
  final PartnerCommunityApi api;

  @override
  State<PartnerStatementsScreen> createState() => _PartnerStatementsScreenState();
}

class _PartnerStatementsScreenState extends State<PartnerStatementsScreen> {
  Future<CommunityEarnings>? _future;

  @override
  void initState() {
    super.initState();
    _future = widget.api.earnings();
  }

  void _reload() {
    setState(() {
      _future = widget.api.earnings();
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
          'আয় বিবরণী',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: CommunityAsyncView<CommunityEarnings>(
        future: _future,
        onRetry: _reload,
        empty: const CommunityEmptyView(
          message: 'আয়ের তথ্য নেই',
          icon: CommunityIcons.sold,
        ),
        builder: (context, earnings) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Row(
                children: [
                  _SummaryCard(
                    label: 'মোট বিক্রয়',
                    value: '৳${bnNum(earnings.totalSales)}',
                  ),
                  const SizedBox(width: 10),
                  _SummaryCard(
                    label: 'আপনার ভাগ',
                    value: '৳${bnNum(earnings.totalShareBdt)}',
                    highlight: true,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'মাসিক সংক্ষিপ্ত চিত্র',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: colors.ink,
                ),
              ),
              const SizedBox(height: 10),
              if (earnings.months.isEmpty)
                const CommunityEmptyView(message: 'কোনো লেনদেন নেই', icon: CommunityIcons.sold)
              else
                Container(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colors.line),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < earnings.months.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: colors.line),
                        _MonthRow(month: earnings.months[i]),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.label, required this.value, this.highlight = false});
  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: highlight ? colors.primaryLight : colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: highlight ? colors.primary.withValues(alpha: 0.4) : colors.line,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 12.5, color: colors.muted),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: colors.primaryDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthRow extends StatelessWidget {
  const _MonthRow({required this.month});
  final CommunityEarningsMonth month;

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              month.month.isEmpty ? 'মাস' : month.month,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: colors.ink,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '৳${bnNum(month.sales)}',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: colors.ink,
                  ),
                ),
                Text(
                  '${bnNum(month.sales)}টি বিক্রয়',
                  style: TextStyle(fontSize: 11.5, color: colors.muted),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '৳${bnNum(month.share)}',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: colors.primaryDark,
                  ),
                ),
                Text(
                  'আপনার ভাগ',
                  style: TextStyle(fontSize: 11.5, color: colors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
