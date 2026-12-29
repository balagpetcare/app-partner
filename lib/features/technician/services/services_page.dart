/// D01 — the technician's own services: price split, approval state and the availability switch.
///
/// A service that is waiting for approval, or was rejected, cannot be switched on: the switch is disabled rather than
/// hidden so the technician can see why the row will not turn over.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';
import 'service_editor_page.dart';

class TechnicianServicesPage extends StatefulWidget {
  const TechnicianServicesPage({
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
  State<TechnicianServicesPage> createState() => _TechnicianServicesPageState();
}

class _TechnicianServicesPageState extends State<TechnicianServicesPage> {
  List<Json> _services = const [];
  String? _error;
  bool _loading = true;
  String? _busyId;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final services = await widget.api.services();
      if (!mounted) return;
      setState(() {
        _services = services;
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

  Future<void> _toggle(Json service, bool next) async {
    final id = '${service['id']}';
    setState(() => _busyId = id);
    try {
      await widget.api.updateService(id, {'isAvailable': next});
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.errors.of(error).text(widget.english))),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _add() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TechnicianServiceEditorPage(
          api: widget.api,
          format: widget.format,
          errors: widget.errors,
          english: widget.english,
        ),
      ),
    );
    if (created == true && mounted) {
      setState(() => _loading = true);
      await _load();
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
          t('আমার প্রজনন সেবা', 'My breeding services'),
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
              const TechnicianLoadingList(rows: 3)
            else if (_error != null)
              TechnicianErrorState(
                message: _error!,
                onRetry: _load,
                retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
              )
            else if (_services.isEmpty)
              TechnicianEmpty(
                title: t('এখনো কোনো সেবা নেই', 'No service yet'),
                body: t(
                  'সেবা যোগ করলে খামারিরা আপনাকে খুঁজে পাবেন।',
                  'Once you add a service, farmers can find you.',
                ),
                icon: Icons.grass_outlined,
              )
            else
              for (final service in _services)
                Padding(
                  padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
                  child: _card(theme, service),
                ),
            const SizedBox(height: TelemedTokens.spaceMD),
            TechnicianNotice(
              text: t(
                'যে সেবার অনুমোদন বাকি, সেটি চালু করা যাবে না।',
                'A service still waiting for approval cannot be switched on.',
              ),
              tone: NoticeTone.info,
              icon: Icons.info_outline,
            ),
          ],
        ),
      ),
      bottomNavigationBar: TechnicianBottomBar(
        primary: TechnicianPrimaryButton(
          label: t('নতুন সেবা যোগ করুন', 'Add a new service'),
          icon: Icons.add,
          onPressed: _add,
        ),
      ),
    );
  }

  Widget _card(ThemeData theme, Json service) {
    final id = '${service['id']}';
    final status = '${service['status'] ?? ''}'.toUpperCase();
    final available = service['isAvailable'] == true;
    final canSwitch = status == 'APPROVED' || status == 'PUBLISHED';
    final semen = doubleOf(service['semenPrice']);
    final charge = doubleOf(service['aiServiceCharge']);
    final total = doubleOf(service['basePrice']) ?? 0;
    final visit = doubleOf(service['visitFee']);
    return TechnicianCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${service['title'] ?? ''}',
                      style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
                    ),
                    if (service['breedOrSemenType'] != null)
                      Text(
                        '${service['breedOrSemenType']}',
                        style: TechnicianText.helper.copyWith(color: theme.hintColor),
                      ),
                  ],
                ),
              ),
              TechnicianStatusChip(
                label: switch (status) {
                  'APPROVED' || 'PUBLISHED' => t('অনুমোদিত', 'Approved'),
                  'REJECTED' => t('বাতিল', 'Rejected'),
                  _ => t('যাচাই চলছে', 'Under review'),
                },
                tone: switch (status) {
                  'APPROVED' || 'PUBLISHED' => ChipTone.success,
                  'REJECTED' => ChipTone.danger,
                  _ => ChipTone.warning,
                },
              ),
            ],
          ),
          const SizedBox(height: TelemedTokens.spaceSM),
          Text(
            widget.format.taka(total),
            style: TechnicianText.screenTitle.copyWith(color: theme.colorScheme.onSurface),
          ),
          Text(
            [
              if (semen != null) t('সিমেন ${widget.format.taka(semen)}', 'semen ${widget.format.taka(semen)}'),
              if (charge != null) t('চার্জ ${widget.format.taka(charge)}', 'charge ${widget.format.taka(charge)}'),
              if (visit != null) t('ভিজিট ${widget.format.taka(visit)}', 'visit ${widget.format.taka(visit)}'),
            ].join(' + '),
            style: TechnicianText.helper.copyWith(color: theme.hintColor),
          ),
          const SizedBox(height: TelemedTokens.spaceSM),
          TechnicianSwitchRow(
            title: available ? t('সেবা চালু', 'Service on') : t('সেবা বন্ধ', 'Service off'),
            caption: canSwitch
                ? (available
                      ? t('খামারি দেখতে পাচ্ছেন', 'Farmers can see it')
                      : t('খামারি দেখতে পাচ্ছেন না', 'Farmers cannot see it'))
                : t('অনুমোদনের পর চালু করা যাবে', 'Can be switched on once approved'),
            value: available,
            busy: _busyId == id,
            onChanged: canSwitch ? (next) => _toggle(service, next) : (_) {},
          ),
        ],
      ),
    );
  }
}
