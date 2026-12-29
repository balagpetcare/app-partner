/// Where the partner receives money: the accounts, their check status, and adding a new one.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import 'payout_data.dart';
import 'payout_format.dart';

class PayoutAccountsPage extends StatefulWidget {
  const PayoutAccountsPage({super.key, required this.api, required this.english});
  final PartnerApi api;
  final bool english;

  @override
  State<PayoutAccountsPage> createState() => _PayoutAccountsPageState();
}

class _PayoutAccountsPageState extends State<PayoutAccountsPage> {
  late final PayoutApi _data = PayoutApi(widget.api);
  List<Json>? _accounts;
  String? _error;
  bool _busy = false;

  bool get en => widget.english;
  String t(String bn, String english) => en ? english : bn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final a = await _data.accounts();
      if (mounted) setState(() { _accounts = a; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = payoutError(e, english: en));
    }
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(payoutError(e, english: en))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Changing a payout account needs the code sent to the partner's phone first.
  Future<void> _change(Future<void> Function(String grant) job) async {
    final grant = await _data.grant(context, 'PAYOUT_ACCOUNT_CHANGE', english: en);
    if (grant == null || !mounted) return;
    await _run(() => job(grant));
  }

  Future<void> _add() async {
    final added = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(builder: (_) => AddPayoutAccountPage(api: _data, english: en)));
    if (added == true) {
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('অ্যাকাউন্ট জমা হয়েছে। যাচাই শেষ হলে জানানো হবে।', 'Account sent. We will tell you once it is checked.'))));
      }
    }
  }

  Future<void> _confirmRemove(Json a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('অ্যাকাউন্ট সরাবেন?', 'Remove this account?')),
        content: Text(accountLabel(a['method'] as String?, '${a['masked']}'.replaceAll('*', ''), english: en)),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(t('না', 'No'))),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(t('সরান', 'Remove'))),
        ],
      ),
    );
    if (ok == true) _change((g) => _data.remove('${a['id']}', g));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accounts = _accounts;
    return Scaffold(
      appBar: AppBar(title: Text(t('পেআউট অ্যাকাউন্ট', 'Payout accounts'))),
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
                children: [
                  if (_error != null) ...[Text(_error!, style: TextStyle(color: scheme.error)), TextButton(onPressed: _load, child: Text(t('আবার চেষ্টা করুন', 'Try again')))],
                  if (accounts == null && _error == null) const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator())),
                  if (accounts != null) ...[
                    if (accounts.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Text(t('এখনো কোনো অ্যাকাউন্ট নেই। একটি যোগ করুন।', 'No accounts yet. Add one.'))),
                    for (final a in accounts) Padding(padding: const EdgeInsets.only(bottom: 12), child: _card(context, a)),
                    const SizedBox(height: 4),
                    FilledButton.icon(onPressed: _busy ? null : _add, icon: const Icon(Icons.add), label: Text(t('নতুন অ্যাকাউন্ট যোগ করুন', 'Add a new account'))),
                    const SizedBox(height: 12),
                    Text(t('নতুন অ্যাকাউন্ট যাচাইয়ের পর কিছুক্ষণ অপেক্ষা করে তাতে টাকা যায়। এটি আপনার টাকার নিরাপত্তার জন্য।', 'After a new account is checked, money waits a little before it can go there. This protects your earnings.'), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(BuildContext context, Json a) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = '${a['status']}';
    final (label, bg, fg) = switch (status) {
      'APPROVED' => (t('যাচাই করা', 'Checked'), scheme.primaryContainer, scheme.onPrimaryContainer),
      'REJECTED' => (t('ফেরত এসেছে', 'Sent back'), scheme.errorContainer, scheme.onErrorContainer),
      _ => (t('যাচাই চলছে', 'Being checked'), scheme.tertiaryContainer, scheme.onTertiaryContainer),
    };
    final last4 = '${a['masked']}'.replaceAll('*', '');
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(accountLabel(a['method'] as String?, last4, english: en), style: theme.textTheme.titleMedium)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
              child: Text(label, style: theme.textTheme.labelMedium?.copyWith(color: fg)),
            ),
          ]),
          const SizedBox(height: 4),
          Text('${a['holderName']}${a['bankName'] != null ? ' · ${a['bankName']}' : ''}', style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          if (status == 'REJECTED' && '${a['reviewNote'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${t('কারণ', 'Reason')}: ${a['reviewNote']}', style: TextStyle(color: scheme.error))),
          if (status == 'APPROVED' && a['isDefault'] == true) Padding(padding: const EdgeInsets.only(top: 6), child: Text(t('এই অ্যাকাউন্টে টাকা যাবে', 'Money goes to this account'), style: theme.textTheme.bodySmall?.copyWith(color: scheme.primary))),
          if (status == 'APPROVED' && a['usableFrom'] != null && (DateTime.tryParse('${a['usableFrom']}')?.isAfter(DateTime.now()) ?? false))
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('${t('টাকা যাবে', 'Usable from')} ${dayMonth('${a['usableFrom']}', english: en)}', style: theme.textTheme.bodySmall)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            if (status == 'APPROVED' && a['isDefault'] != true) OutlinedButton(onPressed: _busy ? null : () => _change((g) => _data.makeDefault('${a['id']}', g)), child: Text(t('ডিফল্ট করুন', 'Make default'))),
            TextButton(onPressed: _busy ? null : () => _confirmRemove(a), child: Text(t('সরান', 'Remove'))),
          ]),
        ]),
      ),
    );
  }
}

