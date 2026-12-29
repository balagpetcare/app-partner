/// E04 — the month's bill: how far the technician is from the waiver, and what the month has cost so far.
///
/// Every figure is counted from the same AI earnings payload E03 uses. There is no invoice store behind the design's
/// "past bills" list and no payment deadline is reported anywhere, so neither is drawn: a date the app made up would be
/// a promise to pay that nobody made.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

class TechnicianMonthlyFeePage extends StatefulWidget {
  const TechnicianMonthlyFeePage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
    this.seed,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;

  /// The payload the caller already holds. When it is absent the page fetches, so both the earnings screen and the
  /// profile row can open it without guessing.
  final AiEarnings? seed;

  @override
  State<TechnicianMonthlyFeePage> createState() => _TechnicianMonthlyFeePageState();
}

class _TechnicianMonthlyFeePageState extends State<TechnicianMonthlyFeePage> {
  AiEarnings? _earnings;
  String? _error;
  bool _loading = false;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _earnings = widget.seed;
    if (_earnings == null) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final earnings = await widget.api.earnings();
      if (!mounted) return;
      setState(() {
        _earnings = earnings;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = widget.errors.of(error).text(widget.english);
        _loading = false;
      });
    }
  }

  /// What the platform takes for the month: a share of what was collected when the settings quote a percentage, the
  /// flat per-service fee otherwise. Quoted here, never deducted.
  double _serviceFee(AiEarnings earnings) {
    final percent = earnings.perServiceFeePercent;
    if (percent != null && percent > 0) {
      return earnings.monthCashReceivedBdt * percent / 100;
    }
    return earnings.perServiceFeeBdt * earnings.monthCompleted;
  }

  String _serviceFeeNote(AiEarnings earnings) {
    final percent = earnings.perServiceFeePercent;
    if (percent != null && percent > 0) {
      return t(
        'সংগৃহীতের ${widget.format.number(percent)}%',
        '${widget.format.number(percent)}% of collected',
      );
    }
    return t(
      '${widget.format.digits('${earnings.monthCompleted}')} × '
          '${widget.format.taka(earnings.perServiceFeeBdt)}',
      '${earnings.monthCompleted} × ${widget.format.taka(earnings.perServiceFeeBdt)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final earnings = _earnings;
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          t('মাসিক ফি', 'Monthly fee'),
          style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            TelemedTokens.spaceLG,
            TelemedTokens.spaceMD,
            TelemedTokens.spaceLG,
            TelemedTokens.spaceXXL,
          ),
          children: [
            if (_loading)
              const TechnicianLoadingList(rows: 3)
            else if (_error != null)
              TechnicianErrorState(
                message: _error!,
                onRetry: _load,
                retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
              )
            else if (earnings == null)
              TechnicianEmpty(
                title: t('হিসাব নেই', 'No bill yet'),
                body: t(
                  'এই মাসের সেবা সম্পন্ন হলে হিসাব দেখা যাবে।',
                  'The month\'s numbers appear once a service is done.',
                ),
                icon: Icons.receipt_long_outlined,
              )
            else ...[
              _waiverCard(theme, earnings),
              const SizedBox(height: TelemedTokens.spaceLG),
              TechnicianSectionTitle(t('এখন পর্যন্ত হিসাব', 'So far this month')),
              TechnicianCard(
                child: TechnicianKeyValueList(
                  rows: [
                    KeyValueRow(
                      'মাসিক ফি',
                      'Monthly fee',
                      widget.format.taka(earnings.monthlyFeeBdt),
                    ),
                    if (earnings.monthlyFeeBdt > earnings.monthlyFeeDueBdt)
                      KeyValueRow(
                        'মওকুফ',
                        'Waived',
                        '-${widget.format.taka(earnings.monthlyFeeBdt - earnings.monthlyFeeDueBdt)}',
                      ),
                    KeyValueRow(
                      'সেবা ফি',
                      'Service fee',
                      '${widget.format.taka(_serviceFee(earnings))} · '
                          '${_serviceFeeNote(earnings)}',
                    ),
                    KeyValueRow(
                      'মোট দিতে হবে',
                      'Total due',
                      widget.format.taka(
                        earnings.monthlyFeeDueBdt + _serviceFee(earnings),
                      ),
                    ),
                  ],
                  english: widget.english,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _waiverCard(ThemeData theme, AiEarnings earnings) {
    final reached = earnings.waiverReached;
    return Container(
      padding: const EdgeInsets.all(TelemedTokens.spaceLG),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t('এই মাসের অগ্রগতি', 'This month\'s progress'),
            style: TechnicianText.form.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: TelemedTokens.spaceSM),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                widget.format.digits('${earnings.monthCompleted}'),
                style: TechnicianText.screenTitle.copyWith(
                  fontSize: 34,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  t(
                    '${widget.format.digits('${earnings.waiverTarget}')}টি সেবার মধ্যে',
                    'of ${widget.format.digits('${earnings.waiverTarget}')} services',
                  ),
                  style: TechnicianText.helper.copyWith(color: theme.hintColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: TelemedTokens.spaceMD),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: earnings.waiverProgress,
              minHeight: 12,
              backgroundColor: theme.dividerColor,
            ),
          ),
          const SizedBox(height: TelemedTokens.spaceMD),
          Text(
            reached
                ? t('এই মাসের ফি মওকুফ হয়েছে', 'This month\'s fee is waived')
                : t(
                    'আর ${widget.format.digits('${earnings.waiverRemaining}')}টি হলে '
                        'মাসিক ফি লাগবে না',
                    '${widget.format.digits('${earnings.waiverRemaining}')} more and the '
                        'monthly fee is waived',
                  ),
            style: TechnicianText.form.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}
