/// E03 and E04 — the money: what came in, what the platform keeps, and the monthly fee the waiver buys off.
///
/// The per-service fee is quoted, never charged: every figure here is counted from completed AI requests and their
/// payment status, so a technician reading it can reconcile it against the cash in their own pocket. There is no
/// invoice store behind this screen, so no earlier-bill list and no due date is shown.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';
import 'monthly_fee_page.dart';

/// The three windows the screen offers, in the order the design shows them.
enum _Window { today, week, month }

class TechnicianEarningsPage extends StatefulWidget {
  const TechnicianEarningsPage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;

  @override
  State<TechnicianEarningsPage> createState() => _TechnicianEarningsPageState();
}

class _TechnicianEarningsPageState extends State<TechnicianEarningsPage> {
  AiEarnings? _earnings;
  String? _error;
  bool _loading = true;
  _Window _window = _Window.month;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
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

  /// What the platform takes for this window: a percentage of what was collected when the settings quote one, the flat
  /// per-service fee otherwise. Quoted, never deducted here.
  double _feeTotal(AiEarnings earnings) {
    final percent = earnings.perServiceFeePercent;
    if (percent != null && percent > 0) return _collected(earnings) * percent / 100;
    return earnings.perServiceFeeBdt * _completed(earnings);
  }

