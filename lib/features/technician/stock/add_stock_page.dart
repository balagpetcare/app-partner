/// C06 — adding stock the technician brought themselves.
///
/// A batch reported here is the technician's word until the company or the admins verify it, so the entry form says so
/// on the button. The lot has to hang off one of the technician's own semen services: that link is what the record
/// flow uses to name the bull, and a lot with no service could never be used.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

class TechnicianAddStockPage extends StatefulWidget {
  const TechnicianAddStockPage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
    this.recordMode = false,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;

  /// Opened from the record flow rather than from the shelf. The page then hands the new lot's id back so the record
  /// can select the batch that was just added instead of making the technician find it in a list.
  final bool recordMode;

  @override
  State<TechnicianAddStockPage> createState() => _TechnicianAddStockPageState();
}

class _TechnicianAddStockPageState extends State<TechnicianAddStockPage> {
  final _batchNo = TextEditingController();
  final _bullCode = TextEditingController();
  late final _count = TextEditingController(text: widget.format.digits('1'));
  final _alert = TextEditingController();

  List<Json> _services = const [];
  List<Json> _providers = const [];
  String? _serviceId;
  String? _providerId;
  DateTime? _expiresOn;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _batchNo.dispose();
    _bullCode.dispose();
    _count.dispose();
    _alert.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final services = await widget.api.services();
      final semen = services.where((row) {
        final kind = '${row['semenProductKind'] ?? ''}'.toUpperCase();
        return kind.isNotEmpty && kind != 'NONE';
      }).toList();
      final batches = await widget.api.semenBatches();
      final providers = batches['providers'] is List
          ? [for (final row in batches['providers'] as List) Json.from(row as Map)]
          : const <Json>[];
      if (!mounted) return;
      setState(() {
        _services = semen.isEmpty ? services : semen;
        _serviceId = _services.length == 1 ? '${_services.first['id']}' : null;
        _providers = providers;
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

  Future<void> _submit() async {
    final serviceId = _serviceId;
    final providerId = _providerId;
    final count = TechnicianFormat.parseCount(_count.text);
    if (serviceId == null) {
      setState(() => _error = t('কোন সেবার জন্য এই স্টক, বেছে নিন', 'Choose the service this stock belongs to'));
      return;
    }
    if (providerId == null) {
      setState(() => _error = t('কোম্পানি বেছে নিন', 'Choose the company'));
      return;
    }
    if (_batchNo.text.trim().isEmpty) {
      setState(() => _error = t('ব্যাচ নম্বর লিখুন', 'Enter the batch number'));
      return;
    }
    if (count == null || count <= 0) {
      setState(() => _error = t('স্ট্র সংখ্যা ঠিক নয়', 'The straw count is not valid'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final batch = await widget.api.reportSemenBatch({
        'semenProviderId': providerId,
        'batchNo': _batchNo.text.trim(),
        if (_bullCode.text.trim().isNotEmpty) 'bullCode': _bullCode.text.trim(),
        if (_expiresOn != null) 'expiresOn': _expiresOn!.toUtc().toIso8601String(),
      });
      final batchId = '${batch['batch'] is Map ? (batch['batch'] as Map)['id'] : batch['id']}';
      final created = await widget.api.addSemenInventoryLot(
        serviceId,
        {
          'currentQuantity': count,
          'semenBatchId': batchId,
          'batchNumber': _batchNo.text.trim(),
          if (_alert.text.trim().isNotEmpty) 'minStockAlert': TechnicianFormat.parseCount(_alert.text),
          if (_expiresOn != null) 'expiryDate': _expiresOn!.toUtc().toIso8601String(),
        },
      );
      if (!mounted) return;
      final lot = created['lot'] is Map ? Json.from(created['lot'] as Map) : created;
      final lotId = '${lot['lotId'] ?? lot['id'] ?? ''}';
      Navigator.of(context).pop(widget.recordMode ? lotId : true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = widget.errors.of(error).text(widget.english);
      });
    }
  }

  Future<void> _pickExpiry() async {
    final now = TechnicianFormat.todayDhaka();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiresOn ?? now.add(const Duration(days: 365)),
      firstDate: now,
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null && mounted) {
      setState(() => _expiresOn = DateTime.utc(picked.year, picked.month, picked.day));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          t('নিজের স্টক যোগ করুন', 'Add your own stock'),
          style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
        ),
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(TelemedTokens.spaceLG),
              child: TechnicianLoadingList(rows: 3),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                TelemedTokens.spaceLG,
                TelemedTokens.spaceMD,
                TelemedTokens.spaceLG,
                TelemedTokens.spaceXXL,
              ),
              children: [
                if (_error != null) ...[
                  TechnicianNotice(text: _error!, tone: NoticeTone.danger),
                  const SizedBox(height: TelemedTokens.spaceMD),
                ],
                if (_providers.isNotEmpty) ...[
                  TechnicianSectionTitle(t('কোম্পানি', 'Company')),
                  for (final provider in _providers)
                    Padding(
                      padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
                      child: TechnicianRadioCard(
                        label: '${widget.english ? provider['name'] : (provider['nameBn'] ?? provider['name'])}',
                        selected: _providerId == '${provider['id']}',
                        onTap: () => setState(() => _providerId = '${provider['id']}'),
                      ),
                    ),
                  const SizedBox(height: TelemedTokens.spaceMD),
                ],
                if (_services.length > 1) ...[
                  TechnicianSectionTitle(t('কোন সেবার জন্য', 'Which service')),
                  for (final service in _services)
                    Padding(
                      padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
                      child: TechnicianRadioCard(
                        label: '${service['title'] ?? ''}',
                        caption: animalLabel('${service['animalType'] ?? ''}', english: widget.english),
                        selected: _serviceId == '${service['id']}',
                        onTap: () => setState(() => _serviceId = '${service['id']}'),
                      ),
                    ),
                  const SizedBox(height: TelemedTokens.spaceMD),
                ],
                TextField(
                  controller: _bullCode,
                  style: TechnicianText.form,
                  decoration: InputDecoration(
                    labelText: t('ষাঁড়ের কোড', 'Bull code'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: TelemedTokens.spaceMD),
                TextField(
                  controller: _batchNo,
                  style: TechnicianText.form,
                  decoration: InputDecoration(
                    labelText: t('ব্যাচ নম্বর', 'Batch number'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: TelemedTokens.spaceMD),
                TechnicianCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _expiresOn == null
                              ? t('মেয়াদ', 'Expiry')
                              : widget.format.date(_expiresOn),
                          style: TechnicianText.form.copyWith(color: theme.colorScheme.onSurface),
                        ),
                      ),
                      TextButton(
                        onPressed: _pickExpiry,
                        child: Text(t('মেয়াদ বাছুন', 'Pick expiry')),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: TelemedTokens.spaceMD),
                TextField(
                  controller: _count,
                  inputFormatters: [TechnicianDigitsFormatter(widget.format)],
                  keyboardType: TextInputType.number,
                  style: TechnicianText.form,
                  decoration: InputDecoration(
                    labelText: t('কতটি স্ট্র', 'How many straws'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: TelemedTokens.spaceMD),
                TextField(
                  controller: _alert,
                  inputFormatters: [TechnicianDigitsFormatter(widget.format)],
                  keyboardType: TextInputType.number,
                  style: TechnicianText.form,
                  decoration: InputDecoration(
                    labelText: t('কম স্টকের সতর্কতা (ঐচ্ছিক)', 'Low-stock alert (optional)'),
                    helperText: t(
                      'এই সংখ্যায় নামলে সতর্কতা দেখাবে',
                      'You are warned when stock falls to this number',
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: TelemedTokens.spaceMD),
                TechnicianNotice(
                  text: t(
                    'নিজের যোগ করা ব্যাচ কোম্পানি যাচাই করার আগে আপনার হিসাবেই থাকবে।',
                    'A batch you add stays your own record until the company verifies it.',
                  ),
                  tone: NoticeTone.info,
                  icon: Icons.info_outline,
                ),
              ],
            ),
      bottomNavigationBar: _loading
          ? null
          : TechnicianBottomBar(
              primary: TechnicianPrimaryButton(
                label: t('স্টকে যোগ করুন', 'Add to stock'),
                busy: _busy,
                onPressed: _submit,
              ),
            ),
    );
  }
}
