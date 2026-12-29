/// B05, B06, B07 — the record, in three steps, written once the service is done.
///
/// The draft lives in this widget until the last button, and only the last button writes: a half-written record is not
/// a thing the server has heard of, so a dropped connection loses nothing but the typing. The stock is drawn from the
/// technician's own lots, and completing the service is what takes the straw — the app never calls `use` for the same
/// service, or the shelf would be drawn down twice.
///
/// Every field is also written to [TechnicianDraftStore] as it changes, because the technician is standing in a shed
/// with one bar of signal: the screen closing, the phone ringing or the connection dying must not cost them the note
/// and the batch. A failed send leaves the draft marked "পাঠানো বাকি" until the server confirms; a send whose result
/// is unknown is settled by fetching the request first, never by sending a second record.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/network/partner_api.dart';
import '../data/technician_api.dart';
import '../data/technician_draft_store.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';
import '../stock/add_stock_page.dart';
import '../stock/lot_page.dart';

class TechnicianRecordFlowPage extends StatefulWidget {
  const TechnicianRecordFlowPage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
    required this.requestId,
    required this.animalType,
    required this.requestedBreed,
    this.animalName,
    this.suggestedFee,
    this.service,
    this.request,
    this.drafts,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;
  final String requestId;
  final String animalType;
  final String? requestedBreed;
  final String? animalName;
  final String? suggestedFee;
  final RequestedService? service;

  /// The request itself, for the farmer's own words about heat and illness. Null when the caller only has the
  /// summary, in which case those two blocks are simply not drawn.
  final TechnicianRequest? request;

  /// Where the draft is kept. Tests pass nothing; a handset uses secure storage.
  final TechnicianDraftStore? drafts;

  @override
  State<TechnicianRecordFlowPage> createState() => _TechnicianRecordFlowPageState();
}

class _TechnicianRecordFlowPageState extends State<TechnicianRecordFlowPage> {
  final _note = TextEditingController();
  final _heat = TextEditingController();
  final _strawId = TextEditingController();
  final _total = TextEditingController();
  late final TechnicianDraftStore _drafts = widget.drafts ?? TechnicianDraftStore();

  int _step = 0;
  bool _loadingStock = true;
  bool _busy = false;
  String? _stockError;
  String? _fieldError;
  String? _blockingError;

  /// The record was written to the phone but not confirmed by the server. Shown as "পাঠানো বাকি" with a retry.
  bool _pendingSend = false;

  /// Owner of the draft: the technician's own profile id, read from the session. Null until the first load, and the
  /// draft is simply not kept when it could not be read.
  String? _owner;

