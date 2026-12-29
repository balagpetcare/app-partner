/// E02 — recording a pregnancy check result.
///
/// Three answers and no default: a preselected result is a result somebody will submit without reading it. The date is
/// bounded by the service it belongs to and by today, because a check cannot have happened before the insemination or
/// after now.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

class TechnicianPregnancyCheckPage extends StatefulWidget {
  const TechnicianPregnancyCheckPage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
    required this.item,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;
  final FollowUpItem item;

  @override
  State<TechnicianPregnancyCheckPage> createState() => _TechnicianPregnancyCheckPageState();
}

class _TechnicianPregnancyCheckPageState extends State<TechnicianPregnancyCheckPage> {
  final _note = TextEditingController();

  String? _result;
  late DateTime _checkedOn = TechnicianFormat.parse(widget.item.pregnancyCheckDate) ??
      TechnicianFormat.todayDhaka();
  bool _busy = false;
  String? _error;

  String t(String bn, String en) => widget.english ? en : bn;

  /// A check cannot predate the service on that record.
  DateTime get _earliest {
    final service = TechnicianFormat.parse(widget.item.serviceDate);
    return service ?? TechnicianFormat.todayDhaka().subtract(const Duration(days: 3650));
  }

  DateTime get _today => TechnicianFormat.todayDhaka();

  @override
  void initState() {
    super.initState();
    if (_checkedOn.isAfter(_today)) _checkedOn = _today;
    if (_checkedOn.isBefore(_earliest)) _checkedOn = _earliest;
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _checkedOn,
      firstDate: _earliest,
      lastDate: _today,
    );
    if (picked != null && mounted) setState(() => _checkedOn = picked);
  }

  Future<void> _submit() async {
    final result = _result;
    if (result == null) {
      setState(() => _error = t('ফল বেছে নিন', 'Choose a result'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.savePregnancyCheck(
        widget.item.recordId,
        result: result,
        checkedOn: _checkedOn,
        note: _note.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = widget.errors.of(error).text(widget.english);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;
    final choices = <({String key, String bn, String en})>[
      (key: 'CONFIRMED', bn: 'গর্ভবতী', en: 'In calf'),
      (key: 'NOT_PREGNANT', bn: 'গর্ভবতী নয়', en: 'Not in calf'),
      (key: 'UNKNOWN', bn: 'নিশ্চিত নয়', en: 'Not certain'),
    ];
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          t('গর্ভ পরীক্ষার ফল', 'Pregnancy check result'),
          style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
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
          TechnicianCard(
            child: TechnicianKeyValueList(
              rows: [
                KeyValueRow(
                  'প্রাণী',
                  'Animal',
                  item.animalName?.trim().isNotEmpty == true
                      ? item.animalName!.trim()
                      : animalLabel(item.animalType, english: widget.english),
                ),
                KeyValueRow('ষাঁড়', 'Bull', item.bullLine),
                KeyValueRow('খামারি', 'Farmer', item.farmerDisplayName),
                KeyValueRow(
                  'সেবার তারিখ',
                  'Service date',
                  widget.format.date(TechnicianFormat.parse(item.serviceDate)),
                ),
                KeyValueRow(
                  'নির্ধারিত তারিখ',
                  'Check date',
                  widget.format.date(TechnicianFormat.parse(item.pregnancyCheckDate)),
                ),
                if (item.hasResult)
                  KeyValueRow('আগের ফল', 'Earlier result', _label(item.result)),
              ],
              english: widget.english,
              hideWhenEmpty: true,
            ),
          ),
          const SizedBox(height: TelemedTokens.spaceLG),
          TechnicianSectionTitle(t('ফল', 'Result')),
          for (final choice in choices)
            Padding(
              padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
              child: TechnicianRadioCard(
                label: widget.english ? choice.en : choice.bn,
                selected: _result == choice.key,
                onTap: () => setState(() {
                  _result = choice.key;
                  _error = null;
                }),
              ),
            ),
          const SizedBox(height: TelemedTokens.spaceMD),
          TechnicianCard(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.format.date(_checkedOn),
                    style: TechnicianText.form.copyWith(color: theme.colorScheme.onSurface),
                  ),
                ),
                TextButton(
                  onPressed: _pickDate,
                  child: Text(t('তারিখ বাছুন', 'Change date')),
                ),
              ],
            ),
          ),
          const SizedBox(height: TelemedTokens.spaceMD),
          TextField(
            controller: _note,
            maxLines: 3,
            maxLength: 500,
            style: TechnicianText.form,
            decoration: InputDecoration(
              labelText: t('মন্তব্য (ঐচ্ছিক)', 'Note (optional)'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: TelemedTokens.spaceSM),
          if (_error != null) ...[
            TechnicianNotice(text: _error!, tone: NoticeTone.danger),
            const SizedBox(height: TelemedTokens.spaceMD),
          ],
          TechnicianNotice(
            text: t(
              'ফল লেখা হয়ে গেলে বদলানো যাবে না। খামারি এটি দেখতে পাবেন।',
              'A saved result cannot be changed. The farmer sees it.',
            ),
            tone: NoticeTone.info,
            icon: Icons.info_outline,
          ),
        ],
      ),
      bottomNavigationBar: TechnicianBottomBar(
        primary: TechnicianPrimaryButton(
          label: t('সংরক্ষণ করুন', 'Save'),
          busy: _busy,
          onPressed: _submit,
        ),
      ),
    );
  }

  String _label(String? result) => switch ((result ?? '').toUpperCase()) {
    'CONFIRMED' => t('গর্ভবতী', 'In calf'),
    'NOT_PREGNANT' => t('গর্ভবতী নয়', 'Not in calf'),
    'UNKNOWN' => t('নিশ্চিত নয়', 'Not certain'),
    _ => t('তথ্য নেই', 'No data'),
  };
}
