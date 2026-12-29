/// D02 — adding a service from an approved semen template.
///
/// The customer price is the semen price plus the technician's charge, and the visit fee sits outside that sum, so the
/// total is computed here exactly as the server computes it and shown before the button. Nothing is invented: a field
/// left empty stays empty and the server's own pricing rules decide what is missing.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/animal_tile.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

class TechnicianServiceEditorPage extends StatefulWidget {
  const TechnicianServiceEditorPage({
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
  State<TechnicianServiceEditorPage> createState() => _TechnicianServiceEditorPageState();
}

class _TechnicianServiceEditorPageState extends State<TechnicianServiceEditorPage> {
  final _semen = TextEditingController();
  final _charge = TextEditingController();
  final _visit = TextEditingController();
  final _note = TextEditingController();

  List<Json> _templates = const [];
  Json? _template;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  bool _available = true;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _semen.dispose();
    _charge.dispose();
    _visit.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final templates = await widget.api.semenTemplates();
      if (!mounted) return;
      setState(() {
        _templates = templates;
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

  double? get _semenValue => TechnicianFormat.parseAmount(_semen.text);
  double? get _chargeValue => TechnicianFormat.parseAmount(_charge.text);
  double? get _visitValue => TechnicianFormat.parseAmount(_visit.text);

  double? get _total {
    final semen = _semenValue;
    final charge = _chargeValue;
    if (semen == null || charge == null) return null;
    return semen + charge;
  }

  Future<void> _pickTemplate() async {
    final chosen = await showModalBottomSheet<Json>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (context, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(
            TelemedTokens.spaceLG,
            0,
            TelemedTokens.spaceLG,
            TelemedTokens.spaceLG,
          ),
          children: [
            Text(
              t('সিমেন বাছুন', 'Choose the semen'),
              style: TechnicianText.section.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: TelemedTokens.spaceMD),
            for (final template in _templates)
              Padding(
                padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
                child: TechnicianRadioCard(
                  label: '${template['internalName'] ?? ''}',
                  caption: _templateCaption(template),
                  selected: _template?['id'] == template['id'],
                  onTap: () => Navigator.of(context).pop(template),
                ),
              ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _template = chosen;
      _error = null;
      final base = double.tryParse('${chosen['defaultBasePrice'] ?? ''}');
      if (base != null && _semen.text.trim().isEmpty) {
        _semen.text = widget.format.digits(base.toStringAsFixed(0));
      }
    });
  }

  String _templateCaption(Json template) {
    final provider = template['semenProvider'];
    return [
      animalLabel('${template['animalType'] ?? ''}', english: widget.english),
      if (provider is Map && provider['name'] != null) '${provider['name']}',
    ].join(' · ');
  }

  Future<void> _submit() async {
    final template = _template;
    if (template == null) {
      setState(() => _error = t('একটি সিমেন বেছে নিন', 'Choose a semen'));
      return;
    }
    if (_total == null) {
      setState(
        () => _error = t(
          'সিমেনের দাম ও সার্ভিস চার্জ দুটোই লিখুন',
          'Enter both the semen price and your charge',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.serviceFromTemplate({
        'templateId': '${template['id']}',
        'semenPrice': _semenValue,
        'aiServiceCharge': _chargeValue,
        if (_visitValue != null) 'visitFee': _visitValue,
        if (_note.text.trim().isNotEmpty) 'technicianServiceNote': _note.text.trim(),
        'isAvailable': _available,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = widget.errors.of(error).text(widget.english);
      });
    }
  }

  InputDecoration _field(String label) => InputDecoration(
    labelText: label,
    border: const OutlineInputBorder(),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final template = _template;
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          t('নতুন প্রজনন সেবা', 'New breeding service'),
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
                TechnicianSectionTitle(t('সিমেন', 'Semen')),
                TechnicianCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (template == null)
                        Text(
                          t(
                            'এখনো সিমেন বাছা হয়নি।',
                            'No semen chosen yet.',
                          ),
                          style: TechnicianText.body.copyWith(color: theme.hintColor),
                        )
                      else
                        Row(
                          children: [
                            AnimalTile(animalType: '${template['animalType'] ?? ''}'),
                            const SizedBox(width: TelemedTokens.spaceMD),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${template['internalName'] ?? ''}',
                                    style: TechnicianText.form.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: theme.colorScheme.onSurface,
                                    ),
                                  ),
                                  Text(
                                    _templateCaption(template),
                                    style: TechnicianText.helper.copyWith(color: theme.hintColor),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      if (_templates.isNotEmpty) ...[
                        const SizedBox(height: TelemedTokens.spaceMD),
                        TechnicianSecondaryButton(
                          label: template == null
                              ? t('সিমেন বাছুন', 'Choose semen')
                              : t('অন্য সিমেন বাছুন', 'Choose another semen'),
                          onPressed: _pickTemplate,
                        ),
                      ] else
                        Padding(
                          padding: const EdgeInsets.only(top: TelemedTokens.spaceSM),
                          child: Text(
                            t(
                              'কোম্পানি টেমপ্লেট অনুমোদন করলে এখানে দেখা যাবে।',
                              'Templates appear here once a company gets them approved.',
                            ),
                            style: TechnicianText.helper.copyWith(color: theme.hintColor),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: TelemedTokens.spaceLG),
                TechnicianSectionTitle(t('আপনার দাম', 'Your price')),
                TextField(
                  controller: _semen,
                  inputFormatters: [TechnicianDigitsFormatter(widget.format)],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TechnicianText.form,
                  onChanged: (_) => setState(() {}),
                  decoration: _field(t('সিমেনের দাম (৳)', 'Semen price (৳)')),
                ),
                const SizedBox(height: TelemedTokens.spaceMD),
                TextField(
                  controller: _charge,
                  inputFormatters: [TechnicianDigitsFormatter(widget.format)],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TechnicianText.form,
                  onChanged: (_) => setState(() {}),
                  decoration: _field(t('সার্ভিস চার্জ (৳)', 'Service charge (৳)')),
                ),
                const SizedBox(height: TelemedTokens.spaceMD),
                TextField(
                  controller: _visit,
                  inputFormatters: [TechnicianDigitsFormatter(widget.format)],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TechnicianText.form,
                  onChanged: (_) => setState(() {}),
                  decoration: _field(t('যাতায়াত (৳)', 'Travel (৳)')),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    t('আলাদা দেখানো হবে', 'Shown separately'),
                    style: TechnicianText.helper.copyWith(color: theme.hintColor),
                  ),
                ),
                const SizedBox(height: TelemedTokens.spaceMD),
                Container(
                  padding: const EdgeInsets.all(TelemedTokens.spaceLG),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('গ্রাহক দেখবেন', 'The farmer sees'),
                        style: TechnicianText.helper.copyWith(color: theme.colorScheme.primary),
                      ),
                      Text(
                        _total == null
                            ? t('দাম লিখুন', 'Enter the prices')
                            : [
                                widget.format.taka(_total!),
                                if (_visitValue != null) '+ ${widget.format.taka(_visitValue!)}',
                              ].join(' '),
                        style: TechnicianText.screenTitle.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        _total == null
                            ? t(
                                'সিমেনের দাম আর সার্ভিস চার্জ যোগ হলে এখানে দেখা যাবে।',
                                'The total appears once both prices are in.',
                              )
                            : t(
                                'সেবা ${widget.format.taka(_total!)}'
                                    '${_visitValue == null ? '' : ', যাতায়াত ${widget.format.taka(_visitValue!)}'}',
                                'Service ${widget.format.taka(_total!)}'
                                    '${_visitValue == null ? '' : ', travel ${widget.format.taka(_visitValue!)}'}',
                              ),
                        style: TechnicianText.helper.copyWith(color: theme.hintColor),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: TelemedTokens.spaceLG),
                TechnicianSectionTitle(t('সেবার নোট (ঐচ্ছিক)', 'Service note (optional)')),
                TextField(
                  controller: _note,
                  maxLines: 3,
                  maxLength: 500,
                  style: TechnicianText.form,
                  decoration: InputDecoration(
                    hintText: t('গ্রাহকের জন্য দরকারি তথ্য', 'Anything the farmer should know'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                TechnicianCard(
                  child: TechnicianSwitchRow(
                    title: t('এখনই চালু করুন', 'Turn it on now'),
                    caption: t(
                      'অনুমোদনের পর গ্রাহক দেখবেন',
                      'Farmers see it once it is approved',
                    ),
                    value: _available,
                    onChanged: (next) => setState(() => _available = next),
                  ),
                ),
              ],
            ),
      bottomNavigationBar: _loading
          ? null
          : TechnicianBottomBar(
              primary: TechnicianPrimaryButton(
                label: t('সেবা যোগ দিন', 'Add the service'),
                busy: _busy,
                onPressed: _submit,
              ),
            ),
    );
  }
}
