/// D03 — service area.
///
/// Coverage is edited through the shared partner picker and saved through the same partner route the rest of the app
/// already uses, because that path is what the coverage index is built from.
library;

import 'package:material_ui/material_ui.dart';

import '../../auth/partner_area_picker.dart';
import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

class TechnicianAreaPage extends StatefulWidget {
  const TechnicianAreaPage({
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
  State<TechnicianAreaPage> createState() => _TechnicianAreaPageState();
}

class _TechnicianAreaPageState extends State<TechnicianAreaPage> {
  Json? _area;
  String? _error;
  bool _loading = true;
  bool _busy = false;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final area = await widget.api.area();
      if (!mounted) return;
      setState(() {
        _area = area;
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

  Future<void> _edit() async {
    final area = _area;
    if (area == null) return;
    final result = await Navigator.of(context).push<CoverageSelection>(
      MaterialPageRoute<CoverageSelection>(
        builder: (_) => PartnerAreaPicker(
          api: widget.api.partner,
          area: {...area, 'role': area['role'] ?? 'AI_TECHNICIAN'},
          english: widget.english,
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.api.saveAreas(result.areaIds.toList(), role: result.role);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('এলাকা সংরক্ষণ হয়েছে।', 'Coverage saved.'))),
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.errors.of(error).text(widget.english))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _name(Json node) => (widget.english
          ? node['name'] ?? node['nameBn']
          : node['nameBn'] ?? node['name'])
      .toString();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final area = _area;
    final selected = rowsOf(area?['selected']);
    final pending = area?['pending'] != null;
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          t('সেবা এলাকা', 'Service area'),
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
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                TelemedTokens.spaceLG,
                TelemedTokens.spaceMD,
                TelemedTokens.spaceLG,
                TelemedTokens.spaceXXL,
              ),
              children: [
                if (pending)
                  Padding(
                    padding: const EdgeInsets.only(bottom: TelemedTokens.spaceMD),
                    child: TechnicianNotice(
                      text: t(
                        'আপনার এলাকা অনুমোদনের অপেক্ষায় আছে।',
                        'Your coverage is waiting for approval.',
                      ),
                      tone: NoticeTone.warning,
                      icon: Icons.hourglass_top_outlined,
                    ),
                  ),
                if (selected.isEmpty)
                  TechnicianEmpty(
                    title: t('এখনো কোনো এলাকা বাছা হয়নি', 'No area chosen yet'),
                    body: t(
                      'এলাকা বাছলে সেই এলাকার খামারিরা আপনাকে দেখতে পাবেন।',
                      'Farmers in the areas you choose can see you.',
                    ),
                    icon: Icons.place_outlined,
                  )
                else
                  TechnicianCard(
                    child: Column(
                      children: [
                        for (var i = 0; i < selected.length; i++) ...[
                          if (i > 0) Divider(height: 1, color: theme.dividerColor),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                Icon(Icons.place_outlined, size: 18, color: theme.hintColor),
                                const SizedBox(width: TelemedTokens.spaceSM),
                                Expanded(
                                  child: Text(
                                    _name(selected[i]),
                                    style: TechnicianText.form.copyWith(
                                      color: theme.colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: TelemedTokens.spaceMD),
                TechnicianNotice(
                  text: t(
                    'শুধু এই এলাকার খামারিরাই আপনাকে দেখবেন ও অনুরোধ পাঠাতে পারবেন।',
                    'Only farmers in these areas see you and can send you a request.',
                  ),
                  tone: NoticeTone.info,
                  icon: Icons.info_outline,
                ),
              ],
            ),
      bottomNavigationBar: _loading || _error != null
          ? null
          : TechnicianBottomBar(
              primary: TechnicianPrimaryButton(
                label: t('এলাকা বদলান', 'Change coverage'),
                busy: _busy,
                onPressed: _edit,
              ),
            ),
    );
  }
}