  List<SemenStockLot> _lots = const [];
  String? _lotId;
  int _strawCount = 1;
  // Now, not today's date: `todayDhaka()` is midnight UTC, which a Dhaka clock reads as six in the morning.
  DateTime _inseminationAt = DateTime.now();
  DateTime? _pregnancyCheckDate;
  String _payment = 'CASH_PAID';
  Timer? _saveTimer;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    final suggested = widget.suggestedFee ?? widget.service?.suggestedTotal?.toStringAsFixed(0);
    if (suggested != null) {
      final parsed = double.tryParse(suggested);
      if (parsed != null) _total.text = widget.format.digits(parsed.toStringAsFixed(0));
    }
    _restore();
    _loadStock();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _note.dispose();
    _heat.dispose();
    _strawId.dispose();
    _total.dispose();
    super.dispose();
  }

  // ── the draft ────────────────────────────────────────────────────────────────────────────────────────────

  Future<void> _restore() async {
    final owner = await widget.api.ownerId();
    if (owner == null || !mounted) return;
    _owner = owner;
    final saved = await _drafts.load(owner, widget.requestId);
    if (saved == null || !mounted) return;
    setState(() {
      _heat.text = '${saved['heat'] ?? ''}';
      _strawId.text = '${saved['strawId'] ?? ''}';
      _note.text = '${saved['note'] ?? ''}';
      _total.text = widget.format.digits('${saved['total'] ?? _total.text}');
      _lotId = saved['lotId'] as String?;
      _strawCount = (saved['strawCount'] as num?)?.toInt() ?? 1;
      _payment = '${saved['payment'] ?? 'CASH_PAID'}';
      _inseminationAt = TechnicianFormat.parse(saved['inseminationAt']) ?? _inseminationAt;
      _pregnancyCheckDate = TechnicianFormat.parse(saved['pregnancyCheckDate']);
      _pendingSend = saved['pendingSend'] == true;
    });
    if (_pendingSend) await _settlePendingSend();
  }

  /// Writes the draft now. Called on every change, debounced for typing so a note does not hit the keystore per key.
  void _persist({bool soon = false}) {
    void write() {
      final owner = _owner;
      if (owner == null) return;
      _drafts.save(owner, widget.requestId, {
        'requestId': widget.requestId,
        // The animal and the breed ride along so the jobs list can name the unsent record without fetching the request
        // again while offline — which is exactly when it cannot.
        'animalName': widget.animalName,
        'animalType': widget.animalType,
        'breed': widget.requestedBreed,
        'heat': _heat.text,
        'strawId': _strawId.text,
        'note': _note.text,
        'total': TechnicianFormat.latinDigits(_total.text),
        'payment': _payment,
        'lotId': _lotId,
        'strawCount': _strawCount,
        'inseminationAt': _inseminationAt.toUtc().toIso8601String(),
        'pregnancyCheckDate': _pregnancyCheckDate?.toUtc().toIso8601String(),
        'pendingSend': _pendingSend,
      });
    }

    if (!soon) {
      _saveTimer?.cancel();
      write();
      return;
    }
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), write);
  }

  /// A send that failed left the record on the phone. Fetch the request first: if the server did write it, the record
  /// is already sent and sending again would either fail or charge the stock twice.
  Future<void> _settlePendingSend() async {
    try {
      final fresh = await widget.api.request(widget.requestId);
      if (!mounted) return;
      if (fresh.status == 'COMPLETED') {
        if (_owner != null) await _drafts.clear(_owner!, widget.requestId);
        if (!mounted) return;
        setState(() => _pendingSend = false);
        return;
      }
      setState(() => _pendingSend = true);
    } catch (_) {
      // Still offline. The draft stays marked and the retry stays on screen; nothing is lost by waiting.
    }
  }

  Future<void> _loadStock() async {
    setState(() {
      _loadingStock = true;
      _stockError = null;
    });
    try {
      final stock = await widget.api.company.stock();
      if (!mounted) return;
      setState(() {
        _lots = stock.items;
        _lotId = _preselect(_lots.where((lot) => lot.usable).toList()) ?? _lotId;
        _loadingStock = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _stockError = widget.errors.of(error).text(widget.english);
        _loadingStock = false;
      });
    }
  }

  /// The requested bull is preselected only when this technician actually holds it; anything else would be a guess
  /// that ends with a straw off the wrong bull.
  String? _preselect(List<SemenStockLot> lots) {
    final wanted = (widget.requestedBreed ?? '').trim().toLowerCase();
    if (wanted.isEmpty) return lots.length == 1 ? lots.first.lotId : null;
    for (final lot in lots) {
      final haystack = [lot.bullCode ?? '', lot.bullNameBn ?? '', lot.bullNameEn ?? '']
          .join(' ')
          .toLowerCase();
      if (haystack.contains(wanted)) return lot.lotId;
    }
    return null;
  }

  List<SemenStockLot> get _usableLots => _lots.where((lot) => lot.usable).toList();

  List<SemenStockLot> get _unusableLots => _lots.where((lot) => !lot.usable).toList();

  SemenStockLot? get _selectedLot {
    for (final lot in _lots) {
      if (lot.lotId == _lotId && lot.usable) return lot;
    }
    return null;
  }

  void _next() {
    setState(() => _fieldError = null);
    if (_step == 1) {
      if (_selectedLot == null) {
        setState(() => _fieldError = t('কোন ব্যাচের স্ট্র ব্যবহার করেছেন বেছে নিন', 'Choose the batch you used'));
        return;
      }
      if (_strawCount > _selectedLot!.onHand) {
        setState(() => _fieldError = t('স্টকে এত স্ট্র নেই', 'That many straws are not in stock'));
        return;
      }
    }
    if (_step == 2) {
      if (_note.text.trim().isEmpty) {
        setState(() => _fieldError = t('সেবার নোট লিখুন', 'Write a service note'));
        return;
      }
      final total = TechnicianFormat.parseAmount(_total.text);
      if (total == null || total < 0) {
        setState(() => _fieldError = t('টাকার পরিমাণ ঠিক নয়', 'The amount is not valid'));
        return;
      }
      _submit();
      return;
    }
    setState(() => _step += 1);
    _persist();
  }

  Future<void> _submit() async {
    final lot = _selectedLot;
    if (lot == null) return;
    setState(() {
      _busy = true;
      _blockingError = null;
    });
    // Marked before the call: if the connection dies mid-flight the phone already knows the record may be out.
    _pendingSend = true;
    _persist();
    try {
      final result = await widget.api.complete(
        widget.requestId,
        RecordDraft(
          serviceDate: _inseminationAt,
          animalType: widget.animalType,
          serviceNote: _note.text,
          paymentStatus: _payment,
          semenBatchId: lot.batchId,
          semenBatch: lot.batchNo,
          breedOrSemenType: widget.requestedBreed,
          strawId: _strawId.text.trim().isEmpty ? null : _strawId.text.trim(),
          strawCount: _strawCount,
          heatObservation: _heat.text.trim().isEmpty ? null : _heat.text.trim(),
          inseminationTime: _inseminationAt,
          pregnancyCheckDate: _pregnancyCheckDate,
          totalFee: TechnicianFormat.parseAmount(_total.text),
        ),
      );
      _pendingSend = false;
      final owner = _owner;
      if (owner != null) await _drafts.clear(owner, widget.requestId);
      if (!mounted) return;
      Navigator.of(context).pop(result.record);
    } catch (error) {
      if (!mounted) return;
      final failure = widget.errors.of(error);
      setState(() {
        _busy = false;
        // A rejection is an answer: nothing was written, so the draft is kept but is not "waiting to be sent". Only a
        // send whose outcome is unknown (no network, a timeout, a server fault) stays marked for a retry.
        _pendingSend = !_rejected(error);
        if (failure.blocking) {
          _blockingError = failure.text(widget.english);
        } else {
          _fieldError = failure.text(widget.english);
        }
      });
      _persist();
    }
  }

  /// True when the server read the record and said no.
  static bool _rejected(Object error) =>
      error is ApiFailure &&
      error.status >= 400 &&
      error.status < 500 &&
      error.status != 408 &&
      error.status != 429;

  Future<void> _pickInseminationTime() async {
    // Both pickers work in Dhaka wall-clock time, like every date on screen.
    final now = TechnicianFormat.dhaka(DateTime.now())!;
    final current = TechnicianFormat.dhaka(_inseminationAt)!;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: _earlier(current, now.subtract(const Duration(days: 7))),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return;
    final combined = DateTime.utc(
      picked.year,
      picked.month,
      picked.day,
      time.hour,
      time.minute,
    ).subtract(const Duration(hours: 6));
    // A future insemination is not a thing that happened, and the server rejects it anyway.
    if (combined.isAfter(DateTime.now())) {
      setState(() => _fieldError = t('ভবিষ্যতের সময় দেওয়া যাবে না', 'A future time is not allowed'));
      return;
    }
    setState(() {
      _inseminationAt = combined;
      _fieldError = null;
    });
    _persist();
  }

  /// A restored draft can be older than the seven-day window, and the picker rejects a first date after its value.
  static DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope<Object?>(
      canPop: _step == 0 && !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_step > 0) setState(() => _step -= 1);
      },
      child: Scaffold(
        backgroundColor: theme.colorScheme.surface,
        appBar: AppBar(
          backgroundColor: theme.colorScheme.surface,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: t('ফিরুন', 'Back'),
            onPressed: _busy
                ? null
                : () {
                    if (_step == 0) {
                      Navigator.of(context).pop();
                    } else {
                      setState(() => _step -= 1);
                    }
                  },
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t('সেবার রেকর্ড', 'Service record'),
                style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
              ),
              Text(
                [
                  widget.animalName ?? animalLabel(widget.animalType, english: widget.english),
                  if (widget.requestedBreed != null) widget.requestedBreed!,
                ].join(', '),
                style: TechnicianText.helper.copyWith(color: theme.hintColor),
              ),
            ],
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(
            TelemedTokens.spaceLG,
            TelemedTokens.spaceMD,
            TelemedTokens.spaceLG,
            TelemedTokens.spaceXXL,
          ),
          children: [
            StepProgressHeader(
              step: _step + 1,
              total: 3,
              title: switch (_step) {
                0 => t('ধাপ ১/৩: প্রাণী ও হিট', 'Step 1/3: animal and heat'),
                1 => t('ধাপ ২/৩: সিমেন', 'Step 2/3: semen'),
                _ => t('ধাপ ৩/৩: টাকা ও নিশ্চিত', 'Step 3/3: money and confirm'),
              },
            ),
            const SizedBox(height: TelemedTokens.spaceLG),
            if (_pendingSend) ...[
              TechnicianNotice(
                text: t(
                  'পাঠানো বাকি — লেখাটা এই ফোনে রাখা আছে, সার্ভারে যায়নি।',
                  'Not sent yet — the record is saved on this phone but has not reached the server.',
                ),
                tone: NoticeTone.warning,
                icon: Icons.cloud_off_outlined,
                action: TechnicianSecondaryButton(
                  label: t('আবার পাঠান', 'Send again'),
                  busy: _busy,
                  onPressed: _retrySend,
                ),
              ),
              const SizedBox(height: TelemedTokens.spaceMD),
            ],
            if (_blockingError != null) ...[
              TechnicianNotice(
                text: _blockingError!,
                tone: NoticeTone.danger,
                icon: Icons.error_outline,
              ),
              const SizedBox(height: TelemedTokens.spaceMD),
            ],
            if (_fieldError != null) ...[
              TechnicianNotice(text: _fieldError!, tone: NoticeTone.danger),
              const SizedBox(height: TelemedTokens.spaceMD),
            ],
            ...switch (_step) {
              0 => _stepAnimal(theme),
              1 => _stepSemen(theme),
              _ => _stepMoney(theme),
            },
          ],
        ),
        bottomNavigationBar: TechnicianBottomBar(
          notice: _step == 0 ? null : Text(
            t(
              'নিশ্চিত করলে স্টক থেকে ${widget.format.digits('$_strawCount')}টি স্ট্র কমবে।',
              'Confirming takes $_strawCount straw(s) off your stock.',
            ),
            style: TechnicianText.helper.copyWith(color: theme.hintColor),
          ),
          primary: TechnicianPrimaryButton(
            label: _step == 2
                ? t('সেবা সম্পন্ন করুন', 'Complete the service')
                : t('পরের ধাপ', 'Next step'),
            busy: _busy,
            onPressed: _next,
          ),
        ),
      ),
    );
  }

  List<Widget> _stepAnimal(ThemeData theme) {
    final request = widget.request;
    final heatSymptoms = request?.heatSymptoms?.trim() ?? '';
    final lastHeat = TechnicianFormat.parse(request?.lastHeatDate);
    final illness = request?.healthIssueNote?.trim() ?? '';
    final history = request?.previousAiHistory?.trim() ?? '';
    return [
      TechnicianCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TechnicianSectionTitle(t('প্রাণী', 'Animal')),
            TechnicianKeyValueList(
              rows: [
                KeyValueRow(
                  'প্রাণী',
                  'Animal',
                  widget.animalName ??
                      animalLabel(widget.animalType, english: widget.english),
                ),
                KeyValueRow('জাত', 'Breed', widget.requestedBreed),
                if (request?.animalAge != null) KeyValueRow('বয়স', 'Age', widget.format.digits(request!.animalAge!)),
              ],
              english: widget.english,
            ),
          ],
        ),
      ),
      // The farmer's own words, shown as they wrote them. Nothing here is summarised or interpreted: the technician
      // reads the same sentence the farmer typed, because a re-worded symptom is a different symptom.
      if (heatSymptoms.isNotEmpty || lastHeat != null) ...[
        const SizedBox(height: TelemedTokens.spaceMD),
        TechnicianCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TechnicianSectionTitle(t('খামারির বলা হিটের তথ্য', 'Heat information from the farmer')),
              if (lastHeat != null)
                TechnicianKeyValueList(
                  rows: [KeyValueRow('শেষ হিট', 'Last heat', widget.format.shortDate(lastHeat))],
                  english: widget.english,
                ),
              if (heatSymptoms.isNotEmpty) ...[
                const SizedBox(height: TelemedTokens.spaceXS),
                Text(heatSymptoms, style: TechnicianText.body.copyWith(color: theme.colorScheme.onSurface)),
              ],
            ],
          ),
        ),
      ],
      if (history.isNotEmpty) ...[
        const SizedBox(height: TelemedTokens.spaceMD),
        TechnicianCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TechnicianSectionTitle(t('আগের কৃত্রিম প্রজনন', 'Previous inseminations')),
              Text(history, style: TechnicianText.body.copyWith(color: theme.colorScheme.onSurface)),
            ],
          ),
        ),
      ],
      if (illness.isNotEmpty) ...[
        const SizedBox(height: TelemedTokens.spaceMD),
        TechnicianNotice(
          text: t('খামারি অসুস্থতার কথা জানিয়েছেন: $illness', 'The farmer reported an illness: $illness'),
          tone: NoticeTone.warning,
          icon: Icons.medical_information_outlined,
        ),
      ],
      const SizedBox(height: TelemedTokens.spaceMD),
      TechnicianNotice(
        text: t(
          'প্রাণী অসুস্থ মনে হলে সেবা না দিয়ে ডাক্তারের পরামর্শ নিন।',
          'If the animal looks ill, do not give the service. Ask a veterinarian.',
        ),
        tone: NoticeTone.warning,
      ),
      const SizedBox(height: TelemedTokens.spaceMD),
      TextField(
        controller: _heat,
        maxLines: 3,
        style: TechnicianText.form,
        onChanged: (_) => _persist(soon: true),
        decoration: InputDecoration(
          labelText: t('আপনি কী দেখেছেন', 'What you observed'),
          helperText: t('হিটের লক্ষণ, খামারি যা বলেছেন', 'Heat signs, what the farmer said'),
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: TelemedTokens.spaceMD),
      TechnicianCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TechnicianSectionTitle(t('প্রজননের সময়', 'Insemination time')),
            Text(
              widget.format.dateTime(_inseminationAt),
              style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
            ),
            const SizedBox(height: TelemedTokens.spaceSM),
            TechnicianSecondaryButton(
              label: t('সময় বদলান', 'Change the time'),
              icon: Icons.schedule,
              onPressed: _pickInseminationTime,
            ),
          ],
        ),
      ),
      const SizedBox(height: TelemedTokens.spaceMD),
      TextField(
        controller: _strawId,
        maxLength: 64,
        style: TechnicianText.form,
        onChanged: (_) => _persist(soon: true),
        decoration: InputDecoration(
          labelText: t('স্ট্র নম্বর (ঐচ্ছিক)', 'Straw number (optional)'),
          border: const OutlineInputBorder(),
        ),
      ),
    ];
  }

  List<Widget> _stepSemen(ThemeData theme) {
    if (_loadingStock) {
      return const [TechnicianLoadingList(rows: 3)];
    }
    if (_stockError != null) {
      return [
        TechnicianErrorState(
          message: _stockError!,
          onRetry: _loadStock,
          retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
        ),
      ];
    }
    final usable = _usableLots;
    final unusable = _unusableLots;
    final lot = _selectedLot;
    final remaining = lot == null ? null : lot.onHand - _strawCount;
    return [
      if (usable.isEmpty)
        TechnicianNotice(
          text: t(
            'ব্যবহারযোগ্য স্ট্র নেই। অন্য ব্যাচ যোগ করুন বা ডেলিভারি নিন।',
            'No usable straws. Add another batch or receive a delivery.',
          ),
          tone: NoticeTone.warning,
          icon: Icons.inventory_2_outlined,
        )
      else ...[
        TechnicianSectionTitle(t('কোন ব্যাচের স্ট্র', 'Which batch')),
        for (final option in usable)
          Padding(
            padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
            child: TechnicianRadioCard(
              label: option.bullLine,
              caption: [
                if (option.batchNo != null) t('ব্যাচ ${option.batchNo}', 'Batch ${option.batchNo}'),
                t('${widget.format.digits('${option.onHand}')}টি আছে', '${option.onHand} in stock'),
                if (TechnicianFormat.parse(option.expiresOn) != null)
                  t(
                    'মেয়াদ ${widget.format.shortDate(TechnicianFormat.parse(option.expiresOn))}',
                    'expires ${widget.format.shortDate(TechnicianFormat.parse(option.expiresOn))}',
                  ),
              ].join(' · '),
              selected: _lotId == option.lotId,
              onTap: () {
                setState(() {
                  _lotId = option.lotId;
                  if (_strawCount > option.onHand) _strawCount = option.onHand.clamp(1, 99);
                });
                _persist();
              },
            ),
          ),
      ],
      // A lot that cannot be used is still shown, with the reason. Hiding it is what makes a technician think their
      // stock vanished; the row is here so the fix (write it off, or take a delivery) is obvious.
      if (unusable.isNotEmpty) ...[
        const SizedBox(height: TelemedTokens.spaceMD),
        TechnicianSectionTitle(t('ব্যবহার করা যাবে না', 'Cannot be used')),
        for (final option in unusable)
          Padding(
            padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
            child: TechnicianCard(
              onTap: () => _openUnusableLot(option),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          option.bullLine,
                          style: TechnicianText.form.copyWith(
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          [
                            option.unusableReason(widget.english) ?? '',
                            if (option.batchNo != null) option.batchNo!,
                            t('${widget.format.digits('${option.onHand}')}টি', '${option.onHand}'),
                          ].where((part) => part.isNotEmpty).join(' · '),
                          style: TechnicianText.helper.copyWith(color: theme.hintColor),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: theme.hintColor),
                ],
              ),
            ),
          ),
      ],
      const SizedBox(height: TelemedTokens.spaceMD),
      TechnicianSecondaryButton(
        label: t('অন্য ব্যাচ যোগ করুন', 'Add another batch'),
        icon: Icons.add,
        onPressed: _addAnotherBatch,
      ),
      if (lot != null) ...[
        const SizedBox(height: TelemedTokens.spaceMD),
        TechnicianCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('কতটি স্ট্র', 'How many straws'),
                      style: TechnicianText.form.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      t('সাধারণত একটি', 'Usually one'),
                      style: TechnicianText.helper.copyWith(color: theme.hintColor),
                    ),
                  ],
                ),
              ),
              TechnicianStepper(
                value: _strawCount,
                min: 1,
                max: lot.onHand.clamp(1, 99),
                semanticLabel: t('স্ট্র সংখ্যা', 'Straw count'),
                onChanged: (next) {
                  setState(() => _strawCount = next);
                  _persist();
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: TelemedTokens.spaceSM),
        TechnicianNotice(
          text: t(
            'সেবা শেষ হলে এই ব্যাচে ${widget.format.digits('${remaining ?? 0}')}টি স্ট্র থাকবে।',
            'After this service this batch will hold ${remaining ?? 0} straw(s).',
          ),
          tone: (remaining ?? 0) <= 0 ? NoticeTone.warning : NoticeTone.info,
          icon: Icons.inventory_2_outlined,
        ),
      ],
    ];
  }

  /// The lot detail screen owns the write-off. Coming back reloads the shelf, so a lot just written off moves out of
  /// the usable list without the record flow guessing at what happened.
  Future<void> _openUnusableLot(SemenStockLot lot) async {
    await Navigator.of(context).push(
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
    if (mounted) await _loadStock();
  }

  /// Stock received mid-record comes back with a lot id; that lot is selected because a technician who has just
  /// scanned a straw means to use it.
  Future<void> _addAnotherBatch() async {
    final created = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => TechnicianAddStockPage(
          api: widget.api,
          format: widget.format,
          errors: widget.errors,
          english: widget.english,
          recordMode: true,
        ),
      ),
    );
    if (!mounted) return;
    await _loadStock();
    if (!mounted || created == null || created.isEmpty) return;
    setState(() {
      _lotId = created;
      _fieldError = null;
    });
    _persist();
  }

  List<Widget> _stepMoney(ThemeData theme) {
    final service = widget.service;
    final lot = _selectedLot;
    // Same formatter as the total, so a Bengali screen never mixes digit sets inside one card.
    String? money(String? raw) {
      final parsed = raw == null ? null : num.tryParse(raw);
      return parsed == null ? null : widget.format.taka(parsed);
    }

    final breakdown = [
      KeyValueRow('সিমেন', 'Semen', money(service?.semenPrice)),
      KeyValueRow('সার্ভিস চার্জ', 'Service charge', money(service?.aiServiceCharge)),
      KeyValueRow('যাতায়াত', 'Travel', money(service?.visitFee)),
    ].where((row) => row.value != null).toList();

    return [
      TechnicianCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (breakdown.isNotEmpty) ...[
              TechnicianSectionTitle(t('হিসাব', 'Breakdown')),
              TechnicianKeyValueList(rows: breakdown, english: widget.english),
              const SizedBox(height: TelemedTokens.spaceSM),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    t('মোট', 'Total'),
                    style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
                  ),
                ),
                SizedBox(
                  width: 140,
                  child: TextField(
                    controller: _total,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.right,
                    style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
                    inputFormatters: [TechnicianDigitsFormatter(widget.format)],
                    onChanged: (_) {
                      // The check list below repeats the amount, so it has to follow the typing.
                      setState(() {});
                      _persist(soon: true);
                    },
                    decoration: const InputDecoration(
                      prefixText: '৳ ',
                      isDense: true,
                      filled: false,
                      border: UnderlineInputBorder(),
                      enabledBorder: UnderlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: TelemedTokens.spaceMD),
      TechnicianSectionTitle(t('টাকা পেয়েছেন?', 'Did you get the money?')),
      for (final option in const [
        (key: 'CASH_PAID', bn: 'নগদ পেয়েছি', en: 'Cash received', hintBn: '', hintEn: ''),
        (
          key: 'MANUAL_PAID',
          bn: 'অন্যভাবে পেয়েছি',
          en: 'Received another way',
          hintBn: 'মোবাইল ব্যাংকিং বা ব্যাংক',
          hintEn: 'Mobile banking or bank',
        ),
        (key: 'DUE', bn: 'বাকি আছে', en: 'Due', hintBn: '', hintEn: ''),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
          child: TechnicianRadioCard(
            label: widget.english ? option.en : option.bn,
            caption: widget.english
                ? (option.hintEn.isEmpty ? null : option.hintEn)
                : (option.hintBn.isEmpty ? null : option.hintBn),
            selected: _payment == option.key,
            onTap: () {
              setState(() => _payment = option.key);
              _persist();
            },
          ),
        ),
      const SizedBox(height: TelemedTokens.spaceMD),
      TechnicianSectionTitle(t('সেবার নোট', 'Service note')),
      TextField(
        controller: _note,
        maxLines: 5,
        maxLength: 8000,
        style: TechnicianText.form,
        onChanged: (_) => _persist(soon: true),
        decoration: InputDecoration(
          hintText: t('খামারি যা বলেছেন, সংক্ষেপে', 'What the farmer said, in short'),
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: TelemedTokens.spaceMD),
      // The date is the technician's own decision, recorded as typed. Nothing here counts days, because a computed
      // date is a clinical claim this app is not entitled to make.
      TechnicianCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TechnicianSectionTitle(t('গর্ভ পরীক্ষার তারিখ (ঐচ্ছিক)', 'Pregnancy check date (optional)')),
            Text(
              _pregnancyCheckDate == null
                  ? t('দেওয়া হয়নি', 'Not set')
                  : widget.format.date(_pregnancyCheckDate),
              style: TechnicianText.form.copyWith(color: theme.colorScheme.onSurface),
            ),
            const SizedBox(height: TelemedTokens.spaceSM),
            Row(
              children: [
                Expanded(
                  child: TechnicianSecondaryButton(
                    label: t('তারিখ বাছুন', 'Pick a date'),
                    icon: Icons.event_outlined,
                    onPressed: _pickPregnancyCheckDate,
                  ),
                ),
                if (_pregnancyCheckDate != null) ...[
                  const SizedBox(width: TelemedTokens.spaceSM),
                  IconButton(
                    tooltip: t('তারিখ মুছুন', 'Clear the date'),
                    onPressed: () {
                      setState(() => _pregnancyCheckDate = null);
                      _persist();
                    },
                    icon: const Icon(Icons.close),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: TelemedTokens.spaceMD),
      TechnicianCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TechnicianSectionTitle(t('একবার মিলিয়ে নিন', 'Check once')),
            TechnicianKeyValueList(
              rows: [
                KeyValueRow(
                  'প্রাণী',
                  'Animal',
                  [
                    widget.animalName ?? animalLabel(widget.animalType, english: widget.english),
                    if (widget.requestedBreed != null) widget.requestedBreed!,
                  ].join(', '),
                ),
                KeyValueRow('সময়', 'Time', widget.format.dateTime(_inseminationAt)),
                KeyValueRow('সিমেন', 'Semen', lot?.batchNo == null ? lot?.bullLine : '${lot!.bullLine}, ${lot.batchNo}'),
                KeyValueRow(
                  'স্ট্র',
                  'Straws',
                  t('${widget.format.digits('$_strawCount')}টি', '$_strawCount'),
                ),
                KeyValueRow('টাকা', 'Money', widget.format.taka(TechnicianFormat.parseAmount(_total.text) ?? 0)),
                if (_pregnancyCheckDate != null)
                  KeyValueRow(
                    'গর্ভ পরীক্ষা',
                    'Pregnancy check',
                    widget.format.date(_pregnancyCheckDate),
                  ),
              ],
              english: widget.english,
            ),
          ],
        ),
      ),
    ];
  }

  /// Re-sends a record that is still marked as unsent. The server is asked first: a send whose answer was lost may
  /// have landed, and a second `complete` would take a second straw off the shelf.
  Future<void> _retrySend() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _blockingError = null;
    });
    try {
      final fresh = await widget.api.request(widget.requestId);
      if (!mounted) return;
      if (fresh.status == 'COMPLETED') {
        final owner = _owner;
        if (owner != null) await _drafts.clear(owner, widget.requestId);
        if (!mounted) return;
        setState(() {
          _pendingSend = false;
          _busy = false;
        });
        Navigator.of(context).pop();
        return;
      }
    } catch (error) {
      if (!mounted) return;
      final failure = widget.errors.of(error);
      setState(() {
        _busy = false;
        _blockingError = failure.text(widget.english);
      });
      return;
    }
    if (!mounted) return;
    // The request is not completed, so nothing landed: the record can be written again. The last step holds the
    // submit button, so the technician is taken there rather than having the record sent from under them.
    setState(() {
      _busy = false;
      _step = 2;
    });
  }

  Future<void> _pickPregnancyCheckDate() async {
    final today = TechnicianFormat.todayDhaka();
    final picked = await showDatePicker(
      context: context,
      initialDate: _pregnancyCheckDate ?? today,
      firstDate: _earlier(_pregnancyCheckDate ?? today, today),
      lastDate: DateTime(today.year + 2),
    );
    if (picked == null || !mounted) return;
    // A calendar date, stored as that date in UTC so neither the server nor the reminder moves it a day back.
    setState(() => _pregnancyCheckDate = DateTime.utc(picked.year, picked.month, picked.day));
    _persist();
  }
}
