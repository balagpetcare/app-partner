/// Earnings and cash-out: what will be paid next, how it is worked out, and the history.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import '../packages/package_data.dart';
import 'payout_accounts_page.dart';
import 'payout_data.dart';
import 'payout_format.dart';

class PartnerPayoutsPage extends StatefulWidget {
  const PartnerPayoutsPage({super.key, required this.api, required this.english});
  final PartnerApi api;
  final bool english;

  @override
  State<PartnerPayoutsPage> createState() => _PartnerPayoutsPageState();
}

class _PartnerPayoutsPageState extends State<PartnerPayoutsPage> {
  late final PayoutApi _data = PayoutApi(widget.api);
  Json? _s;
  String? _error;
  bool _loading = true;
  bool _savingAuto = false;

  bool get en => widget.english;
  String t(String bn, String english) => en ? english : bn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final s = await _data.summary();
      if (!mounted) return;
      setState(() {
        _s = s;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = payoutError(e, english: en);
        _loading = false;
      });
    }
  }

  Future<void> _toggleAuto(bool on) async {
    final grant = await _data.grant(context, 'PAYOUT_AUTO', english: en);
    if (grant == null || !mounted) return;
    setState(() => _savingAuto = true);
    try {
      await _data.setAuto(on, grant);
      _s = {...?_s, 'autoEnabled': on};
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(payoutError(e, english: en))));
    } finally {
      if (mounted) setState(() => _savingAuto = false);
    }
  }

  Future<void> _openAccounts() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PayoutAccountsPage(api: widget.api, english: en)));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(t('আয় ও ক্যাশ আউট', 'Earnings and cash-out'))),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: _s == null
                    ? [
                        if (_loading) const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator())),
                        if (_error != null) ...[
                          const SizedBox(height: 32),
                          Text(_error!, style: TextStyle(color: scheme.error)),
                          const SizedBox(height: 8),
                          Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: () { setState(() => _loading = true); _load(); }, child: Text(t('আবার চেষ্টা করুন', 'Try again')))),
                        ],
                      ]
                    : _content(context, _s!),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, Json s) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final payable = asDouble(s['payableBdt']);
    final min = asDouble(s['minPayoutBdt']);
    final auto = s['autoEnabled'] != false;
    final hasAccount = s['hasApprovedAccount'] == true;
    final b = jsonMap(s['nextBreakdown']);
    final history = jsonList(s['history']);
    final nextDay = dayMonth(s['nextPayoutAt'] as String?, english: en, weekday: true);
    final belowMin = payable < min;

    return [
      Card(
        margin: EdgeInsets.zero,
        color: scheme.primary,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('পরের পেআউট, $nextDay', 'Next payout, $nextDay'), style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onPrimary)),
              const SizedBox(height: 6),
              Semantics(
                label: t('পরের পেআউটের টাকা ${taka(payable, english: en)}', 'Next payout ${taka(payable, english: en)}'),
                child: ExcludeSemantics(child: Text(taka(payable, english: en), style: theme.textTheme.displaySmall?.copyWith(color: scheme.onPrimary, fontWeight: FontWeight.w700))),
              ),
              const SizedBox(height: 4),
              Text(
                t('${monthYear(s['nextPayoutPeriod'] as String?, english: false)} মাসের আয়', 'Earnings for ${monthYear(s['nextPayoutPeriod'] as String?, english: true)}'),
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onPrimary),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      if (!hasAccount)
        _notice(
          context,
          icon: Icons.account_balance_wallet_outlined,
          text: t('টাকা পেতে পেআউট অ্যাকাউন্ট যোগ করুন। যাচাই হলে পেআউট যাবে, ততদিন আয় জমা থাকবে।', 'Add a payout account to receive money. Until it is checked, your earnings stay saved.'),
          action: t('অ্যাকাউন্ট যোগ করুন', 'Add an account'),
          onAction: _openAccounts,
          warn: true,
        )
      else if (belowMin && payable > 0)
        _notice(context, icon: Icons.info_outline, text: t('ন্যূনতম পেআউট ${taka(min, english: false)}। এর কম হলে টাকা পরের মাসে যোগ হয়।', 'The minimum payout is ${taka(min, english: true)}. Smaller amounts move to next month.')),
      const SizedBox(height: 12),
      Card(
        margin: EdgeInsets.zero,
        child: SwitchListTile(
          title: Text(t('অটো পেআউট', 'Automatic payout')),
          subtitle: Text(auto ? t('প্রতি মাসের প্রথম মঙ্গলবার টাকা যাবে', 'Money is sent on the first Tuesday of each month') : t('বন্ধ আছে। টাকা জমা থাকবে, চালু করলে পরের ব্যাচে যাবে।', 'Off. Money stays saved and goes in the next batch once you turn it on.')),
          value: auto,
          onChanged: _savingAuto ? null : _toggleAuto,
        ),
      ),
      const SizedBox(height: 12),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('এই পেআউটের হিসাব', 'How this payout is worked out'), style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              _row(context, t('অনলাইন সেবার মোট (${digits('${jsonInt(b['serviceCount'])}', english: false)}টি)', 'Online services (${jsonInt(b['serviceCount'])})'), taka(asDouble(b['grossBdt']), english: en)),
              _row(context, t('প্ল্যাটফর্ম কমিশন', 'Platform commission'), taka(-asDouble(b['platformFeeBdt']), english: en)),
              _row(context, t('প্রসেসিং ফি', 'Processing fee'), taka(-asDouble(b['processingFeeBdt']), english: en)),
              const Divider(height: 20),
              _row(context, t('পাবেন', 'You receive'), taka(asDouble(b['netBdt']), english: en), strong: true),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 12, runSpacing: 12, children: [
        _tile(context, t('এ মাসের আয়', 'This month'), taka(asDouble(s['thisMonthBdt']), english: en), t('পরের মাসে পাবেন', 'Paid next month')),
        _tile(context, t('অপেক্ষায়', 'In progress'), taka(asDouble(s['pendingBdt']), english: en), t('সেবা সম্পন্ন হলে যোগ হবে', 'Added when the service is done')),
        if (asDouble(s['heldBdt']) > 0) _tile(context, t('আটকে আছে', 'On hold'), taka(asDouble(s['heldBdt']), english: en), t('অভিযোগ মীমাংসা হলে', 'Until the complaint is settled'), warn: true),
      ]),
      const SizedBox(height: 12),
      Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          minVerticalPadding: 14,
          leading: const Icon(Icons.account_balance_wallet_outlined),
          title: Text(t('পেআউট অ্যাকাউন্ট', 'Payout accounts')),
          subtitle: Text(t('বিকাশ, নগদ, রকেট বা ব্যাংক', 'bKash, Nagad, Rocket or bank')),
          trailing: const Icon(Icons.chevron_right),
          onTap: _openAccounts,
        ),
      ),
      const SizedBox(height: 20),
      Text(t('পেআউটের ইতিহাস', 'Payout history'), style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      if (history.isEmpty)
        Text(t('এখনো কোনো পেআউট হয়নি।', 'No payouts yet.'), style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant))
      else
        Card(
          margin: EdgeInsets.zero,
          child: Column(children: [
            for (var i = 0; i < history.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              ListTile(
                minVerticalPadding: 12,
                title: Text(monthYear(history[i]['periodKey'] as String?, english: en)),
                subtitle: Text(accountLabel(history[i]['method'] as String?, history[i]['last4'] as String?, english: en)),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(taka(asDouble(history[i]['amountBdt']), english: en), style: theme.textTheme.titleSmall),
                  _statusChip(context, history[i]['status'] as String? ?? ''),
                ]),
                onTap: () => _receipt(history[i]),
              ),
            ],
          ]),
        ),
    ];
  }

  Widget _row(BuildContext context, String label, String value, {bool strong = false}) {
    final style = strong ? Theme.of(context).textTheme.titleMedium : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text(label, style: style?.copyWith(color: strong ? null : Theme.of(context).colorScheme.onSurfaceVariant))),
        const SizedBox(width: 12),
        Text(value, style: style?.copyWith(fontWeight: strong ? FontWeight.w700 : FontWeight.w500)),
      ]),
    );
  }

  Widget _tile(BuildContext context, String title, String value, String hint, {bool warn = false}) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 168,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 2),
            Text(value, style: theme.textTheme.titleLarge),
            const SizedBox(height: 2),
            Text(hint, style: theme.textTheme.bodySmall?.copyWith(color: warn ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant)),
          ]),
        ),
      ),
    );
  }

  Widget _notice(BuildContext context, {required IconData icon, required String text, String? action, VoidCallback? onAction, bool warn = false}) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: warn ? scheme.tertiaryContainer : scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: warn ? scheme.onTertiaryContainer : scheme.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: TextStyle(color: warn ? scheme.onTertiaryContainer : scheme.onSecondaryContainer))),
          ]),
          if (action != null) ...[const SizedBox(height: 8), FilledButton(onPressed: onAction, child: Text(action))],
        ]),
      ),
    );
  }

  Widget _statusChip(BuildContext context, String status) {
    final scheme = Theme.of(context).colorScheme;
    final (label, bg, fg) = switch (status) {
      'PAID' => (t('পরিশোধিত', 'Paid'), scheme.primaryContainer, scheme.onPrimaryContainer),
      'READY' => (t('পাঠানো হচ্ছে', 'Being sent'), scheme.secondaryContainer, scheme.onSecondaryContainer),
      'FAILED' => (t('টাকা যায়নি', 'Not sent'), scheme.errorContainer, scheme.onErrorContainer),
      _ => (t('অপেক্ষায়', 'Waiting'), scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
    };
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg)),
    );
  }

  void _receipt(Json p) {
    final theme = Theme.of(context);
    final failed = p['status'] == 'FAILED';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(monthYear(p['periodKey'] as String?, english: en), style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(taka(asDouble(p['amountBdt']), english: en), style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            _statusChip(ctx, p['status'] as String? ?? ''),
            const SizedBox(height: 12),
            _row(ctx, t('তারিখ', 'Date'), dayMonth((p['paidAt'] ?? p['scheduledFor']) as String?, english: en, year: true)),
            _row(ctx, t('কোথায়', 'To'), accountLabel(p['method'] as String?, p['last4'] as String?, english: en)),
            _row(ctx, t('রেফারেন্স', 'Reference'), digits('${p['reference']}', english: en)),
            if (failed) ...[
              const SizedBox(height: 12),
              Text(t('আপনার টাকা নিরাপদে জমা আছে। অ্যাকাউন্টটি চালু আছে কি না দেখুন, অথবা অন্য অ্যাকাউন্ট যোগ করুন। ঠিক হলে পরের ব্যাচে টাকা যাবে।', 'Your money is safe. Check that the account is active, or add another one. It goes out in the next batch.')),
              if ('${p['failureReason'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${p['failureReason']}', style: theme.textTheme.bodySmall)),
              const SizedBox(height: 12),
              FilledButton(onPressed: () { Navigator.of(ctx).pop(); _openAccounts(); }, child: Text(t('অ্যাকাউন্ট দেখুন', 'Check accounts'))),
            ],
          ]),
        ),
      ),
    );
  }
}
