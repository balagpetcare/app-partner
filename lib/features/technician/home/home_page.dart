/// B01 — the technician's home.
///
/// Every card on this screen is conditional: a card with no data behind it is hidden rather than drawn empty, because
/// a technician reading "০ স্ট্র" when the stock request failed would stop inseminating. Pull down to refresh.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../jobs/job_detail_page.dart';
import '../notifications/notifications_page.dart';
import '../stock/delivery_page.dart';
import '../theme/technician_theme.dart';
import '../widgets/animal_tile.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

class TechnicianHomePage extends StatefulWidget {
  const TechnicianHomePage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
    required this.summary,
    required this.openTab,
    this.revision = 0,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;
  final Json summary;
  final ValueChanged<int> openTab;
  final int revision;

  @override
  State<TechnicianHomePage> createState() => _TechnicianHomePageState();
}

class _TechnicianHomePageState extends State<TechnicianHomePage> {
  bool _loading = true;
  String? _error;
  bool _busy = false;
  bool? _online;

  TechnicianDashboard? _dashboard;
  List<TechnicianRequest> _active = const [];
  int? _newRequests;
  List<SemenStockLot> _lots = const [];
  List<SemenCompanyIssue> _issues = const [];

  String t(String bn, String en) => widget.english ? en : bn;

  String get _displayName {
    final name = _dashboard?.displayName;
    if (name != null && name.trim().isNotEmpty) return name.trim();
    final user = widget.summary['user'];
    final summaryName = user is Map ? '${user['name'] ?? ''}'.trim() : '';
    return summaryName.isEmpty ? t('প্রজনন কর্মী', 'AI Technician') : summaryName;
  }

  String get _areaLine {
    final profile = widget.summary['profiles'];
    if (profile is! List) return t('প্রজনন কর্মী', 'AI Technician');
    for (final row in profile) {
      if (row is! Map) continue;
      if (row['role'] != 'AI_TECHNICIAN') continue;
      final area = '${row['areaSummary'] ?? ''}'.trim();
      if (area.isNotEmpty) return area;
    }
    return t('প্রজনন কর্মী', 'AI Technician');
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TechnicianHomePage old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision) _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final results = await Future.wait([
        widget.api.dashboard(),
        widget.api.requests(tab: 'ongoing'),
        widget.api.requests(tab: 'new', limit: 30),
        widget.api.requests(tab: 'accepted'),
        widget.api.availabilityOnline(),
      ]);
      final dashboard = results[0] as TechnicianDashboard;
      final ongoing = results[1] as Paged<TechnicianRequest>;
      final pending = results[2] as Paged<TechnicianRequest>;
      final accepted = results[3] as Paged<TechnicianRequest>;
      final online = results[4] as bool;

      // Stock and deliveries are optional extras: a technician with no company link simply has neither, and that must
      // not stop the home screen from drawing the work it does have.
      var lots = <SemenStockLot>[];
      var issues = <SemenCompanyIssue>[];
      try {
        final stock = await widget.api.company.stock();
        lots = stock.items;
        final incoming = await widget.api.company.issues(status: 'IN_TRANSIT');
        issues = incoming.items;
      } catch (_) {
        // No company link, or the company module is unreadable: hide both cards rather than show a failure.
      }

