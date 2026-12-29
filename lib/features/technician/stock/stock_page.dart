/// C01 — the technician's own shelf.
///
/// The usable total counts what can actually be used: a lot past its expiry is not stock, and counting it would have a
/// technician promise a straw they cannot deliver. Expired lots are not hidden either — they are listed apart with the
/// one action that clears them.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';
import 'bull_page.dart';
import 'add_stock_page.dart';
import 'companies_page.dart';
import 'lot_page.dart';
import 'write_off_page.dart';

class TechnicianStockPage extends StatefulWidget {
  const TechnicianStockPage({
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
  State<TechnicianStockPage> createState() => _TechnicianStockPageState();
}

class _TechnicianStockPageState extends State<TechnicianStockPage> {
  List<SemenStockLot> _lots = const [];
  int _incoming = 0;
  String? _error;
  bool _loading = true;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TechnicianStockPage old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision) _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final stock = await widget.api.company.stock();
      var incoming = 0;
      try {
        incoming = (await widget.api.company.issues(status: 'IN_TRANSIT')).items.length;
      } catch (_) {
        // No company link: nothing is on its way, and that is not an error.
      }
      if (!mounted) return;
      setState(() {
        _lots = stock.items;
        _incoming = incoming;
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final usable = _lots.where((lot) => lot.usable).toList();
    final expired = _lots.where((lot) => lot.expired).toList();
    final low = usable
        .where((lot) => lot.minStock != null && lot.onHand <= lot.minStock!)
        .toList();
    final total = usable.fold<int>(0, (sum, lot) => sum + lot.onHand);
    final byBull = <String, ({SemenStockLot lot, int count})>{};
    for (final lot in usable) {
      final key = lot.bullLine;
      final existing = byBull[key];
      byBull[key] = (lot: lot, count: (existing?.count ?? 0) + lot.onHand);
    }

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
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t('সিমেন স্টক', 'Semen stock'),
                      style: TechnicianText.screenTitle.copyWith(color: theme.colorScheme.onSurface),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _openCompanies(),
                    child: Text(t('কোম্পানি', 'Companies')),
                  ),
                ],
              ),
              const SizedBox(height: TelemedTokens.spaceLG),
              if (_loading)
                const TechnicianLoadingList(rows: 3)
              else if (_error != null)
                TechnicianErrorState(
                  message: _error!,
                  onRetry: _load,
                  retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
                )
              else ...[
                Container(
                  padding: const EdgeInsets.all(TelemedTokens.spaceLG),
                  decoration: BoxDecoration(
                    color: TechnicianColors.of(context).header,
                    borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('হাতে মোট', 'In hand'),
                        style: TechnicianText.label.copyWith(
                          color: TechnicianColors.onHeader.withValues(alpha: 0.85),
                        ),
                      ),
                      Text(
                        t('${widget.format.digits('$total')}টি স্ট্র', '$total straws'),
                        style: TechnicianText.screenTitle.copyWith(
                          fontSize: 30,
                          color: TechnicianColors.onHeader,
                        ),
                      ),
                      if (total == 0)
                        Text(
                          t('এখনো কোনো স্ট্র নেই।', 'No straws yet.'),
                          style: TechnicianText.body.copyWith(
                            color: TechnicianColors.onHeader.withValues(alpha: 0.85),
                          ),
                        )
                      else
                        Text(
                          t(
                            '${widget.format.digits('${byBull.length}')}টি ষাঁড়, ${widget.format.digits('${usable.length}')}টি ব্যাচ',
                            '${byBull.length} bulls, ${usable.length} batches',
                          ),
                          style: TechnicianText.helper.copyWith(
                            color: TechnicianColors.onHeader.withValues(alpha: 0.85),
                          ),
                        ),
                      if (_incoming > 0) ...[
                        const SizedBox(height: TelemedTokens.spaceSM),
                        TechnicianNotice(
                          text: t(
                            '${widget.format.digits('$_incoming')}টি ডেলিভারি পথে আছে।',
                            '$_incoming delivery is on the way.',
                          ),
                          tone: NoticeTone.info,
                          icon: Icons.local_shipping_outlined,
                        ),
                      ],
                    ],
                  ),
                ),
                if (low.isNotEmpty) ...[
                  const SizedBox(height: TelemedTokens.spaceMD),
                  TechnicianNotice(
                    text: t(
                      '${low.first.bullLine} মাত্র ${widget.format.digits('${low.first.onHand}')}টি বাকি। নতুন ডেলিভারি নিন।',
                      '${low.first.bullLine}: only ${low.first.onHand} left. Order more.',
                    ),
                    tone: NoticeTone.warning,
                  ),
                ],
                const SizedBox(height: TelemedTokens.spaceLG),
                TechnicianSectionTitle(t('ব্যবহার করা যাবে', 'Usable')),
                for (final entry in byBull.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
                    child: TechnicianCard(
                      onTap: () => _openLot(entry.value.lot),
                      child: StrawIndicator(
                        bullLabel: entry.key,
                        bullCode: entry.value.lot.bullCode,
                        count: entry.value.count,
                        caption: [
                          if (TechnicianFormat.parse(entry.value.lot.expiresOn) != null)
                            t(
                              'মেয়াদ ${widget.format.shortDate(TechnicianFormat.parse(entry.value.lot.expiresOn))}',
                              'expires ${widget.format.shortDate(TechnicianFormat.parse(entry.value.lot.expiresOn))}',
                            ),
                          if (entry.value.lot.minStock != null && entry.value.lot.onHand <= entry.value.lot.minStock!)
                            t('স্টক কম', 'Low stock'),
                        ].join(' · '),
                      ),
                    ),
                  ),
                if (expired.isNotEmpty) ...[
                  const SizedBox(height: TelemedTokens.spaceLG),
                  TechnicianSectionTitle(t('মেয়াদ শেষ', 'Expired')),
                  for (final lot in expired)
                    Padding(
                      padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
                      child: TechnicianCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        lot.bullLine,
                                        style: TechnicianText.form.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: theme.colorScheme.onSurface,
                                        ),
                                      ),
                                      Text(
                                        t(
                                          'মেয়াদ ${widget.format.shortDate(TechnicianFormat.parse(lot.expiresOn))} · ${widget.format.digits('${lot.onHand}')}টি',
                                          'expired ${widget.format.shortDate(TechnicianFormat.parse(lot.expiresOn))} · ${lot.onHand}',
                                        ),
                                        style: TechnicianText.helper.copyWith(color: theme.hintColor),
                                      ),
                                    ],
                                  ),
                                ),
                                TechnicianStatusChip(
                                  label: t('মেয়াদ শেষ', 'Expired'),
                                  tone: ChipTone.danger,
                                ),
                              ],
                            ),
                            const SizedBox(height: TelemedTokens.spaceSM),
                            TechnicianSecondaryButton(
                              label: t('মেয়াদ শেষ হিসেবে বাদ দিন', 'Write off as expired'),
                              onPressed: () => _writeOff(lot),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: TelemedTokens.spaceLG),
                Row(
                  children: [
                    Expanded(
                      child: TechnicianPrimaryButton(
                        label: t('স্টক যোগ', 'Add stock'),
                        icon: Icons.add,
                        onPressed: _openAddStock,
                      ),
                    ),
                    const SizedBox(width: TelemedTokens.spaceSM),
                    Expanded(
                      child: TechnicianSecondaryButton(
                        label: t('ষাঁড় ও ব্যাচ', 'Bulls'),
                        icon: Icons.science_outlined,
                        onPressed: () => Navigator.of(context)
                            .push(
                              MaterialPageRoute<void>(
                                builder: (_) => TechnicianBullListPage(
                                  api: widget.api,
                                  format: widget.format,
                                  errors: widget.errors,
                                  english: widget.english,
                                  lots: _lots,
                                ),
                              ),
                            )
                            .then((_) => _load()),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAddStock() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TechnicianAddStockPage(
          api: widget.api,
          format: widget.format,
          errors: widget.errors,
          english: widget.english,
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openCompanies() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TechnicianCompaniesPage(
          api: widget.api,
          format: widget.format,
          errors: widget.errors,
          english: widget.english,
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openLot(SemenStockLot lot) async {    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TechnicianLotPage(
          api: widget.api,
          format: widget.format,
          errors: widget.errors,
          english: widget.english,
          lotId: lot.lotId,
          title: lot.bullLine,
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _writeOff(SemenStockLot lot) async {
    final done = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TechnicianWriteOffPage(
          api: widget.api,
          format: widget.format,
          errors: widget.errors,
          english: widget.english,
          lotId: lot.lotId,
          bullLine: lot.bullLine,
          onHand: lot.onHand,
          expired: true,
        ),
      ),
    );
    if (done == true && mounted) _load();
  }
}
