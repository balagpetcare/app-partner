/// E01 — pregnancy follow-ups, grouped by when they are due.
///
/// Nothing here is calculated. A record appears only because the technician wrote a check date on it at completion,
/// so the groups are the calendar's, not a heat-cycle model's, and a record with no date is a separate group rather
/// than a guess at one.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../jobs/chat_page.dart';
import '../theme/technician_theme.dart';
import '../widgets/animal_tile.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';
import 'pregnancy_check_page.dart';

class TechnicianFollowUpPage extends StatefulWidget {
  const TechnicianFollowUpPage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
    this.revision = 0,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;
  final int revision;

  @override
  State<TechnicianFollowUpPage> createState() => _TechnicianFollowUpPageState();
}

class _TechnicianFollowUpPageState extends State<TechnicianFollowUpPage> {
  /// The two views the design shows: what is still to be checked, and what has an answer.
  bool _done = false;

  List<FollowUpItem> _items = const [];
  FollowUpCounts _counts = const FollowUpCounts();
  String? _error;
  bool _loading = true;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TechnicianFollowUpPage old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision) _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final page = await widget.api.followUps(bucket: _done ? 'done' : 'all', limit: 60);
      if (!mounted) return;
      setState(() {
        _items = page.items;
        _counts = page.counts;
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

  Future<void> _switchTo(bool done) async {
    if (_done == done) return;
    setState(() {
      _done = done;
      _loading = true;
      _items = const [];
    });
    await _load();
  }

  /// The three groups on the pending view, in the order a technician works them: late first, then today, then what is
  /// coming. A record whose date was never written goes last, apart, because it is not a day's work.
  List<(String, List<FollowUpItem>)> _groups() {
    if (_done) return [(t('ফল পাওয়া গেছে', 'Result recorded'), _items)];
    final today = TechnicianFormat.todayDhaka();
    final todayKey = today.year * 10000 + today.month * 100 + today.day;
    final overdue = <FollowUpItem>[];
    final due = <FollowUpItem>[];
    final upcoming = <FollowUpItem>[];
    final undated = <FollowUpItem>[];
    for (final item in _items) {
      final at = TechnicianFormat.parse(item.pregnancyCheckDate);
      if (at == null) {
        undated.add(item);
        continue;
      }
      final key = at.year * 10000 + at.month * 100 + at.day;
      if (key < todayKey) {
        overdue.add(item);
      } else if (key == todayKey) {
        due.add(item);
      } else {
        upcoming.add(item);
      }
    }
    return [
      if (overdue.isNotEmpty) (t('তারিখ পেরিয়ে গেছে', 'Past the date'), overdue),
      if (due.isNotEmpty) (t('আজ', 'Today'), due),
      if (upcoming.isNotEmpty) (t('এই সপ্তাহে', 'Coming up'), upcoming),
      if (undated.isNotEmpty) (t('তারিখ দেওয়া হয়নি', 'No date given'), undated),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pending = _counts.overdue + _counts.today + _counts.upcoming;
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              TelemedTokens.spaceLG,
              TelemedTokens.spaceLG,
              TelemedTokens.spaceLG,
              TelemedTokens.spaceXXL,
            ),
            children: [
              Text(
                t('গর্ভ পরীক্ষার ফলোআপ', 'Pregnancy follow-ups'),
                style: TechnicianText.screenTitle.copyWith(color: theme.colorScheme.onSurface),
              ),
              const SizedBox(height: TelemedTokens.spaceMD),
              Row(
                children: [
                  _tab(
                    theme,
                    label: t('বাকি ${widget.format.digits('$pending')}', 'Due $pending'),
                    selected: !_done,
                    onTap: () => _switchTo(false),
                  ),
                  const SizedBox(width: TelemedTokens.spaceSM),
                  _tab(
                    theme,
                    label: t('ফল পেয়েছি', 'Result recorded'),
                    selected: _done,
                    onTap: () => _switchTo(true),
                  ),
                ],
              ),
              const SizedBox(height: TelemedTokens.spaceMD),
              if (_loading)
                const TechnicianLoadingList(rows: 4)
              else if (_error != null)
                TechnicianErrorState(
                  message: _error!,
                  onRetry: _load,
                  retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
                )
              else if (_items.isEmpty)
                TechnicianEmpty(
                  title: _done
                      ? t('এখনো কোনো ফল লেখা হয়নি', 'No result recorded yet')
                      : t('এই মুহূর্তে কিছু বাকি নেই', 'Nothing is due right now'),
                  body: _done
                      ? t(
                          'ফল দিলে সেটি এখানে জমা থাকবে।',
                          'A result you record is kept here.',
                        )
                      : t(
                          'সেবার শেষে তারিখ দিলে সেগুলো এখানে আসবে।',
                          'Records with a check date appear here.',
                        ),
                  icon: Icons.event_available_outlined,
                )
              else
                for (final group in _groups()) ...[
                  TechnicianSectionTitle(group.$1),
                  for (final item in group.$2)
                    Padding(
                      padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
                      child: _card(theme, item),
                    ),
                  const SizedBox(height: TelemedTokens.spaceMD),
                ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(
    ThemeData theme, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: TelemedTokens.spaceLG, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? theme.colorScheme.primary : theme.colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? theme.colorScheme.primary : theme.dividerColor,
            ),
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

  Widget _card(ThemeData theme, FollowUpItem item) {
    final at = TechnicianFormat.parse(item.pregnancyCheckDate);
    final chip = _chip(theme, item, at);
    return TechnicianCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimalTile(animalType: item.animalType),
              const SizedBox(width: TelemedTokens.spaceMD),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.animalName == null || item.animalName!.trim().isEmpty
                                ? animalLabel(item.animalType, english: widget.english)
                                : item.animalName!.trim(),
                            style: TechnicianText.form.copyWith(
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        ?chip,
                      ],
                    ),
                    if (item.whereLine != null)
                      Text(
                        item.whereLine!,
                        style: TechnicianText.helper.copyWith(color: theme.hintColor),
                      ),
                    if (item.bullLine != null)
                      Text(
                        t('ষাঁড়: ${item.bullLine}', 'Bull: ${item.bullLine}'),
                        style: TechnicianText.helper.copyWith(color: theme.hintColor),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: TelemedTokens.spaceMD),
          Row(
            children: [
              Expanded(
                child: TechnicianPrimaryButton(
                  label: _done
                      ? t('ফল দেখুন', 'See the result')
                      : t('ফল দিন', 'Record a result'),
                  onPressed: () => _openResult(item),
                ),
              ),
              const SizedBox(width: TelemedTokens.spaceMD),
              Expanded(
                child: TechnicianSecondaryButton(
                  label: t('চ্যাট', 'Chat'),
                  icon: Icons.chat_bubble_outline,
                  onPressed: item.requestId.isEmpty ? null : () => _openChat(item),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget? _chip(ThemeData theme, FollowUpItem item, DateTime? at) {
    if (_done) {
      final label = switch ((item.result ?? '').toUpperCase()) {
        'CONFIRMED' => t('গর্ভবতী', 'In calf'),
        'NOT_PREGNANT' => t('গর্ভবতী নয়', 'Not in calf'),
        'UNKNOWN' => t('নিশ্চিত নয়', 'Not certain'),
        _ => t('ফল লেখা হয়েছে', 'Result recorded'),
      };
      final tone = switch ((item.result ?? '').toUpperCase()) {
        'NOT_PREGNANT' => ChipTone.warning,
        'UNKNOWN' => ChipTone.neutral,
        _ => ChipTone.success,
      };
      return TechnicianStatusChip(label: label, tone: tone);
    }
    if (at == null) return null;
    final today = TechnicianFormat.todayDhaka();
    final days = DateTime(
      at.year,
      at.month,
      at.day,
    ).difference(DateTime(today.year, today.month, today.day)).inDays;
    if (days < 0) {
      return TechnicianStatusChip(
        label: t(
          '${widget.format.digits('${-days}')} দিন দেরি',
          '${-days} days late',
        ),
        tone: ChipTone.danger,
      );
    }
    if (days == 0) return TechnicianStatusChip(label: t('আজ', 'Today'), tone: ChipTone.warning);
    return TechnicianStatusChip(
      label: widget.format.shortDate(at),
      tone: ChipTone.info,
    );
  }

  Future<void> _openResult(FollowUpItem item) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TechnicianPregnancyCheckPage(
          api: widget.api,
          format: widget.format,
          errors: widget.errors,
          english: widget.english,
          item: item,
        ),
      ),
    );
    if (saved == true && mounted) {
      setState(() => _loading = true);
      await _load();
    }
  }

  Future<void> _openChat(FollowUpItem item) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TechnicianFarmerChatPage(
          api: widget.api,
          format: widget.format,
          errors: widget.errors,
          english: widget.english,
          requestId: item.requestId,
          title: item.animalName?.trim().isNotEmpty == true
              ? item.animalName!.trim()
              : animalLabel(item.animalType, english: widget.english),
        ),
      ),
    );
  }
}
