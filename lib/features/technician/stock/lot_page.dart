/// C02 — one lot, and the ledger that built it.
///
/// Every number on this screen comes from the lot's own movements. The running balance is the server's, not a total
/// the app adds up, because a ledger the app recomputes is a second opinion the technician cannot act on.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';
import 'write_off_page.dart';

class TechnicianLotPage extends StatefulWidget {
  const TechnicianLotPage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
    required this.lotId,
    required this.title,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;
  final String lotId;
  final String title;

  @override
  State<TechnicianLotPage> createState() => _TechnicianLotPageState();
}

class _TechnicianLotPageState extends State<TechnicianLotPage> {
  SemenStockLot? _lot;
  String? _error;
  bool _loading = true;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final lot = await widget.api.company.lot(widget.lotId);
      if (!mounted) return;
      setState(() {
        _lot = lot;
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

  Future<void> _writeOff({required bool expired}) async {
    final lot = _lot;
    if (lot == null) return;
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
          expired: expired,
        ),
      ),
    );
    if (done == true && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lot = _lot;
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lot?.bullLine ?? widget.title,
              style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
            ),
            if (lot != null && lot.batchNo != null)
              Text(
                t('ব্যাচ ${lot.batchNo}', 'Batch ${lot.batchNo}'),
                style: TechnicianText.helper.copyWith(color: theme.hintColor),
              ),
          ],
        ),
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(TelemedTokens.spaceLG),
              child: TechnicianLoadingList(rows: 4),
            )
          : _error != null
          ? ListView(
              padding: const EdgeInsets.all(TelemedTokens.spaceLG),
              children: [
                TechnicianErrorState(
                  message: _error!,
                  onRetry: _load,
                  retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
                ),
              ],
            )
          : lot == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                TelemedTokens.spaceLG,
                TelemedTokens.spaceMD,
                TelemedTokens.spaceLG,
                TelemedTokens.spaceXXL,
              ),
              children: [
                TechnicianCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('হাতে আছে', 'On hand'),
                        style: TechnicianText.label.copyWith(color: theme.hintColor),
                      ),
                      Text(
                        t(
                          '${widget.format.digits('${lot.onHand}')}টি স্ট্র',
                          '${lot.onHand} straws',
                        ),
                        style: TechnicianText.screenTitle.copyWith(
                          fontSize: 28,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: TelemedTokens.spaceSM),
                      StrawIndicator(
                        bullLabel: lot.bullLine,
                        bullCode: lot.bullCode,
                        count: lot.onHand,
                      ),
                      const SizedBox(height: TelemedTokens.spaceSM),
                      TechnicianKeyValueList(
                        rows: [
                          KeyValueRow('ব্যাচ', 'Batch', lot.batchNo),
                          KeyValueRow(
                            'মেয়াদ',
                            'Expires',
                            TechnicianFormat.parse(lot.expiresOn) == null
                                ? null
                                : widget.format.date(TechnicianFormat.parse(lot.expiresOn)),
                          ),
                          KeyValueRow(
                            'এসেছে',
                            'From',
                            widget.english
                                ? lot.companyNameEn
                                : (lot.companyNameBn ?? lot.companyNameEn),
                          ),
                          KeyValueRow('ব্যবহার হয়েছে', 'Used', widget.format.digits('${lot.used}')),
                        ],
                        english: widget.english,
                        hideWhenEmpty: true,
                      ),
                    ],
                  ),
                ),
                if (lot.expired) ...[
                  const SizedBox(height: TelemedTokens.spaceMD),
                  TechnicianNotice(
                    text: t(
                      'এই লটের মেয়াদ শেষ। ব্যবহার করা যাবে না।',
                      'This lot has expired and cannot be used.',
                    ),
                    tone: NoticeTone.danger,
                  ),
                ],
                const SizedBox(height: TelemedTokens.spaceLG),
                TechnicianSectionTitle(t('আসা-যাওয়ার হিসাব', 'Movements')),
                if (lot.movements.isEmpty)
                  Text(
                    t('এখনো কোনো হিসাব নেই।', 'No movements yet.'),
                    style: TechnicianText.body.copyWith(color: theme.hintColor),
                  )
                else
                  TechnicianCard(
                    child: Column(
                      children: [
                        for (var i = 0; i < lot.movements.length; i++) ...[
                          if (i > 0) Divider(height: 1, color: theme.dividerColor),
                          _movementRow(theme, lot.movements[i]),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: TelemedTokens.spaceLG),
                TechnicianDangerButton(
                  label: lot.expired
                      ? t('মেয়াদ শেষ হিসেবে বাদ দিন', 'Write off as expired')
                      : t('নষ্ট বা গরমিল জানান', 'Report damaged or a mismatch'),
                  onPressed: () => _writeOff(expired: lot.expired),
                ),
              ],
            ),
    );
  }

  Widget _movementRow(ThemeData theme, SemenLotMovement movement) {
    final delta = movement.quantityDelta;
    final sign = delta > 0 ? '+' : '';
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
                  _movementLabel(movement),
                  style: TechnicianText.form.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Text(
                  widget.format.dateTime(TechnicianFormat.parse(movement.createdAt)),
                  style: TechnicianText.helper.copyWith(color: theme.hintColor),
                ),
                if (movement.reason.trim().isNotEmpty)
                  Text(
                    movement.reason,
                    style: TechnicianText.helper.copyWith(color: theme.hintColor),
                  ),
              ],
            ),
          ),
          const SizedBox(width: TelemedTokens.spaceSM),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$sign${widget.format.digits('$delta')}',
                style: TechnicianText.form.copyWith(
                  fontWeight: FontWeight.w700,
                  color: delta > 0 ? theme.colorScheme.primary : theme.colorScheme.error,
                ),
              ),
              Text(
                t(
                  'থাকল ${widget.format.digits('${movement.balanceAfter}')}',
                  'left ${movement.balanceAfter}',
                ),
                style: TechnicianText.helper.copyWith(color: theme.hintColor),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _movementLabel(SemenLotMovement movement) => switch (movement.type) {
    'USED' => t('সেবায় ব্যবহার', 'Used in a service'),
    'RECEIVED' => t('ডেলিভারি গ্রহণ', 'Delivery received'),
    'DAMAGED' => t('নষ্ট', 'Damaged'),
    'EXPIRED_WRITEOFF' => t('মেয়াদ শেষে বাদ', 'Expired write-off'),
    'OPENING_BALANCE' => t('শুরুর হিসাব', 'Opening balance'),
    'CORRECTION' => t('সংশোধন', 'Correction'),
    'RELEASED' => t('রিজার্ভ ছাড়া', 'Reservation released'),
    'RESERVED' => t('রিজার্ভ', 'Reserved'),
    'TRANSFER' => t('হস্তান্তর', 'Transferred'),
    _ => t('হিসাব', 'Movement'),
  };
}
