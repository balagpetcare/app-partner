/// B08 and B09 — the record as it was written, and the confirmation that it was.
///
/// Both screens read the record the server stored. Nothing is reconstructed from the draft: if the screen says a straw
/// was used, the ledger says so too.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

/// Shown straight after a successful completion. The lot's remaining balance is re-read, not assumed.
class TechnicianRecordSavedPage extends StatefulWidget {
  const TechnicianRecordSavedPage({
    super.key,
    required this.api,
    required this.format,
    required this.english,
    required this.record,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final bool english;
  final TechnicianRecord record;

  @override
  State<TechnicianRecordSavedPage> createState() => _TechnicianRecordSavedPageState();
}

class _TechnicianRecordSavedPageState extends State<TechnicianRecordSavedPage> {
  int? _onHandAfter;
  bool _loaded = false;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _readStock();
  }

  Future<void> _readStock() async {
    try {
      final stock = await widget.api.company.stock();
      final batchId = widget.record.semenBatchId;
      SemenStockLot? lot;
      for (final row in stock.items) {
        if (batchId != null && row.batchId == batchId) {
          lot = row;
          break;
        }
        if (batchId == null && row.batchNo == widget.record.semenBatchNo) {
          lot = row;
          break;
        }
      }
      if (!mounted) return;
      setState(() {
        _onHandAfter = lot?.onHand;
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final record = widget.record;
    final straws = record.strawCount ?? 1;
    final after = _onHandAfter;
    final before = after == null ? null : after + straws;
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        title: Text(
          t('সেবা সম্পন্ন', 'Service completed'),
          style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          TelemedTokens.spaceLG,
          TelemedTokens.spaceLG,
          TelemedTokens.spaceLG,
          TelemedTokens.spaceXXL,
        ),
        children: [
          TechnicianNotice(
            text: t('রেকর্ডটি সার্ভারে জমা হয়েছে।', 'The record has been saved on the server.'),
            tone: NoticeTone.success,
          ),
          const SizedBox(height: TelemedTokens.spaceMD),
          TechnicianCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TechnicianSectionTitle(t('স্টক', 'Stock')),
                if (!_loaded)
                  const TechnicianLoadingList(rows: 1)
                else if (before == null || after == null)
                  Text(
                    t('স্টকের হিসাব এখন পাওয়া গেল না।', 'The stock figure is not available right now.'),
                    style: TechnicianText.body.copyWith(color: theme.hintColor),
                  )
                else
                  TechnicianKeyValueList(
                    rows: [
                      KeyValueRow('আগে', 'Before', widget.format.digits('$before')),
                      KeyValueRow('এখন', 'Now', widget.format.digits('$after')),
                      KeyValueRow('কমেছে', 'Used', widget.format.digits('$straws')),
                    ],
                    english: widget.english,
                  ),
              ],
            ),
          ),
          const SizedBox(height: TelemedTokens.spaceMD),
          TechnicianCard(
            child: TechnicianKeyValueList(
              rows: [
                KeyValueRow(
                  'প্রাণী',
                  'Animal',
                  animalLabel(record.animalType, english: widget.english),
                ),
                KeyValueRow('তারিখ', 'Date', widget.format.dateTime(TechnicianFormat.parse(record.serviceDate))),
                KeyValueRow('সিমেন', 'Semen', record.bullLine),
                KeyValueRow(
                  'ফলোআপ',
                  'Follow-up',
                  record.nextFollowUpDate == null
                      ? null
                      : widget.format.date(TechnicianFormat.parse(record.nextFollowUpDate)),
                ),
                KeyValueRow('টাকা', 'Money', widget.format.taka(double.tryParse(record.totalFee ?? '') ?? 0)),
              ],
              english: widget.english,
            ),
          ),
        ],
      ),
      bottomNavigationBar: TechnicianBottomBar(
        primary: TechnicianPrimaryButton(
          label: t('ঠিক আছে', 'Done'),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }
}

/// B09 — a finished record, read only.
class TechnicianRecordPage extends StatefulWidget {
  const TechnicianRecordPage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
    required this.recordId,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;
  final String recordId;

  @override
  State<TechnicianRecordPage> createState() => _TechnicianRecordPageState();
}

class _TechnicianRecordPageState extends State<TechnicianRecordPage> {
  TechnicianRecord? _record;
  String? _error;
  bool _loading = true;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final record = await widget.api.record(widget.recordId);
      if (!mounted) return;
      setState(() {
        _record = record;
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
    final record = _record;
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          t('সেবার রেকর্ড', 'Service record'),
          style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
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
          : record == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                TelemedTokens.spaceLG,
                TelemedTokens.spaceMD,
                TelemedTokens.spaceLG,
                TelemedTokens.spaceXXL,
              ),
              children: [
                _resultBanner(theme, record),
                const SizedBox(height: TelemedTokens.spaceMD),
                TechnicianCard(
                  child: TechnicianKeyValueList(
                    rows: [
                      KeyValueRow(
                        'প্রাণী',
                        'Animal',
                        [
                          animalLabel(record.animalType, english: widget.english),
                          if (record.breedOrSemenType != null) record.breedOrSemenType!,
                        ].join(', '),
                      ),
                      KeyValueRow(
                        'তারিখ',
                        'Date',
                        widget.format.dateTime(TechnicianFormat.parse(record.serviceDate)),
                      ),
                      KeyValueRow(
                        'প্রজননের সময়',
                        'Insemination time',
                        record.inseminationTime == null
                            ? null
                            : widget.format.time(TechnicianFormat.parse(record.inseminationTime)),
                      ),
                      KeyValueRow('সিমেন', 'Semen', record.bullLine),
                      KeyValueRow(
                        'স্ট্র',
                        'Straws',
                        record.strawCount == null
                            ? null
                            : t(
                                '${widget.format.digits('${record.strawCount}')}টি',
                                '${record.strawCount}',
                              ),
                      ),
                      KeyValueRow(
                        'টাকা',
                        'Money',
                        record.totalFee == null
                            ? null
                            : widget.format.taka(double.tryParse(record.totalFee!) ?? 0),
                      ),
                      KeyValueRow(
                        'পরিশোধ',
                        'Payment',
                        widget.english
                            ? paymentStatusEn(record.paymentStatus)
                            : paymentStatusBn(record.paymentStatus),
                      ),
                      KeyValueRow(
                        'ফলোআপ',
                        'Follow-up',
                        record.nextFollowUpDate == null
                            ? null
                            : widget.format.date(TechnicianFormat.parse(record.nextFollowUpDate)),
                      ),
                    ],
                    english: widget.english,
                  ),
                ),
                const SizedBox(height: TelemedTokens.spaceMD),
                TechnicianCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TechnicianSectionTitle(t('সেবার নোট', 'Service note')),
                      Text(
                        record.serviceNote.trim().isEmpty
                            ? t('তথ্য নেই', 'No data')
                            : record.serviceNote,
                        style: TechnicianText.body.copyWith(color: theme.colorScheme.onSurface),
                      ),
                      if (record.heatObservation != null) ...[
                        const SizedBox(height: TelemedTokens.spaceMD),
                        TechnicianSectionTitle(t('হিটের পর্যবেক্ষণ', 'Heat observation')),
                        Text(
                          record.heatObservation!,
                          style: TechnicianText.body.copyWith(color: theme.colorScheme.onSurface),
                        ),
                      ],
                    ],
                  ),
                ),
                if (record.pregnancyChecks.isNotEmpty) ...[
                  const SizedBox(height: TelemedTokens.spaceMD),
                  TechnicianCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TechnicianSectionTitle(t('গর্ভ পরীক্ষার ফল', 'Pregnancy checks')),
                        for (final check in record.pregnancyChecks)
                          TechnicianKeyValueList(
                            rows: [
                              KeyValueRow(
                                'ফল',
                                'Result',
                                pregnancyResultBn(check.result) != null
                                    ? (widget.english
                                          ? pregnancyResultEn(check.result)
                                          : pregnancyResultBn(check.result))
                                    : null,
                              ),
                              KeyValueRow(
                                'তারিখ',
                                'Date',
                                widget.format.date(TechnicianFormat.parse(check.checkedOn)),
                              ),
                            ],
                            english: widget.english,
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _resultBanner(ThemeData theme, TechnicianRecord record) {
    if (record.pregnancyChecks.isEmpty) {
      return TechnicianNotice(
        text: t('গর্ভ পরীক্ষার ফল এখনো দেওয়া হয়নি।', 'No pregnancy check recorded yet.'),
        tone: NoticeTone.info,
        icon: Icons.help_outline,
      );
    }
    final result = record.pregnancyChecks.last.result;
    final text = widget.english ? pregnancyResultEn(result) : pregnancyResultBn(result);
    final tone = switch (result) {
      'CONFIRMED' => NoticeTone.success,
      'NOT_PREGNANT' => NoticeTone.danger,
      _ => NoticeTone.info,
    };
    return TechnicianNotice(text: text ?? t('তথ্য নেই', 'No data'), tone: tone);
  }
}

/// The three outcomes, in the workspace's words. `UNKNOWN` is a real answer — the check was made and did not settle it.
String? pregnancyResultBn(String result) => switch (result) {
  'CONFIRMED' => 'গর্ভ হয়েছে',
  'NOT_PREGNANT' => 'গর্ভ হয়নি',
  'UNKNOWN' => 'নিশ্চিত হওয়া যায়নি',
  _ => null,
};

String? pregnancyResultEn(String result) => switch (result) {
  'CONFIRMED' => 'Pregnant',
  'NOT_PREGNANT' => 'Not pregnant',
  'UNKNOWN' => 'Not certain yet',
  _ => null,
};