class AddPayoutAccountPage extends StatefulWidget {
  const AddPayoutAccountPage({super.key, required this.api, required this.english});
  final PayoutApi api;
  final bool english;

  @override
  State<AddPayoutAccountPage> createState() => _AddPayoutAccountPageState();
}

class _AddPayoutAccountPageState extends State<AddPayoutAccountPage> {
  final _form = GlobalKey<FormState>();
  String _method = 'BKASH';
  final _name = TextEditingController(), _number = TextEditingController(), _again = TextEditingController();
  final _bank = TextEditingController(), _branch = TextEditingController(), _routing = TextEditingController();
  bool _saving = false;
  String? _error;

  bool get en => widget.english;
  String t(String bn, String english) => en ? english : bn;
  bool get _isBank => _method == 'BANK';

  @override
  void dispose() {
    for (final c in [_name, _number, _again, _bank, _branch, _routing]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Bengali digits typed on a Bengali keyboard are turned into ordinary digits.
  String _ascii(String s) => s.replaceAllMapped(RegExp('[০-৯]'), (m) => '${'০১২৩৪৫৬৭৮৯'.indexOf(m[0]!)}').replaceAll(RegExp(r'[\s-]'), '');

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final grant = await widget.api.grant(context, 'PAYOUT_ACCOUNT_ADD', english: en);
    if (grant == null || !mounted) return;
    setState(() { _saving = true; _error = null; });
    try {
      await widget.api.addAccount({
        'method': _method,
        'accountName': _name.text.trim(),
        if (_isBank) ...{
          'bankName': _bank.text.trim(),
          'accountNumber': _ascii(_number.text),
          if (_branch.text.trim().isNotEmpty) 'branchName': _branch.text.trim(),
          'routingNumber': _ascii(_routing.text),
        } else
          'mobileNumber': _ascii(_number.text),
      }, grant);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _error = payoutError(e, english: en); _saving = false; });
    }
  }

  Widget _choice(String code, String hint) {
    final on = _method == code;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _saving ? null : () => setState(() { _method = code; _error = null; }),
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: on ? scheme.primaryContainer : scheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? scheme.primary : scheme.outlineVariant, width: on ? 2 : 1),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(methodName(code, english: en), style: Theme.of(context).textTheme.titleSmall),
            Text(hint, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String? need(String? v) => (v == null || v.trim().isEmpty) ? t('এটি লিখুন', 'Required') : null;
    final wallet = t('মোবাইল ওয়ালেট', 'Mobile wallet');
    return Scaffold(
      appBar: AppBar(title: Text(t('পেআউট অ্যাকাউন্ট যোগ', 'Add a payout account'))),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Text(t('কোথায় টাকা নেবেন?', 'Where will you receive money?'), style: theme.textTheme.titleMedium),
                  const SizedBox(height: 10),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.3,
                    children: [_choice('BKASH', wallet), _choice('NAGAD', wallet), _choice('ROCKET', wallet), _choice('BANK', t('ব্যাংক অ্যাকাউন্ট', 'Bank account'))],
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _name,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(labelText: t('অ্যাকাউন্টের নাম', 'Account holder name'), helperText: t('এনআইডিতে যেমন আছে ঠিক তেমন', 'Exactly as on your national ID')),
                    validator: (v) => (v ?? '').trim().length < 3 ? t('নাম লিখুন', 'Enter the name') : null,
                  ),
                  if (_isBank) ...[
                    const SizedBox(height: 16),
                    TextFormField(controller: _bank, textInputAction: TextInputAction.next, decoration: InputDecoration(labelText: t('ব্যাংকের নাম', 'Bank name')), validator: need),
                    const SizedBox(height: 16),
                    TextFormField(controller: _branch, textInputAction: TextInputAction.next, decoration: InputDecoration(labelText: t('শাখা (ঐচ্ছিক)', 'Branch (optional)'))),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _routing,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(labelText: t('রাউটিং নম্বর', 'Routing number'), helperText: t('৯ সংখ্যা', '9 digits')),
                      validator: (v) => RegExp(r'^\d{9}$').hasMatch(_ascii(v ?? '')) ? null : t('৯ সংখ্যার রাউটিং নম্বর দিন', 'Enter a 9-digit routing number'),
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _number,
                    keyboardType: TextInputType.number,
                    textInputAction: _isBank ? TextInputAction.done : TextInputAction.next,
                    decoration: InputDecoration(labelText: _isBank ? t('অ্যাকাউন্ট নম্বর', 'Account number') : t('${methodName(_method, english: false)} নম্বর', '${methodName(_method, english: true)} number')),
                    validator: (v) {
                      final x = _ascii(v ?? '');
                      if (_isBank) return RegExp(r'^\d{8,20}$').hasMatch(x) ? null : t('৮ থেকে ২০ সংখ্যার নম্বর দিন', 'Enter 8 to 20 digits');
                      return RegExp(r'^(\+?880|0)1[3-9]\d{8}$').hasMatch(x) ? null : t('সঠিক মোবাইল নম্বর দিন, যেমন ০১৭XXXXXXXX', 'Enter a valid mobile number, like 017XXXXXXXX');
                    },
                  ),
                  if (!_isBank) ...[
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _again,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(labelText: t('নম্বরটি আবার লিখুন', 'Enter the number again')),
                      validator: (v) => _ascii(v ?? '') == _ascii(_number.text) ? null : t('নম্বর দুটি মেলেনি', 'The numbers do not match'),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Card(
                    margin: EdgeInsets.zero,
                    color: theme.colorScheme.secondaryContainer,
                    child: Padding(padding: const EdgeInsets.all(12), child: Text(t('অ্যাডমিন নামটি আপনার এনআইডির সাথে মিলিয়ে অনুমোদন দেবেন। অনুমোদনের পর নিরাপত্তার জন্য কিছুক্ষণ অপেক্ষা করে টাকা যাবে।', 'An admin matches the name with your national ID before approving. After approval, money waits a little before it can go there.'), style: TextStyle(color: theme.colorScheme.onSecondaryContainer))),
                  ),
                  if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: theme.colorScheme.error))),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _saving ? null : _save, child: _saving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(t('জমা দিন', 'Submit'))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
