import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';

class PartnerEarningsPage extends StatefulWidget {
  const PartnerEarningsPage({
    super.key,
    required this.api,
    required this.english,
  });
  final PartnerApi api;
  final bool english;
  @override
  State<PartnerEarningsPage> createState() => _PartnerEarningsPageState();
}

class _PartnerEarningsPageState extends State<PartnerEarningsPage> {
  final List<Map<String, dynamic>> earnings = [], payouts = [];
  Map<String, dynamic> amounts = {};
  String? cursor, error;
  bool loading = true;
  String t(String bn, String en) => widget.english ? en : bn;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool more = false}) async {
    if (more && (loading || cursor == null)) return;
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final data = await widget.api.telemedRequest(
        'GET',
        '/api/telemed/earnings${more ? '?cursor=${Uri.encodeQueryComponent(cursor!)}' : ''}',
      );
      if (!mounted) return;
      setState(() {
        amounts = Map<String, dynamic>.from(data['amounts'] as Map);
        if (!more) {
          earnings.clear();
          payouts.clear();
          payouts.addAll(
            (data['payouts'] as List).whereType<Map>().map(
              Map<String, dynamic>.from,
            ),
          );
        }
        earnings.addAll(
          (data['earnings'] as List).whereType<Map>().map(
            Map<String, dynamic>.from,
          ),
        );
        cursor = data['nextCursor'] as String?;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => error = t('আয়ের তথ্য আনা যায়নি।', 'Could not load earnings.'),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String status(Object? s) => switch (s) {
    'PENDING' => t('অপেক্ষমাণ', 'Pending'),
    'ELIGIBLE' => t('পরিশোধের জন্য প্রস্তুত', 'Eligible'),
    'PAID' => t('পরিশোধিত', 'Paid'),
    'FROZEN' => t('পর্যালোচনাধীন', 'Under review'),
    'PLANNED' => t('পরিকল্পিত', 'Planned'),
    'EXPORTED' => t('পাঠানোর জন্য প্রস্তুত', 'Exported'),
    _ => t('অজানা', 'Unknown'),
  };
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(t('আয় ও পরিশোধ', 'Earnings and payouts'))),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: RefreshIndicator(
              onRefresh: () => load(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  if (loading) const LinearProgressIndicator(),
                  if (error != null) ...[
                    Text(error!, style: TextStyle(color: colors.error)),
                    TextButton(
                      onPressed: () => load(),
                      child: Text(t('আবার চেষ্টা করুন', 'Retry')),
                    ),
                  ],
                  for (final s in ['ELIGIBLE', 'PENDING', 'FROZEN'])
                    Card(
                      color: s == 'ELIGIBLE'
                          ? colors.primaryContainer
                          : colors.surfaceContainerLow,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(status(s), style: theme.textTheme.titleMedium),
                            Text(
                              '৳${amounts[s] ?? '0.00'}',
                              style: theme.textTheme.headlineSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text(
                    t('আয়ের ইতিহাস', 'Earning history'),
                    style: theme.textTheme.titleLarge,
                  ),
                  if (!loading && earnings.isEmpty)
                    Text(t('এখনো কোনো আয় নেই।', 'No earnings yet.')),
                  for (final row in earnings)
                    Card(
                      child: ListTile(
                        title: Text('৳${row['amountBdt']}'),
                        subtitle: Text(
                          '${status(row['status'])} · ${row['completedAt']?.toString().split('T').first ?? '—'}',
                        ),
                      ),
                    ),
                  if (cursor != null)
                    TextButton(
                      onPressed: loading ? null : () => load(more: true),
                      child: Text(t('আরও দেখুন', 'Load more')),
                    ),
                  const SizedBox(height: 16),
                  Text(
                    t('পরিশোধের ইতিহাস', 'Payout history'),
                    style: theme.textTheme.titleLarge,
                  ),
                  if (!loading && payouts.isEmpty)
                    Text(t('এখনো কোনো পরিশোধ নেই।', 'No payouts yet.')),
                  for (final row in payouts)
                    Card(
                      child: ListTile(
                        title: Text('৳${row['amountBdt']}'),
                        subtitle: Text(
                          '${row['month']}/${row['year']} · ${status(row['status'])}',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