      if (!mounted) return;
      setState(() {
        _dashboard = dashboard;
        _active = [...accepted.items, ...ongoing.items];
        _newRequests = pending.items.length;
        _online = online;
        _lots = lots;
        _issues = issues;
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

  Future<void> _toggleOnline(bool next) async {
    setState(() => _busy = true);
    try {
      final value = await widget.api.setOnline(next);
      if (mounted) setState(() => _online = value);
    } catch (error) {
      if (!mounted) return;
      final failure = widget.errors.of(error);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure.text(widget.english))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openRequest(TechnicianRequest request) {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => TechnicianJobDetailPage(
              api: widget.api,
              format: widget.format,
              errors: widget.errors,
              english: widget.english,
              requestId: request.id,
            ),
          ),
        )
        .then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = TechnicianColors.of(context);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            children: [
              Container(
                color: colors.header,
                padding: const EdgeInsets.fromLTRB(
                  TelemedTokens.spaceLG,
                  TelemedTokens.spaceLG,
                  TelemedTokens.spaceLG,
                  TelemedTokens.spaceLG,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _header(theme),
                    const SizedBox(height: TelemedTokens.spaceLG),
                    _onlineCard(theme, colors),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                ),
                padding: const EdgeInsets.fromLTRB(
                  TelemedTokens.spaceLG,
                  TelemedTokens.spaceLG,
                  TelemedTokens.spaceLG,
                  TelemedTokens.spaceXXL,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_loading)
                      const TechnicianLoadingList(rows: 3)
                    else if (_error != null)
                      TechnicianErrorState(
                        message: _error!,
                        onRetry: _load,
                        retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
                      )
                    else ...[
                      ..._nextJobSection(theme),
                      ..._newRequestSection(theme),
                      ..._stockSection(theme),
                      ..._todaySection(theme),
                      ..._deliverySection(theme),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(ThemeData theme) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _displayName,
              style: TechnicianText.screenTitle.copyWith(color: TechnicianColors.onHeader),
            ),
            const SizedBox(height: 2),
            Text(
              _areaLine,
              style: TextStyle(fontSize: 14, color: TechnicianColors.onHeader.withValues(alpha: 0.85)),
            ),
          ],
        ),
      ),
      Semantics(
        button: true,
        label: t('নোটিফিকেশন', 'Notifications'),
        child: Tooltip(
          message: t('নোটিফিকেশন', 'Notifications'),
          child: InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => TechnicianNotificationsPage(
                  api: widget.api,
                  format: widget.format,
                  english: widget.english,
                ),
              ),
            ),
            customBorder: const CircleBorder(),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: TechnicianColors.onHeader.withValues(alpha: 0.16),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(Icons.notifications_none_rounded, color: TechnicianColors.onHeader),
                  if ((_newRequests ?? 0) > 0)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(color: TelemedTokens.warningContainer, shape: BoxShape.circle),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _onlineCard(ThemeData theme, TechnicianColors colors) {
    final online = _online ?? false;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: TelemedTokens.spaceLG, vertical: TelemedTokens.spaceMD),
      decoration: BoxDecoration(
        color: TechnicianColors.onHeader.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  online ? t('আপনি অনলাইনে আছেন', 'You are online') : t('আপনি অফলাইনে আছেন', 'You are offline'),
                  style: TechnicianText.form.copyWith(
                    color: TechnicianColors.onHeader,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  online
                      ? t('নতুন অনুরোধ আসবে', 'New requests will reach you')
                      : t('অনলাইনে গেলে অনুরোধ পাবেন', 'Go online to receive requests'),
                  style: TextStyle(fontSize: 14, color: TechnicianColors.onHeader.withValues(alpha: 0.85)),
                ),
              ],
            ),
          ),
          if (_busy)
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            )
          else
            Switch(
              value: online,
              onChanged: _toggleOnline,
              activeThumbColor: colors.header,
              activeTrackColor: TechnicianColors.onHeader,
            ),
        ],
      ),
    );
  }

  List<Widget> _nextJobSection(ThemeData theme) {
    if (_active.isEmpty) return const [];
    final job = _active.first;
    return [
      const SizedBox(height: TelemedTokens.spaceXS),
      Row(
        children: [
          Expanded(
            child: Text(
              t('এখন যেতে হবে', 'Go now'),
              style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
            ),
          ),
          if (job.isEmergency)
            TechnicianStatusChip(
              label: t('জরুরি', 'Emergency'),
              tone: ChipTone.warning,
              icon: Icons.bolt,
            ),
        ],
      ),
      const SizedBox(height: TelemedTokens.spaceMD),
      TechnicianCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimalTile(animalType: job.animalType),
                const SizedBox(width: TelemedTokens.spaceMD),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job.animalName ?? _animalLabel(job.animalType),
                        style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
                      ),
                      if (job.farmerDisplayName != null)
                        Text(
                          job.farmerDisplayName!,
                          style: TechnicianText.helper.copyWith(color: theme.hintColor),
                        ),
                      Text(
                        job.placeLine,
                        style: TechnicianText.helper.copyWith(color: theme.hintColor),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: TelemedTokens.spaceMD),
            TechnicianPrimaryButton(
              label: t('কাজটি দেখুন', 'Open the job'),
              onPressed: () => _openRequest(job),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _newRequestSection(ThemeData theme) {
    final count = _newRequests ?? 0;
    if (count == 0) return const [];
    final colors = TechnicianColors.of(context);
    return [
      const SizedBox(height: TelemedTokens.spaceLG),
      Material(
        color: colors.successContainer,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
        child: InkWell(
          onTap: () => widget.openTab(1),
          borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
          child: Padding(
            padding: const EdgeInsets.all(TelemedTokens.spaceLG),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.north_east_rounded, size: 20, color: theme.colorScheme.onPrimary),
                ),
                const SizedBox(width: TelemedTokens.spaceMD),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('নতুন অনুরোধ', 'New requests'),
                        style: TechnicianText.form.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colors.onSuccessContainer,
                        ),
                      ),
                      Text(
                        t(
                          '${widget.format.digits('$count')}টি অনুরোধ আপনার অপেক্ষায়',
                          '$count waiting for you',
                        ),
                        style: TechnicianText.helper.copyWith(color: colors.onSuccessContainer),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: colors.onSuccessContainer),
              ],
            ),
          ),
        ),
      ),
    ];
  }

  List<Widget> _stockSection(ThemeData theme) {
    if (_lots.isEmpty) return const [];
    final lots = _lots;
    final total = lots.fold<int>(0, (sum, lot) => sum + (lot.expired ? 0 : lot.onHand));
    final bulls = <String>{for (final lot in lots) lot.bullCode ?? lot.lotId}.length;
    final batches = <String>{for (final lot in lots) lot.batchNo ?? lot.lotId}.length;
    final byBull = <String, ({SemenStockLot lot, int count})>{};
    for (final lot in lots) {
      if (lot.expired) continue;
      final key = lot.bullLine;
      final existing = byBull[key];
      byBull[key] = (lot: lot, count: (existing?.count ?? 0) + lot.onHand);
    }
    final low = lots.where((lot) => !lot.expired && lot.minStock != null && lot.onHand <= lot.minStock!).toList();
    return [
      const SizedBox(height: TelemedTokens.spaceLG),
      TechnicianCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t('হাতে থাকা সিমেন', 'Semen on hand'),
                    style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
                  ),
                ),
                Text(
                  t('${widget.format.digits('$total')} স্ট্র', '$total straws'),
                  style: TechnicianText.section.copyWith(color: theme.colorScheme.primary),
                ),
              ],
            ),
            const SizedBox(height: TelemedTokens.spaceMD),
            for (final entry in byBull.entries.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
                child: StrawIndicator(
                  bullLabel: entry.key,
                  bullCode: entry.value.lot.bullCode,
                  count: entry.value.count,
                ),
              ),
            if (low.isNotEmpty)
              TechnicianNotice(
                text: t(
                  '${low.first.bullLine}: মাত্র ${low.first.onHand}টি বাকি',
                  '${low.first.bullLine}: only ${low.first.onHand} left',
                ),
                tone: NoticeTone.warning,
              ),
            const SizedBox(height: TelemedTokens.spaceMD),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => widget.openTab(2),
                child: Text(t('${widget.format.digits('$bulls')}টি ষাঁড়, ${widget.format.digits('$batches')}টি ব্যাচ · স্টক দেখুন', '$bulls bulls, $batches batches · open stock')),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _todaySection(ThemeData theme) {
    final earnings = _dashboard?.aiEarnings;
    final todayServices = earnings?.todayCompleted ?? 0;
    final todayCash = earnings?.todayCashReceivedBdt;
    if (earnings == null) return const [];
    return [
      const SizedBox(height: TelemedTokens.spaceLG),
      Text(
        t('আজকের হিসাব', "Today's numbers"),
        style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
      ),
      const SizedBox(height: TelemedTokens.spaceMD),
      Row(
        children: [
          Expanded(
            child: _StatBox(
              value: t(widget.format.digits('$todayServices'), '$todayServices'),
              label: t('সেবা সম্পন্ন', 'Services done'),
            ),
          ),
          const SizedBox(width: TelemedTokens.spaceMD),
          Expanded(
            child: _StatBox(
              value: todayCash == null ? t('তথ্য নেই', 'No data') : widget.format.taka(todayCash),
              label: t('আজকের সংগ্রহ', 'Collected today'),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _deliverySection(ThemeData theme) {
    if (_issues.isEmpty) return const [];
    final issue = _issues.first;
    final issuing = widget.format.digits('${issue.quantityIssued}');
    final bull = issue.bullCode?.trim() ?? '';
    return [
      const SizedBox(height: TelemedTokens.spaceLG),
      TechnicianSecondaryButton(
        label: bull.isEmpty
            ? t('সিমেন ডেলিভারি এসেছে: $issuingটি স্ট্র', 'Semen delivery arrived: $issuing straws')
            : t('সিমেন ডেলিভারি এসেছে: $bull · $issuingটি স্ট্র', 'Semen delivery arrived: $bull · $issuing straws'),
        icon: Icons.inventory_2_outlined,
        onPressed: () => Navigator.of(context)
            .push(
              MaterialPageRoute<void>(
                builder: (_) => TechnicianDeliveryPage(
                  api: widget.api,
                  format: widget.format,
                  errors: widget.errors,
                  english: widget.english,
                  issue: issue,
                ),
              ),
            )
            .then((_) => _load()),
      ),
    ];
  }

  String _animalLabel(String animalType) => switch (animalType.toUpperCase()) {
    'COW' || 'CATTLE' => t('গরু', 'Cow'),
    'GOAT' => t('ছাগল', 'Goat'),
    'BUFFALO' => t('মহিষ', 'Buffalo'),
    _ => t('প্রাণী', 'Animal'),
  };
}

class _StatBox extends StatelessWidget {
  const _StatBox({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: TelemedTokens.spaceLG, vertical: TelemedTokens.spaceMD),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: TechnicianText.screenTitle.copyWith(color: theme.colorScheme.onSurface)),
          const SizedBox(height: 2),
          Text(label, style: TechnicianText.helper.copyWith(color: theme.hintColor)),
        ],
      ),
    );
  }
}