  String _feeNote(AiEarnings earnings) {
    final percent = earnings.perServiceFeePercent;
    if (percent == null || percent <= 0) {
      return t(
        '${widget.format.digits('${_completed(earnings)}')} × ${widget.format.taka(earnings.perServiceFeeBdt)}',
        '${_completed(earnings)} × ${widget.format.taka(earnings.perServiceFeeBdt)}',
      );
    }
    return t(
      'সংগৃহীতের ${widget.format.number(percent)}%',
      '${earnings.perServiceFeePercent}% of collected',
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
          t('আয়', 'Earnings'),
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
              const TechnicianLoadingList(rows: 4)
            else if (_error != null)
              TechnicianErrorState(
                message: _error!,
                onRetry: _load,
                retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
              )
            else if (earnings == null)
              TechnicianEmpty(
                title: t('আয়ের তথ্য নেই', 'No earnings data'),
                body: t('সেবা সম্পন্ন হলে এখানে হিসাব দেখা যাবে।', 'Numbers appear here once a service is done.'),
                icon: Icons.payments_outlined,
              )
            else ...[
              Row(
                children: [
                  for (final window in _Window.values)
                    Padding(
                      padding: const EdgeInsets.only(right: TelemedTokens.spaceSM),
                      child: _windowChip(theme, window),
                    ),
                ],
              ),
              const SizedBox(height: TelemedTokens.spaceMD),
              _headline(theme, earnings),
              const SizedBox(height: TelemedTokens.spaceMD),
              TechnicianCard(
                child: TechnicianKeyValueList(
                  rows: [
                    KeyValueRow(
                      'মোট সেবার মূল্য',
                      'Total value',
                      widget.format.taka(_collected(earnings) + _due(earnings)),
                    ),
                    KeyValueRow(
                      'হাতে পেয়েছি',
                      'Received',
                      widget.format.taka(_collected(earnings)),
                    ),
                    KeyValueRow(
                      'খামারির কাছে বাকি',
                      'Due from farmers',
                      widget.format.taka(_due(earnings)),
                    ),
                    KeyValueRow(
                      'প্রতি সেবা ফি',
                      'Service fee',
                      '${widget.format.taka(_feeTotal(earnings))} · ${_feeNote(earnings)}',
                    ),
                  ],
                  english: widget.english,
                ),
              ),
              const SizedBox(height: TelemedTokens.spaceMD),
              _monthlyFeeCard(theme, earnings),
              const SizedBox(height: TelemedTokens.spaceLG),
              TechnicianSectionTitle(t('গত ৭ দিনের সেবা', 'Services in the last 7 days')),
              TechnicianCard(child: _bars(theme, earnings)),
              const SizedBox(height: TelemedTokens.spaceLG),
              TechnicianSectionTitle(t('সাম্প্রতিক', 'Recent')),
              if (earnings.recent.isEmpty)
                Text(
                  t('এই মাসে এখনো কোনো সেবা সম্পন্ন হয়নি।', 'No completed service this month yet.'),
                  style: TechnicianText.body.copyWith(color: theme.hintColor),
                )
              else
                TechnicianCard(
                  child: Column(
                    children: [
                      for (var i = 0; i < earnings.recent.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: theme.dividerColor),
                        _recentRow(theme, earnings.recent[i]),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: TelemedTokens.spaceMD),
              TechnicianNotice(
                text: t(
                  'সেবা ফি এখনই কাটা হয় না। মাসিক ফি ও সেবা ফি হিসাব কর্তৃপক্ষ নিষ্পত্তি করে।',
                  'The service fee is not deducted now. The platform settles fees separately.',
                ),
                tone: NoticeTone.info,
                icon: Icons.info_outline,
              ),
            ],
          ],
        ),
      ),
    );
  }

  int _completed(AiEarnings earnings) => switch (_window) {
    _Window.today => earnings.todayCompleted,
    _Window.week => earnings.weekCompleted,
    _Window.month => earnings.monthCompleted,
  };

  double _collected(AiEarnings earnings) => switch (_window) {
    _Window.today => earnings.todayCashReceivedBdt,
    _Window.week => earnings.weekCashReceivedBdt,
    _Window.month => earnings.monthCashReceivedBdt,
  };

  /// What farmers still owe for this window, as the server reports it.
  double _due(AiEarnings earnings) => switch (_window) {
    _Window.today => earnings.todayDueBdt,
    _Window.week => earnings.weekDueBdt,
    _Window.month => earnings.monthDueBdt,
  };

  Widget _windowChip(ThemeData theme, _Window window) {
    final label = switch (window) {
      _Window.today => t('আজ', 'Today'),
      _Window.week => t('সপ্তাহ', 'Week'),
      _Window.month => t('এই মাস', 'This month'),
    };
    final selected = _window == window;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: () => setState(() => _window = window),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: TelemedTokens.spaceLG, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? theme.colorScheme.primary : theme.colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? theme.colorScheme.primary : theme.dividerColor),
          ),
          child: Text(
            label,
            style: TechnicianText.form.copyWith(
              fontWeight: FontWeight.w600,
              color: selected ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  Widget _headline(ThemeData theme, AiEarnings earnings) {
    final completed = _completed(earnings);
    final net = (_collected(earnings) - _feeTotal(earnings)).clamp(0, double.infinity);
    return Container(
      padding: const EdgeInsets.all(TelemedTokens.spaceLG),
      decoration: BoxDecoration(
        color: TechnicianColors.of(context).header,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t('সেবা ফি বাদে আয়', 'After the service fee'),
            style: TechnicianText.helper.copyWith(color: Colors.white70),
          ),
          Text(
            widget.format.taka(net),
            style: TechnicianText.screenTitle.copyWith(
              fontSize: 30,
              color: Colors.white,
            ),
          ),
          Text(
            t(
              '${widget.format.digits('$completed')}টি সেবা থেকে',
              'from $completed services',
            ),
            style: TechnicianText.helper.copyWith(color: Colors.white70),
          ),
        ],
      ),
    );
  }

  Widget _monthlyFeeCard(ThemeData theme, AiEarnings earnings) {
    final reached = earnings.waiverReached;
    return TechnicianCard(
      child: InkWell(
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => TechnicianMonthlyFeePage(
              api: widget.api,
              format: widget.format,
              errors: widget.errors,
              english: widget.english,
              seed: earnings,
            ),
          ),
        ),
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.receipt_long_outlined, color: theme.colorScheme.primary),
                ),
                const SizedBox(width: TelemedTokens.spaceMD),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('মাসিক ফি ও মওকুফ', 'Monthly fee and waiver'),
                        style: TechnicianText.form.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        reached
                            ? t('এই মাসের ফি মওকুফ হয়েছে', 'This month\'s fee is waived')
                            : t(
                                'আর ${widget.format.digits('${earnings.waiverRemaining}')}টি সেবায় মওকুফ',
                                '${earnings.waiverRemaining} more services to waive it',
                              ),
                        style: TechnicianText.helper.copyWith(color: theme.hintColor),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: theme.hintColor),
              ],
            ),
            const SizedBox(height: TelemedTokens.spaceMD),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: earnings.waiverProgress,
                minHeight: 10,
                backgroundColor: theme.dividerColor,
              ),
            ),
            const SizedBox(height: TelemedTokens.spaceSM),
            TechnicianKeyValueList(
              rows: [
                KeyValueRow(
                  'মাসিক ফি',
                  'Monthly fee',
                  widget.format.taka(earnings.monthlyFeeBdt),
                ),
                KeyValueRow(
                  'এখন দিতে হবে',
                  'Due now',
                  widget.format.taka(earnings.monthlyFeeDueBdt),
                ),
                KeyValueRow(
                  'মওকুফের লক্ষ্য',
                  'Waiver target',
                  t(
                    '${widget.format.digits('${earnings.waiverTarget}')}টি সেবা',
                    '${earnings.waiverTarget} services',
                  ),
                ),
              ],
              english: widget.english,
            ),
          ],
        ),
      ),
    );
  }

  Widget _bars(ThemeData theme, AiEarnings earnings) {
    if (earnings.daily.isEmpty) {
      return Text(
        t('এই সপ্তাহে কোনো তথ্য নেই।', 'No data for this week.'),
        style: TechnicianText.body.copyWith(color: theme.hintColor),
      );
    }
    final peak = earnings.daily.fold<int>(0, (max, day) => day.completedCount > max ? day.completedCount : max);
    return SizedBox(
      height: 160,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final day in earnings.daily)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      widget.format.digits('${day.completedCount}'),
                      style: TechnicianText.helper.copyWith(color: theme.hintColor),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      height: peak == 0 ? 4 : 8 + 90 * (day.completedCount / peak),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(
                          alpha: day.completedCount == 0 ? 0.25 : 0.65,
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _weekdayOf(day.date),
                      style: TechnicianText.helper.copyWith(color: theme.hintColor),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _recentRow(ThemeData theme, EarningsService row) {
    final at = TechnicianFormat.parse(row.serviceDate);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    row.animalName?.trim() ?? '',
                    if (row.requestId.isNotEmpty) t('অনুরোধ', 'Request'),
                  ].where((part) => part.isNotEmpty).join(', '),
                  style: TechnicianText.form.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Text(
                  at == null
                      ? t('তারিখ নেই', 'No date')
                      : '${widget.format.relativeDay(at)} · ${widget.format.time(at)}',
                  style: TechnicianText.helper.copyWith(color: theme.hintColor),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                widget.format.taka(row.feeBdt),
                style: TechnicianText.form.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              Text(
                row.paid ? t('নগদ', 'Cash') : t('বাকি', 'Due'),
                style: TechnicianText.helper.copyWith(
                  color: row.paid ? theme.hintColor : theme.colorScheme.error,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The bar label is the weekday, read off the server's Dhaka date so the strip lines up with the total above it.
  String _weekdayOf(String date) {
    final at = DateTime.tryParse(date);
    if (at == null) return '';
    const bn = ['সোম', 'মঙ্গল', 'বুধ', 'বৃহঃ', 'শুক্র', 'শনি', 'রবি'];
    const en = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final index = at.weekday - 1;
    return widget.english ? en[index] : bn[index];
  }
}
