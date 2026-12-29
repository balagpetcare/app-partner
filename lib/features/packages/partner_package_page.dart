/// The partner's package or monthly bill: whether customers can find them, what it costs, and paying for it.
///
/// A doctor buys a package in advance. A breeding technician is billed after the month ends. One person can be both,
/// so the page draws whichever parts the server answers with.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import '../technician/data/technician_errors.dart';
import '../technician/data/technician_format.dart';
import '../technician/theme/technician_theme.dart';
import '../technician/widgets/technician_buttons.dart';
import '../technician/widgets/technician_forms.dart';
import '../technician/widgets/technician_indicators.dart';
import 'package_data.dart';
import 'package_payment_sheet.dart';
import 'partner_traffic_page.dart';

class PartnerPackagePage extends StatefulWidget {
  const PartnerPackagePage({super.key, required this.api, required this.english});

  final PartnerApi api;
  final bool english;

  /// Opens the page in the workspace theme, from either role's home.
  static Future<void> open(BuildContext context, {required PartnerApi api, required bool english}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TechnicianTheme(
            english: english,
            child: PartnerPackagePage(api: api, english: english),
          ),
        ),
      );

  @override
  State<PartnerPackagePage> createState() => _PartnerPackagePageState();
}

class _PartnerPackagePageState extends State<PartnerPackagePage> {
  late final _packages = PackageApi(widget.api);
  late final _format = TechnicianFormat(english: widget.english);
  late final _errors = TechnicianErrors(english: widget.english);
  Json? _data;
  String? _error;
  String? _choosing;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await _packages.overview();
      if (mounted) {
        setState(() {
          _data = data;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = _errors.of(error).text(widget.english));
    }
  }

  void _retry() {
    setState(() => _error = null);
    _load();
  }

  Future<void> _choose(String code) async {
    setState(() => _choosing = code);
    try {
      final id = await _packages.choose(code);
      await _load();
      if (!mounted) return;
      setState(() => _choosing = null);
      final invoice = jsonList(_data?['invoices']).where((i) => i['id'] == id).firstOrNull;
      if (invoice != null) await _pay(invoice);
    } catch (error) {
      if (mounted) _say(_errors.of(error).text(widget.english));
    } finally {
      if (mounted) setState(() => _choosing = null);
    }
  }

  Future<void> _pay(Json invoice) async {
    final message = await PackagePaymentSheet.show(
      context,
      packages: _packages,
      invoice: invoice,
      payment: jsonMap(_data?['payment']),
      english: widget.english,
    );
    if (!mounted) return;
    if (message != null) _say(message);
    await _load();
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Scaffold(
      appBar: AppBar(title: Text(t('প্যাকেজ ও বিল', 'Package and bills'), style: TechnicianText.section)),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(TelemedTokens.spaceLG),
                children: [
                  if (_error != null)
                    TechnicianErrorState(
                      message: _error!,
                      onRetry: _retry,
                      retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
                    )
                  else if (data == null)
                    const TechnicianLoadingList()
                  else
                    ..._content(data),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(Json data) {
    final doctor = data['doctor'] is Map ? jsonMap(data['doctor']) : null;
    final technician = data['technician'] is Map ? jsonMap(data['technician']) : null;
    final invoices = jsonList(data['invoices']);
    final open = invoices.where((i) => i['status'] == 'DUE' || i['status'] == 'SUBMITTED').toList();
    final past = invoices.where((i) => i['status'] == 'PAID' || i['status'] == 'WAIVED').toList();
    const gap = SizedBox(height: TelemedTokens.spaceXL);
    if (doctor == null && technician == null) {
      return [
        TechnicianEmpty(
          title: t('এখন কোনো প্যাকেজ লাগবে না', 'No package needed'),
          body: t(
            'ডাক্তার বা প্রজনন কর্মী হিসেবে অনুমোদন পেলে এখানে প্যাকেজ দেখা যাবে।',
            'Packages appear here once you are approved as a doctor or breeding technician.',
          ),
          icon: Icons.workspace_premium_outlined,
        ),
      ];
    }
    return [
      if (doctor != null) _ListingCard(ListingState.doctor(doctor, _format)),
      if (doctor != null && technician != null) const SizedBox(height: TelemedTokens.spaceMD),
      if (technician != null) _ListingCard(ListingState.technician(technician, _format)),
      const SizedBox(height: TelemedTokens.spaceMD),
      TechnicianSecondaryButton(
        label: t('ভিজিটর ও এলাকার হিসাব', 'Visitors and areas'),
        icon: Icons.insights_outlined,
        onPressed: () => PartnerTrafficPage.open(context, api: widget.api, english: widget.english),
      ),
      if (open.isNotEmpty) ...[
        gap,
        TechnicianSectionTitle(t('পরিশোধ বাকি', 'To pay')),
        for (final invoice in open) _openInvoice(invoice),
      ],
      if (doctor != null) ...[
        gap,
        TechnicianSectionTitle(t('প্যাকেজ', 'Packages')),
        for (final package in jsonList(doctor['packages'])) _packageCard(package, doctor),
        Text(
          t(
            'নবায়ন করলে বাকি দিনের সাথে নতুন মেয়াদ যোগ হয়। প্যাকেজের টাকা ফেরত হয় না।',
            'Renewing adds to your remaining days. Package payments are not refunded.',
          ),
          style: TechnicianText.helper.copyWith(color: Theme.of(context).hintColor),
        ),
      ],
      if (technician != null) ...[gap, ..._technicianMonth(technician)],
      if (past.isNotEmpty) ...[
        gap,
        TechnicianSectionTitle(t('আগের বিল', 'Past bills')),
        TechnicianCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (index, invoice) in past.indexed) ...[
                if (index > 0) const Divider(height: 1),
                _pastInvoice(invoice),
              ],
            ],
          ),
        ),
      ],
    ];
  }

  String _invoiceTitle(Json invoice) {
    if (invoice['type'] == 'MONTHLY') {
      final month = monthLabel('${invoice['month']}', _format);
      return t('$month মাসের বিল', 'Bill for $month');
    }
    return t('${invoice['packageNameBn'] ?? 'প্যাকেজ'}', '${invoice['packageNameEn'] ?? 'Package'}');
  }

  Widget _openInvoice(Json invoice) {
    final theme = Theme.of(context);
    final (bn, en, tone) = invoiceStatus(invoice);
    final due = TechnicianFormat.parse(invoice['dueAt']);
    final bill = jsonMap(invoice['breakdown']);
    final submitted = invoice['status'] == 'SUBMITTED';
    return Padding(
      padding: const EdgeInsets.only(bottom: TelemedTokens.spaceMD),
      child: TechnicianCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: TelemedTokens.spaceSM,
              runSpacing: TelemedTokens.spaceSM,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(_invoiceTitle(invoice), style: TechnicianText.form),
                TechnicianStatusChip(label: t(bn, en), tone: tone),
              ],
            ),
            Text(_format.taka(invoice['amountBdt'] as num? ?? 0), style: theme.textTheme.headlineSmall),
            if (bill.isNotEmpty)
              Text(
                t(
                  'মাসিক ফি ${_format.taka(bill['monthlyFeeBdt'] as num? ?? 0)}, '
                      '${_format.number(jsonInt(bill['services']))}টি সেবার ফি ${_format.taka(bill['serviceFeeBdt'] as num? ?? 0)}',
                  'Monthly fee ${_format.taka(bill['monthlyFeeBdt'] as num? ?? 0)}, '
                      'fee for ${jsonInt(bill['services'])} services ${_format.taka(bill['serviceFeeBdt'] as num? ?? 0)}',
                ),
                style: TechnicianText.helper.copyWith(color: theme.hintColor),
              ),
            if (due != null && !submitted)
              // The server stores the moment the day ends, so the last day to pay is the one before it.
              Text(
                t('শেষ তারিখ ${_format.date(lastDayBefore(due))}', 'Due by ${_format.date(lastDayBefore(due))}'),
                style: TechnicianText.helper.copyWith(color: theme.hintColor),
              ),
            if (invoice['reviewNote'] != null && !submitted) ...[
              const SizedBox(height: TelemedTokens.spaceSM),
              TechnicianNotice(
                text: t('আগের পেমেন্ট মেলেনি: ${invoice['reviewNote']}', 'Your last payment was not matched: ${invoice['reviewNote']}'),
                tone: NoticeTone.danger,
              ),
            ],
            const SizedBox(height: TelemedTokens.spaceMD),
            if (submitted)
              Text(
                t(
                  '${methodLabel(invoice['method'] as String?, english: false)} ট্রানজেকশন ${invoice['trxRef']} মিলিয়ে দেখা হচ্ছে।',
                  'We are matching ${methodLabel(invoice['method'] as String?, english: true)} transaction ${invoice['trxRef']}.',
                ),
                style: TechnicianText.body,
              )
            else
              TechnicianPrimaryButton(label: t('টাকা দিন', 'Pay now'), onPressed: () => _pay(invoice)),
          ],
        ),
      ),
    );
  }

  Widget _packageCard(Json package, Json doctor) {
    final theme = Theme.of(context);
    final code = '${package['code']}';
    final current = jsonMap(doctor['current'])['code'] == code && (doctor['state'] == 'ACTIVE' || doctor['state'] == 'GRACE');
    final months = jsonInt(package['durationMonths']);
    final price = (doctor['customPriceBdt'] ?? package['priceBdt']) as num? ?? 0;
    final from = package['contactsMin'], to = package['contactsMax'], districts = package['maxDistricts'];
    final about = t('${package['descriptionBn'] ?? ''}', '${package['descriptionEn'] ?? ''}');
    final contacts = to == null ? _format.number(jsonInt(from)) : '${_format.number(jsonInt(from))}–${_format.number(jsonInt(to))}';
    return Padding(
      padding: const EdgeInsets.only(bottom: TelemedTokens.spaceMD),
      child: TechnicianCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: TelemedTokens.spaceSM,
              runSpacing: TelemedTokens.spaceSM,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(t('${package['nameBn']}', '${package['nameEn']}'), style: TechnicianText.section),
                if (current) TechnicianStatusChip(label: t('আপনার প্যাকেজ', 'Your package'), tone: ChipTone.success),
              ],
            ),
            const SizedBox(height: TelemedTokens.spaceXS),
            Text.rich(
              TextSpan(
                text: _format.taka(price),
                style: theme.textTheme.headlineSmall,
                children: [
                  TextSpan(
                    text: t(' / ${months == 1 ? '' : '${_format.number(months)} '}মাস', months == 1 ? ' / month' : ' / $months months'),
                    style: TechnicianText.body.copyWith(color: theme.hintColor),
                  ),
                ],
              ),
            ),
            const SizedBox(height: TelemedTokens.spaceSM),
            _point(t('ইউজার অ্যাপে আপনার এলাকার তালিকায় দেখাবে', 'Listed for customers in your area')),
            if (districts != null)
              _point(t('সর্বোচ্চ ${_format.number(jsonInt(districts))}টি জেলা', 'Up to $districts districts')),
            if (from != null)
              _point(
                t(
                  'সপ্তাহে সম্ভাব্য $contactsটি যোগাযোগ, নিশ্চয়তা নয়',
                  'About $contacts contacts a week, not a promise',
                ),
              ),
            if (about.isNotEmpty) _point(about),
            const SizedBox(height: TelemedTokens.spaceMD),
            TechnicianPrimaryButton(
              label: current ? t('নবায়ন করুন', 'Renew') : t('এই প্যাকেজ নিন', 'Choose this package'),
              busy: _choosing == code,
              onPressed: _choosing == null ? () => _choose(code) : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _point(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Icon(Icons.check, size: 18, color: Theme.of(context).colorScheme.primary),
        ),
        const SizedBox(width: TelemedTokens.spaceSM),
        Expanded(child: Text(text, style: TechnicianText.body)),
      ],
    ),
  );

  List<Widget> _technicianMonth(Json technician) {
    final month = jsonMap(technician['thisMonth']);
    final target = jsonInt(technician['waiverTarget']);
    final services = jsonInt(month['services']);
    final percent = technician['perServiceFeePercent'] as num?;
    final left = target - services;
    return [
      TechnicianSectionTitle(t('এই মাসের হিসাব', 'This month so far')),
      TechnicianCard(
        child: TechnicianKeyValueList(
          english: widget.english,
          rows: [
            KeyValueRow('সম্পন্ন সেবা', 'Services done', _format.number(services)),
            KeyValueRow(
              'মাসিক ফি',
              'Monthly fee',
              month['waived'] == true ? t('মওকুফ', 'Waived') : _format.taka(month['monthlyFeeBdt'] as num? ?? 0),
            ),
            KeyValueRow('সেবার ফি', 'Service fee', _format.taka(month['serviceFeeBdt'] as num? ?? 0)),
            KeyValueRow('এখন পর্যন্ত মোট', 'Total so far', _format.taka(month['totalBdt'] as num? ?? 0)),
          ],
        ),
      ),
      const SizedBox(height: TelemedTokens.spaceSM),
      Text(
        [
          percent != null && percent > 0
              ? t('প্রতি সফল সেবায় ${_format.number(percent)}% ফি।', 'The fee is ${_format.number(percent)}% of each completed service.')
              : t(
                  'প্রতি সফল সেবায় ফি ${_format.taka(technician['perServiceFeeBdt'] as num? ?? 0)}।',
                  'The fee is ${_format.taka(technician['perServiceFeeBdt'] as num? ?? 0)} for each completed service.',
                ),
          if (target > 0 && left > 0 && month['waived'] != true)
            t('আর ${_format.number(left)}টি সেবা হলে মাসিক ফি লাগবে না।', '$left more services and the monthly fee is waived.'),
          t(
            'মাস শেষে বিল হবে, পরের মাসের ${_format.number(jsonInt(technician['dueDay']))} তারিখের মধ্যে দিতে হবে।',
            'The bill comes after the month ends and is due by day ${jsonInt(technician['dueDay'])} of the next month.',
          ),
        ].join(' '),
        style: TechnicianText.helper.copyWith(color: Theme.of(context).hintColor),
      ),
    ];
  }

  Widget _pastInvoice(Json invoice) {
    final (bn, en, tone) = invoiceStatus(invoice);
    final at = TechnicianFormat.parse(invoice['paidAt'] ?? invoice['createdAt']);
    return ListTile(
      title: Text(_invoiceTitle(invoice)),
      subtitle: Text(
        [
          _format.date(at),
          if (methodLabel(invoice['method'] as String?, english: widget.english) case final m when m.isNotEmpty) m,
        ].join(' · '),
      ),
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(_format.taka(invoice['amountBdt'] as num? ?? 0), style: TechnicianText.form),
          if (tone != ChipTone.success) Text(t(bn, en), style: TechnicianText.helper),
        ],
      ),
    );
  }
}

class _ListingCard extends StatelessWidget {
  const _ListingCard(this.state);

  final ListingState state;

  @override
  Widget build(BuildContext context) {
    final colors = TechnicianColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (background, foreground) = switch (state.tone) {
      NoticeTone.success => (colors.successContainer, colors.onSuccessContainer),
      NoticeTone.info => (TelemedTokens.infoContainer, TelemedTokens.onInfoContainer),
      NoticeTone.warning => (TelemedTokens.warningContainer, TelemedTokens.onWarningContainer),
      NoticeTone.danger => (colors.dangerContainer, scheme.error),
    };
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(TelemedTokens.spaceLG),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(TelemedTokens.radiusCard)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(state.visible ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: foreground),
            const SizedBox(width: TelemedTokens.spaceMD),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(state.title, style: TechnicianText.section.copyWith(color: foreground)),
                  const SizedBox(height: TelemedTokens.spaceXS),
                  Text(state.body, style: TechnicianText.body.copyWith(color: foreground)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
